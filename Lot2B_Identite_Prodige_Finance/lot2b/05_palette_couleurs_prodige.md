# 05 — Palette de couleurs « Prodige Finance »
*Remplace `05_palette_couleurs.md` du Lot 1 (palette bleue abandonnée).*

Les couleurs ont été **mesurées sur les pixels de votre image** (zones pleines : boutons, cartes, bandeau, badge), puis arrondies. Une seule couleur a été ajustée pour l'accessibilité (voir « Vert vif »).

## 1. Couleurs de marque
| Nom | Hex | Où on la voit sur la maquette | Usage dans l'app |
|---|---|---|---|
| **Encre** | `#001C10` | Titre « Prodige Finance » | Texte principal (clair) |
| **Forêt** | `#002C18` | Bandeau du bas, panneau haut-droite | Pied de page, snackbars, sidebar en thème sombre |
| **Nuit** | `#042C24` | Menu latéral, carte « Dépenses » | Sidebar, carte Dépenses |
| **Vert Prodige** | `#046820` | Boutons « Commencer maintenant », « Se connecter » | **Couleur primaire** (boutons, liens, focus) |
| **Vert vif** | `#08852E` | Carte « Chiffre d'affaires » (mesuré `#088C30`) | Carte CA, élément actif du menu, secondaire |
| **Vert feuille** | `#5CB84C` | « FINANCE » du logo | Primaire en thème sombre, graphiques |
| **Menthe** | `#9CDC84` | Carte « Bénéfice », anneau du graphique | Carte Bénéfice, accents clairs |
| **Vert pâle** | `#D0E8CC` | Badge « Solution de gestion financière… » | Badges, fonds d'icônes, chips |

> Ajustement : le vert mesuré de la carte CA (`#088C30`) donne un contraste de 4,37:1 avec du texte blanc, sous le seuil AA (4,5:1). `#08852E` est visuellement identique et atteint **4,77:1**.

## 2. Neutres
| Rôle | Clair | Sombre |
|---|---|---|
| Fond de page | `#F2F5F1` (mesuré `#F0F0EC`, légèrement verdi pour s'accorder à la marque) | `#07130E` |
| Surface (cartes) | `#FFFFFF` | `#0E2118` |
| Surface élevée | `#E9EFE9` | `#153024` |
| Bordure | `#DCE5DD` | `#24402F` |
| Texte principal | `#001C10` | `#E6F0E8` |
| Texte secondaire | `#475A4F` | `#A9BBAE` |
| Texte désactivé | `#8A9A8F` | `#5C6E65` |

## 3. Couleurs fonctionnelles (absentes de la maquette, ajoutées pour l'usage réel)
| Sens | Clair | Sombre | Remarque |
|---|---|---|---|
| Succès | `#0A7A2C` | `#5CB84C` | Payé, encaissé |
| Avertissement | `#B45309` | `#FBBF24` | Stock bas, facture partielle |
| Erreur | `#B91C1C` | `#F87171` | Impayé, erreur, **montants négatifs** |
| Information | `#2563EB` | `#60A5FA` | Aides, notifications |
| Accent alerte | `#F59E0B` | `#FBBF24` | Pastilles d'alerte uniquement |

**Choix à connaître :** sur la maquette, les dépenses sont en **vert nuit** (pas en rouge). Je l'ai respecté pour la carte KPI (avec flèche ↘ pour la lisibilité). Le **rouge** reste réservé aux erreurs, impayés et montants négatifs, afin qu'un vert ne soit jamais le seul signal d'un problème.

## 4. Les 4 cartes KPI
| Carte | Fond | Texte | Flèche |
|---|---|---|---|
| Chiffre d'affaires | Vert vif `#08852E` | Blanc | ↗ |
| Dépenses | Nuit `#042C24` | Blanc | ↘ |
| Bénéfice | Menthe `#9CDC84` | Encre `#001C10` | ↗ |
| Stock | Blanc + bordure | Encre | jauge % |

## 5. Graphiques
Courbe des ventes : Vert vif `#08852E`, zone sous la courbe en dégradé vers transparent.
Anneau (répartition des dépenses) : `#08852E` · `#5CB84C` · `#9CDC84` · `#046820` · `#042C24` · ambre `#F59E0B` (6ᵉ catégorie).
Toujours accompagner d'une légende textuelle.

## 6. Contrastes vérifiés (WCAG)
| Combinaison | Ratio | Niveau |
|---|---|---|
| Blanc sur Vert Prodige `#046820` | 6,99 | AA ✔ (texte normal) |
| Blanc sur Vert vif `#08852E` | 4,77 | AA ✔ |
| Blanc sur Nuit `#042C24` | 15,1 | AAA ✔ |
| Blanc sur Forêt `#002C18` | 15,3 | AAA ✔ |
| Encre sur Menthe `#9CDC84` | 11,1 | AAA ✔ |
| Encre sur Feuille `#5CB84C` | 7,2 | AAA ✔ |
| Vert Prodige sur Vert pâle `#D0E8CC` | 5,35 | AA ✔ |
| Texte secondaire `#475A4F` sur blanc | 7,4 | AAA ✔ |
| Feuille `#5CB84C` sur fond sombre `#07130E` | 7,6 | AAA ✔ |
| Rouge `#B91C1C` sur blanc | 6,5 | AA ✔ |

## 7. Règles d'usage
- Un seul vert dominant par zone : bouton principal = Vert Prodige ; ne pas poser Vert vif et Menthe côte à côte sans séparation.
- Pas de texte blanc sur Menthe ni sur Feuille (utiliser l'Encre).
- Dégradés : uniquement le fond sous la courbe et les formes décoratives en biais (haut-droite / bas-droite de la maquette). Jamais sur les boutons ni les cartes.
- Statuts : toujours couleur + texte (+ icône), jamais la couleur seule.

## 8. Aperçu
Voir `palette_prodige.png`. Implémentation : `flutter/lib/core/theme/app_colors.dart` et `web/admin-theme.css`.
