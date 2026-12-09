import 'package:flutter/material.dart';

import '../config/card_turn.dart';
import '../config/theme.dart';
import 'immersive_glass.dart';

// ─── Front | Back ─────────────────────────────────────────────────────────────
//
// The switch between a document's sides, on the review screen (above its one
// card) and in the viewer (under its title). The chosen side sits on a pill
// that SLIDES to the side tapped, the labels' colours cross-fading as it
// passes, so the change reads as one movement with the card turning over
// below it (card_turn.dart). The segments share one width, the widest
// label's, so the pill is the same size on either side.
//
// To a screen reader it is a group of tabs: each says its side and whether it
// is the one shown; a side whose photo needs another look is named by
// [flaggedName] ("Back, needs a new photo"). The
// pill moves by a paint-only translation: no layout runs while it slides.
// Mirrors itself in right-to-left languages.
//
// Drawn as the React Native SDK's SegmentedTabs, value for value: on the page
// the secondary surface as the track, the pill in the background colour on a
// light theme and the border colour on a dark one (so a workflow's own border
// colour tints it), muted and strong labels; on the viewer the round dark
// glass with a white pill and black words.

/// Where the switch is drawn.
enum SideTabsLook {
  /// On the page: the screen's own colours and corners.
  page,

  /// On the viewer's black stage: the crop screen's glass.
  glass,
}

/// A side's photo needs another look: the dot by its name (the warning colour).
const Color kSideTabsWarning = UiColors.warning;

/// The pill's slide: a strong ease-out, quick to answer the tap, soft as it lands.
const Curve kSideTabsCurve = Cubic(0.23, 1, 0.32, 1);

/// The page pill's faint lift.
const BoxShadow kSideTabsPillShadow =
    BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1));

class SideTabs extends StatelessWidget {
  /// What the group is, to a screen reader ("Side of the document").
  final String name;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final SideTabsLook look;

  /// Sides whose photo needs another look (by index): a small dot by the name.
  final Set<int> flagged;

  /// A flagged side's name to a screen reader ("Back, needs a new photo"),
  /// from its label. Null keeps the label.
  final String Function(String side)? flaggedName;

  /// A key for each segment, for tests and the integrator's screenshots.
  final List<Key?> keys;

  const SideTabs({
    super.key,
    required this.name,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.look = SideTabsLook.page,
    this.flagged = const {},
    this.flaggedName,
    this.keys = const [],
  });

  @override
  Widget build(BuildContext context) {
    final glass = look == SideTabsLook.glass;
    final colors = context.myazaColors;
    final still = MediaQuery.disableAnimationsOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final n = labels.length;

    final ShapeBorder trackShape = glass
        ? const StadiumBorder(side: BorderSide(color: ImmersiveGlass.border))
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(UiRadius.sm));
    final ShapeBorder pillShape = glass
        ? const StadiumBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
                (UiRadius.sm - _kInset).clamp(0.0, UiRadius.sm)));
    final dark = colors.background.computeLuminance() < 0.5;
    final on = glass ? const Color(0xFF000000) : colors.textDark;
    final off = glass ? ImmersiveGlass.text : colors.textMuted;
    final pillColour = glass
        ? ImmersiveGlass.text
        : dark
            ? colors.border
            : colors.background;

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: name,
      child: Container(
        padding: const EdgeInsets.all(_kInset),
        decoration: ShapeDecoration(
          color: glass ? ImmersiveGlass.fill : colors.backgroundSecondary,
          shape: trackShape,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: selected.toDouble()),
          duration: still ? Duration.zero : kSideTabsSlide,
          curve: kSideTabsCurve,
          builder: (context, pill, _) => IntrinsicWidth(
            child: Stack(
              children: [
                // The pill: one segment wide, slid along by paint only.
                Positioned.fill(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: 1 / n,
                      heightFactor: 1,
                      child: FractionalTranslation(
                        translation: Offset(rtl ? -pill : pill, 0),
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: pillColour,
                            shape: pillShape,
                            shadows: glass ? null : const [kSideTabsPillShadow],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: _Segment(
                          key: i < keys.length ? keys[i] : null,
                          label: labels[i],
                          selected: i == selected,
                          height: glass ? 44 : 36,
                          color: Color.lerp(off, on, tabSelectedness(pill, i))!,
                          flagged: flagged.contains(i),
                          spoken: flagged.contains(i) && flaggedName != null
                              ? flaggedName!(labels[i])
                              : labels[i],
                          onTap: () => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Between the track's edge and the pill.
const double _kInset = 3;

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;

  /// The segment's height: 44 on the viewer's glass, 36 on the page.
  final double height;
  final Color color;
  final bool flagged;

  /// What a screen reader calls it: the label, or the flagged side's name.
  final String spoken;
  final VoidCallback onTap;

  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.height,
    required this.color,
    required this.flagged,
    required this.spoken,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minWidth: 88, minHeight: height),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.myazaText.bodySmall.copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              if (flagged) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: kSideTabsWarning,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
