import 'selfie_candidates.dart';

// ─── When the final capture takes the selfie ─────────────────────────────────
//
// After the last gesture the step waits for a frame that could be the selfie
// (facing the camera, eyes open, close enough, the face held still:
// selfie_pick.dart and selfie_candidates.dart, and placed in the window),
// held for a moment. While it waits it says what to fix. Once the person has
// had a fair chance, the best frame of the run stands in rather than holding
// them on the step. A face gone for about a second breaks the run: the selfie
// must come from the same live run as the gestures, not from whatever is held
// up after a gap. Pure, so the timings are testable.
//
// The same gate, constants and rules as the React Native SDK's
// lib/selfie-capture-gate.ts (user report 2026-12-11: on the same iPhone the
// React Native selfie came 1 to 3 seconds after the last gesture, this one up
// to 10 seconds or more). The hold is timed on the frames, not counted, and
// one stray frame does not restart it: the detector's angles and eye readings
// jitter, and a face sitting still near a band's edge lost its whole hold to
// a single frame, so on an iPhone it often never held and waited out the long
// timeouts instead. Two strays in a row do restart it, and the hold only ever
// completes on a frame that qualified.

/// Qualifying frames for this long take the shot (React Native's
/// CAPTURE_HOLD_MS).
const Duration kSelfieShutterHold = Duration(milliseconds: 500);

/// Frames in a row that may stray without restarting the hold (React Native's
/// CAPTURE_STRAY_FRAMES).
const int kSelfieShutterStrayFrames = 1;

/// After this long on the capture, the run's best frame is used (React
/// Native's CAPTURE_WAIT_MS).
const Duration kSelfieCaptureWait = Duration(milliseconds: 3000);

/// How often the screen asks the shutter whether to take the shot: about a
/// display frame, so a hold that completed is taken on the next one rather
/// than up to 40 ms later (React Native fires on the frame itself).
const Duration kSelfieShutterPoll = Duration(milliseconds: 16);

/// Guidance waits this long: most faces settle by themselves.
const Duration kSelfiePromptAfter = Duration(milliseconds: 700);

/// The face missing this long on the capture fails the run (`face_lost`;
/// React Native's FACE_GONE_MS).
const Duration kSelfieFaceLostAfter = Duration(milliseconds: 1000);

/// With no usable frame in the whole run after this long, a placed face is
/// photographed as it is (React Native's CAPTURE_GIVE_UP_MS): a detector that
/// never reports a frontal face must not trap anybody on the camera.
const Duration kSelfieNoCandidateTimeout = Duration(milliseconds: 8000);

enum SelfieShutterCall {
  /// Keep waiting.
  wait,

  /// Take the best frame of the run.
  useBest,

  /// No frame of the run qualified: take the current one, as before.
  fallback,
}

/// What the capture should ask for, or null for nothing to fix. [position]
/// is the window's own guidance (move closer, further away, centre).
enum SelfieGuidance { position, lookStraight, moveCloser, holdStill }

/// What to ask for after a frame judged [verdict], [placed] or not in the
/// window. React Native's order: placement first, then the frame's fault.
SelfieGuidance? selfieGuidanceFor(SelfieVerdict? verdict, {bool placed = true}) {
  if (!placed) return SelfieGuidance.position;
  return switch (verdict) {
    SelfieVerdict.turned => SelfieGuidance.lookStraight,
    SelfieVerdict.far => SelfieGuidance.moveCloser,
    SelfieVerdict.eyes || SelfieVerdict.moving => SelfieGuidance.holdStill,
    _ => null,
  };
}

class SelfieShutter {
  SelfieShutter(this.start);

  /// When the final capture began.
  final DateTime start;

  /// When the current hold began; null for none.
  DateTime? _holdSince;
  int _strays = 0;
  bool _held = false;
  bool _lastPlaced = true;

  /// A hold is under way (or done): the guidance stays as it is.
  bool get holding => _holdSince != null;

  /// One analysed frame of the capture: its verdict, and whether the face sat
  /// in the window.
  void feed(SelfieVerdict? verdict, DateTime at, {bool placed = true}) {
    if (_held) return;
    _lastPlaced = placed;
    final usable =
        placed && (verdict == SelfieVerdict.kept || verdict == SelfieVerdict.worse);
    if (usable) {
      _strays = 0;
      final since = _holdSince ??= at;
      if (at.difference(since) >= kSelfieShutterHold) _held = true;
      return;
    }
    // One stray frame inside a hold: the hold stands.
    if (_holdSince != null && _strays < kSelfieShutterStrayFrames) {
      _strays += 1;
      return;
    }
    _holdSince = null;
    _strays = 0;
  }

  SelfieShutterCall decide(DateTime now, {required bool hasBest}) {
    final waited = now.difference(start);
    if (hasBest && (_held || waited > kSelfieCaptureWait)) {
      return SelfieShutterCall.useBest;
    }
    if (!hasBest && _lastPlaced && waited > kSelfieNoCandidateTimeout) {
      return SelfieShutterCall.fallback;
    }
    return SelfieShutterCall.wait;
  }

  /// Whether to say what to fix yet.
  bool shouldGuide(DateTime now) => now.difference(start) >= kSelfiePromptAfter;

  /// The face has been missing from the capture for too long.
  bool faceLost(DateTime now, DateTime? lastSeen) {
    final from = lastSeen == null || lastSeen.isBefore(start) ? start : lastSeen;
    return now.difference(from) > kSelfieFaceLostAfter;
  }
}
