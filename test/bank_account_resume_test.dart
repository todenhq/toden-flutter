import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/bank_account_resume.dart';
import 'package:toden_flutter/src/providers/bank_account_submission.dart';
import 'package:toden_flutter/src/providers/session_progress.dart';
import 'package:toden_flutter/src/providers/session_restore.dart';

// A run whose workflow asks for a bank account was closed after the step and
// continued from a later one: the entry was never saved with progress, so the
// submission carried no bank account and the verification had no bank result
// (2026-12-01). It now rides progress and comes back on resume.
// Mirrors the web SDK's bank-account-resume.test.ts and the RN SDK's
// __tests__/bankAccountResume.test.ts.

const _block = WorkflowBankAccountConfig(enabled: true, countries: ['NG', 'ZA']);

const _entry = BankAccountEntry(
  country: 'ZA',
  bankCode: '470010',
  bankName: 'Capitec Bank',
  values: {'accountNumber': '1234 5678 90', 'accountType': 'savings', 'idNumber': '9001015009087'},
);

VerificationConfig _config(WorkflowBankAccountConfig? bank) => VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      bankAccount: bank,
    );

/// Save, send through the server as JSON, and restore on a fresh flow.
VerificationState _resume(
  VerificationStep step,
  BankAccountEntry? entry,
  WorkflowBankAccountConfig? bank, {
  bool businessFlow = false,
}) {
  final saved = VerificationState(currentStep: step, bankAccount: entry);
  final progress = jsonDecode(jsonEncode(progressFromState(saved))) as Map<String, dynamic>;
  return restoredState(const VerificationState(), progress, bankAccount: bank, businessFlow: businessFlow);
}

Map<String, dynamic> _data(VerificationState s) => progressFromState(s)['data'] as Map<String, dynamic>;

void main() {
  test('is saved with progress with exactly what the submission needs', () {
    expect(_data(const VerificationState(bankAccount: _entry))['bankAccount'], {
      'country': 'ZA',
      'bankCode': '470010',
      'bankName': 'Capitec Bank',
      'values': {'accountNumber': '1234 5678 90', 'accountType': 'savings', 'idNumber': '9001015009087'},
    });
    expect(_data(const VerificationState()).containsKey('bankAccount'), isFalse);
  });

  test('comes back on resume, and the submission carries it', () {
    final s = _resume(VerificationStep.questionnaire, _entry, _block);
    expect(s.bankAccount?.country, 'ZA');
    expect(s.bankAccount?.bankCode, '470010');
    expect(s.bankAccount?.bankName, 'Capitec Bank');
    expect(s.bankAccount?.values, _entry.values);
    expect(s.currentStep, VerificationStep.questionnaire);
    expect(bankAccountBlock(_config(_block), s), {
      'country': 'ZA',
      'bankCode': '470010',
      'accountNumber': '1234567890',
      'accountType': 'savings',
      'idNumber': '9001015009087',
    });
  });

  test('restores nothing from a malformed or old snapshot, and never throws', () {
    for (final bad in <Object?>[
      'NG-0123456789',
      42,
      <Object?>[],
      {'country': 'NG'},
      {'country': 'NG', 'bankCode': '', 'bankName': 'X', 'values': {'accountNumber': '0123456789'}},
      {'country': 'NG', 'bankCode': '058', 'bankName': 'GTBank', 'values': {'accountNumber': 123}},
      {'country': 'NG', 'bankCode': '058', 'bankName': 'GTBank', 'values': {'accountNumber': 'abc'}},
      {'country': 'NG', 'bankCode': '058', 'bankName': 'GTBank', 'values': <String, Object?>{}},
      {'country': 'NG', 'bankCode': '058', 'bankName': 'GTBank', 'values': {'accountNumber': '0123456789', 'idNumber': ''}},
      {'country': 'XX', 'bankCode': '058', 'bankName': 'GTBank', 'values': {'accountNumber': '0123456789'}},
    ]) {
      final s = restoredState(
        const VerificationState(),
        {
          'step': 'id-type',
          'data': {'bankAccount': bad},
        },
        bankAccount: _block,
      );
      expect(s.bankAccount, isNull, reason: '$bad');
      expect(s.currentStep, VerificationStep.idType, reason: '$bad');
    }
  });

  test('is dropped when the step no longer offers its country, or is off', () {
    const kenyaNigeria = WorkflowBankAccountConfig(enabled: true, countries: ['NG', 'KE']);
    expect(_resume(VerificationStep.idType, _entry, kenyaNigeria).bankAccount, isNull);
    expect(_resume(VerificationStep.idType, _entry, const WorkflowBankAccountConfig()).bankAccount, isNull);
    expect(_resume(VerificationStep.idType, _entry, null).bankAccount, isNull);
  });

  test('sends a person past the step back to it when the saved entry cannot be restored, so the step asks again', () {
    const narrowed = WorkflowBankAccountConfig(enabled: true, countries: ['NG']);
    expect(_resume(VerificationStep.questionnaire, _entry, narrowed).currentStep, VerificationStep.bankAccount);
    // A business's flow reaches its key people and applicant capture after the step.
    expect(
      _resume(VerificationStep.businessKeyPeople, _entry, narrowed, businessFlow: true).currentStep,
      VerificationStep.bankAccount,
    );
    // Before the step there is nothing to redo: it asks when they get there.
    expect(_resume(VerificationStep.idType, _entry, narrowed).currentStep, VerificationStep.idType);
    // The step is off now: nothing to ask.
    expect(
      _resume(VerificationStep.questionnaire, _entry, const WorkflowBankAccountConfig()).currentStep,
      VerificationStep.questionnaire,
    );
  });

  test('leaves a skipped optional step skipped: nothing was saved, so nothing is asked again', () {
    final s = _resume(
      VerificationStep.questionnaire,
      null,
      const WorkflowBankAccountConfig(enabled: true, required: false),
    );
    expect(s.bankAccount, isNull);
    expect(s.currentStep, VerificationStep.questionnaire);
  });

  test('checks the restored values as the step does, keeping only the fields it knows', () {
    final ng = {
      'country': 'NG',
      'bankCode': '058',
      'bankName': 'GTBank',
      'values': {'accountNumber': '0123-456 789'},
    };
    expect(restoredBankAccount(ng, _block)?.values, {'accountNumber': '0123-456 789'});
    expect(
      restoredBankAccount({
        ...ng,
        'values': {'accountNumber': '0123456789', 'note': 'x'},
      }, _block)?.values,
      {'accountNumber': '0123456789'},
    );
    expect(
      restoredBankAccount({
        ...ng,
        'values': {'accountNumber': '0123456789', 'accountType': '  '},
      }, _block),
      isNull,
    );
  });
}
