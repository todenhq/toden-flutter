import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/config/submit_recovery.dart';
import 'package:toden_flutter/src/providers/bank_account_submission.dart';
import 'package:toden_flutter/src/providers/step_order.dart';

// The bank account step: when it shows, what it asks and what it sends.
// Mirrors the RN SDK's __tests__/bankAccount.test.ts.

const _accountNumber = BankAccountField(
  key: 'accountNumber', label: 'Account number', kind: BankAccountFieldKind.digits, minLength: 10, maxLength: 10,
);
const _accountType = BankAccountField(
  key: 'accountType',
  label: 'Account type',
  kind: BankAccountFieldKind.select,
  options: [BankAccountFieldOption('current', 'Current (cheque)'), BankAccountFieldOption('savings', 'Savings')],
);
const _idNumber = BankAccountField(
  key: 'idNumber', label: 'South African ID number', kind: BankAccountFieldKind.digits, minLength: 13, maxLength: 13,
);
const _registrationNumber = BankAccountField(
  key: 'registrationNumber', label: 'Company registration number', kind: BankAccountFieldKind.text, minLength: 2, maxLength: 40,
);

VerificationConfig _config({WorkflowBankAccountConfig? bank, bool business = false}) => VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      bankAccount: bank,
      subjectType: business ? 'business' : 'individual',
      business: business ? WorkflowBusinessConfig.fromJson({'country': 'NG'}) : null,
    );

