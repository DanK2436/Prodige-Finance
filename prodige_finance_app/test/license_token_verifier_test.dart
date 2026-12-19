import 'package:flutter_test/flutter_test.dart';
import 'package:prodige_finance_app/core/security/license_token_verifier.dart';
import 'package:prodige_finance_app/core/security/license_verifier.dart';

// Vecteurs générés avec le serveur Node (jsonwebtoken, RS256, clé RSA 2048 de test).
const _n = 'tAG6hytDSkv_zRtSQAXFWH0jwLoGJrEOtem9mbOsBR17pachTaFuxNAFfxYYbSX49aChUczkaNj-YQo2nh_dpQY1gDnuvkElEG5Y43LAH_60zTrpUv6ua1bYJ-H_w1XNxYzTFKrTElM86ijbDfb33OMJqjKC7r83ftJKKZo4C9qkVLsZNISnYjeycU1HbzP1MLmU8MTjCJ31vS5rXvPBaDtTNehGLjDbn2vclCvx6uEaIq-7OOS3P3pugZWCrmNQI3xQN6p1j3Y_mZ5NPS7WwxZM2d686EOwnIjFeKunKSlwsTy6AoOT3ow0xDNceYwr0jhJP5oLxQys8g-nsFf-BQ';
const _e = 'AQAB';
const _valid = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJwbGFuSWQiOiJwcm9fbW9udGhseSIsInBsYW5OYW1lIjoiUHJvIiwic3RhdHVzIjoiYWN0aXZlIiwibWF4RGV2aWNlcyI6MiwiZXhwaXJlc0F0IjoiMjAzMC0wMS0wMVQwMDowMDowMC4wMDBaIiwiaXNzIjoicHJvZGlnZS1maW5hbmNlLXNlcnZlciJ9.M57IWUVxODzp9QQoN4rIGsdj5DV2ZULB6gZea0L2lLiZvUwgWBeyhrDLlpt1DE8rRR5U7iUh9r4RhbNwcXZ5VD4M4SCIzzXYeOVj8ypGhS-_Im8c9iAsHEgP2_5tD0HMqKPKw6Ku6NnzOdisg45FfH2mCp-N9CLyCcZ4Lyn0hDBCgafXl6i3CHef514hCUMYavF8U-KN4SetKNVM0XRuiNESZnlwnfxekl7NNMCQQU8Hk92WWFwo3rIwn1gEV7KSZsv-I_A_Ue1mEE5Qk0mTg_DKir5_SPg77jyQoDlf3C-FU_tMqg93YUeYUCfYv77ZEbfMD_OfNmCrmahjDmGI5g';
const _otherKey = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJwbGFuSWQiOiJwcm9fbW9udGhseSIsInBsYW5OYW1lIjoiUHJvIiwic3RhdHVzIjoiYWN0aXZlIiwibWF4RGV2aWNlcyI6MiwiZXhwaXJlc0F0IjoiMjAzMC0wMS0wMVQwMDowMDowMC4wMDBaIiwiaXNzIjoicHJvZGlnZS1maW5hbmNlLXNlcnZlciJ9.APMfhTrnAs-qkBmygrLxqg_73WJQama2gOQ2V37qQGBc-kCcQM6LVMhUb2gjymwsxmfdYjksoJTmup_7Iuq-Cl22JhHHpBr_vggn_zKQuKBsFBIV5la3mTZR4jPrxi1FeVPBzSr5_LdqljRit0lZuxcW5kSXdt7e4o5bS0txsIHGY9zvRxBdOpcvXkPEwhCpurWGMB1PCcslLUvstA-EeNfWSCUhJZQJnUgM_JEwS9cbDwC9WdHKdtEb1vc4dXhjyiWCuOzymApagmhQ-wXiAiCsAoGYi03z3QD7jFSWFsg4f5yUd9FigEidc8wG95W8LrkZmAqsqDsmt5V5qS9lnA';
const _wrongIssuer = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJwbGFuSWQiOiJwcm9fbW9udGhseSIsInBsYW5OYW1lIjoiUHJvIiwic3RhdHVzIjoiYWN0aXZlIiwibWF4RGV2aWNlcyI6MiwiZXhwaXJlc0F0IjoiMjAzMC0wMS0wMVQwMDowMDowMC4wMDBaIiwiaXNzIjoiZXZpbCJ9.GUI_zdkNY97niQ8O3uZUGLpjtRwpHCsL2A0fyBze5kb3__JqELdKjE2iN5Y-Bpq1z64r4-hSPpBM-MtjpNTd9vPey7sIZi0CtJtePFQgtDwmGsXn1Alc6ZmIhqVsbcefS8GgwBflyglFFmagT4SkTU9PvqWdbxsWnPA8Vuv--4pPu3TFsbt9TC5jpll1SgQ1PdDvsvErRYfS3gEwnrDDmUbJZfLW9iBrYFcvHjM0xyjPN040LyODwP0kAvSECtDRaZD0Tw7HLRg12G_6TJ8irP7ZqfL1N6_XDZX4fUFCGa4Hsfjhu5MZ9koHfR8WipV40CNbdmfSSDmMVNsV1JGYFg';
const _hs256 = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJwbGFuSWQiOiJwcm9fbW9udGhseSIsInBsYW5OYW1lIjoiUHJvIiwic3RhdHVzIjoiYWN0aXZlIiwibWF4RGV2aWNlcyI6MiwiZXhwaXJlc0F0IjoiMjAzMC0wMS0wMVQwMDowMDowMC4wMDBaIiwiaXNzIjoicHJvZGlnZS1maW5hbmNlLXNlcnZlciJ9.uO3bccrosIzIUZiJ_wA4Vt0F3dIu2zXGohTZNzENHWE';
const _tampered = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJwbGFuSWQiOiJlbnRlcnByaXNlIiwicGxhbk5hbWUiOiJQcm8iLCJzdGF0dXMiOiJhY3RpdmUiLCJtYXhEZXZpY2VzIjoyLCJleHBpcmVzQXQiOiIyMDk5LTAxLTAxVDAwOjAwOjAwLjAwMFoiLCJpc3MiOiJwcm9kaWdlLWZpbmFuY2Utc2VydmVyIn0.M57IWUVxODzp9QQoN4rIGsdj5DV2ZULB6gZea0L2lLiZvUwgWBeyhrDLlpt1DE8rRR5U7iUh9r4RhbNwcXZ5VD4M4SCIzzXYeOVj8ypGhS-_Im8c9iAsHEgP2_5tD0HMqKPKw6Ku6NnzOdisg45FfH2mCp-N9CLyCcZ4Lyn0hDBCgafXl6i3CHef514hCUMYavF8U-KN4SetKNVM0XRuiNESZnlwnfxekl7NNMCQQU8Hk92WWFwo3rIwn1gEV7KSZsv-I_A_Ue1mEE5Qk0mTg_DKir5_SPg77jyQoDlf3C-FU_tMqg93YUeYUCfYv77ZEbfMD_OfNmCrmahjDmGI5g';

