import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'icons/icons.dart';

// ---------------------------------------------------------------------------
// The pieces every bottom sheet is drawn from, in the chip intro's language
// (nfc_intro_view.dart, background_ask_parts.dart; user, 2026-12-02): an icon
// in two soft rings over a left-aligned title, one soft grouped card with a
// round tinted tile leading each row and a hairline between rows, and a
// tinted note for the one thing to know. Mirrors the React Native SDK's
// components/SheetParts.tsx; keep the two in lockstep.
// ---------------------------------------------------------------------------

/// The tints the chip intro's language is drawn with, as alphas over the
/// brand colour: the outer ring (RN `14`), the inner ring and a note's tile
/// (`2E`), a row's tile (`24`) and a note's card (`1A`).
abstract final class SheetTint {
  static const double outerRing = 0x14 / 255;
  static const double innerRing = 0x2E / 255;
  static const double tile = 0x24 / 255;
  static const double note = 0x1A / 255;
}

/// A sheet body's padding: the same on every sheet.
const EdgeInsets kSheetBodyPadding =
    EdgeInsets.fromLTRB(UiSpacing.lg, UiSpacing.xs, UiSpacing.lg, UiSpacing.lg);

/// The tones a hero can take.
enum SheetTone { primary, error }

/// An icon in two soft rings: the opening of an explaining sheet.
class SheetHero extends StatelessWidget {
  const SheetHero({super.key, required this.icon, this.tone = SheetTone.primary});

  final UiIconData icon;
  final SheetTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final tint = tone == SheetTone.error ? UiColors.error : colors.primary;
    return Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.outerRing), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.innerRing), shape: BoxShape.circle),
        alignment: Alignment.center,
        child: UiIcon(icon, size: 26, color: tint),
      ),
    );
  }
}

/// A sheet's opening: the hero, then its title and one line of why,
/// left-aligned.
class SheetIntro extends StatelessWidget {
  const SheetIntro({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.tone = SheetTone.primary,
  });

  final UiIconData icon;
  final String title;
  final String? description;
  final SheetTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHero(icon: icon, tone: tone),
        const SizedBox(height: UiSpacing.md),
        Semantics(header: true, child: Text(title, style: text.heading2.copyWith(color: colors.textDark))),
        if (description case final String line when line.isNotEmpty) ...[
          const SizedBox(height: UiSpacing.xs),
          Text(line, style: text.bodyMedium.copyWith(color: colors.textSecondary)),
        ],
      ],
    );
  }
}

/// The soft grouped card the rows sit in: the soft surface, no border, the
/// workflow's own corner.
class SheetCard extends StatelessWidget {
  const SheetCard({super.key, required this.children, this.semanticsLabel});

  final List<Widget> children;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(UiRadius.lg),
      child: ColoredBox(
        color: context.myazaColors.surfaceSoft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    final label = semanticsLabel;
    return label == null ? card : Semantics(container: true, label: label, child: card);
  }
}

/// The hairline between a soft card's rows.
class SheetHairline extends StatelessWidget {
  const SheetHairline({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 0.5, thickness: 0.5, color: context.myazaColors.border);
}

/// The round tinted tile leading a row.
class SheetTile extends StatelessWidget {
  const SheetTile({super.key, required this.icon, this.success = false, this.badge});

  final UiIconData icon;

  /// Green rather than the brand colour: a thing already done.
  final bool success;

  /// A small mark over the tile's corner (a step's number).
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final tint = success ? UiColors.success : colors.primary;
    final tile = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.tile), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: UiIcon(icon, size: 20, color: tint),
    );
    final mark = badge;
    if (mark == null) return tile;
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [tile, PositionedDirectional(end: -5, top: -5, child: mark)],
      ),
    );
  }
}

/// A number worn on a tile's corner: a row's place when the order is the
/// point (the address intro's three steps; user, 2026-12-02).
class SheetNumberBadge extends StatelessWidget {
  const SheetNumberBadge({super.key, required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return ExcludeSemantics(
      child: Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: colors.surfaceSoft, width: 2),
        ),
        child: Text(
          '$number',
          style: context.myazaText.bodySmall.copyWith(
            color: colors.onPrimary,
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// A radio at a row's end.
class SheetRadio extends StatelessWidget {
  const SheetRadio({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? colors.primary : colors.gray400, width: 2),
      ),
      child: on
          ? Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
            )
          : null,
    );
  }
}

/// One row of a [SheetCard]: a leading tile (or any leading widget), a title
/// and a caption, and an optional end (a radio, a check). Tappable when it
/// has an [onTap]; the chosen row is lightly tinted.
class SheetRow extends StatelessWidget {
  const SheetRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.caption,
    required this.first,
    this.selected = false,
    this.trailing,
    this.onTap,
    this.radio = false,
    this.semanticsLabel,
    this.child,
  });

  final UiIconData? icon;

  /// Instead of the icon tile: a flag, a photo.
  final Widget? leading;
  final String title;
  final String? caption;

  /// The card's top row: no rule above it.
  final bool first;
  final bool selected;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Announced as one choice of several rather than a button.
  final bool radio;
  final String? semanticsLabel;

  /// Anything under the caption (a list of documents).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final lead = leading ?? (icon != null ? SheetTile(icon: icon!) : null);
    final under = child;
    final body = Padding(
      padding: const EdgeInsets.all(UiSpacing.md),
      child: Row(
        crossAxisAlignment: under != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          if (lead != null) ...[lead, const SizedBox(width: UiSpacing.md)],
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: under != null ? 2 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: text.heading3.copyWith(color: colors.textDark)),
                  if (caption case final String line when line.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(line, style: text.bodySmall.copyWith(color: colors.textSecondary)),
                  ],
                  if (under != null) under,
                ],
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: UiSpacing.md), trailing!],
        ],
      ),
    );
    final label = semanticsLabel ?? [title, caption].whereType<String>().where((s) => s.isNotEmpty).join(', ');
    final tint = colors.primary.withValues(alpha: SheetTint.outerRing);
    final row = onTap == null
        ? Semantics(label: label, excludeSemantics: true, child: body)
        : Semantics(
            label: label,
            button: !radio,
            inMutuallyExclusiveGroup: radio ? true : null,
            checked: radio ? selected : null,
            excludeSemantics: true,
            child: Material(
              color: selected ? tint : Colors.transparent,
              child: InkWell(
                onTap: onTap,
                highlightColor: tint,
                splashColor: Colors.transparent,
                child: body,
              ),
            ),
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (!first) const SheetHairline(), row],
    );
  }
}

/// The one thing to know, in a tinted card: a round tile and a line.
class SheetNote extends StatelessWidget {
  const SheetNote({super.key, required this.icon, required this.text, this.warning = false});

  final UiIconData icon;
  final String text;

  /// Amber rather than the brand colour.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final tint = warning ? UiColors.warning : colors.primary;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(UiSpacing.md),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: SheetTint.note),
          borderRadius: BorderRadius.circular(UiRadius.lg),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: tint.withValues(alpha: SheetTint.innerRing), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: UiIcon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Text(text, style: context.myazaText.bodyMedium.copyWith(color: colors.textDark)),
            ),
          ],
        ),
      ),
    );
  }
}
