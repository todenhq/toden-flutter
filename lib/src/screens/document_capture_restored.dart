import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/document_card_geometry.dart' show cardSizeIn;
import '../config/theme.dart';
import '../services/restored_media.dart';
import '../widgets/media_skeleton.dart';

// ─── The ID's review, from a resumed session's uploads ───────────────────────
//
// A session closed after the ID was uploaded comes back with the sides' media
// ids and no photos. The capture screen asks for them back
// (services/restored_media.dart) and reopens on its review with them, as Back
// on a multi-ID flow reopens on photos kept in memory: the sides are already
// uploaded, so Continue moves on without sending them again. While they come,
// the review card's skeleton; if either cannot be had (or is not a picture),
// the camera, as a resumed capture always opened on.

/// The restored sides' photos, or null when the review cannot be rebuilt.
/// Each side is asked for once; already fetched ones answer at once.
class RestoredReviewLoad {
  RestoredReviewLoad._(this._front, this._back);

  /// The fetch for [sides], or null when [media] has no preview for the
  /// front (not a restored id).
  static RestoredReviewLoad? start(
    RestoredMedia media,
    ({String front, String? back}) sides,
  ) {
    final front = media.preview(sides.front);
    if (front == null) return null;
    final backId = sides.back;
    final back = backId == null ? null : media.preview(backId);
    if (backId != null && back == null) return null;
    return RestoredReviewLoad._(front, back);
  }

  final RestoredPreview _front;
  final RestoredPreview? _back;

  /// Both sides have settled, so [photos] can be read without waiting.
  bool get isDone => _front.isDone && (_back?.isDone ?? true);

  /// The photos once settled: null when a side failed or is a PDF.
  ({Uint8List front, Uint8List? back})? get photos {
    final front = _front.value;
    if (front == null || front.isPdf) return null;
    final back = _back;
    if (back == null) return (front: front.bytes, back: null);
    final backFile = back.value;
    if (backFile == null || backFile.isPdf) return null;
    return (front: front.bytes, back: backFile.bytes);
  }

  /// Settles when both sides have.
  Future<void> get settled => Future.wait<Object?>([
        _front.future,
        if (_back != null) _back.future,
      ]);
}

/// The review card's place while the restored photos come: the card's shape
/// at the size the review will draw it, pulsing.
class RestoredReviewSkeleton extends StatelessWidget {
  const RestoredReviewSkeleton({
    super.key,
    required this.aspect,
    required this.label,
  });

  final double aspect;

  /// What a screen reader hears: the document's side.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.xl),
      child: LayoutBuilder(builder: (context, constraints) {
        final size = cardSizeIn(
          Size(
            constraints.maxWidth,
            constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : constraints.maxWidth / aspect,
          ),
          aspect,
        );
        return Align(
          alignment: Alignment.topCenter,
          child: MediaSkeleton(
            key: const ValueKey('kyc.documentCapture.restoredSkeleton'),
            width: size.width,
            height: size.height,
            radius: UiRadius.sm,
            label: label,
          ),
        );
      }),
    );
  }
}
