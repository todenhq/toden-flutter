import 'package:flutter/material.dart';
import 'captured_tick.dart';

// ─── Check badge ──────────────────────────────────────────────────────────────
//
// THE success mark for the whole SDK: the circle shown when a verification is
// submitted, and on any intermediate step that completes successfully.
//
// Shared rather than re-invented per screen. A flow that ends on this badge but
// uses a different mark mid-way makes the two moments look unrelated — the user
// should recognise the same "that worked" signal wherever it appears.
//
// It is the steps' solid tick (CapturedTickBadge: a solid success circle, a
// white tick) at 88, popping in on the same spring, so a passed check's tick
// runs straight into the finished screen (user, 2026-12-11). With reduced
// motion it fades in instead. The entrance lives here, not at each call site.

class CheckBadge extends StatefulWidget {
  /// Diameter. The submission screen uses the 88 default; smaller steps can
  /// scale it down without redrawing anything.
  final double size;

  /// Play the entrance. Off when a parent already animates this in, so the two
  /// don't fight.
  final bool animate;

  const CheckBadge({super.key, this.size = 88, this.animate = true});

  @override
  State<CheckBadge> createState() => _CheckBadgeState();
}

class _CheckBadgeState extends State<CheckBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown =
      AnimationController(vsync: this, value: widget.animate ? 0 : 1);

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        popCapturedTick(_shown,
            still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
      });
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedBuilder(
      animation: _shown,
      builder: (context, _) => CapturedTickBadge(
          shown: _shown.value, still: still, size: widget.size),
    );
  }
}
