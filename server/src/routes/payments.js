import { Router } from 'express';
import { z } from 'zod';
import {
  CURRENCY_CONFIG,
  MERCHANT_DISPLAY_NAME,
  PAYMENT_COUNTRIES,
  PAYMENT_PROVIDERS,
} from '../config/paymentProviders.js';
import { env } from '../config/env.js';
import { checkoutRateLimiter, requireUserAuth, validateBody } from '../middleware/security.js';

const ALL_PROVIDER_IDS = ['AIRTEL', 'ORANGE', 'MPESA', 'MTN', 'MOOV', 'WAVE', 'MASTERCARD', 'VISA'];

const createOrderSchema = z.object({
  planId: z.string().min(1),
  phone: z.string().optional(),
  email: z.string().email().optional(),
  fullName: z.string().optional(),
  firstName: z.string().optional(),
  lastName: z.string().optional(),
  address: z.string().optional(),
  city: z.string().optional(),
  countryCode: z.string().optional(),
  currency: z.string().optional(),
  returnPath: z.string().optional(),
  provider: z.enum(ALL_PROVIDER_IDS).default('MPESA'),
});

const publicCheckoutSchema = z.object({
  planId: z.string().min(1),
  phone: z.string().optional(),
  email: z.string().email('Adresse e-mail valide requise pour la confirmation'),
  fullName: z.string().optional(),
  firstName: z.string().optional(),
  lastName: z.string().optional(),
  address: z.string().optional(),
  city: z.string().optional(),
  countryCode: z.string().optional(),
  currency: z.string().optional(),
  returnPath: z.string().optional(),
  provider: z.enum(ALL_PROVIDER_IDS).default('MPESA'),
});

// En production, les URL de retour et de webhook transmises à MaishaPay viennent de
// la configuration (PUBLIC_BASE_URL), jamais de l'en-tête Host : sinon un appelant
// pourrait faire envoyer les notifications ou rediriger le client vers son domaine.
function resolveReturnBaseUrl(req) {
  if (env.nodeEnv === 'production') return env.publicBaseUrl;
  const host = req.get('host');
  if (!host) return undefined;
  return `${req.protocol}://${host}`;
}

