import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/signature.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'media_skeleton.dart';
import 'restored_media_view.dart';
import 'signature_pad_parts.dart';

// ─── A signature that has been kept ──────────────────────────────────────────
//
// The drawing, small, and the row it sits in once saved: Edit reopens the pad
// with it, the cross removes it. Dark ink on a white tile in both themes, like
// the pad. Fitted to the ink rather than to the pad, so a small signature in
// one corner still fills the tile.
//
// The drawing lives only as long as the screen, so a resumed session has none:
// it has the saved signature's media id, and the PNG kept for it is fetched
// back (services/restored_media.dart) and drawn in the same tile, the tile's
// skeleton while it comes and the pen mark if it cannot be had. MIRRORS the
// web SDK's SignaturePreview and signed row, and the React Native ones.

const double _kTileWidth = 72;
const double _kTileHeight = 40;
const double _kTilePadding = 6;
const double _kTileInk = 1.5;

class SignaturePreview extends StatelessWidget {
  const SignaturePreview({super.key, required this.drawing});

  final SignatureDrawing drawing;

  @override
  Widget build(BuildContext context) =>
      _SignatureTile(child: CustomPaint(painter: _PreviewPainter(drawing.strokes)));
}

/// A signature kept before the session was closed: its saved PNG, in the
/// same tile as a fresh drawing, fitted inside the tile's margin.
class SignatureImagePreview extends StatelessWidget {
  const SignatureImagePreview({super.key, required this.image});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) => _SignatureTile(
        child: Padding(
          padding: const EdgeInsets.all(_kTilePadding / 2),
          child: Image(
            key: const ValueKey('kyc.signaturePreview.restored'),
            image: image,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            // Bytes that cannot be drawn: the pen mark, never a broken image.
            errorBuilder: (context, _, __) => Center(
              child: UiIcon(UiIcons.penLine,
                  size: 16, color: context.myazaColors.primary),
            ),
          ),
        ),
      );
}

/// Dark ink on a white tile in both themes, like the pad.
class _SignatureTile extends StatelessWidget {
  const _SignatureTile({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: context.verificationText('supportingDocuments.signature.preview'),
      child: Container(
        width: _kTileWidth,
        height: _kTileHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD4D4D4)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ExcludeSemantics(child: child),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    Rect? box;
    for (final stroke in strokes) {
      for (final p in stroke) {
        final at = Rect.fromLTWH(p.dx, p.dy, 0, 0);
        box = box == null ? at : box.expandToInclude(at);
      }
    }
    if (box == null) return;
    final width = math.max(box.width, 1.0);
    final height = math.max(box.height, 1.0);
    final scale = math.min(
      (size.width - 2 * _kTilePadding) / width,
      (size.height - 2 * _kTilePadding) / height,
    );
    // Centred in the tile, the web's `xMidYMid meet`.
    final dx = (size.width - width * scale) / 2 - box.left * scale;
    final dy = (size.height - height * scale) / 2 - box.top * scale;
    final paint = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = _kTileInk;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      Offset fit(Offset p) => Offset(p.dx * scale + dx, p.dy * scale + dy);
      final path = Path()..moveTo(fit(stroke.first).dx, fit(stroke.first).dy);
      // A lone point is a dot: a zero-length line with round caps.
      if (stroke.length == 1) {
        path.lineTo(fit(stroke.first).dx, fit(stroke.first).dy);
      }
      for (final p in stroke.skip(1)) {
        path.lineTo(fit(p).dx, fit(p).dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}

class SignedSignatureRow extends StatelessWidget {
  const SignedSignatureRow({
    super.key,
    required this.drawing,
    required this.label,
    required this.onEdit,
    required this.onRemove,
    this.mediaId,
  });

  final SignatureDrawing? drawing;

  /// The saved signature's media id. With no [drawing] (a resumed session),
  /// its PNG is fetched back for the tile when the id was restored.
  final String? mediaId;
  final String label;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final drawing = this.drawing;
    final t = context.verificationText;
    return Container(
      padding: const EdgeInsetsDirectional.only(
          start: UiSpacing.md, top: 4, bottom: 4),
      // The page colour inside the card's soft surface, as the upload slot
      // (2026-12-02).
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(UiRadius.md),
      ),
      child: Row(
        children: [
          if (drawing != null)
            SignaturePreview(drawing: drawing)
          else if (mediaId case final String id)
            RestoredMediaView(
              mediaId: id,
              builder: (context, load, file) => switch (load) {
                RestoredMediaLoad.loading => MediaSkeleton(
                    width: _kTileWidth,
                    height: _kTileHeight,
                    radius: 8,
                    label: t('supportingDocuments.signature.preview'),
                  ),
                RestoredMediaLoad.ready when file != null && !file.isPdf =>
                  SignatureImagePreview(image: MemoryImage(file.bytes)),
                _ => const _PenMark(),
              },
            )
          else
            const _PenMark(),
          const SizedBox(width: UiSpacing.sm + 4),
          Expanded(
            child: Text(
              t('supportingDocuments.signature.saved'),
              style: text.label.copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Semantics(
            label: t('supportingDocuments.signature.editLabel',
                vars: {'document': label}),
            excludeSemantics: true,
            button: true,
            child: SignatureTextAction(
              label: t('supportingDocuments.signature.redo'),
              icon: UiIcons.penLine,
              onPressed: onEdit,
            ),
          ),
          IconButton(
            onPressed: onRemove,
            tooltip: t('supportingDocuments.signature.removeLabel',
                vars: {'document': label}),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: UiIcon(UiIcons.x, size: 16, color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// A signature with no picture to show: the pen mark.
class _PenMark extends StatelessWidget {
  const _PenMark();

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      key: const ValueKey('kyc.signaturePreview.penMark'),
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primary50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: UiIcon(UiIcons.penLine, size: 16, color: colors.primary),
    );
  }
}
