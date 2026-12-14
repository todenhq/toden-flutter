import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'selfie_pick.dart' show kSelfieFaceCentreY, kSelfieFaceShare;

// ─── What the full-screen selfie review shows, and where ─────────────────────
//
// The selfie that is uploaded is a tight 3:4 cut round the face
// (selfie_pick.dart). Spread over the whole screen, that cut was enlarged until
// the face was bigger than the window, which the camera had never shown (user
// report 2026-11-17: "that was not how it looked when it was captured ... it
// must always fit the frame on all devices").
//
// So the review shows the camera FRAME the selfie was cut from, drawn the way
// the camera drew it: filling the screen, under the same light blur round the
// window. Two things are done for the face, in this order:
//
//   it fits         A face held close enough to spill over the window makes
//                   the picture smaller until it fits, and the face is kept
//                   inside the window's edges. This can leave a strip of the
//                   screen without picture, which the view fades out rather
//                   than cutting off.
//   it is central   As far as that goes without uncovering the screen.
//
// Pure. A port of the web SDK's lib/selfie-review.ts.

/// Where the face is in a frame, in shares of it: its top left and size.
class ShareBox {
  const ShareBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;
}

/// The camera frame a selfie was cut from. Held in memory; never uploaded.
class SelfieScene {
  const SelfieScene({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.face,
  });

  /// The frame, mirrored as the person saw it.
  final Uint8List jpeg;
  final int width;
  final int height;

  /// Where the face is, in shares of the frame.
  final ShareBox face;
}

/// The face is at most this share of the window's width and height: the
/// capture's own limit (face_window.dart kFaceWindowMaxFill), so a face the
/// capture accepted is shown at the size it was captured at (user report
/// 2026-12-08: the review drew it differently from the capture).
const double kReviewFaceMaxFill = 1.0;

/// The face box from the detectors' centre and width (shares of the frame's
/// width). The detectors' face boxes are about square, so its height in
/// pixels is taken as its width.
ShareBox faceShareBox({
  required double centreX,
  required double centreY,
  required double width,
  required int frameWidth,
  required int frameHeight,
}) {
  final height = frameHeight <= 0 ? width : width * frameWidth / frameHeight;
  return ShareBox(
    x: centreX - width / 2,
    y: centreY - height / 2,
    width: width,
    height: height,
  );
}

/// One axis: where the camera drew the picture (centred on the camera area),
/// moved only as far as keeps the face inside the window. It used to move the
/// face to the window's centre, so the review showed the face somewhere other
/// than where the person had placed it (user report 2026-12-08).
double _along(double screen, double size, double faceStart, double faceSize,
    double windowStart, double windowSize) {
  final asCamera = (screen - size) / 2;
  // The face's near edge not before the window's, its far edge not past it.
  final least = windowStart - faceStart * size;
  final most = windowStart + windowSize - (faceStart + faceSize) * size;
  return math.min(most, math.max(least, asCamera));
}

/// Where the camera frame goes on the review, in the camera area's own
/// points. [window] is the face window, its top [windowTop] down the camera
/// area and centred across it.
///
/// [magnify] is how much larger than cover-fit the camera was drawn.
Rect sceneOnReview(
  Size scene,
  ShareBox face,
  Size frame,
  Size window,
  double windowTop, {
  double magnify = 1,
}) {
  final cover =
      math.max(frame.width / scene.width, frame.height / scene.height) *
          magnify;
  // How much of the window the face takes drawn as the camera drew it.
  final fill = math.max(
    face.width * scene.width * cover / window.width,
    face.height * scene.height * cover / window.height,
  );
  final scale = cover * math.min(1.0, kReviewFaceMaxFill / fill);
  final width = scene.width * scale;
  final height = scene.height * scale;
  return Rect.fromLTWH(
    _along(frame.width, width, face.x, face.width,
        (frame.width - window.width) / 2, window.width),
    _along(frame.height, height, face.y, face.height, windowTop, window.height),
    width,
    height,
  );
}

/// Where the face sits in a selfie cut to the standard frame
/// (selfie_pick.dart): centred across, [kSelfieFaceCentreY] down, and
/// [kSelfieFaceShare] of the width.
ShareBox standardStillFace(Size still) => faceShareBox(
      centreX: 0.5,
      centreY: kSelfieFaceCentreY,
      width: kSelfieFaceShare,
      frameWidth: still.width.round(),
      frameHeight: still.height.round(),
    );

/// Where the selfie itself goes on the review when the frame it was cut from
/// is not held (a capture with no frame kept, or an earlier visit's): cover-fit
/// to the camera area, made smaller only if the face would spill over the
/// window, and moved so the face's centre is the window's centre. One picture
/// under the blur and in the window, so the face in the window is the face
/// round it (user report 2026-12-12: the window showed a different, closer
/// crop from the picture round it). An edge the picture no longer reaches
/// fades out, as the scene's do.
Rect stillOnReview(Size still, Size frame, Size window, double windowTop) {
  final face = standardStillFace(still);
  final cover =
      math.max(frame.width / still.width, frame.height / still.height);
  final fill = math.max(
    face.width * still.width * cover / window.width,
    face.height * still.height * cover / window.height,
  );
  final scale = cover * math.min(1.0, kReviewFaceMaxFill / fill);
  final width = still.width * scale;
  final height = still.height * scale;
  return Rect.fromLTWH(
    frame.width / 2 - (face.x + face.width / 2) * width,
    windowTop + window.height / 2 - (face.y + face.height / 2) * height,
    width,
    height,
  );
}

/// The centre of [face] (shares of the picture) on the screen, with the
/// picture drawn [at].
Offset faceCentreOnScreen(Rect at, ShareBox face) => Offset(
      at.left + (face.x + face.width / 2) * at.width,
      at.top + (face.y + face.height / 2) * at.height,
    );

/// Which edges of the camera area the picture does not reach.
({bool left, bool right, bool top, bool bottom}) uncovered(
        Rect at, Size frame) =>
    (
      left: at.left > 0.5,
      right: at.right < frame.width - 0.5,
      top: at.top > 0.5,
      bottom: at.bottom < frame.height - 0.5,
    );
