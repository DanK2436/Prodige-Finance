import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { createClient } from '@supabase/supabase-js';
import { env } from '../config/env.js';

const DATA_DIR = path.resolve(process.cwd(), 'data');
const LOCAL_DB_FILE = path.join(DATA_DIR, 'local-store.json');

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `scrypt$${salt}$${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || !storedHash.startsWith('scrypt$')) return false;
  const [, salt, expectedHex] = storedHash.split('$');
  if (!salt || !expectedHex) return false;
  const actual = crypto.scryptSync(password, salt, 64);
  const expected = Buffer.from(expectedHex, 'hex');
  return actual.length === expected.length && crypto.timingSafeEqual(actual, expected);
}

/** Configuration admin de départ (mot de passe = DEFAULT_ADMIN_PASSWORD, OTP désactivé). */
function createInitialAdminConfig() {
  return {
    otp_enabled: false,
    email: env.defaultAdminEmail.trim().toLowerCase(),
    otp_email: env.defaultAdminEmail.trim().toLowerCase(),
    password_hash: hashPassword(env.defaultAdminPassword),
    otp_channel: 'email', // 'email' | 'totp' | 'both'
    totp_secret: '',
    pending_otp_setup: null,
    failed_login_count: 0,
    locked_until: null,
    updated_at: null,
  };
}

// Verrouillage de la console admin après échecs répétés (mot de passe ou OTP).
export const ADMIN_MAX_FAILED_LOGINS = 5;
export const ADMIN_LOCK_MINUTES = 15;

/**
 * Méthodes de configuration admin communes aux deux stockages. Chaque stockage
 * fournit getAdminConfig() et patchAdminConfig(mutator) ; tout le reste est partagé,
 * pour que le comportement soit identique en local et sur Supabase.
 */
const adminConfigMethods = {
  async prepareOtpSettings({ otpEmail, otpChannel }) {
    let result;
    await this.patchAdminConfig((cfg) => {
      const totpSecret = cfg.totp_secret || generateBase32Secret();
      const targetOtpEmail = (otpEmail || cfg.otp_email || cfg.email).trim().toLowerCase();
      cfg.pending_otp_setup = {
        otp_email: targetOtpEmail,
        otp_channel: otpChannel,
        totp_secret: totpSecret,
        created_at: new Date().toISOString(),
      };
      result = {
        email: cfg.email,
        otpEmail: targetOtpEmail,
        otpChannel,
        totpSecret,
        otpauthUri: `otpauth://totp/Prodige%20Finance:${encodeURIComponent(targetOtpEmail)}?secret=${totpSecret}&issuer=Prodige%20Finance`,
      };
    });
    return result;
  },

  async confirmOtpSettings() {
    const current = await this.getAdminConfig();
    if (!current.pending_otp_setup) return null;
    return this.patchAdminConfig((cfg) => {
      const pending = cfg.pending_otp_setup;
      cfg.otp_enabled = true;
      cfg.otp_email = pending.otp_email;
      cfg.otp_channel = pending.otp_channel;
      cfg.totp_secret = pending.totp_secret;
      cfg.pending_otp_setup = null;
    });
  },

  async updateAdminSettings({ email, otpEmail, password, otpChannel, otpEnabled, regenerateTotp = false }) {
    return this.patchAdminConfig((cfg) => {
      if (email) cfg.email = email.trim().toLowerCase();
      if (otpEmail) cfg.otp_email = otpEmail.trim().toLowerCase();
      if (password) cfg.password_hash = hashPassword(password);
      if (otpChannel) cfg.otp_channel = otpChannel;
      if (typeof otpEnabled === 'boolean') cfg.otp_enabled = otpEnabled;
      if (regenerateTotp || ((otpChannel === 'totp' || otpChannel === 'both') && !cfg.totp_secret)) {
        cfg.totp_secret = generateBase32Secret();
      }
    });
  },

  async verifyAdminPassword(password) {
    const cfg = await this.getAdminConfig();
    return verifyPassword(password, cfg.password_hash);
  },

  /** Date de fin de verrouillage si la console est verrouillée, sinon null. */
  async getAdminLock() {
    const cfg = await this.getAdminConfig();
    const until = cfg.locked_until ? new Date(cfg.locked_until) : null;
    return until && until > new Date() ? until : null;
  },

  /** Enregistre un échec ; verrouille après ADMIN_MAX_FAILED_LOGINS échecs consécutifs. */
  async registerAdminLoginFailure() {
    return this.patchAdminConfig((cfg) => {
      cfg.failed_login_count = (cfg.failed_login_count || 0) + 1;
      if (cfg.failed_login_count >= ADMIN_MAX_FAILED_LOGINS) {
        cfg.locked_until = new Date(Date.now() + ADMIN_LOCK_MINUTES * 60_000).toISOString();
        cfg.failed_login_count = 0;
      }
    });
  },

  async resetAdminLoginFailures() {
    const cfg = await this.getAdminConfig();
    if (!cfg.failed_login_count && !cfg.locked_until) return cfg;
    return this.patchAdminConfig((c) => {
      c.failed_login_count = 0;
      c.locked_until = null;
    });
  },
};

function hashOtp(code) {
  return crypto.createHash('sha256').update(String(code)).digest('hex');
}

function generateBase32Secret(bytes = 20) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const buf = crypto.randomBytes(bytes);
  let out = '';
  let bits = 0;
  let value = 0;
  for (const byte of buf) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += alphabet[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += alphabet[(value << (5 - bits)) & 31];
  return out;
}

