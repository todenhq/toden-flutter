import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/selfie_candidates.dart';
import 'package:toden_flutter/src/liveness/selfie_pick.dart';
import 'package:toden_flutter/src/liveness/selfie_shutter.dart';

// How long the selfie takes after the last gesture (user report 2026-12-11:
// on the same iPhone the React Native SDK took it 1 to 3 seconds after
// "Good.", this SDK up to 10 seconds or more). The frames are fed as the
// screen feeds them: every analysed face observed in every phase, every
// capture frame judged and handed to the shutter. The pose numbers are an
// iPhone's: pitch and roll sit far from zero (counted from the run's rest),
// the readings jitter, one eye reads lower than the other.

/// An iPhone's analysed frame rate on the 1080p stream, roughly.
const _frame = Duration(milliseconds: 66);

/// A face looking at the camera, with frame [i]'s jitter.
LivenessFaceData _still(int i, {double leftEye = 0.75, double rightEye = 0.75}) {
  const wobble = [0.0, 1.5, -1.0, 2.5, -2.0, 0.5, -1.5, 2.0];
  final w = wobble[i % wobble.length];
  return LivenessFaceData(
    headEulerAngleX: 6 + w,
    headEulerAngleY: 1 - w,
    headEulerAngleZ: 92 + w / 2,
    smilingProbability: 0,
    leftEyeOpenProbability: leftEye,
    rightEyeOpenProbability: rightEye,
    faceSizeRatio: 0.42 + w / 500,
    faceCenterX: 0.5 + w / 400,
    faceCenterY: 0.5 - w / 400,
  );
}

/// The head mid-turn, frame [i] of a gesture.
LivenessFaceData _turning(int i) {
  final yaw = (i % 12 < 6 ? i % 12 : 12 - i % 12) * 6.0;
  return LivenessFaceData(
    headEulerAngleX: 6,
    headEulerAngleY: yaw,
    headEulerAngleZ: 92,
    smilingProbability: 0,
    leftEyeOpenProbability: 0.75,
    rightEyeOpenProbability: 0.75,
    faceSizeRatio: 0.42,
    faceCenterX: 0.5 + yaw / 300,
    faceCenterY: 0.5,
  );
}

/// Runs the gestures, the 700 ms "Good.", then the capture on [capture]'s
/// frames; answers how long after the capture began the shot was taken, or
/// null if it was not within ten seconds.
Duration? _timeToShot(LivenessFaceData Function(int i) capture, {bool restFirst = true}) {
  final candidates = SelfieCandidates<int>(poseZeroFromRun: true);
  var t = DateTime(2026, 12, 11, 12);
  void observe(LivenessFaceData f) {
    t = t.add(_frame);
    candidates.observe(f, at: t);
  }

  SelfieVerdict judge(LivenessFaceData f, int id) => candidates.consider(
        f,
        inStill: SelfieFace.inStill(f, ios: true),
        frameWidth: 1080,
        frameHeight: 1920,
        grab: () => id,
        placed: true,
      );

  // The first prompt read at rest, then two seconds of a turn: every third
  // frame judged.
  if (restFirst) {
    for (var i = 0; i < 12; i++) {
      final f = _still(i);
      observe(f);
      if (i % 3 == 2) judge(f, i);
    }
  }
  for (var i = 0; i < 30; i++) {
    final f = _turning(i);
    observe(f);
    if (i % 3 == 2) judge(f, i);
  }
  // "Good.": the head comes back and rests; observed, not judged.
  for (var i = 0; i < 10; i++) {
    observe(_still(i));
  }
  final shutter = SelfieShutter(t);
  for (var i = 0; i < 150; i++) {
    final f = capture(i);
    observe(f);
    shutter.feed(judge(f, 1000 + i), t);
    if (shutter.decide(t, hasBest: candidates.best != null) != SelfieShutterCall.wait) {
      return t.difference(shutter.start);
    }
  }
  return null;
}

/// `export const NAME = 500;` in a TypeScript source, as a number.
num? _tsConst(String source, String name) {
  final match = RegExp('export const $name = ([0-9.]+);').firstMatch(source);
  return match == null ? null : num.parse(match.group(1)!);
}

