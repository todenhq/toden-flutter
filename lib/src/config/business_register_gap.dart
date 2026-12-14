// ─── A company the register cannot find can still continue ───────────────────
//
// A register that cannot find a company is not proof it does not exist, so in
// a KYB flow the server adds `registerGap` to a `found: false` answer from
// `POST /business/select`: the company details the applicant must type in
// instead (`requiredFields`). The flow continues, and on the details screen
// each of those fields is shown and required, whatever the workflow set for
// it; nothing is prefilled, because there is no record. The workflow decides
// the outcome, and the server enforces the same fields at submission (422
// `missing_company_info`). Without `registerGap` (an older server),
// `found: false` still stops the flow, exactly as before.
//
// The applicant can also choose to type the company in from the start ("Not in
// the registry?" under the search). The check then settles as `manual`: no
// register is asked when they continue (Core checks the number at submission),
// nothing is prefilled, no "could not find" note shows, and the details screen
// requires the same fields as a gap with no list (the fallback below), the
// registration number as always. Going back to the search clears it.
//
// Mirrors the web SDK's lib/business-register-gap.ts and the RN SDK's
// config/businessRegisterGap.ts. Change all three together.

import 'business.dart';

/// The registered business name's key among the fields a gap can require;
/// every other key is a [CompanyInfoField]'s.
const String registerGapNameField = 'registrationName';

/// What the details screen asks for when the server names no fields.
const List<String> registerGapFallbackFields = [
  registerGapNameField,
  'address',
  'dateOfIncorporation',
  'companyType',
];

bool _isRegisterGapField(Object? value) =>
    value == registerGapNameField ||
    CompanyInfoField.values.any((f) => f.key == value);

/// The fields a `found: false` answer asks the applicant to type in, or null
/// when it carries no `registerGap` (an older server: the flow stops). A key
/// this SDK has no input for is dropped, since nobody could fill it; an empty
/// list falls back to the name, address, incorporation date and company type.
List<String>? registerGapRequiredFields(Map<String, dynamic> json) {
  final gap = json['registerGap'];
  if (gap is! Map) return null;
  final served = gap['requiredFields'];
  final fields = served is List
      ? served.where(_isRegisterGapField).cast<String>().toSet().toList()
      : const <String>[];
  return fields.isNotEmpty ? fields : List.of(registerGapFallbackFields);
}

/// The check status of a company the applicant chose to type in.
const String manualEntryStatus = 'manual';

/// Whether the applicant chose to type the company in rather than pick it from
/// the search: the register is not asked until submission, and a change to
/// the number or country keeps the choice (it is not an answer about a
/// company, so there is nothing stale to clear).
bool isManualEntry(String status) => status == manualEntryStatus;

/// The fields the details screen must have typed in, or null when the
/// workflow's own requirements stand: what a register gap asked for, or the
/// fallback list when the applicant chose to type the company in.
List<String>? _typedInFields(String status, List<String>? registerGapFields) {
  if (isManualEntry(status)) return registerGapFallbackFields;
  return status == 'register_gap' ? registerGapFields : null;
}

/// Whether the company information section says its details are checked
/// against the register's record. Not when the register could not find the
/// company or the applicant typed it in: nothing came from a register.
bool registerRecordNoteShown(String status) =>
    status != manualEntryStatus && status != 'register_gap';

/// Whether a settled check lets the applicant past the details step.
bool businessCheckContinues(String status) => status != 'not_found';

/// What the details screen requires: each company field's mode, and whether
/// the registered name is required.
typedef DetailsRequirements = ({
  Map<CompanyInfoField, CompanyInfoMode> modes,
  bool nameRequired,
});

/// The details screen's requirements once the register has answered (or the
/// applicant chose to type the company in). While the register could not
/// find the company, every field it asked for is shown and required, even one
/// the workflow had optional or off; typed in by choice, the fallback fields
/// are; otherwise the workflow's own requirements stand.
DetailsRequirements detailsRequirementsForCheck(
  DetailsRequirements base, {
  required String status,
  required List<String>? registerGapRequiredFields,
}) {
  final fields = _typedInFields(status, registerGapRequiredFields);
  if (fields == null || fields.isEmpty) return base;
  return (
    modes: {
      for (final entry in base.modes.entries)
        entry.key: fields.contains(entry.key.key)
            ? CompanyInfoMode.required
            : entry.value,
    },
    nameRequired: base.nameRequired || fields.contains(registerGapNameField),
  );
}
