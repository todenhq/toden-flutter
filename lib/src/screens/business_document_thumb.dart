import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/ui_spinner.dart';
import '../widgets/uploaded_document_page.dart';

// ─── The uploaded business document's page and size ─────────────────────────
//
// What was actually picked, shown back so a wrong photo from the camera roll
// is caught before submitting: the shared ticked page
// (uploaded_document_page.dart), a picture opening in the viewer, a PDF or a
// preview the OS purged as the tilted page. A restored upload (a resumed
// session) has its file fetched back by its [mediaId]. While the file is still
// uploading the small tile with the spinner stands in. MIRRORS the web SDK's
// DocumentDropZone.

/// "2.3 MB" / "240 KB" for the uploaded card; null when the size is unknown.
String? businessDocumentSizeLabel(int? bytes) => bytes == null
    ? null
    : bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).round().clamp(1, 1023)} KB';

class BusinessDocumentThumb extends StatelessWidget {
  const BusinessDocumentThumb({
    super.key,
    required this.uploading,
    required this.bytes,
    required this.path,
    required this.isPdf,
    this.label = '',
    this.ringColor,
    this.mediaId,
  });

  /// The upload's media id: a restored upload's file is fetched back by it.
  final String? mediaId;

  /// The document's name: the viewer's title when the picture is opened.
  final String label;

  final bool uploading;
  final Uint8List? bytes;
  final String? path;
  final bool isPdf;

  /// The surface the page sits on, round its tick.
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    if (uploading) {
      final colors = context.myazaColors;
      const size = 48.0;
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(UiRadius.xs),
        ),
        child: const SizedBox(
            width: 18, height: 18, child: UiSpinner(strokeWidth: 2)),
      );
    }
    return UploadedDocumentPage(
      bytes: isPdf ? null : bytes,
      path: isPdf || bytes != null ? null : path,
      mediaId: mediaId,
      isPdf: isPdf,
      label: label,
      ringColor: ringColor,
    );
  }
}
