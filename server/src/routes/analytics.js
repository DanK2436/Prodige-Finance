import { Router } from 'express';
import { z } from 'zod';
import { validateBody } from '../middleware/security.js';

const eventSchema = z.object({
  eventName: z.string().min(1).max(80),
  platform: z.string().max(40).optional(),
  appVersion: z.string().max(24).optional(),
  userId: z.string().uuid().optional().nullable(),
  metadata: z.record(z.unknown()).optional(),
});

export function createAnalyticsRouter(store) {
  const router = Router();

  router.post('/events', validateBody(eventSchema), async (req, res, next) => {
    try {
      const evt = await store.recordAnalyticsEvent(req.validatedBody);
      res.status(201).json({ ok: true, id: evt.id });
    } catch (e) {
      next(e);
    }
  });

  return router;
}
