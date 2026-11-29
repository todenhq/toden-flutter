import 'package:flutter/material.dart';

import '../config/leave_confirm.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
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
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(UiSpacing.lg, UiSpacing.xs, UiSpacing.lg, UiSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              t('general.leave.title'),
              textAlign: TextAlign.center,
              style: text.heading3.copyWith(color: colors.textDark),
            ),
          ),
          const SizedBox(height: UiSpacing.xs),
          Text(
            t(leaveDescriptionKey(resumable)),
            textAlign: TextAlign.center,
            style: text.bodyMedium.copyWith(color: colors.textSecondary),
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
