import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/body_font.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'sandbox_banner.dart';
import 'step_window.dart';
import 'verification_progress_bar.dart';
import '../config/verification_config.dart';
import '../config/trust_attribution.dart';
import 'powered_by.dart';
import 'step_header.dart';
import 'step_footer.dart';
import 'icons/icons.dart';
import 'test_result_sheet.dart';
import 'language_picker.dart';

// ─── Bottom sheet container ───────────────────────────────────────────────────
//
// Presentational wrapper: an iOS bottom sheet (isFullScreen false) or an
// Android full-screen page (true). The parent owns routing and passes title,
// progress and navigation callbacks down.

class VerificationBottomSheet extends StatelessWidget {
  /// Server-reported environment, for the sandbox strip. Null hides it.
  final String? environment;

  /// The tester's Test result pick, named in the sandbox strip while it is
  /// set (config/test_result.dart). Null: the strip's usual note.
  final String? testOutcome;
  final String title;
  final String? description;

  /// 0.0–1.0 progress fraction for the step indicator.
  /// Pass null to hide the indicator (processing / result screens).
  final double? progress;

  /// Total number of steps in the current session.
  /// Required alongside [progress] to render the segmented indicator.
  final int? stepCount;

  /// Called when the back arrow is tapped. Null hides the arrow.
  final VoidCallback? onBack;

  /// Told once when the flow closes: every close pops the sheet's route, and
  /// the pop lands in the PopScope's didPop branch, which alone calls this.
  /// The X calls it itself only where there is no route to pop (the widget
  /// embedded at the root of an app).
  final VoidCallback? onClose;

  /// When false the sheet cannot be dismissed by dragging or back gesture.
  final bool canDismiss;

  /// "Leave verification?" (widgets/leave_confirm_sheet.dart): asked before
  /// the X, the drag down, or the system back from the first step closes the
  /// flow; true is Leave. Null closes at once (nothing to ask on the screen on
  /// show: config/leave_confirm.dart).
  final Future<bool> Function(BuildContext context)? confirmLeave;

  /// The iOS sheet's drag down closes it. The route's own drag would pop it
  /// past any question, so the sheet carries its own (SheetDragToClose).
  final bool dragToClose;

  /// True on Android — hides the drag handle and removes rounded corners.
  final bool isFullScreen;

  /// Whether the current theme is dark (used to show correct toggle icon).
  final bool isDark;

  /// The header tint, when the host has already worked it out (the flow does,
  /// so the tint blends with the rest of the palette while the bright screen
  /// crosses into the light theme). Null derives it from [isDark].
  final Color? headerSurface;

  /// Called when the user taps the theme-toggle button.
  final VoidCallback? onToggleTheme;

  /// Shows the language picker (widgets/language_picker.dart) beside the
  /// theme toggle: the config's `languageSelector`.
  final bool languageSelector;

  /// Shows the tester's Test result control first in the header's capsule
  /// (widgets/test_result_sheet.dart TestResultControl).
  final bool testerControl;

  /// Org logo network URL (resolved from `appearance.logo`, including the
  /// `'default'` server-config case). Rendered in the persistent brand bar.
  final String? logoUrl;

  /// Org logo local asset path (fallback when [logoUrl] is null).
  final String? logoAsset;

  /// Org/company name shown beside the logo in the brand bar.
  final String? companyName;

  /// Footer attribution (`branding.trustAttribution`); null means Myaza.
  final SdkTrustAttribution? trustAttribution;

  /// When set (ISO-3166 alpha-2 code), a country flag is shown beside the step
  /// title.
  final String? country;

  /// The screen content rendered below the header.
  final Widget child;

  /// When true the body is handed the exact remaining height instead of being
  /// wrapped in a scroll view, so the screen can use [Expanded]/[ListView] and
  /// own its own scrolling. This is the Flutter equivalent of the web SDK's
  /// `flex-1 min-h-0` step body — used by long list screens (country select)
  /// whose list must span the full sheet rather than a fixed fraction of it.
  final bool fillsViewport;

  /// Steps (default) or a bar on the header's bottom edge.
  final VerificationProgressStyle progressStyle;

  bool get _hasProgress => progress != null && stepCount != null;
  bool get _showBar => _hasProgress && progressStyle == VerificationProgressStyle.bar;
  bool get _showSteps =>
      _hasProgress && progressStyle == VerificationProgressStyle.steps;

