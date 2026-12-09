import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import 'ui_button.dart';
import 'icons/icons.dart';

/// Friendly screen shown when the OS camera permission is denied/blocked.
/// Explains that camera access is required and how to re-enable it, with an
/// "Open Settings" action and a "Try Again" retry. Mirrors the web SDK's
/// permission-denied screen. The owning screen reports the typed
/// `camera_permission_denied` error to `onError`.
class CameraPermissionView extends StatelessWidget {
  final String message;
  final VoidCallback onOpenSettings;

  /// "Try Again" re-checks the permission. Pass null to hide the button — on
  /// iOS the only way to grant access is via Settings (which relaunches the
  /// app), so re-checking in place can never succeed and the button is omitted.
  final VoidCallback? onRetry;

  /// Optional extra action (e.g. "Upload a photo instead" on document capture).
  final Widget? secondaryAction;

  const CameraPermissionView({
    super.key,
    required this.message,
    required this.onOpenSettings,
    this.onRetry,
    this.secondaryAction,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final t = context.verificationText;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: UiSpacing.md,
          vertical: UiSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: UiColors.error.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const UiIcon(
                  UiIcons.cameraOff,
                  size: 38,
                  color: UiColors.error,
                ),
              ),
            ),
            const SizedBox(height: UiSpacing.lg),
            Text(
              t('camera.permission.title'),
              style: text.heading2,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: UiSpacing.xs),
            Text(
              message,
              style: text.bodyMedium.copyWith(color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: UiSpacing.lg),
            UiButton(label: t('camera.permission.openSettings'), onPressed: onOpenSettings),
            if (onRetry != null) ...[
              const SizedBox(height: UiSpacing.sm),
              UiButton.outline(label: t('camera.permission.tryAgain'), onPressed: onRetry),
            ],
            if (secondaryAction != null) ...[
              const SizedBox(height: UiSpacing.sm),
              secondaryAction!,
            ],
          ],
        ),
      ).animate().fadeIn(duration: 250.ms),
    );
  }
}
