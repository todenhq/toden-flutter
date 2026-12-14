import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:toden_flutter/src/liveness/selfie_pick.dart';
import 'package:toden_flutter/src/liveness/selfie_review.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/liveness_cutout.dart';
import 'package:toden_flutter/src/screens/liveness_review_scene.dart';

// ─── "Selfie already taken": one picture, the window a cutout onto it ────────
//
// User report 2026-12-12: coming back to the finished step showed a full-screen
// photo with a different, closer crop of the face in the window. The frame the
// selfie was cut from lived only in the autoDispose liveness provider, so the
// return drew the selfie cover-fit to the SCREEN's centre, and the face missed
// the window. Now the frame is kept beside the selfie, and without one the
// selfie itself is placed with its face on the window's centre. All pictures
// here are synthetic (blank images), never a person.

const _screens = {
  'phone': Size(393, 852),
  'small phone': Size(360, 640),
};

double _top(Size frame, Size window) =>
    (frame.height - window.height) / 2 + livenessWindowDrop(frame, window);

Offset _windowCentre(Size frame) {
  final window = livenessCutout(frame);
  return Offset(frame.width / 2, _top(frame, window) + window.height / 2);
}

Uint8List _blankJpeg(int width, int height) =>
    Uint8List.fromList(img.encodeJpg(img.Image(width: width, height: height)));

void main() {
  group('stillOnReview', () {
    _screens.forEach((name, frame) {
      final window = livenessCutout(frame);
      final top = _top(frame, window);
      for (final still in const [Size(720, 960), Size(1080, 1920)]) {
        test('puts the face on the window centre on a $name, still $still', () {
          final at = stillOnReview(still, frame, window, top);
          final face = faceCentreOnScreen(at, standardStillFace(still));
          expect(face.dx, closeTo(_windowCentre(frame).dx, 1e-6));
          expect(face.dy, closeTo(_windowCentre(frame).dy, 1e-6));
          // The picture keeps its own shape and fills the screen's width,
          // never larger than cover-fit.
          expect(at.width / at.height, closeTo(still.width / still.height, 1e-9));
          expect(at.width, greaterThanOrEqualTo(frame.width - 0.5));
          final cover = [frame.width / still.width, frame.height / still.height]
              .reduce((a, b) => a > b ? a : b);
          expect(at.width, lessThanOrEqualTo(still.width * cover + 1e-6));
          // The face never spills over the window.
          expect(kSelfieFaceShare * at.width,
              lessThanOrEqualTo(window.width * kReviewFaceMaxFill + 0.01));
        });
      }
    });

    test('reads the standard frame\'s face where the cut puts it', () {
      final face = standardStillFace(const Size(720, 960));
      expect(face.x + face.width / 2, closeTo(0.5, 1e-9));
      expect(face.y + face.height / 2, closeTo(kSelfieFaceCentreY, 1e-9));
      expect(face.width, closeTo(kSelfieFaceShare, 1e-9));
    });
  });

  group('the review draws one picture', () {

    testWidgets('a kept frame: the one image is where sceneOnReview puts it, the face in the window',
        (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const frame = Size(393, 852);
      final face = faceShareBox(
          centreX: 0.5, centreY: 0.47, width: 0.3, frameWidth: 1080, frameHeight: 1920);
      final scene = SelfieScene(
          jpeg: _blankJpeg(27, 48), width: 1080, height: 1920, face: face);
      await tester.pumpWidget(MaterialApp(home: ReviewScene(scene: scene)));
      final window = livenessCutout(frame);
      final top = _top(frame, window);
      final at = sceneOnReview(const Size(1080, 1920), face, frame, window, top,
          magnify: kLivenessPreviewMagnify);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.getRect(find.byType(Image)), at);
      final centre = faceCentreOnScreen(at, face);
      expect(centre.dx, inInclusiveRange(frame.width / 2 - window.width / 2,
          frame.width / 2 + window.width / 2));
      expect(centre.dy, inInclusiveRange(top, top + window.height));
    });

    testWidgets('no frame: the selfie fills the screen with its face on the window centre',
        (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const frame = Size(393, 852);
      const still = Size(60, 80);
      final jpeg = _blankJpeg(60, 80);
      // The size is read from the JPEG's header on the engine, off the fake clock.
      final read = await tester.runAsync(() => stillSizeOf(jpeg));
      expect(read, still);
      await tester.pumpWidget(MaterialApp(home: ReviewStill(jpeg: jpeg)));
      for (var i = 0; i < 20 && find.byType(Image).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(find.byType(Image), findsOneWidget);
      final window = livenessCutout(frame);
      final at = stillOnReview(still, frame, window, _top(frame, window));
      final drawn = tester.getRect(find.byType(Image));
      expect(drawn.left, closeTo(at.left, 1e-6));
      expect(drawn.top, closeTo(at.top, 1e-6));
      expect(drawn.width, closeTo(at.width, 1e-6));
      final centre = faceCentreOnScreen(drawn, standardStillFace(still));
      expect(centre.dx, closeTo(_windowCentre(frame).dx, 1e-6));
      expect(centre.dy, closeTo(_windowCentre(frame).dy, 1e-6));
    });
  });

  group('the frame is kept beside the selfie', () {
    final scene = SelfieScene(
      jpeg: Uint8List(0),
      width: 1080,
      height: 1920,
      face: const ShareBox(x: 0.35, y: 0.4, width: 0.3, height: 0.17),
    );

    test('a selfie taken with its frame keeps it', () {
      final s = const VerificationState().withSelfie('selfie-a', scene: scene);
      expect(s.selfieImage, 'selfie-a');
      expect(s.selfieScene, same(scene));
    });

    test('a frame encoded after the selfie attaches to that selfie only', () {
      final s = const VerificationState().withSelfie('selfie-a');
      expect(s.selfieScene, isNull);
      expect(s.withSelfieScene(scene, forSelfie: 'selfie-a').selfieScene, same(scene));
      expect(s.withSelfieScene(scene, forSelfie: 'selfie-b').selfieScene, isNull);
    });

    test('a new selfie never keeps the last one\'s frame; the same one does', () {
      final s = const VerificationState().withSelfie('selfie-a', scene: scene);
      expect(s.withSelfie('selfie-a').selfieScene, same(scene));
      expect(s.withSelfie('selfie-b').selfieScene, isNull);
    });

    test('a retake drops it with the selfie', () {
      final s = const VerificationState().withSelfie('selfie-a', scene: scene);
      expect(s.copyWith(clearSelfieImage: true).selfieScene, isNull);
    });

    test('the finished step and the return review draw it', () {
      final src = File('lib/src/screens/liveness_screen.dart').readAsStringSync();
      final taken = src.indexOf('Widget _alreadyTaken(');
      expect(src.indexOf('scene: kyc.selfieScene', taken), greaterThan(taken));
      expect(src, contains('scene: verificationForReview.selfieScene'));
      // Saved centrally at completion and when encoded late.
      expect(src, contains('setSelfieImage(selfieBase64,\n        scene: ref.read(livenessNotifierProvider).selfieScene)'));
      expect(
          RegExp(r'read\(kYCNotifierProvider\.notifier\)\s*\.attachSelfieScene\(shown, forSelfie: taken\)')
              .hasMatch(src),
          isTrue);
      // Never the selfie cover-fit to the screen's centre behind the window.
      expect(src, contains(': ReviewStill(jpeg: imageBytes)'));
      expect(src, isNot(contains('Image.memory(imageBytes, fit: BoxFit.cover, gaplessPlayback: true)')));
    });
  });
}
