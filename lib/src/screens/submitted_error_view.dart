import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/theme.dart';
import '../config/verification_config.dart';
import '../config/repeat_refusal.dart';
import '../config/session_cancelled.dart';
import '../config/session_declined.dart';
import '../i18n/text_scope.dart';
import '../widgets/ui_alert.dart';
import '../widgets/ui_button.dart';
import '../widgets/icons/icons.dart';

// ─── Error view ───────────────────────────────────────────────────────────────

class ErrorView extends StatelessWidget {
  final VerificationError error;
  final VoidCallback? onRetry;
  final VoidCallback onClose;

  /// Back to the step that can fix the refusal (submit_recovery.dart). When
  /// present it is the primary action: the application is not lost, only
  /// incomplete, and closing would throw it away.
  final VoidCallback? onGoBack;

  const ErrorView({
    super.key,
    required this.error,
    required this.onClose,
    this.onRetry,
    this.onGoBack,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;

    final title = switch (error.code) {
      'insufficient_credits' => t('result.error.title.creditsExhausted'),
      'invalid_api_key' => t('result.error.title.authenticationFailed'),
      'feature_disabled' => t('result.error.title.unavailable'),
      'invalid_workflow' => t('result.error.title.unavailable'),
      'upload_failed' => t('uploadDocument.review.uploadFailed'),
      'network_error' => t('result.error.title.connectionFailed'),
      'invalid_state' => t('result.error.title.incomplete'),
      // Normally the dedicated cancelled screen takes over first; this keeps
      // any path that still lands here from reading as a failed submission.
      kSessionCancelledCode => t('general.sessionCancelled.title'),
      kSessionDeclinedCode => t(kSessionEndedTitleKey),
      kAlreadyVerifiedCode => t(kAlreadyVerifiedTitleKey),
      kVerificationPendingCode => t(kVerificationPendingTitleKey),
      _ => t('result.error.title'),
    };

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: UiSpacing.xl),
            Center(
              child: _ErrorBadge(colors: colors)
                  .animate()
                  .scale(
                    begin: const Offset(0.4, 0.4),
                    end: const Offset(1.0, 1.0),
                    duration: 450.ms,
                    curve: Curves.easeOutBack,
                  )
                  .fadeIn(duration: 200.ms),
            ),
            const SizedBox(height: UiSpacing.lg),
            Text(
              title,
              style: text.heading1,
              textAlign: TextAlign.center,
            )
                .animate(delay: 200.ms)
                .fadeIn(duration: 350.ms)
                .moveY(begin: 8, end: 0, duration: 350.ms),
            const SizedBox(height: UiSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: UiSpacing.md),
              child: UiAlert(
                variant: UiAlertVariant.error,
                title: t('result.error.whatHappened'),
                message: error.message,
              ),
            ).animate(delay: 320.ms).fadeIn(duration: 350.ms),
          ],
        ),
        Row(
          children: [
            if (onRetry != null) ...[
              Expanded(
                child: UiButton.outline(
                  label: t('result.error.tryAgainButton'),
                  onPressed: onRetry,
                  leadingIcon: const UiIcon(UiIcons.refreshCw),
                ),
              ),
              const SizedBox(width: UiSpacing.md),
            ],
            if (onGoBack != null) ...[
              Expanded(
                child: UiButton.outline(
                    label: t('common.close'), onPressed: onClose),
              ),
              const SizedBox(width: UiSpacing.md),
              Expanded(
                child: UiButton(
                  label: t('result.error.goBackButton'),
                  onPressed: onGoBack,
                  leadingIcon: const UiIcon(UiIcons.arrowLeft),
                ),
              ),
            ] else
              Expanded(
                child: UiButton(label: t('common.close'), onPressed: onClose),
              ),
          ],
        )
            .animate(delay: 420.ms)
            .fadeIn(duration: 300.ms)
            .moveY(begin: 8, end: 0, duration: 300.ms),
      ],
    );
  }
}

// ─── Check badge ──────────────────────────────────────────────────────────────
class _ErrorBadge extends StatelessWidget {
  final UiColorScheme colors;

  const _ErrorBadge({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.errorBg,
        border: Border.all(
          color: UiColors.error.withValues(alpha: 0.3),
          width: 2,
        ),
      ),
      child: const UiIcon(
        UiIcons.circleAlert,
        size: 44,
        color: UiColors.error,
      ),
    );
  }
}