const DEFAULT_PLANS = [
  {
    id: 'trial_14d',
    name: 'Essai gratuit 14 jours',
    description: 'Accès complet pendant 14 jours sur 1 appareil.',
    duration_days: 14,
    price_cents: 0,
    currency: 'CDF',
    max_devices: 1,
    active: true,
  },
  {
    id: 'monthly',
    name: 'Mensuel',
    description: 'Toutes les fonctionnalités pour 30 jours sur 2 appareils.',
    duration_days: 30,
    price_cents: 35000,
    currency: 'CDF',
    max_devices: 2,
    active: true,
  },
  {
    id: 'annual',
    name: 'Abonnement Annuel',
    description: 'Toutes les fonctionnalités pour 365 jours sur 3 appareils (2 mois offerts).',
    duration_days: 365,
    price_cents: 350000,
    currency: 'CDF',
    max_devices: 3,
    active: true,
  },
  {
    id: 'full_software',
    name: 'Logiciel Complet (Licence perpétuelle)',
    description: 'Acquisition complète du logiciel Prodige Finance pour 5 appareils.',
    duration_days: 36500,
    price_cents: 950000,
    currency: 'CDF',
    max_devices: 5,
    active: true,
  },
];

function createInitialLocalState() {
  const now = new Date();
  const addDays = (d) => new Date(now.getTime() + d * 86_400_000).toISOString();
  const subDays = (d) => new Date(now.getTime() - d * 86_400_000).toISOString();

  return {
    plans: DEFAULT_PLANS.map((p) => ({ ...p })),
    profiles: [
      {
        id: '11111111-1111-4111-8111-111111111111',
        email: 'mwamba@prodigefinance.cd',
        full_name: 'Jean-Paul Mwamba',
        phone: '+243 812 345 678',
        company_name: 'Éts. Mwamba & Fils',
        status: 'active',
        created_at: subDays(22),
      },
      {
        id: '22222222-2222-4222-8222-222222222222',
        email: 'grace@clinique-espoir.cd',
        full_name: 'Grâce Kabila',
        phone: '+243 998 112 233',
        company_name: 'Clinique Espoir',
        status: 'active',
        created_at: subDays(8),
      },
    ],
    licenses: [
      {
        id: 'aaaa1111-1111-4111-8111-111111111111',
        user_id: '11111111-1111-4111-8111-111111111111',
        plan_id: 'annual',
        status: 'active',
        starts_at: subDays(20),
        expires_at: addDays(345),
        created_at: subDays(20),
      },
      {
        id: 'bbbb2222-2222-4222-8222-222222222222',
        user_id: '22222222-2222-4222-8222-222222222222',
        plan_id: 'trial_14d',
        status: 'trial',
        starts_at: subDays(8),
        expires_at: addDays(6),
        created_at: subDays(8),
      },
    ],
    devices: [
      {
        id: 'dev-1',
        user_id: '11111111-1111-4111-8111-111111111111',
        license_id: 'aaaa1111-1111-4111-8111-111111111111',
        device_fingerprint: 'win-mwamba-01',
        platform: 'windows',
        last_seen: now.toISOString(),
      },
    ],
    payments: [
      {
        id: 'pay-1',
        user_id: '11111111-1111-4111-8111-111111111111',
        plan_id: 'annual',
        provider: 'maishapay',
        provider_reference: 'MP-2026-0001',
        amount_cents: 350000,
        currency: 'CDF',
        status: 'paid',
        created_at: subDays(20),
        paid_at: subDays(20),
      },
    ],
    analytics_events: [
      {
        id: 'evt-1',
        user_id: '11111111-1111-4111-8111-111111111111',
        event_name: 'app_open',
        platform: 'windows',
        app_version: '1.0.0',
        metadata: {},
        created_at: subDays(1),
      },
      {
        id: 'evt-2',
        user_id: '22222222-2222-4222-8222-222222222222',
        event_name: 'invoice_created',
        platform: 'android',
        app_version: '1.0.0',
        metadata: { currency: 'CDF' },
        created_at: subDays(0),
      },
    ],
    admin_config: createInitialAdminConfig(),
    admin_otp_codes: [],
    admin_withdrawals: [],
    trial_devices: [],
    admin_audit: [
      {
        id: 1,
        admin_id: 'system',
        action: 'bootstrap_server',
        target: 'system',
        details: { mode: 'local-demo' },
        created_at: subDays(20),
      },
    ],
  };
}

export class LocalStore {
  constructor(persistToDisk = true) {
    this.persistToDisk = persistToDisk;
    this.state = this._load();
  }

  _load() {
    if (this.persistToDisk && fs.existsSync(LOCAL_DB_FILE)) {
      try {
        const parsed = JSON.parse(fs.readFileSync(LOCAL_DB_FILE, 'utf8'));
        if (!parsed.admin_config) parsed.admin_config = createInitialLocalState().admin_config;
        if (!parsed.admin_otp_codes) parsed.admin_otp_codes = [];
        if (!parsed.admin_withdrawals) parsed.admin_withdrawals = [];
        if (!parsed.trial_devices) parsed.trial_devices = [];
        if (!parsed.analytics_events) parsed.analytics_events = [];
        return parsed;
      } catch (err) {
        // Ne jamais écraser silencieusement des données illisibles : on les met de côté.
        const backup = `${LOCAL_DB_FILE}.corrupt-${Date.now()}`;
        try {
          fs.renameSync(LOCAL_DB_FILE, backup);
        } catch {
          // ignore
        }
        console.error(`Stockage local illisible (${err.message}) : copie conservée dans ${backup}`);
      }
    }
    const fresh = createInitialLocalState();
    this._save(fresh);
    return fresh;
  }

