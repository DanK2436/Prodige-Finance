# 08 — Architecture Flutter

## 1. Packages recommandés
| Besoin | Package |
|---|---|
| État | `flutter_riverpod` |
| Navigation | `go_router` |
| Base locale | `drift` + `sqlcipher_flutter_libs` (SQLCipher) |
| Stockage sécurisé | `flutter_secure_storage` |
| Biométrie | `local_auth` |
| Backend | `supabase_flutter` |
| Graphiques | `fl_chart` |
| PDF / impression | `pdf`, `printing` |
| Scan code-barres | `mobile_scanner` |
| Fichiers | `file_picker`, `path_provider` |
| Réseau | `dio`, `connectivity_plus` |
| i18n | `intl`, `flutter_localizations` |
| Responsive | `flutter_adaptive_scaffold` |
| Modèles | `freezed`, `json_serializable` |
| Tests | `flutter_test`, `mocktail`, `integration_test` |

Les packages mobiles (scanner) sont désactivés proprement sur desktop (saisie manuelle).

## 2. Structure du projet
```
lib/
├─ main.dart
├─ app/                 # MaterialApp, router, thèmes, localisation
├─ core/
│  ├─ theme/            # colors, typography, theme
│  ├─ security/         # pin, biometrie, chiffrement, licence
│  ├─ network/ , utils/ , widgets/
├─ data/
│  ├─ local/            # drift: tables, DAOs, migrations
│  ├─ remote/           # supabase, api licences/paiements
│  └─ repositories/
├─ domain/              # entités, cas d'usage
└─ features/
   ├─ auth/  ├─ dashboard/  ├─ stock/  ├─ invoicing/
   ├─ expenses/  ├─ customers/  ├─ suppliers/  ├─ purchases/
   ├─ treasury/  ├─ reports/  ├─ settings/  ├─ license/  └─ sync/
assets/ (fonts, images, i18n)
test/  integration_test/
```
Chaque feature : `presentation/` (pages, widgets), `application/` (providers), `domain/`, `data/`.

## 3. Principes
- Une seule base de code, adaptation via `AdaptiveScaffold` et breakpoints.
- Logique métier hors des widgets (testable).
- Migrations de base versionnées (drift `schemaVersion`).
- Gestion d'erreurs centralisée (`Result<T>`), messages utilisateur traduits.

## 4. Environnements
`dev`, `staging`, `prod` via `--dart-define` (URL Supabase, clé anon). Aucune clé secrète.

## 5. Build
```
flutter build apk --release --obfuscate --split-debug-info=build/symbols
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
flutter build windows --release
flutter build ios --release
```
Windows : installeur MSIX ou Inno Setup.

## 6. Tests
- Unitaires : calculs (TVA, remises, coût moyen), règles de licence.
- Intégration : parcours facture → stock → dashboard ; mode hors-ligne.
- Golden tests : cohérence mobile/desktop.

## 7. Architecture serveur (admin + paiements)
```
admin-web/   (HTML, CSS, JS)  ──►  server/ (Node.js + Express)  ──►  Supabase (service_role)
Flutter app  ──────────────────►  server/ endpoints licence & paiement
MaishaPay    ── webhook ───────►  server/ /webhooks/maishapay
```
