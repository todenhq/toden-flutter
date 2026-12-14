part of 'api_service.dart';

// ─── Biometric consent (config/biometric_consent.dart) ───────────────────────
//
// The two calls the consent gate makes before the flow's first face capture.
// A `part` so they reach the library-private Dio client and error mapper. Both
// throw the mapped refusal; the caller (config/biometric_consent_flow.dart)
// decides what each failure means: the check asks nothing, the agreement keeps
// the screen, and a declined session ends the flow.

const Duration _kBiometricConsentTimeout = Duration(seconds: 8);

extension VerificationApiBiometricConsent on VerificationApiService {
  /// `POST /biometric-consent/check`: whether this session must ask. [body]
  /// is `{ sessionId?, step, document? }`. The raw answer, read by the caller.
  Future<Object?> biometricConsentCheck(Map<String, Object?> body) async {
    try {
      final response = await _dio.post<Object?>(
        '/api/v1/biometric-consent/check',
        data: body,
        options: Options(
          contentType: 'application/json',
          sendTimeout: _kBiometricConsentTimeout,
          receiveTimeout: _kBiometricConsentTimeout,
        ),
      );
      return response.data;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// `POST /biometric-consent/agree`: records that the person agreed to the
  /// text they were shown. [body] is `{ sessionId?, textVersion, text,
  /// locale, step }`.
  Future<Object?> biometricConsentAgree(Map<String, Object?> body) async {
    try {
      final response = await _dio.post<Object?>(
        '/api/v1/biometric-consent/agree',
        data: body,
        options: Options(contentType: 'application/json'),
      );
      return response.data;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }
}
