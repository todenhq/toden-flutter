import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/document_scan_timeline.dart';
import '../config/guide_outline.dart';

// ─── The parts of the document scan's picture ─────────────────────────────────
//
// The document's face, the camera's frame marks and the hold line round the
// document, for widgets/document_scan_preview.dart.

/// One face of the document: the sample on white, as a document is, and the
/// light it catches as it turns.
class ScanPreviewFace extends StatelessWidget {
  const ScanPreviewFace({
    super.key,
    required this.svg,
    required this.radius,
    required this.frame,
    required this.width,
  });

  final String svg;
  final BorderRadius radius;
  final ValueNotifier<DocumentScanFrame> frame;
  final double width;

  @override
  Widget build(BuildContext context) {
    // The sample is printed a little see-through for the camera; here it sits
    // on white, as a document does. The white is tucked inside the sample's
    // own inked edge (its rect at 6 on 1000, stroked 10 wide), and there is no
    // shadow: either showed as a thin line round the document (user,
    // 2026-12-02).
    final ink = (width * 0.008).ceilToDouble();
    final inner = radius.topLeft.x - ink;
    return ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.all(ink),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(inner < 0 ? 0 : inner),
                ),
              ),
            ),
            SvgPicture.string(svg, fit: BoxFit.fill),
            ValueListenableBuilder<DocumentScanFrame>(
              valueListenable: frame,
              builder: (context, f, _) {
                if (f.lift <= 0) return const SizedBox.shrink();
                // The web's glint: a bright stripe in a background two and a
                // half times as wide, slid from 130% to -30% across.
                final turning = f.turn % 1;
                final at = (130 - 160 * turning) / 100;
                return Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                    left: -1.5 * width * at,
                    top: 0,
                    bottom: 0,
                    width: width * 2.5,
                    child: Opacity(
                      opacity: (0.9 * f.lift).clamp(0.0, 1.0),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(-1, -0.27),
                            end: Alignment(1, 0.27),
                            stops: [0.38, 0.5, 0.62],
                            colors: [
                              Color(0x00FFFFFF),
                              Color(0x99FFFFFF),
                              Color(0x00FFFFFF),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ],
        ),
      );
  }
}

/// The hold line round the document as it is read, as the camera's line
/// runs round its window: a gap outside the document, inside the frame marks
/// (2026-12-02). In the text colour, so it shows on a light sheet and a dark
/// one alike.
class ScanPreviewTrace extends CustomPainter {
  const ScanPreviewTrace({
    required this.rect,
    required this.radius,
    required this.trace,
    required this.opacity,
    required this.color,
  });

  /// The line's own rectangle: the document's, grown by the gap.
  final Rect rect;
  final double radius;
  final double trace;
  final double opacity;
  final Color color;

  /// The line's width.
  static const double stroke = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (trace <= 0.005 || opacity <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: color.a * opacity.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    for (final metric in roundedRectOutline(rect, radius).computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * trace.clamp(0.0, 1.0)), paint);
    }
  }

  @override
  bool shouldRepaint(ScanPreviewTrace old) =>
      old.trace != trace ||
      old.opacity != opacity ||
      old.rect != rect ||
      old.radius != radius ||
      old.color != color;
}

/// The frame marks: four corners, 20 across, on a 9 radius, on the frame's own
/// edge so they line up with the content column.
class ScanFrameMarks extends CustomPainter {
  const ScanFrameMarks(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 0.0;
    const side = 20.0;
    const stroke = 2.5;
    const r = 9 - stroke / 2;
    const e = inset + stroke / 2;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final corner = Path()
      ..moveTo(e, inset + side)
      ..lineTo(e, e + r)
      ..arcToPoint(const Offset(e + r, e), radius: const Radius.circular(r))
      ..lineTo(inset + side, e);
    for (var quarter = 0; quarter < 4; quarter++) {
      canvas.save();
      // Each corner is the first, turned to its own corner of the frame.
      canvas.translate(size.width / 2, size.height / 2);
      canvas.rotate(quarter * math.pi / 2);
      final w = quarter.isEven ? size.width : size.height;
      final h = quarter.isEven ? size.height : size.width;
      canvas.translate(-w / 2, -h / 2);
      canvas.drawPath(corner, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ScanFrameMarks old) => old.color != color;
}
