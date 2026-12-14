import '../providers/verification_state.dart';
import 'business.dart';
import 'website.dart';

// ─── Per-phase validity for the business-details step ────────────────────────
//
// Gated per phase: on the pick screen the detail fields do not exist yet, so
// holding Continue until they are filled would be waiting on inputs that are
// not on screen. Empty is fine (optional unless the workflow says otherwise);
// a malformed value is not. Mirrors the web SDK's isFormValid and the RN SDK's
// businessDetailsValid exactly — keep the three in lockstep.

/// [values] is keyed by the canonical business field names (the same
/// vocabulary `setBusinessField` and `registerPrefillPatch` speak).
bool businessDetailsValid({
  required String phase, // 'pick' | 'details'
  required Map<String, String> values,
  required Map<CompanyInfoField, CompanyInfoMode> modes,
  required String? product,
  required bool numberValid,
  required bool nameRequired,
  required bool showContactEmail,
  // A register asked one region at a time, with no region picked yet.
  bool regionMissing = false,
  // Today (tests); the device's today when left out.
  DateTime? today,
}) {
  String v(String key) => (values[key] ?? '').trim();

  final pickValid = product != null &&
      product.isNotEmpty &&
      numberValid &&
      !regionMissing &&
      (!nameRequired || v('registrationName').isNotEmpty);
  if (phase == 'pick') return pickValid;

  final showCompanyInfo = modes.values.any((m) => m != CompanyInfoMode.off);
  final contactEmailValid =
      v('contactEmail').isEmpty || isValidContactEmail(v('contactEmail'));
  final businessEmailValid =
      v('email').isEmpty || isValidContactEmail(v('email'));
  final companyInfoComplete = modes.entries.every(
    (e) => e.value != CompanyInfoMode.required || v(e.key.key).isNotEmpty,
  );
  // No company is incorporated after today (Core refuses it with 422
  // `invalid_company_info`).
  final incorporationDateValid =
      modes[CompanyInfoField.dateOfIncorporation] == CompanyInfoMode.off ||
          !isFutureIsoDate(v('dateOfIncorporation'), today: today);
  return pickValid &&
      (!showContactEmail || contactEmailValid) &&
      (!showCompanyInfo ||
          (businessEmailValid &&
              isValidWebsite(v('website')) &&
              companyInfoComplete &&
              incorporationDateValid));
}

/// [date] as `YYYY-MM-DD`, on its own calendar day.
String _isoDay(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Whether [value] is a real `YYYY-MM-DD` day after [today] (default: the
/// device's today). Anything that is not a date is not "in the future".
bool isFutureIsoDate(String? value, {DateTime? today}) {
  final text = (value ?? '').trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return false;
  final date = DateTime.tryParse(text);
  // DateTime rolls 31 February over into March: not a real day.
  if (date == null || _isoDay(date) != text) return false;
  return text.compareTo(_isoDay(today ?? DateTime.now())) > 0;
}

/// The current business field values, in the canonical-key vocabulary the
/// validity check and the register prefill both read.
Map<String, String> businessFieldValues(VerificationState s) => {
      'registrationNumber': s.registrationNumber ?? '',
      'registrationName': s.registrationName ?? '',
      'contactEmail': s.businessContactEmail ?? '',
      'address': s.businessAddress ?? '',
      'email': s.businessEmail ?? '',
      'phone': s.businessPhone ?? '',
      'website': s.businessWebsite ?? '',
      'dateOfIncorporation': s.businessDateOfIncorporation ?? '',
      'taxId': s.businessTaxId ?? '',
      'vatNumber': s.businessVatNumber ?? '',
      'companyType': s.businessCompanyType ?? '',
      'natureOfBusiness': s.businessNatureOfBusiness ?? '',
    };

/// Whether the check panel has anything to say. Found/skipped/idle stay
/// silent, and so does 'checking' — the loader lives INSIDE the Continue
/// button, since that is the thing the person just pressed.
bool checkPanelVisible(String status) =>
    status == 'not_found' ||
    status == 'register_gap' ||
    status == 'limit_reached' ||
    status == 'unavailable';
