# Guide de déploiement & Checklist de production — Prodige Finance

Ce document complète le **Lot 8** du plan de livraison (`Lot1_Documentation/lot1/09_plan_des_lots.md`).

---

## 1. Configuration Supabase (Production)

1. Créer un nouveau projet Supabase (région la plus proche de vos utilisateurs).
2. Exécuter dans l'éditeur SQL :
   - [`supabase/001_schema_and_rls.sql`](./supabase/001_schema_and_rls.sql)
   - [`supabase/002_seed_plans.sql`](./supabase/002_seed_plans.sql)
   - [`supabase/003_treasury_withdrawals.sql`](./supabase/003_treasury_withdrawals.sql)
   - [`supabase/004_trial_devices.sql`](./supabase/004_trial_devices.sql) — essai gratuit unique par appareil (**obligatoire** : sans cette table, la vérification de licence échoue pour les comptes en essai)
   - [`supabase/005_admin_settings_and_hardening.sql`](./supabase/005_admin_settings_and_hardening.sql) — configuration de la console admin stockée en base (**obligatoire** sur Netlify, sinon la connexion admin échoue), profils clients protégés (un client ne peut plus modifier son statut), recherche de compte par e-mail pour le paiement public
3. Vérifier dans **Authentication → Policies** que RLS est actif sur toutes les tables (`profiles`, `plans`, `licenses`, `devices`, `payments`, `admin_users`, `admin_audit`, `backups`).
4. Créer le bucket Storage **privé** `backups` avec règle : `bucket_id = 'backups' AND (storage.foldername(name))[1] = auth.uid()::text`.
5. Console admin : rien à créer à la main. À la première connexion, l'identifiant est `DEFAULT_ADMIN_EMAIL` et le mot de passe `DEFAULT_ADMIN_PASSWORD`. Ensuite, dans l'app admin → **Paramètres OTP** : activez l'OTP, puis changez le mot de passe (carte « Mot de passe administrateur »). Les retraits de trésorerie exigent l'OTP activé et le mot de passe à chaque opération ; la console se verrouille 15 min après 5 échecs de connexion.

---

## 2. Hébergement Netlify (site + API) — configuration actuelle

- **Site** : https://prodigefinance.netlify.app/website/ (seul le dossier `website/` est publié)
- **API** : https://prodigefinance.netlify.app/api/… (Netlify Function `server/netlify/functions/api.mjs`, qui exécute l'app Express)
- Tout est décrit dans [`netlify.toml`](./netlify.toml) ; Netlify redéploie à chaque push sur `main`.

**Variables d'environnement à définir dans Netlify** (Site configuration → Environment variables, portée *Functions*). Les variables de `netlify.toml` ne sont pas transmises aux fonctions.

| Variable | Valeur |
|---|---|
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY` | Projet Supabase (obligatoire : pas de stockage local sur Netlify) |
| `LICENSE_JWT_PRIVATE_KEY` | Ligne correspondante de `packaging/keystore/CREDENTIALS.txt` (forme courte DER base64, ~1,6 Ko) |
| `LICENSE_JWT_SECRET`, `ADMIN_JWT_SECRET` | Deux secrets aléatoires distincts ≥ 32 octets |
| `DEFAULT_ADMIN_PASSWORD` | ≥ 12 caractères |
| `MAISHAPAY_PUBLIC_KEY`, `MAISHAPAY_SECRET_KEY` | Clés MaishaPay réelles ; `MAISHAPAY_SANDBOX=false` en réel |
| `MAISHAPAY_WEBHOOK_SECRET` | Facultatif avec des clés réelles : chaque paiement est de toute façon revérifié auprès de l'API MaishaPay (statut, montant, devise, référence). Obligatoire en sandbox. |
| `BREVO_API_KEY` | E-mails (OTP admin, reçus, formulaire de contact) |
| `CONTACT_INBOX_EMAIL` | Boîte qui reçoit les messages du formulaire de contact (sinon : adresse OTP de l'admin) |
| `PUBLIC_BASE_URL` | `https://prodigefinance.netlify.app` |
| `CORS_ORIGIN` | `https://prodigefinance.netlify.app` (ajouter `,https://dank2436.github.io` si le site GitHub Pages est conservé) |

`NODE_ENV` vaut `production` par défaut dans la fonction. Tant qu'une variable obligatoire manque, l'API répond **503** et la liste des manques apparaît dans les logs de la fonction (Netlify → Logs → Functions → `api`).

Webhook MaishaPay à déclarer : `https://prodigefinance.netlify.app/api/webhooks/maishapay` (GET ou POST acceptés). Les URL de retour envoyées à MaishaPay sont construites à partir de `PUBLIC_BASE_URL`, jamais de l'adresse de la requête.

> Netlify limite à 4 Ko l'ensemble des variables d'environnement d'une fonction. Utilisez la forme courte de `LICENSE_JWT_PRIVATE_KEY` (DER base64) et n'ajoutez pas de variables inutiles.

---

## 2 bis. Alternative : serveur Node.js classique (`server/` + `website/`)

> La console d'administration est l'application Flutter `prodige_finance_admin/` (Windows et Android) ; il n'y a pas d'interface admin web.

