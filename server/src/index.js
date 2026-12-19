import path from 'node:path';
import { fileURLToPath } from 'node:url';
import cookieParser from 'cookie-parser';
import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { assertProductionConfig, env } from './config/env.js';
import { createStore } from './db/store.js';
import { apiRateLimiter } from './middleware/security.js';
import { createAdminRouter } from './routes/admin.js';
import { createAnalyticsRouter } from './routes/analytics.js';
import { createLicenseRouter } from './routes/license.js';
import { createPaymentsRouter, createWebhooksRouter } from './routes/payments.js';
import { createPublicRouter } from './routes/public.js';
import { BrevoService } from './services/brevoService.js';
import { MaishaPayService } from './services/maishapayService.js';

// Répertoire du module ; repli sur le dossier courant si le code est empaqueté
// (ex. Netlify Functions) et que import.meta.url n'est pas un chemin de fichier.
const __dirname = (() => {
  try {
    return path.dirname(fileURLToPath(import.meta.url));
  } catch {
    return process.cwd();
  }
})();

export function buildApp({
  store = createStore(),
  brevoService = new BrevoService(),
  maishaPay,
} = {}) {
  const app = express();
  const paymentService = maishaPay || new MaishaPayService(store, { brevoService });

  app.use(
    helmet({
      contentSecurityPolicy: {
        directives: {
          defaultSrc: ["'self'"],
          scriptSrc: ["'self'"],
          styleSrc: ["'self'", "'unsafe-inline'"],
          imgSrc: ["'self'", 'data:'],
          frameSrc: ["'self'", 'https://marchand.maishapay.online'],
        },
      },
    }),
  );
  app.use(cors({ origin: env.corsOrigins, credentials: true }));
  app.use(cookieParser());
  app.use(
    express.json({
      verify: (req, _res, buf) => {
        req.rawBody = buf.toString('utf8');
      },
    }),
  );
  app.use('/api', apiRateLimiter);

  app.get('/api/health', (_req, res) => {
    res.json({
      status: 'ok',
      service: 'prodige-finance-server',
      integrations: {
        supabaseConnected: env.hasSupabase,
        maishapayConfigured: env.hasMaishaPay,
        maishapayMode: env.maishapayGatewayMode === 1 ? 'live' : 'sandbox',
        brevoConfigured: env.hasBrevo,
      },
      timestamp: new Date().toISOString(),
    });
  });

  app.use('/api/license', createLicenseRouter(store));
  app.use('/api/payments', createPaymentsRouter(store, paymentService));
  app.use('/api/webhooks', createWebhooksRouter(paymentService));
  app.use('/api/analytics', createAnalyticsRouter(store));
  app.use('/api/admin', createAdminRouter(store, brevoService, paymentService));
  app.use('/api', createPublicRouter(store, brevoService));

  // Site web vitrine + téléchargements des binaires compilés par GitHub Actions
  const websiteDir = path.resolve(__dirname, '../../website');
  app.use('/', express.static(websiteDir));

  app.use((err, _req, res, _next) => {
    const code = err.statusCode || 500;
    res.status(code).json({
      error: code >= 500 ? 'Erreur interne du serveur' : err.message,
    });
  });

  return app;
}

function isDirectRun() {
  try {
    return Boolean(process.argv[1]) && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
  } catch {
    return false;
  }
}

if (isDirectRun()) {
  try {
    assertProductionConfig();
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }
  if (env.nodeEnv === 'production' && env.maishapaySandbox) {
    console.warn('ATTENTION : MAISHAPAY_SANDBOX=true en production — les montants des webhooks ne sont pas revérifiés auprès de MaishaPay.');
  }
  const app = buildApp();
  app.listen(env.port, () => {
    console.log(`Prodige Finance server listening on http://localhost:${env.port}`);
    console.log(`Website & Downloads: http://localhost:${env.port}/`);
    console.log(`Supabase:            ${env.hasSupabase ? 'Connecté' : 'Mode démo local'}`);
    console.log(`MaishaPay:           ${env.hasMaishaPay ? (env.maishapayGatewayMode === 1 ? 'Live' : 'Sandbox') : 'Non configuré'}`);
    console.log(`Brevo:               ${env.hasBrevo ? 'Connecté' : 'Non configuré'}`);
  });
}
