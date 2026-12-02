import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';
import '../i18n/text_scope.dart';

// ─── The pieces of a supporting-document card ────────────────────────────────
//
// Split out of the card itself only for the file-length rule; they are that
// card's own furniture and nothing else builds them.

/// The chip intro's round tinted tile (2026-12-02): a document glyph, its
/// place on a small badge when there are several, and a green check once it
/// is provided, so the state reads without the number.
class DocumentMarker extends StatelessWidget {
  const DocumentMarker({
    super.key,
    required this.done,
    required this.position,
    required this.total,
  });

  final bool done;
  final int position;
  final int total;

  @override
  Widget build(BuildContext context) => SheetTile(
        icon: done ? UiIcons.badgeCheck : UiIcons.fileText,
        success: done,
        badge: !done && total > 1 ? SheetNumberBadge(number: position) : null,
      );
}

/// Required or optional, in a word as well as a colour.
class DocumentStatePill extends StatelessWidget {
  const DocumentStatePill({super.key, required this.required});

  final bool required;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: required ? colors.errorBg : colors.background,
        borderRadius: BorderRadius.circular(UiRadius.full),
      ),
      child: Text(
        context.verificationText(required
            ? 'supportingDocuments.card.required'
            : 'supportingDocuments.card.optional'),
        style: text.bodySmall.copyWith(
          color: required ? UiColors.error : colors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// What the server will take off this document, named as the author named it.
class DocumentReads extends StatelessWidget {
  const DocumentReads({super.key, required this.reads});

  final List<String> reads;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(UiSpacing.sm + 4),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(UiRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sentence case, as the chip intro's labels (2026-12-02).
          Text(
            context.verificationText('supportingDocuments.card.reads'),
            style: text.bodySmall.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: UiSpacing.sm),
          Wrap(
            spacing: UiSpacing.xs + 2,
            runSpacing: UiSpacing.xs + 2,
            children: [
              for (final read in reads)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: UiSpacing.sm + 2,
                    vertical: 4,
                  ),
                  // Tinted chips (2026-12-02).
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: SheetTint.note),
                    borderRadius: BorderRadius.circular(UiRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UiIcon(UiIcons.check, size: 12, color: colors.primary),
                      const SizedBox(width: 4),
                      Text(
                        read,
                        style: text.bodySmall.copyWith(color: colors.textDark, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
