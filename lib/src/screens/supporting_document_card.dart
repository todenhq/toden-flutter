import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../i18n/text_scope.dart';

import '../config/signature.dart';
import '../config/supporting_documents.dart';
import '../config/theme.dart';
import '../widgets/signature_preview.dart';
import '../widgets/ui_field.dart';
import '../widgets/supporting_document_parts.dart';
import '../widgets/uploaded_document_card.dart';
import 'proof_of_address_parts.dart';
import '../config/upload_limits.dart';
import 'supporting_document_signature.dart';

// ─── One requested supporting document ───────────────────────────────────────
//
// What it is, what it is being taken FOR, and the upload that satisfies it.
//
// The middle part is the point. A supporting document is whatever the
// organisation named it, so an upload slot with a title on it tells the
// applicant almost nothing; naming the values that will be read off it says
// what the document is actually for, and is the honest thing to show somebody
// before they hand over a bank statement.
//
// MIRRORS the web SDK's SupportingDocumentCard. Keep the two in step.

class SupportingDocumentCard extends StatefulWidget {
  const SupportingDocumentCard({
    super.key,
    required this.position,
    required this.total,
    required this.label,
    required this.description,
    required this.required,
    required this.reads,
    required this.fileName,
    required this.uploading,
    this.previewBytes,
    this.previewPath,
    this.mediaId,
    this.isPdf = false,
    this.error,
    this.onTap,
    this.onTakePhoto,
    this.onUpload,
    this.onRemove,
    this.capture = SupportingDocumentCapture.upload,
    this.drawn = false,
    this.onSign,
    this.sampleAction,
    this.pending,
  });

  /// "Use a sample document", in Sandbox (widgets/sample_document_action.dart).
  final Widget? sampleAction;

  /// A camera photo being saved (widgets/photo_saving_preview.dart), shown in
  /// place of the tiles or the file until its upload lands.
  final Widget? pending;

  /// How it is provided: a file, a signature drawn on screen, or either.
  final SupportingDocumentCapture capture;

  /// The provided document was signed on screen.
  final bool drawn;
  final ValueChanged<SignatureDrawing>? onSign;

  /// 1-based, so the list reads as a checklist rather than a pile.
  final int position;
  final int total;
  final String label;

  /// Guidance the organisation wrote: which document, and what it has to show.
  final String? description;
  final bool required;

  /// The named values the server will read off it, in the author's words.
  final List<String> reads;

  final String? fileName;
  final Uint8List? previewBytes;
  final String? previewPath;

  /// The upload's media id. A restored upload (a resumed session) has no
  /// bytes: its file, or the saved signature's PNG, is fetched back by it.
  final String? mediaId;
  final bool isPdf;
  final bool uploading;
  final String? error;
  final VoidCallback? onTap;

  /// "Take a photo": the SDK's own camera, as proof of address. Default onTap.
  final VoidCallback? onTakePhoto;

  /// "Upload": the photo library or the files app, never the camera. Default onTap.
  final VoidCallback? onUpload;
  final VoidCallback? onRemove;

  @override
  State<SupportingDocumentCard> createState() => _SupportingDocumentCardState();
}

class _SupportingDocumentCardState extends State<SupportingDocumentCard> {
  // Where the workflow offers both, the pad comes first: it is the shorter way.
  bool _uploadInstead = false;

