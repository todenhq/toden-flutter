import 'package:flutter/material.dart';

import '../config/document_guide.dart';
import '../config/guide_outline.dart';

// ─── Document scan painter ────────────────────────────────────────────────────
//
// The drawing half of DocumentScanOverlay, split out for the 200-line rule.
// Layers, back to front: the dimmed surround, the dwell's white line round the
// window, then (painted by [DocumentGuideCornersPainter], so they can breathe
// on their own opacity) the four white corner marks.

/// The window's corner radius.
const double kDocumentGuideRadius = 16;

/// The corner marks' share of the window's short side.
const double kDocumentGuideCornerShare = 0.14;

/// The width of the corner marks and of the dwell's line.
const double kDocumentGuideStroke = 3;

/// The surround: dark enough that the document is the lit subject, and darker
/// once the document is held, so the moment of capture reads as a focus.
const double kDocumentScrimOpen = 0.5;
const double kDocumentScrimLocked = 0.62;

class DocumentScanPainter extends CustomPainter {
  final double aspect;
  final DocumentGuideBand? band;

  /// Darkness outside the window.
  final double scrim;

  /// 0..1 of the dwell's line drawn round the window, from top centre.
  final double drawn;

  const DocumentScanPainter({
    required this.aspect,
    this.band,
    required this.scrim,
    required this.drawn,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = documentGuideRect(size, aspect, band: band);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(kDocumentGuideRadius));

    // Dim everything outside the window so the eye goes to the document.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(rrect),
    );
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: scrim));

    // The dwell: a white line round the frame, from top centre, closing as the
    // photo is taken. Nothing at all at nothing, so no cap shows as a dot.
    final t = drawn.clamp(0.0, 1.0);
    if (t <= 0.005) return;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = kDocumentGuideStroke
      ..strokeCap = StrokeCap.round;
    for (final metric in roundedRectOutline(rect, kDocumentGuideRadius).computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * t), line);
    }
  }

  @override
  bool shouldRepaint(DocumentScanPainter oldDelegate) =>
      oldDelegate.scrim != scrim ||
      oldDelegate.drawn != drawn ||
      oldDelegate.aspect != aspect ||
      oldDelegate.band != band;
}

/// The four white corner marks round the window, each an arm along both edges
/// with the window's own curve at its corner.
class DocumentGuideCornersPainter extends CustomPainter {
  final double aspect;
  final DocumentGuideBand? band;

  const DocumentGuideCornersPainter({required this.aspect, this.band});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = documentGuideRect(size, aspect, band: band);
    final arm = rect.shortestSide * kDocumentGuideCornerShare;
    const r = kDocumentGuideRadius;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = kDocumentGuideStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final x = rect.left, y = rect.top, w = rect.width, h = rect.height;
    canvas
      ..drawPath(
          Path()
            ..moveTo(x, y + arm)
            ..lineTo(x, y + r)
            ..quadraticBezierTo(x, y, x + r, y)
            ..lineTo(x + arm, y),
          paint)
      ..drawPath(
          Path()
            ..moveTo(x + w - arm, y)
            ..lineTo(x + w - r, y)
            ..quadraticBezierTo(x + w, y, x + w, y + r)
            ..lineTo(x + w, y + arm),
          paint)
      ..drawPath(
          Path()
            ..moveTo(x + w, y + h - arm)
            ..lineTo(x + w, y + h - r)
            ..quadraticBezierTo(x + w, y + h, x + w - r, y + h)
            ..lineTo(x + w - arm, y + h),
          paint)
      ..drawPath(
          Path()
            ..moveTo(x + arm, y + h)
            ..lineTo(x + r, y + h)
            ..quadraticBezierTo(x, y + h, x, y + h - r)
            ..lineTo(x, y + h - arm),
          paint);
  }

  @override
  bool shouldRepaint(DocumentGuideCornersPainter oldDelegate) =>
      oldDelegate.aspect != aspect || oldDelegate.band != band;
}
