process.env.DISABLE_API_ENV = 'true';
process.env.MAISHAPAY_SANDBOX = 'true';
process.env.MAISHAPAY_WEBHOOK_SECRET = 'test-webhook-secret';

import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { after, before, describe, it } from 'node:test';

describe('Prodige Finance Server — MaishaPay, Brevo, Analytics & Admin OTP', () => {
  let server;
  let baseUrl;
  let store;
  const sentEmails = [];

  before(async () => {
    const { createStore } = await import('../src/db/store.js');
    const { buildApp } = await import('../src/index.js');
    const { BrevoService } = await import('../src/services/brevoService.js');
    const { MaishaPayService } = await import('../src/services/maishapayService.js');

    store = createStore({ persistLocal: false });
    const brevoService = new BrevoService({
      sendTransport: async (payload) => {
        sentEmails.push(payload);
        return { delivered: true, simulated: true, messageId: `mock-${sentEmails.length}` };
      },
    });
    const maishaPay = new MaishaPayService(store, { brevoService });
    const app = buildApp({ store, brevoService, maishaPay });
    await new Promise((resolve) => {
      server = app.listen(0, () => {
        const addr = server.address();
        baseUrl = `http://127.0.0.1:${addr.port}`;
        resolve();
      });
    });
  });

  after(async () => {
    if (server) await new Promise((resolve) => server.close(resolve));
  });

  it('healthcheck returns ok', async () => {
    const res = await fetch(`${baseUrl}/api/health`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.status, 'ok');
  });

  it('lists all 5 payment aggregators with Prodige Finance merchant label', async () => {
    const res = await fetch(`${baseUrl}/api/payments/providers`);
    assert.equal(res.status, 200);
    const data = await res.json();
    assert.equal(data.merchantName, 'Prodige Finance');
    assert.deepEqual(
      data.providers.map((p) => p.id),
      ['AIRTEL', 'ORANGE', 'MPESA', 'MASTERCARD', 'VISA'],
    );
  });

  it('triggers USSD order with Prodige Finance name for Mobile Money and supports Cards & full software', async () => {
    const userToken = 'demo-user:22222222-2222-4222-8222-222222222222';

    // Mobile Money without phone must be rejected
    const missingPhoneRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${userToken}` },
      body: JSON.stringify({ planId: 'monthly', provider: 'AIRTEL' }),
    });
    assert.equal(missingPhoneRes.status, 400);

    // Wrong operator prefix for M-Pesa must be rejected upfront with clear error
    const mismatchRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${userToken}` },
      body: JSON.stringify({ planId: 'monthly', provider: 'MPESA', phone: '0851234567' }),
    });
    assert.equal(mismatchRes.status, 400);

    // Airtel Money USSD order with local 099... normalization
    const airtelRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${userToken}` },
      body: JSON.stringify({ planId: 'full_software', provider: 'AIRTEL', phone: '0991234567' }),
    });
    assert.equal(airtelRes.status, 201);
    const airtelOrder = await airtelRes.json();
    assert.equal(airtelOrder.ussdTriggered, true);
    assert.equal(airtelOrder.ussdMerchantName, 'Prodige Finance');
    assert.equal(airtelOrder.phone, '+243991234567');
    assert.equal(airtelOrder.amountCents, 950000);

    // Visa Card order (no phone required, CARD channel)
    const visaRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${userToken}` },
      body: JSON.stringify({ planId: 'annual', provider: 'VISA', email: 'client@test.cd' }),
    });
    assert.equal(visaRes.status, 201);
    const visaOrder = await visaRes.json();
    assert.equal(visaOrder.channel, 'CARD');
    assert.equal(visaOrder.provider, 'VISA');
    assert.equal(visaOrder.checkoutForm.fields.merchantName, 'Prodige Finance');
  });

  it('activates license idempotently via MaishaPay webhook and sends Brevo confirmation email', async () => {
    const userToken = 'demo-user:22222222-2222-4222-8222-222222222222';
    const orderRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${userToken}`,
      },
      body: JSON.stringify({ planId: 'monthly', provider: 'MPESA', phone: '+243818112233' }),
    });
    assert.equal(orderRes.status, 201);
    const order = await orderRes.json();
    assert.equal(order.amountCents, 35000);
    assert.equal(order.currency, 'CDF');

    const webhookBody = JSON.stringify({
      reference: order.reference,
      status: 'paid',
      amount_cents: 35000,
      currency: 'CDF',
    });
    const sig = crypto
      .createHmac('sha256', process.env.MAISHAPAY_WEBHOOK_SECRET)
      .update(webhookBody)
      .digest('hex');

    const wh1 = await fetch(`${baseUrl}/api/webhooks/maishapay`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-maishapay-signature': sig,
      },
      body: webhookBody,
    });
    assert.equal(wh1.status, 200);
    const wh1Json = await wh1.json();
    assert.equal(wh1Json.status, 'activated');
    assert.equal(wh1Json.emailResult.delivered, true);

    const confirmationMail = sentEmails.find((m) => m.subject.includes(order.reference));
    assert.ok(confirmationMail, 'Brevo confirmation email should be sent');
    assert.equal(confirmationMail.to[0].email, 'grace@clinique-espoir.cd');

    const wh2 = await fetch(`${baseUrl}/api/webhooks/maishapay`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-maishapay-signature': sig,
      },
      body: webhookBody,
    });
    assert.equal(wh2.status, 200);
    const wh2Json = await wh2.json();
    assert.equal(wh2Json.idempotent, true);
  });

  it('rejects tampered payment amount on webhook', async () => {
    const userToken = 'demo-user:22222222-2222-4222-8222-222222222222';
    const orderRes = await fetch(`${baseUrl}/api/payments/create`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${userToken}`,
      },
      body: JSON.stringify({ planId: 'annual', provider: 'MASTERCARD' }),
    });
    const order = await orderRes.json();

    const tamperedBody = JSON.stringify({
      reference: order.reference,
      status: 'paid',
      amount_cents: 100,
      currency: 'CDF',
    });
    const sig = crypto
      .createHmac('sha256', process.env.MAISHAPAY_WEBHOOK_SECRET)
      .update(tamperedBody)
      .digest('hex');

    const wh = await fetch(`${baseUrl}/api/webhooks/maishapay`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-maishapay-signature': sig,
      },
      body: tamperedBody,
    });
    assert.equal(wh.status, 422);
  });

  it('allows first Admin login without OTP (prodige@finance.com), configures OTP in settings, then enforces OTP on next login', async () => {
    const adminEmail = 'prodige@finance.com';
    const adminPass = 'ProdigeFin2026';

    // Wrong password must fail
    const badLogin = await fetch(`${baseUrl}/api/admin/login/initiate`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: adminEmail, password: 'WrongPassword' }),
    });
    assert.equal(badLogin.status, 401);

    // 1st login: OTP not enabled yet -> direct login without OTP
    const firstLogin = await fetch(`${baseUrl}/api/admin/login/initiate`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: adminEmail, password: adminPass }),
    });
    assert.equal(firstLogin.status, 200);
    const firstData = await firstLogin.json();
    assert.equal(firstData.otpRequired, false);
    assert.equal(firstData.otpEnabled, false);
    assert.ok(firstData.token);

    // Admin enables OTP from Settings
    const prepRes = await fetch(`${baseUrl}/api/admin/settings/otp/prepare`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${firstData.token}`,
      },
      body: JSON.stringify({ otpChannel: 'email', otpEmail: adminEmail }),
    });
    assert.equal(prepRes.status, 200);

    const setupMail = sentEmails.filter((m) => m.to[0].email === adminEmail).at(-1);
    assert.ok(setupMail, 'OTP activation email should be sent via Brevo');
    const setupOtp = setupMail.textContent.match(/\b(\d{6})\b/)[1];

    const confirmRes = await fetch(`${baseUrl}/api/admin/settings/otp/confirm`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${firstData.token}`,
      },
      body: JSON.stringify({ otp: setupOtp }),
    });
    assert.equal(confirmRes.status, 200);
    const confirmData = await confirmRes.json();
    assert.equal(confirmData.otpEnabled, true);

    const evtRes = await fetch(`${baseUrl}/api/analytics/events`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ eventName: 'invoice_created', platform: 'windows' }),
    });
    assert.equal(evtRes.status, 201);

    // 2nd login: OTP is now enforced
    const login1 = await fetch(`${baseUrl}/api/admin/login/initiate`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: adminEmail, password: adminPass }),
    });
    assert.equal(login1.status, 200);
    const login1Data = await login1.json();
    assert.equal(login1Data.otpRequired, true);

    const loginMail = sentEmails.filter((m) => m.to[0].email === adminEmail).at(-1);
    const loginOtp = loginMail.textContent.match(/\b(\d{6})\b/)[1];

    const login2 = await fetch(`${baseUrl}/api/admin/login/verify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: adminEmail, otp: loginOtp }),
    });
    assert.equal(login2.status, 200);
    const { token } = await login2.json();
    assert.ok(token);

    const analyticsRes = await fetch(`${baseUrl}/api/admin/analytics`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(analyticsRes.status, 200);
    const analytics = await analyticsRes.json();
    assert.ok(analytics.totalEvents7d >= 1);
  });

  it('exposes releases manifest and accepts website contact form', async () => {
    const relRes = await fetch(`${baseUrl}/api/releases`);
    assert.equal(relRes.status, 200);
    const rel = await relRes.json();
    assert.ok(rel.artifacts.clientWindows);
    assert.ok(rel.artifacts.clientAndroid);
    assert.equal(rel.artifacts.adminWindows, undefined);
    assert.equal(rel.artifacts.adminAndroid, undefined);

    const contactRes = await fetch(`${baseUrl}/api/contact`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'Test PME',
        email: 'pme@test.cd',
        subject: 'Logiciel Complet',
        message: 'Bonjour, nous souhaitons acquérir le logiciel complet.',
      }),
    });
    assert.equal(contactRes.status, 201);
  });

  it('supports same-page public checkout without JWT token and polls payment status', async () => {
    const chkRes = await fetch(`${baseUrl}/api/payments/public-checkout`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        planId: 'full_software',
        provider: 'ORANGE',
        phone: '0851234567',
        email: 'acheteur@entreprise.cd',
      }),
    });
    assert.equal(chkRes.status, 201);
    const order = await chkRes.json();
    assert.equal(order.ussdTriggered, true);
    assert.equal(order.ussdMerchantName, 'Prodige Finance');
    assert.equal(order.phone, '+243851234567');

    const statusRes = await fetch(`${baseUrl}/api/payments/public-status/${order.reference}`);
    assert.equal(statusRes.status, 200);
    const st = await statusRes.json();
    assert.equal(st.reference, order.reference);
    assert.equal(st.status, 'pending');
  });

  it('enforces country Mobile Money restrictions, local currency conversion, and card return page', async () => {
    const cfgRes = await fetch(`${baseUrl}/api/payments/config`);
    assert.equal(cfgRes.status, 200);
    const cfg = await cfgRes.json();
    assert.ok(cfg.countries.some((c) => c.code === 'CD' && c.mobileMoneySupported));
    assert.ok(cfg.countries.some((c) => c.code === 'FR' && !c.mobileMoneySupported));

    // France does not support Mobile Money -> must reject AIRTEL
    const frMomo = await fetch(`${baseUrl}/api/payments/public-checkout`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        planId: 'monthly',
        countryCode: 'FR',
        currency: 'EUR',
        provider: 'AIRTEL',
        phone: '+33612345678',
        email: 'client@paris.fr',
      }),
    });
    assert.equal(frMomo.status, 400);

    // France with VISA in EUR succeeds and callbackUrl targets card-return
    const frCard = await fetch(`${baseUrl}/api/payments/public-checkout`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        planId: 'monthly',
        countryCode: 'FR',
        currency: 'EUR',
        provider: 'VISA',
        firstName: 'Luc',
        lastName: 'Martin',
        phone: '+33612345678',
        address: '10 Rue de Rivoli',
        city: 'Paris',
        email: 'client@paris.fr',
      }),
    });
    assert.equal(frCard.status, 201);
    const frOrder = await frCard.json();
    assert.equal(frOrder.currency, 'EUR');
    assert.ok(frOrder.checkoutForm.fields.callbackUrl.includes('/api/payments/card-return'));

    const cardReturnRes = await fetch(
      `${baseUrl}/api/payments/card-return?reference=${frOrder.reference}&returnTo=/tarifs.html`,
    );
    assert.equal(cardReturnRes.status, 200);
    const html = await cardReturnRes.text();
    assert.ok(html.includes(frOrder.reference));
  });

  it('allows Admin to update product prices and withdraw collected funds via aggregators', async () => {
    const adminEmail = 'prodige@finance.com';
    const login1 = await fetch(`${baseUrl}/api/admin/login/initiate`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: adminEmail, password: 'ProdigeFin2026' }),
    });
    const login1Data = await login1.json();
    let token = login1Data.token;
    if (login1Data.otpRequired) {
      const loginMail = sentEmails.filter((m) => m.to[0].email === adminEmail).at(-1);
      const otp = loginMail.textContent.match(/\b(\d{6})\b/)[1];
      const login2 = await fetch(`${baseUrl}/api/admin/login/verify`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: adminEmail, otp }),
      });
      token = (await login2.json()).token;
    }

    // Update monthly plan price from 35000 to 42000 CDF
    const patchRes = await fetch(`${baseUrl}/api/admin/plans/monthly`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({ price_cents: 42000 }),
    });
    assert.equal(patchRes.status, 200);
    const updatedPlan = await patchRes.json();
    assert.equal(updatedPlan.plan.price_cents, 42000);

    // Check treasury balance and execute an Airtel withdrawal
    const trRes = await fetch(`${baseUrl}/api/admin/treasury`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(trRes.status, 200);
    const tr = await trRes.json();
    assert.ok(tr.byCurrency.CDF.availableCents >= 50000);

    // Sans mot de passe correct : refusé
    const denied = await fetch(`${baseUrl}/api/admin/treasury/withdraw`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        provider: 'AIRTEL', destination: '0991112233', amountCents: 25000, currency: 'CDF', currentPassword: 'faux',
      }),
    });
    assert.equal(denied.status, 403);

    const wdRes = await fetch(`${baseUrl}/api/admin/treasury/withdraw`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        currentPassword: 'ProdigeFin2026',
        provider: 'AIRTEL',
        destination: '0991112233',
        accountName: 'Prodige Finance',
        amountCents: 25000,
        currency: 'CDF',
      }),
    });
    assert.equal(wdRes.status, 201);
    const wdData = await wdRes.json();
    assert.equal(wdData.withdrawal.amount_cents, 25000);
    assert.equal(wdData.withdrawal.provider, 'AIRTEL');
  });
});

describe('Configuration de production', () => {
  it('refuse les secrets absents ou par défaut et accepte une configuration complète', async () => {
    const { findProductionConfigErrors } = await import('../src/config/env.js');
    const { privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
    const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
    const weak = crypto.generateKeyPairSync('rsa', { modulusLength: 1024 }).privateKey.export({ type: 'pkcs8', format: 'pem' });

    assert.deepEqual(findProductionConfigErrors({ NODE_ENV: 'development' }), []);
    assert.equal(findProductionConfigErrors({ NODE_ENV: 'production' }, { hasSupabase: false }).length, 6);

    const withDefaults = findProductionConfigErrors(
      {
        NODE_ENV: 'production',
        LICENSE_JWT_SECRET: 'prodige-dev-license-secret-32-bytes-minimum',
        ADMIN_JWT_SECRET: 'prodige-dev-admin-secret-32-bytes-minimum',
        DEFAULT_ADMIN_PASSWORD: 'ProdigeFin2026',
        MAISHAPAY_WEBHOOK_SECRET: 'whsec',
        LICENSE_JWT_PRIVATE_KEY: weak,
      },
      { hasSupabase: false },
    );
    assert.equal(withDefaults.length, 5);
    assert.ok(withDefaults.some((e) => e.includes('2048')));
    assert.ok(withDefaults.some((e) => e.includes('Supabase')));

    const complete = {
      NODE_ENV: 'production',
      LICENSE_JWT_SECRET: 'a'.repeat(64),
      ADMIN_JWT_SECRET: 'b'.repeat(64),
      DEFAULT_ADMIN_PASSWORD: 'Un-mot-de-passe-solide',
      MAISHAPAY_WEBHOOK_SECRET: 'whsec',
      LICENSE_JWT_PRIVATE_KEY: Buffer.from(pem).toString('base64'),
    };
    assert.deepEqual(findProductionConfigErrors(complete, { hasSupabase: true }), []);
    assert.deepEqual(findProductionConfigErrors({ ...complete, ALLOW_LOCAL_STORE: 'true' }, { hasSupabase: false }), []);
  });

  it('refuse un webhook non signé en production quand aucun secret n\'est défini', async () => {
    const { env } = await import('../src/config/env.js');
    const { MaishaPayService } = await import('../src/services/maishapayService.js');
    const service = new MaishaPayService({}, {});
    const saved = { secret: env.maishapayWebhookSecret, nodeEnv: env.nodeEnv };
    try {
      env.maishapayWebhookSecret = '';
      env.nodeEnv = 'production';
      assert.equal(service.verifyWebhookSignature('{}', undefined), false);
      env.nodeEnv = 'development';
      assert.equal(service.verifyWebhookSignature('{}', undefined), true);
    } finally {
      env.maishapayWebhookSecret = saved.secret;
      env.nodeEnv = saved.nodeEnv;
    }
  });
});

describe('Jetons de licence RS256', () => {
  it('signe en RS256, vérifiable avec la seule clé publique, et non falsifiable', async () => {
    const jwt = (await import('jsonwebtoken')).default;
    const { getLicenseKeyPair, signLicenseToken, verifyLicenseToken } = await import('../src/services/licenseService.js');
    const token = signLicenseToken({
      license: { id: 'lic-1', user_id: 'user-1', plan_id: 'pro', status: 'active', starts_at: null, expires_at: '2030-01-01T00:00:00Z' },
      plan: { name: 'Pro', max_devices: 2 },
      deviceId: 'dev-1',
    });

    assert.equal(JSON.parse(Buffer.from(token.split('.')[0], 'base64url')).alg, 'RS256');
    const { jwk, publicKey } = getLicenseKeyPair();
    assert.equal(jwt.verify(token, publicKey, { algorithms: ['RS256'] }).planId, 'pro');
    assert.equal(verifyLicenseToken(token).maxDevices, 2);
    assert.ok(jwk.n && jwk.e === 'AQAB');

    const [h, , sig] = token.split('.');
    const forgedPayload = Buffer.from(JSON.stringify({ planId: 'enterprise', iss: 'prodige-finance-server' })).toString('base64url');
    assert.throws(() => verifyLicenseToken(`${h}.${forgedPayload}.${sig}`));
  });

  it('expose la clé publique et refuse un jeton de licence comme session utilisateur', async () => {
    const { buildApp } = await import('../src/index.js');
    const { createStore } = await import('../src/db/store.js');
    const { signLicenseToken } = await import('../src/services/licenseService.js');
    const app = buildApp({ store: createStore({ persistLocal: false }), maishaPay: {} });
    const server = await new Promise((resolve) => {
      const srv = app.listen(0, () => resolve(srv));
    });
    try {
      const base = `http://127.0.0.1:${server.address().port}`;
      const keyRes = await fetch(`${base}/api/license/public-key`);
      const keyData = await keyRes.json();
      assert.equal(keyData.alg, 'RS256');
      assert.ok(keyData.pem.includes('BEGIN PUBLIC KEY'));
      assert.ok(!JSON.stringify(keyData).includes('PRIVATE'));

      const licenseToken = signLicenseToken({
        license: { id: 'lic-1', user_id: 'user-1', plan_id: 'pro', status: 'active' },
        plan: { name: 'Pro', max_devices: 1 },
      });
      const statusRes = await fetch(`${base}/api/license/status`, {
        headers: { Authorization: `Bearer ${licenseToken}` },
      });
      assert.equal(statusRes.status, 401);
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });
});

