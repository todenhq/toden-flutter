import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../config/document_card_geometry.dart';
import '../config/theme.dart';
import '../config/card_turn.dart' show flickMirrorsTurn;
import 'card_turn.dart';
import 'document_card.dart';
import 'document_review_side.dart';
import 'document_viewer.dart';
import 'icons/icons.dart';
import 'side_tabs.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn;

// ─── Document review ──────────────────────────────────────────────────────────
//
// What the user sees once their document is captured.
//
// ONE card (document_card.dart) at the column's width: the picture in the
// document's own shape with a real card's corners and the selfie camera's
// ring. A two-sided document has a Front / Back tab above it (side_tabs.dart);
// choosing a side turns the card over to it, as the scan's sample card turns
// over (card_turn.dart), and a sideways swipe on the card does the same. A
// one-sided document keeps its plain caption. The retake under the card
// retakes the side shown, and says which ("Retake back"). Tapping the card
// opens the viewer (document_viewer.dart) on that side, both sides to hand.
//
// A side the capture check has doubts about ([problemSides]) has a dot on its
// tab, and the card opens on it.
//
// The action bar is PINNED to the bottom, so Continue is visible however tall
// the content gets (people once did not realise there was anything left to do
// when it fell below the fold); a short screen narrows the card first
// (config/document_card_geometry.dart reviewCardWidth).
//
// The web and React Native SDKs lay the review out the same way.

/// The Front and Back tabs.
const kDocumentReviewFrontKey = ValueKey('kyc.review.front');
const kDocumentReviewBackKey = ValueKey('kyc.review.back');

/// The one card, whichever side it shows.
const kDocumentReviewCardKey = ValueKey('kyc.review.card');
const kDocumentReviewRetakeKey = ValueKey('kyc.review.retake');
const kDocumentReviewFooterKey = ValueKey('kyc.review.footer');
const kDocumentReviewZoomKey = ValueKey('kyc.review.zoom');

class DocumentReview extends StatefulWidget {
  final Uint8List front;
  final Uint8List? back;

  /// Document aspect: the card's shape.
  final double aspect;

  /// Uploading — dims the card and disables retake.
  final bool isBusy;

  final VoidCallback? onRetakeFront;
  final VoidCallback? onRetakeBack;

  /// Painted over the card while busy (the upload loader).
  final Widget? busyOverlay;

  /// Errors, retry notices and the Continue button — pinned below the card.
  final Widget footer;

  /// The workflow turned the camera off (`documentCaptureMethodsFor(config)
  /// .uploadOnly`): the photos were picked, not taken, so the screen says
  /// "added" and "Replace" rather than "captured" and "Retake". False
  /// keeps the camera wording exactly.
  final bool uploadOnly;

  /// The sides (`front`, `back`) the capture check has doubts about: their
  /// tabs carry a dot and the card opens on one of them.
  final Set<String> problemSides;

  const DocumentReview({
    super.key,
    required this.front,
    this.back,
    required this.aspect,
    required this.isBusy,
    required this.footer,
    this.onRetakeFront,
    this.onRetakeBack,
    this.busyOverlay,
    this.uploadOnly = false,
    this.problemSides = const {},
  });

  @override
  State<DocumentReview> createState() => _DocumentReviewState();
}

