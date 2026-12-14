import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:toden_flutter/src/config/capture_config.dart';
import 'package:toden_flutter/src/liveness/detection_frame.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/selfie_pick.dart';
import 'package:toden_flutter/src/services/image_service.dart';

// ─── The face detector's frame: cut down, the camera frame left whole ────────
//
// User ask 2026-12-12: faster head-movement detection, with the selfie and
// the recording as good as before. The iPhone's 1080p BGRA frames went to the
// native detector whole (8 MB through the channel and two copies natively);
// they now go cut to 540 x 960 (a 2 x 2 average), while the selfie, the
// recording and every other reading keep the camera's frame.

/// A BGRA frame of noise, [pad] spare bytes a row, starting [offset] bytes
/// into its buffer (the camera plugin's plane is a view at any offset).
Uint8List _noiseFrame(int width, int height, {int pad = 0, int offset = 0, int seed = 1}) {
  final stride = width * 4 + pad;
  final frame = Uint8List.view(Uint8List(offset + stride * height).buffer, offset);
  final random = math.Random(seed);
  for (var i = 0; i < frame.length; i++) {
    frame[i] = random.nextInt(256);
  }
  return frame;
}

/// The 2 x 2 average at a block's start, a byte at a time, rounded.
int _average(Uint8List bytes, int stride, int x, int y, int channel) {
  final top = y * stride + x * 4 + channel;
  final bottom = top + stride;
  return (bytes[top] + bytes[top + 4] + bytes[bottom] + bytes[bottom + 4] + 2) >> 2;
}

/// A BGRA frame, black but for a white rectangle (the face's box).
Uint8List _boxFrame(int width, int height, int left, int top, int boxWidth, int boxHeight) {
  final bytes = Uint8List(width * height * 4);
  for (var y = top; y < top + boxHeight; y++) {
    for (var x = left; x < left + boxWidth; x++) {
      final i = (y * width + x) * 4;
      bytes[i] = bytes[i + 1] = bytes[i + 2] = bytes[i + 3] = 255;
    }
  }
  return bytes;
}

/// The centre of the bright pixels' box, as fractions of the frame, measured
/// on the sent frame the way a detector reports it.
({double x, double y, double width}) _brightBox(DetectionFrame f) {
  final bytes = f.planes.first.bytes;
  final stride = f.planes.first.bytesPerRow;
  var minX = f.width, maxX = -1, minY = f.height, maxY = -1;
  for (var y = 0; y < f.height; y++) {
    for (var x = 0; x < f.width; x++) {
      if (bytes[y * stride + x * 4 + 1] >= 128) {
        minX = math.min(minX, x);
        maxX = math.max(maxX, x);
        minY = math.min(minY, y);
        maxY = math.max(maxY, y);
      }
    }
  }
  return (
    x: (minX + maxX + 1) / 2 / f.width,
    y: (minY + maxY + 1) / 2 / f.height,
    width: (maxX - minX + 1) / f.width,
  );
}

