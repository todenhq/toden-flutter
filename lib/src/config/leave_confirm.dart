import '../providers/verification_state.dart' show VerificationStep;

// ─── "Leave verification?" before the flow closes ────────────────────────────
//
// Every way of closing the flow mid-verification asks first
// (widgets/leave_confirm_sheet.dart): the sheet header's X, a full-screen
// screen's own X (the photo camera, the liveness camera), the drag down on the
// iOS sheet, and the system back or a tap on the backdrop from the flow's
// first step. The same rules as the web SDK's lib/leave-confirm.ts and the
// React Native SDK's lib/leaveConfirm.ts.

/// Whether closing asks first. Not when there is nothing to lose or nothing
/// left to do: the consent screen (the opening one, before anything is
/// entered), the submitted screen and its outcomes, a screen that ends the
/// flow (the config error, a cancelled, declined or refused session), and never
/// with `disableClose`, where nothing can close the flow in the first place.
bool asksBeforeLeaving({
  required VerificationStep step,
  required bool ended,
  bool disableClose = false,
}) {
  if (disableClose || ended) return false;
  return step != VerificationStep.consent && step != VerificationStep.submitted;
}

/// Whether the person can come back to finish: the attempt session saves their
/// progress as they go and resumes it for the same user or device
/// (providers/session_progress.dart, session_restore.dart). No session (a start
/// that failed), nothing to come back to.
bool progressResumable(String? sessionId) => sessionId != null && sessionId.isNotEmpty;

/// The sheet's line on what happens to their progress.
String leaveDescriptionKey(bool resumable) =>
    resumable ? 'general.leave.description' : 'general.leave.description.unsaved';
