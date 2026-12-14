import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/liveness/signed_capture.dart' show uploadSha256;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── A document photo the SDK's own camera took is hashed for signing ───────
//
// The upload tells the notifier the media id and the SHA-256 of the very
// bytes it sent, so the submission can sign it (liveness/signed_capture.dart).
// A file or photo the person picked is never hashed: a signature must mean
// this app's camera took it.

class _AnsweringAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(jsonEncode({'mediaId': 'med_doc_1'}), 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  final bytes = Uint8List.fromList(utf8.encode('a synthetic document photo'));

  Future<List<(String, String)>> uploadWith(UploadCapture? capture) async {
    final reported = <(String, String)>[];
    final api = VerificationApiService(
      baseUrl: 'https://api.example',
      apiKey: 'pk_test_x',
      httpClientAdapter: _AnsweringAdapter(),
      onCameraUpload: (mediaId, sha256) => reported.add((mediaId, sha256)),
    );
    expect(await api.upload(bytes, 'image/jpeg', MediaType.documentFront, capture: capture), 'med_doc_1');
    return reported;
  }

  test("the camera's photo is reported with the hash of the bytes sent", () async {
    expect(await uploadWith(UploadCapture.camera), [('med_doc_1', uploadSha256(bytes))]);
  });

  test('a picked file, or an upload that names no capture, is never reported', () async {
    expect(await uploadWith(UploadCapture.upload), isEmpty);
    expect(await uploadWith(null), isEmpty);
  });

  test('a listener that throws costs the signature, never the upload', () async {
    final api = VerificationApiService(
      baseUrl: 'https://api.example',
      apiKey: 'pk_test_x',
      httpClientAdapter: _AnsweringAdapter(),
      onCameraUpload: (_, __) => throw StateError('gone'),
    );
    expect(await api.upload(bytes, 'image/jpeg', MediaType.documentFront, capture: UploadCapture.camera), 'med_doc_1');
  });
}
