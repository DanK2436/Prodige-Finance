import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodige_finance_admin/data/admin_api_client.dart';

/// Faux transport HTTP : enregistre les requêtes et renvoie des réponses prédéfinies.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responses);

  final Map<String, Object> responses;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = responses['${options.method} ${options.path}'] ?? {'error': 'not found'};
    final status = responses.containsKey('${options.method} ${options.path}') ? 200 : 404;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AdminApiClient _client(_FakeAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/admin'))..httpClientAdapter = adapter;
  return AdminApiClient(dio: dio);
}

void main() {
  test('connexion sans OTP : le jeton est conservé et envoyé ensuite', () async {
    final adapter = _FakeAdapter({
      'POST /login/initiate': {'otpRequired': false, 'token': 'jwt-admin'},
      'GET /dashboard': {'revenue': 1000},
    });
    final client = _client(adapter);

    await client.initiateLogin(email: 'admin@test.cd', password: 'mot-de-passe');
    expect(client.token, 'jwt-admin');

    await client.getDashboard();
    expect(adapter.requests.last.headers['Authorization'], 'Bearer jwt-admin');
  });

  test('connexion avec OTP : pas de jeton avant la vérification du code', () async {
    final adapter = _FakeAdapter({
      'POST /login/initiate': {'otpRequired': true},
      'POST /login/verify': {'token': 'jwt-apres-otp'},
    });
    final client = _client(adapter);

    await client.initiateLogin(email: 'admin@test.cd', password: 'mot-de-passe');
    expect(client.token, isNull);

    await client.verifyLoginOtp(email: 'admin@test.cd', otp: '123456');
    expect(client.token, 'jwt-apres-otp');
    expect(adapter.requests.last.data, {'email': 'admin@test.cd', 'otp': '123456'});
  });

  test('sans session, aucune en-tête Authorization n\'est envoyée', () async {
    final adapter = _FakeAdapter({'GET /users': {'users': <dynamic>[]}});
    final client = _client(adapter);

    await client.getUsers();
    expect(adapter.requests.last.headers.containsKey('Authorization'), isFalse);
  });

  test('getUsers renvoie la liste et une liste vide si absente', () async {
    final adapter = _FakeAdapter({
      'GET /users': {
        'users': [
          {'id': 'u1', 'email': 'a@b.cd'},
        ],
      },
      'GET /licenses': <String, dynamic>{},
    });
    final client = _client(adapter)..setToken('t');

    final users = await client.getUsers(q: 'a');
    expect(users.single['id'], 'u1');
    expect(adapter.requests.last.queryParameters['q'], 'a');

    expect(await client.getLicenses(), isEmpty);
  });

  test('updatePlan n\'envoie que les champs fournis, au format du serveur', () async {
    final adapter = _FakeAdapter({'PATCH /plans/pro': {'plan': <String, dynamic>{}}});
    final client = _client(adapter)..setToken('t');

    await client.updatePlan('pro', priceCents: 2500, active: false);
    expect(adapter.requests.last.data, {'price_cents': 2500, 'active': false});
  });

  test('essais par appareil : liste et réautorisation', () async {
    final adapter = _FakeAdapter({
      'GET /trial-devices': {
        'devices': [
          {'device_fingerprint': 'win-abc', 'user_id': 'u1'},
        ],
      },
      'DELETE /trial-devices/win-abc': <String, dynamic>{'ok': true},
    });
    final client = _client(adapter)..setToken('t');

    final devices = await client.getTrialDevices();
    expect(devices.single['device_fingerprint'], 'win-abc');

    await client.releaseTrialDevice('win-abc');
    expect(adapter.requests.last.method, 'DELETE');
    expect(adapter.requests.last.headers['Authorization'], 'Bearer t');
  });
}
