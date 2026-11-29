import 'package:flutter_riverpod/flutter_riverpod.dart';

// ─── "Leave verification?" is open ───────────────────────────────────────────
//
// True while the question (widgets/leave_confirm_sheet.dart) is up over the
// flow, from any of the closes that ask it: the header X, the liveness or
// photo camera's X, the drag down and the system back from the first step.
// It stays true after Leave: the flow is closing, and nothing underneath may
// start again on its way out.
//
// The liveness step pauses what is timed while it is true
// (LivenessNotifier: the challenge clock, the judging of frames, the shutter's
// wait, the flash and the voice), so someone who stops to answer does not come
// back to a timed-out check, and a Leave never records a failed attempt.
//
// Overridden per flow (widgets/verification_flow_scope.dart), so one flow's
// question never pauses another's.

final leaveQuestionOpenProvider = StateProvider<bool>((ref) => false);