/// An iPhone stream frame as the camera plugin delivers it.
CameraImage _iosFrame(Uint8List bytes, int width, int height, int stride) {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  try {
    // The plugin's own path builds it from CameraImageData; the map form
    // makes the same object without the platform interface package.
    // ignore: deprecated_member_use
    return CameraImage.fromPlatformData({
      'format': 1111970369, // kCVPixelFormatType_32BGRA
      'width': width,
      'height': height,
      'planes': [
        {'bytes': bytes, 'bytesPerRow': stride, 'width': width, 'height': height},
      ],
    });
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  group('the detection step', () {
    test('keeps the short side at 540 or more', () {
      expect(detectionStep(1080, 1920), 2); // the iPhone's veryHigh
      expect(detectionStep(1920, 1080), 2);
      expect(detectionStep(2160, 3840), 4);
      expect(detectionStep(720, 1280), 1); // sent as it is
      expect(detectionStep(480, 640), 1);
      expect(detectionStep(1079, 1920), 1);
    });
  });

  group('a BGRA frame cut for the detector', () {
    test('is a quarter of the 1080p frame, each pixel its 2 x 2 average', () {
      const width = 1080, height = 1920;
      final frame = _noiseFrame(width, height);
      final cut = bgraForDetection(frame, width: width, height: height, bytesPerRow: width * 4);
      expect((cut.width, cut.height, cut.step), (540, 960, 2));
      expect(cut.planes.single.bytesPerRow, 540 * 4);
      expect(cut.planes.single.bytes.length, 540 * 960 * 4);
      final out = cut.planes.single.bytes;
      for (final (x, y) in [(0, 0), (539, 0), (0, 959), (539, 959), (271, 480), (13, 777)]) {
        for (var c = 0; c < 4; c++) {
          // The word average floors twice; never more than 1 from the mean.
          expect((out[(y * 540 + x) * 4 + c] - _average(frame, width * 4, x * 2, y * 2, c)).abs(),
              lessThanOrEqualTo(1), reason: 'pixel ($x, $y) channel $c');
        }
      }
    });

    test('reads alike at any offset and row padding', () {
      const width = 64, height = 48, pad = 12;
      final reference = _noiseFrame(width, height, pad: pad, seed: 7);
      final expected = bgraForDetection(reference,
              width: width, height: height, bytesPerRow: width * 4 + pad, step: 2)
          .planes
          .single
          .bytes;
      for (var offset = 1; offset < 8; offset++) {
        final shifted = _noiseFrame(width, height, pad: pad, offset: offset, seed: 7);
        expect(shifted, reference);
        final cut = bgraForDetection(shifted,
            width: width, height: height, bytesPerRow: width * 4 + pad, step: 2);
        expect(cut.planes.single.bytes, expected, reason: 'offset $offset');
      }
    });

    test('a step over 2 averages the 2 x 2 at each block start', () {
      const width = 40, height = 24;
      final frame = _noiseFrame(width, height, seed: 3);
      final cut = bgraForDetection(frame, width: width, height: height, bytesPerRow: width * 4, step: 4);
      expect((cut.width, cut.height), (10, 6));
      final out = cut.planes.single.bytes;
      for (var y = 0; y < 6; y++) {
        for (var x = 0; x < 10; x++) {
          for (var c = 0; c < 4; c++) {
            expect((out[(y * 10 + x) * 4 + c] - _average(frame, width * 4, x * 4, y * 4, c)).abs(),
                lessThanOrEqualTo(1));
          }
        }
      }
    });

    test('a frame of 720p or less is sent as it is, uncopied', () {
      final frame = _noiseFrame(720, 1280);
      final cut = bgraForDetection(frame, width: 720, height: 1280, bytesPerRow: 720 * 4);
      expect(cut.step, 1);
      expect(identical(cut.planes.single.bytes, frame), isTrue);
    });
  });

  group('an NV21 frame cut for the detector', () {
    // Luma 0..w*h-1 by position (mod 256), then V/U pairs tagged by position.
    Uint8List nv21(int width, int height) {
      final bytes = Uint8List(width * height * 3 ~/ 2);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          bytes[y * width + x] = (x + 3 * y) & 0xff;
        }
      }
      for (var cy = 0; cy < height ~/ 2; cy++) {
        for (var cx = 0; cx < width ~/ 2; cx++) {
          final i = width * height + cy * width + cx * 2;
          bytes[i] = (cx * 5 + cy) & 0xff; // V
          bytes[i + 1] = (cx + cy * 7) & 0xff; // U
        }
      }
      return bytes;
    }

    test('takes every step-th luma sample and the V/U pair over it', () {
      const width = 1920, height = 1080;
      final frame = nv21(width, height);
      final cut = nv21ForDetection(frame, width: width, height: height, bytesPerRow: width)!;
      expect((cut.width, cut.height, cut.step), (960, 540, 2));
      final out = cut.planes.single.bytes;
      expect(out.length, 960 * 540 * 3 ~/ 2);
      for (final (x, y) in [(0, 0), (959, 539), (100, 250)]) {
        expect(out[y * 960 + x], frame[(y * 2) * width + x * 2]);
      }
      for (final (cx, cy) in [(0, 0), (479, 269), (50, 120)]) {
        final at = 960 * 540 + cy * 960 + cx * 2;
        final from = width * height + (cy * 2) * width + (cx * 2) * 2;
        expect([out[at], out[at + 1]], [frame[from], frame[from + 1]]);
      }
    });

    test('keeps an even size, and refuses bytes that are not a whole frame', () {
      final cut = nv21ForDetection(nv21(1620, 1098), width: 1620, height: 1098, bytesPerRow: 1620)!;
      expect((cut.width.isEven, cut.height.isEven), (true, true));
      expect(nv21ForDetection(Uint8List(100), width: 1920, height: 1080, bytesPerRow: 1920), isNull);
    });
  });

  group('the detector\'s answer, on the camera frame', () {
    test('a fraction of the sent frame is the same fraction when the step divides', () {
      final cut = bgraForDetection(_noiseFrame(1080, 1920), width: 1080, height: 1920, bytesPerRow: 4320);
      expect(cut.fullX(0.37), closeTo(0.37, 1e-12));
      expect(cut.fullY(0.81), closeTo(0.81, 1e-12));
      expect(cut.fullPixel(270, 480), (x: 540, y: 960));
    });

    test('a face box found on the sent frame lands on the camera frame within a pixel', () {
      // Odd sizes, where the sent frame drops the last camera column and row.
      const width = 1081, height = 1921;
      const left = 301, top = 517, boxWidth = 467, boxHeight = 601;
      final frame = _boxFrame(width, height, left, top, boxWidth, boxHeight);
      final cut = bgraForDetection(frame, width: width, height: height, bytesPerRow: width * 4);
      expect((cut.width, cut.height), (540, 960));
      final found = _brightBox(cut);
      final centreX = cut.fullX(found.x) * width;
      final centreY = cut.fullY(found.y) * height;
      expect(centreX, closeTo(left + boxWidth / 2, 1.0));
      expect(centreY, closeTo(top + boxHeight / 2, 1.0));
      expect(cut.fullX(found.width) * width, closeTo(boxWidth, 2.0));
    });

    test('the reply becomes the camera frame\'s face data, angles and scores as sent', () {
      const cut = DetectionFrame(
          width: 540, height: 960, step: 2, fullWidth: 1081, fullHeight: 1921, planes: []);
      final face = faceDataFromReply({
        'headEulerAngleX': -12.5,
        'headEulerAngleY': 27.0,
        'headEulerAngleZ': 3.0,
        'smilingProbability': 0.2,
        'leftEyeOpenProbability': 0.9,
        'rightEyeOpenProbability': 0.8,
        'faceSizeRatio': 0.5,
        'faceCenterX': 0.5,
        'faceCenterY': 0.25,
        'faceCount': 1,
      }, cut);
      expect(face.headEulerAngleX, -12.5);
      expect(face.headEulerAngleY, 27.0);
      expect(face.headEulerAngleZ, 3.0);
      expect(face.smilingProbability, 0.2);
      expect(face.leftEyeOpenProbability, 0.9);
      expect(face.rightEyeOpenProbability, 0.8);
      expect(face.faceSizeRatio, closeTo(0.5 * 1080 / 1081, 1e-12));
      expect(face.faceCenterX, closeTo(0.5 * 1080 / 1081, 1e-12));
      expect(face.faceCenterY, closeTo(0.25 * 1920 / 1921, 1e-12));
      expect(face.faceCount, 1);
      expect(face.trackingId, isNull);
      // A landscape Android frame measures the face against its height.
      final landscape = faceDataFromReply({
        'headEulerAngleX': 0, 'headEulerAngleY': 0, 'headEulerAngleZ': 0,
        'smilingProbability': 0, 'leftEyeOpenProbability': 1, 'rightEyeOpenProbability': 1,
        'faceSizeRatio': 0.5,
      }, cut, sizeAlongHeight: true);
      expect(landscape.faceSizeRatio, closeTo(0.5 * 1920 / 1921, 1e-12));
      expect(landscape.faceCenterX, isNull);
    });
  });

  group('the selfie and the recording keep the camera\'s full resolution', () {
    test('the liveness camera is still 1080p (veryHigh)', () {
      // The recording (iOS: the camera plugin's, at this preset) and the
      // selfie's frames come from this camera.
      expect(CaptureConfig.livenessResolution, ResolutionPreset.veryHigh);
    });

    test('the detector is sent a quarter, the camera frame is left as it was', () {
      const width = 1080, height = 1920;
      final bytes = _noiseFrame(width, height, offset: 3);
      final before = Uint8List.fromList(bytes);
      final image = _iosFrame(bytes, width, height, width * 4);
      final frame = detectionFrameOf(image);
      final args = detectArguments(frame, 90);
      expect((args['width'], args['height']), (540, 960));
      final sent = (args['planes'] as List).single as Map;
      expect((sent['bytes'] as Uint8List).length, 540 * 960 * 4);
      expect(sent['bytesPerRow'], 540 * 4);
      // The camera frame is untouched: same size, same bytes.
      expect((image.width, image.height), (width, height));
      expect(identical(image.planes.single.bytes, bytes), isTrue);
      expect(image.planes.single.bytes, before);
    });

    test('the selfie cut after detection is from the 1080p frame, at its full 720 px', () async {
      const width = 1080, height = 1920;
      final bytes = _noiseFrame(width, height);
      final image = _iosFrame(bytes, width, height, width * 4);
      final frame = detectionFrameOf(image);
      final face = faceDataFromReply({
        'headEulerAngleX': 0, 'headEulerAngleY': 0, 'headEulerAngleZ': 0,
        'smilingProbability': 0, 'leftEyeOpenProbability': 1, 'rightEyeOpenProbability': 1,
        'faceSizeRatio': 0.4, 'faceCenterX': 0.5, 'faceCenterY': 0.55,
      }, frame);
      final cut = SelfieFace.inStill(face, ios: true);
      // The screen encodes the selfie from the CameraImage, not the sent frame.
      final plane = image.planes.single;
      final jpeg = await processSelfieFrame(
        bytes: plane.bytes,
        width: image.width,
        height: image.height,
        bytesPerRow: plane.bytesPerRow,
        bgra: true,
        mirror: false,
        cut: cut,
      );
      final decoded = img.decodeJpg(jpeg!)!;
      expect(decoded.width, kSelfieMaxWidth);
      // From the sent frame the same cut would have been under 720 px.
      final small = selfieOutputSize(selfieFrame(cut, frame.width, frame.height, allowSmall: true)!);
      expect(small.width, lessThan(kSelfieMaxWidth));
    });
  });
}
