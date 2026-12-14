import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/theme.dart';
import '../widgets/check_passed_mark.dart';
import '../widgets/ui_pulse_loader.dart';

// ─── The one loading screen ─────────────────────────────────────────────────
//
// Every wait after the capture renders THIS, with copy from
// config/result_copy.dart: the selfie upload, the submission and (on a flow
// that waits for its verdict) the status poll all show one loader under one
// title. Three screens with three sentences read as three things going wrong;
// one screen reads as the check running. A retry in flight swaps only the
// description, in the warning colour. The loader and the tick that replaces
// it sit in one fixed box, so the swap moves nothing. Mirrors the RN
// SubmittedWaiting.

/// The loader's box, which the tick takes over.
const double _kMarkBox = 80;

class SubmittedWaitingView extends StatelessWidget {
  final String title;
  final String description;
  final bool retrying;

  /// The check this screen waited on said yes: the loader turns into the
  /// success tick for the hold (config/check_passed_hold.dart).
  final bool passed;

  const SubmittedWaitingView({
    super.key,
    required this.title,
    required this.description,
    this.retrying = false,
    this.passed = false,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.myazaText;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: UiSpacing.xl),
        SizedBox(
          width: _kMarkBox,
          height: _kMarkBox,
          child: Center(
            child: passed ? const CheckPassedMark() : const UiPulseLoader(size: _kMarkBox),
          ),
        ),
        const SizedBox(height: UiSpacing.lg),
        Text(title, style: text.heading3, textAlign: TextAlign.center)
            .animate()
            .fadeIn(duration: 400.ms),
        const SizedBox(height: UiSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: UiSpacing.lg),
          child: Text(
            description,
            style: retrying ? text.bodyMedium.copyWith(color: UiColors.warning) : text.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: UiSpacing.xl),
      ],
    );
  }
}
