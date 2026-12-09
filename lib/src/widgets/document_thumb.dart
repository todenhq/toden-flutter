import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'document_card.dart';
import 'document_viewer.dart';

// ─── A picked document's thumbnail in a row ──────────────────────────────────
//
// The business and supporting documents list each upload as a row with a
// small square of the picture. The square is the document card
// (document_card.dart) at thumbnail size: no ring (it would not fit a row), a
// soft shadow instead, and a tap opens the picture in the viewer while the
// rest of the row keeps its own action. A PDF has no picture and never comes
// here.

class DocumentThumb extends StatelessWidget {
  /// The picture in memory, else on disk ([path]).
  final Uint8List? bytes;
  final String? path;

  /// The document's name: the viewer's title.
  final String label;

  /// Shown when the picture cannot be drawn (a purged file, HEIC bytes).
  final Widget fallback;

  final double size;

  const DocumentThumb({
    super.key,
    required this.label,
    required this.fallback,
    this.bytes,
    this.path,
    this.size = 48,
  }) : assert(bytes != null || path != null);

  @override
  Widget build(BuildContext context) {
    final image = documentImage(bytes: bytes, path: path);
    return SizedBox.square(
      dimension: size,
      child: DocumentCard(
        image: image,
        aspect: 1,
        ring: false,
        radius: UiRadius.xs,
        semanticLabel: viewLargerLabel(context, label),
        fallback: fallback,
        onOpen: () => openDocumentViewer(context, pages: [
          // The square is a crop: the viewer learns the real shape.
          DocumentViewerPage(label: label, image: image, aspect: 1),
        ]),
      ),
    );
  }
}