describe('Essai gratuit unique par appareil', () => {
  it('refuse un 2e essai sur le même appareil avec un autre compte, et exige un identifiant d\'appareil', async () => {
    const { buildApp } = await import('../src/index.js');
    const { createStore } = await import('../src/db/store.js');
    const store = createStore({ persistLocal: false });
    for (const userId of ['trial-user-a', 'trial-user-b', 'trial-user-c']) {
      await store.activateOrExtendLicense({ userId, planId: 'trial_14d', durationDays: 14, status: 'trial' });
    }
    const app = buildApp({ store, maishaPay: {} });
    const server = await new Promise((resolve) => {
      const srv = app.listen(0, () => resolve(srv));
    });
    const base = `http://127.0.0.1:${server.address().port}`;
    const status = (user, deviceId) =>
      fetch(`${base}/api/license/status?deviceId=${encodeURIComponent(deviceId)}&platform=test`, {
        headers: { Authorization: `Bearer demo-user:${user}` },
      });
    try {
      const first = await status('trial-user-a', 'win-0123456789abcdef0123456789abcdef');
      assert.equal(first.status, 200);
      assert.equal((await first.json()).license.status, 'trial');

      // Même compte, même appareil : toujours autorisé.
      assert.equal((await status('trial-user-a', 'win-0123456789abcdef0123456789abcdef')).status, 200);

      // Nouveau compte sur le même appareil : refusé.
      const second = await status('trial-user-b', 'win-0123456789abcdef0123456789abcdef');
      assert.equal(second.status, 403);
      assert.equal((await second.json()).code, 'TRIAL_ALREADY_USED');

      // Le même nouveau compte sur un autre appareil : autorisé.
      assert.equal((await status('trial-user-b', 'android-fedcba9876543210')).status, 200);

      // Sans identifiant d'appareil : refusé.
      const missing = await fetch(`${base}/api/license/status`, {
        headers: { Authorization: 'Bearer demo-user:trial-user-a' },
      });
      assert.equal(missing.status, 400);
      assert.equal((await missing.json()).code, 'DEVICE_ID_REQUIRED');

      // L'admin voit l'appareil et peut réautoriser un essai.
      const jwt = (await import('jsonwebtoken')).default;
      const { env } = await import('../src/config/env.js');
      const adminToken = jwt.sign({ sub: 'admin-1', isAdmin: true }, env.adminJwtSecret, { expiresIn: '5m' });
      const adminHeaders = { Authorization: `Bearer ${adminToken}` };
      const list = await (await fetch(`${base}/api/admin/trial-devices`, { headers: adminHeaders })).json();
      assert.ok(list.devices.some((d) => d.device_fingerprint === 'win-0123456789abcdef0123456789abcdef' && d.user_id === 'trial-user-a'));
      const released = await fetch(`${base}/api/admin/trial-devices/win-0123456789abcdef0123456789abcdef`, {
        method: 'DELETE',
        headers: adminHeaders,
      });
      assert.equal(released.status, 200);
      // Un compte neuf peut de nouveau démarrer son essai sur cet appareil.
      assert.equal((await status('trial-user-c', 'win-0123456789abcdef0123456789abcdef')).status, 200);
      assert.equal((await fetch(`${base}/api/admin/trial-devices`)).status, 401);
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });
});

describe('Console admin : configuration persistée, verrouillage et ré-authentification', () => {
  it('Supabase : la config admin et les codes OTP sont stockés en base, pas en local', async () => {
    const { SupabaseStore } = await import('../src/db/store.js');
    const { createFakeSupabase } = await import('./helpers/fakeSupabase.js');
    const store = new SupabaseStore('https://exemple.supabase.co', 'cle-de-test');
    const fake = createFakeSupabase();
    store.client = fake;

    const cfg = await store.getAdminConfig();
    assert.equal(cfg.otp_enabled, false);
    assert.equal(fake.tables.admin_settings.length, 1);
    assert.equal(await store.verifyAdminPassword('ProdigeFin2026'), true);

    // Une 2e instance (nouveau démarrage de la fonction Netlify) relit la même config.
    await store.updateAdminSettings({ password: 'Nouveau-mot-de-passe-solide' });
    const restarted = new SupabaseStore('https://exemple.supabase.co', 'cle-de-test');
    restarted.client = fake;
    assert.equal(await restarted.verifyAdminPassword('Nouveau-mot-de-passe-solide'), true);
    assert.equal(await restarted.verifyAdminPassword('ProdigeFin2026'), false);

    // OTP e-mail : usage unique, en base
    const code = await store.issueEmailOtp('admin@exemple.cd');
    assert.equal((await store.verifyEmailOtp('admin@exemple.cd', '000000')).ok, code === '000000');
    assert.equal((await restarted.verifyEmailOtp('admin@exemple.cd', code)).ok, true);
    assert.equal((await store.verifyEmailOtp('admin@exemple.cd', code)).ok, false);

    // Verrouillage partagé entre instances
    for (let i = 0; i < 5; i += 1) await store.registerAdminLoginFailure();
    assert.ok(await restarted.getAdminLock());
    await restarted.resetAdminLoginFailures();
    assert.equal(await store.getAdminLock(), null);
  });

  it('verrouille la connexion après 5 échecs et exige le mot de passe actuel pour les changements sensibles', async () => {
    const { buildApp } = await import('../src/index.js');
    const { createStore } = await import('../src/db/store.js');
    const store = createStore({ persistLocal: false });
    const app = buildApp({ store, maishaPay: {} });
    const server = await new Promise((resolve) => {
      const srv = app.listen(0, () => resolve(srv));
    });
    const base = `http://127.0.0.1:${server.address().port}`;
    const login = (password) =>
      fetch(`${base}/api/admin/login/initiate`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'prodige@finance.com', password }),
      });
    try {
      const ok = await login('ProdigeFin2026');
      assert.equal(ok.status, 200);
      const { token } = await ok.json();
      const auth = { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` };

      // Changement de mot de passe sans le mot de passe actuel : refusé
      const noReauth = await fetch(`${base}/api/admin/settings`, {
        method: 'PUT', headers: auth, body: JSON.stringify({ password: 'Autre-mot-de-passe-12' }),
      });
      assert.equal(noReauth.status, 403);
      assert.equal((await noReauth.json()).code, 'CURRENT_PASSWORD_REQUIRED');

      // Changement non sensible : accepté sans mot de passe
      const benign = await fetch(`${base}/api/admin/settings`, {
        method: 'PUT', headers: auth, body: JSON.stringify({ otpChannel: 'email' }),
      });
      assert.equal(benign.status, 200);

      // Avec le mot de passe actuel : accepté
      const withReauth = await fetch(`${base}/api/admin/settings`, {
        method: 'PUT', headers: auth,
        body: JSON.stringify({ currentPassword: 'ProdigeFin2026', password: 'Autre-mot-de-passe-12' }),
      });
      assert.equal(withReauth.status, 200);

      // 5 échecs -> verrouillé, même avec le bon mot de passe
      for (let i = 0; i < 5; i += 1) assert.equal((await login('mauvais')).status, 401);
      const locked = await login('Autre-mot-de-passe-12');
      assert.equal(locked.status, 429);
      assert.equal((await locked.json()).code, 'ADMIN_LOCKED');
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });
});

describe('Paiements : webhook revérifié et URL de retour fiables', () => {
  it('revérifie avec l\'identifiant de transaction enregistré, pas celui du webhook', async () => {
    const { createStore } = await import('../src/db/store.js');
    const { MaishaPayService } = await import('../src/services/maishapayService.js');
    const store = createStore({ persistLocal: false });
    const payment = await store.createPayment({
      userId: 'user-pay', planId: 'pro_monthly', providerReference: 'MP-REF-1', amountCents: 2500000, currency: 'CDF',
    });
    await store.updatePayment(payment.id, { raw_response: { transactionId: 'TX-OWN' } });

    let usedTransactionId = null;
    const service = new MaishaPayService(store, {
      verifyRemoteStatus: async (_ref, payload) => {
        usedTransactionId = payload.transactionId;
        return { status: 'failed' };
      },
    });
    await service.handleWebhook({ reference: 'MP-REF-1', transactionId: 'TX-OTHER', status: 'paid' });
    assert.equal(usedTransactionId, 'TX-OWN');
  });

  it('refuse une transaction MaishaPay dont la référence ne correspond pas à la commande', async () => {
    const { createStore } = await import('../src/db/store.js');
    const { MaishaPayService } = await import('../src/services/maishapayService.js');
    const store = createStore({ persistLocal: false });
    const payment = await store.createPayment({
      userId: 'user-pay', planId: 'pro_monthly', providerReference: 'MP-REF-2', amountCents: 2500000, currency: 'CDF',
    });
    const service = new MaishaPayService(store, {
      verifyRemoteStatus: async () => ({
        status: 'paid', amount_cents: 2500000, currency: 'CDF', raw: { transactionReference: 'MP-AUTRE-COMMANDE' },
      }),
    });
    await assert.rejects(
      () => service.handleWebhook({ reference: 'MP-REF-2', status: 'paid' }),
      (err) => err.statusCode === 422,
    );
    assert.equal((await store.getPaymentByReference('MP-REF-2')).status, 'failed');
    assert.notEqual(payment.status, 'paid');
  });

  it('en production : webhook non signé accepté seulement si chaque paiement est revérifié auprès de MaishaPay', async () => {
    const { env } = await import('../src/config/env.js');
    const { MaishaPayService } = await import('../src/services/maishapayService.js');
    const service = new MaishaPayService({}, {});
    const saved = {
      secret: env.maishapayWebhookSecret, nodeEnv: env.nodeEnv, sandbox: env.maishapaySandbox,
      pk: env.maishapayPublicKey, sk: env.maishapaySecretKey,
    };
    try {
      env.maishapayWebhookSecret = '';
      env.nodeEnv = 'production';
      env.maishapayPublicKey = 'MP-LIVEPK-test';
      env.maishapaySecretKey = 'MP-LIVESK-test';
      env.maishapaySandbox = false;
      assert.equal(service.verifyWebhookSignature('{}', undefined), true);
      env.maishapaySandbox = true;
      assert.equal(service.verifyWebhookSignature('{}', undefined), false);
    } finally {
      Object.assign(env, {
        maishapayWebhookSecret: saved.secret, nodeEnv: saved.nodeEnv, maishapaySandbox: saved.sandbox,
        maishapayPublicKey: saved.pk, maishapaySecretKey: saved.sk,
      });
    }
  });

  it('en production : l\'URL de retour vient de PUBLIC_BASE_URL, jamais de l\'en-tête Host', async () => {
    const { env } = await import('../src/config/env.js');
    const { buildApp } = await import('../src/index.js');
    const { createStore } = await import('../src/db/store.js');
    let receivedBase = null;
    const fakePay = {
      createOrder: async (args) => {
        receivedBase = args.returnBaseUrl;
        return { reference: 'MP-X', countryCode: 'CD', currency: 'CDF' };
      },
    };
    const app = buildApp({ store: createStore({ persistLocal: false }), maishaPay: fakePay });
    const server = await new Promise((resolve) => {
      const srv = app.listen(0, () => resolve(srv));
    });
    const saved = { nodeEnv: env.nodeEnv, base: env.publicBaseUrl };
    try {
      env.nodeEnv = 'production';
      env.publicBaseUrl = 'https://prodigefinance.netlify.app';
      const res = await fetch(`http://127.0.0.1:${server.address().port}/api/payments/public-checkout`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Forwarded-Host': 'evil.example' },
        body: JSON.stringify({ planId: 'pro_monthly', email: 'client@exemple.cd', provider: 'VISA' }),
      });
      assert.equal(res.status, 201);
      assert.equal(receivedBase, 'https://prodigefinance.netlify.app');
    } finally {
      env.nodeEnv = saved.nodeEnv;
      env.publicBaseUrl = saved.base;
      await new Promise((resolve) => server.close(resolve));
    }
  });
});

