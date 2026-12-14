import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../config/theme.dart';
import 'icons/icons.dart';
import 'sheet_bar.dart' show UiSheetTitleMarker;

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

/// A sheet body's side padding: the same on every sheet.
const double kSheetBodyInset = UiSpacing.lg;

/// A sheet body's padding: the same on every sheet.
const EdgeInsets kSheetBodyPadding =
    EdgeInsets.fromLTRB(kSheetBodyInset, UiSpacing.xs, kSheetBodyInset, UiSpacing.lg);

// ---------------------------------------------------------------------------
// The grouped card inside a bottom sheet runs to the sheet's edges (user,
// 2026-12-11). The sheet body pads its sides, and the card inset by that
// padding with each row padding itself again left the list narrow. Inside a
// sheet the card now reaches out past the body's padding to the sheet's left
// and right edges, with square sides, and each row pads by the body's own
// padding, so a row's leading tile lines up with the sheet's title. Outside a
// sheet (a card on a screen) the card is as it was. Mirrors the React Native
// SDK's components/sheetBleed.ts and SheetParts.tsx (SheetBody, SheetInset).
// ---------------------------------------------------------------------------

/// Tells the grouped cards below that they sit in a sheet body padded by
/// [inset] at the sides. [SheetBodyPadding] provides it; a body that pads
/// itself (a scroll view's padding) is wrapped in one directly.
class SheetBodyInset extends InheritedWidget {
  const SheetBodyInset({super.key, this.inset = kSheetBodyInset, required super.child});

  final double inset;

  /// The side padding of the sheet body around [context], 0 outside a sheet.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetBodyInset>()?.inset ?? 0;

  @override
  bool updateShouldNotify(SheetBodyInset oldWidget) => oldWidget.inset != inset;
}

/// A sheet's body: the house padding, told to the grouped cards inside it so
/// they run to the sheet's edges. In a scroll view it goes inside, as the
/// scroll view's child, rather than as the scroll view's own padding.
class SheetBodyPadding extends StatelessWidget {
  const SheetBodyPadding({super.key, this.padding = kSheetBodyPadding, required this.child});

  /// The body's padding; its sides are the inset the cards reach back over.
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SheetBodyInset(inset: padding.left, child: _SheetBodyPad(padding: padding, child: child));
}

/// The body's padding, which also hands a tap in its side padding to a card
/// running to the sheet's edges there. Every box between the body and the
/// card (a column, a semantics wrapper) ends at the padding and so would turn
/// that tap away; it is tried again at the padding's inner edge, and taken
/// only when it lands on such a card, so nothing else grows.
class _SheetBodyPad extends SingleChildRenderObjectWidget {
  const _SheetBodyPad({required this.padding, required Widget super.child});

  final EdgeInsets padding;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSheetBodyPad(padding);

  @override
  void updateRenderObject(BuildContext context, _RenderSheetBodyPad renderObject) {
    renderObject.padding = padding;
  }
}

class _RenderSheetBodyPad extends RenderPadding {
  _RenderSheetBodyPad(EdgeInsets padding) : super(padding: padding);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTestChildren(result, position: position)) return true;
    final body = child;
    if (body == null || body.size.isEmpty) return false;
    final offset = (body.parentData! as BoxParentData).offset;
    final local = position - offset;
    final inGutter = local.dy >= 0 && local.dy < body.size.height && (local.dx < 0 || local.dx >= body.size.width);
    if (!inGutter) return false;
    final edge = Offset(local.dx < 0 ? 0 : body.size.width - 1, local.dy);
    final probe = BoxHitTestResult();
    if (!body.hitTest(probe, position: edge)) return false;
    if (!probe.path.any((entry) => entry.target is _RenderSheetBleed)) return false;
    return result.addWithPaintOffset(
      offset: offset,
      position: position,
      hitTest: (result, _) => body.hitTest(result, position: edge),
    );
  }
}

/// A grouped card row's padding: the sheet body's own side padding inside a
/// sheet (the leading tile then sits under the sheet's title), the usual 16
/// outside one. The height is the same either way.
EdgeInsets sheetRowPadding(BuildContext context) {
  final inset = SheetBodyInset.of(context);
  return EdgeInsets.symmetric(horizontal: inset > 0 ? inset : UiSpacing.md, vertical: UiSpacing.md);
}

/// The tones a hero can take.
enum SheetTone { primary, error }

/// An icon in two soft rings: the opening of an explaining sheet.
class SheetHero extends StatelessWidget {
  const SheetHero({super.key, required this.icon, this.tone = SheetTone.primary, this.glyph});

  final UiIconData icon;
  final SheetTone tone;

