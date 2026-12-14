import 'dart:typed_data';
import '../i18n/text_scope.dart';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../config/upload_limits.dart';
import '../widgets/icons/icons.dart';
import '../widgets/ui_field.dart';
import '../widgets/ui_spinner.dart';
import '../widgets/uploaded_document_page.dart';

// ─── One business-document upload slot ────────────────────────────────────────
//
// A tap target per configured document type: empty it invites a pick, filled it
// shows a thumbnail of what was actually picked plus a remove button. Showing
// the file back matters — it's the only way a user catches "wrong photo from
// the camera roll" before submitting.
//
// PDFs get a document tile instead of a thumbnail (the SDK ships no PDF
// renderer). Mirrors the web SDK's BusinessDocumentSlot.

class BusinessDocumentSlot extends StatelessWidget {
  final String label;

  /// Guidance the organisation wrote: which document, and what it has to show.
  /// Optional because the business-documents step names a fixed catalogue the
  /// applicant already recognises; a supporting document is whatever the org
  /// called it, so this is often the only thing that makes it findable.
  final String? description;
  final bool required;
  final String? fileName;

  /// Bytes of the picked file, kept for the thumbnail. Null for PDFs or when
  /// nothing has been picked yet.
  final Uint8List? previewBytes;

  /// Local temp path of the picked image — the record-persisted fallback that
  /// survives leaving the step after [previewBytes] (screen state) is gone.
  final String? previewPath;
  final bool isPdf;

  /// The upload's media id: a restored upload (a resumed session, no bytes
  /// and no path) has its file fetched back by it for the page.
  final String? mediaId;

  final bool uploading;
  final String? error;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  /// The slot sits inside a card that already names the document, so it drops
  /// the title, the "Optional" pill and the guidance rather than saying them
  /// twice.
  final bool compact;

  const BusinessDocumentSlot({
    super.key,
    required this.label,
    required this.required,
    this.description,
    required this.fileName,
    required this.uploading,
    this.previewBytes,
    this.previewPath,
    this.mediaId,
    this.isPdf = false,
    this.error,
    this.onTap,
    this.onRemove,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final done = fileName != null && !uploading;
    final hasError = error != null;

    // The chip intro's soft surface (2026-12-02): no dashed outline. EMPTY
    // is a soft tap target with the upload glyph in a round tinted tile, the
    // label with a red * and the shared upload hint; FILLED shows the file's
    // preview/name, the slot label beneath, Replace, and remove. Inside a
    // card (compact) the surface is the page colour; on the page it is the
    // soft card colour. An error still rings it in red.
    final surface = compact ? colors.background : colors.surfaceSoft;
    final corner = BorderRadius.circular(UiRadius.md);
    final ring = hasError ? Border.all(color: UiColors.error) : null;
    final Widget inner;
    if (done) {
      inner = Container(
        padding: const EdgeInsets.all(UiSpacing.md),
        decoration: BoxDecoration(
          color: surface,
          border: ring,
          borderRadius: corner,
        ),
        // The file as the shared ticked page (uploaded_document_page.dart),
        // its name and the slot's label beside it, and Replace and remove
        // under those, so a 114-tall page never squeezes the name in a
        // compact card on a narrow phone.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UploadedDocumentPage(
              // A tap on the picture opens it in the viewer; the rest of the
              // row still re-picks. Screen-state bytes first, else the
              // record-persisted temp path (the step was left and re-entered).
              bytes: isPdf ? null : previewBytes,
              path: isPdf || previewBytes != null ? null : previewPath,
              mediaId: mediaId,
              isPdf: isPdf,
              label: label,
              ringColor: surface,
            ),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileName!,
                    style: text.label.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style:
                          text.bodySmall.copyWith(color: colors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: UiSpacing.xs),
                  Row(
                    children: [
                      // Whole-row tap re-picks too; the explicit label
                      // matches web.
                      Flexible(
                        child: Text(
                          context
                              .verificationText('business.documents.replace'),
                          style: text.bodySmall.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (onRemove != null) ...[
                        const SizedBox(width: UiSpacing.xs),
                        IconButton(
                          onPressed: onRemove,
                          visualDensity: VisualDensity.compact,
                          tooltip: context.verificationText(
                              'business.documents.removeNamed',
                              vars: {'document': label}),
                          icon: UiIcon(UiIcons.x,
                              size: 18, color: colors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      inner = Container(
        padding: const EdgeInsets.all(UiSpacing.md),
        decoration:
            BoxDecoration(color: surface, border: ring, borderRadius: corner),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0x24 / 255),
                shape: BoxShape.circle,
              ),
              child: uploading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: UiSpinner(strokeWidth: 2, color: colors.primary),
                    )
                  : UiIcon(UiIcons.upload, size: 20, color: colors.primary),
            ),
            const SizedBox(width: UiSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        compact
                            ? context.verificationText(
                                'business.documents.uploadNamed',
                                vars: {
                                    // English reads the name mid-sentence.
                                    'document': context.flowLanguage == 'en'
                                        ? label.toLowerCase()
                                        : label,
                                  })
                            : label,
                        style: text.heading3.copyWith(color: colors.textDark),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // The forms' convention: a required document's title is
                      // plain, an optional one carries the pill. Never an
                      // asterisk.
                      if (!required && !compact)
                        UiOptionalTag(
                            context.verificationText('business.optional')),
                    ],
                  ),
                  if (description != null && !uploading && !compact) ...[
                    const SizedBox(height: 2),
                    Text(
                      description!,
                      style: text.bodySmall.copyWith(
                          color: colors.textDark.withValues(alpha: 0.75)),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    uploading
                        ? context
                            .verificationText('business.documents.uploading')
                        : context.verificationText(kUploadHintKey),
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 0 : UiSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: uploading ? null : onTap,
              borderRadius: corner,
              highlightColor: colors.primary.withValues(alpha: 0x14 / 255),
              splashColor: Colors.transparent,
              child: inner,
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: UiSpacing.xs),
            Text(error!, style: text.bodySmall.copyWith(color: UiColors.error)),
          ],
        ],
      ),
    );
  }
}
