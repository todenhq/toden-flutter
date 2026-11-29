import '../config/bank_account.dart';
import '../config/scope.dart';
import '../config/verification_config.dart';
import 'verification_state.dart';

// The bank account step's part of the /verify body (config/bank_account.dart).
// Mirrors the RN SDK's store/bank-account-submission.ts.

/// The flow's bank account step, or null when it has none.
BankAccountStep? bankAccountStepOf(VerificationConfig config) =>
    bankAccountStepFor(config.bankAccount);

/// Whether this is a business's flow, whose account must be in the registered name.
bool bankAccountForBusiness(VerificationConfig config) => isBusinessApplication(config.subjectType, config.scope);

/// The country the step starts on: the ID's on a person's flow, the registry's
/// on a business's. The person can pick another the workflow offers.
String? bankAccountCountryOf(VerificationConfig config, VerificationState state) {
  if (bankAccountForBusiness(config)) return state.businessCountry ?? config.business?.country;
  return state.selectedCountry ?? config.country;
}

/// The `/verify` bank account block, or null when the flow has no step here or the person skipped it.
Map<String, dynamic>? bankAccountBlock(VerificationConfig config, VerificationState state) {
  final step = bankAccountStepOf(config);
  final entry = state.bankAccount;
  if (step == null || entry == null || !step.countries.contains(entry.country)) return null;
  return bankAccountPayload(entry);
}
