import { Router } from 'express';
import jwt from 'jsonwebtoken';
import { z } from 'zod';
import { env } from '../config/env.js';
import { authRateLimiter, requireAdminAuth, validateBody } from '../middleware/security.js';
import { verifyTotp } from '../services/totp.js';

const loginInitiateSchema = z.object({
  email: z.string().email(),
  password: z.string().min(1),
});

const verifyOtpSchema = z.object({
  email: z.string().email(),
  otp: z.string().regex(/^\d{6}$/, 'Code OTP à 6 chiffres requis'),
});

const otpPrepareSchema = z.object({
  otpEmail: z.string().email().optional(),
  otpChannel: z.enum(['email', 'totp', 'both']),
});

const otpConfirmSchema = z.object({
  otp: z.string().regex(/^\d{6}$/, 'Code OTP à 6 chiffres requis'),
});

const updateSecuritySchema = z.object({
  // Mot de passe actuel : exigé pour changer l'e-mail, le mot de passe ou désactiver l'OTP.
  currentPassword: z.string().optional(),
  email: z.string().email().optional(),
  otpEmail: z.string().email().optional(),
  password: z.string().min(12, 'Mot de passe : 12 caractères minimum').optional(),
  otpChannel: z.enum(['email', 'totp', 'both']).optional(),
  otpEnabled: z.boolean().optional(),
  regenerateTotp: z.boolean().optional(),
});

const extendSchema = z.object({
  days: z.number().int().min(1).max(730),
});

const statusSchema = z.object({
  status: z.enum(['active', 'suspended']),
});

const updatePlanSchema = z.object({
  name: z.string().min(1).optional(),
  description: z.string().optional(),
  price_cents: z.number().int().min(0).optional(),
  duration_days: z.number().int().min(1).optional(),
  max_devices: z.number().int().min(1).optional(),
  currency: z.string().min(3).max(4).optional(),
  active: z.boolean().optional(),
});

const withdrawSchema = z.object({
  provider: z.enum(['AIRTEL', 'ORANGE', 'MPESA', 'MTN', 'MOOV', 'WAVE', 'MASTERCARD', 'VISA']),
  destination: z.string().min(4, 'Destination requise (numéro ou référence carte)'),
  accountName: z.string().optional(),
  amountCents: z.number().int().min(1),
  currency: z.string().min(3).max(4).default('CDF'),
  // Ré-authentification obligatoire avant tout décaissement.
  currentPassword: z.string().min(1, 'Mot de passe actuel requis pour un retrait'),
});

function maskEmail(email) {
  const parts = String(email || '').split('@');
  if (parts.length !== 2) return '***';
  const [user, dom] = parts;
  return `${user.slice(0, 2)}***@${dom}`;
}

function lockedResponse(res, until) {
  const minutes = Math.max(1, Math.ceil((until.getTime() - Date.now()) / 60_000));
  return res.status(429).json({
    error: `Console verrouillée après plusieurs échecs. Réessayez dans ${minutes} min.`,
    code: 'ADMIN_LOCKED',
    retryAfterMinutes: minutes,
  });
}

function issueAdminSession(res, email) {
  const token = jwt.sign(
    { sub: 'admin-1', email, role: 'super_admin', isAdmin: true },
    env.adminJwtSecret,
    { expiresIn: '30m' },
  );
  res.cookie('pf_admin_session', token, {
    httpOnly: true,
    sameSite: 'strict',
    secure: env.nodeEnv === 'production',
    maxAge: 30 * 60 * 1000,
  });
  return token;
}

