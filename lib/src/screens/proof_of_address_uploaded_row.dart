import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../i18n/text_scope.dart';
import '../widgets/country_flag.dart';
import '../widgets/uploaded_document_card.dart';

// ─── Proof of Address — the uploaded card ─────────────────────────────────────
//
// After the upload: the shared uploaded card (widgets/uploaded_document_card,
// which the supporting and company documents use too), with where the document
// is from and what kind it is under its name. A photo opens in the viewer
// (zoom, rotate, Replace to hand); a PDF (the SDK ships no PDF renderer) shows
// a tilted document page. A restored upload (a resumed session) has its file
// fetched back by its [mediaId] and is drawn the same way
// (services/restored_media.dart). Mirrors the web SDK's steps/PoaUploadedCard
// and the RN twin.

class PoaUploadedCard extends StatelessWidget {
  final String? fileName;
  final String typeLabel;
  final Uint8List? previewBytes;
  final bool isPdf;

  /// The upload's media id: a restored upload's file is fetched back by it.
  final String? mediaId;

  /// The country the document is from, its flag before the kind.
  final String? country;

  final VoidCallback onReplace;
  final VoidCallback onRemove;

  const PoaUploadedCard({
    super.key,
    required this.fileName,
    required this.typeLabel,
    required this.previewBytes,
    required this.isPdf,
    required this.onReplace,
    required this.onRemove,
    this.country,
    this.mediaId,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return UploadedDocumentCard(
      fileName: fileName,
      label: typeLabel,
      previewBytes: previewBytes,
      isPdf: isPdf,
      mediaId: mediaId,
      semanticLabel:
          t('proofOfAddress.previewLabel', vars: {'document': typeLabel}),
      detail: Row(
        children: [
          if (country != null) ...[
            UiCountryFlag(country: country, size: 16),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(typeLabel)),
        ],
      ),
      onReplace: onReplace,
      onRemove: onRemove,
    );
  }
}
