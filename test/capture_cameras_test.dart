import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/camera_choice.dart';
import 'package:toden_flutter/src/config/camera_name.dart';
import 'package:toden_flutter/src/config/capture_cameras.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Which camera took each capture ──────────────────────────────────────────
//
// Each live capture names its camera (`camera` on the upload), a file never
// does, and the face check's camera rides `integrity.camera` without a
// `suspect` claim. Never a person's name or a device id. Mirrors the web and
// React Native SDKs, all three replaying test/camera_name_vectors.json.
// Synthetic values only.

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
  return Map.fromEntries((adapter.requests.single.data as FormData).fields);
}

CameraDescription _cam(CameraLensDirection direction,
        [CameraLensType type = CameraLensType.unknown]) =>
    CameraDescription(
        name: 'com.apple.avfoundation.avcapturedevice.built-in_video:1',
        lensDirection: direction,
        sensorOrientation: 90,
        lensType: type);

void main() {
  group('normaliseCameraName (shared vectors)', () {
    final doc = jsonDecode(File('test/camera_name_vectors.json').readAsStringSync())
        as Map<String, dynamic>;
    for (final c in (doc['cases'] as List).cast<Map<String, dynamic>>()) {
      test('reads ${jsonEncode(c['raw'])} as ${jsonEncode(c['name'])}', () {
        expect(normaliseCameraName(c['raw']), c['name']);
      });
    }
  });

  test('normaliseCameraName never keeps the owner of a phone used as a camera', () {
    expect(normaliseCameraName("Alex Jordan's Pixel 8 Camera"), 'Pixel 8 Camera');
    expect(normaliseCameraName('iPhone de Alex Jordan'), 'iPhone Camera');
    expect(normaliseCameraName('x' * 500), hasLength(kCameraNameMaxLength));
  });

  group('cameraWireName', () {
    test('names a phone camera in English words, never the plugin id', () {
      expect(cameraWireName(_cam(CameraLensDirection.back, CameraLensType.wide)),
          'Back camera');
      expect(
          cameraWireName(
              _cam(CameraLensDirection.back, CameraLensType.ultraWide)),
          'Back ultra wide camera');
      expect(cameraWireName(_cam(CameraLensDirection.front)), 'Front camera');
      expect(cameraWireName(_cam(CameraLensDirection.external)),
          'External camera');
      expect(frontCameraWireName(), 'Front camera');
    });

    test('is null without a camera', () {
      expect(cameraWireName(null), isNull);
    });
  });

  group('uploadCameraRole', () {
    test('names the front camera for the selfie, its recording and depth map, and the silent frames', () {
      for (final type in [
        MediaType.selfie,
        MediaType.livenessVideo,
        MediaType.livenessDepth,
        MediaType.silentCapture,
      ]) {
        expect(uploadCameraRole(type), CameraRole.face);
      }
    });

    test('names the document camera for the scan recordings, and a photo only when the camera took it', () {
      expect(uploadCameraRole(MediaType.documentFrontVideo), CameraRole.document);
      expect(uploadCameraRole(MediaType.documentFront, capture: UploadCapture.camera),
          CameraRole.document);
      expect(uploadCameraRole(MediaType.addressPhoto, capture: UploadCapture.camera),
          CameraRole.document);
      expect(uploadCameraRole(MediaType.proofOfAddress, capture: UploadCapture.upload),
          isNull);
      expect(uploadCameraRole(MediaType.supportingDocument), isNull);
    });

    test('never names a camera for a Sandbox sample', () {
      expect(
          uploadCameraRole(MediaType.documentFront,
              capture: UploadCapture.camera, sample: true),
          isNull);
    });
  });

  group('faceCameraIntegrity', () {
    test('carries the camera used and the one expected, never a suspect claim', () {
      final block = faceCameraIntegrity('Front camera', 'Front camera');
      expect(block, {
        'signals': <String>[],
        'label': 'Front camera',
        'expected': 'Front camera',
      });
      expect(block!.containsKey('suspect'), isFalse);
    });

    test('is null when no camera is known', () {
      expect(faceCameraIntegrity(null, null), isNull);
    });
  });

  group('the upload form', () {
    setUp(resetCaptureCameras);

    test('names each capture by its own role, whichever camera opened last', () async {
      noteCameraOpened(CameraRole.document, 'Back camera');
      noteCameraOpened(CameraRole.face, 'Front camera');
      expect(
          (await _uploadFields(MediaType.documentFront,
              capture: UploadCapture.camera))['camera'],
          'Back camera');
      expect((await _uploadFields(MediaType.selfie))['camera'], 'Front camera');
    });

    test('names no camera for a file the person picked', () async {
      noteCameraOpened(CameraRole.document, 'Back camera');
      final fields = await _uploadFields(MediaType.proofOfAddress,
          capture: UploadCapture.upload);
      expect(fields.containsKey('camera'), isFalse);
    });
  });

  group('where each camera is noted', () {
    String read(String path) => File(path).readAsStringSync();

    test('the camera provider by what it opened for, the silent frame, the liveness recorder', () {
      expect(read('lib/src/providers/camera_provider.dart'),
          contains('? CameraRole.face'));
      expect(read('lib/src/services/silent_front_camera.dart'),
          contains('noteCameraOpened(CameraRole.face, cameraWireName(front.first))'));
      final liveness = read('lib/src/screens/liveness_screen.dart');
      expect(liveness,
          contains('noteCameraOpened(CameraRole.face, frontCameraWireName())'));
      expect(liveness, contains('setFaceCamera(faceCameraIntegrity('));
    });
  });
}
