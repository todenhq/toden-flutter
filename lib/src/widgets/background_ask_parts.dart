import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../presence/presence_background_allow_steps.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';

// The pieces of the "allow all the time" screen. Mirrors the React Native SDK's
// screens/BackgroundAskParts.tsx; keep the two in lockstep.

class AskReason {
  const AskReason(this.icon, this.title, this.caption,
      {this.done = false, this.stage, this.glyph, this.trailing});

  final UiIconData icon;
  final String title;
  final String caption;

  /// Already done: a check in place of the icon (the chip intro's photo page).
  final bool done;

  /// When it happens, small above the title ("Today", "Then"): the success
  /// screen's address check, where the steps are a timeline (2026-12-02).
  final String? stage;

  /// A glyph that is not a [UiIconData] (the WhatsApp mark), drawn in the
  /// tile in place of [icon] (the contact code screen, 2026-12-13).
  final Widget? glyph;

  /// An action at the row's end (the code screen's Change). The row is then
  /// not one semantics node: its words are, and the action is reached on its
  /// own.
  final Widget? trailing;
}

/// An icon in two soft rings. The radar (the area around the address being
/// watched) by default; the chip intro (nfc_intro_view.dart) shows the NFC
/// phone.
class AskHero extends StatelessWidget {
  const AskHero({super.key, this.icon = UiIcons.radar, this.glyph});

  final UiIconData icon;

  /// A glyph that is not a [UiIconData] (the WhatsApp mark), in place of [icon].
  final Widget? glyph;

  @override
  Widget build(BuildContext context) => SheetHero(icon: icon, glyph: glyph);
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
    return SheetCard(
      children: [
        for (var i = 0; i < reasons.length; i++) ...[
          if (i > 0) const SheetHairline(),
          _row(context, reasons[i], i),
        ],
      ],
    );
  }

  /// A reason read aloud as one line: its place, stage, title and caption,
  /// and whether it is done.
  String _label(BuildContext context, AskReason r, int i) =>
      '${numbered ? '${i + 1}. ' : ''}'
      '${r.stage != null ? '${r.stage}, ' : ''}'
      '${r.title}. ${r.caption}'
      '${r.done ? ' ${context.verificationText('address.presence.reasonDone')}' : ''}';

  Widget _row(BuildContext context, AskReason r, int i) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.stage case final String stage) ...[
          Text(
            stage,
            style: text.bodySmall.copyWith(
              color: r.done ? UiColors.success : colors.textSecondary,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 1),
        ],
        Text(r.title, style: text.heading3.copyWith(color: colors.textDark)),
        const SizedBox(height: 2),
        Text(r.caption, style: text.bodySmall.copyWith(color: colors.textSecondary)),
      ],
    );
    final trailing = r.trailing;
    final row = Padding(
      padding: const EdgeInsets.all(UiSpacing.md),
      child: Row(
        children: [
          ExcludeSemantics(
            excluding: trailing != null,
            child: SheetTile(
              icon: r.done ? UiIcons.badgeCheck : r.icon,
              glyph: r.done ? null : r.glyph,
              success: r.done,
              badge: numbered ? SheetNumberBadge(number: i + 1) : null,
            ),
          ),
          const SizedBox(width: UiSpacing.md),
          Expanded(
            child: trailing == null
                ? words
                : Semantics(label: _label(context, r, i), excludeSemantics: true, child: words),
          ),
          if (trailing != null) ...[const SizedBox(width: UiSpacing.sm), trailing],
        ],
      ),
    );
    if (trailing != null) return row;
    return Semantics(label: _label(context, r, i), excludeSemantics: true, child: row);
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
