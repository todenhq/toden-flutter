import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/theme.dart';
import 'background_ask_parts.dart';
import 'icons/icons.dart';
import '../i18n/text_scope.dart';
import '../presence/background_ask_controller.dart';
import 'ui_button.dart';

/// The success screen's presence card, drawn as a LIVE PROCESS rather than a
/// notice: the check began the moment they submitted, so the dot pulses and
/// the first step is already done.
///
/// Drawn as the chip intro is (background_ask_parts.dart; user, 2026-12-02):
/// the live line in sentence case, a title and its sentence on the page, then
/// the three steps as one soft grouped card, each keeping a small label for
/// when it happens, the first already done.
///
/// Its copy is a lockstep mirror of the web and RN SDKs' PresenceExpectations,
/// and of the intro gate's steps — the promise made at the start of the
/// address flow and the card at the end are two frames of one story.
class PresenceExpectations extends StatelessWidget {
  const PresenceExpectations({super.key, this.background, this.finishLine, this.onTurnOn});

  /// The "allow all the time" answer: [BackgroundOutcome.off] swaps the header
  /// for the work still to do ([finishLine]) and a way to turn checks on;
  /// null keeps the usual wording.
  final BackgroundOutcome? background;
  final String? finishLine;
  final VoidCallback? onTurnOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    // Catalogue texts (a workflow may reword them); defaults in i18n/.
    final t = context.verificationText;
    final off = background == BackgroundOutcome.off;
    final body = off && finishLine != null
        ? finishLine!
        : background == BackgroundOutcome.on
            ? 'Automatic checks are on. Nothing else for you to do.'
            : t('address.presence.description');
    AskReason step(int n, UiIconData icon) => AskReason(
          icon,
          t('address.presence.step$n.title'),
          t('address.presence.step$n.caption'),
          stage: t('address.presence.step$n.stage'),
          // It has begun: the pin is saved.
          done: n == 1,
        );
    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _LiveDot(),
              const SizedBox(width: UiSpacing.sm),
              Flexible(
                child: Text(
                  t('address.presence.badge'),
                  style: text.bodySmall.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: UiSpacing.sm),
          Semantics(
            header: true,
            child: Text(
              off ? t('address.presence.off.title') : t('address.presence.title'),
              style: text.heading3.copyWith(color: colors.textDark),
            ),
          ),
          const SizedBox(height: 2),
          Text(body, style: text.bodyMedium.copyWith(color: colors.textSecondary)),
          if (off && onTurnOn != null) ...[
            const SizedBox(height: UiSpacing.md),
            UiButton(
              label: t('address.background.allow'),
              variant: UiButtonVariant.outline,
              onPressed: onTurnOn,
            ),
          ],
          const SizedBox(height: UiSpacing.md),
          AskReasons(
            reasons: [
              step(1, UiIcons.mapPinCheck),
              step(2, UiIcons.radar),
              step(3, UiIcons.bellRing),
            ],
          ),
        ],
      ),
    );
  }
}

/// The pulsing dot that says the check is running right now, not scheduled.
class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return SizedBox(
      width: 8,
      height: 8,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!still)
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .scaleXY(begin: 1, end: 2.2, duration: 1200.ms)
              .fadeOut(duration: 1200.ms),
          Container(
            width: 8,
            height: 8,
            decoration:
                BoxDecoration(color: colors.primary, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}
