import 'package:dio/dio.dart';
import '../../core/config/app_config.dart';
import '../../core/network/result.dart';

class LicensePlanDto {
  const LicensePlanDto({
    required this.id,
    required this.name,
    required this.description,
    required this.durationDays,
    required this.priceCents,
    required this.currency,
    required this.maxDevices,
  });

  final String id;
  final String name;
  final String description;
  final int durationDays;
  final int priceCents;
  final String currency;
  final int maxDevices;

  factory LicensePlanDto.fromJson(Map<String, dynamic> json) => LicensePlanDto(
        id: json['id'] as String,
        name: json['name'] as String,
        description: (json['description'] as String?) ?? '',
        durationDays: (json['duration_days'] as num).toInt(),
        priceCents: (json['price_cents'] as num).toInt(),
        currency: (json['currency'] as String?) ?? 'CDF',
        maxDevices: (json['max_devices'] as num?)?.toInt() ?? 1,
      );
}

class PaymentOrderDto {
  const PaymentOrderDto({
    required this.paymentId,
    required this.reference,
    required this.checkoutUrl,
    required this.amountCents,
    required this.currency,
    this.ussdMerchantName = 'Prodige Finance',
    this.provider = 'MPESA',
  });

  final String paymentId;
  final String reference;
  final String checkoutUrl;
  final int amountCents;
  final String currency;
  final String ussdMerchantName;
  final String provider;
}

class BackendApiClient {
  BackendApiClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ));

  final Dio _dio;

  Future<Result<List<LicensePlanDto>>> fetchPlans() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/license/plans');
      final list = (res.data?['plans'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>()
          .map(LicensePlanDto.fromJson)
          .toList();
      return Success(list);
    } catch (e) {
      return Failure('Serveur de licences indisponible', e);
    }
  }

  Future<Result<Map<String, dynamic>>> fetchLicenseStatus({
    required String accessToken,
    required String deviceId,
    required String platform,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/license/status',
        queryParameters: {'deviceId': deviceId, 'platform': platform},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      return Success(res.data ?? const {});
    } on DioException catch (e) {
      // Code métier renvoyé par le serveur (ex. TRIAL_ALREADY_USED, DEVICE_LIMIT_REACHED).
      final data = e.response?.data;
      final code = data is Map ? data['code'] : null;
      if (code is String && code.isNotEmpty) return Failure(code, e);
      return Failure('Impossible de vérifier la licence en ligne', e);
    } catch (e) {
      return Failure('Impossible de vérifier la licence en ligne', e);
    }
  }

  Future<Result<PaymentOrderDto>> createMaishaPayOrder({
    required String accessToken,
    required String planId,
    String? customerPhone,
    String? customerEmail,
    String? customerName,
    String? provider,
  }) async {
    try {
      final usePublicEndpoint = accessToken.isEmpty || accessToken.startsWith('demo-user:');
      final endpoint = usePublicEndpoint ? '/payments/public-checkout' : '/payments/create';
      final res = await _dio.post<Map<String, dynamic>>(
        endpoint,
        data: {
          'planId': planId,
          if (customerPhone != null && customerPhone.isNotEmpty) 'phone': customerPhone,
          if (customerEmail != null && customerEmail.isNotEmpty) 'email': customerEmail,
          if (customerName != null && customerName.isNotEmpty) 'fullName': customerName,
          if (provider != null && provider.isNotEmpty) 'provider': provider,
        },
        options: usePublicEndpoint
            ? null
            : Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      final d = res.data ?? {};
      return Success(PaymentOrderDto(
        paymentId: d['paymentId'] as String,
        reference: d['reference'] as String,
        checkoutUrl: (d['checkoutUrl'] as String?) ?? '',
        amountCents: (d['amountCents'] as num).toInt(),
        currency: (d['currency'] as String?) ?? 'CDF',
        ussdMerchantName: (d['ussdMerchantName'] as String?) ?? 'Prodige Finance',
        provider: (d['provider'] as String?) ?? 'MPESA',
      ));
    } catch (e) {
      return Failure('Erreur lors de la création du paiement MaishaPay', e);
    }
  }

  /// Analytique utilisateur vers le serveur / Supabase (`analytics_events`).
  Future<void> trackEvent({
    required String eventName,
    required String platform,
    String? userId,
    Map<String, dynamic> metadata = const {},
  }) async {
    try {
      await _dio.post<void>(
        '/analytics/events',
        data: {
          'eventName': eventName,
          'platform': platform,
          if (userId != null) 'userId': userId,
          'metadata': metadata,
        },
      );
    } catch (_) {
      // L'analytique reste silencieuse hors-ligne.
    }
  }
}
