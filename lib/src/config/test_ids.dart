// The tester's "Test data" picker beside the ID number field (2026-12-12):
// for an ID typed as a number only (no document capture), a small control at
// the end of the field's label row opens a sheet of the ID type's test IDs,
// one per outcome, and picking one fills the field. The list is the server's
// (`GET /sandbox/test-ids`), answered in Sandbox and Development only, so the
// control is never drawn in Production. The environment is the server's
// (`serverConfig.environment`), never the key prefix. Mirrors the web SDK's
// lib/test-ids.ts and the React Native SDK's lib/testIds.ts.

import '../i18n/translate.dart' show TextFn;

/// How an outcome reads at a glance: verified, undecided (not found, an error), failed.
enum TestIdTone { success, warning, danger }

/// One published test ID, as the server lists it.
class SandboxTestId {
  const SandboxTestId({required this.number, required this.outcome, required this.label, required this.tone});

  /// The number, exactly as it goes into the field.
  final String number;

  /// The outcome it gives (a scenario key), translated through `testIds.outcome.<outcome>`.
  final String outcome;

  /// The server's English label, for an outcome this SDK has no text for.
  final String label;
  final TestIdTone tone;

  /// A well-formed server row, else null.
  static SandboxTestId? fromJson(Object? json) {
    if (json is! Map) return null;
    final number = json['number'];
    final outcome = json['outcome'];
    final label = json['label'];
    final tone = switch (json['tone']) {
      'success' => TestIdTone.success,
      'warning' => TestIdTone.warning,
      'danger' => TestIdTone.danger,
      _ => null,
    };
    if (number is! String || number.isEmpty || outcome is! String || label is! String || tone == null) return null;
    return SandboxTestId(number: number, outcome: outcome, label: label, tone: tone);
  }
}

/// The outcomes this SDK has its own words for (those a number-only ID is
/// published with), each to its text key. Any other outcome shows the
/// server's label.
const Map<String, String> kTestIdOutcomeKeys = {
  'verified': 'testIds.outcome.verified',
  'not_found': 'testIds.outcome.notFound',
  'gov_validation_failed': 'testIds.outcome.govValidationFailed',
  'selfie_mismatch': 'testIds.outcome.selfieMismatch',
  'gov_data_mismatch': 'testIds.outcome.govDataMismatch',
  'provider_error': 'testIds.outcome.providerError',
  'unsupported_id_type': 'testIds.outcome.unsupportedIdType',
  'media_not_found': 'testIds.outcome.mediaNotFound',
  'insufficient_credits': 'testIds.outcome.insufficientCredits',
  'system_error': 'testIds.outcome.systemError',
  'id_type_not_enabled': 'testIds.outcome.idTypeNotEnabled',
  'gov_db_check_disabled': 'testIds.outcome.govDbCheckDisabled',
  'sandbox_not_found': 'testIds.outcome.sandboxNotFound',
  'sandbox_failed': 'testIds.outcome.sandboxFailed',
  'age_restricted': 'testIds.outcome.ageRestricted',
  'age_unverified': 'testIds.outcome.ageUnverified',
  'identity_suspended': 'testIds.outcome.identitySuspended',
};

/// PURE. Whether the server environment simulates test IDs: Sandbox and Development, never Production.
bool testIdsOffered(String? environment) => environment == 'SANDBOX' || environment == 'DEVELOPMENT';

/// PURE. Whether the "Test data" control is drawn: test IDs are simulated
/// here, the ID is typed as a number only, and the server listed at least one.
bool testIdsControlShown({
  required String? environment,
  required bool numberOnly,
  required List<SandboxTestId> testIds,
}) =>
    numberOnly && testIdsOffered(environment) && testIds.isNotEmpty;

/// PURE. A row's label: this SDK's text for the outcome, else the server's own.
String testIdLabel(SandboxTestId row, TextFn t) {
  final key = kTestIdOutcomeKeys[row.outcome];
  return key == null ? row.label : t(key);
}

/// PURE. Only well-formed rows from the server, so a bad row never breaks the sheet.
List<SandboxTestId> sandboxTestIdsFrom(Object? body) {
  final list = body is Map ? body['testIds'] : null;
  if (list is! List) return const [];
  return [
    for (final row in list)
      if (SandboxTestId.fromJson(row) case final SandboxTestId parsed) parsed,
  ];
}

/// Picking a row: the field takes the number (formatted as the field formats
/// what is typed), the sheet closes, and focus goes back to the field.
/// Nothing is submitted.
void pickTestId(
  SandboxTestId row, {
  required void Function(String value) fill,
  required void Function() close,
  required void Function() refocus,
}) {
  fill(row.number);
  close();
  refocus();
}

/// Letters and digits only, upper case: how a field's value and a test ID are compared.
String _bare(String value) => value.replaceAll(RegExp(r'[^0-9a-zA-Z]'), '').toUpperCase();

/// PURE. Whether [row] is the ID already in the field (its row shows selected).
bool testIdSelected(SandboxTestId row, String? value) {
  if (value == null || value.isEmpty) return false;
  final number = _bare(row.number);
  return number.isNotEmpty && number == _bare(value);
}

/// PURE. The test ID already in the field, if any: the control then shows its outcome.
SandboxTestId? selectedTestId(List<SandboxTestId> testIds, String? value) {
  for (final row in testIds) {
    if (testIdSelected(row, value)) return row;
  }
  return null;
}
