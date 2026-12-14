part of 'api_service.dart';

// ─── Sandbox sample documents ────────────────────────────────────────────────
//
// The server's own invented documents a tester may pick in place of a capture
// (config/sample_documents.dart). Split from api_service.dart, a `part` so it
// can reach the library-private Dio client and error mapper.

/// PURE. The sample's image on the server this SDK talks to ([baseUrl]), so it
/// loads where the server's public address does not (a dev tunnel, an
/// emulator). Any other URL is left as it is.
String sampleImageOnServer(String imageUrl, String baseUrl) {
  final match = RegExp(r'/api/(?:kyc|v1)/assets/sample-documents/([A-Za-z0-9._-]+)$').firstMatch(imageUrl);
  if (match == null) return imageUrl;
  final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  return '$base/api/v1/assets/sample-documents/${match.group(1)}';
}

extension VerificationApiSampleDocuments on VerificationApiService {
  /// `GET /sample-documents`. Sandbox only: the server refuses it anywhere else.
  Future<List<SampleDocument>> sampleDocuments() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/v1/sample-documents');
      final list = response.data?['samples'];
      return [
        for (final row in (list is List ? list : const []))
          if (SampleDocument.fromJson(row) case final SampleDocument s)
            SampleDocument(
              id: s.id,
              kind: s.kind,
              label: s.label,
              mediaTypes: s.mediaTypes,
              documents: s.documents,
              imageUrl: sampleImageOnServer(s.imageUrl, baseUrl),
              width: s.width,
              height: s.height,
            ),
      ];
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// The sample's image, remembered as the sample so its upload names it.
  Future<PickedSample> downloadSample(SampleDocument sample) async {
    try {
      final response = await _dio.get<List<int>>(
        sample.imageUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = Uint8List.fromList(response.data ?? const []);
      if (bytes.isEmpty) throw StateError('empty sample image');
      rememberSampleBytes(bytes, sample.id);
      return PickedSample(sample, bytes);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// `POST /upload/sample`: the server stores its own copy of the sample as
  /// this caller's upload and answers its mediaId, as an upload would.
  Future<String> uploadSample(String sampleId, String type) async {
    try {
      final sessionId = _uploadSessionId();
      final uploadDeviceId = await _uploadDeviceId();
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/upload/sample',
        data: {'sampleId': sampleId, 'type': type, if (sessionId != null) 'sessionId': sessionId},
        options: Options(
          contentType: 'application/json',
          headers: {if (uploadDeviceId != null) kDeviceIdHeader: uploadDeviceId},
        ),
      );
      return UploadResponse.fromJson(res.data!).mediaId;
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackError: 'upload_failed');
    }
  }
}