  /// A glyph that is not a [UiIconData] (the WhatsApp mark), drawn in place of [icon].
  final Widget? glyph;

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
        child: glyph ?? UiIcon(icon, size: 26, color: tint),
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
        // Marked, so the sheet's pinned bar shows its compact copy once it
        // has scrolled under the bar (sheet_bar.dart, 2026-12-12).
        UiSheetTitleMarker(
          title: title,
          child: Semantics(header: true, child: Text(title, style: text.heading2.copyWith(color: colors.textDark))),
        ),
        if (description case final String line when line.isNotEmpty) ...[
          const SizedBox(height: UiSpacing.xs),
          Text(line, style: text.bodyMedium.copyWith(color: colors.textSecondary)),
        ],
      ],
    );
  }
}

/// The soft grouped card the rows sit in: the soft surface, no border, the
/// workflow's own corner. In a sheet body ([SheetBodyInset]) it runs to the
/// sheet's left and right edges with square sides instead.
class SheetCard extends StatelessWidget {
  const SheetCard({super.key, required this.children, this.semanticsLabel});

  final List<Widget> children;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final inset = SheetBodyInset.of(context);
    final surface = ColoredBox(
      color: context.myazaColors.surfaceSoft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    final card = inset > 0
        ? _SheetBleed(inset: inset, child: surface)
        : ClipRRect(borderRadius: BorderRadius.circular(UiRadius.lg), child: surface);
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
  const SheetTile({super.key, required this.icon, this.success = false, this.badge, this.glyph});

  final UiIconData icon;

  /// A glyph that is not a [UiIconData] (the WhatsApp mark), drawn in place of [icon].
  final Widget? glyph;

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
      child: glyph ?? UiIcon(icon, size: 20, color: tint),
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
    this.titleMaxLines,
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

  /// At most this many lines of title (an address), else as many as it needs.
  final int? titleMaxLines;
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
      padding: sheetRowPadding(context),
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
                  Text(
                    title,
                    maxLines: titleMaxLines,
                    overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
                    style: text.heading3.copyWith(color: colors.textDark),
                  ),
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

/// Lays its child out wider than itself by [inset] on each side and paints it
/// that far out to the left, so a card reaches back over the sheet body's
/// padding to the sheet's edges. The body's padding is inside the body's own
/// box, so the overhang is still within the sheet; a tap on it reaches the
/// card through [_RenderSheetBodyPad].
class _SheetBleed extends SingleChildRenderObjectWidget {
  const _SheetBleed({required this.inset, required Widget super.child});

  final double inset;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSheetBleed(inset);

  @override
  void updateRenderObject(BuildContext context, _RenderSheetBleed renderObject) {
    renderObject.inset = inset;
  }
}

class _RenderSheetBleed extends RenderShiftedBox {
  _RenderSheetBleed(this._inset) : super(null);

  double _inset;
  set inset(double value) {
    if (value == _inset) return;
    _inset = value;
    markNeedsLayout();
  }

  /// With no width to bleed from (unbounded), the child keeps the constraints.
  double _bleed(BoxConstraints c) => c.hasBoundedWidth ? _inset : 0;

  BoxConstraints _childConstraints(BoxConstraints c) {
    final bleed = _bleed(c);
    if (bleed == 0) return c;
    final width = c.maxWidth + 2 * bleed;
    return BoxConstraints(minWidth: width, maxWidth: width, minHeight: c.minHeight, maxHeight: c.maxHeight);
  }

  Size _sizeFor(BoxConstraints c, Size child) =>
      c.constrain(Size(c.hasBoundedWidth ? c.maxWidth : child.width, child.height));

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(0, (child?.getMinIntrinsicWidth(height) ?? 0) - 2 * _inset);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(0, (child?.getMaxIntrinsicWidth(height) ?? 0) - 2 * _inset);

  @override
  double computeMinIntrinsicHeight(double width) => child?.getMinIntrinsicHeight(width + 2 * _inset) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => child?.getMaxIntrinsicHeight(width + 2 * _inset) ?? 0;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final c = child;
    if (c == null) return constraints.smallest;
    return _sizeFor(constraints, c.getDryLayout(_childConstraints(constraints)));
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_childConstraints(constraints), parentUsesSize: true);
    size = _sizeFor(constraints, c.size);
    (c.parentData! as BoxParentData).offset = Offset(-_bleed(constraints), 0);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // The card reaches past this box on both sides; a tap there is the card's.
    final bleed = _bleed(constraints);
    final reach = Rect.fromLTWH(-bleed, 0, size.width + 2 * bleed, size.height);
    if (!reach.contains(position)) return false;
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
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
