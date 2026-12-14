import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'icons/icons.dart';
import 'ui_button.dart';
import 'sheet_bar.dart' show UiSheetTitleMarker;

// ─── Media source sheet ───────────────────────────────────────────────────────
//
// Asks where a document should come from. The web SDK gets this for free from
// `<input type="file" accept="image/*,application/pdf">` — mobile browsers show
// a Photo Library / Take Photo / Choose File sheet. Native pickers don't: the
// file picker opens the Files app ONLY, so a user with the document in their
// camera roll has no way through. This restores the same three choices.

enum MediaSource { photoLibrary, camera, files }

/// Presents the source choices and resolves to the pick, or null if dismissed.
/// [allowFiles] hides the Files row for image-only flows. [title] heads the
/// sheet, left-aligned, when the caller names what is being added.
///
/// Drawn in the chip intro's language (sheet_parts.dart; 2026-12-02): the
/// sources as one soft grouped card with round tinted tiles, no chevrons,
/// and a quiet Cancel under it.
Future<MediaSource?> showMediaSourceSheet(
  BuildContext context, {
  bool allowFiles = true,
  bool allowCamera = true,
  String? filesLabel,
  String? filesSubtitle,
  String? title,
}) {
  // Via showUiSheet so the sheet's own route carries the SDK palette —
  // otherwise it renders light over a dark flow.
  return showUiSheet<MediaSource>(
    context,
    builder: (sheetContext) {
      final colors = sheetContext.myazaColors;
      final t = sheetContext.verificationText;
      final rows = <(UiIconData, String, String, MediaSource)>[
        (
          UiIcons.image,
          t('uploadDocument.source.library'),
          t('uploadDocument.source.libraryCaption'),
          MediaSource.photoLibrary,
        ),
        if (allowCamera)
          (
            UiIcons.camera,
            t('uploadDocument.source.camera'),
            t('uploadDocument.source.cameraCaption'),
            MediaSource.camera,
          ),
        if (allowFiles)
          (
            UiIcons.fileText,
            filesLabel ?? t('uploadDocument.source.files'),
            filesSubtitle ?? t('uploadDocument.source.filesCaption'),
            MediaSource.files,
          ),
      ];
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
        // The body scrolls under the sheet's pinned bar (2026-12-12).
        child: SheetBodyPadding(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                UiSheetTitleMarker(
                  title: title,
                  child: Semantics(header: true, child: Text(title, style: sheetContext.myazaText.heading2)),
                ),
                const SizedBox(height: UiSpacing.md),
              ],
              SheetCard(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    SheetRow(
                      first: i == 0,
                      icon: rows[i].$1,
                      title: rows[i].$2,
                      caption: rows[i].$3,
                      onTap: () => Navigator.of(sheetContext).pop(rows[i].$4),
                    ),
                ],
              ),
              const SizedBox(height: UiSpacing.sm),
              UiButton.ghost(
                label: t('common.cancel'),
                labelColor: colors.textSecondary,
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        )),
      );
    },
  );
}
