import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Vérifie hors ligne la signature RS256 des jetons de licence émis par le serveur.
///
/// L'app n'embarque que la clé publique (modulus `n` et exposant `e` au format JWK,
/// encodés en base64url) : elle peut vérifier un jeton sans pouvoir en fabriquer.
/// Implémentation RSASSA-PKCS1-v1_5 + SHA-256 (RFC 8017 §8.2.2), sans dépendance.
class LicenseTokenVerifier {
  LicenseTokenVerifier({required String modulusB64Url, required String exponentB64Url})
      : _n = _bytesToBigInt(_b64UrlDecode(modulusB64Url)),
        _e = _bytesToBigInt(_b64UrlDecode(exponentB64Url)),
        _k = _b64UrlDecode(modulusB64Url).length;

  static const String expectedIssuer = 'prodige-finance-server';

  /// Préfixe DER DigestInfo pour SHA-256 (RFC 8017 §9.2, note 1).
  static const List<int> _sha256DigestInfoPrefix = [
    0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, //
    0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20,
  ];

  final BigInt _n;
  final BigInt _e;
  final int _k;

  /// Renvoie le payload si la signature et l'émetteur sont valides, sinon `null`.
  ///
  /// L'expiration (`exp`) n'est volontairement pas contrôlée ici : la tolérance
  /// hors ligne et l'échéance de la licence sont gérées par `LicenseEvaluator`.
  Map<String, dynamic>? verify(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final header = jsonDecode(utf8.decode(_b64UrlDecode(parts[0])));
      if (header is! Map || header['alg'] != 'RS256') return null;

      final signature = _b64UrlDecode(parts[2]);
      if (signature.length != _k) return null;
      final s = _bytesToBigInt(signature);
      if (s >= _n) return null;

      final em = _bigIntToBytes(s.modPow(_e, _n), _k);
      final hash = sha256.convert(ascii.encode('${parts[0]}.${parts[1]}')).bytes;
      if (!_constantTimeEquals(em, _expectedEncoding(hash))) return null;

      final payload = jsonDecode(utf8.decode(_b64UrlDecode(parts[1])));
      if (payload is! Map<String, dynamic>) return null;
      if (payload['iss'] != expectedIssuer) return null;
      return payload;
    } catch (_) {
      return null;
    }
  }

  /// EM = 0x00 || 0x01 || PS (0xFF…) || 0x00 || DigestInfo(SHA-256) || H
  Uint8List _expectedEncoding(List<int> hash) {
    final t = [..._sha256DigestInfoPrefix, ...hash];
    final psLength = _k - t.length - 3;
    if (psLength < 8) throw StateError('Clé RSA trop courte');
    return Uint8List.fromList([0x00, 0x01, ...List<int>.filled(psLength, 0xff), 0x00, ...t]);
  }

  static Uint8List _b64UrlDecode(String input) =>
      base64Url.decode(base64Url.normalize(input));

  static BigInt _bytesToBigInt(List<int> bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }

  static Uint8List _bigIntToBytes(BigInt value, int length) {
    final out = Uint8List(length);
    var v = value;
    final mask = BigInt.from(0xff);
    for (var i = length - 1; i >= 0; i--) {
      out[i] = (v & mask).toInt();
      v = v >> 8;
    }
    return out;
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