  _save(state = this.state) {
    if (!this.persistToDisk) return;
    if (!fs.existsSync(DATA_DIR)) fs.mkdirSync(DATA_DIR, { recursive: true });
    // Écriture atomique : fichier temporaire puis renommage. Un arrêt brutal en pleine
    // écriture ne laisse jamais un JSON tronqué (qui ferait repartir sur un état vierge).
    const tmpFile = `${LOCAL_DB_FILE}.${process.pid}.tmp`;
    fs.writeFileSync(tmpFile, JSON.stringify(state, null, 2), 'utf8');
    fs.renameSync(tmpFile, LOCAL_DB_FILE);
  }

  async listPlans() {
    return this.state.plans.filter((p) => p.active);
  }

  async listAllPlans() {
    return this.state.plans.map((p) => ({ ...p }));
  }

  async getPlan(planId) {
    return this.state.plans.find((p) => p.id === planId) || null;
  }

  async updatePlan(planId, patch) {
    const plan = this.state.plans.find((p) => p.id === planId);
    if (!plan) return null;
    if (patch.name !== undefined) plan.name = patch.name;
    if (patch.description !== undefined) plan.description = patch.description;
    if (patch.price_cents !== undefined) plan.price_cents = Number(patch.price_cents);
    if (patch.duration_days !== undefined) plan.duration_days = Number(patch.duration_days);
    if (patch.max_devices !== undefined) plan.max_devices = Number(patch.max_devices);
    if (patch.currency !== undefined) plan.currency = String(patch.currency).toUpperCase();
    if (typeof patch.active === 'boolean') plan.active = patch.active;
    this._save();
    return { ...plan };
  }

  async getProfile(userId) {
    return this.state.profiles.find((u) => u.id === userId) || null;
  }

  async ensureCustomerProfile({ email, fullName, phone }) {
    const cleanEmail = String(email || '').trim().toLowerCase();
    let existing = cleanEmail
      ? this.state.profiles.find((u) => String(u.email || '').toLowerCase() === cleanEmail)
      : null;
    if (existing) {
      if (phone && !existing.phone) existing.phone = phone;
      if (fullName && !existing.full_name) existing.full_name = fullName;
      this._save();
      return existing;
    }
    const created = {
      id: crypto.randomUUID(),
      email: cleanEmail,
      full_name: fullName || cleanEmail.split('@')[0] || 'Client Prodige Finance',
      phone: phone || null,
      company_name: '',
      status: 'active',
      created_at: new Date().toISOString(),
    };
    this.state.profiles.unshift(created);
    this._save();
    return created;
  }

  async listProfiles(query = '') {
    const q = query.trim().toLowerCase();
    return this.state.profiles.filter(
      (u) =>
        !q ||
        u.full_name.toLowerCase().includes(q) ||
        (u.email || '').toLowerCase().includes(q) ||
        (u.company_name || '').toLowerCase().includes(q),
    );
  }

  async updateProfileStatus(userId, status) {
    const p = this.state.profiles.find((u) => u.id === userId);
    if (!p) return null;
    p.status = status;
    this._save();
    return p;
  }

  async getLatestLicenseForUser(userId) {
    const list = this.state.licenses
      .filter((l) => l.user_id === userId)
      .sort((a, b) => new Date(b.expires_at) - new Date(a.expires_at));
    return list[0] || null;
  }

  async listLicenses() {
    return this.state.licenses.map((l) => {
      const user = this.state.profiles.find((u) => u.id === l.user_id);
      const plan = this.state.plans.find((p) => p.id === l.plan_id);
      const devices = this.state.devices.filter((d) => d.license_id === l.id);
      return {
        ...l,
        user_name: user?.full_name || l.user_id,
        company_name: user?.company_name || '',
        plan_name: plan?.name || l.plan_id,
        devices_count: devices.length,
        max_devices: plan?.max_devices || 1,
      };
    });
  }

  async registerOrCheckDevice({ userId, licenseId, deviceFingerprint, platform, maxDevices }) {
    const existing = this.state.devices.find(
      (d) => d.license_id === licenseId && d.device_fingerprint === deviceFingerprint,
    );
    if (existing) {
      existing.last_seen = new Date().toISOString();
      this._save();
      return { allowed: true, device: existing };
    }
    const currentDevices = this.state.devices.filter((d) => d.license_id === licenseId);
    if (currentDevices.length >= maxDevices) {
      return { allowed: false, reason: 'DEVICE_LIMIT_REACHED' };
    }
    const device = {
      id: crypto.randomUUID(),
      user_id: userId,
      license_id: licenseId,
      device_fingerprint: deviceFingerprint,
      platform: platform || 'unknown',
      last_seen: new Date().toISOString(),
    };
    this.state.devices.push(device);
    this._save();
    return { allowed: true, device };
  }

  /**
   * Réserve l'essai gratuit de cet appareil pour ce compte (une seule fois par appareil).
   * Renvoie allowed=false si l'appareil a déjà servi à l'essai d'un AUTRE compte.
   */
  async listTrialDevices() {
    const list = [...(this.state.trial_devices || [])].sort((a, b) => new Date(b.created_at) - new Date(a.created_at));
    return list.map((t) => {
      const user = this.state.profiles.find((u) => u.id === t.user_id);
      return { ...t, user_name: user?.full_name || '', user_email: user?.email || '' };
    });
  }

  async releaseTrialDevice(deviceFingerprint) {
    const list = this.state.trial_devices || [];
    const idx = list.findIndex((t) => t.device_fingerprint === deviceFingerprint);
    if (idx === -1) return false;
    list.splice(idx, 1);
    this._save();
    return true;
  }

