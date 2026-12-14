import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../config/upload_error.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'ui_button.dart';

// ─── The upload error sheet ──────────────────────────────────────────────────
//
// A document that did not upload used to say so only in a line on the step,
// easy to miss, and with no connection a person could be left wondering why
// nothing happened (user, 2026-12-12). Every upload path now opens this sheet
// when its upload fails: the error icon in its rings, the kind of failure as
// the title and what to do as the line (config/upload_error.dart), then Try
// again, which sends the same file again, and Close, or "Choose another file"
// when the file itself was refused. The step keeps its file and its preview
// underneath, so closing leaves it exactly as it was.
//
// The house sheet (showUiSheet) under the pinned bar; the hero, title and
// line scroll in its body. Mirrors the web SDK's components/UploadErrorSheet
// and the React Native SDK's components/UploadErrorSheet.

/// How the sheet was closed.
enum UploadErrorAnswer { retry, chooseAnother, close }

/// Keys for the sheet's buttons, for tests.
const Key kUploadErrorRetryKey = Key('upload-error-retry');
const Key kUploadErrorSecondaryKey = Key('upload-error-secondary');

/// The hero glyph of each kind.
UiIconData uploadErrorIcon(UploadErrorKind kind) => switch (kind) {
      UploadErrorKind.offline => UiIcons.wifiOff,
      UploadErrorKind.timeout => UiIcons.timer,
      UploadErrorKind.tooLarge || UploadErrorKind.fileType => UiIcons.fileText,
      UploadErrorKind.server || UploadErrorKind.other => UiIcons.circleAlert,
    };

/// Opens the sheet for a failed upload's [error]. Try again runs [onRetry]
/// (the same upload, the same file); "Choose another file" runs
/// [onChooseAnother], offered only when the file was refused and the step can
/// pick another. Closing runs nothing. The callbacks run once the sheet is
/// gone, so the step redraws under no sheet.
Future<UploadErrorAnswer> showUploadErrorSheet(
  BuildContext context,
  Object error, {
  required VoidCallback onRetry,
  VoidCallback? onChooseAnother,
  Map<UploadErrorKind, String>? messageKeys,
}) async {
  if (!context.mounted) return UploadErrorAnswer.close;
  // [messageKeys]: the step's own line for some kinds (the selfie's).
  final info = withMessageKeys(classifyUploadError(error), messageKeys);
  final another =
      onChooseAnother != null && uploadErrorSuggestsAnotherFile(info.kind);
  final answer = await showUiSheet<UploadErrorAnswer>(
    context,
    isScrollControlled: true,
    builder: (_) => UploadErrorSheet(info: info, chooseAnother: another),
  );
  switch (answer) {
    case UploadErrorAnswer.retry:
      onRetry();
    case UploadErrorAnswer.chooseAnother:
      onChooseAnother?.call();
    case UploadErrorAnswer.close || null:
      break;
  }
  return answer ?? UploadErrorAnswer.close;
}

class UploadErrorSheet extends StatelessWidget {
  const UploadErrorSheet({super.key, required this.info, this.chooseAnother = false});

  final UploadErrorInfo info;

  /// The secondary button is "Choose another file" rather than Close.
  final bool chooseAnother;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return SingleChildScrollView(
      padding: kSheetBodyPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Read out as it opens: what failed and what to do.
          Semantics(
            liveRegion: true,
            container: true,
            child: SheetIntro(
              icon: uploadErrorIcon(info.kind),
              tone: SheetTone.error,
              title: t(info.titleKey),
              description: info.serverMessage ?? t(info.messageKey),
            ),
          ),
          const SizedBox(height: UiSpacing.lg),
          UiButton(
            key: kUploadErrorRetryKey,
            label: t('uploadError.retry'),
            leadingIcon: const UiIcon(UiIcons.rotateCcw),
            onPressed: () => Navigator.of(context).pop(UploadErrorAnswer.retry),
          ),
          const SizedBox(height: UiSpacing.sm),
          UiButton.ghost(
            key: kUploadErrorSecondaryKey,
            label: t(chooseAnother ? 'uploadError.chooseAnother' : 'uploadError.close'),
            onPressed: () => Navigator.of(context).pop(
                chooseAnother ? UploadErrorAnswer.chooseAnother : UploadErrorAnswer.close),
          ),
        ],
      ),
    );
  }
}
