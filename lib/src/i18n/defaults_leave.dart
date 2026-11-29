// "Leave verification?", asked before the flow closes mid-verification
// (widgets/leave_confirm_sheet.dart). The description says what happens to
// their progress: kept when the attempt saves it (a session), so they can come
// back to finish; otherwise lost.
//
// Not customisable: the editor's list stays at its 300 cap (user decision
// 2026-11-29), so the shared contract (test/customisable_texts_vectors.json)
// carries none of them; resolveText reads them as a fallback. Mirrors the web
// SDK's i18n/groups/general-leave.ts and the React Native SDK's i18n/leave.ts
// (keys and wording, byte for byte), pinned by leave_confirm_test.dart.

const Map<String, String> kLeaveTexts = {
  'general.leave.title': 'Leave verification?',
  'general.leave.description': 'Your progress is saved, so you can come back and finish later.',
  'general.leave.description.unsaved': "Your progress won't be saved, so you'll need to start again.",
  'general.leave.stay': 'Keep going',
  'general.leave.confirm': 'Leave',
};