1. Renseigner `server/.env` à partir de `server/.env.example` :
   - `NODE_ENV=production`
   - `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` (jamais exposée côté client)
   - `LICENSE_JWT_SECRET` & `ADMIN_JWT_SECRET` (secrets aléatoires distincts ≥ 32 octets, ex. `openssl rand -hex 32`)
   - `LICENSE_JWT_PRIVATE_KEY` : clé RSA signant les licences, générée une seule fois avec `npm run license-keys`. Conservez le fichier `.pem` en lieu sûr : changer de clé invalide les licences hors ligne déjà émises.
   - `DEFAULT_ADMIN_PASSWORD` (≥ 12 caractères, différent de la valeur d'exemple)
   - `MAISHAPAY_PUBLIC_KEY`, `MAISHAPAY_SECRET_KEY`, `MAISHAPAY_WEBHOOK_SECRET`, `MAISHAPAY_SANDBOX=false`
   - `CORS_ORIGIN=https://votre-domaine.com` (plusieurs origines séparées par des virgules si le site est sur GitHub Pages)
   - `PUBLIC_SITE_URL` si le site vitrine est hébergé ailleurs que l'API (ex. GitHub Pages)

   > En production (`NODE_ENV=production`), le serveur **refuse de démarrer** si l'un de ces secrets manque, utilise une valeur d'exemple, ou si Supabase n'est pas configuré (sauf `ALLOW_LOCAL_STORE=true`). Les webhooks MaishaPay non signés sont refusés.
2. Lancer :
   ```bash
   cd server
   npm ci --omit=dev
   npm test
   npm start
   ```
3. Placer un reverse-proxy HTTPS (Nginx / Caddy / Cloudflare) devant le port `4000` avec TLS 1.2+.
4. Configurer l'URL de webhook dans le tableau de bord MaishaPay :
   `https://api.votre-domaine.com/api/webhooks/maishapay`

---

## 3. Build de l'application Flutter (`prodige_finance_app/`)

> **Note Windows** : si le SDK Flutter est installé dans `C:\Program Files\...`, déplacez-le dans un dossier utilisateur (ex. `C:\src\flutter`) ou lancez votre terminal avec droits appropriés pour que `flutter.bat` puisse écrire son fichier de verrouillage.

1. Générer les dossiers plateformes si non encore créés :
   ```bash
   cd prodige_finance_app
   flutter create --org com.prodigefinance --platforms=android,windows .
   ```
2. Placer les logos PNG transparents dans `prodige_finance_app/assets/brand/` (les SVG vectoriels de marque sont déjà inclus).
3. Compiler les livrables de production :
   ```bash
   # Android (App Bundle obfusqué)
   flutter build appbundle --release --obfuscate --split-debug-info=build/symbols \
     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=... \
     --dart-define=API_BASE_URL=https://api.votre-domaine.com/api \
     --dart-define=LICENSE_PUBLIC_KEY_N=... \
     --dart-define=LICENSE_PUBLIC_KEY_E=AQAB

   # Windows Desktop
   flutter build windows --release \
     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=... \
     --dart-define=API_BASE_URL=https://api.votre-domaine.com/api \
     --dart-define=LICENSE_PUBLIC_KEY_N=... \
     --dart-define=LICENSE_PUBLIC_KEY_E=AQAB
   ```

   > `LICENSE_PUBLIC_KEY_N/E` sont affichées par `npm run license-keys` (et par `GET /api/license/public-key`). Elles ne sont pas secrètes. **Sans elles, une build release refuse toute licence**, car elle ne peut pas vérifier leur signature.

---

## 3 bis. Secrets GitHub Actions

| Secret | Rôle | Obligatoire |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` | Keystore de signature Android (stable d'une version à l'autre) | Oui |
| `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Alias et mot de passe de clé, si différents des valeurs par défaut | Non |
| `LICENSE_PUBLIC_KEY_N`, `LICENSE_PUBLIC_KEY_E` | Clé publique de vérification des licences, embarquée dans l'app client | Oui (`N`) |
| `API_BASE_URL` | URL de l'API (ex. `https://api.votre-domaine.com/api`), utilisée par les apps et par le site GitHub Pages | Recommandé |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Connexion Supabase de l'app client | Recommandé |

Les installeurs et APK sont publiés dans les **GitHub Releases** ; seul `website/downloads/manifest.json` (liens + SHA-256) est commité.

---

## 4. Checklist de mise en production

- [ ] RLS Supabase testée pour chaque table (lecture seule client sur `licenses` et `payments`)
- [ ] Webhook MaishaPay validé (succès, échec, rejeu idempotent, montant falsifié rejeté)
- [ ] Secrets `.env` absents du dépôt Git
- [ ] Builds Android & Windows compilés avec `--obfuscate` et `--dart-define` (dont `LICENSE_PUBLIC_KEY_N`)
- [ ] Clé privée de licence (`license_private_key.pem`) sauvegardée hors du dépôt
- [ ] Le serveur démarre en `NODE_ENV=production` sans erreur de configuration
- [ ] Sauvegarde / restauration JSON testée sur un poste vierge
- [ ] Compte administrateur protégé par mot de passe fort + 2FA TOTP activé
