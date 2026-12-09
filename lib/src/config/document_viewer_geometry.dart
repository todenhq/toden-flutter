import 'dart:math' as math;

import 'package:flutter/rendering.dart' show Matrix4, Offset, Size;

// ─── The document viewer's arithmetic ─────────────────────────────────────────
//
// widgets/document_viewer.dart shows a captured document full screen: pinch,
// double-tap and buttons zoom it, Rotate turns it a quarter at a time, and a
// swipe down at fit closes it. Rotating is for looking only: the stored and
// uploaded image never changes. The numbers live here, pure, so they are
// tested without a widget. The web and React Native viewers use the same
// limits: change them together.

/// Fit to the screen is the smallest the picture gets.
const double kViewerMinScale = 1;

/// And this the largest: past it a phone photo of a card is only grain.
const double kViewerMaxScale = 5;

/// One press of Zoom in multiplies the scale by this; Zoom out divides.
const double kViewerZoomStep = 1.6;

/// A double tap on a picture at fit zooms to this, about the tap.
const double kViewerDoubleTapScale = 2.5;

/// A scale this close to fit counts as fit (and snaps to it).
const double kViewerFitSnap = 0.04;

/// A swipe down this far, or this fast, closes the viewer.
const double kViewerDismissDistance = 110;
const double kViewerDismissVelocity = 800;

/// The scale [current] goes to on Zoom in (or out), within the limits; close
/// to fit it snaps to fit.
double steppedScale(double current, {required bool zoomIn}) {
  final next = zoomIn ? current * kViewerZoomStep : current / kViewerZoomStep;
  final clamped = next.clamp(kViewerMinScale, kViewerMaxScale).toDouble();
  return (clamped - kViewerMinScale).abs() < kViewerFitSnap
      ? kViewerMinScale
      : clamped;
}

/// The scale a double tap goes to: in about the tap from fit, back to fit
/// from anything closer.
double doubleTapScale(double current) =>
    current > kViewerMinScale + kViewerFitSnap
        ? kViewerMinScale
        : kViewerDoubleTapScale;

/// The view's transform at [scale], with the point under [focal] (in the
/// viewport) staying under it, from [current]. The picture is never pulled
/// off an edge: it is the viewport's size at fit, so at any scale its edges
/// stay at or past the viewport's.
Matrix4 zoomedAbout({
  required Matrix4 current,
  required double scale,
  required Offset focal,
  required Size viewport,
}) {
  final s0 = current.getMaxScaleOnAxis();
  final t0 = current.getTranslation();
  final s1 = scale.clamp(kViewerMinScale, kViewerMaxScale).toDouble();
  // The content point under the focal point, which must stay there.
  final cx = (focal.dx - t0.x) / s0;
  final cy = (focal.dy - t0.y) / s0;
  final tx = _clampAxis(focal.dx - cx * s1, viewport.width, s1);
  final ty = _clampAxis(focal.dy - cy * s1, viewport.height, s1);
  return Matrix4.identity()
    ..setTranslationRaw(tx, ty, 0)
    ..setEntry(0, 0, s1)
    ..setEntry(1, 1, s1);
}

double _clampAxis(double t, double extent, double scale) =>
    t.clamp(extent * (1 - scale), 0.0).toDouble();

/// How much a picture of [image] must be scaled to fit [stage] when turned
/// by [angle] (radians): its turned bounding box touches the stage. Any angle,
/// so the turn animates smoothly between quarter turns.
double fitScaleAt(Size image, Size stage, double angle) {
  if (image.isEmpty || stage.isEmpty) return 0;
  final c = math.cos(angle).abs(), s = math.sin(angle).abs();
  final boxW = image.width * c + image.height * s;
  final boxH = image.width * s + image.height * c;
  return math.min(stage.width / boxW, stage.height / boxH);
}

/// The angle, in radians, of [quarterTurns] clockwise quarter turns.
double quarterTurnAngle(num quarterTurns) => quarterTurns * math.pi / 2;

/// Whether a swipe down ending [distance] from where it began, at
/// [velocity] (pixels a second, down positive), closes the viewer.
bool closesViewer(double distance, double velocity) =>
    distance > kViewerDismissDistance ||
    (distance > 24 && velocity > kViewerDismissVelocity);

/// How see-through the viewer's stage is while it is dragged down
/// [distance]: it fades towards the page under it as the drag grows.
double dismissFade(double distance) =>
    1 -
    (distance.clamp(0.0, kViewerDismissDistance * 3) /
            (kViewerDismissDistance * 3)) *
        0.6;
