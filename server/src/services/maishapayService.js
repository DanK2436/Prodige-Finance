import crypto from 'node:crypto';
import { env } from '../config/env.js';
import {
  CURRENCY_CONFIG,
  MERCHANT_DISPLAY_NAME,
  PAYMENT_COUNTRIES,
  PAYMENT_PROVIDERS,
  convertPlanPriceFromCdf,
  getCountryConfig,
  getPaymentProvider,
  normalizePhoneForCountry,
  validateCountryAndProvider,
} from '../config/paymentProviders.js';

export class MaishaPayService {
  constructor(store, { verifyRemoteStatus, initiateRemotePayment, brevoService } = {}) {
    this.store = store;
    this.brevo = brevoService || null;
    this.verifyRemoteStatus = verifyRemoteStatus || this._defaultVerifyRemoteStatus.bind(this);
    this.initiateRemotePayment = initiateRemotePayment || this._defaultInitiateRemotePayment.bind(this);
  }

  async createOrder({
    userId,
    planId,
    phone,
    email,
    fullName,
    firstName,
    lastName,
    address,
    city,
    countryCode = 'CD',
    currency,
    returnBaseUrl,
    returnPath = '/tarifs.html',
    provider = 'MPESA',
  }) {
    const plan = await this.store.getPlan(planId);
    if (!plan || !plan.active) {
      const err = new Error('Plan introuvable ou inactif');
      err.statusCode = 404;
      throw err;
    }

    const country = getCountryConfig(countryCode);
    const providerConfig = getPaymentProvider(provider);
    if (!providerConfig) {
      const err = new Error('Agrégateur de paiement non supporté');
      err.statusCode = 400;
      throw err;
    }

    const normalizedPhone = normalizePhoneForCountry(phone, country.code);
    if (providerConfig.requiresPhone && (!normalizedPhone || normalizedPhone.length < 9)) {
      const err = new Error(`Un numéro de téléphone valide (${country.dialCode}...) est requis pour recevoir la demande USSD ${providerConfig.name}.`);
      err.statusCode = 400;
      throw err;
    }

    const validationError = validateCountryAndProvider(country.code, providerConfig.id, normalizedPhone);
    if (validationError) {
      const err = new Error(validationError);
      err.statusCode = 400;
      throw err;
    }

    const targetCurrency = String(currency || country.defaultCurrency || plan.currency || 'CDF').toUpperCase();
    const converted = convertPlanPriceFromCdf(plan.price_cents, targetCurrency);

    const profile = await this.store.getProfile(userId);
    // 6 octets aléatoires (29 caractères au total) : la référence sert aussi à consulter publiquement le statut du paiement.
    const reference = `MP-${Date.now()}-${crypto.randomBytes(6).toString('hex').toUpperCase()}`;
    const payment = await this.store.createPayment({
      userId,
      planId: plan.id,
      providerReference: reference,
      amountCents: converted.amountMinor,
      currency: converted.currency,
    });

    const amountMajor = converted.amountMajor;
    const baseOrigin = returnBaseUrl || env.publicBaseUrl;
    const callbackUrl =
      providerConfig.maishapayChannel === 'CARD'
        ? `${baseOrigin}/api/payments/card-return?reference=${encodeURIComponent(reference)}&returnTo=${encodeURIComponent(returnPath)}`
        : `${baseOrigin}/api/webhooks/maishapay`;
    const paymentLabel = `${MERCHANT_DISPLAY_NAME} — ${plan.name}`;
    const resolvedFullName =
      fullName ||
      [firstName, lastName].filter(Boolean).join(' ').trim() ||
      profile?.full_name ||
      'Client Prodige Finance';
    const nameParts = resolvedFullName.split(/\s+/).filter(Boolean);
    const resolvedFirst = (firstName || nameParts[0] || 'Client').trim();
    const resolvedLast = (lastName || nameParts.slice(1).join(' ') || 'Prodige').trim();
    let remoteResponse = null;
    let checkoutUrl = `${baseOrigin}/api/payments/checkout/${reference}`;

    if (env.hasMaishaPay && !env.maishapaySandbox) {
      remoteResponse = await this.initiateRemotePayment({
        reference,
        amountMajor,
        currency: converted.currency,
        maishapayCurrency: converted.maishapayCurrency,
        customerFullName: resolvedFullName,
        customerFirstname: resolvedFirst,
        customerLastname: resolvedLast,
        customerAddress: (address || '1 Avenue du Commerce').trim(),
        customerCity: (city || 'Kinshasa').trim(),
        customerPhoneNumber: normalizedPhone || profile?.phone || '+243810000000',
        customerEmailAddress: email || profile?.email || '',
        provider: providerConfig.maishapayProvider,
        channel: providerConfig.maishapayChannel,
        merchantName: MERCHANT_DISPLAY_NAME,
        description: paymentLabel,
        motif: paymentLabel,
        callbackUrl,
      });

      if (remoteResponse?.ok === false) {
        await this.store.updatePayment(payment.id, {
          status: 'failed',
          raw_response: remoteResponse,
        });
        const err = new Error(
          remoteResponse.error || 'Échec lors de l’initialisation du paiement MaishaPay.',
        );
        err.statusCode = remoteResponse.statusCode >= 400 && remoteResponse.statusCode < 500 ? 400 : 502;
        throw err;
      }

      if (remoteResponse?.paymentPage || remoteResponse?.paymentPageUrl || remoteResponse?.checkoutUrl) {
        checkoutUrl =
          remoteResponse.paymentPage ||
          remoteResponse.paymentPageUrl ||
          remoteResponse.checkoutUrl;
      }

      await this.store.updatePayment(payment.id, {
        raw_response: remoteResponse,
      });
    }

    return {
      paymentId: payment.id,
      reference,
      transactionId: remoteResponse?.transactionId || null,
      amountCents: converted.amountMinor,
      amountMajor,
      currency: converted.currency,
      countryCode: country.code,
      gatewayMode: env.maishapayGatewayMode,
      provider: providerConfig.id,
      providerName: providerConfig.name,
      channel: providerConfig.maishapayChannel,
      ussdTriggered: providerConfig.ussdSupported,
      ussdMerchantName: MERCHANT_DISPLAY_NAME,
      description: paymentLabel,
      checkoutUrl,
      checkoutForm: {
        action: env.maishapayCheckoutUrl,
        fields: {
          gatewayMode: env.maishapayGatewayMode,
          publicApiKey: env.maishapayPublicKey,
          merchantName: MERCHANT_DISPLAY_NAME,
          description: paymentLabel,
          transactionReference: reference,
          amount: String(amountMajor),
          currency: converted.currency,
          channel: providerConfig.maishapayChannel,
          provider: providerConfig.maishapayProvider,
          callbackUrl,
        },
      },
      remoteStatus:
        remoteResponse?.transactionStatus ||
        remoteResponse?.status ||
        (env.maishapaySandbox ? 'sandbox' : 'initiated'),
      phone: normalizedPhone || null,
    };
  }

