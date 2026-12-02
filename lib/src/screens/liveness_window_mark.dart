// The Toden mark in the liveness window (user, 2026-12-02): the split-shield T
// fills the window and a little more, as glass, the way the console's sign-in
// page draws it in its own liveness window (kyc-dashboard
// components/auth/auth-portrait.tsx, drawRim). Fainter than the console's,
// because here the person has to see their own face through it.
//
// Mirrors the web SDK's lib/window-mark.ts and the React Native SDK's
// lib/windowMark.ts. One rule in three languages: change a number in one and
// change all three.

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/trust_attribution.dart';
import '../providers/verification_provider.dart';

/// How wide the mark's drawn part is, as a share of its square, and how wide
/// that is drawn, as a share of the window.
const double _kDrawn = 0.7;
const double _kFills = 1.1;

/// The bar and left half; the right half, lighter, as the mark's own two
/// tones; and the faint edge round both.
const Color kWindowMarkSolid = Color.fromRGBO(255, 255, 255, 0.02);
const Color kWindowMarkLight = Color.fromRGBO(255, 255, 255, 0.012);
const Color kWindowMarkEdge = Color.fromRGBO(255, 255, 255, 0.07);

/// Where the mark's 100-unit square sits in a window of [window]: its top-left
/// corner and side, in logical px. The window clips it.
({double x, double y, double size}) windowMarkPlacement(Size window) {
  final size = window.width * _kFills / _kDrawn;
  return (x: window.width / 2 - size / 2, y: window.height / 2 - size * 0.51, size: size);
}

/// The bar and left half of the mark on its 100-unit square (the SDK's TodenMark).
Path windowMarkSolid() => Path()
  ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(15, 12, 70, 13), const Radius.circular(6.5)))
  ..addPath(
    Path()
      ..moveTo(35, 35)
      ..lineTo(47.5, 35)
      ..lineTo(47.5, 90)
      ..cubicTo(39, 83, 30, 74, 30, 58)
      ..lineTo(30, 40)
      ..arcToPoint(const Offset(35, 35), radius: const Radius.circular(5))
      ..close(),
    Offset.zero,
  );

/// The right half of the mark, drawn lighter.
Path windowMarkLight() => Path()
  ..moveTo(52.5, 35)
  ..lineTo(65, 35)
  ..arcToPoint(const Offset(70, 40), radius: const Radius.circular(5))
  ..lineTo(70, 58)
  ..cubicTo(70, 74, 61, 83, 52.5, 90)
  ..close();

/// The Toden mark as glass over the face. Drawn inside the window's own
/// clipped box, which cuts it off at the window's edge.
class LivenessWindowMark extends ConsumerWidget {
  const LivenessWindowMark({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Not on a white-label flow, whose attribution is the organisation's own
    // (user, 2026-12-02): the same rule that puts their logo, never Toden's
    // mark, on the consent screen (ConsentEmblem).
    final branding = ref.watch(kYCNotifierProvider.select((s) => s.serverConfig.branding));
    if (needsProcessorDisclosure(branding?.trustAttribution)) return const SizedBox.shrink();
    return const IgnorePointer(
      child: CustomPaint(
        key: ValueKey('liveness-window-mark'),
        painter: _WindowMarkPainter(),
      ),
    );
  }
}

class _WindowMarkPainter extends CustomPainter {
  const _WindowMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final place = windowMarkPlacement(size);
    final scale = place.size / 100;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(place.x, place.y)
      ..scale(scale);
    final solid = windowMarkSolid();
    final light = windowMarkLight();
    canvas
      ..drawPath(solid, Paint()..color = kWindowMarkSolid)
      ..drawPath(light, Paint()..color = kWindowMarkLight);
    // The edge stays one px wide whatever the scale.
    final edge = Paint()
      ..color = kWindowMarkEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / scale;
    canvas
      ..drawPath(solid, edge)
      ..drawPath(light, edge)
      ..restore();
  }

  @override
  bool shouldRepaint(_WindowMarkPainter oldDelegate) => false;
}
