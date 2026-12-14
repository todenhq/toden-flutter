import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/business_application.dart';
import '../config/theme.dart';
import '../config/upload_limits.dart';
import '../i18n/text_scope.dart';
import '../utils/display_file_name.dart';
import 'business_document_thumb.dart' show businessDocumentSizeLabel;
import '../widgets/uploaded_document_card.dart';
import 'proof_of_address_parts.dart';
import '../config/supporting_documents.dart' show documentTileCapture;

// ─── The one upload a business document group needs ──────────────────────────
//
// Empty, proof of address's two tiles: "Take a photo" (the SDK's camera) and
// "Upload a file" (the source sheet without the camera; 2026-12-12). Filled,
// the file with Replace and Remove.
//
// MIRRORS the web SDK's steps/business-documents/DocumentDropZone.

class BusinessDocumentUploadCard extends StatelessWidget {
  const BusinessDocumentUploadCard({
    super.key,
    required this.title,
    required this.uploaded,
    required this.uploading,
    required this.error,
    required this.previewBytes,
    required this.isPdf,
    required this.onChoose,
    this.onTakePhoto,
    this.onUpload,
    required this.onRemove,
    this.pending,
  });

  /// A camera photo being saved (widgets/photo_saving_preview.dart), shown in
  /// place of the tiles or the file until its upload lands.
  final Widget? pending;

  /// The group, for labels read out with the controls.
  final String title;
  final BusinessDocumentUpload? uploaded;
  final bool uploading;
  final String? error;
  final Uint8List? previewBytes;
  final bool isPdf;

  /// Choose (or replace) the file.
  final VoidCallback onChoose;

  /// "Take a photo": the SDK's own camera. Default onChoose.
  final VoidCallback? onTakePhoto;

  /// "Upload a file": the source sheet without the camera. Default onChoose.
  final VoidCallback? onUpload;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pending ??
            // Replacing a file shows the progress row, as the first upload does.
            (uploaded == null || uploading
                ? _empty(context)
                : _filled(context, uploaded!)),
        if (error != null) ...[
          const SizedBox(height: UiSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(error!,
                style: text.bodySmall.copyWith(color: UiColors.error)),
          ),
        ],
      ],
    );
  }

  // Two ways in, side by side, as proof of address and the supporting
  // documents have them (user, 2026-12-12): the SDK's own camera and the
  // source sheet without it. The company documents ask with no capture
  // setting, so both show (documentTileCapture).
  Widget _empty(BuildContext context) {
    final t = context.verificationText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PoaUploadActions(
          capture: documentTileCapture(null),
          uploading: uploading,
          uploadingLabel: t('business.documents.uploading'),
          onCamera: onTakePhoto ?? onChoose,
          onFile: onUpload ?? onChoose,
        ),
        if (!uploading) ...[
          const SizedBox(height: UiSpacing.sm),
          // What the upload takes, under both.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: UiSpacing.xs),
            child: Text(t(kUploadHintKey),
                style: context.myazaText.bodySmall
                    .copyWith(color: context.myazaColors.textSecondary)),
          ),
        ],
      ],
    );
  }

  // Proof of address's own uploaded card (widgets/uploaded_document_card;
  // user, 2026-12-12: "the preview should look like the preview from POA"):
  // the ticked page, the file's name, its size under it,
  // Replace and Remove as its foot.
  Widget _filled(BuildContext context, BusinessDocumentUpload doc) {
    final t = context.verificationText;
    final size = businessDocumentSizeLabel(doc.size);
    return UploadedDocumentCard(
      fileName: displayFileName(doc.fileName) ?? title,
      label: title,
      previewBytes: previewBytes,
      previewPath: doc.previewPath,
      mediaId: doc.mediaId,
      isPdf: isPdf || doc.isPdf,
      // The group is the panel's own heading: the line under the name says
      // the size.
      detail: size == null ? null : Text(size),
      replaceLabel: '${t('business.documents.replace')}: $title',
      removeLabel: '${t('business.documents.remove')}: $title',
      onReplace: onChoose,
      onRemove: onRemove,
    );
  }
}
