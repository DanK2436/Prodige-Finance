import { Router } from 'express';
import { z } from 'zod';
import { optionalUserAuth, validateBody } from '../middleware/security.js';

const eventSchema = z.object({
  eventName: z.string().min(1).max(80),
  platform: z.string().max(40).optional(),
  appVersion: z.string().max(24).optional(),
  userId: z.string().uuid().optional().nullable(),
  metadata: z
    .record(z.unknown())
    .optional()
    .refine((m) => !m || (Object.keys(m).length <= 30 && JSON.stringify(m).length <= 2000), {
      message: 'Métadonnées trop volumineuses',
    }),
});

export function createAnalyticsRouter(store) {
  const router = Router();
  // L'utilisateur vient du jeton de session s'il y en a un, jamais du corps de la
  // requête : sinon n'importe qui pourrait attribuer des événements à un autre compte.
  router.post('/events', optionalUserAuth(store), validateBody(eventSchema), async (req, res, next) => {
    try {
      const evt = await store.recordAnalyticsEvent({ ...req.validatedBody, userId: req.user?.id || null });
      res.status(201).json({ ok: true, id: evt.id });
    } catch (e) {
      next(e);
    }
  });

  return router;
}
