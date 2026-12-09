import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'document_viewer.dart';
import 'icons/icons.dart';
import '../utils/click_log.dart';

// ─── One captured side, and its retake ───────────────────────────────────────
//
// Split from document_review.dart so each file stays readable. A side is what
// the review's tab names, what its card shows and what the viewer pages
// through; its retake is a named button under the card: an icon-only control
// floating on an image reads as decoration on a phone, where there is no hover
// to reveal what it does.

class ReviewSide {
  /// `front` or `back`, as the capture check names a side.
  final String id;
  final String label;
  final Uint8List bytes;
  final VoidCallback? onRetake;

  /// The retake's whole label ("Retake front", "Replace back"), so it reads
  /// as one sentence in every language.
  final String retakeLabel;

  /// Picked rather than taken: the action replaces the photo.
  final bool replaces;

  /// What tapping the card does, to a screen reader ("View the front
  /// larger").
  final String viewLabel;

  const ReviewSide({
    required this.id,
    required this.label,
    required this.bytes,
    required this.retakeLabel,
    required this.viewLabel,
    this.replaces = false,
    this.onRetake,
  });

  /// The side as a page of the viewer, its retake to hand unless [isBusy].
  DocumentViewerPage asViewerPage({
    required double aspect,
    required bool isBusy,
  }) =>
      DocumentViewerPage(
        label: label,
        image: MemoryImage(bytes),
        aspect: aspect,
        actionLabel: retakeLabel,
        onAction: isBusy ? null : onRetake,
      );
}

/// The retake (or Replace) under the card, for the side it shows.
class ReviewRetakeButton extends StatelessWidget {
  final ReviewSide side;
  final bool isBusy;

  const ReviewRetakeButton({
    super.key,
    required this.side,
    required this.isBusy,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final retake = side.onRetake;
    return TextButton.icon(
      // Still disabled when the side offers no retake, as before.
      onPressed: isBusy || retake == null
          ? null
          : () {
              // The dashboard's names for these presses, as before.
              side.replaces
                  ? logControl('document.replace', 'Replace')
                  : logKey('common.retake');
              retake();
            },
      icon: const UiIcon(UiIcons.refreshCw, size: 14),
      label: Text(side.retakeLabel, style: context.myazaText.bodySmall),
      style: TextButton.styleFrom(
        foregroundColor: colors.primary,
        padding: const EdgeInsets.symmetric(
            horizontal: UiSpacing.sm + 4, vertical: 4),
        minimumSize: const Size(0, 36), // a comfortable tap target
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