  _extractMaishaPayError(httpStatus, data) {
    if (!data || typeof data !== 'object') {
      return `Erreur MaishaPay (HTTP ${httpStatus})`;
    }
    if (data.description) return String(data.description);
    if (data.message && String(data.message).toUpperCase() !== 'PENDING') return String(data.message);
    if (data.errors && typeof data.errors === 'object') {
      const firstKey = Object.keys(data.errors)[0];
      const firstVal = data.errors[firstKey];
      const msg = Array.isArray(firstVal) ? firstVal[0] : firstVal;
      if (msg) return `${firstKey}: ${msg}`;
    }
    if (String(data.transactionStatus || '').toUpperCase() === 'FAILED') {
      return 'La transaction a été refusée ou annulée par l’opérateur.';
    }
    if (data.title) return String(data.title);
    return `Erreur MaishaPay (HTTP ${httpStatus})`;
  }

  async _defaultInitiateRemotePayment({
    reference,
    amountMajor,
    currency,
    maishapayCurrency,
    customerFullName,
    customerFirstname,
    customerLastname,
    customerAddress,
    customerCity,
    customerPhoneNumber,
    customerEmailAddress,
    provider,
    channel,
    merchantName,
    description,
    motif,
    callbackUrl,
  }) {
    if (channel === 'MOBILEMONEY' && !customerPhoneNumber) {
      return { ok: false, statusCode: 400, status: 'phone_required', error: 'Numéro Mobile Money requis.' };
    }

    const normalizedCurrency =
      maishapayCurrency ||
      (currency === 'XAF' || currency === 'XOF' ? 'CFA' : currency);
    const safeCallbackUrl =
      channel === 'CARD'
        ? (callbackUrl || `${env.publicBaseUrl}/api/payments/card-return?reference=${encodeURIComponent(reference)}`)
        : (callbackUrl && /^https:\/\//i.test(callbackUrl)
            ? callbackUrl
            : 'https://prodigefinance.cd/api/webhooks/maishapay');

    const v2Payload = {
      transactionReference: reference,
      gatewayMode: env.maishapayGatewayMode,
      publicApiKey: env.maishapayPublicKey,
      secretApiKey: env.maishapaySecretKey,
      merchantName: merchantName || MERCHANT_DISPLAY_NAME,
      companyName: MERCHANT_DISPLAY_NAME,
      description,
      motif,
      order: {
        cost: {
          amount: amountMajor,
          currency: normalizedCurrency,
        },
        amount: amountMajor,
        currency: normalizedCurrency,
        description,
        customerFullName: customerFullName || 'Client Prodige Finance',
        customerFirstname: customerFirstname || 'Client',
        customerLastname: customerLastname || 'Prodige',
        customerAddress: customerAddress || '1 Avenue du Commerce',
        customerCity: customerCity || 'Kinshasa',
        customerEmailAdress: customerEmailAddress || 'client@prodigefinance.cd',
        customerPhoneNumber: customerPhoneNumber || '+243810000000',
      },
      paymentChannel: {
        channel,
        provider,
        ...(channel === 'MOBILEMONEY' ? { walletID: customerPhoneNumber } : {}),
        callbackUrl: safeCallbackUrl,
      },
    };

    const targetUrl = channel === 'CARD' ? env.maishapayV2CardUrl : env.maishapayV2MobileMoneyUrl;

    try {
      const res = await fetch(targetUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(v2Payload),
        signal: AbortSignal.timeout(25000),
      });
      const text = await res.text();
      let data = null;
      try {
        data = JSON.parse(text);
      } catch {
        data = null;
      }

      if (data && (res.status === 200 || res.status === 201 || res.status === 202) && data.type !== 'error' && Number(data.status_code || res.status) < 400) {
        return { ok: true, ...data };
      }

      // Fallback v1 uniquement pour Mobile Money si v2 indisponible (404/405/500)
      if (channel === 'MOBILEMONEY' && (res.status === 404 || res.status === 405 || res.status >= 500 || !data)) {
        const v1Body = {
          gatewayMode: env.maishapayGatewayMode,
          publicApiKey: env.maishapayPublicKey,
          secretApiKey: env.maishapaySecretKey,
          merchantName: merchantName || MERCHANT_DISPLAY_NAME,
          companyName: MERCHANT_DISPLAY_NAME,
          transactionReference: reference,
          amount: amountMajor,
          currency: normalizedCurrency,
          customerFullName,
          customerPhoneNumber,
          customerEmailAddress: customerEmailAddress || undefined,
          description,
          motif,
          channel,
          chanel: channel,
          provider,
          walletID: customerPhoneNumber,
          callbackUrl: safeCallbackUrl,
        };
        const v1Res = await fetch(env.maishapayRestUrl, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(v1Body),
          signal: AbortSignal.timeout(25000),
        });
        const v1Data = await v1Res.json().catch(() => null);
        if (v1Data && v1Res.ok && v1Data.type !== 'error') {
          return { ok: true, ...v1Data };
        }
        return {
          ok: false,
          status: 'error',
          statusCode: v1Res.status,
          error: this._extractMaishaPayError(v1Res.status, v1Data),
          raw: v1Data,
        };
      }

