import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Router } from 'express';
import { z } from 'zod';
import { validateBody } from '../middleware/security.js';

// Répertoire du module ; repli sur le dossier courant si le code est empaqueté
// (ex. Netlify Functions) et que import.meta.url n'est pas un chemin de fichier.
const __dirname = (() => {
  try {
    return path.dirname(fileURLToPath(import.meta.url));
  } catch {
    return process.cwd();
  }
})();
const DOWNLOADS_DIR = path.resolve(__dirname, '../../../website/downloads');
const MANIFEST_FILE = path.join(DOWNLOADS_DIR, 'manifest.json');

const contactSchema = z.object({
  name: z.string().min(2),
  email: z.string().email(),
  phone: z.string().optional(),
  subject: z.string().min(2),
  message: z.string().min(5),
});

export function createPublicRouter(store, brevoService) {
  const router = Router();

  router.get('/releases', (_req, res) => {
    if (!fs.existsSync(MANIFEST_FILE)) {
      return res.json({ version: '1.0.0', artifacts: {} });
    }
    const manifest = JSON.parse(fs.readFileSync(MANIFEST_FILE, 'utf8'));
    // Expose uniquement les paquets clients publics sur le site web
    const publicArtifacts = {};
    if (manifest.artifacts) {
      for (const key of ['clientWindows', 'clientAndroid']) {
        const art = manifest.artifacts[key];
        if (!art) continue;
        const clone = { ...art };
        // Lien absolu (GitHub Release) : la disponibilité vient du manifest généré par la CI.
        if (/^https?:\/\//.test(String(clone.downloadUrl || ''))) {
          publicArtifacts[key] = clone;
          continue;
        }
        const rel = String(clone.downloadUrl || '').replace(/^\/downloads\//, '');
        const abs = path.join(DOWNLOADS_DIR, rel);
        if (rel && fs.existsSync(abs)) {
          const stat = fs.statSync(abs);
          clone.available = true;
          clone.sizeBytes = stat.size;
        }
        publicArtifacts[key] = clone;
      }
    }
    return res.json({ ...manifest, artifacts: publicArtifacts });
  });

  router.post('/contact', validateBody(contactSchema), async (req, res, next) => {
    try {
      const { name, email, phone, subject, message } = req.validatedBody;
      await store.recordAnalyticsEvent({
        eventName: 'website_contact_submitted',
        platform: 'web',
        metadata: { name, email, subject },
      });

      if (brevoService?.isConfigured) {
        try {
          await brevoService.sendEmail({
            toEmail: email,
            toName: name,
            subject: `Confirmation de votre demande — Prodige Finance`,
            htmlContent: `<p>Bonjour ${name},</p><p>Nous avons bien reçu votre message concernant <strong>${subject}</strong>. Notre équipe vous répondra rapidement.</p>`,
            textContent: `Bonjour ${name}, nous avons bien reçu votre message (${subject}).`,
          });
        } catch {
          // Ne pas échouer le formulaire si l'e-mail client échoue
        }
      }

      res.status(201).json({ ok: true, receivedAt: new Date().toISOString(), phone: phone || null, messageLength: message.length });
    } catch (e) {
      next(e);
    }
  });

  return router;
}
