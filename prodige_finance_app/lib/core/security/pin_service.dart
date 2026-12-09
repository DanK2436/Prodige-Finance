import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// Hachage sécurisé du code PIN via PBKDF2-HMAC-SHA256 (>= 210 000 itérations, sel unique).
/// Référence : Lot1_Documentation/lot1/02_securite.md
class PinService {
  PinService._();

  static const int defaultIterations = 210000;
  static const int _keyLength = 32;

  static Uint8List generateSalt([int length = 16]) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  static String hashPin(
    String pin, {
    Uint8List? salt,
    int iterations = defaultIterations,
  }) {
    final actualSalt = salt ?? generateSalt();
    final derived = pbkdf2HmacSha256(
      password: utf8.encode(pin),
      salt: actualSalt,
      iterations: iterations,
      keyLength: _keyLength,
    );
    return 'pbkdf2_sha256\$$iterations\$${base64Encode(actualSalt)}\$${base64Encode(derived)}';
  }

  static bool verifyPin(String pin, String encodedHash) {
    final parts = encodedHash.split('\$');
    if (parts.length != 4 || parts[0] != 'pbkdf2_sha256') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 10000) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final actual = pbkdf2HmacSha256(
      password: utf8.encode(pin),
      salt: salt,
      iterations: iterations,
      keyLength: expected.length,
    );
    return _constantTimeEquals(actual, expected);
  }

  static Uint8List pbkdf2HmacSha256({
    required List<int> password,
    required List<int> salt,
    required int iterations,
    required int keyLength,
  }) {
    final hmac = Hmac(sha256, password);
    const hashLen = 32;
    final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
    final output = BytesBuilder();

    for (var block = 1; block <= blockCount; block++) {
      final blockBytes = Uint8List(4)
        ..buffer.asByteData().setUint32(0, block, Endian.big);
      final initial = Uint8List(salt.length + 4)
        ..setAll(0, salt)
        ..setAll(salt.length, blockBytes);

      var u = Uint8List.fromList(hmac.convert(initial).bytes);
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      output.add(t);
    }

    return Uint8List.fromList(output.toBytes().sublist(0, keyLength));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// Protection anti-brute-force sur le PIN (5 essais -> 30 s, doublé à chaque série).
class PinLockoutState {
  const PinLockoutState({
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  final int failedAttempts;
  final DateTime? lockedUntil;

  bool isLocked(DateTime now) => lockedUntil != null && now.isBefore(lockedUntil!);

  Duration remainingLock(DateTime now) {
    if (lockedUntil == null || !now.isBefore(lockedUntil!)) return Duration.zero;
    return lockedUntil!.difference(now);
  }

  PinLockoutState registerFailure(DateTime now) {
    final next = failedAttempts + 1;
    if (next % 5 == 0) {
      final series = (next ~/ 5) - 1;
      final seconds = 30 * (1 << series.clamp(0, 6));
      return PinLockoutState(
        failedAttempts: next,
        lockedUntil: now.add(Duration(seconds: seconds)),
      );
    }
    return PinLockoutState(failedAttempts: next, lockedUntil: lockedUntil);
  }

  PinLockoutState reset() => const PinLockoutState();
}
