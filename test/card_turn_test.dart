import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Matrix4;
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/card_turn.dart';
import 'package:toden_flutter/src/widgets/document_ghost.dart';

// ─── A card turning over between its sides ────────────────────────────────────
//
// The review's card and the viewer turn over as the scan's sample card does.
// What matters: the face towards the person changes only when the card is edge
// on (so the far face is never seen, nor mirrored), front to back and back to
// front turn opposite ways, and the timing is the scan's.

void main() {
  group('the turn', () {
    test('at rest a side faces the person square on', () {
      expect(cardTurnAt(0), (face: 0, angle: 0.0));
      expect(cardTurnAt(1), (face: 1, angle: 0.0));
    });

    test('the face changes edge on, never before', () {
      expect(cardTurnAt(0.49).face, 0);
      expect(cardTurnAt(0.5).face, 1);
      expect(cardTurnAt(0.51).face, 1);
    });

    test('never turns more than a quarter either way', () {
      for (var t = 0.0; t <= 2; t += 0.01) {
        expect(
            cardTurnAt(t).angle.abs(), lessThanOrEqualTo(math.pi / 2 + 1e-9));
      }
    });

    test('the angle runs on through edge on, without a jump in motion', () {
      // Just before and just after edge on the card is at the same slant, so
      // the face swap is not seen: a quarter turn one way is a quarter the
      // other, edge on.
      final before = cardTurnAt(0.4999).angle;
      final after = cardTurnAt(0.5001).angle;
      expect(before, closeTo(math.pi / 2, 1e-3));
      expect(after, closeTo(-math.pi / 2, 1e-3));
    });

    test('front to back and back to front turn opposite ways', () {
      // Leaving the front the angle grows; leaving the back it shrinks.
      expect(cardTurnAt(0.1).angle, greaterThan(0));
      expect(cardTurnAt(0.9).angle, lessThan(0));
      // Going 0 -> 1 the angle rises through each face; 1 -> 0 it falls.
      expect(cardTurnAt(0.2).angle, greaterThan(cardTurnAt(0.1).angle));
      expect(cardTurnAt(0.8).angle, greaterThan(cardTurnAt(0.7).angle));
    });
  });

  group('which way it turns', () {
    /// Where the card's right edge is, [turn] half turns round, [mirrored]
    /// or not: how near (w under 1 is nearer, drawn larger) and its x.
    ({double w, double x}) rightEdge(double turn, {bool mirrored = false}) {
      final angle = cardTurnAt(turn).angle;
      final m = Matrix4.identity()
        ..setEntry(3, 2, kCardTurnPerspective)
        ..rotateY(mirrored ? -angle : angle);
      // The point (100, 0, 0, 1) through the matrix: its x and w.
      final x = m.entry(0, 0) * 100 + m.entry(0, 3);
      final w = m.entry(3, 0) * 100 + m.entry(3, 3);
      return (w: w, x: x / w);
    }

    test("a tab's front to back is the flick-left turn, as on the scan", () {
      // The right edge comes towards the person and over to the left.
      final early = rightEdge(0.2);
      expect(early.w, lessThan(1), reason: 'the right edge comes nearer');
      expect(early.x, lessThan(100), reason: 'and moves over to the left');
    });

    test('mirrored, the right edge goes away instead', () {
      expect(rightEdge(0.2, mirrored: true).w, greaterThan(1));
    });

    test('a flick follows the finger', () {
      // Left to right languages: a flick left shows the back, a flick right
      // the front; both already turn the finger's way.
      expect(flickMirrorsTurn(from: 0, to: 1, fingerLeft: true), isFalse);
      expect(flickMirrorsTurn(from: 1, to: 0, fingerLeft: false), isFalse);
      // Right to left: a flick right shows the back, so the turn is mirrored
      // to follow the finger; and a flick left back to the front.
      expect(flickMirrorsTurn(from: 0, to: 1, fingerLeft: false), isTrue);
      expect(flickMirrorsTurn(from: 1, to: 0, fingerLeft: true), isTrue);
    });
  });

  group('with reduced motion', () {
    test('the side shown fades out, then the next fades in', () {
      expect(cardFadeAt(0), (face: 0, opacity: 1.0));
      expect(cardFadeAt(0.25).face, 0);
      expect(cardFadeAt(0.25).opacity, closeTo(0.5, 1e-9));
      expect(cardFadeAt(0.5).opacity, closeTo(0, 1e-9));
      expect(cardFadeAt(0.75).face, 1);
      expect(cardFadeAt(1), (face: 1, opacity: 1.0));
    });
  });

  group('timing', () {
    test("is the scan's turn-over", () {
      expect(kGhostTurn, kCardTurn);
      expect(kCardTurn, const Duration(milliseconds: 800));
      expect(kCardTurnPerspective, 0.0011);
    });

    test('a turn reversed half way takes half as long to come back', () {
      // Switching sides answers a tap: faster than the guide's teaching turn.
      expect(kSideTurn < kCardTurn, isTrue);
      expect(cardTurnDuration(0, 1, still: false), kSideTurn);
      expect(cardTurnDuration(0.5, 0, still: false), kSideTurn * 0.5);
      expect(cardTurnDuration(1, 1, still: false), Duration.zero);
      expect(cardTurnDuration(0, 1, still: true), kCardTurnFade);
    });
  });

  group('the tab', () {
    test("the labels' colours follow the pill as it slides", () {
      expect(tabSelectedness(0, 0), 1);
      expect(tabSelectedness(0, 1), 0);
      expect(tabSelectedness(0.25, 0), 0.75);
      expect(tabSelectedness(0.25, 1), 0.25);
      expect(tabSelectedness(1, 1), 1);
    });

    test('slides in about a quarter of a second', () {
      expect(kSideTabsSlide.inMilliseconds, inInclusiveRange(250, 320));
    });
  });
}
