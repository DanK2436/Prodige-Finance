# 01 — Cahier des charges global

## 1. Contexte et objectif
Offrir aux petits commerces et PME une solution de gestion comptable simple : stocks, facturation, dépenses, trésorerie et rapports, accessible sur **mobile** et **ordinateur** avec **la même expérience** (mêmes écrans, mêmes parcours, mêmes données).

## 2. Cibles
- Commerçants, boutiques, prestataires de services, entrepreneurs individuels.
- Utilisateurs peu techniques : interface claire, peu de clics, vocabulaire simple.
- Contexte : connexion Internet parfois instable → usage hors-ligne indispensable.

## 3. Périmètre technique
| Élément | Choix |
|---|---|
| Client | Flutter (Android, iOS, Windows, macOS, Linux) — un seul code |
| Base locale | SQLite chiffré (drift + sqlcipher) |
| Backend | Supabase (Auth, Postgres, Storage, Edge Functions) |
| Admin | Web : HTML, CSS, JS, Node.js (Express) + Supabase |
| Paiement licence | MaishaPay (confirmation par webhook) |
| Langues | Français (défaut), anglais ; architecture i18n prête |
| Devises | Multi-devises (USD, CDF, EUR…) avec devise principale par entreprise |

## 4. Modules et pages (identiques mobile / desktop)
### 4.1 Tableau de bord (Dashboard)
- Cartes KPI : chiffre d'affaires (jour/semaine/mois), dépenses, bénéfice net, créances clients, dettes fournisseurs, valeur du stock.
- Graphiques : ventes vs dépenses (courbe), top produits (barres), répartition des dépenses (anneau).
- Alertes : stock bas, factures en retard, licence proche de l'expiration.
- Raccourcis : Nouvelle facture, Nouvelle dépense, Ajouter du stock.
- Filtre de période (aujourd'hui, 7 j, 30 j, mois, année, personnalisé).

### 4.2 Stocks
- Liste produits (recherche, filtres catégorie/statut, tri).
- **Page d'ajout/modification de stock** : nom, SKU, code-barres (scan caméra), catégorie, unité, prix d'achat, prix de vente, TVA, quantité initiale, seuil d'alerte, photo, fournisseur.
- Mouvements de stock : entrée, sortie, ajustement, inventaire, avec historique.
- Valorisation (coût moyen pondéré).

### 4.3 Facturation
- Création de facture/devis/bon de livraison : client, lignes produits/services, remise, TVA, acompte.
- Numérotation automatique configurable (ex. FAC-2026-0001).
- Statuts : brouillon, envoyée, payée partiellement, payée, annulée, en retard.
- Paiements multiples par facture (espèces, mobile money, banque).
- Export/partage PDF, impression (A4 et ticket 80 mm), envoi WhatsApp/e-mail.
- Décrément automatique du stock à la validation.
- Notes de crédit (avoirs).

### 4.4 Dépenses
- Ajout : date, montant, catégorie, fournisseur, mode de paiement, justificatif (photo/PDF), note.
- Dépenses récurrentes (loyer, abonnements).
- Catégories personnalisables, budgets par catégorie avec alertes.

### 4.5 Pages complémentaires importantes
| Page | Contenu |
|---|---|
| Clients | Fiche, historique, solde dû, relances |
| Fournisseurs | Fiche, achats, dettes |
| Achats / Approvisionnements | Bons d'achat qui alimentent le stock |
| Trésorerie / Caisse | Comptes (caisse, banque, mobile money), transferts, rapprochement |
| Rapports | Ventes, dépenses, bénéfice, TVA, stock, créances, export PDF/Excel |
| Comptabilité | Journal, grand livre simplifié, balance (mode avancé) |
| Utilisateurs & rôles | Propriétaire, comptable, vendeur, lecteur |
| Paramètres entreprise | Logo, adresse, devise, taxes, modèles de facture, numérotation |
| Sauvegarde & synchronisation | Sauvegarde cloud chiffrée, restauration, export local |
| Licence & abonnement | Statut, expiration, paiement MaishaPay, historique |
| Connexion / Inscription / Récupération | Voir fichier 06 |
| Onboarding | Création d'entreprise en 3 étapes |
| Notifications | Alertes stock, impayés, licence |
| Aide & support | FAQ, contact |

## 5. Application admin web
- Connexion sécurisée (rôles super-admin, support).
- Tableau de bord : nombre d'inscrits, licences actives/expirées, revenus MaishaPay (jour/mois).
- Liste des **utilisateurs inscrits** (recherche, filtres, détail, suspension/réactivation).
- Liste des **licences** (plan, dates, statut, référence de transaction MaishaPay).
- Liste des **paiements** (statut, montant, devise, référence, date), export CSV.
- Actions : prolonger/offrir une licence, révoquer, renvoyer un reçu.
- Journal d'audit de toutes les actions admin.

## 6. Plans de licence (proposition modifiable)
| Plan | Durée | Appareils | Notes |
|---|---|---|---|
| Essai | 14 jours | 1 | Toutes fonctions |
| Mensuel | 30 jours | 2 | |
| Annuel | 365 jours | 3 | Remise |
Un appareil = une empreinte liée à la licence ; l'admin peut libérer un appareil.

## 7. Exigences non fonctionnelles
- **Performance** : démarrage < 3 s, listes de 50 000 lignes fluides (pagination/lazy).
- **Hors-ligne** : 100 % des fonctions métier sans Internet ; tolérance licence hors-ligne de 7 jours après dernière vérification.
- **Fiabilité** : transactions SQL atomiques (facture + stock + paiement).
- **Accessibilité** : contraste AA, tailles de texte ajustables, cibles tactiles ≥ 48 px.
- **Portabilité** : thème clair/sombre, responsive (mobile < 600 px, tablette, desktop).
- **Sécurité** : voir 02_securite.md.
- **Conformité** : protection des données personnelles (RGPD / lois locales), export et suppression des données sur demande.

## 8. Livrables
Voir 09_plan_des_lots.md.

## 9. Critères d'acceptation (extraits)
- Une facture validée diminue le stock et met à jour le dashboard immédiatement.
- Un paiement MaishaPay confirmé active la licence en < 1 minute, visible côté admin.
- L'app reste utilisable en mode avion ; les données se synchronisent au retour du réseau sans doublon.
- Les mêmes écrans existent sur Android et Windows avec adaptation de mise en page uniquement.
