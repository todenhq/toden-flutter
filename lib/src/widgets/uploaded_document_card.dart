import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'uploaded_document_page.dart';

// ─── An uploaded document, as proof of address shows it ──────────────────────
//
// The person's own document as the small ticked page (uploaded_document_page;
// tap a photo to see it larger; a restored upload's file is fetched back by
// its media id), "Document uploaded", the file's name and a line saying what
// it is, then Replace and Remove as the card's foot, Remove in the error
// colour. One card for proof of address, the supporting documents and the
// company documents (user, 2026-12-12: "the preview should look like the
// preview from POA"), so the three cannot drift; each step keeps its own words
// under the name and its own actions. The web SDK's
// components/UploadedDocumentCard and RN's twin are the same card.

class UploadedDocumentCard extends StatelessWidget {
  const UploadedDocumentCard({
    super.key,
    required this.fileName,
    required this.label,
    required this.onReplace,
    required this.onRemove,
    this.previewBytes,
    this.previewPath,
    this.isPdf = false,
    this.mediaId,
    this.detail,
    this.semanticLabel,
    this.replaceLabel,
    this.removeLabel,
    this.surface,
  });

  /// The file's name; the document's label when there is none.
  final String? fileName;

  /// What the document is: the viewer's title, and the name when there is no file name.
  final String label;
  final Uint8List? previewBytes;
  final String? previewPath;
  final bool isPdf;

  /// The upload's media id: a restored upload's file is fetched back by it.
  final String? mediaId;

  /// The line under the name: what it is, in the step's own words.
  final Widget? detail;

  /// The page's spoken label.
  final String? semanticLabel;

  /// Spoken names for Replace and Remove, naming the document.
  final String? replaceLabel;
  final String? removeLabel;
  final VoidCallback onReplace;
  final VoidCallback onRemove;

  /// The card's colour, where it sits on the soft surface already.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final name = (fileName?.trim().isNotEmpty ?? false) ? fileName! : label;
    final background = surface ?? colors.surfaceSoft;

    return ClipRRect(
      borderRadius: BorderRadius.circular(UiRadius.lg),
      child: ColoredBox(
        color: background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: UiSpacing.md, vertical: 20),
              child: Row(
                children: [
                  UploadedDocumentPage(
                    bytes: isPdf ? null : previewBytes,
                    path: isPdf ? null : previewPath,
                    mediaId: mediaId,
                    isPdf: isPdf,
                    label: label,
                    semanticLabel: semanticLabel,
                    onReplace: onReplace,
                    replaceLabel: t('proofOfAddress.replace'),
                    ringColor: background,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const UiIcon(UiIcons.badgeCheck,
                                size: 16, color: UiColors.success),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                t('proofOfAddress.uploaded'),
                                style: text.bodySmall.copyWith(
                                  color: UiColors.success,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.heading3.copyWith(color: colors.textDark),
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: 4),
                          DefaultTextStyle.merge(
                            style: text.bodySmall
                                .copyWith(color: colors.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: detail!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.border),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Action(
                      icon: UiIcons.rotateCcw,
                      label: t('proofOfAddress.replace'),
                      semanticLabel: replaceLabel,
                      onTap: onReplace,
                    ),
                  ),
                  VerticalDivider(
                      width: 0.5, thickness: 0.5, color: colors.border),
                  Expanded(
                    child: _Action(
                      icon: UiIcons.x,
                      label: t('proofOfAddress.remove'),
                      semanticLabel: removeLabel,
                      danger: true,
                      onTap: onRemove,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One half of the card's foot: Replace in the brand's colour, Remove in the
/// error colour, each 52pt tall.
class _Action extends StatelessWidget {
  final UiIconData icon;
  final String label;
  final String? semanticLabel;
  final bool danger;
  final VoidCallback onTap;

  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final tint = danger ? UiColors.error : colors.primary;
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          highlightColor: danger
              ? colors.errorBg
              : colors.primary.withValues(alpha: 0x14 / 255),
          splashColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                UiIcon(icon, size: 16, color: tint),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: text.bodyMedium
                        .copyWith(color: tint, fontWeight: FontWeight.w600),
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
