import 'package:flutter/material.dart';

import '../config/document_capture_check.dart';
import '../config/theme.dart';
import 'ui_button.dart';
import 'icons/icons.dart';
import '../i18n/text_scope.dart';

// ─── "Check your photos", on the document review ──────────────────────────────
//
// Takes Continue's place in the review footer when the server's capture check
// could not read a side (see config/document_capture_check.dart): one retake per
// side at fault, then "Continue anyway", because a face or barcode detector
// can miss. A cut-off document offers the retake alone: the verification
// would fail it. A document from another country offers "Change country"
// first (when the flow lets the applicant pick one) and the retake beside it,
// never a way through: the verification would decline it.
//
// Shaped like UiAlert's warning, but inked for contrast. Bright amber text on
// the pale amber ground measures about 1.5:1, and these lines are instructions
// the applicant has to act on, so the light ground takes a dark amber instead.
// The dark ground already clears AA with the bright amber.

const kCaptureCheckNoticeKey = ValueKey('kyc.capture-check.notice');

/// Amber-800: the ink the upload retry line on this screen already uses.
const Color _kInkOnLightGround = Color(0xFF92400E);

/// The notice's text and icon colour. Read off the ground it sits on rather
/// than the theme's brightness, so it follows whichever scheme is painted.
Color captureNoticeInk(UiColorScheme colors) =>
    colors.warningBg.computeLuminance() > 0.5
        ? _kInkOnLightGround
        : UiColors.warning;

class DocumentCaptureCheckNotice extends StatelessWidget {
  final List<CaptureProblem> problems;

  /// The photos were picked, not taken: the buttons say "Replace".
  final bool uploadOnly;

  /// Retake [side] (`front` | `back`).
  final void Function(String side) onRetake;

  /// Advance with the photos as they are.
  final VoidCallback onContinueAnyway;

  /// The picked country's name, for a document issued somewhere else.
  final String country;

  /// Back to where the country is picked. Null when the flow locks the
  /// country: a document from elsewhere is then offered the retake alone.
  final VoidCallback? onChangeCountry;

  const DocumentCaptureCheckNotice({
    super.key,
    required this.problems,
    required this.uploadOnly,
    required this.onRetake,
    required this.onContinueAnyway,
    this.country = '',
    this.onChangeCountry,
  });

  @override
  Widget build(BuildContext context) {
    final sides = captureProblemSides(problems);
    // Another document or another country fixes it, not a retake, so the
    // country takes the one primary action when it can be changed.
    final changeCountry =
        isWrongCountry(problems) ? onChangeCountry : null;

    Widget retake(String side, {required bool primary}) {
      final label = captureRetakeLabel(side, uploadOnly: uploadOnly);
      const icon = UiIcon(UiIcons.rotateCcw);
      // One primary action: the first retake. The rest stay secondary.
      return primary
          ? UiButton(
              label: label, onPressed: () => onRetake(side), leadingIcon: icon)
          : UiButton.outline(
              label: label, onPressed: () => onRetake(side), leadingIcon: icon);
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Notice(problems: problems, country: country),
        const SizedBox(height: UiSpacing.md),
        if (changeCountry != null) ...[
          UiButton(
            label: kCaptureCheckChangeCountry,
            onPressed: changeCountry,
            leadingIcon: const UiIcon(UiIcons.globe),
          ),
          const SizedBox(height: UiSpacing.sm),
        ],
        // Two retakes share a row: the footer is pinned under the photos, and
        // every stacked button is height taken from them.
        if (sides.length == 1)
          retake(sides.first, primary: changeCountry == null)
        else if (sides.length > 1)
          Row(
            children: [
              for (var i = 0; i < sides.length; i++) ...[
                if (i > 0) const SizedBox(width: UiSpacing.sm),
                Expanded(
                    child: retake(sides[i],
                        primary: i == 0 && changeCountry == null)),
              ],
            ],
          ),
        if (canContinueAnyway(problems)) ...[
          const SizedBox(height: UiSpacing.sm),
          UiButton.outline(
            label: context.verificationText('common.continueAnyway'),
            onPressed: onContinueAnyway,
            leadingIcon: const UiIcon(UiIcons.arrowRight),
          ),
        ],
      ],
    );

    // A short fade so Continue turning into a notice reads as a response to
    // the tap rather than a jump. Skipped outright under reduced motion.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return KeyedSubtree(key: kCaptureCheckNoticeKey, child: content);
    }
    return TweenAnimationBuilder<double>(
      key: kCaptureCheckNoticeKey,
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: content,
    );
  }
}

class _Notice extends StatelessWidget {
  final List<CaptureProblem> problems;
  final String country;

  const _Notice({required this.problems, required this.country});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final ink = captureNoticeInk(colors);
    // The same kind on two sides is one instruction, said once.
    final lines = {
      for (final p in problems) captureProblemMessage(p.kind, country: country)
    };

    // Announced as it appears: the applicant pressed Continue and is waiting
    // to hear what happened.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        decoration: BoxDecoration(
          color: colors.warningBg,
          borderRadius: BorderRadius.circular(UiRadius.sm),
          border: Border.all(color: UiColors.warning.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.hardEdge,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: UiColors.warning),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: UiSpacing.md,
                    vertical: UiSpacing.sm + 2,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UiIcon(UiIcons.triangleAlert, size: 18, color: ink),
                      const SizedBox(width: UiSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(context.verificationText('uploadDocument.check.title'),
                                style: text.label.copyWith(color: ink)),
                            for (final line in lines) ...[
                              const SizedBox(height: UiSpacing.xs),
                              Text(line,
                                  style: text.bodySmall.copyWith(color: ink)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
