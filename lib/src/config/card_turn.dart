import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic;

// ─── A document card turning over ─────────────────────────────────────────────
//
// The scan asks the person to turn their card over with a card that turns
// where it stands (widgets/document_ghost.dart). The review's card and the
// viewer turn the same way, with the same timing, curve and depth, when the
// person switches between Front and Back, so the two read as one movement.
//
// A turn is counted in half turns: 0 shows the first side (the front), 1 the
// second (the back), 2 a third page, and so on. Going up turns the card one
// way, going down the other. Only the face towards the person shows: the face
// changes when the card is edge on, as a real card's would. Kept pure so the
// arithmetic is tested without a widget. The web and React Native SDKs use the
// same numbers: change them together.

/// One half turn: the scan's turn-over.
const Duration kCardTurn = Duration(milliseconds: 800);

/// Switching sides on the review's card and in the viewer: faster than the
/// capture guide's turn, which teaches the motion, because here it answers a
/// tap or a flick (user decision 2026-12-09). Same curve and depth.
const Duration kSideTurn = Duration(milliseconds: 450);

/// Its curve: slow off the mark, quick through edge on, settling slowly.
const Cubic kCardTurnCurve = Cubic(0.65, 0, 0.35, 1);

/// The depth of the turn (a Matrix4's perspective entry, 3,2).
const double kCardTurnPerspective = 0.0011;

/// With reduced motion the card does not turn: the side shown fades out and
/// the next fades in, this long in all.
const Duration kCardTurnFade = Duration(milliseconds: 200);

/// How long the Front / Back tab's pill takes to slide to the side chosen.
const Duration kSideTabsSlide = Duration(milliseconds: 280);

/// A card [turn] half turns round: the face towards the person (the nearest
/// whole half turn) and the card's angle about its upright axis, in radians,
/// never more than a quarter turn either way.
({int face, double angle}) cardTurnAt(double turn) {
  final face = turn.round();
  return (face: face, angle: math.pi * (turn - face));
}

/// With reduced motion: the face shown at [turn] and how opaque it is. The
/// side left fades out to nothing by half way, the side chosen fades in.
({int face, double opacity}) cardFadeAt(double turn) {
  final face = turn.round();
  return (face: face, opacity: (1 - 2 * (turn - face).abs()).clamp(0.0, 1.0));
}

/// How long the rest of a turn from [from] to [to] takes: [kSideTurn] (or
/// [kCardTurnFade]) for each half turn left, so a turn reversed half way takes
/// half as long to come back.
Duration cardTurnDuration(double from, int to, {required bool still}) {
  final each = still ? kCardTurnFade : kSideTurn;
  return each * (to - from).abs();
}

/// How chosen segment [index] of the tab looks with the pill at [pill] (in
/// segments, sliding between whole numbers): 1 under the pill, 0 a segment
/// or more away. The labels' colours cross-fade by it.
double tabSelectedness(double pill, int index) =>
    (1 - (pill - index).abs()).clamp(0.0, 1.0);

/// Whether a flick from side [from] to side [to] turns the card the other way
/// round from a tab's turn. The card follows the finger: a flick left brings
/// its right edge towards the person and over to the left, a flick right the
/// opposite. A tab's turn going up (front to back) is the flick-left motion,
/// going down the flick-right one; so a flick that disagrees mirrors it.
/// (In right-to-left languages a flick right shows the back: mirrored.)
bool flickMirrorsTurn({
  required int from,
  required int to,
  required bool fingerLeft,
}) =>
    (to > from) != fingerLeft;
