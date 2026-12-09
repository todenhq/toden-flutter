import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_viewer_geometry.dart';

// The document viewer's zoom, turn and swipe-to-close, as numbers.

void main() {
  group('zoom buttons', () {
    test('step in and out by one factor', () {
      expect(steppedScale(1, zoomIn: true), kViewerZoomStep);
      expect(steppedScale(kViewerZoomStep, zoomIn: false), 1);
    });

    test('stop at the limits', () {
      expect(steppedScale(4.5, zoomIn: true), kViewerMaxScale);
      expect(steppedScale(1, zoomIn: false), kViewerMinScale);
    });

    test('snap to fit when a step lands next to it', () {
      expect(steppedScale(1.62, zoomIn: false), 1);
    });
  });

  group('double tap', () {
    test('zooms in from fit', () {
      expect(doubleTapScale(1), kViewerDoubleTapScale);
    });

    test('goes back to fit from anything closer', () {
      expect(doubleTapScale(1.8), 1);
      expect(doubleTapScale(5), 1);
    });
  });

  group('zooming about a point', () {
    const viewport = Size(400, 600);

    test('keeps the point under the finger where it was', () {
      final m = zoomedAbout(
        current: Matrix4.identity(),
        scale: 2,
        focal: const Offset(200, 300),
        viewport: viewport,
      );
      final p = MatrixUtils.transformPoint(m, const Offset(200, 300));
      expect(p.dx, closeTo(200, 1e-9));
      expect(p.dy, closeTo(300, 1e-9));
      expect(m.getMaxScaleOnAxis(), 2);
    });

    test('never pulls the picture off an edge', () {
      final m = zoomedAbout(
        current: Matrix4.identity(),
        scale: 2,
        focal: Offset.zero,
        viewport: viewport,
      );
      final t = m.getTranslation();
      expect(t.x, 0);
      expect(t.y, 0);
      final far = zoomedAbout(
        current: Matrix4.identity(),
        scale: 3,
        focal: const Offset(400, 600),
        viewport: viewport,
      );
      final ft = far.getTranslation();
      expect(ft.x, closeTo(-800, 1e-9));
      expect(ft.y, closeTo(-1200, 1e-9));
    });

    test('holds the scale within the limits', () {
      final m = zoomedAbout(
        current: Matrix4.identity(),
        scale: 50,
        focal: const Offset(200, 300),
        viewport: viewport,
      );
      expect(m.getMaxScaleOnAxis(), kViewerMaxScale);
    });

    test('zooms on from a zoomed view about the same content', () {
      final first = zoomedAbout(
        current: Matrix4.identity(),
        scale: 2,
        focal: const Offset(100, 100),
        viewport: viewport,
      );
      final second = zoomedAbout(
        current: first,
        scale: 4,
        focal: const Offset(100, 100),
        viewport: viewport,
      );
      // The content under the finger at the first zoom (content 100, 100)
      // is still under it at the second.
      final p = MatrixUtils.transformPoint(second, const Offset(100, 100));
      expect(p.dx, closeTo(100, 1e-9));
      expect(p.dy, closeTo(100, 1e-9));
      expect(second.getMaxScaleOnAxis(), 4);
    });
  });

  group('turning', () {
    const card = Size(1586, 1000);
    const stage = Size(390, 600);

    test('fits a card across a portrait stage by its width', () {
      expect(fitScaleAt(card, stage, 0), closeTo(390 / 1586, 1e-9));
    });

    test('a quarter turn stands it up and fits it by the height', () {
      final k = fitScaleAt(card, stage, math.pi / 2);
      // Turned, its 1586 runs down the stage: bounded by 600 down, 390 across.
      expect(k, closeTo(math.min(600 / 1586, 390 / 1000), 1e-9));
    });

    test('part way through a turn the corners still stay on the stage', () {
      const angle = math.pi / 4;
      final k = fitScaleAt(card, stage, angle);
      final c = math.cos(angle), s = math.sin(angle);
      final w = (card.width * c + card.height * s) * k;
      final h = (card.width * s + card.height * c) * k;
      expect(w, lessThanOrEqualTo(390 + 1e-9));
      expect(h, lessThanOrEqualTo(600 + 1e-9));
    });

    test('quarter turns are right angles, clockwise', () {
      expect(quarterTurnAngle(1), closeTo(math.pi / 2, 1e-12));
      expect(quarterTurnAngle(4), closeTo(2 * math.pi, 1e-12));
    });

    test('nothing to fit is no scale', () {
      expect(fitScaleAt(Size.zero, stage, 0), 0);
    });
  });

  group('swipe down to close', () {
    test('closes when dragged far enough', () {
      expect(closesViewer(kViewerDismissDistance + 1, 0), isTrue);
      expect(closesViewer(kViewerDismissDistance - 1, 0), isFalse);
    });

    test('closes on a flick that has started to move', () {
      expect(closesViewer(30, kViewerDismissVelocity + 1), isTrue);
      expect(closesViewer(10, kViewerDismissVelocity + 1), isFalse,
          reason: 'a tap that jitters is not a swipe');
    });

    test('the stage fades as it is dragged, never away entirely', () {
      expect(dismissFade(0), 1);
      expect(dismissFade(10000), closeTo(0.4, 1e-9));
      expect(dismissFade(100), lessThan(1));
    });
  });
}
