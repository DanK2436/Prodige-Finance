import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/app_config.dart';
import '../core/security/license_verifier.dart';
import '../core/security/pin_service.dart';
import '../core/security/secure_storage_service.dart';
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
    required AppDatabase db,
    required SecureStorageService storage,
    required BackendApiClient api,
  })  : _db = db,
        _storage = storage,
        _api = api,
        _state = SessionState(
          stage: AuthStage.splash,
          license: LicenseState.localTrial(),
        );

  static const _kTrialStartedSetting = 'trial_started_at';

  final AppDatabase _db;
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
      await _storage.saveLocalAccount(
        name: fullName.trim(),
        email: email.trim(),
        passwordHash: pwHash,
      );
      _state = _state.copyWith(
        stage: AuthStage.needsPinSetup,
        userName: fullName.trim(),
        userEmail: email.trim().toLowerCase(),
      );
      notifyListeners();
      return null;
    } catch (e) {
      return 'Impossible de créer le compte : $e';
    }
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      if (AppConfig.hasSupabase) {
        final res = await Supabase.instance.client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        if (res.session == null) return 'Identifiants incorrects';
        await refreshLicenseOnline(res.session!.accessToken);
      } else {
        final account = await _storage.getLocalAccount();
        if (account.email != email.trim().toLowerCase() ||
            account.passwordHash == null ||
            !PinService.verifyPin(password, account.passwordHash!)) {
          return 'Identifiants incorrects';
        }
      }

      final pinHash = await _storage.getPinHash();
      final onboarded = _db.getSetting('onboarding_done') == 'true';
      _state = _state.copyWith(
        stage: pinHash == null
            ? AuthStage.needsPinSetup
            : (onboarded ? AuthStage.authenticated : AuthStage.needsOnboarding),
        userEmail: email.trim().toLowerCase(),
      );
      notifyListeners();
      return null;
    } catch (_) {
      return 'Identifiants incorrects';
    }
  }

  /// Mode démonstration immédiat hors-ligne (pratique pour tester sur mobile/desktop).
  Future<void> enterDemoMode() async {
    final pinHash = PinService.hashPin('1234', iterations: 210000);
    await _storage.setPinHash(pinHash);
    await _storage.saveLocalAccount(
      name: 'Directeur Démo',
      email: 'demo@prodigefinance.cd',
      passwordHash: PinService.hashPin('DemoProdige2026!', iterations: 10000),
    );
    _db.seedDefaultData(
      companyName: 'Prodige Distribution SARL',
      currency: AppConfig.defaultCurrency,
      includeDemoData: true,
    );
    _db.setSetting('onboarding_done', 'true');
    _state = _state.copyWith(
      stage: AuthStage.authenticated,
      userName: 'Directeur Démo',
      userEmail: 'demo@prodigefinance.cd',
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
    if (wipeLocal) {
      await _storage.clearPinHash();
      _db.setSetting('onboarding_done', 'false');
    }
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

final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('AppDatabase must be overridden at startup');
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
    db: ref.watch(databaseProvider),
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
