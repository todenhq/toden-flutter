import 'package:flutter/material.dart';

import 'submitted_waiting_view.dart';
import '../i18n/text_scope.dart';
import '../widgets/ready_primer_content.dart' show inSentence;

// ─── Handing over without the review ────────────────────────────────────────
//
// What the document step shows while a scan moves straight on, with the review
// screen switched off: the photo is uploading and being checked, and there is
// nothing to do. A problem brings the review back. A loading state, so fixed
// wording, outside the customisable texts. Mirrors the RN DocumentHandover.

class DocumentHandover extends StatelessWidget {
  final ({int attempt, int total})? retryInfo;

  /// The chosen ID's short name, so the title names it: "Checking your
  /// passport" (2026-12-08).
  final String documentName;

  const DocumentHandover({super.key, this.retryInfo, required this.documentName});

  @override
  Widget build(BuildContext context) {
    final retry = retryInfo;
    return SubmittedWaitingView(
      title: context.verificationText('uploadDocument.handover.title',
          vars: {'document': inSentence(documentName)}),
      description: retry == null
          ? context.verificationText('uploadDocument.handover.description')
          : context.verificationText('uploadDocument.review.retrying',
              vars: {'attempt': retry.attempt, 'total': retry.total}),
      retrying: retry != null,
    );
  }
}