  async claimTrialDevice({ deviceFingerprint, userId, platform }) {
    if (!this.state.trial_devices) this.state.trial_devices = [];
    const existing = this.state.trial_devices.find((t) => t.device_fingerprint === deviceFingerprint);
    if (existing) return { allowed: existing.user_id === userId, ownerUserId: existing.user_id };
    this.state.trial_devices.push({
      device_fingerprint: deviceFingerprint,
      user_id: userId,
      platform: platform || 'unknown',
      created_at: new Date().toISOString(),
    });
    this._save();
    return { allowed: true, ownerUserId: userId };
  }

  async releaseDevice(deviceId) {
    const idx = this.state.devices.findIndex((d) => d.id === deviceId);
    if (idx === -1) return false;
    this.state.devices.splice(idx, 1);
    this._save();
    return true;
  }

  async activateOrExtendLicense({ userId, planId, durationDays, status = 'active' }) {
    const now = new Date();
    let lic = await this.getLatestLicenseForUser(userId);
    const baseDate = lic && new Date(lic.expires_at) > now ? new Date(lic.expires_at) : now;
    const expiresAt = new Date(baseDate.getTime() + durationDays * 86_400_000).toISOString();

    if (!lic) {
      lic = {
        id: crypto.randomUUID(),
        user_id: userId,
        plan_id: planId,
        status,
        starts_at: now.toISOString(),
        expires_at: expiresAt,
        created_at: now.toISOString(),
      };
      this.state.licenses.push(lic);
    } else {
      lic.plan_id = planId;
      lic.status = status;
      lic.expires_at = expiresAt;
    }
    this._save();
    return lic;
  }

  async setLicenseStatus(licenseId, status) {
    const lic = this.state.licenses.find((l) => l.id === licenseId);
    if (!lic) return null;
    lic.status = status;
    this._save();
    return lic;
  }

  async extendLicenseDays(licenseId, days) {
    const lic = this.state.licenses.find((l) => l.id === licenseId);
    if (!lic) return null;
    const base = new Date(lic.expires_at) > new Date() ? new Date(lic.expires_at) : new Date();
    lic.expires_at = new Date(base.getTime() + days * 86_400_000).toISOString();
    if (lic.status === 'expired') lic.status = 'active';
    this._save();
    return lic;
  }

  async createPayment({ userId, planId, providerReference, amountCents, currency }) {
    const payment = {
      id: crypto.randomUUID(),
      user_id: userId,
      plan_id: planId,
      provider: 'maishapay',
      provider_reference: providerReference,
      amount_cents: amountCents,
      currency,
      status: 'pending',
      raw_response: null,
      email_sent_at: null,
      created_at: new Date().toISOString(),
      paid_at: null,
    };
    this.state.payments.unshift(payment);
    this._save();
    return payment;
  }

  async getPaymentByReference(ref) {
    return this.state.payments.find((p) => p.provider_reference === ref) || null;
  }

  async updatePayment(id, patch) {
    const p = this.state.payments.find((item) => item.id === id);
    if (!p) return null;
    Object.assign(p, patch);
    this._save();
    return p;
  }

  async listPayments() {
    return this.state.payments.map((p) => {
      const user = this.state.profiles.find((u) => u.id === p.user_id);
      const plan = this.state.plans.find((pl) => pl.id === p.plan_id);
      return {
        ...p,
        user_name: user?.full_name || p.user_id,
        plan_name: plan?.name || p.plan_id,
      };
    });
  }

  // ---- Analytique utilisateurs ----
  async recordAnalyticsEvent({ userId = null, eventName, platform = 'unknown', appVersion = '1.0.0', metadata = {} }) {
    const evt = {
      id: crypto.randomUUID(),
      user_id: userId,
      event_name: eventName,
      platform,
      app_version: appVersion,
      metadata,
      created_at: new Date().toISOString(),
    };
    this.state.analytics_events.unshift(evt);
    if (this.state.analytics_events.length > 1000) {
      this.state.analytics_events.length = 1000;
    }
    this._save();
    return evt;
  }

  async getAnalyticsSummary() {
    const now = Date.now();
    const last7d = now - 7 * 86_400_000;
    const events7d = this.state.analytics_events.filter((e) => new Date(e.created_at).getTime() >= last7d);
    const activeUserIds = new Set(events7d.map((e) => e.user_id).filter(Boolean));
    const byPlatform = {};
    const byEvent = {};
    for (const e of events7d) {
      const plat = e.platform || 'unknown';
      byPlatform[plat] = (byPlatform[plat] || 0) + 1;
      byEvent[e.event_name] = (byEvent[e.event_name] || 0) + 1;
    }
    const trialCount = this.state.licenses.filter((l) => l.status === 'trial').length;
    const paidCount = this.state.licenses.filter((l) => l.status === 'active').length;
    return {
      activeUsers7d: activeUserIds.size,
      totalEvents7d: events7d.length,
      trialCount,
      paidSubscriptionsCount: paidCount,
      conversionRatePercent:
        trialCount + paidCount === 0 ? 0 : Math.round((paidCount / (trialCount + paidCount)) * 100),
      byPlatform,
      byEvent,
      recentEvents: this.state.analytics_events.slice(0, 25),
    };
  }

  // ---- Paramétrage & OTP Admin (activé depuis les paramètres après 1ère connexion) ----
  async getAdminConfig() {
    const cfg = this.state.admin_config;
    if (cfg.failed_login_count === undefined) cfg.failed_login_count = 0;
    if (cfg.locked_until === undefined) cfg.locked_until = null;
    return cfg;
  }

  async patchAdminConfig(mutator) {
    const cfg = this.state.admin_config;
    mutator(cfg);
    cfg.updated_at = new Date().toISOString();
    this._save();
    return cfg;
  }