void main() {
  final verifier = LicenseTokenVerifier(modulusB64Url: _n, exponentB64Url: _e);

  group('LicenseTokenVerifier (RS256)', () {
    test('accepte un jeton signé par le serveur', () {
      final payload = verifier.verify(_valid);
      expect(payload, isNotNull);
      expect(payload!['planId'], 'pro_monthly');
      expect(payload['maxDevices'], 2);
    });

    test('rejette un payload modifié (plan et échéance falsifiés)', () {
      expect(verifier.verify(_tampered), isNull);
    });

    test('rejette un jeton signé par une autre clé', () {
      expect(verifier.verify(_otherKey), isNull);
    });

    test('rejette un autre émetteur', () {
      expect(verifier.verify(_wrongIssuer), isNull);
    });

    test('rejette HS256 (confusion d\'algorithme) et les jetons malformés', () {
      expect(verifier.verify(_hs256), isNull);
      expect(verifier.verify('pas.un.jeton'), isNull);
      expect(verifier.verify(''), isNull);
    });
  });

  group('LicenseEvaluator.readTrustedPayload', () {
    test('sans clé publique, refuse le jeton en release', () {
      expect(LicenseEvaluator.readTrustedPayload(_valid, allowUnverified: false), isNull);
    });

    test('avec clé publique, refuse un jeton falsifié même en debug', () {
      expect(
        LicenseEvaluator.readTrustedPayload(_tampered, verifier: verifier, allowUnverified: true),
        isNull,
      );
    });

    test('jeton invalide : état bloquant, écriture interdite', () {
      final state = LicenseEvaluator.invalidToken();
      expect(state.canWrite, isFalse);
      expect(state.needsRenewal, isTrue);
    });
  });
}
