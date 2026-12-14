import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/document_recordings.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Each document upload says how it was captured ───────────────────────────
//
// `capture` on the upload form: `camera` for a photo the SDK's own camera took
// (cropped or re-encoded after, still camera), `upload` for a file the person
// picked. The ID's sides, proof of address, supporting and company documents
// and the address photo carry it; a selfie or recording never does. Mirrors
// the web and React Native SDKs. Synthetic values only.

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode({'mediaId': 'med_1'}), 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

Future<Map<String, String>> _uploadFields(String type,
    {UploadCapture? capture}) async {
  final adapter = _CapturingAdapter();
  final api = VerificationApiService(
    baseUrl: 'https://api.example',
    apiKey: 'pk_test_x',
    httpClientAdapter: adapter,
  );
  await api.upload(Uint8List.fromList([1, 2, 3]), 'image/jpeg', type,
      capture: capture);
  final request = adapter.requests.single;
  expect(request.path, '/api/v1/upload');
  return Map.fromEntries((request.data as FormData).fields);
}

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('the upload form', () {
    test('says camera for a photo the SDK camera took', () async {
      final fields = await _uploadFields(MediaType.documentFront,
          capture: UploadCapture.camera);
      expect(fields['capture'], 'camera');
    });

    test('says upload for a file the person picked', () async {
      final fields = await _uploadFields(MediaType.proofOfAddress,
          capture: UploadCapture.upload);
      expect(fields['type'], MediaType.proofOfAddress);
      expect(fields['capture'], 'upload');
    });

    test('says nothing when not told (a selfie, a recording)', () async {
      final fields = await _uploadFields(MediaType.selfie);
      expect(fields.containsKey('capture'), isFalse);
    });
  });

  group("the ID's sides", () {
    test("upload each side with its own photo's source", () async {
      final sent = <String, UploadCapture?>{};
      await uploadDocumentSides(
        sides: [
          DocumentSideUpload(
            side: 'front',
            still: Uint8List.fromList([1]),
            recording: null,
            source: UploadCapture.camera,
          ),
          DocumentSideUpload(
            side: 'back',
            still: Uint8List.fromList([2]),
            recording: null,
            source: UploadCapture.upload,
          ),
        ],
        clearDocumentMedia: () {},
        uploadStill: (side) async {
          sent[side.side] = side.source;
          return 'med_${side.side}';
        },
        uploadRecording: (_, __) async => null,
        onStill: (_, __) {},
        onRecording: (_, __) {},
        active: () => true,
      );
      expect(
          sent, {'front': UploadCapture.camera, 'back': UploadCapture.upload});
    });

    test('a kept review carries each side\'s source', () {
      final preview = DocumentCapturePreview(
        idType: 'pvc',
        front: Uint8List.fromList([1]),
        back: Uint8List.fromList([2]),
        frontSource: UploadCapture.camera,
        backSource: UploadCapture.upload,
      );
      expect(preview.frontSource, UploadCapture.camera);
      expect(preview.backSource, UploadCapture.upload);
    });

    group('the capture screen', () {
      final src = _read('lib/src/screens/document_capture_screen.dart');

      test('a live camera photo is camera, a cropped gallery photo upload', () {
        expect(src, contains('_frontCapture = UploadCapture.camera;'));
        expect(src, contains('_backCapture = UploadCapture.camera;'));
        expect(src, contains('_frontCapture = UploadCapture.upload;'));
        expect(src, contains('_backCapture = UploadCapture.upload;'));
        // The camera's own capture sits beside its source for the review switch.
        expect(
            src,
            contains('_frontSource = DocumentSideSource.camera;\n'
                '          _frontCapture = UploadCapture.camera;'));
        expect(
            src,
            contains('_frontSource = DocumentSideSource.upload;\n'
                '          _frontCapture = UploadCapture.upload;'));
      });

      test('a restored review brings its sources back, a retake drops them',
          () {
        expect(src, contains('_frontCapture = preview.frontSource;'));
        expect(src, contains('_backCapture = preview.backSource;'));
        expect(src, contains('frontSource: _frontCapture,'));
        expect(src, contains('_backCapture = null;'));
      });

      test("sends each still's source, and none with the recordings", () {
        expect(src, contains('source: _frontCapture,'));
        expect(src, contains('source: _backCapture,'));
        expect(src, contains('capture: side.source,'));
        final recording = src.substring(
            src.indexOf('uploadRecording: (side, path)'),
            src.indexOf('onStill: (side, mediaId)'));
        expect(recording, isNot(contains('capture:')));
      });
    });
  });

  group('proof of address', () {
    final src = _read('lib/src/screens/proof_of_address_upload.dart');

    test('the SDK camera photo is camera', () {
      // Saved behind its preview (config/photo_save.dart), still as camera.
      expect(
          src,
          contains(
              'await _upload(picked.bytes, picked.mime, picked.name, UploadCapture.camera);'));
    });

    test('the library photo, a Files image and a PDF are upload', () {
      expect(
          src,
          contains(
              ': pickPoaImage(ImageSource.gallery),\n        UploadCapture.upload);'));
    });

    test('sends what it was told', () {
      expect(
          src,
          contains(
              'api.upload(bytes, mime, MediaType.proofOfAddress,\n          capture: capture);'));
    });
  });

  group('supporting and company documents, and the address photo', () {
    test('the shared document picker is camera only from the SDK camera', () {
      final pick = _read('lib/src/screens/document_pick.dart');
      expect(
          pick,
          contains(
              'await shot.prepare(), slotKey, t, UploadCapture.camera)'));
      expect(pick,
          contains('_readImage(picked, slotKey, t, UploadCapture.upload)'));
      expect(pick, contains('capture: UploadCapture.upload,'));
      expect(_read('lib/src/screens/supporting_documents_screen.dart'),
          contains('capture: file.capture'));
      expect(_read('lib/src/screens/business_documents_pick.dart'),
          contains('capture: file.capture'));
    });

    test(
        'the address photo is camera from the SDK camera, upload from the library',
        () {
      final pick = _read('lib/src/screens/address/address_photo_picker.dart');
      expect(pick,
          contains('_vet(await shot.prepare(), t, UploadCapture.camera)'));
      expect(pick, contains('_vet(picked, t, UploadCapture.upload)'));
      expect(_read('lib/src/screens/address/address_photo_actions.dart'),
          contains('MediaType.addressPhoto,\n          capture: capture)'));
    });
  });
}