class _DocumentReviewState extends State<DocumentReview>
    with SingleTickerProviderStateMixin {
  /// The side chosen: 0 the front, 1 the back. The card turns towards it.
  late int _side = _preferredSide();

  /// How far the card has turned, in half turns.
  late final AnimationController _turn;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(
      vsync: this,
      upperBound: 1,
      value: _side.toDouble(),
    );
  }

  bool get _twoSided => widget.back != null;

  /// The back when only the back has a problem; otherwise the front.
  int _preferredSide() => widget.back != null &&
          widget.problemSides.contains('back') &&
          !widget.problemSides.contains('front')
      ? 1
      : 0;

  @override
  void didUpdateWidget(DocumentReview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_twoSided && _side != 0) {
      _side = 0;
      _turn.value = 0;
    } else if (!_sameSet(oldWidget.problemSides, widget.problemSides) &&
        !widget.problemSides.contains(_sideId(_side))) {
      // The check came back after the review was shown: turn to the side it
      // has doubts about, so the person sees what the notice means.
      final preferred = _preferredSide();
      if (preferred != _side) _select(preferred, feedback: false);
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  static String _sideId(int side) => side == 1 ? 'back' : 'front';

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  /// The card turns the other way round from a tab's turn (a flick going
  /// the other way). Changed only between turns, so a turn never jumps.
  bool _mirrored = false;

  /// [fingerLeft]: a flick chose the side, and the card follows the finger.
  /// Null: a tab (or the check) chose it, and the card turns as the scan's
  /// sample card does.
  void _select(int side, {bool feedback = true, bool? fingerLeft}) {
    if (side == _side || (side == 1 && !_twoSided)) return;
    if (feedback) HapticFeedback.selectionClick();
    setState(() {
      if (!_turn.isAnimating) {
        _mirrored = fingerLeft != null &&
            flickMirrorsTurn(from: _side, to: side, fingerLeft: fingerLeft);
      }
      _side = side;
    });
    turnCardTo(_turn, side, still: MediaQuery.disableAnimationsOf(context));
  }

  /// A sideways flick on the card: towards the start of the line shows the
  /// next side (the back), towards the end the one before, as pages turn,
  /// and the card turns the way the finger went.
  void _swiped(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < _kSwipeVelocity) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final towardsStart = rtl ? v > 0 : v < 0;
    _select(towardsStart ? 1 : 0, fingerLeft: v < 0);
  }

  List<ReviewSide> _sides(TextFn t) {
    final upload = widget.uploadOnly;
    final two = _twoSided;
    String action(String side) => !two
        ? t(upload ? 'uploadDocument.replace' : 'common.retake')
        : upload
            ? t(side == 'back'
                ? 'uploadDocument.replaceBack'
                : 'uploadDocument.replaceFront')
            : t(side == 'back'
                ? 'uploadDocument.review.retakeBack'
                : 'uploadDocument.review.retakeFront');
    return [
      ReviewSide(
        id: 'front',
        label: t('uploadDocument.review.front'),
        bytes: widget.front,
        onRetake: widget.onRetakeFront,
        retakeLabel: action('front'),
        replaces: upload,
        viewLabel: t('uploadDocument.sides.viewFront'),
      ),
      if (widget.back != null)
        ReviewSide(
          id: 'back',
          label: t('uploadDocument.review.back'),
          bytes: widget.back!,
          onRetake: widget.onRetakeBack,
          retakeLabel: action('back'),
          replaces: upload,
          viewLabel: t('uploadDocument.sides.viewBack'),
        ),
    ];
  }

  void _open(List<ReviewSide> sides) {
    openDocumentViewer(
      context,
      key: kDocumentReviewZoomKey,
      initial: _side,
      pages: [
        for (final side in sides)
          side.asViewerPage(aspect: widget.aspect, isBusy: widget.isBusy),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final sides = _sides(t);
    final twoSided = sides.length > 1;
    final side = sides[_side.clamp(0, sides.length - 1)];
    final colors = context.myazaColors;
    final text = context.myazaText;

    final Widget header = twoSided
        ? Center(
            child: SideTabs(
              name: t('uploadDocument.viewer.sides'),
              labels: [for (final s in sides) s.label],
              keys: const [kDocumentReviewFrontKey, kDocumentReviewBackKey],
              selected: _side,
              onSelect: _select,
              flagged: {
                for (var i = 0; i < sides.length; i++)
                  if (widget.problemSides.contains(sides[i].id)) i,
              },
              flaggedName: (side) =>
                  t('uploadDocument.review.sideProblem', vars: {'side': side}),
            ),
          )
        : Padding(
            // In line with the card, inside its ring.
            padding:
                const EdgeInsetsDirectional.only(start: kCardRingReach + 2),
            child: Text(
              side.label,
              style: text.bodySmall.copyWith(
                fontSize: 12,
                color: colors.textSecondary,
                fontWeight: FontWeight.w500,
                height: 16 / 12,
              ),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Says the capture is COMPLETE — the thing users were scrolling to
        // find out.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: UiColors.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const UiIcon(UiIcons.check,
                  size: 13, color: UiColors.success),
            ),
            const SizedBox(width: UiSpacing.xs),
            Text(
              t(widget.uploadOnly
                  ? (twoSided
                      ? 'uploadDocument.review.bothAdded'
                      : 'uploadDocument.review.photoAdded')
                  : (twoSided
                      ? 'uploadDocument.review.bothCaptured'
                      : 'uploadDocument.review.photoCaptured')),
              style: text.bodySmall.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: UiSpacing.md),

        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            final width = reviewCardWidth(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              aspect: widget.aspect,
            );
            final card = DocumentCard(
              key: kDocumentReviewCardKey,
              image: MemoryImage(sides.first.bytes),
              back: twoSided ? MemoryImage(sides[1].bytes) : null,
              turn: twoSided ? _turn : null,
              turnMirrored: _mirrored,
              aspect: widget.aspect,
              semanticLabel: sides.first.viewLabel,
              backSemanticLabel: twoSided ? sides[1].viewLabel : null,
              onOpen: () => _open(sides),
              overlay: widget.busyOverlay,
            );
            return SingleChildScrollView(
              // Top-aligned: the picture is what the user checks first, so it
              // sits where the eye lands rather than floating in the middle
              // of the screen. Scrolls when it does not fit.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: UiSpacing.sm + 4),
                  Center(
                    child: SizedBox(
                      width: width,
                      child: twoSided
                          ? GestureDetector(
                              onHorizontalDragEnd: _swiped,
                              child: card,
                            )
                          : card,
                    ),
                  ),
                  const SizedBox(height: UiSpacing.xs),
                  Center(
                    child: ReviewRetakeButton(
                      key: kDocumentReviewRetakeKey,
                      side: side,
                      isBusy: widget.isBusy,
                    ),
                  ),
                  const SizedBox(height: UiSpacing.xs),
                  Text(
                    t('uploadDocument.review.tapToEnlarge'),
                    style: text.bodySmall.copyWith(color: colors.textMuted),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }),
        ),

        // Pinned: the action can never end up below the fold — and clear of the
        // home indicator, which the sheet's full-viewport branch does NOT pad
        // for (it expects each screen to carry its own bottom inset).
        //
        // Read from the view rather than MediaQuery.of: an ancestor
        // removePadding reduces viewPadding too, so the inset would come back
        // as zero and the button would sit on the indicator.
        Padding(
          key: kDocumentReviewFooterKey,
          padding: EdgeInsets.only(
            top: UiSpacing.md,
            bottom:
                MediaQueryData.fromView(View.of(context)).viewPadding.bottom +
                    UiSpacing.sm,
          ),
          child: widget.footer,
        ),
      ],
    );
  }
}

/// A sideways flick this fast (points a second) turns the card.
const double _kSwipeVelocity = 250;
