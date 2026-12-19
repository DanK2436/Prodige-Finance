import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/app_config.dart';
import '../core/security/license_verifier.dart';
import '../core/security/pin_service.dart';
import '../core/security/secure_storage_service.dart';
import '../data/local/account_databases.dart';
import '../data/local/app_database.dart';
import '../data/remote/api_client.dart';
import '../data/repositories/finance_repository.dart';
import '../domain/models/entities.dart';

enum AuthStage {
  splash,
  unauthenticated,
  needsPinSetup,
  needsOnboarding,
  locked,
  authenticated,
}

class SessionState {
  const SessionState({
    required this.stage,
    required this.license,
    this.userName = 'Propriétaire',
    this.userEmail = '',
    this.role = AppRole.owner,
    this.biometricEnabled = false,
    this.autoLockMinutes = 5,
    this.lockout = const PinLockoutState(),
    this.isOnline = false,
  });

  final AuthStage stage;
  final LicenseState license;
  final String userName;
  final String userEmail;
  final AppRole role;
  final bool biometricEnabled;
  final int autoLockMinutes;
  final PinLockoutState lockout;
  final bool isOnline;

  SessionState copyWith({
    AuthStage? stage,
    LicenseState? license,
    String? userName,
    String? userEmail,
    AppRole? role,
    bool? biometricEnabled,
    int? autoLockMinutes,
    PinLockoutState? lockout,
    bool? isOnline,
  }) {
    return SessionState(
      stage: stage ?? this.stage,
      license: license ?? this.license,
      userName: userName ?? this.userName,
      userEmail: userEmail ?? this.userEmail,
      role: role ?? this.role,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      lockout: lockout ?? this.lockout,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}

class SessionController extends ChangeNotifier {
  SessionController({
    required AccountDatabases databases,
    required SecureStorageService storage,
    required BackendApiClient api,
  })  : _dbs = databases,
        _storage = storage,
        _api = api,
        _state = SessionState(
          stage: AuthStage.splash,
          license: LicenseState.localTrial(),
        );

  static const _kTrialStartedSetting = 'trial_started_at';

  /// Bases par compte ; [_db] est toujours celle du compte actif.
  final AccountDatabases _dbs;
  AppDatabase get _db => _dbs.current;
  final SecureStorageService _storage;
  final BackendApiClient _api;

  SessionState _state;
  SessionState get state => _state;

  Future<void> bootstrap() async {
    await _storage.updateLastKnownUtc(DateTime.now());
    final pinHash = await _storage.getPinHash();
    final account = await _storage.getLocalAccount();
    final autoLock = await _storage.getAutoLockMinutes();
    final bio = await _storage.isBiometricEnabled();
    final onboarded = _db.getSetting('onboarding_done') == 'true';

    final license = await _loadLicense();

    AuthStage nextStage;
    if (account.email == null || account.email!.isEmpty) {
      nextStage = onboarded ? (pinHash != null ? AuthStage.locked : AuthStage.authenticated) : AuthStage.unauthenticated;
    } else if (pinHash == null || pinHash.isEmpty) {
      nextStage = AuthStage.needsPinSetup;
    } else if (!onboarded) {
      nextStage = AuthStage.needsOnboarding;
    } else {
      nextStage = AuthStage.locked;
    }

    _state = _state.copyWith(
      stage: nextStage,
      license: license,
      userName: account.name ?? 'Propriétaire',
      userEmail: account.email ?? '',
      autoLockMinutes: autoLock,
      biometricEnabled: bio,
    );
    notifyListeners();

    _api.trackEvent(
      eventName: 'app_open',
      platform: 'flutter',
      metadata: {'stage': nextStage.name},
    );
  }

  Future<LicenseState> _loadLicense() async {
    final token = await _storage.getLicenseToken();
    final lastVerified = await _storage.getLastVerifiedAt();
    final lastKnown = await _storage.getLastKnownUtc();
    if (token != null) {
      final payload = LicenseEvaluator.readTrustedPayload(token);
      if (payload == null) {
        // Jeton falsifié ou non vérifiable : on bloque au lieu de retomber sur l'essai.
        return LicenseEvaluator.invalidToken();
      }
      final exp = DateTime.tryParse(payload['expiresAt'] as String? ?? '') ??
          DateTime.now().toUtc().add(const Duration(days: 14));
      return LicenseEvaluator.evaluate(
        planId: (payload['planId'] as String?) ?? 'trial_14d',
        planName: (payload['planName'] as String?) ?? 'Essai gratuit',
        rawStatus: (payload['status'] as String?) ?? 'trial',
        expiresAt: exp,
        maxDevices: (payload['maxDevices'] as num?)?.toInt() ?? 1,
        lastVerifiedAt: lastVerified,
        lastKnownUtc: lastKnown,
      );
    }
    return _localTrial();
  }

  /// Essai local sans licence serveur, compté depuis le PREMIER usage connu de l'appareil.
  ///
  /// Sources : stockage sécurisé, base locale (réglage + plus ancienne donnée enregistrée).
  /// La plus ancienne l'emporte et elle est réécrite partout : effacer une seule source
  /// ne remet pas l'essai à zéro. Avant, l'essai repartait de « maintenant » à chaque lancement.
  Future<LicenseState> _localTrial() async {
    final fromStorage = await _storage.getTrialStartedAt();
    final fromDbSetting = DateTime.tryParse(_db.getSetting(_kTrialStartedSetting) ?? '');
    final fromData = _db.earliestRecordedActivity();
    final start = LicenseState.earliestTrialStart([fromStorage, fromDbSetting, fromData]);

    if (fromStorage == null || !fromStorage.isAtSameMomentAs(start)) {
      await _storage.setTrialStartedAt(start);
    }
    final startIso = start.toUtc().toIso8601String();
    if (_db.getSetting(_kTrialStartedSetting) != startIso) {
      _db.setSetting(_kTrialStartedSetting, startIso);
    }

    return LicenseState.localTrial(
      startedAt: start,
      lastKnownUtc: await _storage.getLastKnownUtc(),
    );
  }

  /// Rend [email] compte actif de l'appareil : sa propre base, et un nouveau PIN
  /// si c'est un autre compte que le précédent (le PIN de l'un ne doit pas ouvrir l'autre).
  Future<void> _adoptAccount({
    required String name,
    required String email,
    required String passwordHash,
  }) async {
    final normalized = email.trim().toLowerCase();
    final previous = await _storage.getLocalAccount();
    if (previous.email != null && previous.email != normalized) {
      await _storage.clearPinHash();
    }
    await _storage.saveLocalAccount(name: name, email: normalized, passwordHash: passwordHash);
    _dbs.switchToEmail(normalized);
  }

  Future<String?> register({
    required String fullName,
    required String email,
    required String password,
    String phone = '',
  }) async {
    try {
      if (AppConfig.hasSupabase) {
        await Supabase.instance.client.auth.signUp(
          email: email.trim(),
          password: password,
          data: {'full_name': fullName.trim(), 'phone': phone.trim()},
        );
      }
      final pwHash = PinService.hashPin(password, iterations: 10000);
      await _adoptAccount(name: fullName.trim(), email: email, passwordHash: pwHash);
      _state = _state.copyWith(
        stage: AuthStage.needsPinSetup,
        userName: fullName.trim(),
        userEmail: email.trim().toLowerCase(),
      );
      notifyListeners();
      return null;
    } on AuthRetryableFetchException {
      return 'Connexion internet requise pour créer un compte.';
    } on SocketException {
      return 'Connexion internet requise pour créer un compte.';
    } on AuthException catch (e) {
      return _authErrorMessage(e);
    } catch (_) {
      return 'Impossible de créer le compte pour le moment. Réessayez.';
    }
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      if (AppConfig.hasSupabase) {
        try {
          final res = await Supabase.instance.client.auth.signInWithPassword(
            email: email.trim(),
            password: password,
          );
          if (res.session == null) return 'Identifiants incorrects';
          final meta = res.user?.userMetadata ?? const <String, dynamic>{};
          final metaName = (meta['full_name'] as String?)?.trim();
          await _adoptAccount(
            name: (metaName == null || metaName.isEmpty) ? email.trim().split('@').first : metaName,
            email: email,
            // Permet la reconnexion hors ligne de ce compte sur cet appareil.
            passwordHash: PinService.hashPin(password, iterations: 10000),
          );
          await refreshLicenseOnline(res.session!.accessToken);
        } on AuthRetryableFetchException {
          // Pas de réseau : l'app reste utilisable hors ligne avec le dernier compte de l'appareil.
          if (!await _verifyLocalAccount(email, password)) {
            return 'Pas de connexion internet. Hors ligne, seul le dernier compte utilisé '
                'sur cet appareil peut se connecter.';
          }
        } on SocketException {
          if (!await _verifyLocalAccount(email, password)) {
            return 'Pas de connexion internet. Hors ligne, seul le dernier compte utilisé '
                'sur cet appareil peut se connecter.';
          }
        }
      } else {
        if (!await _verifyLocalAccount(email, password)) return 'Identifiants incorrects';
      }

      final account = await _storage.getLocalAccount();
      final pinHash = await _storage.getPinHash();
      final onboarded = _db.getSetting('onboarding_done') == 'true';
      _state = _state.copyWith(
        stage: pinHash == null
            ? AuthStage.needsPinSetup
            : (onboarded ? AuthStage.authenticated : AuthStage.needsOnboarding),
        userName: account.name ?? 'Propriétaire',
        userEmail: email.trim().toLowerCase(),
        license: await _loadLicense(),
      );
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      return _authErrorMessage(e);
    } catch (_) {
      return 'Connexion impossible pour le moment. Réessayez.';
    }
  }

  /// Vérifie le compte enregistré sur l'appareil (connexion hors ligne) et ouvre sa base.
  Future<bool> _verifyLocalAccount(String email, String password) async {
    final account = await _storage.getLocalAccount();
    final ok = account.email == email.trim().toLowerCase() &&
        account.passwordHash != null &&
        PinService.verifyPin(password, account.passwordHash!);
    if (ok) _dbs.switchToEmail(account.email);
    return ok;
  }

  /// Message clair pour les erreurs d'authentification Supabase les plus courantes.
  static String _authErrorMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
      return 'E-mail ou mot de passe incorrect.';
    }
    if (msg.contains('not confirmed')) {
      return 'Confirmez votre adresse e-mail (lien reçu par e-mail) avant de vous connecter.';
    }
    if (msg.contains('already registered') || msg.contains('already exists')) {
      return 'Un compte existe déjà avec cet e-mail. Connectez-vous.';
    }
    if (msg.contains('password')) {
      return 'Mot de passe refusé : choisissez-en un plus long et plus complexe.';
    }
    if (msg.contains('rate limit') || e.statusCode == '429') {
      return 'Trop de tentatives. Patientez quelques minutes puis réessayez.';
    }
    return 'Authentification impossible : ${e.message}';
  }

  /// Mode démonstration hors ligne, dans une base DÉDIÉE : les données d'exemple
  /// n'apparaissent jamais dans un vrai compte, et le compte local (identifiants, PIN)
  /// n'est pas modifié. Quitter la démo (déconnexion) ramène à la base du compte.
  Future<void> enterDemoMode() async {
    _dbs.switchTo(AccountDatabases.demoKey);
    _db.seedDefaultData(
      companyName: 'Prodige Distribution SARL',
      currency: AppConfig.defaultCurrency,
      includeDemoData: true,
    );
    _db.setSetting('onboarding_done', 'true');
    _state = _state.copyWith(
      stage: AuthStage.authenticated,
      userName: 'Mode démonstration',
      userEmail: '',
      license: await _localTrial(),
    );
    notifyListeners();
  }

  Future<void> setupPin(String pin, {bool enableBiometric = false}) async {
    final hash = PinService.hashPin(pin);
    await _storage.setPinHash(hash);
    await _storage.setBiometricEnabled(enableBiometric);
    final onboarded = _db.getSetting('onboarding_done') == 'true';
    _state = _state.copyWith(
      biometricEnabled: enableBiometric,
      stage: onboarded ? AuthStage.authenticated : AuthStage.needsOnboarding,
    );
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String companyName,
    required String sector,
    required String currency,
    required double taxRate,
    required bool seedDemo,
  }) async {
    _db.seedDefaultData(
      companyName: companyName,
      currency: currency,
      includeDemoData: seedDemo,
    );
    final repo = FinanceRepository(_db);
    final current = repo.getCompany();
    repo.saveCompany(
      current.copyWith(
        name: companyName,
        sector: sector,
        currency: currency,
        defaultTaxRate: taxRate,
      ),
    );
    _db.setSetting('onboarding_done', 'true');
    _state = _state.copyWith(stage: AuthStage.authenticated);
    notifyListeners();
  }

  Future<bool> unlockWithPin(String pin) async {
    final now = DateTime.now();
    if (_state.lockout.isLocked(now)) return false;

    final savedHash = await _storage.getPinHash();
    if (savedHash == null || PinService.verifyPin(pin, savedHash)) {
      _state = _state.copyWith(
        stage: AuthStage.authenticated,
        lockout: _state.lockout.reset(),
      );
      notifyListeners();
      return true;
    }

    _state = _state.copyWith(lockout: _state.lockout.registerFailure(now));
    notifyListeners();
    return false;
  }

  void unlockViaBiometric() {
    _state = _state.copyWith(
      stage: AuthStage.authenticated,
      lockout: _state.lockout.reset(),
    );
    notifyListeners();
  }

  void lock() {
    if (_state.stage == AuthStage.authenticated) {
      _state = _state.copyWith(stage: AuthStage.locked);
      notifyListeners();
    }
  }

  Future<void> signOut({bool wipeLocal = false}) async {
    await _storage.clearSessionTokens();
    if (AppConfig.hasSupabase) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
    }
    if (wipeLocal && !_dbs.isDemo) {
      await _storage.clearPinHash();
      _db.setSetting('onboarding_done', 'false');
    }
    final account = await _storage.getLocalAccount();
    _dbs.switchToEmail(account.email);
    _state = _state.copyWith(stage: AuthStage.unauthenticated);
    notifyListeners();
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    await _storage.setAutoLockMinutes(minutes);
    _state = _state.copyWith(autoLockMinutes: minutes);
    notifyListeners();
  }

  Future<void> refreshLicenseOnline(String accessToken) async {
    final deviceId = await _storage.getOrCreateDeviceId();
    final res = await _api.fetchLicenseStatus(
      accessToken: accessToken,
      deviceId: deviceId,
      platform: 'flutter',
    );
    res.when(
      success: (data) async {
        final token = data['token'] as String?;
        if (token != null) {
          await _storage.setLicenseToken(token);
          await _storage.setLastVerifiedAt(DateTime.now().toUtc());
          final updated = await _loadLicense();
          _state = _state.copyWith(license: updated, isOnline: true);
          notifyListeners();
        }
      },
      failure: (code, _) {
        if (code == 'TRIAL_ALREADY_USED') {
          // Le serveur refuse un 2e essai gratuit sur cet appareil (nouveau compte, réinstallation…).
          _state = _state.copyWith(license: LicenseEvaluator.trialAlreadyUsed());
          notifyListeners();
        }
      },
    );
  }

  /// DEBUG UNIQUEMENT : simule une licence payée quand le serveur est injoignable.
  /// Ignoré en build release (sinon il suffirait de couper le réseau pour s'activer).
  void activateLocalLicense({
    required String planId,
    required String planName,
    required int durationDays,
    required int maxDevices,
  }) {
    if (!kDebugMode) return;
    final next = LicenseState(
      planId: planId,
      planName: planName,
      status: LicenseStatus.active,
      expiresAt: DateTime.now().toUtc().add(Duration(days: durationDays)),
      maxDevices: maxDevices,
      lastVerifiedAt: DateTime.now().toUtc(),
      offlineDaysRemaining: 7,
    );
    _state = _state.copyWith(license: next);
    notifyListeners();
  }
}

