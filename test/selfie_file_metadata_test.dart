// The selfie's own details (services/file_metadata), recorded where its
// original exists: a camera still (takePicture) is read for its EXIF before
// it is cut and re-encoded; a selfie taken from a stream frame or the
// recorder's own still has no EXIF, so it records what the capture knows (the
// frame's size, the moment, the camera's facing). Synthetic photos and
// detector readings only.
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraLensDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/screens/liveness_selfie_run.dart';
import 'package:toden_flutter/src/services/file_metadata/file_metadata.dart';

Uint8List _frame({bool exif = false}) {
  final image = img.Image(width: 72, height: 128);
  img.fill(image, color: img.ColorRgb8(90, 90, 90));
  if (exif) {
    image.exif.imageIfd[0x010f] = img.IfdValueAscii('Synthetic');
    image.exif.imageIfd[0x0110] = img.IfdValueAscii('Test Phone 1');
    image.exif.exifIfd[0x9003] = img.IfdValueAscii('2024:09:01 10:22:33');
    image.exif.exifIfd[0x9011] = img.IfdValueAscii('+01:00');
  }
  return Uint8List.fromList(img.encodeJpg(image));
}

const LivenessFaceData _face = LivenessFaceData(
  headEulerAngleX: 0,
  headEulerAngleY: 0,
  headEulerAngleZ: 0,
  smilingProbability: 0,
  leftEyeOpenProbability: 0.9,
  rightEyeOpenProbability: 0.9,
  faceSizeRatio: 0.4,
  faceCenterX: 0.5,
  faceCenterY: 0.5,
);

final _taken = DateTime(2024, 9, 1, 10, 22, 40);

void main() {
  setUp(resetFileMetadata);

  group('a selfie from a camera still', () {
    test('keeps the still\'s EXIF, its own time first, with the camera\'s facing', () {
      final values = cameraStillMetadata(_frame(exif: true), takenAt: _taken, facing: 'front')!;
      expect(values['capture'], containsPair('make', 'Synthetic'));
      expect(values['capture'], containsPair('takenAt', '2024:09:01 10:22:33+01:00'));
      expect(values['capture'], containsPair('facing', 'front'));
      expect(values['file'], containsPair('mimeType', 'image/jpeg'));
    });

    test('a still with no EXIF says when it was taken and with which camera side', () {
      final values = cameraStillMetadata(_frame(), takenAt: _taken, facing: 'back')!;
      expect(values['capture'], {'takenAt': localIsoWithOffset(_taken), 'facing': 'back'});
    });
  });

  group('a selfie from a frame', () {
    test('records the frame\'s size, its rate when known, the moment and the facing', () {
      expect(
        frameCaptureMetadata(takenAt: _taken, width: 720, height: 1280, frameRate: 30, facing: 'front'),
        {
          'capture': {
            'frameWidth': 720,
            'frameHeight': 1280,
            'frameRate': 30.0,
            'takenAt': localIsoWithOffset(_taken),
            'facing': 'front',
          }
        },
      );
      expect(frameCaptureMetadata(takenAt: _taken, width: 0), {
        'capture': {'takenAt': localIsoWithOffset(_taken)}
      });
    });

    test('names the camera plugin\'s lens directions as the upload does', () {
      expect(cameraFacingName(CameraLensDirection.front), 'front');
      expect(cameraFacingName(CameraLensDirection.back), 'back');
      expect(cameraFacingName(CameraLensDirection.external), 'external');
      expect(cameraFacingName(null), isNull);
    });

    test('the run\'s chosen frame is kept with its own facts for the selfie\'s upload', () async {
      final run = LivenessSelfieRun(ios: false);
      // A still, straight face watched long enough to trust, as the screen
      // observes every analysed face (on a synthetic clock).
      var clock = DateTime(2026, 12, 13, 12);
      void observe() {
        clock = clock.add(const Duration(milliseconds: 100));
        run.candidates.observe(_face, at: clock);
      }
      for (var i = 0; i < 8; i++) {
        observe();
      }
      // The recorder's still waits for two later frames to pass the gate.
      for (var i = 0; i < 3; i++) {
        observe();
        run.offerNative(_face,
            width: 720,
            height: 1280,
            grab: () async => _frame(),
            capturing: true,
            placed: true);
      }
      expect(run.candidates.best, isNotNull);

      final selfie = await run.encodeBest(facing: 'front');
      final kept = await fileMetadataKeptFor(selfie!);
      final capture = kept!['capture'] as Map<String, Object>;
      expect(capture, containsPair('frameWidth', 720));
      expect(capture, containsPair('frameHeight', 1280));
      expect(capture, containsPair('facing', 'front'));
      expect(capture['takenAt'], isA<String>());
      expect(await uploadFileMetadata(selfie, 'image/jpeg', 'selfie', null), kept);
    });
  });

  test('every selfie path keeps its details for the upload, before the selfie is shown', () {
    final screen = File('lib/src/screens/liveness_screen.dart').readAsStringSync();
    // The recorder's still (Android) and the cached stream frame (iOS).
    expect(RegExp(r'rememberFileMetadata\(\s*processed,\s*frameCaptureMetadata\(').hasMatch(screen), isTrue);
    expect(RegExp(r'rememberFileMetadata\(\s*selfie,\s*frameCaptureMetadata\(').hasMatch(screen), isTrue);
    // The run's chosen frame, and the camera still with its facing.
    expect(screen, contains('encodeBest(facing: _faceCameraFacing)'));
    expect(screen, contains('facing: _faceCameraFacing,\n        );'));
    final provider = File('lib/src/providers/liveness_provider.dart').readAsStringSync();
    final kept = provider.indexOf('cameraStillMetadata(imageBytes');
    expect(kept, greaterThan(0));
    expect(provider.indexOf('_completeWithSelfie(bytes);', kept), greaterThan(kept));
  });
}
