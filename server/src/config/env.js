import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import dotenv from 'dotenv';

dotenv.config();

function decodeBrevoKey(raw) {
  const val = String(raw || '').trim();
  if (!val) return '';
  if (val.startsWith('xkeysib-')) return val;
  try {
    const decoded = Buffer.from(val, 'base64').toString('utf8');
    const parsed = JSON.parse(decoded);
    if (parsed && typeof parsed.api_key === 'string') {
      return parsed.api_key.trim();
    }
  } catch {
    // Non-base64 / non-JSON: return raw string
  }
  return val;
}

function loadApiEnvFile() {
  if (process.env.DISABLE_API_ENV === 'true') return {};
  const candidates = [
    path.resolve(process.cwd(), '../API.env'),
    path.resolve(process.cwd(), 'API.env'),
  ];
  const filePath = candidates.find((p) => fs.existsSync(p));
  if (!filePath) return {};

  const content = fs.readFileSync(filePath, 'utf8');
  const lines = content.split(/\r?\n/);
  const extracted = {};

  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line) continue;
    const lower = line.toLowerCase();
    const colonIdx = line.indexOf(':');
    if (colonIdx === -1) continue;
    const value = line.slice(colonIdx + 1).trim();
    if (!value) continue;

    if (lower.startsWith('clé public') || lower.startsWith('cle public')) {
      extracted.maishapayPublicKey = value;
    } else if (lower.startsWith('clé secrète') || lower.startsWith('cle secrete')) {
      extracted.maishapaySecretKey = value;
    } else if (lower.startsWith('url')) {
      extracted.supabaseUrl = value;
    } else if (lower.startsWith('public key')) {
      extracted.supabaseAnonKey = value;
    } else if (lower.startsWith('secret key')) {
      extracted.supabaseServiceKey = value;
    } else if (lower.startsWith('clé api') || lower.startsWith('cle api')) {
      extracted.brevoApiKey = decodeBrevoKey(value);
    }
  }
  return extracted;
}

const apiEnv = loadApiEnvFile();

/**
 * Accepte une clé privée en PEM brut, PEM avec des "\\n" échappés, PEM encodé en base64,
 * ou DER PKCS#8 en base64 sans en-têtes (forme la plus courte : utile car Netlify limite
 * l'ensemble des variables d'environnement d'une fonction à 4 Ko).
 */
export function normalizePem(raw) {
  const val = String(raw || '').trim();
  if (!val) return '';
  if (val.includes('-----BEGIN')) return val.replace(/\\n/g, '\n');
  try {
    const bytes = Buffer.from(val, 'base64');
    const decoded = bytes.toString('utf8');
    if (decoded.includes('-----BEGIN')) return decoded.trim();
    // DER : séquence ASN.1 (0x30) d'au moins quelques centaines d'octets
    if (bytes.length > 300 && bytes[0] === 0x30) {
      const body = bytes.toString('base64').match(/.{1,64}/g).join('\n');
      return `-----BEGIN PRIVATE KEY-----\n${body}\n-----END PRIVATE KEY-----`;
    }
  } catch {
    // ignore
  }
  return val;
}

const maishapayPublicKey = process.env.MAISHAPAY_PUBLIC_KEY || apiEnv.maishapayPublicKey || '';
const maishapaySecretKey = process.env.MAISHAPAY_SECRET_KEY || apiEnv.maishapaySecretKey || '';
const detectedLive = maishapayPublicKey.startsWith('MP-LIVEPK-') && maishapaySecretKey.startsWith('MP-LIVESK-');

