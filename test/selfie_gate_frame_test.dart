import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/selfie_candidates.dart';
import 'package:toden_flutter/src/liveness/selfie_pick.dart';
import 'package:toden_flutter/src/liveness/selfie_shutter.dart';

// The selfie only from a frame that passed the selfie gate itself (user report
// 2026-12-12, on web: a person moved away as the shutter fired and the selfie
// showed half a face, off-centre). Synthetic detector readings, no real faces.

LivenessFaceData face({double yaw = 0, double cx = 0.5, double width = 0.4}) =>
    LivenessFaceData(
      headEulerAngleX: 0,
      headEulerAngleY: yaw,
      headEulerAngleZ: 0,
      smilingProbability: 0,
      leftEyeOpenProbability: 0.9,
      rightEyeOpenProbability: 0.9,
      faceSizeRatio: width,
      faceCenterX: cx,
      faceCenterY: 0.5,
    );

/// Placed by size, but cut off at the picture's left edge.
final LivenessFaceData leaving = face(cx: 0.15);

void main() {
  var clock = DateTime(2026, 12, 12, 12);

  /// A run that has watched a still, straight face long enough to trust it.
  SelfieCandidates<String> settled() {
    final c = SelfieCandidates<String>(poseZeroFromRun: false);
    for (var i = 0; i < 8; i++) {
      clock = clock.add(const Duration(milliseconds: 100));
      c.observe(face(), at: clock);
    }
    return c;
  }

  /// Offers [f] as the screen does: observed, then judged with the gate's
  /// placement on that same frame. [later] is the Android still, taken after
  /// the analysed frame.
  SelfieVerdict offer(SelfieCandidates<String> c, LivenessFaceData f, String id,
      {bool later = false}) {
    clock = clock.add(const Duration(milliseconds: 66));
    c.observe(f, at: clock);
    return c.consider(
      f,
      inStill: SelfieFace.inStill(f, ios: !later),
      frameWidth: 1080,
      frameHeight: 1920,
      grab: () => id,
      placed: faceInFrame(f),
      confirmFrames: later ? 2 : 0,
    );
  }

  group('the whole face in the picture', () {
    test('passes a face in the middle and refuses one cut off at a side', () {
      expect(faceInFrame(face()), isTrue);
      expect(faceInFrame(leaving), isFalse);
      expect(faceInFrame(face(cx: 0.85)), isFalse);
    });

    test('cannot judge a detector that gives no centre, and does not refuse it', () {
      const unknown = LivenessFaceData(
        headEulerAngleX: 0,
        headEulerAngleY: 0,
        headEulerAngleZ: 0,
        smilingProbability: 0,
        leftEyeOpenProbability: 0.9,
        rightEyeOpenProbability: 0.9,
        faceSizeRatio: 0.4,
      );
      expect(faceInFrame(unknown), isTrue);
    });
  });

  group('the analysed frame (iPhone)', () {
    test('a face held in the circle is kept as before', () {
      final c = settled();
      expect(offer(c, face(), 'held'), SelfieVerdict.kept);
      expect(c.best!.frame, 'held');
    });

    test('a frame of the face leaving is never kept, even one that scores better', () {
      final c = settled();
      expect(offer(c, face(yaw: 5), 'held'), SelfieVerdict.kept);
      expect(offer(c, leaving, 'leaving'), SelfieVerdict.outside);
      expect(c.best!.frame, 'held');
      // And the capture asks for the face back in the circle.
      expect(selfieGuidanceFor(SelfieVerdict.outside, placed: false), SelfieGuidance.position);
    });
  });

  group('the still taken after the frame (Android)', () {
    test('counts once the frames after it have passed the gate', () {
      final c = settled();
      expect(offer(c, face(), 'still', later: true), SelfieVerdict.kept);
      expect(c.best, isNull);
      offer(c, face(), 'x', later: true);
      expect(c.best, isNull);
      offer(c, face(), 'y', later: true);
      expect(c.best!.frame, 'still');
    });

    test('is dropped when the face leaves while it is taken', () {
      final c = settled();
      offer(c, face(), 'still', later: true);
      expect(offer(c, leaving, 'leaving', later: true), SelfieVerdict.outside);
      offer(c, face(), 'x', later: true);
      offer(c, face(), 'y', later: true);
      expect(c.best?.frame, isNot('still'));
      expect(c.best?.frame, isNot('leaving'));
    });

    test('is dropped when the face goes, or a second face comes, before it counts', () {
      final c = settled();
      offer(c, face(), 'still', later: true);
      c.miss();
      offer(c, face(), 'x', later: true);
      expect(c.best, isNull);
    });
  });

  group('the shutter', () {
    test('a passing hold then a failing frame at capture never takes that frame, and waits for the gate', () {
      final c = settled();
      final shutter = SelfieShutter(clock);
      // Held in the circle for the hold: the still waits for its frames.
      final first = offer(c, face(), 'still', later: true);
      shutter.feed(first, clock, placed: true);
      // The face leaves as the shutter is due: the still is dropped.
      final gone = offer(c, leaving, 'leaving', later: true);
      shutter.feed(gone, clock, placed: faceInFrame(leaving));
      expect(c.best, isNull);
      final due = clock.add(kSelfieShutterHold);
      expect(shutter.decide(due, hasBest: c.best != null), SelfieShutterCall.wait);

      // Back in the circle: the next still counts once confirmed, and the
      // shutter takes it.
      final back = SelfieShutter(clock);
      for (var i = 0; i < 12; i++) {
        final v = offer(c, face(), 'back$i', later: true);
        back.feed(v, clock, placed: true);
      }
      expect(c.best!.frame, startsWith('back'));
      expect(back.decide(clock, hasBest: c.best != null), SelfieShutterCall.useBest);
    });
  });
}
