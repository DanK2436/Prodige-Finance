# 06 — Connexion & authentification

## 1. Vue d'ensemble
Deux niveaux :
1. **Compte cloud** (Supabase Auth) : identité, licence, sauvegarde. Nécessite Internet pour la 1ʳᵉ connexion.
2. **Verrou local** (PIN/biométrie) : accès rapide hors-ligne à l'app sur l'appareil.

## 2. Écrans
| Écran | Contenu |
|---|---|
| Splash | Logo, vérification d'état (session, licence, base) |
| Bienvenue | Se connecter / Créer un compte |
| Inscription | Nom, e-mail, téléphone, mot de passe, acceptation CGU |
| Vérification e-mail | Code ou lien, renvoi après 60 s |
| Connexion | E-mail + mot de passe, « Mot de passe oublié ? » |
| Réinitialisation | Lien e-mail → nouveau mot de passe |
| Création du PIN | 4–6 chiffres + activation biométrie |
| Onboarding entreprise | Nom, secteur, devise, logo, TVA (3 étapes) |
| Verrouillage | PIN / biométrie, 5 essais max puis délai croissant |
| Activation licence | Essai gratuit ou paiement MaishaPay |

## 3. Règles du mot de passe
≥ 10 caractères, mélange recommandé, vérification contre mots de passe courants, indicateur de force. Aucune limite de caractères spéciaux.

## 4. Flux d'inscription
```
Formulaire → Supabase signUp → e-mail de confirmation → confirmation
→ création profil (table profiles) → licence « Essai 14 j » créée côté serveur
→ création PIN → onboarding entreprise → Dashboard
```

## 5. Flux de connexion
```
Ouverture app
 ├─ Session valide + PIN défini ─→ écran de verrouillage ─→ Dashboard
 ├─ Session expirée (en ligne) ─→ connexion e-mail/mot de passe
 └─ Hors-ligne + licence valide (≤ 7 j depuis dernière validation) ─→ verrou local ─→ Dashboard
```

## 6. Vérification de licence
1. Au démarrage et toutes les 24 h en ligne : appel `GET /license/status` avec le jeton utilisateur + empreinte appareil.
2. Le serveur renvoie un **jeton de licence signé** (plan, expiration, appareil).
3. Le client vérifie la signature, stocke le jeton en stockage sécurisé.
4. États : `trial`, `active`, `grace` (7 j après expiration, lecture + export seulement), `expired` (écran de renouvellement), `suspended`.
5. Hors-ligne : valide tant que `dernière_validation + 7 j > maintenant` et horloge cohérente.

## 7. Paiement de licence (MaishaPay)
```
Client → choisit plan → POST /payments/create (serveur)
Serveur → crée transaction MaishaPay → renvoie URL/ordre de paiement
Client → ouvre le paiement (webview/navigateur)
MaishaPay → callback serveur (webhook)
Serveur → vérifie statut auprès de MaishaPay + montant → active la licence (idempotent)
Client → interroge /license/status (polling 3 s, max 2 min) → « Licence activée »
```

## 8. Sessions
- Access token 1 h, refresh token renouvelé automatiquement.
- Déconnexion : suppression des jetons ; la base locale reste chiffrée sur l'appareil (option « effacer les données locales »).
- Changement de mot de passe → révocation des autres sessions.
- Multi-appareils : liste des appareils dans Paramètres, déconnexion à distance.

## 9. Protection contre les abus
- Limitation : 5 tentatives de connexion / 15 min / IP+e-mail (Supabase + rate-limit serveur).
- Verrou PIN : 30 s après 5 échecs, doublé à chaque série, effacement optionnel après 15 échecs.
- Messages d'erreur génériques (« Identifiants incorrects »), pas de fuite d'existence de compte.

## 10. Extrait de code Flutter (connexion)
```dart
final supabase = Supabase.instance.client;

Future<void> signIn(String email, String password) async {
  final res = await supabase.auth.signInWithPassword(email: email, password: password);
  if (res.session == null) throw AuthException('Identifiants incorrects');
  await LicenseService.refresh(deviceId: await DeviceId.get());
}
```

## 11. Admin web
- Connexion e-mail + mot de passe + code TOTP.
- Vérification côté serveur du rôle `admin` dans la table `admin_users`.
- Expiration de session 30 min d'inactivité.
