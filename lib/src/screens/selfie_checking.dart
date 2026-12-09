import 'package:flutter/material.dart';

import 'submitted_waiting_view.dart';
import '../i18n/text_scope.dart';

// ─── Checking the selfie, without the review ────────────────────────────────
//
// What the liveness step shows while the selfie just taken is uploaded and
// checked (can the face comparison read it?), with the review switched off.
// The same waiting screen the document step shows while its photo is checked
// (document_handover.dart): the camera's "getting ready" loader here said the
// opposite of what was happening (2026-11-30). A selfie the check cannot read
// brings the review back with what to do. Fixed wording, outside the
// customisable texts, like the document's. Mirrors the RN and web SDKs.

class SelfieChecking extends StatelessWidget {
  final ({int attempt, int total})? retryInfo;

  const SelfieChecking({super.key, this.retryInfo});

  @override
  Widget build(BuildContext context) {
    final retry = retryInfo;
    final t = context.verificationText;
    return SubmittedWaitingView(
      title: t('presence.check.handoverTitle'),
      description: retry == null
          ? t('presence.check.handoverDescription')
          : t('presence.review.retrying',
              vars: {'attempt': retry.attempt, 'total': retry.total}),
      retrying: retry != null,
    );
  }
}
