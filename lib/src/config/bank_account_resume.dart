import '../providers/verification_state.dart';
import 'bank_account.dart';

// ─── The bank account step's entry across a resumed session ──────────────────
//
// The entry rides session progress (`data.bankAccount`) with exactly what the
// submission needs, the same way the ID number does, so a run closed after the
// step and continued later still submits the account (2026-12-01: a resumed run
// lost it and its verification had no bank result).
//
// Restored validate-and-drop: a malformed or old snapshot restores nothing and
// never breaks the flow. An entry restores only while the workflow's step is
// still on and still offers its country, and only when it still passes the
// step's own field checks. One that was saved but cannot be restored sends a
// person who had moved past the step back to it, so the step asks again
// instead of the run submitting without an account.
//
// The screen does not record a skip (an optional step skipped leaves no entry),
// so nothing is restored for one: a skipped optional step stays skipped.
//
// Same rule as the web SDK's lib/bank-account-resume.ts and the React Native
// SDK's lib/bankAccountResume.ts. Change all three together.

/// Each field the entry can carry, checked as the step checks it. The served
/// lengths and choices are not known offline; the server checks those again at
/// submit and its refusal sends the person back to the step.
const Map<String, BankAccountField> _fieldRules = {
  'accountNumber': BankAccountField.accountNumber,
  'accountType': BankAccountField(key: 'accountType', label: 'Account type', kind: BankAccountFieldKind.text),
  'idNumber': BankAccountField(key: 'idNumber', label: 'ID number', kind: BankAccountFieldKind.digits),
  'registrationNumber':
      BankAccountField(key: 'registrationNumber', label: 'Registration number', kind: BankAccountFieldKind.text),
};

/// Steps a person's flow reaches only after the bank account step.
const Set<VerificationStep> _afterBankAccount = {
  VerificationStep.questionnaire,
  VerificationStep.submitted,
};

/// Steps a business's flow reaches only after the bank account step: the rest
/// of its section, then the applicant's own capture.
const Set<VerificationStep> _afterBankAccountBusiness = {
  VerificationStep.questionnaire,
  VerificationStep.businessKeyPeople,
  VerificationStep.applicantRole,
  VerificationStep.countrySelect,
  VerificationStep.idType,
  VerificationStep.documentCapture,
  VerificationStep.idInput,
  VerificationStep.nfc,
  VerificationStep.liveness,
  VerificationStep.submitted,
};

/// PURE. The progress copy of an entry: what the submission needs, nothing more.
Map<String, dynamic> bankAccountProgressJson(BankAccountEntry entry) => {
      'country': entry.country,
      'bankCode': entry.bankCode,
      'bankName': entry.bankName,
      'values': {
        for (final key in _fieldRules.keys)
          if (entry.values[key] != null) key: entry.values[key],
      },
    };

/// PURE. The saved entry, when it can be submitted on this flow: the step is
/// on, its country is still offered, and every value passes the step's checks.
/// Anything else is null.
BankAccountEntry? restoredBankAccount(Object? raw, WorkflowBankAccountConfig? block) {
  final step = bankAccountStepFor(block);
  if (step == null || raw is! Map) return null;
  final country = raw['country'];
  final bankCode = raw['bankCode'];
  final bankName = raw['bankName'];
  if (country is! String || !isBankAccountCountry(country) || !step.countries.contains(country)) return null;
  if (bankCode is! String || bankCode.trim().isEmpty || bankName is! String) return null;
  final rawValues = raw['values'];
  if (rawValues is! Map) return null;
  final values = <String, String>{};
  for (final key in _fieldRules.keys) {
    if (!rawValues.containsKey(key)) continue;
    final value = rawValues[key];
    if (value is! String) return null;
    values[key] = value;
  }
  // The account number is always asked; the others only where the country asks them.
  final fields = [
    for (final e in _fieldRules.entries)
      if (e.key == 'accountNumber' || values.containsKey(e.key)) e.value,
  ];
  if (validateBankAccount(fields, bankCode: bankCode, values: values).isNotEmpty) return null;
  return BankAccountEntry(country: country, bankCode: bankCode, bankName: bankName, values: values);
}

/// PURE. Where to resume: the bank account step when an entry was saved but
/// cannot be restored while the step is still on and the saved step lies past
/// it, else the saved step.
VerificationStep bankAccountResumeStep(
  VerificationStep step, {
  required Object? saved,
  required BankAccountEntry? restored,
  required WorkflowBankAccountConfig? block,
  required bool business,
}) {
  if (restored != null || saved == null || bankAccountStepFor(block) == null) return step;
  final after = business ? _afterBankAccountBusiness : _afterBankAccount;
  return after.contains(step) ? VerificationStep.bankAccount : step;
}
