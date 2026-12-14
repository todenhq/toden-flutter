import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart' show SheetHero;
import 'themed_sheet.dart' show UiSheetCloseButton, kUiSheetHandleKey, myazaSheetRadius;

// ---------------------------------------------------------------------------
// The pinned bar (all SDKs, user 2026-12-12): the iOS large-title sheet.
//
// showUiSheet draws a slim bar with the handle and the close that never
// scrolls. Under it the sheet's body scrolls: the hero, the large title and
// its line scroll with the rest. Once the large title has gone under the bar,
// a compact copy of it fades and slides into the bar and a hairline shows
// under the bar; scrolling back up reverses it. Reduced motion swaps at once.
//
// The bar watches the body's scrolling through the scroll notifications that
// bubble out of it, and the large title marks itself ([UiSheetTitleMarker]),
// so a sheet needs no wiring of its own beyond placing its title in its
// scrolling body. Mirrors the web SDK's ui/drawer.tsx and the RN SDK's
// components/glass/sheetChrome.tsx.
// ---------------------------------------------------------------------------

/// The compact title's fade and slide.
const Duration kUiSheetBarFade = Duration(milliseconds: 180);

/// How far the compact title rises as it fades in.
const double kUiSheetBarSlide = 6;

/// The compact title in the bar, so a test can find it.
const Key kUiSheetCompactTitleKey = Key('myaza-sheet-compact-title');

/// The hairline under the bar, so a test can find it.
const Key kUiSheetHairlineKey = Key('myaza-sheet-hairline');

/// The pinned bar, so a test can measure it.
const Key kUiSheetBarKey = Key('myaza-sheet-bar');

/// Collapsed once the large title's foot has gone under the bar's foot.
bool sheetTitleCollapsed(double titleBottom, double barBottom) => titleBottom <= barBottom + 0.5;

/// The compact title's and the hairline's fade: none with reduced motion.
Duration sheetBarFade({required bool disableAnimations}) => disableAnimations ? Duration.zero : kUiSheetBarFade;

/// A titled sheet's large title, drawn at the top of its scrolling body.
class UiSheetLargeTitleData {
  const UiSheetLargeTitleData({required this.title, this.description, this.heroIcon, this.titleTrailing});

  final String title;
  final String? description;
  final UiIconData? heroIcon;
  final Widget? titleTrailing;
}

/// What the sheet's pinned bar shares with its body: the titled sheet's large
/// title (for [UiSheetLargeTitle]) and where the large title registers itself.
class UiSheetScope extends InheritedWidget {
  const UiSheetScope({super.key, required this.largeTitle, required this.frame, required super.child});

  final UiSheetLargeTitleData? largeTitle;
  final UiSheetFrameState frame;

  static UiSheetScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<UiSheetScope>();

  @override
  bool updateShouldNotify(UiSheetScope oldWidget) => largeTitle != oldWidget.largeTitle || frame != oldWidget.frame;
}

/// Marks a sheet's large title, so the bar knows when it has scrolled away
/// and what to call the compact title. Does nothing outside a sheet.
class UiSheetTitleMarker extends StatefulWidget {
  const UiSheetTitleMarker({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<UiSheetTitleMarker> createState() => _UiSheetTitleMarkerState();
}

class _UiSheetTitleMarkerState extends State<UiSheetTitleMarker> {
  UiSheetFrameState? _frame;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final frame = UiSheetScope.maybeOf(context)?.frame;
    if (frame != _frame) _frame?.unregisterTitle(this);
    _frame = frame;
    frame?.registerTitle(this);
  }

  @override
  void didUpdateWidget(UiSheetTitleMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) _frame?.registerTitle(this);
  }

  @override
  void dispose() {
    _frame?.unregisterTitle(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The titled sheet's large title, placed first in its scrolling body: the
/// hero in its rings (when it has one), the larger heading (with its tag) and
/// its line in the softer text. Draws nothing in a sheet without a title.
class UiSheetLargeTitle extends StatelessWidget {
  const UiSheetLargeTitle({super.key, this.padding = const EdgeInsetsDirectional.only(bottom: UiSpacing.md)});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scope = UiSheetScope.maybeOf(context);
    final large = scope?.largeTitle;
    if (scope == null || large == null) return const SizedBox.shrink();
    scope.frame.largeTitlePlaced = true;
    final colors = context.myazaColors;
    final text = context.myazaText;
    final heading = UiSheetTitleMarker(
      title: large.title,
      child: Semantics(header: true, child: Text(large.title, style: text.heading2)),
    );
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (large.heroIcon case final UiIconData hero) ...[
            SheetHero(icon: hero),
            const SizedBox(height: UiSpacing.md),
          ],
          if (large.titleTrailing case final Widget tag)
            Wrap(
              spacing: 10,
              runSpacing: UiSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [heading, tag],
            )
          else
            heading,
          if (large.description case final String line) ...[
            const SizedBox(height: UiSpacing.xs),
            Text(line, style: text.bodyMedium.copyWith(color: colors.textSecondary)),
          ],
        ],
      ),
    );
  }
}

