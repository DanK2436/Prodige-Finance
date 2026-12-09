# LOT 1 — Documentation fondatrice
Plateforme de comptabilité multi-plateforme (nom de travail : **ComptaPro**, à remplacer)

## Contenu
| Fichier | Rôle |
|---|---|
| 01_cahier_des_charges.md | Cahier des charges global (périmètre, modules, pages, exigences) |
| 02_securite.md | Politique et mesures de sécurité (app, base locale, licences, admin) |
| 03_design_system.md | Principes UI/UX, composants, layouts adaptatifs |
| 04_typographie.md | Polices, échelle typographique, règles des montants |
| 05_palette_couleurs.md | Couleurs, thèmes clair/sombre, codes Flutter |
| 06_connexion_authentification.md | Inscription, connexion, PIN, sessions, licence |
| 07_base_de_donnees.md | Schéma SQLite local + schéma Supabase |
| 08_architecture_flutter.md | Structure du projet, packages, synchronisation |
| 09_plan_des_lots.md | Découpage de la livraison en lots Zip |

## Décisions techniques clés (à valider)
1. **SQLite** (chiffré SQLCipher) pour la base locale : fonctionne sur Android, iOS, Windows, macOS, Linux. MySQL est un serveur : il n'est pas adapté à un embarqué mobile.
2. **Offline-first** : l'app marche sans Internet ; la synchronisation et la vérification de licence se font quand le réseau est disponible.
3. **Supabase** = comptes, licences, paiements, sauvegardes. **Admin web** = Node.js + HTML/CSS/JS.
4. **MaishaPay** : le paiement est confirmé côté serveur (webhook), jamais côté client.