export const env = {
  port: Number(process.env.PORT || 4000),
  nodeEnv: process.env.NODE_ENV || 'development',
  // Sur Netlify, URL (adresse du site) sert de valeur par défaut.
  corsOrigin: process.env.CORS_ORIGIN || process.env.URL || 'http://localhost:4000',
  /** Liste des origines autorisées (CORS_ORIGIN accepte plusieurs valeurs séparées par des virgules). */
  get corsOrigins() {
    return this.corsOrigin.split(',').map((o) => o.trim()).filter(Boolean);
  },
  publicBaseUrl:
    process.env.PUBLIC_BASE_URL || process.env.URL || `http://localhost:${process.env.PORT || 4000}`,
  /** Origine du site vitrine s'il est hébergé ailleurs que l'API (ex. GitHub Pages). Vide = même origine. */
  publicSiteUrl: String(process.env.PUBLIC_SITE_URL || '').replace(/\/+$/, ''),

  supabaseUrl: process.env.SUPABASE_URL || apiEnv.supabaseUrl || '',
  supabaseAnonKey: process.env.SUPABASE_ANON_KEY || apiEnv.supabaseAnonKey || '',
  supabaseServiceKey: process.env.SUPABASE_SERVICE_ROLE_KEY || apiEnv.supabaseServiceKey || '',
  get hasSupabase() {
    return Boolean(this.supabaseUrl && this.supabaseServiceKey);
  },

  licenseJwtSecret:
    process.env.LICENSE_JWT_SECRET || 'prodige-dev-license-secret-32-bytes-minimum',
  adminJwtSecret:
    process.env.ADMIN_JWT_SECRET || 'prodige-dev-admin-secret-32-bytes-minimum',
  /** Clé privée RSA (PEM) signant les jetons de licence en RS256. Générée en mémoire hors production. */
  licensePrivateKeyPem: normalizePem(process.env.LICENSE_JWT_PRIVATE_KEY),
  /** Autorise explicitement le stockage JSON local en production (déconseillé). */
  allowLocalStore: process.env.ALLOW_LOCAL_STORE === 'true',

  maishapayPublicKey,
  maishapaySecretKey,
  maishapayGatewayMode:
    process.env.MAISHAPAY_GATEWAY_MODE !== undefined
      ? Number(process.env.MAISHAPAY_GATEWAY_MODE)
      : (detectedLive ? 1 : 0),
  maishapayCheckoutUrl:
    process.env.MAISHAPAY_CHECKOUT_URL ||
    'https://marchand.maishapay.online/payment/vers1.0/merchant/checkout',
  maishapayRestUrl:
    process.env.MAISHAPAY_REST_URL ||
    'https://marchand.maishapay.online/api/payment/rest/vers1.0/merchant',
  maishapayV2CardUrl:
    process.env.MAISHAPAY_V2_CARD_URL ||
    'https://marchand.maishapay.online/api/collect/v3/store/card',
  maishapayV2MobileMoneyUrl:
    process.env.MAISHAPAY_V2_MOMO_URL ||
    'https://marchand.maishapay.online/api/collect/v2/store/mobileMoney',
  maishapayV2CheckUrl:
    process.env.MAISHAPAY_V2_CHECK_URL ||
    'https://marchand.maishapay.online/api/transaction/rest/v2/check',
  maishapayB2cUrl:
    process.env.MAISHAPAY_B2C_URL ||
    'https://marchand.maishapay.online/api/b2c/transfer',
  maishapayWebhookSecret: process.env.MAISHAPAY_WEBHOOK_SECRET || '',
  maishapaySandbox:
    process.env.MAISHAPAY_SANDBOX !== undefined
      ? process.env.MAISHAPAY_SANDBOX === 'true'
      : !detectedLive,
  get hasMaishaPay() {
    return Boolean(this.maishapayPublicKey && this.maishapaySecretKey);
  },

  brevoApiKey: decodeBrevoKey(process.env.BREVO_API_KEY || apiEnv.brevoApiKey || ''),
  brevoSenderEmail: process.env.BREVO_SENDER_EMAIL || 'no-reply@prodigefinance.cd',
  brevoSenderName: process.env.BREVO_SENDER_NAME || 'Prodige Finance',
  get hasBrevo() {
    return Boolean(this.brevoApiKey);
  },

  /** Boîte qui reçoit les messages du formulaire de contact du site. */
  contactInboxEmail: process.env.CONTACT_INBOX_EMAIL || '',
  defaultAdminEmail: process.env.DEFAULT_ADMIN_EMAIL || 'prodige@finance.com',
  defaultAdminPassword: process.env.DEFAULT_ADMIN_PASSWORD || 'ProdigeFin2026',
};

