import 'dart:math' as math;
import 'dart:ui' show Path, Rect, Offset;

// The document guide's outline, as geometry (widgets/document_scan_overlay.dart).
// Mirrors the React Native SDK's components/viewfinder/guideOutline.ts.

/// PURE. The length of a rounded rectangle's outline, for the dwell's line.
double roundedRectPerimeter(double width, double height, double radius) =>
    2 * (width + height) - 8 * radius + 2 * math.pi * radius;

/// PURE. The outline as one path from top centre, clockwise, so the dwell
/// starts where the eye starts and closes back on itself.
Path roundedRectOutline(Rect rect, double radius) {
  final x = rect.left, y = rect.top, w = rect.width, h = rect.height, r = radius;
  return Path()
    ..moveTo(x + w / 2, y)
    ..lineTo(x + w - r, y)
    ..quadraticBezierTo(x + w, y, x + w, y + r)
    ..lineTo(x + w, y + h - r)
    ..quadraticBezierTo(x + w, y + h, x + w - r, y + h)
    ..lineTo(x + r, y + h)
    ..quadraticBezierTo(x, y + h, x, y + h - r)
    ..lineTo(x, y + r)
    ..quadraticBezierTo(x, y, x + r, y)
    ..close();
}

/// The start of [roundedRectOutline]: the top centre of [rect].
Offset outlineStart(Rect rect) => Offset(rect.center.dx, rect.top);

/// One report of the dwell: how far it was, and when (milliseconds).
class DwellReport {
  const DwellReport(this.progress, this.at);

  final double progress;
  final int at;
}

/// How to animate the dwell's line after a new report.
class DwellStep {
  const DwellStep(this.toValue, this.duration);

  final double toValue;
  final Duration duration;

  @override
  bool operator ==(Object other) =>
      other is DwellStep && other.toValue == toValue && other.duration == duration;

  @override
  int get hashCode => Object.hash(toValue, duration);

  @override
  String toString() => 'DwellStep($toValue, ${duration.inMilliseconds}ms)';
}

/// PURE. How to animate the dwell's line after a new report.
///
/// The dwell fills at a steady rate from the moment the document is held, but
/// it is reported only as often as a frame is read (a few times a second,
/// unevenly), so drawing each report jumped the line forward in steps
/// (2026-12-02: "can the animation be smoother?"). Instead the line runs on
/// towards the end at the rate the reports show, and each report corrects it:
/// steady, and never far from the truth. A lost document draws the line back
/// quickly; a taken photo closes it at once.
DwellStep dwellAnimation(DwellReport? previous, DwellReport next) {
  if (next.progress <= 0) return const DwellStep(0, Duration(milliseconds: 180));
  if (next.progress >= 1) return const DwellStep(1, Duration(milliseconds: 140));
  final rising = previous != null &&
      previous.progress > 0 &&
      next.progress > previous.progress &&
      next.at > previous.at;
  if (!rising) return DwellStep(next.progress, const Duration(milliseconds: 220));
  final rate = (next.progress - previous.progress) / (next.at - previous.at);
  final remaining = (1 - next.progress) / rate;
  return DwellStep(1, Duration(milliseconds: remaining.clamp(120, 4000).round()));
}