  /// Whether the title block under the brand row draws anything. Steps that own
  /// their own title pass an empty one (consent, submitted) — rendering the
  /// block anyway costs an empty Text's line height plus `sm` above and below,
  /// which reads as the brand row sitting high in the header rather than
  /// centred on one line.
  bool get _hasTitleBlock =>
      title.isNotEmpty || description != null || onBack != null;

  /// Vertical space the drag handle occupies above the brand row: its own `sm`
  /// top padding plus the 4px bar. Bottom sheets draw it, full screen does not.
  static const double _dragHandleExtent = UiSpacing.sm + 4;

  /// Bottom padding for the brand row.
  ///
  /// Normally 0 — the title block below supplies the gap. With no title block
  /// the row is the header's only content, so it should sit on the header's
  /// centre line, and that means matching everything above it: the row's own
  /// `sm` top padding AND the drag handle. Counting only `sm` leaves the handle
  /// unbalanced and the row reads low, which is what the brand and controls
  /// looked misaligned against.
  double get _brandRowPaddingBottom {
    if (_hasTitleBlock) return 0;
    return UiSpacing.sm + (isFullScreen ? 0 : _dragHandleExtent);
  }

  const VerificationBottomSheet({
    this.environment,
    this.testOutcome,
    super.key,
    required this.title,
    this.description,
    this.progress,
    this.stepCount,
    this.onBack,
    this.onClose,
    this.canDismiss = true,
    this.confirmLeave,
    this.dragToClose = false,
    this.isFullScreen = false,
    this.progressStyle = VerificationProgressStyle.bar,
    this.isDark = false,
    this.headerSurface,
    this.onToggleTheme,
    this.languageSelector = false,
    this.testerControl = false,
    this.logoUrl,
    this.logoAsset,
    this.companyName,
    this.trustAttribution,
    this.country,
    this.fillsViewport = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;

    final borderRadius = isFullScreen
        ? BorderRadius.zero
        : BorderRadius.vertical(
            top: Radius.circular(UiRadius.xl),
          );

    // Back navigation (Android hardware back + iOS predictive/gesture back) must
    // walk BACK through the flow one step at a time, not close the SDK. So we
    // only let the system pop the route when there's nothing to go back to — the
    // first step (onBack == null) AND the sheet is dismissible. On every other
    // step we intercept (canPop: false) and route the gesture into onBack
    // (previousStep). On the terminal / close-disabled step onBack is null and
    // canPop is false, so the gesture is swallowed — the flow can't be dismissed.
    // The explicit close (X) button force-pops past this, below. Where closing
    // asks "Leave verification?" first ([confirmLeave]), the first step keeps
    // canPop false too and pops only on Leave, which lands in the didPop branch
    // exactly as the system's own pop did.
    final bool canSystemClose =
        onBack == null && canDismiss && confirmLeave == null;

    return PopScope(
      canPop: canSystemClose,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          onClose?.call();
          return;
        }
        if (onBack != null) {
          onBack!();
          return;
        }
        if (canDismiss && confirmLeave != null) await _askThenPop(context);
      },
      // iOS's numeric keypad has NO done/return key, so a money or number
      // field could summon a keyboard the user had no way to put away again.
      // A tap on any non-interactive part of the sheet unfocuses; translucent,
      // so buttons and fields still claim their own taps first.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: SheetDragToClose(
          onClose: dragToClose && !isFullScreen
              ? () => _dragClose(context)
              : null,
          child: Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: borderRadius,
          ),
          // What a step pins above PoweredBy (step_footer.dart).
          child: StepFooterHost(
          child: Column(
            // max on full-screen so the column fills the Scaffold body;
            // min on sheet so it respects the outer SizedBox constraint.
            mainAxisSize: isFullScreen ? MainAxisSize.max : MainAxisSize.min,
            children: [
              // ── Tinted header block ────────────────────────────────────────
              // Drag handle (bottom sheet) + brand + close (top line), title +
              // back arrow, then the step indicator. A subtle surface tint + a
              // full-width bottom border set the header apart from the body. The
              // drag handle lives inside the tint so the whole top of the sheet
              // is one colour.
              // Above the header so a capture step that hides the chrome
              // still says the session is not live.
              SandboxBanner(environment: environment, testOutcome: testOutcome),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: headerSurface ?? verificationHeaderSurface(colors, isDark: isDark),
                  border: Border(
                    // The bar sits ON this edge and paints its own track, so
                    // the border would double it.
                    bottom: BorderSide(
                      color: colors.border,
                      width: _showBar ? 0 : 1,
                      style: _showBar ? BorderStyle.none : BorderStyle.solid,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag handle — only on bottom sheet
                    if (!isFullScreen) _DragHandle(color: myazaHandleColor(colors, light: colors.gray300)),

                    // Top bar: org brand (left) + close (right), same line.
                    // See _brandRowPaddingBottom for why this is not simply 0.
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        UiSpacing.md,
                        UiSpacing.sm,
                        UiSpacing.md,
                        _brandRowPaddingBottom,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: (logoUrl != null || logoAsset != null)
                                ? _BrandBar(
                                    logoUrl: logoUrl,
                                    logoAsset: logoAsset,
                                    companyName: companyName,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          // The header's controls share one soft capsule, as
                          // on the other SDKs; nothing when none is shown.
                          if (testerControl || languageSelector || onToggleTheme != null || canDismiss)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                // A tint of the text colour: the secondary
                                // background matches the sheet in dark mode.
                                color: context.myazaColors.textDark
                                    .withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: context.myazaColors.border,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // The tester's Test result control
                                    // (widgets/test_result_sheet.dart).
                                    if (testerControl) ...[
                                      const TestResultControl(),
                                      if (languageSelector || onToggleTheme != null || canDismiss)
                                        const SizedBox(width: 2),
                                    ],
                                    if (languageSelector) ...[
                                      const LanguageHeaderButton(),
                                      if (onToggleTheme != null || canDismiss)
                                        const SizedBox(width: 2),
                                    ],
                                    if (onToggleTheme != null) ...[
                                      _ThemeToggleButton(
                                        isDark: isDark,
                                        onToggle: onToggleTheme!,
                                      ),
                                      if (canDismiss)
                                        const SizedBox(width: 2),
                                    ],
                                    // Hide the close button entirely when the sheet can't be
                                    // dismissed (terminal step or disableClose) — rather than
                                    // showing a greyed, dead button.
                                    if (canDismiss)
                                      _CloseButton(
                                        isDark: isDark,
                                        // Explicit close: force-pop past the step-back
                                        // PopScope (canPop is false on mid-flow steps, so
                                        // maybePop would be swallowed there).
                                        // Mid-flow it asks "Leave verification?" first.
                                        // The pop tells the host, in the didPop
                                        // branch above: telling it here as well made
                                        // every close twice.
                                        onTap: () async {
                                          final ask = confirmLeave;
                                          if (ask != null && !await ask(context)) return;
                                          if (!context.mounted) return;
                                          final nav = Navigator.of(context);
                                          if (nav.canPop()) {
                                            nav.pop();
                                          } else {
                                            onClose?.call();
                                          }
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Title + back arrow (close lives in the top bar)
                    if (_hasTitleBlock)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          UiSpacing.md,
                          UiSpacing.sm,
                          UiSpacing.md,
                          UiSpacing.sm,
                        ),
                        child: StepHeader(
                          title: title,
                          description: description,
                          onBack: onBack,
                          country: country,
                        ),
                      ),

                    // Step indicator
                    if (_showSteps)
                      _StepIndicator(
                        progress: progress!,
                        stepCount: stepCount!,
                      ),
                    if (_showSteps) const SizedBox(height: UiSpacing.md),
                    // Sits on the header's bottom edge in place of its border,
                    // so choosing it costs the header no height.
                    if (_showBar)
                      VerificationProgressBar(
                        progress: progress!,
                        stepCount: stepCount!,
                      ),
                  ],
                ),
              ),

              // Scrollable screen content. The child is constrained to at least
              // the visible viewport height so screens that bottom-align their
              // actions (e.g. a Column with MainAxisAlignment.spaceBetween, or a
              // button pinned under an Expanded) push those actions to the real
              // bottom of the sheet — while still scrolling when content overflows.
              // The keyboard inset is applied OUTSIDE the scroll view on purpose:
              // it shortens the VIEWPORT so its bottom edge sits at the top of
              // the keyboard. Flutter's focus auto-scroll targets the viewport,
              // so when the inset was inner content padding the viewport still
              // ran under the keyboard — a covered field counted as "already
              // visible" and never scrolled, leaving it (and the step's action
              // button) behind the keys.
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const topPad = UiSpacing.md;
                      // viewInsets is handled above.
                      // The bottom safe-area inset is NOT added here: PoweredBy
                      // sits below this viewport and owns the home-indicator
                      // clearance for the whole sheet. Adding it here too would
                      // double the gap.
                      const bottomPad = UiSpacing.xl;
                      final contentMinHeight =
                          (constraints.maxHeight - topPad - bottomPad)
                              .clamp(0.0, double.infinity);
                      const padding = EdgeInsets.only(
                        left: UiSpacing.md,
                        right: UiSpacing.md,
                        top: topPad,
                        bottom: bottomPad,
                      );

                      // Fill mode: give the screen the remaining height directly so
                      // it can flex/scroll internally. No outer scroll view, since
                      // that would hand the child an unbounded height and make
                      // Expanded impossible.
                      //
                      // The bottom inset is deliberately NOT applied here: a list
                      // that stops short of the screen edge looks clipped on iOS.
                      // The viewport runs to the bottom and the screen's own list
                      // carries the home-indicator inset as CONTENT padding, so
                      // rows scroll fully clear of it. (The keyboard inset is
                      // already handled by the Padding above.)
                      if (fillsViewport) {
                        return Padding(
                          padding: const EdgeInsets.only(
                            left: UiSpacing.md,
                            right: UiSpacing.md,
                            top: topPad,
                          ),
                          child: child,
                        );
                      }

                      return SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        // Pulling the list down collapses the keyboard — the one
                        // gesture every user already tries.
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: padding,
                        child: ConstrainedBox(
                          constraints:
                              BoxConstraints(minHeight: contentMinHeight),
                          child: child,
                        ),
                      );
                    },
                  ),
                ),
              ),

              // What the step pins (StepFooter): "Use a sample document" on
              // proof of address and the supporting and company documents. A
              // sibling of the body like PoweredBy, so it never scrolls away
              // and never lies over the step's content, which scrolls clear.
              const StepFooterOutlet(),

              // Vendor attribution, pinned while a long step scrolls under it.
              PoweredBy(attribution: trustAttribution, dark: isDark),
            ],
          ),
          ),
        ),
        ),
      ),
    );
  }

  /// Asks "Leave verification?" and, on Leave, pops the flow: the pop lands in
  /// the PopScope's didPop branch, which tells the host as a system pop did.
  Future<void> _askThenPop(BuildContext context) async {
    final ask = confirmLeave;
    if (ask == null || !await ask(context) || !context.mounted) return;
    Navigator.of(context).pop();
  }

  /// The drag down closes the sheet, asking first where the flow says so.
  Future<void> _dragClose(BuildContext context) async {
    if (confirmLeave != null) return _askThenPop(context);
    Navigator.of(context).pop();
  }
}

