import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/repeat_refusal.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'presence_milestone_track.dart';
import 'presence_milestones.dart';
import 'ui_button.dart';

/// The workflow refused this run as a repeat (config/repeat_refusal.dart).
///
/// Drawn as one of the flow's finished screens, not an error: the result
/// screen's 88px badge, heading and staggered entrance (0 / 200 / 320 / 600
/// ms), with Close anchored at the bottom. Already verified is a success.
/// Still being checked is neutral, in the org's own primary colour, and shows
/// where the earlier verification is (received, being checked now, then the
/// result) so the person can see there is nothing to redo. The title says the
/// outcome in words, so colour is never the only signal. Mirrors the RN SDK's
/// components/flow/SessionRepeatRefused.tsx; keep the two in lockstep.
class RepeatRefusalScreen extends StatelessWidget {
  final RepeatRefusal refusal;
  final VoidCallback onClose;

  const RepeatRefusalScreen({super.key, required this.refusal, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final verified = refusal.isVerified;
    final fg = verified ? UiColors.success : colors.primary;
    final icons = [UiIcons.check, UiIcons.search, UiIcons.bellRing];

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: UiSpacing.xl),
            Center(
              child: ExcludeSemantics(
                child: verified
                    ? Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.successBg,
                          border: Border.all(color: fg.withValues(alpha: 0.3), width: 2),
                        ),
                        child: UiIcon(UiIcons.check, size: 44, color: fg),
                      )
                    : _CheckingBadge(color: fg),
              ).animate().scale(
                    begin: const Offset(0.4, 0.4),
                    end: const Offset(1.0, 1.0),
                    duration: 450.ms,
                    curve: Curves.easeOutBack,
                  ).fadeIn(duration: 200.ms),
            ),
            const SizedBox(height: UiSpacing.lg),
            Semantics(
              header: true,
              child: Text(repeatRefusalTitle(refusal, t: t),
                  style: text.heading1.copyWith(height: 1.2), textAlign: TextAlign.center),
            ).animate(delay: 200.ms).fadeIn(duration: 350.ms).moveY(begin: 8, end: 0, duration: 350.ms),
            const SizedBox(height: UiSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                repeatRefusalScreenText(refusal, t: t),
                style: text.bodyMedium.copyWith(color: colors.textSecondary, height: 1.45),
                textAlign: TextAlign.center,
              ),
            ).animate(delay: 320.ms).fadeIn(duration: 350.ms),
            if (!verified)
              Container(
                margin: const EdgeInsets.only(top: UiSpacing.lg),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.04),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.15)),
                  borderRadius: BorderRadius.circular(UiRadius.md),
                ),
                child: PresenceMilestoneTrack(
                  medallion: 32,
                  milestones: [
                    for (var i = 0; i < kPendingTrackKeys.length; i++)
                      PresenceMilestone(
                        icon: icons[i],
                        stage: t(kPendingTrackKeys[i].stage),
                        title: t(kPendingTrackKeys[i].title),
                        caption: t(kPendingTrackKeys[i].caption),
                        active: i == 1,
                      ),
                  ],
                ),
              ).animate(delay: 440.ms).fadeIn(duration: 350.ms).moveY(begin: 8, end: 0, duration: 350.ms),
            const SizedBox(height: UiSpacing.lg),
          ],
        ),
        UiButton(label: t('common.close'), onPressed: onClose)
            .animate(delay: 600.ms)
            .fadeIn(duration: 300.ms)
            .moveY(begin: 8, end: 0, duration: 300.ms),
      ],
    );
  }
}

/// The still-being-checked badge: the identity card being looked at, with a
/// progress arc turning slowly around the ring (one turn every 1.6 s, linear),
/// so the screen reads as work in progress. Still with reduced motion.
class _CheckingBadge extends StatefulWidget {
  final Color color;
  const _CheckingBadge({required this.color});

  @override
  State<_CheckingBadge> createState() => _CheckingBadgeState();
}

class _CheckingBadgeState extends State<_CheckingBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _turn =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.withValues(alpha: 0.08),
              border: Border.all(color: c.withValues(alpha: 0.15), width: 2),
            ),
            child: Center(child: UiIcon(UiIcons.idCard, size: 40, color: c)),
          ),
          Positioned.fill(
            child: RotationTransition(
              turns: _turn,
              child: CustomPaint(painter: _ArcPainter(c)),
            ),
          ),
        ],
      ),
    );
  }
}

/// A quarter-and-a-bit arc on the badge's 2px ring.
class _ArcPainter extends CustomPainter {
  final Color color;
  _ArcPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final rect = Offset.zero & size;
    canvas.drawArc(rect.deflate(1), -1.5708, 1.5708 * 1.1, false, paint);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}
