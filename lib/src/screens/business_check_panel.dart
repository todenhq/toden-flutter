import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../widgets/ui_alert.dart';

// ─── What the register said, when it was NOT a plain yes ─────────────────────
//
// The check is a paid, deliberate step, so it is shown rather than run
// invisibly: the applicant sees a company that is not on the register caught
// HERE instead of after documents and a selfie. Nothing is shown for a company
// that WAS found — the register's answer is already in the form the applicant
// is looking at, editable, and its officers are the next step. `skipped` shows
// nothing on purpose (the organisation could not be charged, which is not the
// applicant's problem and not something they can act on), and `checking` shows
// nothing either — the loader lives inside the Continue button they just
// pressed. Mirrors the web and RN SDKs' BusinessCheckPanel.

class BusinessCheckPanel extends StatelessWidget {
  /// The check's status token, from BusinessCheckState.
  final String status;

  const BusinessCheckPanel({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    if (status == 'not_found') {
      return UiAlert.warning(
        title: t('business.check.notFoundTitle'),
        message: t('business.check.notFoundBody'),
      );
    }

    if (status == 'register_gap') {
      // The calm note, not the warning: the applicant can go on, typing the
      // company's details in by hand above
      // (config/business_register_gap.dart).
      return _NeutralPanel(
        title: t('business.check.registerGapTitle'),
        body: t('business.check.registerGapBody'),
      );
    }

    if (status == 'limit_reached') {
      // Not a failure: the submission still runs its own check. What it says
      // is "stop re-picking and look at the number", which is the only thing
      // left that helps.
      return _NeutralPanel(
        title: t('business.check.limitTitle'),
        body: t('business.check.limitBody'),
      );
    }

    if (status == 'unavailable') {
      // Deliberately not "we could not find it": an outage is not evidence
      // that a business is unregistered.
      return _NeutralPanel(
        title: t('business.check.unavailableTitle'),
        body: t('business.check.unavailableBody'),
      );
    }

    return const SizedBox.shrink();
  }
}

class _NeutralPanel extends StatelessWidget {
  final String title;
  final String body;

  const _NeutralPanel({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return Container(
      padding: const EdgeInsets.all(UiSpacing.md),
      decoration: BoxDecoration(
        color: colors.backgroundSecondary,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(UiRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.label),
          const SizedBox(height: 2),
          Text(body,
              style: text.bodySmall.copyWith(color: colors.textSecondary)),
        ],
      ),
    );
  }
}
