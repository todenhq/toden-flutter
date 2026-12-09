import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/i18n/customisable_texts.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/upload_refusal.dart';

// ─── A password-locked PDF is refused with a sentence the person can act on ──
//
// A PDF that needs a password to open cannot be read, so the server refuses
// the upload with 400 { error: <English sentence>, code: 'pdf_password_protected' }.
// The step where the file was picked shows the exception's message, which is
// the SDK's own sentence in the flow's language, instead of a generic "upload
// failed" that sends the person to retry the same file.

const _sentence =
    'This PDF is locked with a password. Upload a copy without the password, or a photo or screenshot of the page.';
const _key = 'general.error.pdfPasswordProtected';

class _RefusingAdapter implements HttpClientAdapter {
  _RefusingAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

/// Uploads a PDF to a server answering [status] with [body]; returns what it threw.
Future<VerificationApiException> _refusedWith(
  int status,
  Map<String, dynamic> body, {
  TextFn text = defaultText,
}) async {
  final api = VerificationApiService(
    baseUrl: 'https://api.example',
    apiKey: 'pk_test_x',
    text: text,
    httpClientAdapter: _RefusingAdapter(status, body),
  );
  try {
    await api.upload(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
        'application/pdf', MediaType.proofOfAddress,
        capture: UploadCapture.upload);
  } on VerificationApiException catch (e) {
    return e;
  }
  fail('the upload should have been refused');
}

void main() {
  group('a password-locked PDF', () {
    test('is a fixed text, so a workflow cannot reword it', () {
      expect(kEnglishTexts[_key], _sentence);
      expect(kCustomisableTextKeys.contains(_key), isFalse);
    });

    test('is refused with its own code and the SDK sentence', () async {
      final e = await _refusedWith(
          400, {'error': _sentence, 'code': kPdfPasswordProtected});
      expect(e.statusCode, 400);
      expect(e.error, kPdfPasswordProtected);
      expect(e.message, _sentence);
    });

    test("is shown in the flow's language, not the server's English",
        () async {
      const french = 'Ce PDF est verrouillé par un mot de passe.';
      final e = await _refusedWith(
          400, {'error': _sentence, 'code': kPdfPasswordProtected},
          text: createTextFn(null, 'fr', const {}, {_sentence: french}));
      expect(e.message, french);
    });
  });

  group('any other upload refusal', () {
    test('keeps the old behaviour when the 400 carries no code', () async {
      final e = await _refusedWith(400, {'error': 'file is required'});
      expect(e.error, 'file is required');
      expect(e.message, isNull);
    });

    test('ignores a code the SDK has no words for', () {
      expect(uploadRefusalCode({'error': 'x', 'code': 'something_else'}),
          isNull);
      expect(uploadRefusalCode({'error': 'x'}), isNull);
      expect(uploadRefusalCode({'code': kPdfPasswordProtected}),
          kPdfPasswordProtected);
    });
  });
}
