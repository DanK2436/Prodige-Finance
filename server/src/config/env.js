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

const maishapayPublicKey = process.env.MAISHAPAY_PUBLIC_KEY || apiEnv.maishapayPublicKey || '';
const maishapaySecretKey = process.env.MAISHAPAY_SECRET_KEY || apiEnv.maishapaySecretKey || '';
const detectedLive = maishapayPublicKey.startsWith('MP-LIVEPK-') && maishapaySecretKey.startsWith('MP-LIVESK-');

export const env = {
  port: Number(process.env.PORT || 4000),
  nodeEnv: process.env.NODE_ENV || 'development',
  corsOrigin: process.env.CORS_ORIGIN || 'http://localhost:4000',
  publicBaseUrl: process.env.PUBLIC_BASE_URL || `http://localhost:${process.env.PORT || 4000}`,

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

  defaultAdminEmail: process.env.DEFAULT_ADMIN_EMAIL || 'prodige@finance.com',
  defaultAdminPassword: process.env.DEFAULT_ADMIN_PASSWORD || 'ProdigeFin2026',
};
