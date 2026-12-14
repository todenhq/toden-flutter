import 'dart:typed_data';

import 'package:camera/camera.dart';

import '../config/capture_config.dart';
import '../liveness/face_detection.dart';
import '../liveness/selfie_candidates.dart';
import '../liveness/selfie_pick.dart';
import '../liveness/selfie_review.dart';
import '../services/file_metadata/file_metadata.dart'
    show frameCaptureMetadata, rememberFileMetadata;
import '../services/image_service.dart';

// ─── The selfie, chosen from the live run (screen side) ──────────────────────
//
// The liveness screen owns the frames, so it offers them here: during the
// gestures every third analysed frame, and every frame of the final capture.
// The rules are liveness/selfie_pick.dart; the best frame is held here, and
// encoded cut to the standard frame when the capture takes it.
//
//  - iOS: the analysed CameraImage is in Dart. A frame that beats the held
//    one is copied whole (one BGRA frame) and its sharpness measured.
//  - Android: the native recorder owns the camera and the frame never reaches
//    Dart, so a better frame is grabbed as the recorder's latest still (at
//    most every [_kNativeGrabGap]) and scored by its pose alone.

/// The frame a candidate keeps, with what the capture knows of it for the
/// selfie's details (services/file_metadata): a stream frame has no EXIF.
sealed class SelfieFrame {
  /// When the frame was taken.
  final DateTime takenAt;

  /// The frame's size, as the camera delivered it.
  final int width;
  final int height;
  const SelfieFrame(this.takenAt, this.width, this.height);
}

/// iOS: a copy of the analysed BGRA stream frame.
final class BgraSelfieFrame extends SelfieFrame {
  final Uint8List bytes;
  final int bytesPerRow;
  BgraSelfieFrame(this.bytes, int width, int height, this.bytesPerRow,
      {DateTime? takenAt})
      : super(takenAt ?? DateTime.now(), width, height);
}

/// Android: the recorder's still, already upright and mirrored.
final class StillSelfieFrame extends SelfieFrame {
  final Future<Uint8List?> jpeg;
  StillSelfieFrame(this.jpeg,
      {required int width, required int height, DateTime? takenAt})
      : super(takenAt ?? DateTime.now(), width, height);
}

/// The native still is a JPEG encode on the camera thread: not every frame.
const Duration _kNativeGrabGap = Duration(milliseconds: 300);

/// Later frames that must pass the selfie gate before a native still counts:
/// the first face reported after the grab may be of a frame from before it.
const int _kNativeConfirmFrames = 2;

class LivenessSelfieRun {
  LivenessSelfieRun({required this.ios})
      : candidates = SelfieCandidates<SelfieFrame>(poseZeroFromRun: ios);

  final bool ios;
  final SelfieCandidates<SelfieFrame> candidates;

  int _generation = -1;
  int _offered = 0;
  DateTime? _lastGrab;

  /// The latest offered frame's verdict, and when it came.
  SelfieVerdict? lastVerdict;
  DateTime? lastVerdictAt;

  /// Clears the held selfie when the run has broken since the last frame (the
  /// liveness notifier counts breaks: a continuity jump, a face back after a
  /// gap, a restart).
  void sync(int generation) {
    if (generation == _generation) return;
    _generation = generation;
    clear();
  }

  void clear() {
    candidates.clear();
    lastVerdict = null;
    lastVerdictAt = null;
    _offered = 0;
  }

  bool _turn(bool capturing) {
    _offered++;
    return capturing || _offered % 3 == 0;
  }

  void _verdict(SelfieVerdict v) {
    lastVerdict = v;
    lastVerdictAt = DateTime.now();
  }

  /// Every analysed face, in any phase (the person rests while "Good." is
  /// shown and while the flash paints), so the resting pose and the
  /// stillness check are current when the capture starts. As the React
  /// Native SDK does: without the frames of "Good.", the stillness window
  /// still held the last gesture's moving head when the capture began.
  void observe(LivenessFaceData face) => candidates.observe(face);

  /// A frame that failed the selfie gate without being offered (a second
  /// face, or none): a still waiting for confirmation is dropped.
  void miss() => candidates.miss();

