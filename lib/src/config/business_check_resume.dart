import '../providers/verification_state.dart';
import 'business_register_gap.dart';

// ─── The business check across a resumed session ─────────────────────────────
//
// The details screen and the submission depend on how the check settled: a
// register gap requires the fields the server named, and a company typed in by
// choice requires the fallback list and asks no register. Without this in the
// saved progress a session resumed past the details step forgot both, so the
// form asked the workflow's fields only and Core refused the submission with
// 422 `missing_company_info`.
//
// Only those two answers are saved, and only what rebuilds them: the status,
// the fields a gap asked for, and the number that was checked (so a press of
// Continue on the details step does not ask the register again). Never the
// register's company record or its key people: that is personal data, and the
// server holds it. A `found` or `not_found` answer is not saved; a resumed
// session asks again. The region and company type ride the saved business
// fields (session_progress.dart). A snapshot that does not read as one of the
// two restores nothing.
//
// Mirrors the web SDK's lib/business-check-resume.ts and the RN SDK's
// config/businessCheckResume.ts. Change all three together.

/// The check as the snapshot saves it under `data.businessCheck`, or null
/// when there is nothing a resume needs to rebuild.
Map<String, dynamic>? businessCheckProgressJson(BusinessCheckState check) {
  if (isManualEntry(check.status)) return {'status': manualEntryStatus};
  if (check.status != 'register_gap') return null;
  final fields = check.registerGapRequiredFields;
  final number = check.checkedNumber;
  return {
    'status': 'register_gap',
    if (fields != null && fields.isNotEmpty) 'registerGapRequiredFields': List.of(fields),
    if (number != null && number.isNotEmpty) 'checkedNumber': number,
  };
}

/// The check a saved snapshot rebuilds, or null (nothing saved, or a shape
/// this build cannot read). A gap's fields are read as a fresh answer is, so
/// an unknown key is dropped and an empty list falls back.
BusinessCheckState? restoredBusinessCheck(Object? saved) {
  if (saved is! Map) return null;
  final status = saved['status'];
  if (status == manualEntryStatus) return const BusinessCheckState(status: manualEntryStatus);
  if (status != 'register_gap') return null;
  final number = saved['checkedNumber'];
  return BusinessCheckState(
    status: 'register_gap',
    registerGapRequiredFields: registerGapRequiredFields({
      'registerGap': {'requiredFields': saved['registerGapRequiredFields']},
    }),
    checkedNumber: number is String && number.isNotEmpty ? number : null,
  );
}