// ─── Drag down to close ───────────────────────────────────────────────────────
//
// The iOS sheet follows a downward drag and, released far or fast enough,
// closes. The modal route's own drag pops the route outright, past PopScope,
// so it could never ask "Leave verification?": the route is shown with its
// drag off and the sheet carries this one instead. Drags the body's scroll
// view claims stay the body's, as they were with the route's drag.
//
// Released past the threshold it calls [onClose] and springs back: a flow
// that closes at once slides away with the route from there, and one that
// asks first is back in place under the question. Null [onClose] is no drag.

class SheetDragToClose extends StatefulWidget {
  const SheetDragToClose(
      {super.key, required this.onClose, required this.child});

  final VoidCallback? onClose;
  final Widget child;

  /// How far down a release closes, and how fast a flick must be (the
  /// route's own fling speed).
  static const double closeDistance = 120;
  static const double closeVelocity = 700;

  @override
  State<SheetDragToClose> createState() => _SheetDragToCloseState();
}

class _SheetDragToCloseState extends State<SheetDragToClose>
    with SingleTickerProviderStateMixin {
  late final AnimationController _offset;

  static const _springBack = Duration(milliseconds: 220);

  @override
  void initState() {
    super.initState();
    _offset = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails details) {
    _offset.value =
        (_offset.value + details.delta.dy).clamp(0.0, double.infinity);
  }

  void _end(DragEndDetails details) {
    final closes = _offset.value > SheetDragToClose.closeDistance ||
        details.velocity.pixelsPerSecond.dy > SheetDragToClose.closeVelocity;
    _offset.animateTo(0, duration: _springBack, curve: Curves.easeOutCubic);
    if (closes) widget.onClose?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onClose == null) return widget.child;
    return GestureDetector(
      onVerticalDragUpdate: _update,
      onVerticalDragEnd: _end,
      onVerticalDragCancel: () => _offset.animateTo(0, duration: _springBack),
      child: AnimatedBuilder(
        animation: _offset,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, _offset.value), child: child),
        child: widget.child,
      ),
    );
  }
}

