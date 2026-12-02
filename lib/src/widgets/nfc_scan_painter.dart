import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/theme.dart';

/// The drawing half of the NFC scan illustration — see
/// `nfc_scan_illustration.dart` for the widget and the parity contract.
/// Every coordinate is the web SDK's, digit for digit, in its 320×240 space;
/// the canvas is scaled so the geometry never has to be re-derived here.

const nfcScanCoupling = Offset(173, 88);

/// (radius, base opacity, animation delay ms) — one entry per field ripple.
const nfcScanWaves = [
  (16.0, 0.9, 0),
  (28.0, 0.65, 150),
  (40.0, 0.42, 300),
];

const _spreadDeg = 56.0;
const _periodMs = 1800.0;

/// The document's tilt and the phone's: calmer since 2026-12-02 (7 and -5).
const nfcScanDocumentTilt = 4.0;
const nfcScanPhoneTilt = -3.0;

/// How far the document and the phone travel to meet, and how far the phone
/// leans in at each pulse, in the 320-wide drawing's units.
const nfcScanArriveTravel = 28.0;
const nfcScanLean = 3.0;

/// How far the phone leans at a point of the pulse, 0..1: the field's own
/// rise and fall, so it leans in as each ripple goes out.
double nfcLean(double controllerValue) => (nfcWavePulse(controllerValue, 0) - 0.25) / 0.75;

/// Web keyframes: 0% .25 → 45% 1 → 100% .25, ease-in-out both ways.
double nfcWavePulse(double controllerValue, int delayMs) {
  var p = (controllerValue * _periodMs - delayMs) % _periodMs / _periodMs;
  if (p < 0) p += 1;
  if (p < 0.45) {
    return 0.25 + 0.75 * Curves.easeInOut.transform(p / 0.45);
  }
  return 1 - 0.75 * Curves.easeInOut.transform((p - 0.45) / 0.55);
}

class NfcScanPainter extends CustomPainter {
  final UiColorScheme colors;
  final Animation<double> pulse;
  final bool reduceMotion;

  /// The document and the phone coming together, 0..1 (1 = in place).
  final double arrive;

  /// The field switching on once they meet, 0..1.
  final double fieldIn;

  /// The lean's strength, 0..1: off until the two have met.
  final double leanIn;

  NfcScanPainter({
    required this.colors,
    required this.pulse,
    required this.reduceMotion,
    this.arrive = 1,
    this.fieldIn = 1,
    this.leanIn = 1,
    Listenable? repaint,
  }) : super(repaint: repaint ?? pulse);

  Paint _fill(Color c) => Paint()..color = c;
  Paint _stroke(Color c, double w, {StrokeCap cap = StrokeCap.butt}) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = cap;

  void _rotated(Canvas canvas, Offset pivot, double deg, VoidCallback draw) {
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(deg * math.pi / 180);
    canvas.translate(-pivot.dx, -pivot.dy);
    draw();
    canvas.restore();
  }

  /// Flutter has no dash API — segments drawn by hand, round-capped so the
  /// texture matches the pill-shaped ghost bars.
  void _dashes(Canvas canvas, Paint paint, Offset start, double len, double on, double off) {
    var x = start.dx;
    final end = start.dx + len;
    while (x < end) {
      canvas.drawLine(Offset(x, start.dy), Offset(math.min(x + on, end), start.dy), paint);
      x += on + off;
    }
  }

