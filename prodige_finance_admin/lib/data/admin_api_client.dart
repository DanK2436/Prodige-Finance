import 'package:dio/dio.dart';
import '../core/config/admin_config.dart';

class AdminApiClient {
  AdminApiClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: '${AdminConfig.apiBaseUrl}/admin',
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ));

  final Dio _dio;
  String? _token;

  void setToken(String? token) => _token = token;
  String? get token => _token;

  Options get _authOpts => Options(
        headers: _token == null ? null : {'Authorization': 'Bearer $_token'},
      );

  Future<Map<String, dynamic>> initiateLogin({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/login/initiate',
      data: {'email': email, 'password': password},
    );
    final data = res.data ?? {};
    if (data['otpRequired'] == false && data['token'] is String) {
      _token = data['token'] as String;
    }
    return data;
  }

  Future<Map<String, dynamic>> verifyLoginOtp({
    required String email,
    required String otp,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/login/verify',
      data: {'email': email, 'otp': otp},
    );
    final data = res.data ?? {};
    _token = data['token'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> prepareOtpSettings({
    String? otpEmail,
    required String otpChannel,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/settings/otp/prepare',
      data: {
        'otpChannel': otpChannel,
        if (otpEmail != null && otpEmail.isNotEmpty) 'otpEmail': otpEmail,
      },
      options: _authOpts,
    );
    return res.data ?? {};
  }

  Future<Map<String, dynamic>> confirmOtpSettings({required String otp}) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/settings/otp/confirm',
      data: {'otp': otp},
      options: _authOpts,
    );
    return res.data ?? {};
  }

  Future<Map<String, dynamic>> getDashboard() async {
    final res = await _dio.get<Map<String, dynamic>>('/dashboard', options: _authOpts);
    return res.data ?? {};
  }

  Future<Map<String, dynamic>> getAnalytics() async {
    final res = await _dio.get<Map<String, dynamic>>('/analytics', options: _authOpts);
    return res.data ?? {};
  }

  Future<List<Map<String, dynamic>>> getUsers({String q = ''}) async {
    final res = await _dio.get<Map<String, dynamic>>('/users', queryParameters: {'q': q}, options: _authOpts);
    return (res.data?['users'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<void> setUserStatus(String userId, String status) async {
    await _dio.patch<void>('/users/$userId/status', data: {'status': status}, options: _authOpts);
  }

  Future<List<Map<String, dynamic>>> getLicenses() async {
    final res = await _dio.get<Map<String, dynamic>>('/licenses', options: _authOpts);
    return (res.data?['licenses'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<void> extendLicense(String licenseId, int days) async {
    await _dio.post<void>('/licenses/$licenseId/extend', data: {'days': days}, options: _authOpts);
  }

  Future<void> revokeLicense(String licenseId) async {
    await _dio.post<void>('/licenses/$licenseId/revoke', options: _authOpts);
  }

  Future<List<Map<String, dynamic>>> getPayments() async {
    final res = await _dio.get<Map<String, dynamic>>('/payments', options: _authOpts);
    return (res.data?['payments'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  /// Appareils ayant consommé l'essai gratuit (un seul essai par appareil).
  Future<List<Map<String, dynamic>>> getTrialDevices() async {
    final res = await _dio.get<Map<String, dynamic>>('/trial-devices', options: _authOpts);
    return (res.data?['devices'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  /// Réautorise un essai gratuit sur cet appareil.
  Future<void> releaseTrialDevice(String fingerprint) async {
    await _dio.delete<void>('/trial-devices/${Uri.encodeComponent(fingerprint)}', options: _authOpts);
  }

  Future<List<Map<String, dynamic>>> getAudit() async {
    final res = await _dio.get<Map<String, dynamic>>('/audit', options: _authOpts);
    return (res.data?['logs'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getSettings() async {
    final res = await _dio.get<Map<String, dynamic>>('/settings', options: _authOpts);
    return res.data ?? {};
  }

  /// [currentPassword] est exigé par le serveur pour changer l'e-mail, le mot de passe
  /// ou désactiver l'OTP.
  Future<Map<String, dynamic>> updateSettings({
    String? email,
    String? otpChannel,
    bool? otpEnabled,
    String? password,
    String? currentPassword,
  }) async {
    final res = await _dio.put<Map<String, dynamic>>(
      '/settings',
      data: {
        if (currentPassword != null) 'currentPassword': currentPassword,
        if (password != null) 'password': password,
        if (email != null) 'email': email,
        if (otpChannel != null) 'otpChannel': otpChannel,
        if (otpEnabled != null) 'otpEnabled': otpEnabled,
      },
      options: _authOpts,
    );
    return res.data ?? {};
  }

  Future<Map<String, dynamic>> sendTestEmail() async {
    final res = await _dio.post<Map<String, dynamic>>('/settings/test-email', options: _authOpts);
    return res.data ?? {};
  }

  Future<List<Map<String, dynamic>>> getPlans() async {
    final res = await _dio.get<Map<String, dynamic>>('/plans', options: _authOpts);
    return (res.data?['plans'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> updatePlan(
    String planId, {
    int? priceCents,
    String? name,
    String? description,
    int? durationDays,
    int? maxDevices,
    bool? active,
  }) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/plans/$planId',
      data: {
        if (priceCents != null) 'price_cents': priceCents,
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (durationDays != null) 'duration_days': durationDays,
        if (maxDevices != null) 'max_devices': maxDevices,
        if (active != null) 'active': active,
      },
      options: _authOpts,
    );
    return res.data?['plan'] as Map<String, dynamic>? ?? {};
  }

  Future<Map<String, dynamic>> getTreasury() async {
    final res = await _dio.get<Map<String, dynamic>>('/treasury', options: _authOpts);
    return res.data ?? {};
  }

  Future<Map<String, dynamic>> withdrawTreasury({
    required String provider,
    required String destination,
    required int amountCents,
    String currency = 'CDF',
    String? accountName,
    required String currentPassword,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/treasury/withdraw',
      data: {
        'currentPassword': currentPassword,
        'provider': provider,
        'destination': destination,
        'amountCents': amountCents,
        'currency': currency,
        if (accountName != null && accountName.isNotEmpty) 'accountName': accountName,
      },
      options: _authOpts,
    );
    return res.data ?? {};
  }
}