      return {
        ok: false,
        status: 'error',
        statusCode: res.status,
        error: this._extractMaishaPayError(res.status, data),
        raw: data,
      };
    } catch (e) {
      // Si timeout HTTP sur un USSD synchrone, on laisse en PENDING pour permettre le suivi pendant 4 min
      if (e.name === 'TimeoutError' || e.name === 'AbortError') {
        return { ok: true, transactionStatus: 'PENDING', status: 'PENDING', timedOutWaitingSync: true };
      }
      return { ok: false, status: 'network_error', statusCode: 502, error: e.message };
    }
  }

  async syncPendingStatus(payment) {
    if (!payment || payment.status !== 'pending' || env.maishapaySandbox || !env.hasMaishaPay) {
      return payment;
    }
    try {
      const txId = payment.raw_response?.transactionId;
      const verified = await this.verifyRemoteStatus(payment.provider_reference, {
        amount_cents: payment.amount_cents,
        currency: payment.currency,
        transactionId: txId,
      });
      const st = String(verified?.status || '').toLowerCase();
      if (['paid', 'success', 'succeeded', 'approved', 'completed', '200'].includes(st)) {
        await this.handleWebhook({
          reference: payment.provider_reference,
          transactionId: txId,
          status: 'paid',
          amount_cents: payment.amount_cents,
          currency: payment.currency,
        });
        return this.store.getPaymentByReference(payment.provider_reference);
      }
      if (['failed', 'declined', 'cancelled', 'canceled', 'expired', 'rejected', 'error'].includes(st)) {
        return this.store.updatePayment(payment.id, { status: 'failed', raw_response: verified });
      }
    } catch {
      // Statut toujours en attente sur la passerelle
    }
    return payment;
  }

  /** Vérification active auprès de MaishaPay : le contenu d'un webhook n'est alors jamais cru. */
  get remoteVerificationActive() {
    return env.hasMaishaPay && !env.maishapaySandbox;
  }

  verifyWebhookSignature(rawBody, signatureHeader) {
    if (!env.maishapayWebhookSecret) {
      // Sans secret partagé, la signature ne peut pas être vérifiée. Accepté hors production,
      // ou en production quand chaque webhook est revérifié auprès de MaishaPay (il ne sert
      // alors que de signal : statut, montant et devise viennent de l'API MaishaPay).
      return env.nodeEnv !== 'production' || this.remoteVerificationActive;
    }
    if (!signatureHeader) return false;
    const expected = crypto
      .createHmac('sha256', env.maishapayWebhookSecret)
      .update(rawBody)
      .digest('hex');
    const a = Buffer.from(String(signatureHeader).replace(/^sha256=/, ''), 'utf8');
    const b = Buffer.from(expected, 'utf8');
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  }

  async _defaultVerifyRemoteStatus(reference, webhookPayload) {
    if (env.maishapaySandbox || !env.hasMaishaPay) {
      return {
        status: webhookPayload.status || 'paid',
        amount_cents: Number(webhookPayload.amount_cents ?? webhookPayload.amount),
        currency: webhookPayload.currency,
      };
    }

    const res = await fetch(env.maishapayV2CheckUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        gatewayMode: env.maishapayGatewayMode,
        publicApiKey: env.maishapayPublicKey,
        secretApiKey: env.maishapaySecretKey,
        transactionId: String(webhookPayload?.transactionId || reference),
      }),
    });
    if (!res.ok) {
      throw new Error(`Échec vérification MaishaPay (${res.status})`);
    }
    const data = await res.json();
    const rawAmount = Number(
      data.order?.cost?.amount ?? data.amount_cents ?? data.amount ?? webhookPayload.amount_cents ?? 0,
    );
    const currency = String(
      data.order?.cost?.currency || data.currency || webhookPayload.currency || 'CDF',
    ).toUpperCase();
    const normalizedCents =
      data.amount_cents !== undefined
        ? rawAmount
        : (currency === 'CDF' ? Math.round(rawAmount) : Math.round(rawAmount * 100));

    return {
      status: data.transactionStatus || data.status || webhookPayload.status,
      amount_cents: normalizedCents,
      currency,
      transactionId: data.transactionId || webhookPayload?.transactionId || null,
      raw: data,
    };
  }

  async handleWebhook(payload) {
    const reference = payload.reference || payload.transactionReference || payload.transaction_id;
    if (!reference) {
      const err = new Error('Référence de transaction manquante');
      err.statusCode = 400;
      throw err;
    }

    const payment = await this.store.getPaymentByReference(reference);
    if (!payment) {
      const err = new Error('Transaction inconnue');
      err.statusCode = 404;
      throw err;
    }

    if (payment.status === 'paid') {
      return { idempotent: true, status: 'already_paid', payment };
    }

    // L'identifiant de transaction enregistré à la création du paiement prime sur celui du
    // webhook : sinon on pourrait présenter l'identifiant d'un AUTRE paiement réussi du même
    // montant pour valider cette commande.
    const storedTransactionId = payment.raw_response?.transactionId || null;
    const verified = await this.verifyRemoteStatus(reference, {
      ...payload,
      transactionId: storedTransactionId || payload.transactionId,
    });
    const remoteReference =
      verified?.raw?.transactionReference || verified?.raw?.order?.transactionReference || verified?.raw?.reference;
    if (remoteReference && String(remoteReference) !== String(reference)) {
      const updated = await this.store.updatePayment(payment.id, {
        status: 'failed',
        raw_response: { ...verified, referenceMismatch: true },
      });
      const err = new Error('Transaction MaishaPay ne correspondant pas à cette commande');
      err.statusCode = 422;
      err.payment = updated;
      throw err;
    }
    const verifiedStatus = String(verified.status || '').toLowerCase();

    if (!['paid', 'success', 'succeeded', 'approved', 'completed', '200'].includes(verifiedStatus)) {
      const updated = await this.store.updatePayment(payment.id, {
        status: 'failed',
        raw_response: verified,
      });
      return { idempotent: false, status: 'failed', payment: updated };
    }

    const verifiedAmount = Number(verified.amount_cents ?? verified.amount);
    const verifiedCurrency = String(verified.currency || '').toUpperCase();

    if (verifiedAmount !== payment.amount_cents || verifiedCurrency !== String(payment.currency).toUpperCase()) {
      const updated = await this.store.updatePayment(payment.id, {
        status: 'failed',
        raw_response: { ...verified, mismatch: true },
      });
      const err = new Error('Montant ou devise falsifié');
      err.statusCode = 422;
      err.payment = updated;
      throw err;
    }

    const plan = await this.store.getPlan(payment.plan_id);
    const license = await this.store.activateOrExtendLicense({
      userId: payment.user_id,
      planId: payment.plan_id,
      durationDays: plan?.duration_days || 30,
      status: 'active',
    });

    let emailResult = { delivered: false, skipped: true };
    const profile = await this.store.getProfile(payment.user_id);
    // Jamais l'adresse fournie dans le webhook : le reçu part au client enregistré.
    const recipientEmail = profile?.email;
    if (this.brevo && recipientEmail) {
      try {
        emailResult = await this.brevo.sendPaymentConfirmationEmail({
          toEmail: recipientEmail,
          toName: profile?.full_name,
          reference,
          planName: plan?.name || payment.plan_id,
          amountCents: payment.amount_cents,
          currency: payment.currency,
          expiresAt: license.expires_at,
        });
      } catch (e) {
        emailResult = { delivered: false, error: e.message };
      }
    }

    const updatedPayment = await this.store.updatePayment(payment.id, {
      status: 'paid',
      paid_at: new Date().toISOString(),
      email_sent_at: emailResult.delivered ? new Date().toISOString() : null,
      raw_response: { ...verified, emailResult },
    });

    await this.store.recordAnalyticsEvent({
      userId: payment.user_id,
      eventName: 'subscription_activated',
      platform: 'server',
      metadata: { planId: payment.plan_id, reference, amountCents: payment.amount_cents },
    });

    return {
      idempotent: false,
      status: 'activated',
      payment: updatedPayment,
      license,
      emailResult,
    };
  }

  /**
   * Décaissement Admin depuis les fonds encaissés vers un agrégateur Mobile Money ou Carte.
   */
  async initiateAdminWithdrawal({
    adminEmail,
    provider,
    destination,
    accountName,
    amountCents,
    currency = 'CDF',
  }) {
    const providerConfig = getPaymentProvider(provider);
    if (!providerConfig) {
      const err = new Error('Agrégateur de retrait non supporté.');
      err.statusCode = 400;
      throw err;
    }

    const cur = String(currency || 'CDF').toUpperCase();
    const curCfg = CURRENCY_CONFIG[cur] || CURRENCY_CONFIG.CDF;
    const summary = await this.store.getTreasurySummary();
    const available = summary.byCurrency?.[cur]?.availableCents ?? 0;

    if (amountCents <= 0) {
      const err = new Error('Le montant du retrait doit être strictement positif.');
      err.statusCode = 400;
      throw err;
    }

    if (amountCents > available) {
      const err = new Error(`Solde insuffisant en ${cur} (disponible : ${available}).`);
      err.statusCode = 400;
      throw err;
    }

    const normalizedDest = providerConfig.requiresPhone
      ? normalizePhoneForCountry(destination, 'CD')
      : String(destination || '').trim();
    if (!normalizedDest) {
      const err = new Error('Destination de retrait requise (numéro ou référence compte/carte).');
      err.statusCode = 400;
      throw err;
    }

    const reference = `WD-${Date.now()}-${crypto.randomBytes(3).toString('hex').toUpperCase()}`;
    const amountMajor = curCfg.decimals === 0 ? amountCents : Number((amountCents / 100).toFixed(2));

    let remoteResult = { status: 'completed', simulated: true };
    let withdrawalStatus = 'completed';

    if (env.hasMaishaPay && !env.maishapaySandbox) {
      try {
        const res = await fetch(env.maishapayB2cUrl, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            transactionReference: reference,
            gatewayMode: env.maishapayGatewayMode,
            publicApiKey: env.maishapayPublicKey,
            secretApiKey: env.maishapaySecretKey,
            amount: amountMajor,
            currency: curCfg.maishapayCode,
            beneficiaryName: accountName || MERCHANT_DISPLAY_NAME,
            beneficiaryPhoneNumber: normalizedDest,
            walletID: normalizedDest,
            channel: providerConfig.maishapayChannel,
            provider: providerConfig.maishapayProvider,
            motif: `Retrait Trésorerie ${MERCHANT_DISPLAY_NAME}`,
          }),
          signal: AbortSignal.timeout(25000),
        });
        const data = await res.json().catch(() => null);
        if (!res.ok && res.status !== 202) {
          const err = new Error(this._extractMaishaPayError(res.status, data));
          err.statusCode = 400;
          throw err;
        }
        remoteResult = data || { status_code: res.status };
        const txSt = String(data?.transactionStatus || data?.status || 'PENDING').toUpperCase();
        withdrawalStatus = ['SUCCESS', 'APPROVED', 'PAID', 'COMPLETED'].includes(txSt)
          ? 'completed'
          : 'pending';
      } catch (e) {
        if (e.statusCode) throw e;
        const err = new Error(`Échec du décaissement MaishaPay : ${e.message}`);
        err.statusCode = 502;
        throw err;
      }
    }

    const withdrawal = await this.store.createWithdrawal({
      adminEmail,
      provider: providerConfig.id,
      channel: providerConfig.maishapayChannel,
      destination: normalizedDest,
      accountName: accountName || MERCHANT_DISPLAY_NAME,
      amountCents,
      currency: cur,
      status: withdrawalStatus,
      providerReference: reference,
      rawResponse: remoteResult,
    });

    await this.store.appendAudit({
      adminId: 'admin-1',
      action: 'admin_withdrawal',
      target: reference,
      details: {
        provider: providerConfig.id,
        destination: normalizedDest,
        amountCents,
        currency: cur,
        status: withdrawalStatus,
      },
    });

    return { withdrawal, treasury: await this.store.getTreasurySummary() };
  }
}
