import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/liveness_types.dart';
import 'package:toden_flutter/src/liveness/selfie_pick.dart';
import 'package:toden_flutter/src/liveness/selfie_review.dart';
import 'package:toden_flutter/src/providers/liveness_provider.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/services/frame_region.dart';
import 'package:toden_flutter/src/services/image_service.dart';

// ─── The selfie from an iPhone stream frame, fast ────────────────────────────
//
// User report 2026-12-12: the Flutter selfie still came later than React
// Native's. The iPhone's liveness frames are 1080p BGRA, and the image
// package's general path (channel reorder, crop, averaging resize) took about
// a third of a second before the encoder started; the capture then also
// waited for the review frame and the sharpness measure. The region is now
// read straight from the bytes, and the capture completes on the selfie alone.

/// A BGRA frame with a gradient and some texture, [pad] spare bytes a row.
Uint8List _bgraFrame(int width, int height, {int pad = 0}) {
  final stride = width * 4 + pad;
  final bytes = Uint8List(stride * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = y * stride + x * 4;
      bytes[i] = (x * 255 ~/ width); // blue
      bytes[i + 1] = ((x ^ y) & 0xff); // green: texture
      bytes[i + 2] = (y * 255 ~/ height); // red
      bytes[i + 3] = 255;
    }
  }
  return bytes;
}

/// The general path the encoder used before: the frame as an image, then
/// mirrored, cut and averaged down.
img.Image _generalPath(Uint8List bytes, int width, int height, int stride,
    PixelRect rect, int outWidth, int outHeight, {bool mirror = false}) {
  var im = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: Uint8List.fromList(bytes).buffer,
    rowStride: stride,
    order: img.ChannelOrder.bgra,
    numChannels: 4,
  );
  if (mirror) im = img.flipHorizontal(im);
  final cropped =
      img.copyCrop(im, x: rect.x, y: rect.y, width: rect.width, height: rect.height);
  if (outWidth >= cropped.width) return cropped;
  return img.copyResize(cropped,
      width: outWidth, height: outHeight, interpolation: img.Interpolation.average);
}

num _maxDifference(img.Image a, img.Image b) {
  expect(a.width, b.width);
  expect(a.height, b.height);
  num worst = 0;
  for (var y = 0; y < a.height; y += 3) {
    for (var x = 0; x < a.width; x += 3) {
      final p = a.getPixel(x, y);
      final q = b.getPixel(x, y);
      worst = math.max(worst, (p.r - q.r).abs());
      worst = math.max(worst, (p.g - q.g).abs());
      worst = math.max(worst, (p.b - q.b).abs());
    }
  }
  return worst;
}

