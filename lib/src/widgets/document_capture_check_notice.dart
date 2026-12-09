import 'package:flutter/material.dart';

import '../config/document_capture_check.dart';
import '../config/theme.dart';
import 'ui_button.dart';
import 'icons/icons.dart';
import '../i18n/text_scope.dart';

// ─── "Check your photos", on the document review ──────────────────────────────
//
// Takes Continue's place in the review footer when the server's capture check
// found something a retake fixes (see config/document_capture_check.dart): cut
// off, no face, no barcode. One retake per side at fault, then "Continue
// anyway", because a face or barcode detector can miss. A cut-off document
// offers the retake alone: the verification would fail it.
//
// A document from another country is not asked here: it gets its own sheet
// (wrong_country_sheet.dart, user request 2026-12-01).
//
// The warning card is inked for contrast. Bright amber text on the pale amber
// ground measures about 1.5:1, and these lines are instructions the applicant
// has to act on, so the light ground takes a dark amber instead. The dark
// ground already clears AA with the bright amber.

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

  const DocumentCaptureCheckNotice({
    super.key,
    required this.problems,
    required this.uploadOnly,
    required this.onRetake,
    required this.onContinueAnyway,
  });

  @override
  Widget build(BuildContext context) {
    final content = _Problems(
      problems: [
        for (final p in problems)
          if (p.kind != CaptureProblemKind.wrongCountry) p,
      ],
      uploadOnly: uploadOnly,
      onRetake: onRetake,
      onContinueAnyway: onContinueAnyway,
    );

    // A short fade and rise, so Continue turning into a notice reads as a
    // response to the tap rather than a jump. Skipped under reduced motion.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return KeyedSubtree(key: kCaptureCheckNoticeKey, child: content);
    }
    return TweenAnimationBuilder<double>(
      key: kCaptureCheckNoticeKey,
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child),
      ),
      child: content,
    );
  }
}

// ─── Anything a retake fixes ─────────────────────────────────────────────────

class _Problems extends StatelessWidget {
  final List<CaptureProblem> problems;
  final bool uploadOnly;
  final void Function(String side) onRetake;
  final VoidCallback onContinueAnyway;

  const _Problems({
    required this.problems,
    required this.uploadOnly,
    required this.onRetake,
    required this.onContinueAnyway,
  });

  @override
  Widget build(BuildContext context) {
    final sides = captureProblemSides(problems);

    Widget retake(String side, {required bool primary}) {
      final label = captureRetakeLabel(side,
          uploadOnly: uploadOnly, t: context.verificationText);
      const icon = UiIcon(UiIcons.rotateCcw);
      // One primary action: the first retake. The rest stay secondary.
      return primary
          ? UiButton(
              label: label, onPressed: () => onRetake(side), leadingIcon: icon)
          : UiButton.outline(
              label: label, onPressed: () => onRetake(side), leadingIcon: icon);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _WarningCard(problems: problems),
        const SizedBox(height: UiSpacing.md),
        // Two retakes share a row: the footer is pinned under the photos, and
        // every stacked button is height taken from them.
        if (sides.length == 1)
          retake(sides.first, primary: true)
        else if (sides.length > 1)
          Row(
            children: [
              for (var i = 0; i < sides.length; i++) ...[
                if (i > 0) const SizedBox(width: UiSpacing.sm),
                Expanded(child: retake(sides[i], primary: i == 0)),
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
  }
}

class _WarningCard extends StatelessWidget {
  final List<CaptureProblem> problems;

  const _WarningCard({required this.problems});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final ink = captureNoticeInk(colors);
    // The same kind on two sides is one instruction, said once.
    final lines = {
      for (final p in problems)
        captureProblemMessage(p.kind, t: context.verificationText)
    };

    // Announced as it appears: the applicant pressed Continue and is waiting
    // to hear what happened.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(UiSpacing.md - 2),
        decoration: BoxDecoration(
          color: colors.warningBg,
          borderRadius: BorderRadius.circular(UiRadius.md - 2),
          border: Border.all(color: UiColors.warning.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: UiColors.warning.withValues(alpha: 0.2),
                ),
                alignment: Alignment.center,
                child: UiIcon(UiIcons.triangleAlert, size: 16, color: ink),
              ),
            ),
            const SizedBox(width: UiSpacing.sm + 4),
            Expanded(
              child: Padding(
                // Optically centres the title on the 32px chip.
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.verificationText('uploadDocument.check.title'),
                        style: text.label
                            .copyWith(color: ink, fontWeight: FontWeight.w600)),
                    for (final line in lines) ...[
                      const SizedBox(height: UiSpacing.xs + 2),
                      Text(line,
                          style: text.bodyMedium
                              .copyWith(color: ink, fontSize: 13, height: 1.45)),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
