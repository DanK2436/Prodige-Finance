# Prodige Finance

> **Gérez, Analysez, Développez.** — Plateforme de gestion comptable et financière multi-plateforme (offline-first) pour commerces et PME.

## Architecture du monorepo

| Dossier | Rôle | Cibles |
|---|---|---|
| [`prodige_finance_app/`](./prodige_finance_app/) | **Logiciel Client** & **Application Mobile Client** (stocks, facturation PDF, dépenses, trésorerie, rapports, paiements MaishaPay) | Windows & Android |
| [`prodige_finance_admin/`](./prodige_finance_admin/) | **Logiciel Admin** & **Application Mobile Admin** uniquement (auth OTP Brevo/TOTP, revenus MaishaPay, analytique Supabase, gestion utilisateurs/licences/audit) | Windows & Android |
| [`website/`](./website/) | **Site web multi-pages** (`index.html`, `fonctionnalites.html`, `tarifs.html`, `telechargements.html`, `apropos.html`, `contact.html`) & dépôt des binaires compilés | Web |
| [`server/`](./server/) | **API Node.js / Express** (licences, paiements & webhooks MaishaPay, e-mails Brevo, analytique Supabase, OTP Admin, `/api/releases`) | Serveur |
| [`supabase/`](./supabase/) | Schéma PostgreSQL, Row Level Security (RLS), triggers & plans | Supabase |
| [`.github/workflows/`](./.github/workflows/build-and-publish.yml) | Pipeline CI/CD GitHub Actions compilant les 4 livrables Windows/Android et les publiant automatiquement dans `website/downloads/` | GitHub Actions |

---

## Démarrage rapide

### 1. Serveur API & Site web (`server/` + `website/`)
```bash
cd server
npm install
npm test
npm start
```
- Site web & Téléchargements : `http://localhost:4000/`
- API Santé : `http://localhost:4000/api/health`
- Manifest des builds compilés : `http://localhost:4000/api/releases`

### 2. Applications Flutter (Client & Admin)
- **Client** : `cd prodige_finance_app && flutter pub get && flutter run -d windows` (ou `-d android`)
- **Admin** : `cd prodige_finance_admin && flutter pub get && flutter run -d windows` (ou `-d android`)

# Prodige-Finance
