import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../config/theme.dart';
import '../../widgets/background_ask_parts.dart';
import '../../widgets/ui_button.dart';
import 'address_intro_disclosures.dart';
import '../../widgets/icons/icons.dart';
import '../../i18n/text_scope.dart';
import '../../i18n/translate.dart' show TextFn;

// ─── The presence primer ─────────────────────────────────────────────────────
//
// Shown ONCE, on the address flow's first step, when the workflow verifies
// presence. It replaces that step's body until acknowledged — but the step's
// mount work still runs behind it, so the GPS is warm by the time "Continue" is
// tapped and the pin lands with no hesitation.
//
// Laid out as the chip intro is (nfc_intro_view.dart; user, 2026-12-02): the
// hero (the address-check mark) in its soft rings, a title, the three steps
// as one grouped card wearing their numbers, then the disclosures and the
// button, coming in one after another. The eyebrow pill and the stage labels
// above each step are gone; the hero and the order say it. Mirrors the web
// and RN SDKs' AddressIntroGate — keep the copy in lockstep.

// The second milestone's caption depends on which tier the org runs. With
// background geofencing on, the "allow all the time" prompt is coming, and it
// is said ONCE, up front, beside the education. All catalogue texts.

class AddressIntroGate extends StatelessWidget {
  final VoidCallback onAcknowledge;

  /// The workflow opts into OS geofencing: the copy names the always prompt.
  final bool background;

  const AddressIntroGate({
    super.key,
    required this.onAcknowledge,
    this.background = false,
  });

  List<AskReason> _steps(TextFn t) => [
        AskReason(UiIcons.mapPinHouse, t('address.intro.step1.title'),
            t('address.intro.step1.caption')),
        AskReason(
          UiIcons.radar,
          t('address.intro.step2.title'),
          t(background
              ? 'address.intro.step2.caption.background'
              : 'address.intro.step2.caption'),
        ),
        AskReason(UiIcons.bellRing, t('address.intro.step3.title'),
            t('address.intro.step3.caption')),
      ];

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // Each part fades and lifts in after the one before (the chip intro's
    // entrance); all at rest when the platform asks for less motion.
    Widget stagger(Widget child, int delayMs) => still
        ? child
        : child
            .animate(delay: delayMs.ms)
            .fadeIn(duration: 300.ms)
            .moveY(begin: 8, end: 0, duration: 300.ms, curve: Curves.easeOut);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: UiSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: UiSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: stagger(const AskHero(icon: UiIcons.mapPinCheck), 0),
          ),
          const SizedBox(height: UiSpacing.md),
          stagger(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                    header: true,
                    child:
                        Text(t('address.intro.title'), style: text.heading2)),
                const SizedBox(height: UiSpacing.xs),
                Text(
                  t('address.intro.description'),
                  style: text.bodyMedium.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
            120,
          ),
          const SizedBox(height: UiSpacing.lg),
          stagger(AskReasons(reasons: _steps(t), numbered: true), 240),
          const SizedBox(height: UiSpacing.lg),
          stagger(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AddressIntroDisclosures(background: background),
                const SizedBox(height: UiSpacing.lg),
                UiButton(
                    label: t('address.intro.start'), onPressed: onAcknowledge),
              ],
            ),
            360,
          ),
        ],
      ),
    );
  }
}
