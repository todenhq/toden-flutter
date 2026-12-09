import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/document_card_geometry.dart';
import '../config/theme.dart';
import 'document_card.dart';
import 'document_viewer.dart';

// ─── The front, as large as the room left ────────────────────────────────────
//
// The front's preview between the two sides of a two-sided capture: the card
// (document_card.dart) with its name above, as large as the space between the
// header and the buttons allows, so the whole document is seen and the
// buttons stay on screen. Tapping it opens the viewer.

class DocumentFittedCard extends StatelessWidget {
  final Uint8List bytes;

  /// The document's shape, width over height.
  final double aspect;

  /// The side's name ("Front"), above the card and the viewer's title.
  final String label;

  const DocumentFittedCard({
    super.key,
    required this.bytes,
    required this.aspect,
    required this.label,
  });

  /// The name's line and the space under it.
  static const double _labelHeight = 16 + UiSpacing.sm;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final image = MemoryImage(bytes);
    return LayoutBuilder(builder: (context, constraints) {
      final size = cardSizeIn(
        Size(constraints.maxWidth, constraints.maxHeight - _labelHeight),
        aspect,
      );
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: size.width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding:
                    const EdgeInsetsDirectional.only(start: kCardRingReach + 2),
                child: Text(
                  label,
                  style: text.bodySmall.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 16 / 12,
                  ),
                ),
              ),
              const SizedBox(height: UiSpacing.sm),
              DocumentCard(
                image: image,
                aspect: aspect,
                semanticLabel: viewSideLabel(context, back: false),
                onOpen: () => openDocumentViewer(context, pages: [
                  DocumentViewerPage(
                      label: label, image: image, aspect: aspect),
                ]),
              ),
            ],
          ),
        ),
      );
    });
  }
}
