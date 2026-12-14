import 'dart:math' as math;
import 'dart:ui' show Path, Rect, Size;

// ─── A captured document shown as the card it is ──────────────────────────────
//
// The numbers behind widgets/document_card.dart and the document review's
// layout, kept pure so they are tested without a widget.
//
// The picture IS the card: the document's own shape (an ID card, a passport
// page), a real ID card's corners for that shape, and the selfie camera's ring
// round it, cut into the same four parts with the same gap
// (screens/liveness_window_line.dart). The web and React Native SDKs draw the
// same card from the same numbers: change them together.

/// A real ID card's corner as a share of its width (ISO/IEC 7810 ID-1: a
/// 3.18 mm corner on an 85.6 mm card).
const double kCardCornerShare = 0.037;

/// The ring's line on a page. Half the camera's ([kRingStroke], 6): the
/// camera's weight reads heavy round a picture at rest.
const double kCardRingStroke = 3;

/// The clear gap between the card and the inside of the ring: the camera's
/// own ([kRingGap]).
const double kCardRingGap = 7;

/// Gap between two of the ring's parts, along it: 10, as the React Native SDK
/// draws it (user, 2026-12-13); the camera keeps [kRingSegmentGap]. The ends
/// are round, so what is seen is this less the line.
const double kCardRingPartGap = 10;

/// The ring's parts, as on the selfie camera.
const int kCardRingParts = 4;

/// How far the ring reaches past the card on every side.
const double kCardRingReach = kCardRingGap + kCardRingStroke;

/// The ring's numbers at one size: its line, the clear gap inside it, the gap
/// between its parts.
class CardRingSpec {
  const CardRingSpec(
      {required this.line, required this.gap, required this.partGap});
  final double line;
  final double gap;
  final double partGap;

  /// How far it reaches past the card on every side, its line included.
  double get reach => gap + line;
}

/// The full-size ring (the review's card, the address photo).
const CardRingSpec kTileRing = CardRingSpec(
    line: kCardRingStroke, gap: kCardRingGap, partGap: kCardRingPartGap);

/// The same ring at a small card's size (the uploaded document's page beside
/// its name), as React Native draws it (lib/documentTile SMALL_RING; user,
/// 2026-12-12: "RN has this document cut borders on it, add it to react and
/// flutter").
const CardRingSpec kSmallRing = CardRingSpec(line: 2, gap: 3, partGap: 6);

/// The same ring at thumbnail size (a 48 point picture), as React Native's
/// THUMB_RING.
const CardRingSpec kThumbRing = CardRingSpec(line: 1.5, gap: 2, partGap: 4.5);

/// The ring for a card [width] wide, its ring included, as React Native's
/// ringFor: heavier in proportion as the picture gets smaller, so it still
/// reads, never heavier than the full size's.
CardRingSpec cardRingFor(double width) {
  if (width < 72) return kThumbRing;
  if (width < 160) return kSmallRing;
  return kTileRing;
}

/// The card's corner for a card [width] wide: a real card's, never rounder
/// than [cap], the workflow's own radius (`UiRadius.sm`).
double documentCardRadius(double width, {required double cap}) =>
    math.max(0, math.min(width * kCardCornerShare, cap));

/// The outline of a rounded rectangle, clockwise from the middle of its top
/// edge, so four equal parts put a gap at the middle of every side. The
/// card's counterpart of the selfie window's `windowOutline`.
Path cardOutline(Rect rect, double radius) {
  final r = math.min(radius, math.min(rect.width, rect.height) / 2);
  final l = rect.left, t = rect.top, rr = rect.right, b = rect.bottom;
  Rect corner(double x, double y) => Rect.fromLTWH(x, y, r * 2, r * 2);
  return Path()
    ..moveTo(rect.center.dx, t)
    ..lineTo(rr - r, t)
    ..arcTo(corner(rr - 2 * r, t), -math.pi / 2, math.pi / 2, false)
    ..lineTo(rr, b - r)
    ..arcTo(corner(rr - 2 * r, b - 2 * r), 0, math.pi / 2, false)
    ..lineTo(l + r, b)
    ..arcTo(corner(l, b - 2 * r), math.pi / 2, math.pi / 2, false)
    ..lineTo(l, t + r)
    ..arcTo(corner(l, t), math.pi, math.pi / 2, false)
    ..lineTo(rect.center.dx, t);
}

/// The stretches of an outline [length] long that the ring draws: [parts]
/// equal parts with [gap] centred on each boundary, the first boundary at the
/// outline's start. As the selfie camera's painter cuts its line.
List<({double from, double to})> ringParts(
  double length, {
  int parts = kCardRingParts,
  double gap = kCardRingPartGap,
}) {
  final n = math.max(1, parts);
  if (n == 1) return [(from: 0, to: length)];
  final each = length / n;
  final g = gap >= each ? 0.0 : gap;
  return [
    for (var i = 0; i < n; i++)
      (from: i * each + g / 2, to: (i + 1) * each - g / 2),
  ];
}

// ─── The review's card ────────────────────────────────────────────────────────
//
// The review shows ONE card at the column's width with a Front / Back tab
// above it (user, 2026-12-09: two stacked cards, then the card turning over
// between its sides). A short screen narrows the card so it, its Retake and
// the pinned Continue stay in view, never below [kReviewCardMinShare] of the
// width (past that the review scrolls).

/// A card is never narrowed below this share of the width to fit.
const double kReviewCardMinShare = 0.72;

/// What the review takes besides its card: the tab above (46 + 12), the
/// retake under it (4 + 36) and the hint line (4 + 20).
const double kReviewCardChrome = 58 + 40 + 24;

/// The width of the review's card, ring included, in a column [width] by
/// [height] (the room left under the status line): the widest card of
/// [aspect] (width over height) that fits with [kReviewCardChrome], no
/// narrower than [kReviewCardMinShare] of the width.
double reviewCardWidth({
  required double width,
  required double height,
  required double aspect,
}) {
  final w = math.max(0.0, width);
  if (!height.isFinite || height <= 0 || aspect <= 0) return w;
  const reach = kCardRingReach * 2;
  // The ring adds its reach on every side; the card inside keeps the aspect.
  final fits = (height - kReviewCardChrome - reach) * aspect + reach;
  return math.max(w * kReviewCardMinShare, math.min(w, fits));
}

/// The largest card of [aspect] that fits [box], ring included: a front
/// preview that takes the room left on screen.
Size cardSizeIn(Size box, double aspect) {
  if (box.isEmpty || aspect <= 0) return Size.zero;
  const reach = kCardRingReach * 2;
  final innerW = math.max(0.0, box.width - reach);
  final innerH = math.max(0.0, box.height - reach);
  final w = math.min(innerW, innerH * aspect);
  return Size(w + reach, w / aspect + reach);
}

/// Where the light band is, from -1 (off the left edge) to 1 (off the right),
/// [t] of the way through the sweep; and how bright it is (0 to 1), faded in
/// over the first fifth and out over the last.
({double position, double opacity}) sweepAt(double t) {
  final v = t.clamp(0.0, 1.0);
  final opacity = v < 0.2 ? v / 0.2 : (v > 0.8 ? (1 - v) / 0.2 : 1.0);
  return (position: -1.1 + 2.2 * v, opacity: opacity);
}
