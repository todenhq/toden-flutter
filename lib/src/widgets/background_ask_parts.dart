import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../presence/presence_background_allow_steps.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';

// The pieces of the "allow all the time" screen. Mirrors the React Native SDK's
// screens/BackgroundAskParts.tsx; keep the two in lockstep.

class AskReason {
  const AskReason(this.icon, this.title, this.caption, {this.done = false, this.stage});

  final UiIconData icon;
  final String title;
  final String caption;

  /// Already done: a check in place of the icon (the chip intro's photo page).
  final bool done;

  /// When it happens, small above the title ("Today", "Then"): the success
  /// screen's address check, where the steps are a timeline (2026-12-02).
  final String? stage;
}

/// An icon in two soft rings. The radar (the area around the address being
/// watched) by default; the chip intro (nfc_intro_view.dart) shows the NFC
/// phone.
class AskHero extends StatelessWidget {
  const AskHero({super.key, this.icon = UiIcons.radar});

  final UiIconData icon;

  @override
  Widget build(BuildContext context) => SheetHero(icon: icon);
}

/// The reasons as one grouped card, so they read as a single answer.
class AskReasons extends StatelessWidget {
  const AskReasons({super.key, required this.reasons, this.numbered = false});

  final List<AskReason> reasons;

  /// Wear each row's place on its tile: the order is the point (the address
  /// intro's three steps; user, 2026-12-02).
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return SheetCard(
      children: [
        for (var i = 0; i < reasons.length; i++) ...[
          if (i > 0) const SheetHairline(),
          Semantics(
            label: '${numbered ? '${i + 1}. ' : ''}'
                '${reasons[i].stage != null ? '${reasons[i].stage}, ' : ''}'
                '${reasons[i].title}. ${reasons[i].caption}'
                '${reasons[i].done ? ' ${context.verificationText('address.presence.reasonDone')}' : ''}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.all(UiSpacing.md),
              child: Row(
                children: [
                  SheetTile(
                    icon: reasons[i].done ? UiIcons.badgeCheck : reasons[i].icon,
                    success: reasons[i].done,
                    badge: numbered ? SheetNumberBadge(number: i + 1) : null,
                  ),
                  const SizedBox(width: UiSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (reasons[i].stage case final String stage) ...[
                          Text(
                            stage,
                            style: text.bodySmall.copyWith(
                              color: reasons[i].done ? UiColors.success : colors.textSecondary,
                              fontSize: 12,
                              height: 16 / 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 1),
                        ],
                        Text(
                          reasons[i].title,
                          style: text.heading3.copyWith(color: colors.textDark),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          reasons[i].caption,
                          style: text.bodySmall.copyWith(color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// What the phone will ask next and the words to tap. The prompt is roughly a
/// one-time chance, so this is an instruction, not a footnote. It shares the
/// reasons' row shape and draws no options: anything resembling a control here
/// reads as a choice to make on this screen.
class AskNextStep extends StatelessWidget {
  const AskNextStep({super.key, required this.steps});

  final AllowSteps steps;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Semantics(
      label: '${steps.lead} ${steps.tap}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(UiSpacing.md),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: SheetTint.note),
          borderRadius: BorderRadius.circular(UiRadius.lg),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: SheetTint.innerRing),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: UiIcon(UiIcons.smartphone, size: 20, color: colors.primary),
            ),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(steps.lead, style: text.bodySmall.copyWith(color: colors.textSecondary)),
                  const SizedBox(height: 2),
                  Text(steps.tap, style: text.heading3.copyWith(color: colors.textDark)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