// ─── Step indicator ───────────────────────────────────────────────────────────
//
// Renders N numbered circles connected by thin lines.
//   • Upcoming  → outlined circle, muted number
//   • Active    → filled primary circle, white number
//   • Completed → filled primary circle, animated checkmark (spring pop)
//
// progress = (currentIndex + 1) / stepCount, so:
//   activeIndex = round(progress * stepCount) - 1

enum _StepDotState { upcoming, active, completed }

class _StepIndicator extends StatelessWidget {
  final double progress; // 0.0–1.0
  final int stepCount;

  const _StepIndicator({required this.progress, required this.stepCount});

  int get _activeIndex => (progress * stepCount).round() - 1;

  /// Base circle size, before text scaling.
  static const double _circle = 26;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final active = _activeIndex;

    // Grow the circle with the system text size, or the number inside it clips
    // the moment a user turns the OS font scale up. Capped at 1.4: past that
    // the row matters less than the step content below it.
    final scale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.4);
    final size = (_circle * scale).roundToDouble();
    final badge = (13 * scale).roundToDouble();
    final step = (active + 1).clamp(1, stepCount);

    // ONE label for the whole row: a screen reader walking ten unlabelled
    // circles and announcing a bare "6" says nothing about how far through the
    // flow that is.
    return Semantics(
      container: true,
      label: context.verificationText('general.progress.step',
          vars: {'step': step, 'count': stepCount}),
      value: context.verificationText('general.progress.value',
          vars: {'step': step, 'count': stepCount}),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: UiSpacing.md),
          // Measured rather than assumed, so a flow collapses on a narrow phone
          // and stays whole on a wide one instead of both obeying one cap.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slots = windowedSteps(
                stepCount,
                active,
                maxCircles: fitStepCircles(constraints.maxWidth, size),
              );
              return Row(
                children: [
                  for (int position = 0;
                      position < slots.length;
                      position++) ...[
                    if (slots[position] == kStepEllipsis)
                      // Collapsed run, sized to the circle's height so the
                      // connectors either side stay on one centre line and the
                      // chain reads as continuous rather than broken in two.
                      SizedBox(
                        height: size,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Text(
                              '···',
                              textScaler: TextScaler.noScaling,
                              style: bodyFont(TextStyle(
                                fontSize: 13,
                                letterSpacing: 1,
                                color: colors.textMuted,
                              )),
                            ),
                          ),
                        ),
                      )
                    else
                      _StepDot(
                        index: slots[position],
                        size: size,
                        badgeSize: badge,
                        dotState: slots[position] < active
                            ? _StepDotState.completed
                            : slots[position] == active
                                ? _StepDotState.active
                                : _StepDotState.upcoming,
                        colors: colors,
                      ),
                    if (position < slots.length - 1)
                      Expanded(
                        child: _StepConnector(
                          completed: slots[position] != kStepEllipsis &&
                              slots[position] < active,
                          colors: colors,
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final int index;
  final _StepDotState dotState;
  final UiColorScheme colors;
  final double size;
  final double badgeSize;

  const _StepDot({
    required this.index,
    required this.dotState,
    required this.colors,
    required this.size,
    required this.badgeSize,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = dotState == _StepDotState.completed;
    final isActive = dotState == _StepDotState.active;
    final filled = isCompleted || isActive;

    return SizedBox(
      width: size,
      height: size,
      // Clip.none so the badge may straddle the circle's edge.
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? colors.primary : Colors.transparent,
              border: Border.all(
                color: filled ? colors.primary : colors.primary200,
                width: 1.5,
              ),
            ),
            child: Center(
              // The NUMBER stays, completed or not. A check alone says a step is
              // done but not WHICH step — and once the row is windowed
              // ("1 ··· 5 6 7 ··· 10") that is precisely what the numbers answer.
              child: Text(
                '${index + 1}',
                textScaler: TextScaler.noScaling,
                style: bodyFont(TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: filled ? Colors.white : colors.textMuted,
                )),
              ),
            ),
          ),
          // Completion rides as a badge tucked onto the circle's corner. The
          // ring is WHITE — the same colour as the number inside the circle —
          // because the badge sits on the circle, not on the page.
          if (isCompleted)
            PositionedDirectional(
              top: -3,
              end: -2,
              child: Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // Static, not a scheme field: UiColorScheme carries
                  // successBg but the solid success colour lives on UiColors
                  // and is the same in both themes.
                  color: UiColors.success,
                  border: Border.all(color: Colors.white, width: 1),
                ),
                child: UiIcon(
                  UiIcons.check,
                  size: (badgeSize * 0.6).roundToDouble(),
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StepConnector extends StatelessWidget {
  final bool completed;
  final UiColorScheme colors;

  const _StepConnector({required this.completed, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        height: 2,
        constraints: const BoxConstraints(minWidth: 6),
        decoration: BoxDecoration(
          color: completed ? colors.primary : colors.primary200,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

// ─── Brand bar ────────────────────────────────────────────────────────────────
//
// Persistent org branding shown at the top of the sheet on every step: a small
// circular logo avatar + company name, left-aligned. Mirrors the web SDK's
// header brand. Hidden entirely when there's no logo (the parent only renders
// it when a logoUrl/logoAsset is present); a broken logo image collapses to
// nothing via errorBuilder.

class _BrandBar extends StatelessWidget {
  final String? logoUrl;
  final String? logoAsset;
  final String? companyName;

  const _BrandBar({this.logoUrl, this.logoAsset, this.companyName});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;

    // No outer padding — the parent top-bar row supplies it and pairs this with
    // the close button on the same line.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          // Explicit ClipOval — a Container's decoration clip doesn't reliably
          // crop a cover-fit child to a circle, so a square logo would show as
          // a squircle. SizedBox.expand gives the image tight bounds to cover.
          child: ClipOval(
            child: SizedBox.expand(child: _logo()),
          ),
        ),
        if (companyName != null && companyName!.isNotEmpty) ...[
          const SizedBox(width: UiSpacing.sm),
          Flexible(
            child: Text(
              companyName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: headingFont(
                TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.textDark,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Whether a logo URL points at an SVG (extension check, query-safe).
  static bool _isSvgUrl(String url) =>
      (Uri.tryParse(url)?.path ?? url).toLowerCase().endsWith('.svg');

  Widget _logo() {
    final url = logoUrl;
    if (url != null) {
      // Browsers render SVG logos in <img>, but Image.network cannot decode
      // SVG at all — an org whose logo is an .svg (common: the brand import
      // picks up site favicons) silently lost its logo here while the web SDK
      // showed it. Route SVG URLs through flutter_svg instead.
      if (_isSvgUrl(url)) {
        return SvgPicture.network(
          url,
          fit: BoxFit.cover,
          placeholderBuilder: (_) => const SizedBox.shrink(),
        );
      }
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    if (logoAsset != null) {
      return Image.asset(
        logoAsset!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return const SizedBox.shrink();
  }
}

// ─── Internal sub-widgets ─────────────────────────────────────────────────────

class _DragHandle extends StatelessWidget {
  final Color color;

  const _DragHandle({required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.sm),
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(UiRadius.full),
          ),
        ),
      ),
    );
  }
}

/// The flow's own close (the header X), so a test can find it.
const Key kFlowCloseKey = Key('flow-close');

class _CloseButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool isDark;

  const _CloseButton({this.onTap, this.isDark = false});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final enabled = onTap != null;

    // Named for a screen reader, which otherwise met an unlabelled icon.
    return Semantics(
      key: kFlowCloseKey,
      button: true,
      label: context.verificationText('common.close'),
      onTap: onTap,
      excludeSemantics: true,
      child: _PressScale(
        onTap: onTap,
        // Borderless ghost icon with a generous, transparent tap target.
        child: SizedBox(
          width: 36,
          height: 32,
          child: Center(
            child: UiIcon(
              UiIcons.x,
              size: 20,
              color: enabled
                  ? colors.textDark.withValues(alpha: 0.8)
                  : colors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Theme toggle button (header) ─────────────────────────────────────────────
//
// Compact borderless ghost icon in the top bar (sun in dark mode → switch to
// light; moon in light mode → switch to dark). Matches the close button style.

class _ThemeToggleButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggle;

  const _ThemeToggleButton({required this.isDark, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return _PressScale(
      onTap: onToggle,
      child: SizedBox(
        width: 36,
        height: 32,
        child: Center(
          child: UiIcon(
            isDark ? UiIcons.sun : UiIcons.moon,
            size: 20,
            color: colors.textDark.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}

// ─── Press-scale wrapper ──────────────────────────────────────────────────────

class _PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _PressScale({required this.child, this.onTap});

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.88).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) {
      return widget.child;
    }
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) {
        _ctrl.reverse();
        widget.onTap!();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}