  void _document(Canvas canvas) {
    _rotated(canvas, const Offset(212, 112), nfcScanDocumentTilt, () {
      final card =
          RRect.fromRectAndRadius(const Rect.fromLTWH(154, 30, 114, 164), const Radius.circular(12));
      canvas.drawRRect(card, _fill(colors.backgroundSecondary));
      canvas.drawRRect(card, _stroke(colors.border, 1.5));

      // Portrait, top-right — an outline glyph floating in its frame.
      final photo =
          RRect.fromRectAndRadius(const Rect.fromLTWH(224, 46, 32, 42), const Radius.circular(6));
      canvas.drawRRect(photo, _fill(colors.textDark.withValues(alpha: 0.10)));
      canvas.drawRRect(photo, _stroke(colors.border, 1.5));
      final person = _stroke(
        colors.textSecondary.withValues(alpha: 0.5),
        1.5,
        cap: StrokeCap.round,
      );
      canvas.drawCircle(const Offset(240, 61), 5.5, person);
      canvas.drawPath(
        Path()
          ..moveTo(231.5, 77.5)
          ..arcToPoint(const Offset(248.5, 77.5), radius: const Radius.circular(8.5)),
        person,
      );

      // The chip — centred on the card, below the fan's lowest reach.
      final chip = RRect.fromRectAndRadius(
        const Rect.fromLTWH(200.5, 133, 21, 16),
        const Radius.circular(3),
      );
      canvas.drawRRect(chip, _fill(colors.textDark.withValues(alpha: 0.10)));
      final chipStroke = _stroke(colors.textSecondary.withValues(alpha: 0.7), 1.5);
      canvas.drawRRect(chip, chipStroke);
      canvas.drawLine(const Offset(200.5, 138.3), const Offset(221.5, 138.3), chipStroke);
      canvas.drawLine(const Offset(200.5, 143.7), const Offset(221.5, 143.7), chipStroke);
      canvas.drawLine(const Offset(211, 138.3), const Offset(211, 143.7), chipStroke);

      // The MRZ, one line low on the card, in the border tone.
      _dashes(canvas, _stroke(colors.border, 2.5, cap: StrokeCap.round), const Offset(170, 178), 84, 6, 4);
    });
  }

  void _phone(Canvas canvas) {
    canvas.save();
    canvas.translate(12, 0);
    _rotated(canvas, const Offset(112, 126), nfcScanPhoneTilt, () {
      // One opaque body, so the card never ghosts through the glass. No side
      // buttons or caption bars since 2026-12-02: a plain phone.
      final body =
          RRect.fromRectAndRadius(const Rect.fromLTWH(60, 30, 104, 192), const Radius.circular(24));
      canvas.drawRRect(body, _fill(colors.background));
      canvas.drawRRect(body, _stroke(colors.textDark.withValues(alpha: 0.25), 1.75));

      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(99, 46, 26, 8), const Radius.circular(4)),
        _fill(colors.textDark.withValues(alpha: 0.20)),
      );
      // Home indicator — the strongest "this is the front" cue.
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(97, 205, 30, 3.5), const Radius.circular(1.75)),
        _fill(colors.textDark.withValues(alpha: 0.20)),
      );
    });
    canvas.restore();
  }

  void _field(Canvas canvas) {
    // No glow rings behind the arcs since 2026-12-02: the dot and three arcs.
    canvas.drawCircle(nfcScanCoupling, 4, _fill(colors.primary.withValues(alpha: fieldIn)));

    for (final (r, base, delay) in nfcScanWaves) {
      final opacity = base * fieldIn * (reduceMotion ? 1 : nfcWavePulse(pulse.value, delay));
      canvas.drawArc(
        Rect.fromCircle(center: nfcScanCoupling, radius: r),
        -_spreadDeg * math.pi / 180,
        2 * _spreadDeg * math.pi / 180,
        false,
        _stroke(colors.primary.withValues(alpha: opacity), 2.5, cap: StrokeCap.round),
      );
    }
  }

  /// Draws [draw] faded to [opacity] and shifted [dx] across.
  void _layer(Canvas canvas, Size size, double opacity, double dx, VoidCallback draw) {
    if (opacity <= 0) return;
    if (opacity < 1) {
      canvas.saveLayer(Offset.zero & const Size(320, 240), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    } else {
      canvas.save();
    }
    canvas.translate(dx, 0);
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 320);
    // The picture plays the action out (2026-12-02): the document comes in
    // from the right and the phone from the left to meet it, the field
    // switches on once they meet, and the phone leans in a little with each
    // pulse, as a phone held to a chip does.
    final travel = (1 - arrive) * nfcScanArriveTravel;
    final lean = reduceMotion ? 0.0 : nfcLean(pulse.value) * nfcScanLean * leanIn;
    _layer(canvas, size, arrive, travel, () => _document(canvas));
    _layer(canvas, size, arrive, -travel + lean, () => _phone(canvas));
    _field(canvas);
  }

  @override
  bool shouldRepaint(NfcScanPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.reduceMotion != reduceMotion ||
      oldDelegate.arrive != arrive ||
      oldDelegate.fieldIn != fieldIn ||
      oldDelegate.leanIn != leanIn;
}
