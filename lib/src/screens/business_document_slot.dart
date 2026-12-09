import 'dart:typed_data';
import '../i18n/text_scope.dart';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../config/upload_limits.dart';
import '../widgets/document_thumb.dart';
import '../widgets/icons/icons.dart';
import '../widgets/ui_spinner.dart';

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

  final bool uploading;
  final String? error;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  /// The slot sits inside a card that already names the document, so it drops
  /// the title, the asterisk and the guidance rather than saying them twice.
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
        child: Row(
          children: [
            _Leading(
              label: label,
              done: done,
              uploading: uploading,
              previewBytes: previewBytes,
              previewPath: previewPath,
              isPdf: isPdf,
            ),
            const SizedBox(width: UiSpacing.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileName!,
                    style: text.label.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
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
                ],
              ),
            ),
            // Breathing room so a truncated file name never crowds the CTA.
            const SizedBox(width: UiSpacing.sm + 4),
            // Whole-row tap re-picks too; the explicit label matches web.
            Text(
              context.verificationText('business.documents.replace'),
              style: text.bodySmall.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (onRemove != null)
              IconButton(
                onPressed: onRemove,
                visualDensity: VisualDensity.compact,
                tooltip: context.verificationText(
                    'business.documents.removeNamed',
                    vars: {'document': label}),
                icon: UiIcon(UiIcons.x, size: 18, color: colors.textSecondary),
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
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: compact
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
                      ),
                      if (required && !compact)
                        TextSpan(
                          text: ' *',
                          style: text.heading3.copyWith(color: UiColors.error),
                        ),
                    ]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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

class _Leading extends StatelessWidget {
  final String label;
  final bool done;
  final bool uploading;
  final Uint8List? previewBytes;
  final String? previewPath;
  final bool isPdf;

  const _Leading({
    required this.label,
    required this.done,
    required this.uploading,
    required this.previewBytes,
    required this.previewPath,
    required this.isPdf,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    // Web parity: UploadedFileThumb is h-12 w-12 rounded-lg (48 / radius 8).
    const size = 48.0;

    if (uploading) {
      return const SizedBox(
        width: size,
        height: size,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: UiSpinner(strokeWidth: 2),
          ),
        ),
      );
    }

    // The picture as a small document card: a tap opens it in the viewer,
    // the rest of the row still re-picks. A picker can hand back bytes
    // Flutter can't decode (HEIC on some devices), and the OS may purge the
    // temp file: either falls back to a tile rather than throwing in build.
    if (done && previewBytes != null) {
      return DocumentThumb(
        bytes: previewBytes,
        label: label,
        size: size,
        fallback: _Tile(icon: UiIcons.fileText, colors: colors),
      );
    }

    // Screen-state bytes are gone (the step was left and re-entered) — the
    // record-persisted temp path still renders the same thumbnail.
    if (done && previewPath != null) {
      return DocumentThumb(
        path: previewPath,
        label: label,
        size: size,
        fallback: _Tile(icon: UiIcons.check, colors: colors, tinted: true),
      );
    }

    return _Tile(
      icon: done ? (isPdf ? UiIcons.fileText : UiIcons.check) : UiIcons.upload,
      colors: colors,
      tinted: done,
    );
  }
}

class _Tile extends StatelessWidget {
  final UiIconData icon;
  final UiColorScheme colors;
  final bool tinted;

  const _Tile({required this.icon, required this.colors, this.tinted = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: tinted ? colors.primary100 : colors.backgroundSecondary,
        borderRadius: BorderRadius.circular(UiRadius.sm),
      ),
      child: UiIcon(icon,
          size: 20, color: tinted ? colors.primary : colors.textSecondary),
    );
  }
}