void main() {
  group('a region read straight from the frame', () {
    const width = 360, height = 640, pad = 16;
    const stride = width * 4 + pad;
    final frame = _bgraFrame(width, height, pad: pad);

    test('is the pixels the general path made, cut and averaged down', () {
      const rect = PixelRect(30, 80, 300, 400);
      final fast = frameRegionRgb(frame,
          width: width,
          height: height,
          bytesPerRow: stride,
          rect: rect,
          outWidth: 200,
          outHeight: 267);
      expect(fast.numChannels, 3);
      expect(_maxDifference(fast, _generalPath(frame, width, height, stride, rect, 200, 267)),
          lessThanOrEqualTo(2));
    });

    test('mirrored, it is the mirrored frame cut where the face was found', () {
      // The face's cut is placed on the mirrored frame, as the encoder
      // placed it; the bytes are read from the same place un-mirrored.
      const cut = PixelRect(20, 100, 240, 320);
      final fast = frameRegionRgb(frame,
          width: width,
          height: height,
          bytesPerRow: stride,
          rect: mirrorRect(cut, width),
          outWidth: 240,
          outHeight: 320,
          mirror: true);
      expect(
          _maxDifference(
              fast, _generalPath(frame, width, height, stride, cut, 240, 320, mirror: true)),
          0);
    });

    test('reads BGRA as red, green and blue', () {
      final one = Uint8List.fromList([10, 20, 30, 255]); // B G R A
      final px = frameRegionRgb(one,
              width: 1,
              height: 1,
              bytesPerRow: 4,
              rect: const PixelRect(0, 0, 1, 1),
              outWidth: 1,
              outHeight: 1)
          .getPixel(0, 0);
      expect([px.r, px.g, px.b], [30, 20, 10]);
      final rgba = frameRegionRgb(one,
              width: 1,
              height: 1,
              bytesPerRow: 4,
              rect: const PixelRect(0, 0, 1, 1),
              outWidth: 1,
              outHeight: 1,
              bgra: false)
          .getPixel(0, 0);
      expect([rgba.r, rgba.g, rgba.b], [10, 20, 30]);
    });

    test('never enlarges, and keeps a rectangle that overhangs inside the frame', () {
      final small = frameRegionRgb(frame,
          width: width,
          height: height,
          bytesPerRow: stride,
          rect: const PixelRect(300, 600, 100, 100),
          outWidth: 400,
          outHeight: 400);
      expect(small.width, 60);
      expect(small.height, 40);
    });
  });

  group('the selfie from a stream frame', () {
    test('is cut to the standard frame at its standard size', () async {
      const width = 1080, height = 1920;
      final frame = _bgraFrame(width, height);
      const face = SelfieFace(centreX: 0.5, centreY: 0.45, width: 0.4);
      final jpeg = await processSelfieFrame(
        bytes: frame,
        width: width,
        height: height,
        bytesPerRow: width * 4,
        bgra: true,
        mirror: false,
        cut: face,
      );
      final decoded = img.decodeJpg(jpeg!)!;
      final expected = selfieOutputSize(selfieFrame(face, width, height, allowSmall: true)!);
      expect((decoded.width, decoded.height), (expected.width, expected.height));
      expect(decoded.width, lessThanOrEqualTo(kSelfieMaxWidth));
    });

    test('with no face to cut around, is the whole frame within the longest edge',
        () async {
      const width = 1080, height = 1920;
      final jpeg = await processSelfieFrame(
        bytes: _bgraFrame(width, height),
        width: width,
        height: height,
        bytesPerRow: width * 4,
        bgra: true,
        mirror: false,
      );
      final decoded = img.decodeJpg(jpeg!)!;
      expect(decoded.height, 1080);
      expect(decoded.width, 608);
    });

    test('the review frame is the whole frame at the review width', () async {
      const width = 1080, height = 1920;
      final scene = await processSelfieSceneFrame(
        bytes: _bgraFrame(width, height),
        width: width,
        height: height,
        bytesPerRow: width * 4,
      );
      expect((scene!.width, scene.height), (kSelfieSceneMaxWidth, 1280));
      expect(img.decodeJpg(scene.jpeg)!.width, kSelfieSceneMaxWidth);
    });
  });

  group('the capture completes on the selfie alone', () {
    /// A flash-only check held in place through its dwell (wall clock): it
    /// has no gestures, so this is the final capture.
    Future<ProviderContainer> capturing() async {
      final container = ProviderContainer(overrides: [
        verificationConfigProvider.overrideWithValue(const VerificationConfig(
          apiKey: 'pk_test_x',
          livenessMode: 'flash',
        )),
        directionPlanRequestProvider.overrideWithValue(null),
      ]);
      container.listen(livenessNotifierProvider, (_, __) {});
      final notifier = container.read(livenessNotifierProvider.notifier);
      notifier.startDetection();
      notifier.setLightingGuidance(null);
      const face = LivenessFaceData(
        headEulerAngleX: 0,
        headEulerAngleY: 0,
        headEulerAngleZ: 0,
        smilingProbability: 0,
        leftEyeOpenProbability: 1,
        rightEyeOpenProbability: 1,
        faceSizeRatio: 0.4,
        faceCenterX: 0.5,
        faceCenterY: 0.5,
      );
      final until = DateTime.now().add(const Duration(milliseconds: 1400));
      while (DateTime.now().isBefore(until) &&
          container.read(livenessNotifierProvider).phase !=
              LivenessPhase.capturing) {
        notifier.processFrame(face);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      notifier.processFrame(face);
      expect(container.read(livenessNotifierProvider).phase,
          LivenessPhase.capturing);
      return container;
    }

    final scene = SelfieScene(
      jpeg: Uint8List.fromList([1, 2, 3]),
      width: 720,
      height: 1280,
      face: const ShareBox(x: 0.2, y: 0.2, width: 0.6, height: 0.6),
    );

    test('the selfie is shown at once; its review frame lands after it', () async {
      final container = await capturing();
      addTearDown(container.dispose);
      final notifier = container.read(livenessNotifierProvider.notifier);
      notifier.captureSelfieEncoded(Uint8List.fromList([9, 9, 9]));
      final taken = container.read(livenessNotifierProvider);
      expect(taken.phase, LivenessPhase.complete);
      expect(taken.instruction, 'Capture complete');
      expect(taken.selfieScene, isNull);

      notifier.attachSelfieScene(scene, forSelfie: taken.selfieBase64!);
      final after = container.read(livenessNotifierProvider);
      expect(after.selfieScene, same(scene));
      expect(after.selfieBase64, same(taken.selfieBase64));
      expect(after.phase, LivenessPhase.complete);
    });

    test('a review frame for another selfie, or after a retake, is dropped',
        () async {
      final container = await capturing();
      addTearDown(container.dispose);
      final notifier = container.read(livenessNotifierProvider.notifier);
      notifier.captureSelfieEncoded(Uint8List.fromList([9, 9, 9]));
      final taken = container.read(livenessNotifierProvider).selfieBase64!;

      // The same bytes, but not the selfie the state holds.
      notifier.attachSelfieScene(scene, forSelfie: String.fromCharCodes(taken.codeUnits));
      expect(container.read(livenessNotifierProvider).selfieScene, isNull);

      notifier.reset();
      notifier.attachSelfieScene(scene, forSelfie: taken);
      expect(container.read(livenessNotifierProvider).selfieScene, isNull);
      expect(container.read(livenessNotifierProvider).phase,
          LivenessPhase.positioning);
    });
  });
}