void main() {
  group('the selfie after the last gesture', () {
    test('a still face is taken on the hold, half a second in', () {
      final took = _timeToShot(_still);
      expect(took, isNotNull);
      // The hold plus one frame, nowhere near the three-second stand-in.
      expect(took!, greaterThanOrEqualTo(kSelfieShutterHold));
      expect(took, lessThanOrEqualTo(kSelfieShutterHold + _frame * 2));
    });

    test('one eye reading under the line no longer holds it to the timeout', () {
      // Before, each eye had to clear 0.5 alone: this face never qualified
      // and waited out the four-second stand-in (then, often, the retakes).
      final took = _timeToShot((i) => _still(i, leftEye: 0.7, rightEye: 0.45));
      expect(took, isNotNull);
      expect(took!, lessThanOrEqualTo(kSelfieShutterHold + _frame * 2));
    });

    test('a single jittery frame does not restart the hold', () {
      // Every seventh frame strays (a box jump, a yaw spike): before, each
      // one restarted the hold and the stillness window, and the shot waited.
      LivenessFaceData jittery(int i) {
        if (i % 7 != 6) return _still(i);
        final f = _still(i);
        return LivenessFaceData(
          headEulerAngleX: f.headEulerAngleX,
          headEulerAngleY: 13,
          headEulerAngleZ: f.headEulerAngleZ,
          smilingProbability: 0,
          leftEyeOpenProbability: 0.75,
          rightEyeOpenProbability: 0.75,
          faceSizeRatio: f.faceSizeRatio,
          faceCenterX: 0.56,
          faceCenterY: f.faceCenterY,
        );
      }

      final took = _timeToShot(jittery);
      expect(took, isNotNull);
      expect(took!, lessThan(const Duration(milliseconds: 1000)));
    });

    LivenessFaceData turned(int i) {
      final f = _still(i);
      return LivenessFaceData(
        headEulerAngleX: f.headEulerAngleX,
        headEulerAngleY: 16,
        headEulerAngleZ: f.headEulerAngleZ,
        smilingProbability: 0,
        leftEyeOpenProbability: 0.75,
        rightEyeOpenProbability: 0.75,
        faceSizeRatio: f.faceSizeRatio,
        faceCenterX: 0.5,
        faceCenterY: 0.5,
      );
    }

    test('a face that never settles gets the run\'s best after three seconds', () {
      // Turned past the frontal band on every capture frame: the best frame
      // of the run (the rest before the gestures) stands in.
      final took = _timeToShot(turned);
      expect(took, isNotNull);
      expect(took!, greaterThan(kSelfieCaptureWait));
      expect(took, lessThanOrEqualTo(kSelfieCaptureWait + _frame));
    });

    test('with no usable frame in the whole run, a placed face after eight seconds', () {
      // Was ten seconds, then the straight-face wait (up to 2.5 s more).
      final took = _timeToShot(turned, restFirst: false);
      expect(took, isNotNull);
      expect(took!, greaterThan(kSelfieNoCandidateTimeout));
      expect(took, lessThanOrEqualTo(kSelfieNoCandidateTimeout + _frame));
    });
  });

  group('the same gate as the React Native SDK', () {
    test('the constants', () {
      expect(kSelfieShutterHold, const Duration(milliseconds: 500));
      expect(kSelfieShutterStrayFrames, 1);
      expect(kSelfieCaptureWait, const Duration(milliseconds: 3000));
      expect(kSelfieNoCandidateTimeout, const Duration(milliseconds: 8000));
      expect(kSelfieFaceLostAfter, const Duration(milliseconds: 1000));
      expect(kSelfieEyesOpen, 0.5);
      expect(kFrontalMaxYaw, 10);
      expect(kFrontalMaxPitch, 10);
      expect(kFrontalMaxRoll, 10);
      expect(kSelfieSteadyFor, const Duration(milliseconds: 300));
      expect(kSelfieSteadyShift, 0.1);
      expect(kSelfieSteadyScale, 0.1);
      expect(kSelfieSteadyTurn, 8);
    });

    // The public repository carries this package alone; the monorepo's own
    // CI reads the React Native sources.
    final gate = File('../sdk-react-native/src/lib/selfie-capture-gate.ts');
    final pick = File('../sdk-react-native/src/lib/selfie-pick.ts');
    test('match the React Native sources',
        skip: gate.existsSync() && pick.existsSync() ? null : 'outside the monorepo', () {
      final g = gate.readAsStringSync();
      final p = pick.readAsStringSync();
      expect(_tsConst(g, 'CAPTURE_HOLD_MS'), kSelfieShutterHold.inMilliseconds);
      expect(_tsConst(g, 'CAPTURE_STRAY_FRAMES'), kSelfieShutterStrayFrames);
      expect(_tsConst(g, 'CAPTURE_WAIT_MS'), kSelfieCaptureWait.inMilliseconds);
      expect(_tsConst(g, 'CAPTURE_GIVE_UP_MS'), kSelfieNoCandidateTimeout.inMilliseconds);
      expect(_tsConst(g, 'FACE_GONE_MS'), kSelfieFaceLostAfter.inMilliseconds);
      expect(_tsConst(p, 'MIN_EYES_OPEN'), kSelfieEyesOpen);
      expect(_tsConst(p, 'MAX_YAW_DEG'), kFrontalMaxYaw);
      expect(_tsConst(p, 'MAX_PITCH_DEG'), kFrontalMaxPitch);
      expect(_tsConst(p, 'MAX_ROLL_DEG'), kFrontalMaxRoll);
      expect(_tsConst(p, 'SELFIE_STEADY_MS'), kSelfieSteadyFor.inMilliseconds);
      expect(_tsConst(p, 'SELFIE_STEADY_SHIFT'), kSelfieSteadyShift);
      expect(_tsConst(p, 'SELFIE_STEADY_SCALE'), kSelfieSteadyScale);
      expect(_tsConst(p, 'SELFIE_STEADY_TURN_DEG'), kSelfieSteadyTurn);
      // The eye rule is the mean of the two, and the stillness rule forgives
      // one stray among four readings, on both.
      expect(
          p,
          contains(
              '(face.leftEyeOpenProbability + face.rightEyeOpenProbability) / 2 >= MIN_EYES_OPEN'));
      expect(p, contains('moved <= (this.seen.length >= 4 ? 1 : 0)'));
    });
  });
}