// Valeurs publiques (dépôt Git, .env.example) : jamais acceptables en production.
const KNOWN_INSECURE_VALUES = new Set([
  'prodige-dev-license-secret-32-bytes-minimum',
  'prodige-dev-admin-secret-32-bytes-minimum',
  'change-this-dev-license-secret-at-least-32-chars',
  'change-this-dev-admin-secret-at-least-32-chars',
  'ProdigeFin2026',
]);

/**
 * Vérifie la configuration avant le démarrage en production.
 * Renvoie la liste des problèmes (vide si tout est correct).
 */
export function findProductionConfigErrors(
  source = process.env,
  {
    hasSupabase = env.hasSupabase,
    // Paiements vérifiés auprès de l'API MaishaPay (clés réelles, hors sandbox)
    remoteVerification = env.hasMaishaPay && !env.maishapaySandbox,
  } = {},
) {
  if ((source.NODE_ENV || 'development') !== 'production') return [];
  const errors = [];

  const privateKeyPem = normalizePem(source.LICENSE_JWT_PRIVATE_KEY);
  if (!privateKeyPem) {
    errors.push('LICENSE_JWT_PRIVATE_KEY est obligatoire (clé RSA signant les licences, voir npm run license-keys).');
  } else {
    try {
      const key = crypto.createPrivateKey(privateKeyPem);
      const bits = key.asymmetricKeyDetails?.modulusLength || 0;
      if (key.asymmetricKeyType !== 'rsa' || bits < 2048) {
        errors.push('LICENSE_JWT_PRIVATE_KEY doit être une clé RSA d\'au moins 2048 bits.');
      }
    } catch {
      errors.push('LICENSE_JWT_PRIVATE_KEY n\'est pas une clé privée PEM valide.');
    }
  }

  if (!hasSupabase && source.ALLOW_LOCAL_STORE !== 'true') {
    errors.push('Supabase n\'est pas configuré : le stockage JSON local n\'est pas fait pour la production (ALLOW_LOCAL_STORE=true pour forcer).');
  }

  for (const name of ['LICENSE_JWT_SECRET', 'ADMIN_JWT_SECRET']) {
    const value = source[name] || '';
    if (!value) errors.push(`${name} est obligatoire.`);
    else if (KNOWN_INSECURE_VALUES.has(value)) errors.push(`${name} utilise une valeur par défaut publique.`);
    else if (Buffer.byteLength(value, 'utf8') < 32) errors.push(`${name} doit faire au moins 32 octets.`);
  }
  if (source.LICENSE_JWT_SECRET && source.LICENSE_JWT_SECRET === source.ADMIN_JWT_SECRET) {
    errors.push('LICENSE_JWT_SECRET et ADMIN_JWT_SECRET doivent être différents.');
  }

  const adminPassword = source.DEFAULT_ADMIN_PASSWORD || '';
  if (!adminPassword) errors.push('DEFAULT_ADMIN_PASSWORD est obligatoire.');
  else if (KNOWN_INSECURE_VALUES.has(adminPassword)) errors.push('DEFAULT_ADMIN_PASSWORD utilise une valeur par défaut publique.');
  else if (adminPassword.length < 12) errors.push('DEFAULT_ADMIN_PASSWORD doit faire au moins 12 caractères.');

  // Un webhook doit être soit signé (secret partagé), soit revérifié auprès de MaishaPay.
  if (!source.MAISHAPAY_WEBHOOK_SECRET && !remoteVerification) {
    errors.push(
      'Webhooks MaishaPay non authentifiables : définir MAISHAPAY_WEBHOOK_SECRET, ou les clés MaishaPay réelles (hors sandbox) pour revérifier chaque paiement.',
    );
  }

  return errors;
}

export function assertProductionConfig(source = process.env) {
  const errors = findProductionConfigErrors(source);
  if (errors.length > 0) {
    throw new Error(
      `Configuration de production invalide :\n- ${errors.join('\n- ')}`,
    );
  }
}
