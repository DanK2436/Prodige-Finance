import 'dart:convert';
import '../config/app_config.dart';

enum LicenseStatus {
  trial,
  active,
  grace,
  expired,
  suspended,
  clockTampered,
}

class LicenseState {
  const LicenseState({
    required this.planId,
    required this.planName,
    required this.status,
    required this.expiresAt,
    required this.maxDevices,
    this.lastVerifiedAt,
    this.offlineDaysRemaining = 7,
  });

  final String planId;
  final String planName;
  final LicenseStatus status;
  final DateTime expiresAt;
  final int maxDevices;
  final DateTime? lastVerifiedAt;
  final int offlineDaysRemaining;

  bool get canWrite =>
      status == LicenseStatus.trial || status == LicenseStatus.active;

  bool get canReadAndExport =>
      canWrite || status == LicenseStatus.grace;

  bool get needsRenewal =>
      status == LicenseStatus.expired ||
      status == LicenseStatus.suspended ||
      status == LicenseStatus.clockTampered;

  int get daysUntilExpiration =>
      expiresAt.difference(DateTime.now().toUtc()).inDays;

  factory LicenseState.localTrial({DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    return LicenseState(
      planId: 'trial_14d',
      planName: 'Essai gratuit 14 jours',
      status: LicenseStatus.trial,
      expiresAt: current.add(const Duration(days: 14)),
      maxDevices: 1,
      lastVerifiedAt: current,
      offlineDaysRemaining: AppConfig.offlineLicenseGraceDays,
    );
  }
}

/// Évalue la validité d'une licence (états trial/active/grace/expired/suspended,
/// tolérance hors-ligne 7 jours et détection d'horloge reculée).
class LicenseEvaluator {
  const LicenseEvaluator._();

  static LicenseState evaluate({
    required String planId,
    required String planName,
    required String rawStatus,
    required DateTime expiresAt,
    required int maxDevices,
    required DateTime? lastVerifiedAt,
    required DateTime? lastKnownUtc,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toUtc();

    // Détection d'horloge reculée (> 5 minutes de tolérance NTP)
    if (lastKnownUtc != null &&
        current.isBefore(lastKnownUtc.subtract(const Duration(minutes: 5)))) {
      return LicenseState(
        planId: planId,
        planName: planName,
        status: LicenseStatus.clockTampered,
        expiresAt: expiresAt,
        maxDevices: maxDevices,
        lastVerifiedAt: lastVerifiedAt,
        offlineDaysRemaining: 0,
      );
    }

    if (rawStatus == 'suspended') {
      return LicenseState(
        planId: planId,
        planName: planName,
        status: LicenseStatus.suspended,
        expiresAt: expiresAt,
        maxDevices: maxDevices,
        lastVerifiedAt: lastVerifiedAt,
        offlineDaysRemaining: 0,
      );
    }

    final graceLimit = expiresAt.add(const Duration(days: 7));
    final offlineRemaining = lastVerifiedAt == null
        ? AppConfig.offlineLicenseGraceDays
        : AppConfig.offlineLicenseGraceDays -
            current.difference(lastVerifiedAt.toUtc()).inDays;

    if (offlineRemaining <= 0 && AppConfig.hasSupabase) {
      return LicenseState(
        planId: planId,
        planName: planName,
        status: LicenseStatus.expired,
        expiresAt: expiresAt,
        maxDevices: maxDevices,
        lastVerifiedAt: lastVerifiedAt,
        offlineDaysRemaining: 0,
      );
    }

    if (current.isAfter(graceLimit)) {
      return LicenseState(
        planId: planId,
        planName: planName,
        status: LicenseStatus.expired,
        expiresAt: expiresAt,
        maxDevices: maxDevices,
        lastVerifiedAt: lastVerifiedAt,
        offlineDaysRemaining: offlineRemaining.clamp(0, 7),
      );
    }

    if (current.isAfter(expiresAt)) {
      return LicenseState(
        planId: planId,
        planName: planName,
        status: LicenseStatus.grace,
        expiresAt: expiresAt,
        maxDevices: maxDevices,
        lastVerifiedAt: lastVerifiedAt,
        offlineDaysRemaining: offlineRemaining.clamp(0, 7),
      );
    }

    return LicenseState(
      planId: planId,
      planName: planName,
      status: rawStatus == 'trial' ? LicenseStatus.trial : LicenseStatus.active,
      expiresAt: expiresAt,
      maxDevices: maxDevices,
      lastVerifiedAt: lastVerifiedAt,
      offlineDaysRemaining: offlineRemaining.clamp(0, 7),
    );
  }

  /// Décode le payload d'un jeton JWT signé émis par le serveur.
  static Map<String, dynamic>? decodeJwtPayload(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      return map is Map<String, dynamic> ? map : null;
    } catch (_) {
      return null;
    }
  }
}