  /// iOS: offer the analysed frame (already [observe]d). The frame kept is
  /// the analysed one itself, so [placed] on it is all the gate needs.
  void offerBgra(
    LivenessFaceData face,
    CameraImage image, {
    required bool capturing,
    required bool placed,
  }) {
    if (!_turn(capturing) || image.planes.isEmpty) return;
    final plane = image.planes.first;
    _verdict(candidates.consider(
      face,
      inStill: SelfieFace.inStill(face, ios: true),
      frameWidth: image.width,
      frameHeight: image.height,
      placed: placed,
      sharpness: (rect) => bgraSharpness(plane.bytes, plane.bytesPerRow, rect),
      grab: () => BgraSelfieFrame(
        Uint8List.fromList(plane.bytes),
        image.width,
        image.height,
        plane.bytesPerRow,
      ),
    ));
  }

  /// Android: offer the recorder's analysed face (already [observe]d);
  /// [width] x [height] is the upright frame, [grab] takes the recorder's
  /// current still. That still is a frame AFTER the analysed one, so it
  /// waits for [_kNativeConfirmFrames] later frames to pass the gate too.
  void offerNative(
    LivenessFaceData face, {
    required int width,
    required int height,
    required Future<Uint8List?> Function() grab,
    required bool capturing,
    required bool placed,
  }) {
    if (!_turn(capturing) || width <= 0 || height <= 0) return;
    final now = DateTime.now();
    final last = _lastGrab;
    final admit = last == null || now.difference(last) >= _kNativeGrabGap;
    _verdict(candidates.consider(
      face,
      inStill: SelfieFace.inStill(face, ios: false),
      frameWidth: width,
      frameHeight: height,
      placed: placed,
      confirmFrames: _kNativeConfirmFrames,
      admit: admit,
      grab: () {
        _lastGrab = now;
        return StillSelfieFrame(grab(), width: width, height: height, takenAt: now);
      },
    ));
  }

  /// The whole camera frame the best selfie was cut from, and where the face
  /// is in it, for the full-screen review (liveness/selfie_review.dart). Null
  /// when there is no best frame or it could not be encoded. Never uploaded.
  Future<SelfieScene?> encodeBestScene() async {
    final best = candidates.best;
    if (best == null) return null;
    final image = await switch (best.frame) {
      BgraSelfieFrame(:final bytes, :final width, :final height, :final bytesPerRow) =>
        processSelfieSceneFrame(
          bytes: bytes,
          width: width,
          height: height,
          bytesPerRow: bytesPerRow,
        ),
      StillSelfieFrame(:final jpeg) => () async {
          final bytes = await jpeg;
          return bytes == null ? null : processSelfieSceneStill(bytes);
        }(),
    };
    if (image == null) return null;
    return SelfieScene(
      jpeg: image.jpeg,
      width: image.width,
      height: image.height,
      // Shares of the frame, so the frame's own size does not matter.
      face: faceShareBox(
        centreX: best.face.centreX,
        centreY: best.face.centreY,
        width: best.face.width,
        frameWidth: image.width,
        frameHeight: image.height,
      ),
    );
  }

  /// The best frame of the run, encoded and cut to the standard frame. Null
  /// when there is none, or it could not be encoded. What the capture knows
  /// of the frame (its size, the moment, the camera's [facing]) is kept for
  /// the selfie's upload (services/file_metadata).
  Future<Uint8List?> encodeBest({String? facing}) async {
    final best = candidates.best;
    if (best == null) return null;
    final frame = best.frame;
    final selfie = await _encode(best);
    if (selfie != null) {
      rememberFileMetadata(
          selfie,
          frameCaptureMetadata(
            takenAt: frame.takenAt,
            width: frame.width,
            height: frame.height,
            facing: facing,
          ));
    }
    return selfie;
  }

  Future<Uint8List?> _encode(SelfieCandidate<SelfieFrame> best) {
    return switch (best.frame) {
      BgraSelfieFrame(:final bytes, :final width, :final height, :final bytesPerRow) =>
        processSelfieFrame(
          bytes: bytes,
          width: width,
          height: height,
          bytesPerRow: bytesPerRow,
          bgra: true,
          // The iOS stream frame is already selfie-mirrored (see the screen).
          mirror: false,
          cut: best.face,
        ),
      StillSelfieFrame(:final jpeg) => () async {
          final bytes = await jpeg;
          return bytes == null ? null : processSelfieStreamStill(bytes, cut: best.face);
        }(),
    };
  }
}

/// The native recorder's still quality, as the capture path uses it.
const int kNativeSelfieQuality = CaptureConfig.selfieImageQuality;
