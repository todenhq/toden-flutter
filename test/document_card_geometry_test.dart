import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_card_geometry.dart';
import 'package:toden_flutter/src/screens/liveness_window_line.dart'
    show kRingGap, kRingSegmentGap;

// A captured document drawn as the card it is: a real card's corners, the
// selfie camera's ring, and a review that keeps both sides readable.

void main() {
  group('the card', () {
    test('has a real ID card corner for its width', () {
      // 3.18 mm on 85.6 mm: 3.7% of the width.
      expect(documentCardRadius(200, cap: 100), closeTo(7.4, 0.001));
    });

    test('is never rounder than the workflow asks', () {
      expect(documentCardRadius(600, cap: 12), 12);
      expect(documentCardRadius(600, cap: 0), 0);
    });

    test('the ring keeps the selfie camera gap and part gap', () {
      expect(kCardRingGap, kRingGap);
      expect(kCardRingPartGap, kRingSegmentGap);
      expect(kCardRingParts, 4);
      expect(kCardRingReach, kCardRingGap + kCardRingStroke);
    });
  });

  group('the outline', () {
    test('runs the whole way round the rounded rectangle', () {
      const rect = Rect.fromLTWH(0, 0, 200, 100);
      const r = 10.0;
      final metric = cardOutline(rect, r).computeMetrics().first;
      // Four straight runs plus four quarter circles.
      const expected =
          2 * (200 - 2 * r) + 2 * (100 - 2 * r) + 2 * 3.14159265 * r;
      expect(metric.length, closeTo(expected, 0.5));
    });

    test('starts at the middle of the top edge', () {
      const rect = Rect.fromLTWH(10, 20, 200, 100);
      final metric = cardOutline(rect, 8).computeMetrics().first;
      final start = metric.getTangentForOffset(0)!.position;
      expect(start.dx, closeTo(110, 0.01));
      expect(start.dy, closeTo(20, 0.01));
    });

    test('a corner larger than the card is held to half its side', () {
      const rect = Rect.fromLTWH(0, 0, 40, 20);
      final bounds = cardOutline(rect, 100).getBounds();
      expect(bounds.width, closeTo(40, 0.01));
      expect(bounds.height, closeTo(20, 0.01));
    });
  });

  group('the ring parts', () {
    test('four equal parts with the gap centred on each boundary', () {
      final parts = ringParts(400);
      expect(parts, hasLength(4));
      expect(parts.first.from, 6);
      expect(parts.first.to, 94);
      expect(parts.last.to, 394);
      for (final p in parts) {
        expect(p.to - p.from, closeTo(88, 0.001));
      }
    });

    test('a ring too short for its gaps is drawn unbroken in parts', () {
      final parts = ringParts(40);
      expect(parts.first.from, 0);
      expect(parts.first.to, 10);
    });

    test('one part is the whole line', () {
      expect(ringParts(100, parts: 1), [(from: 0.0, to: 100.0)]);
    });
  });

  group("the review's one card", () {
    test('takes the full width when it fits', () {
      expect(reviewCardWidth(width: 342, height: 900, aspect: 1.586), 342);
    });

    test('a short screen narrows it so it and its retake stay in view', () {
      final width = reviewCardWidth(width: 342, height: 300, aspect: 1.586);
      expect(width, lessThan(342));
      final cardHeight =
          (width - kCardRingReach * 2) / 1.586 + kCardRingReach * 2;
      expect(cardHeight + kReviewCardChrome, lessThanOrEqualTo(300.5));
    });

    test('but never below a readable width: then it scrolls', () {
      expect(reviewCardWidth(width: 342, height: 120, aspect: 1.586),
          closeTo(342 * kReviewCardMinShare, 0.001));
    });

    test('an unbounded height keeps the full width', () {
      expect(
          reviewCardWidth(width: 342, height: double.infinity, aspect: 1.586),
          342);
    });
  });

  group('a card fitted to the room left', () {
    test('is held by the height on a short screen', () {
      final size = cardSizeIn(const Size(340, 200), 1.586);
      expect(size.height, closeTo(200, 0.001));
      expect(size.width, lessThan(340));
    });

    test('is held by the width on a tall screen', () {
      final size = cardSizeIn(const Size(340, 900), 1.586);
      expect(size.width, closeTo(340, 0.001));
    });

    test('keeps the document shape inside its ring', () {
      final size = cardSizeIn(const Size(300, 300), 1.42);
      const reach = kCardRingReach * 2;
      expect((size.width - reach) / (size.height - reach), closeTo(1.42, 1e-9));
    });

    test('nothing to fit is nothing', () {
      expect(cardSizeIn(Size.zero, 1.586), Size.zero);
    });
  });

  group('the light passing once', () {
    test('crosses from off one edge to off the other', () {
      expect(sweepAt(0).position, closeTo(-1.1, 1e-9));
      expect(sweepAt(1).position, closeTo(1.1, 1e-9));
    });

    test('fades in and out at its ends', () {
      expect(sweepAt(0).opacity, 0);
      expect(sweepAt(0.1).opacity, closeTo(0.5, 1e-9));
      expect(sweepAt(0.5).opacity, 1);
      expect(sweepAt(1).opacity, closeTo(0, 1e-9));
    });
  });
}