/// The sheet under its pinned bar: the bar, then the body, watching the
/// body's scrolling to collapse the large title into the bar.
class UiSheetFrame extends StatefulWidget {
  const UiSheetFrame({super.key, required this.largeTitle, required this.closeLabel, required this.body});

  final UiSheetLargeTitleData? largeTitle;
  final String? closeLabel;
  final Widget body;

  @override
  State<UiSheetFrame> createState() => UiSheetFrameState();
}

class UiSheetFrameState extends State<UiSheetFrame> {
  final GlobalKey _barKey = GlobalKey();
  State<UiSheetTitleMarker>? _title;
  String _compactTitle = '';
  bool _collapsed = false;

  /// Whether the compact title and the hairline show now.
  bool get collapsed => _collapsed;

  /// Set by [UiSheetLargeTitle] when the body draws it. A titled sheet whose
  /// body does not (a caller outside the SDK's own sheets) still shows its
  /// title: drawn under the bar after the first frame, not scrolling.
  bool largeTitlePlaced = false;
  bool _fallbackTitle = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || largeTitlePlaced || widget.largeTitle == null) return;
      setState(() => _fallbackTitle = true);
    });
  }

  void registerTitle(State<UiSheetTitleMarker> marker) {
    _title ??= marker;
    if (_title == marker) _compactTitle = marker.widget.title;
  }

  void unregisterTitle(State<UiSheetTitleMarker> marker) {
    if (_title == marker) _title = null;
  }

  bool _measurePending = false;

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || _measurePending) return false;
    // Measured once the new offset is laid out: the notification comes
    // before the frame that moves the content.
    _measurePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurePending = false;
      if (mounted) _measure();
    });
    WidgetsBinding.instance.scheduleFrame();
    return false;
  }

  void _measure() {
    final title = _title?.context.findRenderObject();
    final bar = _barKey.currentContext?.findRenderObject();
    var next = false;
    if (title is RenderBox && bar is RenderBox && title.attached && bar.attached) {
      final titleBottom = title.localToGlobal(Offset(0, title.size.height)).dy;
      final barBottom = bar.localToGlobal(Offset(0, bar.size.height)).dy;
      next = sheetTitleCollapsed(titleBottom, barBottom);
    }
    if (next != _collapsed) setState(() => _collapsed = next);
  }

  @override
  Widget build(BuildContext context) {
    return UiSheetScope(
      largeTitle: widget.largeTitle,
      frame: this,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: _barKey,
            child: UiSheetBar(collapsed: _collapsed, compactTitle: _compactTitle, closeLabel: widget.closeLabel),
          ),
          if (_fallbackTitle)
            const UiSheetLargeTitle(
              padding: EdgeInsetsDirectional.fromSTEB(UiSpacing.lg, 0, UiSpacing.lg, UiSpacing.md),
            ),
          Flexible(
            child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.body),
          ),
        ],
      ),
    );
  }
}

/// The pinned bar as drawn: the handle at the lip, the close at the end, the
/// compact title between them (hidden from screen readers: the large title
/// stays the sheet's header, so nothing is read twice) and the hairline.
///
/// It is also the drag surface: the one part of the panel that never
/// scrolls, so a downward swipe on it reaches the sheet instead of the list.
class UiSheetBar extends StatelessWidget {
  const UiSheetBar({super.key, required this.collapsed, required this.compactTitle, this.closeLabel});

  final bool collapsed;
  final String compactTitle;
  final String? closeLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final fade = sheetBarFade(disableAnimations: MediaQuery.disableAnimationsOf(context));
    // Concentric corners put the panel's edge further in, so the button
    // follows the curve rather than sitting on it.
    final inset = (myazaSheetRadius(context) * 0.42).clamp(16.0, 26.0);
    final closeTop = (inset - 12).clamp(2.0, 12.0);
    final side = inset - 6;
    return Stack(
      key: kUiSheetBarKey,
      children: [
        // A STACK, not a row: in a row the handle centres against the close
        // button's 44pt touch box and rides halfway down the panel.
        Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  // Keyed so a test can measure where it sits.
                  key: kUiSheetHandleKey,
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: myazaHandleColor(colors, light: colors.border),
                    borderRadius: BorderRadius.circular(UiRadius.full),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: EdgeInsets.only(top: closeTop),
                  child: UiSheetCloseButton(label: closeLabel),
                ),
              ),
            ],
          ),
        ),
        PositionedDirectional(
          top: closeTop,
          start: side + 48,
          end: side + 48,
          height: 44,
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: AnimatedOpacity(
                key: kUiSheetCompactTitleKey,
                opacity: collapsed ? 1 : 0,
                duration: fade,
                curve: Curves.easeOut,
                child: AnimatedSlide(
                  offset: collapsed ? Offset.zero : const Offset(0, kUiSheetBarSlide / 44),
                  duration: fade,
                  curve: Curves.easeOut,
                  child: Center(
                    child: Text(
                      compactTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.body.copyWith(fontWeight: FontWeight.w600, color: colors.textDark),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              key: kUiSheetHairlineKey,
              opacity: collapsed ? 1 : 0,
              duration: fade,
              curve: Curves.easeOut,
              child: Container(height: 1 / MediaQuery.devicePixelRatioOf(context), color: colors.border),
            ),
          ),
        ),
      ],
    );
  }
}
