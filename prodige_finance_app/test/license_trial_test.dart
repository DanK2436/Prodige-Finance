import 'package:flutter_test/flutter_test.dart';
import 'package:prodige_finance_app/core/security/license_verifier.dart';

void main() {
  final now = DateTime.utc(2027, 3, 1, 12);

  group('Essai local de 14 jours', () {
    test('compté depuis le premier usage, pas depuis le lancement', () {
      final state = LicenseState.localTrial(
        now: now,
        startedAt: now.subtract(const Duration(days: 10)),
      );
      expect(state.status, LicenseStatus.trial);
      // Échéance = premier usage + 14 jours, soit 4 jours après « now ».
      expect(state.expiresAt, now.add(const Duration(days: 4)));
      expect(state.canWrite, isTrue);
    });

    test('expiré après 14 jours, quel que soit le nombre de relances', () {
      final start = now.subtract(const Duration(days: 15));
      for (var i = 0; i < 3; i++) {
        final state = LicenseState.localTrial(now: now, startedAt: start);
        expect(state.status, LicenseStatus.expired);
        expect(state.canWrite, isFalse);
      }
    });

    test('horloge reculée : essai bloqué', () {
      final state = LicenseState.localTrial(
        now: now,
        startedAt: now.subtract(const Duration(days: 1)),
        lastKnownUtc: now.add(const Duration(days: 20)),
      );
      expect(state.status, LicenseStatus.clockTampered);
      expect(state.canWrite, isFalse);
    });
  });

  group('earliestTrialStart', () {
    test('retient la plus ancienne trace (effacer une seule source ne suffit pas)', () {
      final fromStorage = now.subtract(const Duration(days: 3));
      final fromData = now.subtract(const Duration(days: 20));
      final start = LicenseState.earliestTrialStart([fromStorage, null, fromData], now: now);
      expect(start, fromData);
    });

    test('ignore les dates futures et retombe sur maintenant sans trace', () {
      expect(LicenseState.earliestTrialStart([null, null], now: now), now);
      expect(
        LicenseState.earliestTrialStart([now.add(const Duration(days: 30))], now: now),
        now,
      );
    });
  });

  test('appareil ayant déjà consommé l\'essai : écriture interdite', () {
    final state = LicenseEvaluator.trialAlreadyUsed(now: now);
    expect(state.canWrite, isFalse);
    expect(state.needsRenewal, isTrue);
  });
}
