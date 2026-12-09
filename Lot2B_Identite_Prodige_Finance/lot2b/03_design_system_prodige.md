# 03 — Design system « Prodige Finance »
*Remplace `03_design_system.md` du Lot 1. Dérivé de la maquette fournie.*

## 1. Personnalité visuelle (ce que dit la maquette)
**Sérieux, frais, rassurant.** Vert profond (confiance, argent, croissance) sur fond très clair et aéré ; formes arrondies ; une diagonale verte qui donne du dynamisme (haut-droite et bas-droite). Promesse : « Gérez, Analysez, Développez. »

## 2. Principes
1. **Vert = marque et croissance** ; le blanc aéré laisse respirer les chiffres.
2. **Formes douces** : boutons en pilule, cartes à coins arrondis (16 px).
3. **Une action principale par écran**, en vert plein ; l'action secondaire en pilule contour.
4. **Chiffres en vedette** : montants gros, gras, tabulaires, devise discrète.
5. **Même expérience partout** : mêmes écrans, icônes et libellés sur mobile et desktop.

## 3. Formes, espacements, élévation
| Élément | Règle |
|---|---|
| Boutons | **Pilule** (rayon 999), hauteur 48 (mobile) / 44 (desktop), flèche → à droite pour l'action principale |
| Bouton principal | Plein Vert Prodige `#046820`, texte blanc |
| Bouton secondaire | Contour 1,5 px Vert Prodige, fond transparent, icône à gauche (ex. ▶) |
| Badge / chip | Pilule vert pâle `#D0E8CC`, texte Forêt, icône à gauche |
| Cartes | Rayon 16, bordure 1 px, **sans ombre** (ombre douce réservée aux mockups et modales) |
| Champs | Rayon 12, bordure 1 px, focus 2 px Vert Prodige |
| Grille | Base 4 px : 4 · 8 · 12 · 16 · 24 · 32 · 48 |
| Marges d'écran | 16 mobile · 24 tablette · 32 desktop ; largeur max du contenu 1280 px |

## 4. Navigation adaptative
| Largeur | Mode | Style |
|---|---|---|
| < 600 px | Barre inférieure (Accueil, Ventes, Stock, Dépenses, Plus) | Fond blanc, actif = icône + libellé Vert Prodige sur pastille vert pâle |
| 600–1024 px | Rail latéral compact | Fond **Nuit** `#042C24`, icônes blanches |
| > 1024 px | **Menu latéral étendu vert nuit**, logo + nom en haut | Actif = **pilule Vert vif** `#08852E`, texte blanc ; inactif = blanc 75 % |

Menu (comme la maquette) : Tableau de bord · Ventes · Achats · Dépenses · Stocks · Rapports · Paramètres.
Barre supérieure : titre de page, sélecteur de période (« Novembre 2026 ▾ »), statut de synchronisation, verrouillage.

## 5. Tableau de bord
```
┌ Sidebar nuit ┬──────────────────────────────────────────────────┐
│ Logo         │ Tableau de bord                [Novembre 2026 ▾]  │
│ ● Tableau…   │ ┌ CA (vert) ┐┌ Dépenses (nuit) ┐┌ Bénéfice (menthe)┐┌ Stock 78 % ┐
│   Ventes     │ │2 500 000FC││1 200 000 FC     ││1 300 000 FC      ││   jauge    │
│   Achats     │ └───────────┘└─────────────────┘└──────────────────┘└────────────┘
│   Dépenses   │ ┌ Évolution des ventes (courbe) ┐ ┌ Répartition des dépenses (anneau) ┐
│   Stocks     │ │ Jan … Juin, axe 1M/2M/3M     │ │ Transport · Loyer · Salaires · Autres │
│   Rapports   │ └──────────────────────────────┘ └──────────────────────────────────┘
│   Paramètres │
└──────────────┴──────────────────────────────────────────────────┘
```
- Cartes KPI : voir `05_palette…` §4. Composant Flutter : `KpiCard` (`brand_widgets.dart`).
- Courbe : trait Vert vif 2,5 px, points pleins, zone sous la courbe en dégradé vers transparent, axes discrets.
- Anneau : trou central ~60 %, légende à droite avec pastilles de couleur.
- Mobile : KPI en 1 colonne (ou défilement horizontal), graphiques empilés, bouton flottant « + » (Facture / Dépense / Stock).