export function createAdminRouter(store, brevoService, maishaPay = null) {
  const router = Router();

  // ---- 1. Connexion Admin : directe à la 1ère connexion (OTP non activé), puis par OTP une fois paramétré ----
  router.post('/login/initiate', authRateLimiter, validateBody(loginInitiateSchema), async (req, res, next) => {
    try {
      const lockedUntil = await store.getAdminLock();
      if (lockedUntil) return lockedResponse(res, lockedUntil);

      const cfg = await store.getAdminConfig();
      const email = req.validatedBody.email.trim().toLowerCase();
      const passwordOk = await store.verifyAdminPassword(req.validatedBody.password);
      if (email !== cfg.email || !passwordOk) {
        await store.registerAdminLoginFailure();
        await store.appendAudit({
          adminId: 'admin-1',
          action: 'admin_login_failed',
          target: email,
          ipAddress: req.ip,
        });
        return res.status(401).json({ error: 'Identifiants incorrects.' });
      }

      // Tant que l'admin n'a pas activé l'OTP dans ses paramètres -> connexion directe sans OTP
      if (!cfg.otp_enabled) {
        await store.resetAdminLoginFailures();
        const token = issueAdminSession(res, cfg.email);
        await store.appendAudit({
          adminId: 'admin-1',
          action: 'admin_login_without_otp',
          target: cfg.email,
          details: { otpEnabled: false },
          ipAddress: req.ip,
        });
        return res.json({
          otpRequired: false,
          otpEnabled: false,
          admin: {
            email: cfg.email,
            otpEmail: cfg.otp_email || cfg.email,
            role: 'super_admin',
            otpEnabled: false,
            otpChannel: cfg.otp_channel,
          },
          token,
        });
      }

      // OTP activé dans les paramètres -> étape 2 OTP obligatoire
      const otpDestination = cfg.otp_email || cfg.email;
      let emailDelivery = null;
      let devOtpPreview = null;
      if (cfg.otp_channel === 'email' || cfg.otp_channel === 'both') {
        const code = await store.issueEmailOtp(otpDestination, 10);
        try {
          emailDelivery = await brevoService.sendAdminOtpEmail({
            toEmail: otpDestination,
            code,
            purpose: 'Connexion console administration',
          });
        } catch (err) {
          emailDelivery = { delivered: false, error: err.message };
        }
        if (env.nodeEnv !== 'production' && !emailDelivery?.delivered) {
          devOtpPreview = code;
        }
      }

      return res.json({
        otpRequired: true,
        otpEnabled: true,
        channel: cfg.otp_channel,
        maskedEmail: maskEmail(otpDestination),
        emailDelivery,
        ...(devOtpPreview ? { devOtpPreview } : {}),
      });
    } catch (e) {
      return next(e);
    }
  });

  router.post('/login/verify', authRateLimiter, validateBody(verifyOtpSchema), async (req, res, next) => {
    try {
      const lockedUntil = await store.getAdminLock();
      if (lockedUntil) return lockedResponse(res, lockedUntil);

      const cfg = await store.getAdminConfig();
      const email = req.validatedBody.email.trim().toLowerCase();
      if (email !== cfg.email) {
        return res.status(401).json({ error: 'Identifiants ou OTP invalides.' });
      }

      const otp = req.validatedBody.otp;
      const otpDestination = cfg.otp_email || cfg.email;
      let valid = false;
      if (cfg.otp_channel === 'totp') {
        valid = verifyTotp(otp, cfg.totp_secret);
      } else if (cfg.otp_channel === 'email') {
        valid = (await store.verifyEmailOtp(otpDestination, otp)).ok;
      } else {
        valid = verifyTotp(otp, cfg.totp_secret) || (await store.verifyEmailOtp(otpDestination, otp)).ok;
      }

      if (!valid) {
        await store.registerAdminLoginFailure();
        await store.appendAudit({
          adminId: 'admin-1',
          action: 'admin_login_otp_failed',
          target: cfg.email,
          ipAddress: req.ip,
        });
        return res.status(401).json({ error: 'Code OTP invalide ou expiré.' });
      }

      await store.resetAdminLoginFailures();
      const token = issueAdminSession(res, cfg.email);
      await store.appendAudit({
        adminId: 'admin-1',
        action: 'admin_login',
        target: cfg.email,
        details: { channel: cfg.otp_channel },
        ipAddress: req.ip,
      });

      return res.json({
        admin: {
          email: cfg.email,
          otpEmail: otpDestination,
          role: 'super_admin',
          otpEnabled: true,
          otpChannel: cfg.otp_channel,
        },
        token,
      });
    } catch (e) {
      return next(e);
    }
  });

  router.post('/logout', (_req, res) => {
    res.clearCookie('pf_admin_session');
    res.json({ ok: true });
  });

  router.use(requireAdminAuth);

  router.get('/me', async (req, res) => {
    const cfg = await store.getAdminConfig();
    res.json({
      admin: {
        ...req.admin,
        otpEnabled: Boolean(cfg.otp_enabled),
        otpChannel: cfg.otp_channel,
        otpEmail: cfg.otp_email || cfg.email,
      },
    });
  });

  // ---- 2. Paramétrage & Activation de l'OTP depuis les paramètres Admin ----
  router.get('/settings', async (_req, res) => {
    const cfg = await store.getAdminConfig();
    res.json({
      email: cfg.email,
      otpEmail: cfg.otp_email || cfg.email,
      otpEnabled: Boolean(cfg.otp_enabled),
      otpChannel: cfg.otp_channel,
      hasTotpSecret: Boolean(cfg.totp_secret),
      totpSecret: cfg.otp_channel !== 'email' && cfg.totp_secret ? cfg.totp_secret : null,
      otpauthUri: cfg.totp_secret
        ? `otpauth://totp/Prodige%20Finance:${encodeURIComponent(cfg.otp_email || cfg.email)}?secret=${cfg.totp_secret}&issuer=Prodige%20Finance`
        : null,
      integrations: {
        supabaseConnected: env.hasSupabase,
        maishapayConfigured: env.hasMaishaPay,
        maishapayMode: env.maishapayGatewayMode === 1 ? 'live' : 'sandbox',
        brevoConfigured: env.hasBrevo,
        brevoSenderEmail: env.brevoSenderEmail,
      },
    });
  });

  router.post('/settings/otp/prepare', validateBody(otpPrepareSchema), async (req, res, next) => {
    try {
      const setup = await store.prepareOtpSettings(req.validatedBody);
      let emailDelivery = null;
      let devOtpPreview = null;

      if (setup.otpChannel === 'email' || setup.otpChannel === 'both') {
        const code = await store.issueEmailOtp(setup.otpEmail, 10);
        try {
          emailDelivery = await brevoService.sendAdminOtpEmail({
            toEmail: setup.otpEmail,
            code,
            purpose: 'Activation de l\'authentification OTP administrateur',
          });
        } catch (err) {
          emailDelivery = { delivered: false, error: err.message };
        }
        if (env.nodeEnv !== 'production' && !emailDelivery?.delivered) {
          devOtpPreview = code;
        }
      }

      res.json({
        otpEmail: setup.otpEmail,
        otpChannel: setup.otpChannel,
        totpSecret: setup.otpChannel !== 'email' ? setup.totpSecret : null,
        otpauthUri: setup.otpChannel !== 'email' ? setup.otpauthUri : null,
        emailDelivery,
        ...(devOtpPreview ? { devOtpPreview } : {}),
      });
    } catch (e) {
      next(e);
    }
  });

  router.post('/settings/otp/confirm', validateBody(otpConfirmSchema), async (req, res, next) => {
    try {
      const cfg = await store.getAdminConfig();
      const pending = cfg.pending_otp_setup;
      if (!pending) {
        return res.status(400).json({ error: 'Aucune configuration OTP en attente.' });
      }

      const otp = req.validatedBody.otp;
      let valid = false;
      if (pending.otp_channel === 'totp') {
        valid = verifyTotp(otp, pending.totp_secret);
      } else if (pending.otp_channel === 'email') {
        valid = (await store.verifyEmailOtp(pending.otp_email, otp)).ok;
      } else {
        valid = verifyTotp(otp, pending.totp_secret) || (await store.verifyEmailOtp(pending.otp_email, otp)).ok;
      }

      if (!valid) {
        return res.status(401).json({ error: 'Code OTP invalide ou expiré.' });
      }

      const updated = await store.confirmOtpSettings();
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'admin_otp_enabled',
        target: updated.email,
        details: { otpChannel: updated.otp_channel, otpEmail: updated.otp_email },
        ipAddress: req.ip,
      });

      return res.json({
        otpEnabled: true,
        otpChannel: updated.otp_channel,
        otpEmail: updated.otp_email,
      });
    } catch (e) {
      return next(e);
    }
  });

  router.put('/settings', validateBody(updateSecuritySchema), async (req, res, next) => {
    try {
      const { currentPassword, ...changes } = req.validatedBody;
      const cfg = await store.getAdminConfig();
      // Une session volée ne doit pas suffire à prendre le contrôle du compte admin.
      const sensitive =
        Boolean(changes.password) ||
        (changes.email && changes.email.trim().toLowerCase() !== cfg.email) ||
        (changes.otpEnabled === false && cfg.otp_enabled);
      if (sensitive) {
        if (!currentPassword || !(await store.verifyAdminPassword(currentPassword))) {
          return res.status(403).json({
            error: 'Mot de passe actuel requis pour modifier l\'e-mail, le mot de passe ou désactiver l\'OTP.',
            code: 'CURRENT_PASSWORD_REQUIRED',
          });
        }
      }
      const updated = await store.updateAdminSettings(changes);
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'admin_security_updated',
        target: updated.email,
        details: { otpEnabled: updated.otp_enabled, otpChannel: updated.otp_channel },
        ipAddress: req.ip,
      });
      res.json({
        email: updated.email,
        otpEmail: updated.otp_email,
        otpEnabled: Boolean(updated.otp_enabled),
        otpChannel: updated.otp_channel,
        totpSecret: updated.otp_channel !== 'email' ? updated.totp_secret : null,
      });
    } catch (e) {
      next(e);
    }
  });

  router.post('/settings/test-email', async (_req, res, next) => {
    try {
      const cfg = await store.getAdminConfig();
      const target = cfg.otp_email || cfg.email;
      const result = await brevoService.sendEmail({
        toEmail: target,
        toName: 'Administrateur Prodige Finance',
        subject: 'Test Brevo — Prodige Finance',
        htmlContent: '<p>La connexion transactionnelle Brevo est opérationnelle.</p>',
        textContent: 'La connexion transactionnelle Brevo est opérationnelle.',
      });
      res.json({ ok: true, result });
    } catch (e) {
      next(e);
    }
  });

  router.get('/dashboard', async (_req, res, next) => {
    try {
      const [users, licenses, payments, analytics] = await Promise.all([
        store.listProfiles(),
        store.listLicenses(),
        store.listPayments(),
        store.getAnalyticsSummary(),
      ]);

      const now = new Date();
      const monthStart = new Date(now.getFullYear(), now.getMonth(), 1);
      const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());

      const activeLicenses = licenses.filter((l) => l.status === 'active' || l.status === 'trial').length;
      const expiredLicenses = licenses.filter((l) => l.status === 'expired' || new Date(l.expires_at) < now).length;

      const paidPayments = payments.filter((p) => p.status === 'paid');
      const revenueMonth = paidPayments
        .filter((p) => new Date(p.paid_at || p.created_at) >= monthStart)
        .reduce((s, p) => s + Number(p.amount_cents || 0), 0);
      const revenueDay = paidPayments
        .filter((p) => new Date(p.paid_at || p.created_at) >= dayStart)
        .reduce((s, p) => s + Number(p.amount_cents || 0), 0);

      res.json({
        usersCount: users.length,
        activeLicenses,
        expiredLicenses,
        revenueDayCents: revenueDay,
        revenueMonthCents: revenueMonth,
        paymentsCount: payments.length,
        analytics,
      });
    } catch (e) {
      next(e);
    }
  });

  router.get('/analytics', async (_req, res, next) => {
    try {
      const summary = await store.getAnalyticsSummary();
      res.json(summary);
    } catch (e) {
      next(e);
    }
  });

  router.get('/users', async (req, res, next) => {
    try {
      const users = await store.listProfiles(String(req.query.q || ''));
      res.json({ users });
    } catch (e) {
      next(e);
    }
  });

  router.patch('/users/:id/status', validateBody(statusSchema), async (req, res, next) => {
    try {
      const updated = await store.updateProfileStatus(req.params.id, req.validatedBody.status);
      if (!updated) return res.status(404).json({ error: 'Utilisateur introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: `user_${req.validatedBody.status}`,
        target: req.params.id,
        ipAddress: req.ip,
      });
      return res.json({ user: updated });
    } catch (e) {
      return next(e);
    }
  });

  router.get('/licenses', async (_req, res, next) => {
    try {
      const licenses = await store.listLicenses();
      res.json({ licenses });
    } catch (e) {
      next(e);
    }
  });

  router.post('/licenses/:id/extend', validateBody(extendSchema), async (req, res, next) => {
    try {
      const lic = await store.extendLicenseDays(req.params.id, req.validatedBody.days);
      if (!lic) return res.status(404).json({ error: 'Licence introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'extend_license',
        target: req.params.id,
        details: { days: req.validatedBody.days },
        ipAddress: req.ip,
      });
      return res.json({ license: lic });
    } catch (e) {
      return next(e);
    }
  });

  router.post('/licenses/:id/revoke', async (req, res, next) => {
    try {
      const lic = await store.setLicenseStatus(req.params.id, 'suspended');
      if (!lic) return res.status(404).json({ error: 'Licence introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'revoke_license',
        target: req.params.id,
        ipAddress: req.ip,
      });
      return res.json({ license: lic });
    } catch (e) {
      return next(e);
    }
  });

  router.delete('/devices/:id', async (req, res, next) => {
    try {
      const ok = await store.releaseDevice(req.params.id);
      if (!ok) return res.status(404).json({ error: 'Appareil introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'release_device',
        target: req.params.id,
        ipAddress: req.ip,
      });
      return res.json({ ok: true });
    } catch (e) {
      return next(e);
    }
  });

  // ---- Essai gratuit unique par appareil ----
  router.get('/trial-devices', async (_req, res, next) => {
    try {
      const devices = await store.listTrialDevices();
      res.json({ devices });
    } catch (e) {
      next(e);
    }
  });

  // Réautorise un essai sur cet appareil (ex. client de bonne foi qui a changé de compte).
  router.delete('/trial-devices/:fingerprint', async (req, res, next) => {
    try {
      const ok = await store.releaseTrialDevice(req.params.fingerprint);
      if (!ok) return res.status(404).json({ error: 'Appareil introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'release_trial_device',
        target: req.params.fingerprint,
        ipAddress: req.ip,
      });
      return res.json({ ok: true });
    } catch (e) {
      return next(e);
    }
  });

  router.get('/payments', async (_req, res, next) => {
    try {
      const payments = await store.listPayments();
      res.json({ payments });
    } catch (e) {
      next(e);
    }
  });

  router.get('/payments.csv', async (_req, res, next) => {
    try {
      const payments = await store.listPayments();
      const lines = ['Reference;Utilisateur;Plan;Montant;Devise;Statut;EmailConfirmation;Date'];
      for (const p of payments) {
        lines.push(
          `${p.provider_reference};${p.user_name};${p.plan_name};${p.amount_cents};${p.currency};${p.status};${p.email_sent_at || ''};${p.created_at}`,
        );
      }
      res.setHeader('Content-Type', 'text/csv; charset=utf-8');
      res.setHeader('Content-Disposition', 'attachment; filename="paiements-prodige-finance.csv"');
      res.send(lines.join('\n'));
    } catch (e) {
      next(e);
    }
  });

  router.get('/plans', async (_req, res, next) => {
    try {
      const plans = await store.listAllPlans();
      res.json({ plans });
    } catch (e) {
      next(e);
    }
  });

  router.patch('/plans/:id', validateBody(updatePlanSchema), async (req, res, next) => {
    try {
      const updated = await store.updatePlan(req.params.id, req.validatedBody);
      if (!updated) return res.status(404).json({ error: 'Produit introuvable' });
      await store.appendAudit({
        adminId: req.admin.sub,
        action: 'update_plan_price',
        target: req.params.id,
        details: req.validatedBody,
        ipAddress: req.ip,
      });
      return res.json({ plan: updated });
    } catch (e) {
      return next(e);
    }
  });

  router.get('/treasury', async (_req, res, next) => {
    try {
      const summary = await store.getTreasurySummary();
      res.json(summary);
    } catch (e) {
      next(e);
    }
  });

  router.post('/treasury/withdraw', validateBody(withdrawSchema), async (req, res, next) => {
    try {
      if (!maishaPay) {
        return res.status(503).json({ error: 'Service de décaissement indisponible' });
      }
      const { currentPassword, ...withdrawal } = req.validatedBody;
      if (!(await store.verifyAdminPassword(currentPassword))) {
        await store.appendAudit({
          adminId: req.admin.sub,
          action: 'admin_withdrawal_denied',
          target: withdrawal.destination,
          details: { reason: 'bad_password', amountCents: withdrawal.amountCents },
          ipAddress: req.ip,
        });
        return res.status(403).json({ error: 'Mot de passe incorrect : retrait annulé.', code: 'CURRENT_PASSWORD_REQUIRED' });
      }
      const cfg = await store.getAdminConfig();
      if (env.nodeEnv === 'production' && !cfg.otp_enabled) {
        return res.status(403).json({
          error: 'Activez l\'authentification OTP (Paramètres OTP) avant d\'effectuer des retraits.',
          code: 'OTP_REQUIRED_FOR_WITHDRAWAL',
        });
      }
      const result = await maishaPay.initiateAdminWithdrawal({
        adminEmail: req.admin.email,
        ...withdrawal,
      });
      return res.status(201).json(result);
    } catch (e) {
      return next(e);
    }
  });

  router.get('/audit', async (_req, res, next) => {
    try {
      const logs = await store.listAudit(150);
      res.json({ logs });
    } catch (e) {
      next(e);
    }
  });

  return router;
}