export function createPaymentsRouter(store, maishaPay) {
  const router = Router();

  router.get('/providers', (_req, res) => {
    const coreIds = new Set(['AIRTEL', 'ORANGE', 'MPESA', 'MASTERCARD', 'VISA']);
    res.json({
      merchantName: MERCHANT_DISPLAY_NAME,
      providers: PAYMENT_PROVIDERS.filter((p) => coreIds.has(p.id)),
    });
  });

  router.get('/config', (_req, res) => {
    res.json({
      merchantName: MERCHANT_DISPLAY_NAME,
      currencies: CURRENCY_CONFIG,
      countries: PAYMENT_COUNTRIES,
      providers: PAYMENT_PROVIDERS,
    });
  });

  // Checkout public sans jeton utilisateur
  router.post('/public-checkout', checkoutRateLimiter, validateBody(publicCheckoutSchema), async (req, res, next) => {
    try {
      const body = req.validatedBody;
      const resolvedFullName =
        body.fullName ||
        [body.firstName, body.lastName].filter(Boolean).join(' ').trim() ||
        undefined;
      const customer = await store.ensureCustomerProfile({
        email: body.email,
        fullName: resolvedFullName,
        phone: body.phone,
      });
      const order = await maishaPay.createOrder({
        userId: customer.id,
        ...body,
        fullName: resolvedFullName,
        returnBaseUrl: resolveReturnBaseUrl(req),
      });
      await store.recordAnalyticsEvent({
        userId: customer.id,
        eventName: 'license_checkout_started',
        platform: 'web',
        metadata: {
          planId: body.planId,
          provider: body.provider,
          countryCode: order.countryCode,
          currency: order.currency,
          reference: order.reference,
        },
      });
      res.status(201).json(order);
    } catch (e) {
      next(e);
    }
  });

  // Suivi en direct sur la même page sans redirection
  router.get('/public-status/:reference', async (req, res, next) => {
    try {
      let payment = await store.getPaymentByReference(req.params.reference);
      if (!payment) {
        return res.status(404).json({ error: 'Paiement introuvable' });
      }
      if (payment.status === 'pending' && typeof maishaPay.syncPendingStatus === 'function') {
        payment = (await maishaPay.syncPendingStatus(payment)) || payment;
      }
      const raw = payment.raw_response || {};
      const candidateReason = raw.raw?.description || raw.raw?.message || raw.description || raw.error;
      const failureReason =
        payment.status === 'failed'
          ? (candidateReason && String(candidateReason).toUpperCase() !== 'PENDING'
              ? candidateReason
              : 'Transaction refusée ou annulée par l’opérateur.')
          : null;
      return res.json({
        reference: payment.provider_reference,
        transactionId: raw.transactionId || null,
        status: payment.status,
        planId: payment.plan_id,
        amountCents: payment.amount_cents,
        currency: payment.currency,
        paidAt: payment.paid_at || null,
        emailSent: Boolean(payment.email_sent_at),
        failureReason,
      });
    } catch (e) {
      return next(e);
    }
  });

  // Retour automatique après paiement par Carte (réussi ou échoué) vers la page d'origine
  router.all('/card-return', async (req, res) => {
    const reference = String(req.query.reference || req.body?.reference || req.body?.transactionReference || '').trim();
    const rawReturnTo = String(req.query.returnTo || '/tarifs.html');
    // Chemin interne uniquement : « //domaine » et « /\\domaine » mèneraient hors du site.
    const safeReturnTo =
      /^\/(?![\/\\])/.test(rawReturnTo) && !/[\\\s]/.test(rawReturnTo) ? rawReturnTo : '/tarifs.html';

    if (reference) {
      try {
        const payment = await store.getPaymentByReference(reference);
        if (payment && payment.status === 'pending' && typeof maishaPay.syncPendingStatus === 'function') {
          await maishaPay.syncPendingStatus(payment);
        }
      } catch {
        // Ignore et laisse la page d'origine afficher/re-sonder le statut
      }
    }

    const sep = safeReturnTo.includes('?') ? '&' : '?';
    const targetUrl = reference
      ? `${safeReturnTo}${sep}paymentRef=${encodeURIComponent(reference)}`
      : safeReturnTo;
    // Site hébergé ailleurs (PUBLIC_SITE_URL) : retour vers ce site, message limité à son origine.
    const siteBase = env.publicSiteUrl;
    const absoluteTarget = siteBase ? `${siteBase}${targetUrl}` : targetUrl;
    const escapedTarget = absoluteTarget.replace(/"/g, '&quot;');
    const siteOrigin = siteBase ? new URL(siteBase).origin : '';
    const escapedRef = reference.replace(/[<>"'&]/g, '');

    return res.type('html').send(`<!DOCTYPE html>
<html lang="fr">
<head><meta charset="utf-8"><title>Retour Paiement — Prodige Finance</title></head>
<body style="font-family:system-ui,sans-serif;display:grid;place-items:center;min-height:100vh;background:#f2f5f1;color:#042c24">
  <div id="cardReturnBox" data-reference="${escapedRef}" data-target="${escapedTarget}" data-origin="${siteOrigin}" style="text-align:center;padding:24px">
    <p>Retour à la page précédente...</p>
    <a href="${escapedTarget}">Afficher le statut du paiement</a>
  </div>
  <script src="/js/card-return.js"></script>
</body>
</html>`);
  });

  router.post('/create', checkoutRateLimiter, requireUserAuth(store), validateBody(createOrderSchema), async (req, res, next) => {
    try {
      const body = req.validatedBody;
      const resolvedFullName =
        body.fullName ||
        [body.firstName, body.lastName].filter(Boolean).join(' ').trim() ||
        undefined;
      const order = await maishaPay.createOrder({
        userId: req.user.id,
        ...body,
        fullName: resolvedFullName,
        returnBaseUrl: resolveReturnBaseUrl(req),
      });
      await store.recordAnalyticsEvent({
        userId: req.user.id,
        eventName: 'license_checkout_started',
        platform: 'client',
        metadata: {
          planId: body.planId,
          provider: body.provider,
          countryCode: order.countryCode,
          currency: order.currency,
          reference: order.reference,
        },
      });
      res.status(201).json(order);
    } catch (e) {
      next(e);
    }
  });

  router.get('/:reference', requireUserAuth(store), async (req, res, next) => {
    try {
      let payment = await store.getPaymentByReference(req.params.reference);
      if (!payment || payment.user_id !== req.user.id) {
        return res.status(404).json({ error: 'Paiement introuvable' });
      }
      if (payment.status === 'pending' && typeof maishaPay.syncPendingStatus === 'function') {
        payment = (await maishaPay.syncPendingStatus(payment)) || payment;
      }
      return res.json({ payment });
    } catch (e) {
      return next(e);
    }
  });

  return router;
}

export function createWebhooksRouter(maishaPay) {
  const router = Router();

  // POST (corps JSON) ou GET (paramètres d'URL) : selon le mode, MaishaPay notifie
  // de l'une ou l'autre façon. Le contenu n'est qu'un signal : le paiement est
  // revérifié auprès de MaishaPay avant toute activation de licence.
  router.all('/maishapay', async (req, res, next) => {
    try {
      if (req.method !== 'GET' && req.method !== 'POST') {
        return res.status(405).json({ error: 'Méthode non autorisée' });
      }
      const isGet = req.method === 'GET';
      const payload = isGet ? { ...req.query } : req.body || {};
      const sig = req.headers['x-maishapay-signature'];
      const raw = isGet ? req.originalUrl.split('?')[1] || '' : req.rawBody || JSON.stringify(req.body);
      if (!maishaPay.verifyWebhookSignature(raw, sig)) {
        return res.status(401).json({ error: 'Signature webhook invalide' });
      }

      const result = await maishaPay.handleWebhook(payload);
      return res.json(result);
    } catch (e) {
      return next(e);
    }
  });

  return router;
}
