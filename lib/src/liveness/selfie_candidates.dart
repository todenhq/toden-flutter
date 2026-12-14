import 'face_detection.dart';
import 'selfie_pick.dart';

// ─── The best selfie seen so far in one liveness run ─────────────────────────
//
// Rules in selfie_pick.dart. The screen offers the frames it analyses, during
// the gestures (a share of them) and every frame of the final capture. A
// frame that faces the camera with the eyes open and the face close enough is
// kept if it beats the one held; the screen keeps that frame's pixels (the
// [T] it hands over). A broken run (a continuity jump or a face that came back
// after a gap) clears it: the selfie must come from the same unbroken live run
// as the gestures. The Flutter mirror of the web SDK's lib/selfie-candidates.ts,
// plus one rule of its own: the face must have held still for a moment
// (SelfieSteadiness), or a frame from mid-movement can be kept smeared.
//
// Only a frame that passes the selfie gate itself may be kept: placed in the
// window and the whole face in the picture ([placed]; user report 2026-12-12,
// on web: a person moved away as the shutter fired and the selfie showed half
// a face). Where the kept pixels are not the analysed frame but a still taken
// after it (Android: the recorder's latest frame), the still waits
// ([confirmFrames]) until later frames have passed the gate too, and is
// dropped if one fails first ([miss]).

/// Why a frame was or was not kept, so the capture can say what to fix.
/// [outside] is a frame that failed the selfie gate: out of place in the
/// window, or part of the face outside the picture.
enum SelfieVerdict { kept, worse, outside, turned, far, eyes, moving }

/// A kept frame: what the screen held of it, where the face is, its score.
class SelfieCandidate<T> {
  final T frame;
  final SelfieFace face;
  final double score;
  const SelfieCandidate(this.frame, this.face, this.score);
}

class SelfieCandidates<T> {
  SelfieCandidates({required bool poseZeroFromRun})
      : _zero = SelfieAngleZero(fromRun: poseZeroFromRun);

  final SelfieAngleZero _zero;
  final SelfieSteadiness _steady = SelfieSteadiness();
  SelfieCandidate<T>? _best;

  /// A still taken after the frame that earned it, waiting for later frames
  /// to pass the gate before it may become [best].
  SelfieCandidate<T>? _pending;
  int _pendingFrames = 0;

  /// The best selfie so far: always one whose frame passed the gate.
  SelfieCandidate<T>? get best => _best;

  /// Forget the selfie held (and the resting pose), for a broken run.
  void clear() {
    _best = null;
    _pending = null;
    _zero.clear();
    _steady.clear();
  }

  /// A frame failed the gate without being offered (a second face, or none):
  /// a still waiting for confirmation is not the selfie.
  void miss() => _pending = null;

  /// One judged frame for the still waiting: [passes] counts toward it, a
  /// failure drops it; once enough have passed it becomes [best] if better.
  void _settle(bool passes) {
    final pending = _pending;
    if (pending == null) return;
    if (!passes) {
      _pending = null;
      return;
    }
    _pendingFrames -= 1;
    if (_pendingFrames > 0) return;
    _pending = null;
    final held = _best;
    if (held == null || pending.score > held.score) _best = pending;
  }

  /// Every analysed face, so the resting pose (iPhone) follows the run and
  /// the next frame judged knows whether the face has held still.
  void observe(LivenessFaceData face, {DateTime? at}) {
    _zero.add(face);
    _steady.add(face, at ?? DateTime.now());
  }

  /// The verdict on one frame, without keeping anything. [face] is the one
  /// last [observe]d: steadiness is the run's, not the frame's.
  SelfieVerdict judge(LivenessFaceData face, SelfieFace inStill, int frameWidth, int frameHeight) {
    final pose = SelfiePose.of(face, pitchZero: _zero.pitch, rollZero: _zero.roll);
    if (!isFrontal(pose)) return SelfieVerdict.turned;
    if (selfieFrame(inStill, frameWidth, frameHeight) == null) return SelfieVerdict.far;
    if (!eyesOpen(face)) return SelfieVerdict.eyes;
    if (!_steady.steady) return SelfieVerdict.moving;
    return SelfieVerdict.worse;
  }

  /// Offer one analysed frame. [sharpness] measures the frame's selfie region
  /// (null where the frame never reaches Dart); [grab] keeps the frame and is
  /// called only when it beats the one held. [admit] false judges the frame
  /// without keeping it (a source that cannot afford to grab every better
  /// frame). [placed] is the selfie gate's placement on this same frame: a
  /// frame out of place is never kept. [confirmFrames] above 0 says [grab]
  /// takes a still AFTER this frame: it waits for that many later frames to
  /// pass the gate before it may become [best].
  SelfieVerdict consider(
    LivenessFaceData face, {
    required SelfieFace inStill,
    required int frameWidth,
    required int frameHeight,
    required T Function() grab,
    required bool placed,
    double? Function(PixelRect rect)? sharpness,
    bool admit = true,
    int confirmFrames = 0,
  }) {
    final judged = judge(face, inStill, frameWidth, frameHeight);
    final verdict = placed ? judged : SelfieVerdict.outside;
    _settle(verdict == SelfieVerdict.worse);
    if (verdict != SelfieVerdict.worse) return verdict;
    final pose = SelfiePose.of(face, pitchZero: _zero.pitch, rollZero: _zero.roll);
    final rect = selfieFrame(inStill, frameWidth, frameHeight)!;
    final score = selfieScore(pose, sharpness?.call(rect));
    final held = _best;
    if (!admit || _pending != null || (held != null && held.score >= score)) {
      return SelfieVerdict.worse;
    }
    final candidate = SelfieCandidate(grab(), inStill, score);
    if (confirmFrames > 0) {
      _pending = candidate;
      _pendingFrames = confirmFrames;
    } else {
      _best = candidate;
    }
    return SelfieVerdict.kept;
  }
}
