# 02 — Politique de sécurité

## 1. Principes
Défense en profondeur, moindre privilège, secrets jamais dans le client, tout paiement vérifié côté serveur.

## 2. Application Flutter
| Domaine | Mesure |
|---|---|
| Base locale | SQLite chiffré **SQLCipher** (AES-256). Clé générée aléatoirement à l'installation, stockée dans Keychain / Keystore via `flutter_secure_storage` |
| Verrouillage | PIN (4–6 chiffres) ou biométrie (`local_auth`) ; verrou auto après inactivité (1/5/15 min, configurable) |
| Hash du PIN | Argon2id ou PBKDF2-HMAC-SHA256 (≥ 210 000 itérations) + sel unique ; jamais en clair |
| Jetons | Access token court (1 h), refresh token en stockage sécurisé ; déconnexion = purge |
| Réseau | HTTPS/TLS 1.2+ uniquement ; certificate pinning recommandé pour l'API admin |
| Code | Obfuscation Flutter (`--obfuscate --split-debug-info`), aucune clé secrète dans le code |
| Captures d'écran | Option de blocage (Android FLAG_SECURE) sur écrans sensibles |
| Root/jailbreak | Détection avec avertissement (non bloquant par défaut) |
| Logs | Aucun mot de passe, PIN ou jeton dans les logs |
| Presse-papiers | Pas de copie automatique de données sensibles |

## 3. Données et sauvegardes
- Sauvegarde cloud **chiffrée côté client** (AES-GCM) avant envoi ; clé dérivée d'une phrase secrète utilisateur.
- Export manuel `.bak` chiffré.
- Suppression de compte : effacement des données cloud sous 30 jours, local effacé immédiatement.

## 4. Rôles et permissions (RBAC)
| Rôle | Droits |
|---|---|
| Propriétaire | Tout, y compris licence et utilisateurs |
| Comptable | Facturation, dépenses, rapports, trésorerie |
| Vendeur | Créer factures/ventes, consulter stock |
| Lecteur | Consultation seule |
Chaque action sensible (suppression, remise > seuil, ajustement de stock) demande une permission et est **journalisée** (qui, quoi, quand, avant/après).

## 5. Supabase
- **Row Level Security (RLS) activée sur toutes les tables**, politique « un utilisateur ne voit que ses lignes ».
- Clé `anon` dans le client ; clé `service_role` **uniquement** côté serveur Node.js / Edge Functions, jamais dans Flutter ni dans le JS du navigateur.
- Authentification : e-mail + mot de passe, confirmation e-mail, limitation de tentatives, option 2FA TOTP pour admins.
- Tables `licenses` et `payments` : **lecture seule** pour l'utilisateur, écriture uniquement par le serveur.

## 6. Paiement MaishaPay
- Création de la transaction **côté serveur** (clé API MaishaPay en variable d'environnement).
- Activation de licence **uniquement** sur réception du webhook/callback authentifié, puis **re-vérification** du statut auprès de MaishaPay (ne jamais faire confiance au corps brut du callback).
- Idempotence : référence de transaction unique ; un callback répété n'active pas deux fois.
- Comparaison du montant et de la devise avec le plan commandé.
- Consulter la documentation officielle MaishaPay pour le mécanisme exact de signature/vérification.

## 7. Licence et anti-fraude
- Licence = jeton signé (JWT/ES256) émis par le serveur : plan, expiration, identifiant appareil.
- Le client vérifie la signature avec la clé publique embarquée.
- Empreinte appareil (identifiant installation + modèle) ; limite d'appareils par plan.
- Tolérance hors-ligne : 7 jours après la dernière validation en ligne.
- Détection d'horloge reculée (comparaison dernier horodatage connu).

## 8. Admin web
- Accès restreint (rôle `admin` en base, vérifié côté serveur à chaque requête).
- 2FA obligatoire, sessions courtes, cookies `HttpOnly` + `Secure` + `SameSite=Strict`.
- Protection : Helmet (CSP, HSTS), CORS restreint, rate-limiting (`express-rate-limit`), validation d'entrées (zod/joi), requêtes paramétrées, échappement HTML (anti-XSS), jeton CSRF.
- Journal d'audit immuable de toutes les actions.
- Liste d'IP autorisées optionnelle.

## 9. Gestion des secrets
- Variables d'environnement (`.env` jamais commité, `.gitignore`).
- Rotation des clés tous les 6 mois ou après incident.

## 10. Incident et conformité
- Procédure : détection → isolement → révocation des clés → notification des utilisateurs → rapport.
- Politique de confidentialité et conditions d'utilisation affichées à l'inscription.
- Minimisation : ne collecter que le nécessaire.

## 11. Checklist avant production
- [ ] RLS testée sur chaque table
- [ ] Webhook MaishaPay testé (succès, échec, doublon, montant falsifié)
- [ ] Build obfusqué
- [ ] Sauvegarde/restauration testée
- [ ] Test d'intrusion basique (OWASP Top 10) sur l'admin
