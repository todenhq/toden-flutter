import 'package:flutter/material.dart';

import '../widgets/captured_tick.dart';

/// The soft shadow and coloured glow OUTSIDE the window. A box shadow would
/// also fall inside it and dim the face, so this paints with the window
/// itself clipped out.
class LivenessWindowGlow extends CustomPainter {
  const LivenessWindowGlow({required this.color});

  /// The frame's own colour: the brand while all is well, red on a warning.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final window = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.shortestSide / 2),
    );
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(80))
        ..addRRect(window),
    );
    canvas.drawRRect(
      window,
      Paint()
        ..color = const Color(0x52000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawRRect(
      window.inflate(2),
      Paint()
        ..color = color.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LivenessWindowGlow old) => old.color != color;
}

// ─── The hold after the photo ────────────────────────────────────────────────
//
// The shutter's flash, then the tick a document side shows (captured_tick.dart),
// then a breath before the review (user, 2026-12-02). The tick replaced a pass
// of light down the window, which looked as if the phone were examining the
// picture; the hold is about as long as that scan was, so the step takes no
// longer.

/// The shutter's flash before the tick lands.
const int _kShutterMs = 150;

/// How long the frame is held after the photo, full screen: the shutter, the
/// tick, then a breath before the review.
final int kLivenessScanHoldMs =
    _kShutterMs + kCapturedTickDuration.inMilliseconds + 100;

// ─── The line, breathing ─────────────────────────────────────────────────────

/// The line's faintest point in a breath, and the length of each half.
const double kLivenessBreathLow = 0.45;
const Duration kLivenessBreathHalf = Duration(milliseconds: 900);

/// The line round the window breathes while no face is found yet, as the
/// document camera's corner marks do while it looks (user, 2026-12-02): a
/// still, dark picture still reads as a camera that is looking. It holds full
/// strength on a warning, once a face is found, and for anyone who asked for
/// less motion. Mirrors the React Native SDK's LivenessWindow breath.
class LivenessLineBreath extends StatefulWidget {
  const LivenessLineBreath({
    super.key,
    required this.searching,
    required this.warning,
    required this.child,
  });

  /// No face in the window yet.
  final bool searching;

  /// Something is in the way: the red bed must be read, not pulse.
  final bool warning;
  final Widget child;

  @override
  State<LivenessLineBreath> createState() => _LivenessLineBreathState();
}

class _LivenessLineBreathState extends State<LivenessLineBreath>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath =
      AnimationController(vsync: this, value: 1, lowerBound: kLivenessBreathLow);

  bool _breathes(BuildContext context) =>
      widget.searching &&
      !widget.warning &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _sync() {
    if (_breathes(context)) {
      if (_breath.isAnimating) return;
      _breathe();
    } else {
      _breath.stop();
      _breath.animateTo(1, duration: const Duration(milliseconds: 150));
    }
  }

  Future<void> _breathe() async {
    while (mounted && _breathes(context)) {
      try {
        await _breath
            .animateTo(kLivenessBreathLow, duration: kLivenessBreathHalf, curve: Curves.easeInOut)
            .orCancel;
        await _breath.animateTo(1, duration: kLivenessBreathHalf, curve: Curves.easeInOut).orCancel;
      } on TickerCanceled {
        return;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant LivenessLineBreath oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searching != widget.searching || oldWidget.warning != widget.warning) _sync();
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _breath, child: widget.child);
}
