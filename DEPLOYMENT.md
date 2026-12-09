# Guide de déploiement & Checklist de production — Prodige Finance

Ce document complète le **Lot 8** du plan de livraison (`Lot1_Documentation/lot1/09_plan_des_lots.md`).

---

## 1. Configuration Supabase (Production)

1. Créer un nouveau projet Supabase (région la plus proche de vos utilisateurs).
2. Exécuter dans l'éditeur SQL :
   - [`supabase/001_schema_and_rls.sql`](./supabase/001_schema_and_rls.sql)
   - [`supabase/002_seed_plans.sql`](./supabase/002_seed_plans.sql)
3. Vérifier dans **Authentication → Policies** que RLS est actif sur toutes les tables (`profiles`, `plans`, `licenses`, `devices`, `payments`, `admin_users`, `admin_audit`, `backups`).
4. Créer le bucket Storage **privé** `backups` avec règle : `bucket_id = 'backups' AND (storage.foldername(name))[1] = auth.uid()::text`.
5. Créer le premier super-administrateur dans `auth.users`, puis l'insérer dans `public.admin_users`.

---

## 2. Déploiement du serveur Node.js (`server/`) + Admin Web (`admin-web/`) + Site vitrine (`website/`)

1. Renseigner `server/.env` à partir de `server/.env.example` :
   - `NODE_ENV=production`
   - `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` (jamais exposée côté client)
   - `LICENSE_JWT_SECRET` & `ADMIN_JWT_SECRET` (secrets aléatoires ≥ 32 octets)
   - `MAISHAPAY_API_KEY`, `MAISHAPAY_WEBHOOK_SECRET`, `MAISHAPAY_SANDBOX=false`
   - `CORS_ORIGIN=https://votre-domaine.com`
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
     --dart-define=API_BASE_URL=https://api.votre-domaine.com/api

   # Windows Desktop
   flutter build windows --release \
     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=... \
     --dart-define=API_BASE_URL=https://api.votre-domaine.com/api
   ```

---

## 4. Checklist de mise en production

- [ ] RLS Supabase testée pour chaque table (lecture seule client sur `licenses` et `payments`)
- [ ] Webhook MaishaPay validé (succès, échec, rejeu idempotent, montant falsifié rejeté)
- [ ] Secrets `.env` absents du dépôt Git
- [ ] Builds Android & Windows compilés avec `--obfuscate` et `--dart-define`
- [ ] Sauvegarde / restauration JSON testée sur un poste vierge
- [ ] Compte administrateur protégé par mot de passe fort + 2FA TOTP activé
