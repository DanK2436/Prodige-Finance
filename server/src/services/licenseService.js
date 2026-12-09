import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';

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

  return jwt.sign(payload, env.licenseJwtSecret, {
    algorithm: 'HS256',
    expiresIn: '7d',
    issuer: 'prodige-finance-server',
  });
}

export function verifyLicenseToken(token) {
  return jwt.verify(token, env.licenseJwtSecret, {
    issuer: 'prodige-finance-server',
  });
}
