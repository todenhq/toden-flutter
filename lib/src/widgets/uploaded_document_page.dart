import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'document_card.dart';
import 'document_viewer.dart';
import 'icons/icons.dart';
import 'media_skeleton.dart';
import 'restored_media_view.dart';

// ─── An uploaded document, as a small ticked page ────────────────────────────
//
// What every uploaded document row shows beside its name: proof of address,
// supporting documents, the business documents' slots and the upload card
// once a file is in it (user, 2026-12-11: "let it look like the one from
// POA ... all SDKs"). One size on every SDK, 88 × 114, the shape of a page.
//
// A photo stands straight as the document card (document_card.dart), filling
// the page, and a tap opens it in the viewer. A PDF (the SDK ships no PDF
// renderer), a restored upload with no picture left, or a picture that cannot
// be drawn is a white page, tilted, with the file glyph. Either way the green
// tick sits on its bottom-end corner, ringed in the surface it sits on so it
// reads as cut out of it.
//
// A restored upload (a resumed session: an id, no bytes) passes its
// [mediaId]: its file is fetched back (services/restored_media.dart) and drawn
// as a fresh one, the page's skeleton while it comes, a PDF as the PDF page,
// and the plain page if it cannot be had. A fresh upload never fetches.
//
// Mirrors the web SDK's components/UploadedDocumentPage and the RN twin.

class UploadedDocumentPage extends StatelessWidget {
  /// The picture in memory, else on disk ([path]). Neither: the page glyph.
  final Uint8List? bytes;
  final String? path;

  /// The upload's media id, for a restored upload with neither: its file is
  /// fetched back for the page. Only an id restored with the session's
  /// progress is ever asked for.
  final String? mediaId;

  /// A PDF: the page glyph with "PDF" on it, never the picture.
  final bool isPdf;

  /// The document's name: the viewer's title.
  final String label;

  /// What a screen reader says the page does. Defaults to "View the
  /// [label] larger".
  final String? semanticLabel;

  /// Replace, offered in the viewer's foot. Null: none.
  final VoidCallback? onReplace;

  /// The label of the viewer's [onReplace] action.
  final String? replaceLabel;

  /// The colour round the tick: the surface the page sits on. Defaults to
  /// the soft card colour.
  final Color? ringColor;

  /// The green tick. False for a photo still being saved
  /// (photo_saving_preview.dart): nothing is uploaded yet.
  final bool ticked;

  const UploadedDocumentPage({
    super.key,
    required this.label,
    this.bytes,
    this.path,
    this.mediaId,
    this.isPdf = false,
    this.semanticLabel,
    this.onReplace,
    this.replaceLabel,
    this.ringColor,
    this.ticked = true,
  });

  static const double width = 88;
  static const double height = 114;

  /// The tilt of a page with no picture.
  static const double tilt = -0.035;

  @override
  Widget build(BuildContext context) {
    final picture = !isPdf && (bytes != null || path != null);
    final restoredId = mediaId;
    final Widget page;
    if (picture) {
      page = _photo(context, documentImage(bytes: bytes, path: path));
    } else if (!isPdf && restoredId != null) {
      page = RestoredMediaView(
        mediaId: restoredId,
        builder: (context, load, file) => switch (load) {
          RestoredMediaLoad.loading => MediaSkeleton(
              width: width,
              height: height,
              label: label,
            ),
          RestoredMediaLoad.ready when file != null && !file.isPdf =>
            _photo(context, MemoryImage(file.bytes)),
          // A PDF fetched back: the page a fresh PDF upload shows.
          RestoredMediaLoad.ready =>
            Transform.rotate(angle: tilt, child: _blankPage(pdf: true)),
          RestoredMediaLoad.failed =>
            Transform.rotate(angle: tilt, child: _blankPage()),
        },
      );
    } else {
      page = Transform.rotate(angle: tilt, child: _blankPage(pdf: isPdf));
    }
    return SizedBox(
      key: const ValueKey('kyc.uploadedDocumentPage'),
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: page),
          if (ticked)
            PositionedDirectional(
              end: -8,
              bottom: -8,
              child: IgnorePointer(child: _tick(context)),
            ),
        ],
      ),
    );
  }

  Widget _photo(BuildContext context, ImageProvider image) {
    final replace = onReplace;
    // As React Native draws it (DocumentTile; user, 2026-12-12: "RN has this
    // document cut borders on it, add it to react and flutter"): the card at
    // the page's shape with the workflow's corner, and the selfie's ring
    // round it in four parts at the small card's size (cardRingFor), the
    // ring's box at the top of the page's, the tick on its corner.
    return Align(
      alignment: Alignment.topCenter,
      child: DocumentCard(
        key: const ValueKey('kyc.uploadedDocumentPage.ring'),
        image: image,
        aspect: width / height,
        ring: true,
        cardCorners: false,
        semanticLabel: semanticLabel ?? viewLargerLabel(context, label),
        // A picture that cannot be drawn (a purged file, HEIC bytes).
        fallback: _glyph(),
        onOpen: () => openDocumentViewer(context, pages: [
          DocumentViewerPage(
            label: label,
            image: image,
            // The page is a crop: the viewer learns the real shape.
            aspect: width / height,
            actionLabel: replace == null ? null : replaceLabel,
            onAction: replace,
          ),
        ]),
      ),
    );
  }

  Widget _tick(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      key: const ValueKey('kyc.uploadedDocumentPage.tick'),
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: UiColors.success,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor ?? colors.surfaceSoft, width: 3),
      ),
      child: const UiIcon(UiIcons.check, size: 14, color: Colors.white),
    );
  }

  static final List<BoxShadow> _shadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.10),
      blurRadius: 6,
      offset: const Offset(0, 3),
    ),
  ];

  /// A PDF, or an upload with no picture: a blank white page.
  Widget _blankPage({bool pdf = false}) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(UiRadius.xs),
          border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
          boxShadow: _shadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(UiRadius.xs),
          child: _glyph(pdf: pdf),
        ),
      );

  Widget _glyph({bool pdf = false}) => Container(
        color: const Color(0xFFF9FAFB),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UiIcon(UiIcons.fileText, size: 28, color: Color(0xFF6B7280)),
            if (pdf) ...[
              const SizedBox(height: 4),
              const Text(
                'PDF',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: Color(0xFF6B7280),
                ),
              ),
            ],
          ],
        ),
      );
}
