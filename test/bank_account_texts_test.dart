import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/i18n/defaults_bank_account.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/screens/consent_process_steps.dart';

// ─── The bank account step's texts ───────────────────────────────────────────
//
// The step's own copy is the catalogue's `bankAccount` group, as on web, a
// person's and a business's apart. None of it is customisable: the editor's
// list stays at its 300 cap (user decision 2026-11-29). Every key and its
// wording is the web SDK's.

const _web = [
  '../sdk-react/src/i18n/groups/bankAccount.ts',
  '../sdk-react/src/i18n/groups/welcome-process.ts',
];

/// key → default, read out of the web group sources.
Map<String, String> _webDefaults() {
  final entry = RegExp(
    r'''key:\s*'([^']+)'[\s\S]*?default:\s*(?:'((?:\\.|[^'\\])*)'|"((?:\\.|[^"\\])*)")''',
  );
  final out = <String, String>{};
  for (final path in _web) {
    for (final m in entry.allMatches(File(path).readAsStringSync())) {
      out[m.group(1)!] = (m.group(2) ?? m.group(3) ?? '').replaceAllMapped(RegExp(r'''\\(['"])'''), (q) => q.group(1)!);
    }
  }
  return out;
}

VerificationConfig _config() => const VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      bankAccount: WorkflowBankAccountConfig(enabled: true),
    );

void main() {
  final present = _web.every((p) => File(p).existsSync());

  test('every key and its wording is the web SDK\'s', () {
    final web = _webDefaults();
    final drift = {...kBankAccountTextDefaults, ...kBankAccountTexts}
        .entries
        .where((e) => web[e.key] != e.value)
        .map((e) => '${e.key}: ours ${e.value}, web ${web[e.key]}')
        .toList();
    expect(drift, isEmpty);
    expect(web.keys.where((k) => k.startsWith('bankAccount.')).toSet(),
        {...kBankAccountTextDefaults.keys, ...kBankAccountTexts.keys}.where((k) => k.startsWith('bankAccount.')).toSet());
  }, skip: present ? false : 'needs the monorepo: the web SDK is not here');

  test('none of its texts is customisable', () {
    for (final key in kBankAccountTexts.keys) {
      expect(kCustomisableTextKeys.contains(key), isFalse, reason: key);
    }
  });

  test('reads the consent row for a person and a business apart', () {
    List<String> labels(bool business) =>
        consentProcessSteps(_config(), isBusiness: business, scope: null, t: defaultText).map((s) => s.label).toList();
    expect(labels(false), contains('Confirm your bank account'));
    expect(labels(true), contains("Confirm the business's bank account"));
  });

  test('the field problems read as they always did', () {
    const accountType = BankAccountField(
      key: 'accountType',
      label: 'Account type',
      kind: BankAccountFieldKind.select,
      options: [BankAccountFieldOption('cheque', 'Cheque')],
    );
    const kenya = BankAccountField(
      key: 'accountNumber', label: 'Account number', kind: BankAccountFieldKind.digits, minLength: 5, maxLength: 20,
    );
    expect(bankAccountSelectHint(accountType), 'Choose the account type');
    expect(validateBankAccount(const [accountType, kenya], bankCode: '', values: const {'accountNumber': '12'}), {
      'bank': 'Choose your bank.',
      'accountType': 'Choose the account type.',
      'accountNumber': 'Enter the account number: 5 to 20 digits.',
    });
  });
}
