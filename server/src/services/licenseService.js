import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';

const ISSUER = 'prodige-finance-server';

let keyPair = null;

/**
 * Paire de clés RSA signant les jetons de licence (RS256).
 * L'app embarque uniquement la clé publique : elle peut vérifier un jeton hors ligne
 * sans pouvoir en fabriquer. Hors production, sans LICENSE_JWT_PRIVATE_KEY, une clé
 * éphémère est générée en mémoire (les jetons deviennent invalides au redémarrage).
 */
export function getLicenseKeyPair() {
  if (keyPair) return keyPair;

  let privateKey;
  if (env.licensePrivateKeyPem) {
    privateKey = crypto.createPrivateKey(env.licensePrivateKeyPem);
  } else {
    if (env.nodeEnv === 'production') {
      throw new Error('LICENSE_JWT_PRIVATE_KEY est obligatoire en production.');
    }
    ({ privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 }));
  }

  const publicKey = crypto.createPublicKey(privateKey);
  const jwk = publicKey.export({ format: 'jwk' });
  keyPair = {
    privateKey,
    publicKey,
    publicKeyPem: publicKey.export({ type: 'spki', format: 'pem' }),
    jwk: { kty: 'RSA', alg: 'RS256', use: 'sig', n: jwk.n, e: jwk.e },
    ephemeral: !env.licensePrivateKeyPem,
  };
  return keyPair;
}

export function signLicenseToken({ license, plan, deviceId }) {
  const payload = {
    sub: license.user_id,
    licenseId: license.id,
    planId: license.plan_id,
    planName: plan?.name || license.plan_id,
    status: license.status,
    maxDevices: plan?.max_devices || 1,
    deviceId: deviceId || null,
    startsAt: license.starts_at,
    expiresAt: license.expires_at,
  };

  return jwt.sign(payload, getLicenseKeyPair().privateKey, {
    algorithm: 'RS256',
    expiresIn: '7d',
    issuer: ISSUER,
  });
}

export function verifyLicenseToken(token) {
  return jwt.verify(token, getLicenseKeyPair().publicKey, {
    algorithms: ['RS256'],
    issuer: ISSUER,
  });
}