void main() {
  group('when the step shows', () {
    test('only for a workflow that switched it on', () {
      expect(bankAccountStepFor(null), isNull);
      expect(bankAccountStepFor(const WorkflowBankAccountConfig()), isNull);
      final step = bankAccountStepFor(const WorkflowBankAccountConfig(enabled: true))!;
      expect(step.required, isTrue);
      expect(step.countries, ['NG', 'KE', 'ZA']);
    });

    test('reads the workflow block, offering only the countries it names', () {
      final block = WorkflowBankAccountConfig.fromJson({'enabled': true, 'required': false, 'countries': ['ZA', 'GH']});
      final step = bankAccountStepFor(block)!;
      expect(step.required, isFalse);
      expect(step.countries, ['ZA']);
    });

    test('starts on the ID country when offered, else the first', () {
      expect(startingBankCountry(['NG', 'KE', 'ZA'], 'KE'), 'KE');
      expect(startingBankCountry(['NG', 'KE'], 'ZA'), 'NG');
      expect(startingBankCountry(['ZA'], null), 'ZA');
    });

    test('comes after the address steps, before the questionnaire', () {
      final order = buildStepOrder(
        _config(bank: const WorkflowBankAccountConfig(enabled: true)).copyWith(
          questionnaire: QuestionnaireConfig.fromJson({
            'enabled': true,
            'fields': [{'key': 'q', 'label': 'Q', 'type': 'text'}],
          }),
        ),
        const VerificationState(),
      );
      final bank = order.indexOf(VerificationStep.bankAccount);
      expect(bank, greaterThan(order.indexOf(VerificationStep.idType)));
      expect(bank, lessThan(order.indexOf(VerificationStep.questionnaire)));
      expect(buildStepOrder(_config(), const VerificationState()), isNot(contains(VerificationStep.bankAccount)));
    });

    test('once on a multi-ID flow, after the last ID, before the questionnaire', () {
      final config = _config(bank: const WorkflowBankAccountConfig(enabled: true)).copyWith(
        multiId: const MultiIdConfig(count: 2, minPassed: 2),
        questionnaire: QuestionnaireConfig.fromJson({
          'enabled': true,
          'fields': [{'key': 'q', 'label': 'Q', 'type': 'text'}],
        }),
      );
      // Both IDs committed: the run is past the loop.
      const state = VerificationState(multiIdSlots: [MultiIdSlot(idType: 'bvn'), MultiIdSlot(idType: 'nin')]);
      final order = buildStepOrder(config, state);
      expect(order.where((s) => s == VerificationStep.bankAccount).length, 1);
      final bank = order.indexOf(VerificationStep.bankAccount);
      expect(bank, greaterThan(order.indexOf(VerificationStep.idType)));
      expect(bank, lessThan(order.indexOf(VerificationStep.questionnaire)));
      if (order.contains(VerificationStep.liveness)) expect(bank, greaterThan(order.indexOf(VerificationStep.liveness)));
    });

    test('on a business flow, in the company section', () {
      final order = buildStepOrder(_config(bank: const WorkflowBankAccountConfig(enabled: true), business: true), const VerificationState());
      expect(order, contains(VerificationStep.bankAccount));
      expect(order.indexOf(VerificationStep.bankAccount), greaterThan(order.indexOf(VerificationStep.businessDetails)));
    });

    test('a refusal about the account sends the person back to it', () {
      final order = buildStepOrder(_config(bank: const WorkflowBankAccountConfig(enabled: true)), const VerificationState());
      expect(recoveryStepFor('unknown_bank', order), VerificationStep.bankAccount);
      expect(recoveryStepFor('bank_account_id_number_required', order), VerificationStep.bankAccount);
    });
  });

  group('what it asks', () {
    test('does not ask a South African ID number a South African national ID already gives', () {
      final fields = [_accountNumber, _accountType, _idNumber];
      expect(fieldsToAsk(fields, country: 'ZA', idType: 'national-id', business: false).map((f) => f.key), ['accountNumber', 'accountType']);
      expect(fieldsToAsk(fields, country: 'ZA', idType: 'passport', business: false).map((f) => f.key), ['accountNumber', 'accountType', 'idNumber']);
      expect(fieldsToAsk(fields, country: 'NG', idType: 'national-id', business: false).length, 3);
      expect(fieldsToAsk([_accountNumber, _registrationNumber], country: 'ZA', idType: null, business: true).map((f) => f.key), ['accountNumber']);
    });

    test('does not ask it when any of a multi-ID flow\'s IDs is the South African national ID', () {
      final fields = [_accountNumber, _accountType, _idNumber];
      List<String> keys(List<String> slots) =>
          fieldsToAsk(fields, country: 'ZA', idType: null, business: false, slotIdTypes: slots).map((f) => f.key).toList();
      expect(keys(['passport', 'national-id']), ['accountNumber', 'accountType']);
      expect(keys(['passport', 'drivers-license']), ['accountNumber', 'accountType', 'idNumber']);
    });

    test('names what is wrong in words a person can act on', () {
      final errors = validateBankAccount([_accountNumber, _accountType, _idNumber], bankCode: '', values: {'accountNumber': '0123'});
      expect(errors['bank'], 'Choose your bank.');
      expect(errors['accountNumber'], 'Enter the account number: 10 digits.');
      expect(errors['accountType'], 'Choose the account type.');
      expect(errors['idNumber'], 'Enter the South African ID number: 13 digits.');
      expect(
        validateBankAccount([_accountNumber], bankCode: '044', values: {'accountNumber': '012 345-0000'}),
        isEmpty,
      );
    });

    test('reads the served fields and banks, dropping what it cannot use', () {
      final field = BankAccountField.fromJson({
        'key': 'accountType', 'label': 'Account type', 'kind': 'select',
        'options': [{'value': 'savings', 'label': 'Savings'}, {'value': 3}],
      })!;
      expect(field.kind, BankAccountFieldKind.select);
      expect(field.options.map((o) => o.value), ['savings']);
      expect(Bank.fromJson({'code': '044', 'name': 'Access Bank', 'logo': 'https://x/044.png', 'logoColor': '#fe5201'})!.logoColor, '#fe5201');
      expect(Bank.fromJson({'code': '', 'name': 'No code'}), isNull);
    });
  });

  group('what it sends', () {
    test('the country, the bank and each value, digits cleaned', () {
      const entry = BankAccountEntry(
        country: 'ZA',
        bankCode: '250655',
        bankName: 'First National Bank (FNB)',
        values: {'accountNumber': '6200 123-0000', 'accountType': 'savings', 'idNumber': '800101 5009 087'},
      );
      expect(bankAccountPayload(entry), {
        'country': 'ZA',
        'bankCode': '250655',
        'accountNumber': '62001230000',
        'accountType': 'savings',
        'idNumber': '8001015009087',
      });
    });

    test('nothing when the flow has no step, the person skipped it, or the country is not offered', () {
      const entry = BankAccountEntry(country: 'NG', bankCode: '044', bankName: 'Access Bank', values: {'accountNumber': '0123450000'});
      final withStep = _config(bank: const WorkflowBankAccountConfig(enabled: true));
      expect(bankAccountBlock(withStep, const VerificationState(bankAccount: entry)), isNotNull);
      expect(bankAccountBlock(_config(), const VerificationState(bankAccount: entry)), isNull);
      expect(bankAccountBlock(withStep, const VerificationState()), isNull);
      final zaOnly = _config(bank: const WorkflowBankAccountConfig(enabled: true, countries: ['ZA']));
      expect(bankAccountBlock(zaOnly, const VerificationState(bankAccount: entry)), isNull);
    });

    test('the account on a multi-ID submission too', () {
      const entry = BankAccountEntry(country: 'NG', bankCode: '044', bankName: 'Access Bank', values: {'accountNumber': '0123450000'});
      final multi = _config(bank: const WorkflowBankAccountConfig(enabled: true)).copyWith(
        multiId: const MultiIdConfig(count: 2, minPassed: 2),
      );
      const state = VerificationState(bankAccount: entry, multiIdSlots: [MultiIdSlot(idType: 'bvn'), MultiIdSlot(idType: 'nin')]);
      expect(bankAccountBlock(multi, state), {'country': 'NG', 'bankCode': '044', 'accountNumber': '0123450000'});
    });

    test('starts on the ID country for a person, the registry country for a business', () {
      final person = _config(bank: const WorkflowBankAccountConfig(enabled: true));
      expect(bankAccountCountryOf(person, const VerificationState(selectedCountry: 'KE')), 'KE');
      expect(bankAccountCountryOf(person, const VerificationState()), 'NG');
      final business = _config(bank: const WorkflowBankAccountConfig(enabled: true), business: true);
      expect(bankAccountCountryOf(business, const VerificationState(businessCountry: 'ZA')), 'ZA');
    });
  });
}
