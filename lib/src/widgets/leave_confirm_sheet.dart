import 'package:flutter/material.dart';

import '../config/leave_confirm.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'ui_button.dart';

/// "Leave verification?", asked before the flow closes mid-verification
/// (config/leave_confirm.dart says when). Answers true for Leave; Keep going,
/// the sheet's X, a tap on the backdrop, a drag down and the system back all
/// answer false and leave the flow as it was, a live camera still running.
///
/// The house sheet (showUiSheet). Keep going is the first and main answer.
/// Mirrors the web SDK's components/LeaveConfirm.tsx and the React Native
/// SDK's components/LeaveConfirmSheet.tsx.
Future<bool> confirmLeave(BuildContext context, {required bool resumable}) async =>
    await showUiSheet<bool>(
      context,
      isScrollControlled: true,
      builder: (_) => LeaveConfirmSheet(resumable: resumable),
    ) ==
    true;

class LeaveConfirmSheet extends StatelessWidget {
  const LeaveConfirmSheet({super.key, required this.resumable});

  /// Their progress is saved and they can come back to finish.
  final bool resumable;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    return SingleChildScrollView(
      padding: kSheetBodyPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The chip intro's opening (2026-12-02): the hero, then the
          // question and its line, left-aligned.
          SheetIntro(
            icon: UiIcons.circleAlert,
            title: t('general.leave.title'),
            description: t(leaveDescriptionKey(resumable)),
          ),
          const SizedBox(height: UiSpacing.lg),
          UiButton(
            key: const Key('leave-confirm-stay'),
            label: t('general.leave.stay'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(height: UiSpacing.sm),
          UiButton.ghost(
            key: const Key('leave-confirm-leave'),
            label: t('general.leave.confirm'),
            labelColor: UiColors.error,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }
}
