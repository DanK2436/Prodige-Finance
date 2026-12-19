import { Router } from 'express';
import { getLicenseKeyPair, signLicenseToken } from '../services/licenseService.js';
import { requireUserAuth } from '../middleware/security.js';

export function createLicenseRouter(store) {
  const router = Router();

  // Clé publique de vérification des licences (aucun secret : à embarquer dans l'app).
  router.get('/public-key', (_req, res) => {
    const { jwk, publicKeyPem } = getLicenseKeyPair();
    res.json({ alg: 'RS256', jwk, pem: publicKeyPem });
  });

  router.get('/plans', async (_req, res, next) => {
    try {
      const plans = await store.listPlans();
      res.json({ plans });
    } catch (e) {
      next(e);
    }
  });

  router.get('/status', requireUserAuth(store), async (req, res, next) => {
    try {
      // Identifiant d'appareil obligatoire : sans lui, l'essai unique par appareil
      // et la limite d'appareils seraient contournables.
      const deviceId = String(req.query.deviceId || '').trim();
      if (deviceId.length < 8 || deviceId.length > 128) {
        return res.status(400).json({ error: 'Identifiant d\'appareil requis', code: 'DEVICE_ID_REQUIRED' });
      }
      const platform = String(req.query.platform || 'unknown');
      const profile = await store.getProfile(req.user.id);

      if (profile && profile.status === 'suspended') {
        return res.status(403).json({ error: 'Compte suspendu', status: 'suspended' });
      }

      const license = await store.getLatestLicenseForUser(req.user.id);
      if (!license) {
        return res.status(404).json({ error: 'Aucune licence trouvée' });
      }

      // Essai gratuit : une seule fois par appareil, tous comptes confondus.
      if (license.status === 'trial') {
        const claim = await store.claimTrialDevice({ deviceFingerprint: deviceId, userId: req.user.id, platform });
        if (!claim.allowed) {
          return res.status(403).json({
            error: 'L\'essai gratuit a déjà été utilisé sur cet appareil. Choisissez une offre pour continuer.',
            code: 'TRIAL_ALREADY_USED',
          });
        }
      }

      const plan = await store.getPlan(license.plan_id);
      const maxDevices = plan?.max_devices || 1;

      const deviceCheck = await store.registerOrCheckDevice({
        userId: req.user.id,
        licenseId: license.id,
        deviceFingerprint: deviceId,
        platform,
        maxDevices,
      });

      if (!deviceCheck.allowed) {
        return res.status(403).json({
          error: 'Nombre maximal d\'appareils atteint pour cette licence',
          code: deviceCheck.reason,
          maxDevices,
        });
      }

      const token = signLicenseToken({ license, plan, deviceId });
      return res.json({
        license,
        plan,
        token,
        serverTime: new Date().toISOString(),
      });
    } catch (e) {
      return next(e);
    }
  });

  return router;
}
