import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/contact_code_screen.dart' show OtpMotion;

/// Shakes its child sideways once, briefly, each time [signal] grows (a
/// check refused as the wrong code). A transform only, so nothing else moves;
/// under reduced motion it stays still. Not keyed with the field it wraps, so
/// it outlives the field's remount that empties it.
class OtpShake extends StatefulWidget {
  final int signal;
  final Widget child;

  const OtpShake({super.key, required this.signal, required this.child});

  @override
  State<OtpShake> createState() => _OtpShakeState();
}

class _OtpShakeState extends State<OtpShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(vsync: this);

  @override
  void didUpdateWidget(OtpShake old) {
    super.didUpdateWidget(old);
    if (widget.signal <= old.signal) return;
    final motion = _motion(context);
    if (motion.still) return;
    _run.duration = motion.shake;
    _run.forward(from: 0);
  }

  OtpMotion _motion(BuildContext context) =>
      OtpMotion(still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amplitude = _motion(context).shakeAmplitude;
    return AnimatedBuilder(
      animation: _run,
      builder: (context, child) {
        final t = _run.value;
        // Three swings that die away, the first reaching the amplitude.
        final dx = math.sin(t * math.pi * 6) * amplitude * math.sqrt(1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
