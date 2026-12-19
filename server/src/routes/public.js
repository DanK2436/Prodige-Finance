import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../config/env.js';
import { contactRateLimiter, validateBody } from '../middleware/security.js';
import { escapeHtml } from '../services/brevoService.js';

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
  name: z.string().trim().min(2).max(120),
  email: z.string().trim().email().max(200),
  phone: z.string().trim().max(40).optional(),
  subject: z.string().trim().min(2).max(160),
  message: z.string().trim().min(5).max(5000),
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

  router.post('/contact', contactRateLimiter, validateBody(contactSchema), async (req, res, next) => {
    try {
      const { name, email, phone, subject, message } = req.validatedBody;
      await store.recordAnalyticsEvent({
        eventName: 'website_contact_submitted',
        platform: 'web',
        metadata: { name, email, subject },
      });

      let delivered = false;
      if (brevoService?.isConfigured) {
        // 1. Le message part à l'équipe (avant, il n'était transmis à personne).
        const cfg = typeof store.getAdminConfig === 'function' ? await store.getAdminConfig().catch(() => null) : null;
        const inbox = env.contactInboxEmail || cfg?.otp_email || cfg?.email || env.brevoSenderEmail;
        try {
          const result = await brevoService.sendEmail({
            toEmail: inbox,
            toName: 'Équipe Prodige Finance',
            replyTo: { email, name },
            subject: `Site web — ${subject}`.slice(0, 180),
            htmlContent:
              `<p><strong>${escapeHtml(name)}</strong> (${escapeHtml(email)}${phone ? `, ${escapeHtml(phone)}` : ''}) a écrit :</p>` +
              `<p><strong>${escapeHtml(subject)}</strong></p>` +
              `<p style="white-space:pre-wrap">${escapeHtml(message)}</p>`,
            textContent: `${name} <${email}>${phone ? ` (${phone})` : ''}\n${subject}\n\n${message}`,
          });
          delivered = Boolean(result?.delivered);
        } catch {
          delivered = false;
        }

        // 2. Accusé de réception : texte fixe, sans reprendre le contenu saisi
        //    (sinon le formulaire servirait à envoyer des e-mails arbitraires en notre nom).
        try {
          await brevoService.sendEmail({
            toEmail: email,
            toName: name,
            subject: 'Nous avons bien reçu votre message — Prodige Finance',
            htmlContent: '<p>Bonjour,</p><p>Nous avons bien reçu votre message. Notre équipe vous répondra rapidement.</p><p>Prodige Finance</p>',
            textContent: 'Bonjour, nous avons bien reçu votre message. Notre équipe vous répondra rapidement. Prodige Finance',
          });
        } catch {
          // L'accusé de réception est facultatif.
        }
      }

      res.status(201).json({ ok: true, delivered, receivedAt: new Date().toISOString() });
    } catch (e) {
      next(e);
    }
  });

  return router;
}