describe('Formulaire de contact', () => {
  it('transmet le message à l\'équipe (contenu échappé) et envoie un accusé de réception fixe', async () => {
    const { buildApp } = await import('../src/index.js');
    const { createStore } = await import('../src/db/store.js');
    const { BrevoService } = await import('../src/services/brevoService.js');
    const sent = [];
    const brevoService = new BrevoService({ sendTransport: async (p) => { sent.push(p); return { delivered: true }; } });
    const app = buildApp({ store: createStore({ persistLocal: false }), brevoService, maishaPay: {} });
    const server = await new Promise((resolve) => {
      const srv = app.listen(0, () => resolve(srv));
    });
    try {
      const res = await fetch(`http://127.0.0.1:${server.address().port}/api/contact`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          name: '<a href="http://evil">Clique</a>',
          email: 'visiteur@exemple.cd',
          subject: 'Devis <b>urgent</b>',
          message: 'Bonjour, je veux un devis pour 3 postes.',
        }),
      });
      assert.equal(res.status, 201);
      assert.equal((await res.json()).delivered, true);
      assert.equal(sent.length, 2);
      const [toTeam, ack] = sent;
      assert.equal(toTeam.replyTo.email, 'visiteur@exemple.cd');
      assert.notEqual(toTeam.to[0].email, 'visiteur@exemple.cd');
      assert.ok(toTeam.htmlContent.includes('je veux un devis'));
      assert.ok(!toTeam.htmlContent.includes('<a href'));
      assert.equal(ack.to[0].email, 'visiteur@exemple.cd');
      assert.ok(!ack.htmlContent.includes('evil') && !ack.htmlContent.includes('urgent'));
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });
});