  async issueEmailOtp(email, ttlMinutes = 10) {
    const cleanEmail = email.trim().toLowerCase();
    const code = String(crypto.randomInt(100000, 999999));
    const entry = {
      id: crypto.randomUUID(),
      email: cleanEmail,
      code_hash: hashOtp(code),
      channel: 'email',
      attempts: 0,
      expires_at: new Date(Date.now() + ttlMinutes * 60_000).toISOString(),
      used_at: null,
      created_at: new Date().toISOString(),
    };
    this.state.admin_otp_codes.unshift(entry);
    this._save();
    return code;
  }

  async verifyEmailOtp(email, code) {
    const cleanEmail = email.trim().toLowerCase();
    const cleanCode = String(code || '').trim();
    const latest = this.state.admin_otp_codes.find(
      (o) => o.email === cleanEmail && !o.used_at,
    );
    if (!latest) return { ok: false, reason: 'NO_OTP_PENDING' };
    if (new Date(latest.expires_at) < new Date()) return { ok: false, reason: 'OTP_EXPIRED' };
    if (latest.attempts >= 5) return { ok: false, reason: 'TOO_MANY_ATTEMPTS' };

    latest.attempts += 1;
    const match = hashOtp(cleanCode) === latest.code_hash;
    if (!match) {
      this._save();
      return { ok: false, reason: 'INVALID_OTP' };
    }
    latest.used_at = new Date().toISOString();
    this._save();
    return { ok: true };
  }

  async appendAudit({ adminId, action, target, details = {}, ipAddress = null }) {
    const entry = {
      id: (this.state.admin_audit[0]?.id || this.state.admin_audit.length) + 1,
      admin_id: adminId,
      action,
      target,
      details,
      ip_address: ipAddress,
      created_at: new Date().toISOString(),
    };
    this.state.admin_audit.unshift(entry);
    this._save();
    return entry;
  }

  async listAudit(limit = 100) {
    return this.state.admin_audit.slice(0, limit);
  }

  async createWithdrawal({
    adminEmail,
    provider,
    channel,
    destination,
    accountName,
    amountCents,
    currency = 'CDF',
    status = 'completed',
    providerReference,
    rawResponse = null,
  }) {
    const entry = {
      id: crypto.randomUUID(),
      admin_email: adminEmail,
      provider,
      channel,
      destination,
      account_name: accountName || '',
      amount_cents: Number(amountCents),
      currency: String(currency || 'CDF').toUpperCase(),
      status,
      provider_reference: providerReference,
      raw_response: rawResponse,
      created_at: new Date().toISOString(),
      completed_at: status === 'completed' ? new Date().toISOString() : null,
    };
    this.state.admin_withdrawals.unshift(entry);
    this._save();
    return entry;
  }

  async listWithdrawals() {
    return [...(this.state.admin_withdrawals || [])];
  }

  async getTreasurySummary() {
    const byCurrency = {
      CDF: { collectedCents: 0, withdrawnCents: 0, availableCents: 0 },
    };
    const ensureCur = (c) => {
      const code = String(c || 'CDF').toUpperCase();
      if (!byCurrency[code]) {
        byCurrency[code] = { collectedCents: 0, withdrawnCents: 0, availableCents: 0 };
      }
      return byCurrency[code];
    };

    const paidPayments = this.state.payments.filter((p) => p.status === 'paid');
    for (const p of paidPayments) {
      ensureCur(p.currency).collectedCents += Number(p.amount_cents || 0);
    }

    const withdrawals = await this.listWithdrawals();
    for (const w of withdrawals) {
      if (w.status !== 'failed') {
        ensureCur(w.currency).withdrawnCents += Number(w.amount_cents || 0);
      }
    }

    for (const bucket of Object.values(byCurrency)) {
      bucket.availableCents = Math.max(0, bucket.collectedCents - bucket.withdrawnCents);
    }

    return {
      byCurrency,
      withdrawals: withdrawals.slice(0, 50),
      recentPaidPayments: paidPayments.slice(0, 20),
    };
  }
}

