import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../config/contact_code_screen.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';

// ─── Contact verification: the verified beat ────────────────────────────────
//
// In place of the code screen once the code checks (2026-12-13): a success
// circle whose check draws itself (the stroke runs along its path while the
// circle settles from 0.9 to 1), with "Number confirmed" / "Email confirmed"
// beneath, said once to a screen reader. The screen moves on after
// kVerifiedBeat. Under reduced motion the final check shows at once.

class ContactVerifiedBeat extends StatefulWidget {
  final bool isPhone;
  const ContactVerifiedBeat({super.key, required this.isPhone});

  @override
  State<ContactVerifiedBeat> createState() => _ContactVerifiedBeatState();
}

class _ContactVerifiedBeatState extends State<ContactVerifiedBeat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drawn = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final motion =
        OtpMotion(still: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (motion.still) {
      _drawn.value = 1;
    } else {
      _drawn.duration = motion.checkDraw;
      _drawn.forward();
    }
    final line = context.verificationText(verifiedLineKey(isPhone: widget.isPhone));
    final view = View.of(context);
    final direction = Directionality.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) SemanticsService.sendAnnouncement(view, line, direction);
    });
  }

  @override
  void dispose() {
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = context.verificationText(verifiedLineKey(isPhone: widget.isPhone));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: UiSpacing.xl),
      child: Column(
        key: const Key('contact-verified-beat'),
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _drawn,
              builder: (context, _) {
                final t = Curves.easeOut.transform(_drawn.value);
                return Transform.scale(
                  scale: 0.9 + 0.1 * t,
                  child: CustomPaint(
                    size: const Size.square(72),
                    painter: DrawnCheckPainter(progress: t),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: UiSpacing.md),
          Text(line,
              textAlign: TextAlign.center,
              style: context.myazaText.heading3
                  .copyWith(color: context.myazaColors.textDark)),
        ],
      ),
    );
  }
}

/// A solid success circle and a white check drawn up to [progress] (0 to 1)
/// of its length.
class DrawnCheckPainter extends CustomPainter {
  final double progress;
  const DrawnCheckPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final centre = size.center(Offset.zero);
    canvas.drawCircle(centre, r, Paint()..color = UiColors.success);
    final s = size.shortestSide;
    final check = Path()
      ..moveTo(s * 0.29, s * 0.52)
      ..lineTo(s * 0.44, s * 0.66)
      ..lineTo(s * 0.72, s * 0.37);
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metrics = check.computeMetrics().toList();
    final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
    var left = total * progress.clamp(0.0, 1.0);
    for (final PathMetric m in metrics) {
      if (left <= 0) break;
      canvas.drawPath(m.extractPath(0, left.clamp(0.0, m.length)), stroke);
      left -= m.length;
    }
  }

  @override
  bool shouldRepaint(DrawnCheckPainter old) => old.progress != progress;
}
