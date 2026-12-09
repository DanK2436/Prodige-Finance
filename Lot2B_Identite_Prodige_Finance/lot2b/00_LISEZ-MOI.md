# LOT 2B — Identité visuelle « Prodige Finance »
Basée sur l'image fournie (nom, couleurs mesurées, typographie, composants, mise en page).

## Contenu
| Fichier | Rôle |
|---|---|
| 03_design_system_prodige.md | Design : formes, navigation, dashboard, composants, site vitrine |
| 04_typographie_prodige.md | Polices, échelle, règles des montants (FC) |
| 05_palette_couleurs_prodige.md | Palette mesurée, thème clair/sombre, contrastes |
| palette_prodige.png | Aperçu des couleurs |
| flutter/ | Fichiers à copier dans le projet du Lot 2 (thème, widgets, shell, dashboard, montants) |
| web/admin-theme.css | Thème CSS de l'admin (Lot 7), mêmes jetons |

## Ces fichiers remplacent
- Lot 1 : `03_design_system.md`, `04_typographie.md`, `05_palette_couleurs.md` (palette bleue abandonnée).
- Lot 2 : les fichiers suivants (même chemin dans `lib/`) :
  `core/config/app_config.dart` · `core/theme/app_colors.dart` · `core/theme/app_typography.dart` · `core/theme/app_theme.dart`
  · `core/widgets/app_widgets.dart` · `features/shell/presentation/adaptive_shell.dart` · `features/dashboard/presentation/dashboard_page.dart`
- Nouveaux fichiers : `core/widgets/brand_widgets.dart`, `core/utils/money.dart`, dossier `assets/brand/`.
Le reste du code du Lot 2 fonctionne sans modification (les noms des couleurs sont conservés).

## Installation
1. Copiez le contenu de `flutter/` dans le projet (en remplaçant les fichiers listés).
2. Dans `pubspec.yaml`, ajoutez sous `flutter:` → `assets:` → `- assets/brand/` et déclarez les polices (voir `04_typographie_prodige.md` §5).
3. Déposez les fichiers du logo dans `assets/brand/` (voir `assets/brand/LISEZ-MOI.txt`). Sans eux, un logo de repli s'affiche.
4. `flutter pub get` puis `flutter run`.

## Ce que j'ai décidé (à confirmer)
- **Nom** : Prodige Finance ; devise par défaut **FC (CDF)** comme sur la maquette.
- **Dépenses en vert nuit** (comme l'image) ; le rouge reste pour erreurs, impayés et négatifs.
- **Vert vif ajusté** `#088C30 → #08852E` pour l'accessibilité du texte blanc.
- **Polices** : Plus Jakarta Sans + Inter, les plus proches de l'image (identification exacte impossible depuis une capture).
- **Logo** : à fournir en fichier d'origine ; je ne l'ai pas redessiné.
- Le code n'a pas été compilé ici (Flutter absent) : envoyez-moi toute erreur et je la corrige.
