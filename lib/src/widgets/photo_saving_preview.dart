import 'package:flutter/material.dart';

import '../config/photo_mode.dart';
import '../config/photo_save.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'ui_button.dart';
import 'ui_spinner.dart';
import 'uploaded_document_page.dart';

// ─── The photo just taken, while it is saved ─────────────────────────────────
//
// Shown the moment the camera closes, from the still on disk, in the place
// the uploaded file will sit: the page (no tick yet: nothing is saved) and,
// beside it, "Saving…" with a spinner. A failed save says why on the preview
// and offers Try again (the same photo, sent again) and Retake (the camera).
// The step's Continue says "Saving…" meanwhile ([PhotoSavingButton]).
// config/photo_save.dart holds the state.

/// Keys for tests.
const kPhotoSavingPreviewKey = ValueKey('kyc.photoSaving.preview');
const kPhotoSavingRetryKey = ValueKey('kyc.photoSaving.retry');
const kPhotoSavingRetakeKey = ValueKey('kyc.photoSaving.retake');

class PhotoSavingPreview extends StatelessWidget {
  const PhotoSavingPreview({
    super.key,
    required this.photo,
    required this.label,
    required this.onRetry,
    required this.onRetake,
    this.surface,
  });

  final PendingPhoto<Object?> photo;

  /// What the photo is of, the viewer's title.
  final String label;
  final VoidCallback onRetry;
  final VoidCallback onRetake;

  /// The surface it sits on. Defaults to the soft card colour.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    final failed = photo.failed;
    final background = surface ?? colors.surfaceSoft;

    final status = Semantics(
      liveRegion: true,
      container: true,
      child: failed
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: UiIcon(UiIcons.circleAlert,
                      size: 16, color: UiColors.error),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(photo.error ?? '',
                      style: text.bodySmall.copyWith(color: UiColors.error)),
                ),
              ],
            )
          : Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: UiSpinner(strokeWidth: 2, color: colors.primary),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    t(PhotoCopyKeys.saving),
                    style: text.label.copyWith(color: colors.textDark),
                  ),
                ),
              ],
            ),
    );

    return Container(
      key: kPhotoSavingPreviewKey,
      padding: const EdgeInsets.all(UiSpacing.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(UiRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UploadedDocumentPage(
            path: photo.stillPath,
            label: label,
            ticked: false,
          ),
          const SizedBox(width: UiSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                status,
                if (failed) ...[
                  const SizedBox(height: UiSpacing.sm),
                  UiButton.outline(
                    key: kPhotoSavingRetryKey,
                    label: t(PhotoCopyKeys.retry),
                    onPressed: onRetry,
                  ),
                  const SizedBox(height: UiSpacing.xs),
                  UiButton.ghost(
                    key: kPhotoSavingRetakeKey,
                    label: t(PhotoCopyKeys.retake),
                    onPressed: onRetake,
                    leadingIcon:
                        UiIcon(UiIcons.camera, size: 16, color: colors.primary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The step's Continue: "Saving…" with a spinner, held, while a photo saves;
/// otherwise the step's own button.
class PhotoSavingButton extends StatelessWidget {
  const PhotoSavingButton({
    super.key,
    required this.saving,
    required this.label,
    required this.onPressed,
    this.outline = false,
  });

  final bool saving;
  final String label;
  final VoidCallback? onPressed;

  /// The step's own outline variant (Skip).
  final bool outline;

  @override
  Widget build(BuildContext context) {
    if (saving) {
      final colors = context.myazaColors;
      return UiButton(
        key: const ValueKey('kyc.photoSaving.continue'),
        label: context.verificationText(PhotoCopyKeys.saving),
        onPressed: null,
        leadingIcon: SizedBox(
          width: 16,
          height: 16,
          child: UiSpinner(strokeWidth: 2, color: colors.onPrimary),
        ),
      );
    }
    return outline
        ? UiButton.outline(label: label, onPressed: onPressed)
        : UiButton(label: label, onPressed: onPressed);
  }
}
