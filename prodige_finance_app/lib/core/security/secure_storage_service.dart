import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements KeyValueStore {
  FlutterSecureKeyValueStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;
  final Map<String, String> _fallback = {};

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key) ?? _fallback[key];
    } catch (_) {
      return _fallback[key];
    }
  }

  @override
  Future<void> write(String key, String value) async {
    _fallback[key] = value;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Fallback en mémoire si le trousseau système est indisponible en environnement headless/test.
    }
  }

  @override
  Future<void> delete(String key) async {
    _fallback.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

class MemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;

  @override
  Future<void> delete(String key) async => _map.remove(key);
}

class SecureStorageService {
  SecureStorageService(this._store);

  final KeyValueStore _store;

  static const _kDbKey = 'pf_db_key_v1';
  static const _kPinHash = 'pf_pin_hash_v1';
  static const _kDeviceId = 'pf_device_id_v1';
  static const _kTrialStartedAt = 'pf_trial_started_at_v1';
  static const _kLicenseToken = 'pf_license_token_v1';
  static const _kLastVerifiedAt = 'pf_license_verified_at_v1';
  static const _kLastKnownUtc = 'pf_last_known_utc_v1';
  static const _kAutoLockMinutes = 'pf_autolock_minutes_v1';
  static const _kBiometricEnabled = 'pf_biometric_enabled_v1';
  static const _kLocalUserEmail = 'pf_local_user_email_v1';
  static const _kLocalUserName = 'pf_local_user_name_v1';
  static const _kLocalPasswordHash = 'pf_local_password_hash_v1';

  Future<String> getOrCreateDbKey() async {
    final existing = await _store.read(_kDbKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await _store.write(_kDbKey, hex);
    return hex;
  }

  /// Identifiant d'appareil envoyé au serveur (limite d'appareils, essai unique par appareil).
  ///
  /// Sous Windows, il est dérivé du MachineGuid : il survit à une réinstallation ou à
  /// l'effacement des données de l'app. Ailleurs, identifiant aléatoire persisté.
  Future<String> getOrCreateDeviceId() async {
    final hardware = await hardwareDeviceId();
    if (hardware != null) {
      await _store.write(_kDeviceId, hardware);
      return hardware;
    }
    final existing = await _store.read(_kDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await _store.write(_kDeviceId, id);
    return id;
  }

  /// Empreinte stable de la machine (Windows uniquement), hachée pour ne pas exposer le GUID brut.
  static Future<String?> hardwareDeviceId() async {
    if (!Platform.isWindows) return null;
    try {
      final res = await Process.run(
        'reg',
        ['query', r'HKLM\SOFTWARE\Microsoft\Cryptography', '/v', 'MachineGuid'],
      );
      final match = RegExp(r'MachineGuid\s+REG_SZ\s+([0-9a-fA-F-]{36})').firstMatch('${res.stdout}');
      if (match == null) return null;
      final digest = sha256.convert(utf8.encode('prodige-finance:${match.group(1)!.toLowerCase()}'));
      return 'win-${digest.toString().substring(0, 32)}';
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> getTrialStartedAt() async {
    final raw = await _store.read(_kTrialStartedAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setTrialStartedAt(DateTime dt) =>
      _store.write(_kTrialStartedAt, dt.toUtc().toIso8601String());

  Future<String?> getPinHash() => _store.read(_kPinHash);
  Future<void> setPinHash(String hash) => _store.write(_kPinHash, hash);
  Future<void> clearPinHash() => _store.delete(_kPinHash);

  Future<String?> getLicenseToken() => _store.read(_kLicenseToken);
  Future<void> setLicenseToken(String token) => _store.write(_kLicenseToken, token);

  Future<DateTime?> getLastVerifiedAt() async {
    final raw = await _store.read(_kLastVerifiedAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setLastVerifiedAt(DateTime dt) =>
      _store.write(_kLastVerifiedAt, dt.toUtc().toIso8601String());

  Future<DateTime?> getLastKnownUtc() async {
    final raw = await _store.read(_kLastKnownUtc);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> updateLastKnownUtc(DateTime dt) async {
    final current = await getLastKnownUtc();
    final utc = dt.toUtc();
    if (current == null || utc.isAfter(current)) {
      await _store.write(_kLastKnownUtc, utc.toIso8601String());
    }
  }

  Future<int> getAutoLockMinutes() async {
    final raw = await _store.read(_kAutoLockMinutes);
    return int.tryParse(raw ?? '') ?? 5;
  }

  Future<void> setAutoLockMinutes(int minutes) =>
      _store.write(_kAutoLockMinutes, minutes.toString());

  Future<bool> isBiometricEnabled() async =>
      (await _store.read(_kBiometricEnabled)) == 'true';

  Future<void> setBiometricEnabled(bool enabled) =>
      _store.write(_kBiometricEnabled, enabled ? 'true' : 'false');

  Future<void> saveLocalAccount({
    required String name,
    required String email,
    required String passwordHash,
  }) async {
    await _store.write(_kLocalUserName, name);
    await _store.write(_kLocalUserEmail, email.trim().toLowerCase());
    await _store.write(_kLocalPasswordHash, passwordHash);
  }

  Future<({String? name, String? email, String? passwordHash})> getLocalAccount() async {
    return (
      name: await _store.read(_kLocalUserName),
      email: await _store.read(_kLocalUserEmail),
      passwordHash: await _store.read(_kLocalPasswordHash),
    );
  }

  Future<void> clearSessionTokens() async {
    await _store.delete(_kLicenseToken);
  }
}