  // What was signed, kept so it can be shown once saved and reopened by Edit.
  // It lives only as long as this screen: a resumed session shows the saved
  // PNG fetched back by the media id instead (the pen mark if it cannot).
  SignatureDrawing? _signed;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final position = widget.position;
    final total = widget.total;
    final label = widget.label;
    final description = widget.description;
    final required = widget.required;
    final reads = widget.reads;
    final fileName = widget.fileName;
    final uploading = widget.uploading;
    final error = widget.error;
    final capture = widget.capture;
    final done = fileName != null && !uploading;
    final both = capture == SupportingDocumentCapture.drawOrUpload;
    final signing = (capture == SupportingDocumentCapture.draw || both) &&
        !_uploadInstead &&
        fileName == null &&
        widget.onSign != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: UiSpacing.md),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // The chip intro's soft card (2026-12-02): no border, the wells
          // inside it in the page colour. Its state is the tile's (a green
          // check), so the card itself stays one colour.
          color: colors.surfaceSoft,
          borderRadius: BorderRadius.circular(UiRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(UiSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DocumentMarker(
                          done: done, position: position, total: total),
                      const SizedBox(width: UiSpacing.md),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                style: text.heading3
                                    .copyWith(color: colors.textDark),
                              ),
                              if (description != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  description,
                                  style: text.bodySmall
                                      .copyWith(color: colors.textSecondary),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      // The forms' convention: a required document is plain,
                      // an optional one carries the "Optional" pill.
                      if (!required) ...[
                        const SizedBox(width: UiSpacing.sm),
                        UiOptionalTag(context
                            .verificationText('supportingDocuments.card.optional')),
                      ],
                    ],
                  ),
                  if (reads.isNotEmpty) ...[
                    const SizedBox(height: UiSpacing.sm + 4),
                    DocumentReads(reads: reads),
                  ],
                ],
              ),
            ),
            Divider(height: 0.5, thickness: 0.5, color: colors.border),
            Padding(
              padding: const EdgeInsets.all(UiSpacing.sm + 4),
              child: signing
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SupportingDocumentSignature(
                          label: label,
                          saving: uploading,
                          initial: _signed,
                          onSave: (drawing) {
                            setState(() => _signed = drawing);
                            widget.onSign!(drawing);
                          },
                          onUploadInstead: both
                              ? () => setState(() => _uploadInstead = true)
                              : null,
                        ),
                        // The pad offers the sample signature too (user,
                        // 2026-12-12), as the upload side does.
                        if (widget.sampleAction != null) widget.sampleAction!,
                        if (error != null) ...[
                          const SizedBox(height: UiSpacing.sm),
                          Text(error,
                              style: text.bodySmall
                                  .copyWith(color: UiColors.error)),
                        ],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.pending != null)
                          widget.pending!
                        else if (widget.drawn && done) ...[
                          SignedSignatureRow(
                            drawing: _signed,
                            mediaId: widget.mediaId,
                            label: label,
                            // Edit reopens the pad with the signature in it.
                            onEdit: widget.onRemove,
                            onRemove: () {
                              setState(() => _signed = null);
                              widget.onRemove?.call();
                            },
                          ),
                          if (error != null) ...[
                            const SizedBox(height: UiSpacing.sm),
                            Text(error,
                                style: text.bodySmall
                                    .copyWith(color: UiColors.error)),
                          ],
                        ] else if (fileName == null)
                          // Two ways in, side by side, as proof of address
                          // has them (user, 2026-12-12: "one side should say
                          // take a photo, the other one should say upload").
                          // A camera-only document shows the camera alone, a
                          // file-only one the upload alone, full width
                          // (supportingTileCapture).
                          _EmptyTiles(
                            capture: widget.capture,
                            uploading: uploading,
                            onCamera: widget.onTakePhoto ?? widget.onTap,
                            onFile: widget.onUpload ?? widget.onTap,
                          )
                        else
                          // Proof of address's own uploaded card
                          // (widgets/uploaded_document_card; user,
                          // 2026-12-12: "the preview should look like the
                          // preview from POA"): the ticked page, the file's
                          // name, the document under it, Replace and Remove
                          // as its foot. On the card's soft surface it takes
                          // the page colour.
                          UploadedDocumentCard(
                            fileName: fileName,
                            label: label,
                            previewBytes: widget.previewBytes,
                            previewPath: widget.previewPath,
                            mediaId: widget.mediaId,
                            isPdf: widget.isPdf,
                            detail: Text(label),
                            removeLabel: context.verificationText(
                                'supportingDocuments.signature.removeLabel',
                                vars: {'document': label}),
                            onReplace: widget.onTap ?? () {},
                            onRemove: widget.onRemove ?? () {},
                            surface: colors.background,
                          ),
                        // Sandbox only: a sample in place of a file.
                        if (fileName == null && widget.sampleAction != null)
                          widget.sampleAction!,
                        if (both && _uploadInstead && fileName == null)
                          TextButton(
                            onPressed: uploading
                                ? null
                                : () => setState(() => _uploadInstead = false),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: colors.primary,
                            ),
                            child: Text(context.verificationText(
                                'supportingDocuments.signature.drawInstead')),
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

/// The empty card's two tiles and, under both, what the upload takes.
class _EmptyTiles extends StatelessWidget {
  const _EmptyTiles({
    required this.capture,
    required this.uploading,
    required this.onCamera,
    required this.onFile,
  });

  final SupportingDocumentCapture capture;
  final bool uploading;
  final VoidCallback? onCamera;
  final VoidCallback? onFile;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PoaUploadActions(
          capture: supportingTileCapture(capture),
          uploading: uploading,
          uploadingLabel: t('business.documents.uploading'),
          onCamera: onCamera ?? () {},
          onFile: onFile ?? () {},
        ),
        if (!uploading && capture != SupportingDocumentCapture.camera) ...[
          const SizedBox(height: UiSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: UiSpacing.xs),
            child: Text(
              t(kUploadHintKey),
              style: context.myazaText.bodySmall
                  .copyWith(color: context.myazaColors.textSecondary),
            ),
          ),
        ],
      ],
    );
  }
}
