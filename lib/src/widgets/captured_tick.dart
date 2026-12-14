import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/semantics.dart';

import '../config/theme.dart';

/// How long the tick stays before the flow moves on: long enough to register,
/// short enough not to wait on.
const Duration kCapturedTickDuration = Duration(milliseconds: 600);

/// A step taken: a soft wash of the success colour over the window and a
/// ticked circle that pops in (user, 2026-12-02). The liveness step's
/// passed-challenge tick, drawn in the document's frame for a side taken, and
/// in the face window for a selfie taken, so both cameras say "got it" the
/// same way. With reduced motion it fades in instead of popping.
///
/// Fill the window it marks: place it in a [Positioned] (or a sized box) the
/// size of the frame and pass the frame's corner as [borderRadius]. Nothing
/// is drawn while [visible] is false. When it turns visible, [announcement]
/// (for example "Front captured") is read out by a screen reader.
/// Mirrors the React Native SDK's components/viewfinder/CapturedTick.tsx.
class CapturedTick extends StatefulWidget {
  const CapturedTick({
    super.key,
    required this.visible,
    this.announcement,
    this.borderRadius = BorderRadius.zero,
    this.circleSize = 72,
  });

  final bool visible;
  final String? announcement;
  final BorderRadius borderRadius;

  /// The ticked circle's diameter; the tick inside is half of it.
  final double circleSize;

  @override
  State<CapturedTick> createState() => _CapturedTickState();
}

class _CapturedTickState extends State<CapturedTick> with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    if (widget.visible) WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  @override
  void didUpdateWidget(covariant CapturedTick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) _show();
    if (!widget.visible && oldWidget.visible) _shown.value = 0;
  }

  void _show() {
    if (!mounted) return;
    popCapturedTick(_shown, still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final words = widget.announcement;
    if (words != null && words.isNotEmpty) {
      SemanticsService.sendAnnouncement(View.of(context), words, Directionality.of(context));
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: AnimatedBuilder(
          animation: _shown,
          builder: (context, _) {
            final opacity = _shown.value.clamp(0.0, 1.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: UiColors.success.withValues(alpha: 0.2 * opacity)),
                Center(
                  child: CapturedTickBadge(
                    shown: _shown.value,
                    still: still,
                    size: widget.circleSize,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Runs the tick's entrance on [shown], from 0 to 1: a spring that settles
/// just past its mark (the RN tick's damping 14, stiffness 220, mass 0.8), or
/// with reduced motion ([still]) a short fade.
void popCapturedTick(AnimationController shown, {required bool still}) {
  shown.value = 0;
  if (still) {
    shown.animateTo(1, duration: const Duration(milliseconds: 120), curve: Curves.easeOutQuad);
  } else {
    shown.animateWith(SpringSimulation(
      const SpringDescription(mass: 0.8, stiffness: 220, damping: 14),
      0,
      1,
      0,
    ));
  }
}

/// The ticked circle on its own: a solid success circle with a white tick,
/// at [shown] of its entrance ([popCapturedTick]), scaling up from 0.6 as it
/// fades in, or only fading when [still]. The frame's tick above and a passed
/// check's tick (check_passed_mark.dart) both draw this one, so "done" looks
/// the same everywhere.
class CapturedTickBadge extends StatelessWidget {
  const CapturedTickBadge({super.key, required this.shown, required this.still, this.size = 72});

  final double shown;
  final bool still;

  /// The circle's diameter; the tick inside is half of it.
  final double size;

  @override
  Widget build(BuildContext context) {
    final opacity = shown.clamp(0.0, 1.0);
    final scale = still ? 1.0 : 0.6 + 0.4 * shown;
    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Container(
          key: const Key('captured-tick-circle'),
          width: size,
          height: size,
          decoration: const BoxDecoration(color: UiColors.success, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: CustomPaint(size: Size.square(size / 2), painter: const _TickPainter()),
        ),
      ),
    );
  }
}

/// The tick itself: M5 13 l4 4 L19 7 on a 24 grid, white, 3 wide, rounded.
class _TickPainter extends CustomPainter {
  const _TickPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final path = Path()
      ..moveTo(5 * k, 13 * k)
      ..lineTo(9 * k, 17 * k)
      ..lineTo(19 * k, 7 * k);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TickPainter oldDelegate) => false;
}
