// API Prodige Finance sur Netlify Functions.
// netlify.toml redirige /api/* vers cette fonction, qui exécute l'app Express du serveur.
// Le fichier est dans server/ pour que ses imports (express, serverless-http…) se
// résolvent depuis server/node_modules.
import serverless from 'serverless-http';

let handlerPromise;

async function createHandler() {
  // Sur Netlify, on est en production sauf indication contraire (le stockage
  // JSON local est impossible : système de fichiers en lecture seule).
  process.env.NODE_ENV ||= 'production';

  // Imports dynamiques : NODE_ENV doit être fixé avant le chargement de env.js.
  const { findProductionConfigErrors } = await import('../../src/config/env.js');
  const errors = findProductionConfigErrors();
  if (errors.length > 0) {
    // Les détails (noms de variables manquantes) vont dans les logs Netlify, pas dans la réponse.
    console.error(`Configuration de production invalide :\n- ${errors.join('\n- ')}`);
    return async () => ({
      statusCode: 503,
      headers: { 'content-type': 'application/json; charset=utf-8' },
      body: JSON.stringify({
        error: 'Configuration du serveur incomplète. Consultez les logs de la fonction sur Netlify.',
      }),
    });
  }

  const { buildApp } = await import('../../src/index.js');
  const app = buildApp();
  // Netlify est un proxy : l'IP client (limitation de débit) vient de X-Forwarded-For.
  app.set('trust proxy', 1);

  return serverless(app, {
    request(req) {
      // Appel direct /.netlify/functions/api/... : on remet le préfixe /api attendu par Express.
      req.url = req.url.replace(/^\/\.netlify\/functions\/api(?=\/|$)/, '/api');
    },
  });
}

export const handler = async (event, context) => {
  handlerPromise ||= createHandler();
  const handle = await handlerPromise;
  return handle(event, context);
};
