part of 'api_service.dart';

// ─── Sandbox test IDs ─────────────────────────────────────────────────────────
//
// The published test IDs of one ID type, for the tester's "Test data" picker
// beside a number-only ID field (config/test_ids.dart). A `part` so it can
// reach the library-private Dio client and error mapper.

extension VerificationApiTestIds on VerificationApiService {
  /// `GET /sandbox/test-ids`. Sandbox and Development only: the server answers
  /// 404 anywhere else.
  Future<List<SandboxTestId>> sandboxTestIds(String country, String idType) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/sandbox/test-ids',
        queryParameters: {'country': country, 'idType': idType},
      );
      return sandboxTestIdsFrom(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }
}
