part of 'api_service.dart';

// ─── A restored upload's picture ─────────────────────────────────────────────
//
// A resumed session's saved progress carries media ids, never bytes, so an
// upload made before the app was closed comes back as an id alone. The server
// serves the file back for preview, only for a document kind (ID sides, proof
// of address, company and supporting documents, a drawn signature included)
// whose id is in the session's own saved progress; anything else is a 404.
// Split from api_service.dart, a `part` so it can reach the Dio client.

/// The file behind a restored media id, for its preview only.
class SessionMediaPreview {
  final Uint8List bytes;

  /// `image/jpeg`, `image/png`, `image/webp` or `application/pdf`.
  final String contentType;

  const SessionMediaPreview({required this.bytes, required this.contentType});

  /// A PDF: shown as the page glyph, never decoded as a picture.
  bool get isPdf => contentType.toLowerCase().startsWith('application/pdf');
}

extension VerificationApiSessionMedia on VerificationApiService {
  /// `GET /session/:sessionId/media/:mediaId`: a preview of an upload the
  /// session's saved progress names, a JPEG of at most 640px (never the
  /// original, never a PDF). [deviceRef] is the device reference the session
  /// start sent (`FingerprintService.persistentDeviceId`), as
  /// [kDeviceIdHeader]: a session started on a device serves only that
  /// device. Throws [VerificationApiException] on any refusal (always a 404,
  /// whatever the reason) or a failed request.
  Future<SessionMediaPreview> sessionMediaPreview(
      String sessionId, String mediaId,
      {String? deviceRef}) async {
    final device = deviceRef?.trim();
    try {
      final response = await _dio.get<List<int>>(
        '/api/v1/session/${Uri.encodeComponent(sessionId)}'
        '/media/${Uri.encodeComponent(mediaId)}',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            if (device != null && device.isNotEmpty) kDeviceIdHeader: device,
          },
        ),
      );
      final bytes = Uint8List.fromList(response.data ?? const []);
      if (bytes.isEmpty) {
        throw const VerificationApiException(
            statusCode: 200, error: 'empty_media');
      }
      final type = response.headers.value(Headers.contentTypeHeader) ?? '';
      return SessionMediaPreview(bytes: bytes, contentType: type);
    } on DioException catch (e) {
      // The body is bytes here, so the mapper cannot read a code from it.
      // Not recorded as a network error: a missing preview never stops the flow.
      final status = e.response?.statusCode ?? 0;
      if (status == 404) {
        throw const VerificationApiException(
            statusCode: 404, error: 'not_found');
      }
      throw _mapDioError(e, recordNetwork: false);
    }
  }
}