/// Bases par compte, ouvertes au démarrage (voir main.dart).
final accountDatabasesProvider = ChangeNotifierProvider<AccountDatabases>((ref) {
  throw UnimplementedError('AccountDatabases must be overridden at startup');
});

/// Base du compte actif : change quand on se connecte avec un autre compte ou en démo.
final databaseProvider = Provider<AppDatabase>((ref) {
  return ref.watch(accountDatabasesProvider).current;
});

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(FlutterSecureKeyValueStore());
});

final apiClientProvider = Provider<BackendApiClient>((ref) => BackendApiClient());

final repositoryProvider = Provider<FinanceRepository>((ref) {
  return FinanceRepository(ref.watch(databaseProvider));
});

final sessionProvider = ChangeNotifierProvider<SessionController>((ref) {
  return SessionController(
    // read (et non watch) : la session doit survivre à un changement de base.
    databases: ref.read(accountDatabasesProvider),
    storage: ref.watch(secureStorageProvider),
    api: ref.watch(apiClientProvider),
  );
});

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

/// Incrémenté à chaque écriture métier pour rafraîchir Dashboard, Stocks, Factures, etc.
final dataVersionProvider = StateProvider<int>((ref) => 0);

void notifyDataChanged(WidgetRef ref) {
  ref.read(dataVersionProvider.notifier).state++;
}
