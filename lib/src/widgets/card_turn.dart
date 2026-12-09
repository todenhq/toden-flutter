import 'package:flutter/material.dart';

import '../config/card_turn.dart';

// ─── A card that turns over between its sides ─────────────────────────────────
//
// The document review's card and the viewer's picture turn over like a real
// card when the person switches between Front and Back: about the upright
// axis, in depth, the face towards them changing when the card is edge on
// (so the side turned away is never seen through, nor mirrored). The same
// turn, timing and depth as the scan's turn-over (document_ghost.dart);
// numbers and arithmetic in config/card_turn.dart.
//
// [turn] counts half turns (0 the front, 1 the back). Going up, the right
// edge comes towards the person and over to the left, as on the scan; going
// down, the other way. [mirrored] turns it the other way round, for a flick
// that goes against that. With reduced motion the card does not turn: the
// side shown fades out and the next fades in.
//
// One face is built at a time, and the tree keeps the same shape at rest and
// mid-turn, so a face's own state (a keyed viewer stage) is never rebuilt
// from scratch by the turn.

class CardTurn extends StatelessWidget {
  /// Half turns, animated by the owner (an AnimationController).
  final Animation<double> turn;

  /// Builds the face for side [face] (0, 1, ...).
  final Widget Function(BuildContext context, int face) face;

  /// Reduced motion: fade, do not turn.
  final bool still;

  /// Turn the other way round: a flick sets the way, and the card follows
  /// the finger (config/card_turn.dart flickMirrorsTurn).
  final bool mirrored;

  const CardTurn({
    super.key,
    required this.turn,
    required this.face,
    this.still = false,
    this.mirrored = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: turn,
      builder: (context, _) {
        final v = turn.value;
        if (still) {
          final at = cardFadeAt(v);
          return Opacity(
            opacity: at.opacity,
            child: Transform(
              transform: Matrix4.identity(),
              child: face(context, at.face),
            ),
          );
        }
        final at = cardTurnAt(v);
        return Opacity(
          opacity: 1,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, kCardTurnPerspective)
              ..rotateY(mirrored ? -at.angle : at.angle),
            child: face(context, at.face),
          ),
        );
      },
    );
  }
}

/// Turns [controller] to side [side], over what is left of the way at the
/// scan's pace (a turn reversed half way takes half as long to come back),
/// or fades with [still].
void turnCardTo(AnimationController controller, int side,
    {required bool still}) {
  final duration = cardTurnDuration(controller.value, side, still: still);
  if (duration == Duration.zero) return;
  controller.animateTo(
    side.toDouble(),
    duration: duration,
    curve: still ? Curves.linear : kCardTurnCurve,
  );
}
