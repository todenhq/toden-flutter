import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, LogicalKeyboardKey, SystemUiOverlayStyle;

import '../config/card_turn.dart';
import '../config/document_viewer_geometry.dart';
import '../config/immersive_layout.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'card_turn.dart';
import 'document_viewer_stage.dart';
import 'glass_controls.dart';
import 'icons/icons.dart';
import 'immersive_glass.dart';
import 'side_tabs.dart';

// ─── The document viewer ──────────────────────────────────────────────────────
//
// Tapping a captured document (document_card.dart) opens it here, full screen:
// the crop screen's black stage and its round glass buttons
// (document_cropper.dart), so the two read as one family. Zoom by pinch,
// double tap, or Zoom out / Zoom in; pan when zoomed; Rotate turns the picture
// a quarter, on screen only (the photo kept and uploaded never changes); Fit
// to screen undoes both. Close (top right; top left in right-to-left
// languages), a swipe down, the system back or Escape leave. With a front and
// a back, a Front / Back tab under the title (side_tabs.dart) turns the
// picture over to the other side as the review's card turns (card_turn.dart),
// after bringing a zoomed or turned picture back to fit. A page can carry an
// action (Retake front), which closes the viewer first.
//
// The web and React Native SDKs have the same viewer: change them together.

/// One picture the viewer can show.
class DocumentViewerPage {
  /// The side or the document ("Front"): the viewer's title.
  final String label;
  final ImageProvider image;

  /// Its shape until the real size is known (width over height).
  final double aspect;

  /// An action offered under the picture ("Retake front"); the viewer closes
  /// before it runs.
  final String? actionLabel;
  final VoidCallback? onAction;

  const DocumentViewerPage({
    required this.label,
    required this.image,
    this.aspect = 1.586,
    this.actionLabel,
    this.onAction,
  });
}

/// What a screen reader says a document card does: "View the utility bill
/// larger". English reads the name mid-sentence, so it is lowered there
/// only. An ID's sides have their own ([viewSideLabel]).
String viewLargerLabel(BuildContext context, String document) =>
    context.verificationText('uploadDocument.viewer.viewNamed', vars: {
      'document': context.flowLanguage == 'en'
          ? 'the ${document.toLowerCase()}'
          : document,
    });

/// "View the front larger" / "View the back larger".
String viewSideLabel(BuildContext context, {required bool back}) =>
    context.verificationText(back
        ? 'uploadDocument.sides.viewBack'
        : 'uploadDocument.sides.viewFront');

/// Opens [pages] in the viewer at [initial]. A sibling route of the flow's,
/// handed the flow's scope so it reads the flow's texts and direction.
Future<void> openDocumentViewer(
  BuildContext context, {
  required List<DocumentViewerPage> pages,
  int initial = 0,
  Key? key,
}) {
  final scope = flowScopeOf(context);
  final still = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: null,
    transitionDuration:
        still ? Duration.zero : const Duration(milliseconds: 200),
    reverseTransitionDuration:
        still ? Duration.zero : const Duration(milliseconds: 140),
    pageBuilder: (_, __, ___) => inFlowScope(
      scope,
      DocumentViewer(key: key, pages: pages, initial: initial),
    ),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: ScaleTransition(
        scale: Tween(begin: 0.97, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  ));
}

class DocumentViewer extends StatefulWidget {
  final List<DocumentViewerPage> pages;
  final int initial;

  const DocumentViewer({super.key, required this.pages, this.initial = 0})
      : assert(pages.length > 0);

  /// The editors' stage: the picture reads against pure black.
  static const Color stage = Color(0xFF000000);

  @override
  State<DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends State<DocumentViewer>
    with SingleTickerProviderStateMixin {
  /// The side chosen in the tab (and named in the title).
  late int _index = widget.initial.clamp(0, widget.pages.length - 1);

  /// Each page's quarter turns, as Rotate left them.
  late final List<int> _turns = List.filled(widget.pages.length, 0);
  final GlobalKey<DocumentViewerStageState> _stage = GlobalKey();
  double _scale = kViewerMinScale;
  double _drag = 0;

  /// How far the picture has turned over between pages, in half turns: the
  /// page whose face is towards the person is the nearest whole one.
  late final AnimationController _flip = AnimationController(
    vsync: this,
    upperBound: (widget.pages.length - 1).clamp(1, 1 << 20).toDouble(),
    value: _index.toDouble(),
  )..addListener(_faceChanged);
  late int _face = _index;

  /// Waits for a zoomed or turned picture to come back to fit before it
  /// turns over.
  Timer? _flipAfterFit;

  DocumentViewerPage get _page => widget.pages[_index];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Every side decoded ahead, so the one coming round is ready edge on.
    if (widget.pages.length > 1) {
      for (final page in widget.pages) {
        precacheImage(page.image, context, onError: (_, __) {});
      }
    }
  }