## 6. Composants
| Composant | Règle |
|---|---|
| Carte KPI | Libellé (Libellé 14/600) + flèche tendance, valeur Jakarta 800, devise plus petite |
| Tableaux (desktop) | En-tête collant fond `#E9EFE9`, tri, pagination ; en mobile → cartes empilées |
| Statuts | Payée (vert pâle), Partielle (ambre pâle), En retard (rouge pâle), Brouillon (gris) : toujours texte + couleur |
| Icônes | **Contour** simple 1,5–2 px, coins arrondis, arrière-plan **cercle vert pâle** pour les icônes de fonctionnalités (comme la bande du bas) |
| États vides | Icône + phrase courte + bouton principal |
| Chargement | Squelettes (shimmer vert pâle), pas de spinner plein écran |
| Dialogues | Confirmation obligatoire pour suppression/annulation |
| Snackbar | Fond Forêt `#002C18`, texte blanc |

## 7. Éléments de marque
- **Formes diagonales** : un panneau vert foncé en biais en haut-droite et une vague vert plus clair en bas-droite (écrans d'accueil, connexion, splash, site). Pas dans les écrans de travail (tableaux, formulaires).
- **Bandeau de signature** (fond Forêt) : icône barres + « Votre partenaire pour une gestion financière intelligente » en italique espacé. Composant : `BrandFooter`.
- **Badge d'accroche** au-dessus du titre : « Solution de gestion financière pour entreprises » (`SectionBadge`).
- **Bande de 6 fonctionnalités** (icône dans cercle pâle + libellé) : Tableau de bord intuitif · Gestion des stocks · Suivi des ventes et achats · Calcul automatique du bénéfice · Rapports détaillés (PDF/Excel) · Sécurité des données.

## 8. Écrans de connexion (adaptation de la maquette)
Fond clair avec la diagonale verte en haut-droite ; logo horizontal en haut-gauche ; carte de formulaire centrée (max 440 px) ; bouton principal pilule ; bandeau de signature en bas.

## 9. Site vitrine (inspiré directement de l'image) — spécification
| Zone | Contenu |
|---|---|
| En-tête | Logo · Accueil · Fonctionnalités · Tarifs · À propos · Contact · bouton **Se connecter** (pilule contour avec icône) ; lien actif souligné vert |
| Hero | Badge d'accroche · titre « Prodige Finance / Gérez, Analysez, Développez. » (dernier mot en vert) · sous-titre « Une solution complète et intelligente pour piloter vos finances en toute simplicité. » · boutons **Commencer maintenant →** (plein) et **▶ Découvrir les fonctionnalités** (contour) |
| Visuel | Ordinateur portable montrant le tableau de bord, plante verte, fond flou lumineux |
| Bande | 6 fonctionnalités séparées par des filets verticaux fins |
| Pied | Bandeau Forêt + signature italique |
Le site vitrine n'est pas dans la liste des lots initiaux : je peux l'ajouter (HTML/CSS/JS) si vous le souhaitez.

## 10. Accessibilité
Contrastes ≥ 4,5:1 (vérifiés, voir palette) · cibles ≥ 48 px · navigation clavier complète sur desktop · pas de statut par la couleur seule · réduction des animations respectée · animations 150–250 ms.

## 11. Raccourcis desktop
`Ctrl+N` facture · `Ctrl+E` dépense · `Ctrl+K` recherche · `Ctrl+S` enregistrer · `Ctrl+P` imprimer.
