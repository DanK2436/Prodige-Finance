# 04 — Typographie « Prodige Finance »
*Remplace `04_typographie.md` du Lot 1.*

## 1. Ce que montre la maquette
- **Titres** : sans-serif géométrique très gras, tracé large et net (« Prodige Finance », « Gérez, Analysez, Développez. »). Le dernier mot, **Développez.**, passe en vert : c'est la signature visuelle du titre.
- **Texte courant et menus** : sans-serif neutre, lisible, graisse normale à moyenne.
- **Logo** : « PRODIGE » en vert très sombre, « FINANCE » en vert feuille, capitales grasses. 
- **Signature du bas** : italique, avec un interlettrage large.

Une image ne permet pas d'identifier une police avec certitude. J'ai retenu les polices libres **les plus proches** :

| Usage | Police | Graisses | Alternative proche |
|---|---|---|---|
| Titres | **Plus Jakarta Sans** | 700, 800 | Outfit, Manrope |
| Texte, menus, formulaires | **Inter** | 400, 500, 600 | Poppins |
| Signature (footer) | **Inter Italic** | 400 | — |
| Montants | **Inter** avec chiffres tabulaires | 600–800 | — |

Toutes sont sous licence OFL (gratuites, usage commercial permis). Elles sont **embarquées** dans l'app (fonctionnement hors-ligne).
**Le logo ne doit jamais être retapé en texte** : utilisez le fichier du logo d'origine (SVG/PNG transparent).

## 2. Échelle typographique
| Style | Taille / interligne | Police, graisse | Usage |
|---|---|---|---|
| Hero | 56 / 60 (desktop), 36 / 40 (mobile) | Jakarta 800, −0,02 em | Site vitrine uniquement |
| H1 | 28 / 36 | Jakarta 800 | Titre de page |
| H2 | 22 / 30 | Jakarta 700 | Section |
| H3 | 18 / 26 | Jakarta 700 | Titre de carte |
| Valeur KPI | 24–32 | Jakarta 800, chiffres tabulaires | Montants des cartes |
| Corps L | 16 / 24 | Inter 400 | Texte principal |
| Corps M | 14 / 20 | Inter 400 | Tableaux, secondaire |
| Libellé | 14 / 20 | Inter 600 | Boutons, champs, noms de KPI |
| Légende | 12 / 16 | Inter 400 | Aides, dates |
| Surtitre | 11 / 16 | Inter 600, MAJ, +0,5 | Étiquettes |
| Signature | 14 / 21 | Inter italique, interlettrage +1,6 | Bandeau du bas |

## 2bis. Mise en couleur du titre (comme la maquette)
Ligne 1–2 : Encre `#001C10`. **Dernier mot : Vert Prodige `#046820`** (clair) ou Feuille `#5CB84C` (sombre).
```dart
Text.rich(TextSpan(children: [
  TextSpan(text: 'Gérez, Analysez,\n'),
  TextSpan(text: 'Développez.', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
]), style: Theme.of(context).textTheme.displayLarge)
```

## 3. Montants (devise FC)
- Format : `2 500 000 FC` : séparateur de milliers = espace insécable fine, devise en **plus petit** (14 px, 85 % d'opacité), collée à la valeur par une espace insécable.
- Chiffres tabulaires obligatoires ; alignés à droite dans les colonnes.
- Négatifs : signe « − » **et** rouge `#B91C1C` (jamais les parenthèses seules).
- Symboles : CDF → `FC`, USD → `$`, EUR → `€`, XAF/XOF → `FCFA`. Implémenté dans `flutter/lib/core/utils/money.dart`.
- Grands nombres abrégés sur mobile : `2,5 M FC` (valeur complète au toucher).

## 4. Règles de lisibilité
- Titres jamais en majuscules (sauf le logo et le surtitre).
- 60–80 caractères par ligne pour les textes longs.
- Italique : signature de marque et notes uniquement.
- Respecter la taille de texte système jusqu'à 200 %.

## 5. Mise en place Flutter
1. Téléchargez les .ttf (Inter Regular/Medium/SemiBold/Italic, Plus Jakarta Sans SemiBold/Bold/ExtraBold) dans `assets/fonts/`.
2. Dans `pubspec.yaml` :
```yaml
flutter:
  assets:
    - assets/brand/
  fonts:
    - family: Inter
      fonts:
        - asset: assets/fonts/Inter-Regular.ttf
        - asset: assets/fonts/Inter-Medium.ttf
          weight: 500
        - asset: assets/fonts/Inter-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/Inter-Italic.ttf
          style: italic
    - family: PlusJakartaSans
      fonts:
        - asset: assets/fonts/PlusJakartaSans-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/PlusJakartaSans-Bold.ttf
          weight: 700
        - asset: assets/fonts/PlusJakartaSans-ExtraBold.ttf
          weight: 800
```
Code : `flutter/lib/core/theme/app_typography.dart`.

## 6. Web (admin, site vitrine)
Fichiers `.woff2` hébergés localement ; `font-family: 'Inter', system-ui, sans-serif` pour le texte, `'Plus Jakarta Sans'` pour les titres (variables CSS dans `web/admin-theme.css`).