  @override
  void dispose() {
    _flipAfterFit?.cancel();
    _flip.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  /// Edge on, the other page's face comes round: it starts at fit.
  void _faceChanged() {
    final face = cardTurnAt(_flip.value).face;
    if (face == _face) return;
    _face = face;
    _stage.currentState?.reset();
  }

  void _select(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    final still = MediaQuery.disableAnimationsOf(context);
    final from = _index;
    final unturned = _turns[from] % 4 == 0;
    final zoomed = _scale > kViewerMinScale + kViewerFitSnap;
    _flipAfterFit?.cancel();
    if (zoomed || !unturned) _stage.currentState?.fit();
    setState(() {
      _index = i;
      _scale = kViewerMinScale;
      // Back to upright the short way on, as Fit to screen does.
      if (!unturned) _turns[from] += (4 - _turns[from] % 4) % 4;
    });
    if (still || (!zoomed && unturned)) {
      turnCardTo(_flip, i, still: still);
      return;
    }
    // Back to fit first, then over.
    final wait = unturned ? kViewerZoom : kViewerTurn;
    _flipAfterFit = Timer(wait, () {
      if (mounted) turnCardTo(_flip, _index, still: false);
    });
  }

  void _rotate() {
    HapticFeedback.lightImpact();
    _stage.currentState?.fit();
    setState(() => _turns[_index]++);
  }

  void _act() {
    final action = _page.onAction;
    Navigator.of(context).pop();
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final insets = MediaQuery.paddingOf(context);
    final page = _page;
    final fade = dismissFade(_drag);
    final atMost = _scale >= kViewerMaxScale - 0.01;
    final atFit = _scale <= kViewerMinScale + kViewerFitSnap;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Focus(
          autofocus: true,
          child: Material(
            color: DocumentViewer.stage.withValues(alpha: fade),
            child: Column(
              children: [
                _TopBar(
                  top: insets.top,
                  title: page.label,
                  closeLabel: t('common.close'),
                  onClose: _close,
                  opacity: fade,
                ),
                if (widget.pages.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: kImmersiveHintGap),
                    child: Opacity(
                      opacity: fade,
                      child: SideTabs(
                        look: SideTabsLook.glass,
                        name: t('uploadDocument.viewer.sides'),
                        labels: [for (final p in widget.pages) p.label],
                        selected: _index,
                        onSelect: _select,
                      ),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: kImmersiveGuideGapBelowHint),
                    // The picture stays on its stage: zoomed, panned, pulled
                    // down or turning over, it is clipped to the room between
                    // the title and the buttons, which always sit clear of it.
                    // The page whose face is towards the person: the one
                    // chosen, once the picture has turned over to it.
                    child: ClipRect(
                      key: const ValueKey('kyc.viewer.stageClip'),
                      child: CardTurn(
                        turn: _flip,
                        still: MediaQuery.disableAnimationsOf(context),
                        face: (context, face) {
                          final shown = widget
                              .pages[face.clamp(0, widget.pages.length - 1)];
                          return DocumentViewerStage(
                            key: _stage,
                            image: shown.image,
                            aspect: shown.aspect,
                            label: t('uploadDocument.viewer.photoNamed',
                                vars: {'document': shown.label}),
                            quarterTurns:
                                _turns[face.clamp(0, widget.pages.length - 1)],
                            onScale: (s) {
                              if ((s - _scale).abs() > 0.001) {
                                setState(() => _scale = s);
                              }
                            },
                            onDrag: (d) => setState(() => _drag = d),
                            onDismiss: _close,
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Opacity(
                  opacity: fade,
                  child: _Controls(
                    bottom: insets.bottom,
                    help: t('uploadDocument.viewer.helpTouch'),
                    zoomOut: (
                      label: t('uploadDocument.viewer.zoomOut'),
                      onTap:
                          atFit ? null : () => _stage.currentState?.zoomOut(),
                    ),
                    zoomIn: (
                      label: t('uploadDocument.viewer.zoomIn'),
                      onTap:
                          atMost ? null : () => _stage.currentState?.zoomIn(),
                    ),
                    rotate: (
                      label: t('uploadDocument.viewer.rotate'),
                      onTap: _rotate
                    ),
                    rotateHint: t('uploadDocument.viewer.rotateHint'),
                    fitCaption: t('uploadDocument.viewer.fit'),
                    fit: (
                      label: t('uploadDocument.viewer.fitLabel'),
                      onTap: atFit && _turns[_index] % 4 == 0
                          ? null
                          : () {
                              _stage.currentState?.fit();
                              setState(() => _turns[_index] = _turns[_index] +
                                  (4 - _turns[_index] % 4) % 4);
                            },
                    ),
                    action: page.onAction == null
                        ? null
                        : (label: page.actionLabel ?? '', onTap: _act),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

typedef _Control = ({String label, VoidCallback? onTap});

/// An empty slot that keeps the title centred, the title, and Close at the
/// end (the right; the left in right-to-left languages, as the Row mirrors).
class _TopBar extends StatelessWidget {
  final double top;
  final String title;
  final String closeLabel;
  final VoidCallback onClose;
  final double opacity;

  const _TopBar({
    required this.top,
    required this.title,
    required this.closeLabel,
    required this.onClose,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(kImmersiveSideMargin,
          top + kImmersiveTopBarOffset, kImmersiveSideMargin, 0),
      child: SizedBox(
        height: kImmersiveTopBarHeight,
        child: Row(
          children: [
            const SizedBox.square(dimension: kImmersiveTopBarHeight),
            const SizedBox(width: kImmersiveTopBarGap),
            Expanded(
              child: Opacity(
                opacity: opacity,
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: context.myazaText.bodyMedium.copyWith(
                      fontSize: 16,
                      height: 22 / 16,
                      fontWeight: FontWeight.w600,
                      color: ImmersiveGlass.text,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: kImmersiveTopBarGap),
            GlassPressable(
              label: closeLabel,
              onTap: onClose,
              builder: (pressed) => GlassRound(
                size: kImmersiveTopBarHeight,
                pressed: pressed,
                child: const UiIcon(UiIcons.x,
                    size: 20, color: ImmersiveGlass.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The help line, the four round buttons with their captions, and the page's
/// action: the crop screen's bottom bar.
class _Controls extends StatelessWidget {
  final double bottom;
  final String help;
  final _Control zoomOut;
  final _Control zoomIn;
  final _Control rotate;
  final String rotateHint;
  final _Control fit;

  /// Fit's caption is shorter than its name ("Fit" / "Fit to screen").
  final String fitCaption;
  final _Control? action;

  const _Controls({
    required this.bottom,
    required this.help,
    required this.zoomOut,
    required this.zoomIn,
    required this.rotate,
    required this.rotateHint,
    required this.fit,
    required this.fitCaption,
    required this.action,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    final act = action;
    final buttons = [
      (zoomOut, UiIcons.minus, null, null),
      (zoomIn, UiIcons.plus, null, null),
      (rotate, UiIcons.refreshCw, rotateHint, null),
      (fit, UiIcons.minimize2, null, fitCaption),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        kImmersiveSideMargin,
        0,
        kImmersiveSideMargin,
        bottom + kImmersiveBottomOffset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            help,
            textAlign: TextAlign.center,
            style: text.bodySmall.copyWith(
              fontSize: 14,
              height: 20 / 14,
              color: const Color.fromRGBO(255, 255, 255, 0.7),
            ),
          ),
          const SizedBox(height: kImmersiveGuideGapAboveControls),
          LayoutBuilder(builder: (context, constraints) {
            final slot = constraints.maxWidth / buttons.length;
            return Row(
              children: [
                for (final (control, icon, hint, caption) in buttons)
                  SizedBox(
                    width: slot,
                    child: Center(
                      child: GlassCaptionedButton(
                        icon: icon,
                        label: control.label,
                        caption: caption,
                        hint: hint,
                        onTap: control.onTap,
                        captionOverhang: ((slot - kImmersiveSideButtonSize) / 2)
                            .clamp(0.0, kImmersiveSideButtonSize),
                      ),
                    ),
                  ),
              ],
            );
          }),
          // The captions hang below the buttons; this is their room.
          const SizedBox(
              height: kImmersiveCaptionGap + kImmersiveCaptionLineHeight),
          if (act != null) ...[
            const SizedBox(height: UiSpacing.md),
            GlassPressable(
              label: act.label,
              onTap: act.onTap,
              builder: (pressed) => Container(
                height: kImmersiveSideButtonSize,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: ShapeDecoration(
                  color: pressed ? ImmersiveGlass.pressed : ImmersiveGlass.fill,
                  shape: const StadiumBorder(
                      side: BorderSide(color: ImmersiveGlass.border)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const UiIcon(UiIcons.refreshCw,
                        size: 18, color: ImmersiveGlass.text),
                    const SizedBox(width: UiSpacing.sm),
                    Flexible(
                      child: Text(
                        act.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.label.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ImmersiveGlass.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
