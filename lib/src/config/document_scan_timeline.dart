import 'dart:math' as math;

// ─── The document intro's picture, frame by frame ─────────────────────────────
//
// The document the person chose, in the camera's frame marks
// (widgets/document_scan_preview.dart). It is read as the camera reads it now
// (redesign 2026-12-02): the hold line runs round the document, then a light
// green cover and a tick say it worked. The band of light is still worked out
// here (the web SDK draws it) but the mobile picture no longer shows it. A document with two
// sides then turns over, catching the light as it turns, its back is read the
// same way, and it turns back to start again. A passport page, or any
// one-sided document, is read again after a rest. It comes in once.
//
// Pure: everything the picture shows at a moment, from the seconds since it
// started. The numbers are the web SDK's DocumentScanPreview's.

/// How the loop runs, in seconds.
const double kScanSeconds = 1.6;
const double kScanPass = 0.8;
const double kScanRest = 0.25;
const double kScanFlip = 0.75;

/// One side: read it, the tick, a beat, turn it over.
const double kScanSide = kScanSeconds + kScanPass + kScanRest + kScanFlip;

/// How long it takes to come in, once.
const double kScanComingIn = 0.5;

/// How long the band of light, and the hold line, fade in at a read's start.
const double kScanBandFade = 0.18;

double _ease(double t) =>
    t <= 0 ? 0 : (t >= 1 ? 1 : (1 - math.cos(math.pi * t)) / 2);

class DocumentScanFrame {
  const DocumentScanFrame({
    required this.opacity,
    required this.scale,
    required this.band,
    required this.bandOpacity,
    required this.passed,
    required this.turn,
    required this.lift,
    this.trace = 0,
    this.traceOpacity = 0,
  });

  /// Coming in.
  final double opacity;
  final double scale;

  /// Where the band of light's bright edge is, 0 (top) to 1 (bottom).
  final double band;
  final double bandOpacity;

  /// The cover and the tick are up.
  final bool passed;

  /// How far it has turned, in half turns: 0 the front, 1 the back, 2 the
  /// front again.
  final double turn;

  /// How far it rises as it turns, 0 to 1, at its most when edge on. The
  /// light it catches follows it.
  final double lift;

  /// The hold line round the document, as the camera draws it before the
  /// photo (2026-12-02): how far round it is (0 to 1), and how much shows.
  /// Round as the side is read, held closed while the tick is up, then gone
  /// until the next read.
  final double trace;
  final double traceOpacity;
}

/// The picture [seconds] after it started.
DocumentScanFrame documentScanFrameAt(double seconds,
    {required bool twoSided}) {
  // Coming in, once.
  final arriving = math.min(1.0, seconds / kScanComingIn);
  final clock = math.max(0.0, seconds - kScanComingIn);
  final double t;
  var turn = 0.0;
  var lift = 0.0;
  if (!twoSided) {
    t = clock % (kScanSeconds + kScanPass + kScanRest * 3);
  } else {
    final at = clock % (kScanSide * 2);
    final onBack = at >= kScanSide;
    t = at - (onBack ? kScanSide : 0);
    // Then it turns over, catching the light as it goes.
    final turning =
        _ease((t - kScanSeconds - kScanPass - kScanRest) / kScanFlip);
    turn = (onBack ? 1 : 0) + turning;
    lift = math.sin(math.pi * turning);
  }
  final reading = t >= 0 && t < kScanSeconds;
  return DocumentScanFrame(
    opacity: arriving,
    scale: 0.94 + 0.06 * _ease(arriving),
    band: _ease(t / kScanSeconds),
    bandOpacity: reading
        ? math.min(1.0, math.min(t / kScanBandFade, (kScanSeconds - t) / kScanBandFade))
        : 0,
    passed: t >= kScanSeconds && t < kScanSeconds + kScanPass,
    turn: turn,
    lift: lift,
    // Round the document as it is read, then held closed while the tick is up.
    // Eased in and out as the RN line is (a cubic), worked out each frame.
    trace: reading
        ? _easeCubic(t / kScanSeconds)
        : (t >= 0 && t < kScanSeconds + kScanPass ? 1 : 0),
    traceOpacity: reading
        ? math.min(1.0, t / kScanBandFade)
        : (t >= 0 && t < kScanSeconds + kScanPass ? 1 : 0),
  );
}

double _easeCubic(double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
}
