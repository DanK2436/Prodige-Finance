import jwt from 'jsonwebtoken';
import rateLimit from 'express-rate-limit';
import { env } from '../config/env.js';

// Sur Netlify, l'IP réelle du client est fournie par la plateforme dans
// x-nf-client-connection-ip (écrasé par Netlify, donc non falsifiable). Ailleurs,
// on garde req.ip (configuré via « trust proxy »).
const onNetlify = Boolean(process.env.NETLIFY || process.env.AWS_LAMBDA_FUNCTION_NAME);

function clientKey(req) {
  const netlifyIp = onNetlify ? req.headers['x-nf-client-connection-ip'] : undefined;
  return String(netlifyIp || req.ip || req.socket?.remoteAddress || 'unknown');
}

const limiterDefaults = {
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: clientKey,
  // La clé est calculée par clientKey : inutile de valider req.ip / trust proxy.
  validate: { ip: false, trustProxy: false, xForwardedForHeader: false },
};

export const authRateLimiter = rateLimit({
  ...limiterDefaults,
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: { error: 'Trop de tentatives. Réessayez dans 15 minutes.' },
});

// Paiement public : chaque appel peut créer un compte client et contacter MaishaPay.
export const checkoutRateLimiter = rateLimit({
  ...limiterDefaults,
  windowMs: 15 * 60 * 1000,
  max: 12,
  message: { error: 'Trop de tentatives de paiement. Réessayez dans quelques minutes.' },
});

// Formulaire de contact : envoie un e-mail à chaque appel.
export const contactRateLimiter = rateLimit({
  ...limiterDefaults,
  windowMs: 60 * 60 * 1000,
  max: 5,
  message: { error: 'Trop de messages envoyés. Réessayez plus tard ou écrivez-nous directement.' },
});

export const apiRateLimiter = rateLimit({
  ...limiterDefaults,
  windowMs: 60 * 1000,
  max: 180,
});

export function validateBody(schema) {
  return (req, res, next) => {
    const result = schema.safeParse(req.body);
    if (!result.success) {
      return res.status(400).json({
        error: 'Données invalides',
        details: result.error.issues.map((i) => ({ path: i.path.join('.'), message: i.message })),
      });
    }
    req.validatedBody = result.data;
    return next();
  };
}

function bearerToken(req) {
  const auth = req.headers.authorization || '';
  return auth.startsWith('Bearer ') ? auth.slice(7) : null;
}

/**
 * Utilisateur correspondant au jeton (Supabase, ou JWT local hors Supabase), sinon null.
 * Hors Supabase uniquement, « demo-user:<id> » est accepté pour les essais locaux.
 */
export async function resolveUserFromToken(store, token) {
  if (!token) return null;
  if (!env.hasSupabase && token.startsWith('demo-user:')) {
    return { id: token.slice('demo-user:'.length) };
  }
  try {
    if (env.hasSupabase) {
      const { data, error } = await store.client.auth.getUser(token);
      if (error || !data?.user) return null;
      return { id: data.user.id, email: data.user.email };
    }
    // HS256 uniquement : un jeton de licence (RS256) ne doit jamais servir de session utilisateur.
    const decoded = jwt.verify(token, env.licenseJwtSecret, { algorithms: ['HS256'] });
    return decoded?.sub ? { id: decoded.sub } : null;
  } catch {
    return null;
  }
}

export function requireUserAuth(store) {
  return async (req, res, next) => {
    const token = bearerToken(req);
    if (!token) {
      return res.status(401).json({ error: 'Authentification requise' });
    }
    const user = await resolveUserFromToken(store, token);
    if (!user) return res.status(401).json({ error: 'Session expirée ou invalide' });
    req.user = user;
    return next();
  };
}

/** Comme requireUserAuth, mais laisse passer les requêtes anonymes (req.user = null). */
export function optionalUserAuth(store) {
  return async (req, _res, next) => {
    req.user = await resolveUserFromToken(store, bearerToken(req));
    return next();
  };
}

export function requireAdminAuth(req, res, next) {
  const cookieToken = req.cookies?.pf_admin_session;
  const headerToken = (req.headers.authorization || '').startsWith('Bearer ')
    ? req.headers.authorization.slice(7)
    : null;
  const token = cookieToken || headerToken;

  if (!token) {
    return res.status(401).json({ error: 'Session administrateur requise' });
  }

  try {
    const decoded = jwt.verify(token, env.adminJwtSecret);
    if (!decoded.isAdmin) {
      return res.status(403).json({ error: 'Accès interdit' });
    }
    req.admin = decoded;
    return next();
  } catch {
    return res.status(401).json({ error: 'Session administrateur expirée' });
  }
}