export class SupabaseStore {
  constructor(url, serviceRoleKey) {
    this.client = createClient(url, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
  }

  async listPlans() {
    const { data, error } = await this.client.from('plans').select('*').eq('active', true);
    if (error) throw error;
    const rows = data || [];
    const existingIds = new Set(rows.map((p) => p.id));
    const missing = DEFAULT_PLANS.filter((p) => !existingIds.has(p.id));
    if (missing.length > 0) {
      await this.client.from('plans').upsert(missing, { onConflict: 'id' });
      return [...rows, ...missing];
    }
    return rows;
  }

  async listAllPlans() {
    const { data, error } = await this.client.from('plans').select('*').order('price_cents', { ascending: true });
    if (error) throw error;
    const rows = data || [];
    const existingIds = new Set(rows.map((p) => p.id));
    const missing = DEFAULT_PLANS.filter((p) => !existingIds.has(p.id));
    if (missing.length > 0) {
      await this.client.from('plans').upsert(missing, { onConflict: 'id' });
      return [...rows, ...missing];
    }
    return rows;
  }

  async getPlan(planId) {
    const { data } = await this.client.from('plans').select('*').eq('id', planId).maybeSingle();
    if (data) return data;
    const fallback = DEFAULT_PLANS.find((p) => p.id === planId);
    if (fallback) {
      await this.client.from('plans').upsert(fallback, { onConflict: 'id' });
      return fallback;
    }
    return null;
  }

  async updatePlan(planId, patch) {
    const cleanPatch = {};
    if (patch.name !== undefined) cleanPatch.name = patch.name;
    if (patch.description !== undefined) cleanPatch.description = patch.description;
    if (patch.price_cents !== undefined) cleanPatch.price_cents = Number(patch.price_cents);
    if (patch.duration_days !== undefined) cleanPatch.duration_days = Number(patch.duration_days);
    if (patch.max_devices !== undefined) cleanPatch.max_devices = Number(patch.max_devices);
    if (patch.currency !== undefined) cleanPatch.currency = String(patch.currency).toUpperCase();
    if (typeof patch.active === 'boolean') cleanPatch.active = patch.active;

    await this.getPlan(planId);
    const { data, error } = await this.client
      .from('plans')
      .update(cleanPatch)
      .eq('id', planId)
      .select()
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async getProfile(userId) {
    const { data } = await this.client.from('profiles').select('*').eq('id', userId).maybeSingle();
    return data;
  }

  async ensureCustomerProfile({ email, fullName, phone }) {
    const cleanEmail = String(email || '').trim().toLowerCase();
    const displayName = fullName || cleanEmail.split('@')[0] || 'Client Prodige Finance';

    let userId = await this._findUserIdByEmail(cleanEmail);
    if (!userId) {
      const { data: created, error } = await this.client.auth.admin.createUser({
        email: cleanEmail,
        email_confirm: true,
        user_metadata: { full_name: displayName, phone: phone || '' },
      });
      if (error) {
        // Course entre deux paiements simultanés : le compte vient d'être créé.
        userId = await this._findUserIdByEmail(cleanEmail);
        if (!userId) throw error;
      } else {
        userId = created.user.id;
      }
    }

    // Profil créé s'il manque, jamais écrasé : un paiement ne doit ni renommer le client
    // ni réactiver un compte suspendu.
    await this.client
      .from('profiles')
      .upsert({ id: userId, full_name: displayName, phone: phone || null }, { onConflict: 'id', ignoreDuplicates: true });
    const { data: profile } = await this.client.from('profiles').select('*').eq('id', userId).maybeSingle();

    return {
      ...(profile || { id: userId, full_name: displayName, phone: phone || null }),
      email: cleanEmail,
    };
  }

  /** Identifiant du compte Supabase pour cet e-mail (fonction SQL de la migration 005). */
  async _findUserIdByEmail(email) {
    const { data, error } = await this.client.rpc('get_user_id_by_email', { p_email: email });
    if (!error) return data || null;
    // Migration 005 absente : parcours paginé de secours.
    for (let page = 1; page <= 50; page += 1) {
      const { data: listed, error: listError } = await this.client.auth.admin.listUsers({ page, perPage: 1000 });
      if (listError) throw listError;
      const users = listed?.users || [];
      const found = users.find((u) => String(u.email || '').toLowerCase() === email);
      if (found) return found.id;
      if (users.length < 1000) break;
    }
    return null;
  }

  async listProfiles(query = '') {
    let req = this.client.from('profiles').select('*').order('created_at', { ascending: false });
    // Caractères réservés de la syntaxe de filtre PostgREST retirés de la recherche.
    const safe = query.trim().replace(/[,()*%\\"':.]/g, ' ').trim();
    if (safe) {
      req = req.or(`full_name.ilike.%${safe}%,company_name.ilike.%${safe}%`);
    }
    const { data, error } = await req;
    if (error) throw error;
    return data || [];
  }

  async updateProfileStatus(userId, status) {
    const { data, error } = await this.client
      .from('profiles')
      .update({ status })
      .eq('id', userId)
      .select()
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async getLatestLicenseForUser(userId) {
    const { data } = await this.client
      .from('licenses')
      .select('*')
      .eq('user_id', userId)
      .order('expires_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    return data;
  }

  async listLicenses() {
    const { data, error } = await this.client
      .from('licenses')
      .select('*, profiles(full_name, company_name), plans(name, max_devices)')
      .order('created_at', { ascending: false });
    if (error) throw error;
    return (data || []).map((l) => ({
      ...l,
      user_name: l.profiles?.full_name || l.user_id,
      company_name: l.profiles?.company_name || '',
      plan_name: l.plans?.name || l.plan_id,
      max_devices: l.plans?.max_devices || 1,
    }));
  }

  async registerOrCheckDevice({ userId, licenseId, deviceFingerprint, platform, maxDevices }) {
    const { data: existing } = await this.client
      .from('devices')
      .select('*')
      .eq('license_id', licenseId)
      .eq('device_fingerprint', deviceFingerprint)
      .maybeSingle();

    if (existing) {
      await this.client
        .from('devices')
        .update({ last_seen: new Date().toISOString() })
        .eq('id', existing.id);
      return { allowed: true, device: existing };
    }

    const { count } = await this.client
      .from('devices')
      .select('id', { count: 'exact', head: true })
      .eq('license_id', licenseId);

    if ((count || 0) >= maxDevices) {
      return { allowed: false, reason: 'DEVICE_LIMIT_REACHED' };
    }

    const { data: inserted, error } = await this.client
      .from('devices')
      .insert({
        user_id: userId,
        license_id: licenseId,
        device_fingerprint: deviceFingerprint,
        platform: platform || 'unknown',
      })
      .select()
      .single();
    if (error) throw error;
    return { allowed: true, device: inserted };
  }

  async listTrialDevices() {
    const { data, error } = await this.client
      .from('trial_devices')
      .select('device_fingerprint, user_id, platform, created_at')
      .order('created_at', { ascending: false })
      .limit(500);
    if (error) throw error;
    const ids = [...new Set((data || []).map((t) => t.user_id))];
    let profiles = [];
    if (ids.length > 0) {
      const res = await this.client.from('profiles').select('id, full_name').in('id', ids);
      profiles = res.data || [];
    }
    return (data || []).map((t) => ({
      ...t,
      user_name: profiles.find((p) => p.id === t.user_id)?.full_name || '',
      user_email: '',
    }));
  }

  async releaseTrialDevice(deviceFingerprint) {
    const { data, error } = await this.client
      .from('trial_devices')
      .delete()
      .eq('device_fingerprint', deviceFingerprint)
      .select('device_fingerprint');
    if (error) throw error;
    return (data || []).length > 0;
  }

  async claimTrialDevice({ deviceFingerprint, userId, platform }) {
    // Insertion idempotente : en cas de course entre deux requêtes, la 1re l'emporte.
    const { error: insertError } = await this.client
      .from('trial_devices')
      .upsert(
        { device_fingerprint: deviceFingerprint, user_id: userId, platform: platform || 'unknown' },
        { onConflict: 'device_fingerprint', ignoreDuplicates: true },
      );
    if (insertError) throw insertError;
    const { data, error } = await this.client
      .from('trial_devices')
      .select('user_id')
      .eq('device_fingerprint', deviceFingerprint)
      .single();
    if (error) throw error;
    return { allowed: data.user_id === userId, ownerUserId: data.user_id };
  }

  async releaseDevice(deviceId) {
    const { error } = await this.client.from('devices').delete().eq('id', deviceId);
    return !error;
  }

  async activateOrExtendLicense({ userId, planId, durationDays, status = 'active' }) {
    const now = new Date();
    const current = await this.getLatestLicenseForUser(userId);
    const base = current && new Date(current.expires_at) > now ? new Date(current.expires_at) : now;
    const expiresAt = new Date(base.getTime() + durationDays * 86_400_000).toISOString();

    if (!current) {
      const { data, error } = await this.client
        .from('licenses')
        .insert({
          user_id: userId,
          plan_id: planId,
          status,
          starts_at: now.toISOString(),
          expires_at: expiresAt,
        })
        .select()
        .single();
      if (error) throw error;
      return data;
    }

    const { data, error } = await this.client
      .from('licenses')
      .update({ plan_id: planId, status, expires_at: expiresAt })
      .eq('id', current.id)
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async setLicenseStatus(licenseId, status) {
    const { data, error } = await this.client
      .from('licenses')
      .update({ status })
      .eq('id', licenseId)
      .select()
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async extendLicenseDays(licenseId, days) {
    const { data: lic } = await this.client.from('licenses').select('*').eq('id', licenseId).maybeSingle();
    if (!lic) return null;
    const base = new Date(lic.expires_at) > new Date() ? new Date(lic.expires_at) : new Date();
    const expiresAt = new Date(base.getTime() + days * 86_400_000).toISOString();
    const { data } = await this.client
      .from('licenses')
      .update({ expires_at: expiresAt, status: lic.status === 'expired' ? 'active' : lic.status })
      .eq('id', licenseId)
      .select()
      .single();
    return data;
  }

  async createPayment({ userId, planId, providerReference, amountCents, currency }) {
    const { data, error } = await this.client
      .from('payments')
      .insert({
        user_id: userId,
        plan_id: planId,
        provider: 'maishapay',
        provider_reference: providerReference,
        amount_cents: amountCents,
        currency,
        status: 'pending',
      })
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async getPaymentByReference(ref) {
    const { data } = await this.client
      .from('payments')
      .select('*')
      .eq('provider_reference', ref)
      .maybeSingle();
    return data;
  }

  async updatePayment(id, patch) {
    const { data, error } = await this.client
      .from('payments')
      .update(patch)
      .eq('id', id)
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async listPayments() {
    const { data, error } = await this.client
      .from('payments')
      .select('*, profiles(full_name), plans(name)')
      .order('created_at', { ascending: false });
    if (error) throw error;
    return (data || []).map((p) => ({
      ...p,
      user_name: p.profiles?.full_name || p.user_id,
      plan_name: p.plans?.name || p.plan_id,
    }));
  }

  async recordAnalyticsEvent({ userId = null, eventName, platform = 'unknown', appVersion = '1.0.0', metadata = {} }) {
    const { data, error } = await this.client
      .from('analytics_events')
      .insert({
        user_id: userId,
        event_name: eventName,
        platform,
        app_version: appVersion,
        metadata,
      })
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async getAnalyticsSummary() {
    const since = new Date(Date.now() - 7 * 86_400_000).toISOString();
    const [{ data: events }, { data: licenses }] = await Promise.all([
      this.client
        .from('analytics_events')
        .select('*')
        .gte('created_at', since)
        .order('created_at', { ascending: false })
        .limit(200),
      this.client.from('licenses').select('status'),
    ]);

    const list = events || [];
    const activeUserIds = new Set(list.map((e) => e.user_id).filter(Boolean));
    const byPlatform = {};
    const byEvent = {};
    for (const e of list) {
      const plat = e.platform || 'unknown';
      byPlatform[plat] = (byPlatform[plat] || 0) + 1;
      byEvent[e.event_name] = (byEvent[e.event_name] || 0) + 1;
    }
    const licList = licenses || [];
    const trialCount = licList.filter((l) => l.status === 'trial').length;
    const paidCount = licList.filter((l) => l.status === 'active').length;
    return {
      activeUsers7d: activeUserIds.size,
      totalEvents7d: list.length,
      trialCount,
      paidSubscriptionsCount: paidCount,
      conversionRatePercent:
        trialCount + paidCount === 0 ? 0 : Math.round((paidCount / (trialCount + paidCount)) * 100),
      byPlatform,
      byEvent,
      recentEvents: list.slice(0, 25),
    };
  }

  // Configuration admin : ligne unique de public.admin_settings (migration 005).
  async getAdminConfig() {
    const { data, error } = await this.client.from('admin_settings').select('config').eq('id', 1).maybeSingle();
    if (error) throw error;
    if (data?.config) return { failed_login_count: 0, locked_until: null, ...data.config };
    // Première utilisation : création de la configuration par défaut (une seule fois).
    const { error: insertError } = await this.client
      .from('admin_settings')
      .upsert({ id: 1, config: createInitialAdminConfig() }, { onConflict: 'id', ignoreDuplicates: true });
    if (insertError) throw insertError;
    const again = await this.client.from('admin_settings').select('config').eq('id', 1).single();
    if (again.error) throw again.error;
    return again.data.config;
  }

  async patchAdminConfig(mutator) {
    const cfg = await this.getAdminConfig();
    mutator(cfg);
    cfg.updated_at = new Date().toISOString();
    const { error } = await this.client
      .from('admin_settings')
      .upsert({ id: 1, config: cfg, updated_at: cfg.updated_at }, { onConflict: 'id' });
    if (error) throw error;
    return cfg;
  }

  async issueEmailOtp(email, ttlMinutes = 10) {
    const code = String(crypto.randomInt(100000, 999999));
    const { error } = await this.client.from('admin_otp_codes').insert({
      email: email.trim().toLowerCase(),
      code_hash: hashOtp(code),
      channel: 'email',
      expires_at: new Date(Date.now() + ttlMinutes * 60_000).toISOString(),
    });
    if (error) throw error;
    return code;
  }

  async verifyEmailOtp(email, code) {
    const cleanEmail = email.trim().toLowerCase();
    const cleanCode = String(code || '').trim();
    const { data: latest, error } = await this.client
      .from('admin_otp_codes')
      .select('*')
      .eq('email', cleanEmail)
      .is('used_at', null)
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (error) throw error;
    if (!latest) return { ok: false, reason: 'NO_OTP_PENDING' };
    if (new Date(latest.expires_at) < new Date()) return { ok: false, reason: 'OTP_EXPIRED' };
    if (latest.attempts >= 5) return { ok: false, reason: 'TOO_MANY_ATTEMPTS' };

    const match = hashOtp(cleanCode) === latest.code_hash;
    const patch = match
      ? { attempts: latest.attempts + 1, used_at: new Date().toISOString() }
      : { attempts: latest.attempts + 1 };
    const { error: updateError } = await this.client.from('admin_otp_codes').update(patch).eq('id', latest.id);
    if (updateError) throw updateError;
    return match ? { ok: true } : { ok: false, reason: 'INVALID_OTP' };
  }

  async appendAudit({ adminId, action, target, details = {}, ipAddress = null }) {
    const { data, error } = await this.client
      .from('admin_audit')
      .insert({ admin_id: adminId, action, target, details, ip_address: ipAddress })
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async listAudit(limit = 100) {
    const { data, error } = await this.client
      .from('admin_audit')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(limit);
    if (error) throw error;
    return data || [];
  }

  async createWithdrawal(args) {
    const { data, error } = await this.client
      .from('admin_withdrawals')
      .insert({
        admin_email: args.adminEmail,
        provider: args.provider,
        channel: args.channel,
        destination: args.destination,
        account_name: args.accountName || '',
        amount_cents: Number(args.amountCents),
        currency: String(args.currency || 'CDF').toUpperCase(),
        status: args.status || 'completed',
        provider_reference: args.providerReference,
        raw_response: args.rawResponse || null,
        completed_at: args.status === 'completed' ? new Date().toISOString() : null,
      })
      .select()
      .single();
    if (error) throw error;
    return data;
  }

  async listWithdrawals() {
    const { data, error } = await this.client
      .from('admin_withdrawals')
      .select('*')
      .order('created_at', { ascending: false });
    if (error) throw error;
    return data || [];
  }

  async getTreasurySummary() {
    const byCurrency = {
      CDF: { collectedCents: 0, withdrawnCents: 0, availableCents: 0 },
    };
    const ensureCur = (c) => {
      const code = String(c || 'CDF').toUpperCase();
      if (!byCurrency[code]) {
        byCurrency[code] = { collectedCents: 0, withdrawnCents: 0, availableCents: 0 };
      }
      return byCurrency[code];
    };

    const payments = await this.listPayments();
    const paidPayments = payments.filter((p) => p.status === 'paid');
    for (const p of paidPayments) {
      ensureCur(p.currency).collectedCents += Number(p.amount_cents || 0);
    }

    const withdrawals = await this.listWithdrawals();
    for (const w of withdrawals) {
      if (w.status !== 'failed') {
        ensureCur(w.currency).withdrawnCents += Number(w.amount_cents || 0);
      }
    }

    for (const bucket of Object.values(byCurrency)) {
      bucket.availableCents = Math.max(0, bucket.collectedCents - bucket.withdrawnCents);
    }

    return {
      byCurrency,
      withdrawals: withdrawals.slice(0, 50),
      recentPaidPayments: paidPayments.slice(0, 20),
    };
  }
}

Object.assign(LocalStore.prototype, adminConfigMethods);
Object.assign(SupabaseStore.prototype, adminConfigMethods);

// Netlify Functions / Lambda : système de fichiers en lecture seule, pas de persistance locale.
const SERVERLESS = Boolean(process.env.NETLIFY || process.env.AWS_LAMBDA_FUNCTION_NAME);

export function createStore({ persistLocal = !SERVERLESS } = {}) {
  if (env.hasSupabase) {
    return new SupabaseStore(env.supabaseUrl, env.supabaseServiceKey);
  }
  return new LocalStore(persistLocal);
}
