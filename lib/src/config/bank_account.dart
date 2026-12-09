// ─── Bank account step ────────────────────────────────────────────────────────
// After the identity capture, the person picks the account's country, their
// bank, and fills in what that country's banks check; the server asks the
// bank whether the account is held in the name their identity check
// established. Mirrors the RN SDK's config/bankAccount.ts.
//
// The workflow decides (its `bankAccount` block; absent or `enabled: false`
// means no step). The server serves the block only while the feature is on
// for the organisation, and re-checks everything at submit: this module only
// decides whether to show the step and catches what a person can fix before
// they spend a round trip.
//
//   - the person picks the account's country among the workflow's countries
//     (NG, KE, ZA), starting on their ID's (or the business's registry's)
//     when it is one of them. On a multi-ID flow the step comes once, after
//     every ID, and the server checks the account against every ID that passed
//   - the fields each country needs come from the server with its bank list
//     (South Africa also asks the account type and who holds the account)

import '../i18n/translate.dart';

const List<String> kBankAccountCountries = ['NG', 'KE', 'ZA'];

/// Whether [value] is a country a bank account can be checked in.
bool isBankAccountCountry(String? value) => value != null && kBankAccountCountries.contains(value);

/// The workflow's `bankAccount` block, as the server serves it.
class WorkflowBankAccountConfig {
  final bool enabled;

  /// Absent means required: the person cannot continue without an account.
  final bool required;

  /// The countries offered; empty means all three.
  final List<String> countries;

  const WorkflowBankAccountConfig({this.enabled = false, this.required = true, this.countries = const []});

  factory WorkflowBankAccountConfig.fromJson(Map<String, dynamic> json) => WorkflowBankAccountConfig(
        enabled: json['enabled'] == true,
        required: json['required'] != false,
        countries: json['countries'] is List
            ? [for (final c in json['countries'] as List) if (c is String && isBankAccountCountry(c)) c]
            : const [],
      );
}

/// The step for this flow: whether it is required and the countries an account can be in.
class BankAccountStep {
  final bool required;
  final List<String> countries;
  const BankAccountStep({required this.required, required this.countries});
}

/// The step for this flow, or null when there is none (no block, or switched
/// off). A multi-ID flow has it too, once, after every ID.
BankAccountStep? bankAccountStepFor(WorkflowBankAccountConfig? block) {
  if (block == null || !block.enabled) return null;
  final countries = [
    for (final c in kBankAccountCountries)
      if (block.countries.isEmpty || block.countries.contains(c)) c,
  ];
  return BankAccountStep(required: block.required, countries: countries);
}

/// The country the step starts on: the ID's (or registry's) when offered, else the first offered.
String startingBankCountry(List<String> countries, String? preferred) =>
    preferred != null && countries.contains(preferred) ? preferred : countries.first;

/// One bank the person can pick, with the code the submission sends.
class Bank {
  final String code;
  final String name;

  /// A public URL of the bank's logo, or null when there is none: a bank icon is drawn instead.
  final String? logo;

  /// The colour the logo is known by (`#rrggbb`), for the ring around it.
  final String? logoColor;

  const Bank({required this.code, required this.name, this.logo, this.logoColor});

  static Bank? fromJson(Map<String, dynamic> json) {
    final code = json['code'];
    final name = json['name'];
    if (code is! String || name is! String || code.isEmpty) return null;
    final logo = json['logo'];
    final color = json['logoColor'];
    return Bank(
      code: code,
      name: name,
      logo: logo is String && logo.isNotEmpty ? logo : null,
      logoColor: color is String && color.isNotEmpty ? color : null,
    );
  }
}

/// What a field holds: digits (spaces and dashes ignored), free text, or one of its options.
enum BankAccountFieldKind { digits, text, select }

class BankAccountFieldOption {
  final String value;
  final String label;
  const BankAccountFieldOption(this.value, this.label);
}

/// One field a bank account check needs, as the server serves it with the
/// bank list (GET /bank-account/banks): what each country's banks check, for
/// a person or a business. The screen draws these; it hard-codes none.
class BankAccountField {
  /// `accountNumber`, `accountType`, `idNumber` or `registrationNumber`.
  final String key;
  final String label;
  final BankAccountFieldKind kind;
  final int? minLength;
  final int? maxLength;
  final List<BankAccountFieldOption> options;
  final String? placeholder;
  final String? hint;

  /// The key of a label this SDK writes itself (the older servers' field);
  /// null for a label the server serves, which is shown as it came.
  final String? labelKey;

  const BankAccountField({
    required this.key,
    required this.label,
    required this.kind,
    this.minLength,
    this.maxLength,
    this.options = const [],
    this.placeholder,
    this.hint,
    this.labelKey,
  });

  /// The label as the person reads it: this SDK's own in the flow language,
  /// else the server's.
  String labelIn(TextFn t) => labelKey == null ? label : t(labelKey!);

  /// The field a server older than the served fields still needs.
  static const accountNumber = BankAccountField(
    key: 'accountNumber',
    label: 'Account number',
    labelKey: 'bankAccount.field.accountNumber',
    kind: BankAccountFieldKind.digits,
  );

  static BankAccountField? fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final label = json['label'];
    if (key is! String || label is! String) return null;
    final kind = switch (json['kind']) {
      'digits' => BankAccountFieldKind.digits,
      'select' => BankAccountFieldKind.select,
      _ => BankAccountFieldKind.text,
    };
    final rawOptions = json['options'];
    return BankAccountField(
      key: key,
      label: label,
      kind: kind,
      minLength: json['minLength'] is int ? json['minLength'] as int : null,
      maxLength: json['maxLength'] is int ? json['maxLength'] as int : null,
      options: rawOptions is List
          ? [
              for (final o in rawOptions.whereType<Map>())
                if (o['value'] is String && o['label'] is String)
                  BankAccountFieldOption(o['value'] as String, o['label'] as String),
            ]
          : const [],
      placeholder: json['placeholder'] is String ? json['placeholder'] as String : null,
      hint: json['hint'] is String ? json['hint'] as String : null,
    );
  }
}

/// What the person entered.
class BankAccountEntry {
  /// The account's country, picked on the step.
  final String country;
  final String bankCode;
  final String bankName;

  /// Each field's value, by its key.
  final Map<String, String> values;

  const BankAccountEntry({required this.country, required this.bankCode, required this.bankName, required this.values});
}

/// The fields to ask. Who holds a South African account is checked against
/// the verified identity when that identity already gives it: a person's
/// South African national ID (the 13-digit number; a passport's number is not
/// it; on a multi-ID flow, any of their IDs), a business's South African
/// registry. Then the step does not ask again.
List<BankAccountField> fieldsToAsk(
  List<BankAccountField> fields, {
  required String? country,
  required String? idType,
  required bool business,
  // A multi-ID flow's committed IDs (the picked one is cleared once the last is committed).
  List<String> slotIdTypes = const [],
}) {
  if (country != 'ZA') return [...fields];
  if (business) return [for (final f in fields) if (f.key != 'registrationNumber') f];
  final southAfricanId = idType == 'national-id' || slotIdTypes.contains('national-id');
  return southAfricanId ? [for (final f in fields) if (f.key != 'idNumber') f] : [...fields];
}

/// A digits field as the server reads it: spaces and dashes removed.
String cleanDigits(String value) => value.replaceAll(RegExp(r'[\s-]'), '');

/// A label inside a sentence: "Account number" reads "account number", "South African ID number" keeps its capitals.
String _inSentence(String label) =>
    RegExp(r'\s[A-Z]').hasMatch(label) || label.isEmpty ? label : label[0].toLowerCase() + label.substring(1);

/// The field named in a sentence: "the account number".
String _theField(BankAccountField field, TextFn t) =>
    t('bankAccount.field.the', vars: {'field': _inSentence(field.labelIn(t))});

/// What a select field says when nothing is chosen.
String bankAccountSelectHint(BankAccountField field, [TextFn t = defaultText]) =>
    field.placeholder ?? t('bankAccount.field.choose', vars: {'field': _theField(field, t)});

/// A length rule in words: "13 digits", "6 to 16 digits", "2 to 40 characters". The web SDK's lengthWords.
String? _lengthWords(BankAccountField field, TextFn t) {
  final min = field.minLength;
  final max = field.maxLength;
  final unit = t(field.kind == BankAccountFieldKind.digits ? 'bankAccount.unit.digits' : 'bankAccount.unit.characters');
  if (min != null && max != null) {
    return min == max
        ? t('bankAccount.length.exact', vars: {'count': min, 'unit': unit})
        : t('bankAccount.length.range', vars: {'min': min, 'max': max, 'unit': unit});
  }
  if (min != null) return t('bankAccount.length.atLeast', vars: {'min': min, 'unit': unit});
  if (max != null) return t('bankAccount.length.atMost', vars: {'max': max, 'unit': unit});
  return null;
}

/// What is wrong with one field's value, in words a person can act on; null when it can be sent.
String? _fieldProblem(BankAccountField field, String? raw, TextFn t) {
  final value = field.kind == BankAccountFieldKind.digits ? cleanDigits(raw ?? '') : (raw ?? '').trim();
  if (field.kind == BankAccountFieldKind.select) {
    return field.options.any((o) => o.value == value)
        ? null
        : t('bankAccount.error.choose', vars: {'field': _theField(field, t)});
  }
  final min = field.minLength;
  final max = field.maxLength;
  final length = _lengthWords(field, t);
  final words = length != null
      ? t('bankAccount.error.enterLength', vars: {'field': _theField(field, t), 'length': length})
      : t('bankAccount.error.enter', vars: {'field': _theField(field, t)});
  if (value.isEmpty) return words;
  if (field.kind == BankAccountFieldKind.digits && !RegExp(r'^\d+$').hasMatch(value)) return words;
  if ((min != null && value.length < min) || (max != null && value.length > max)) return words;
  return null;
}

/// What is wrong with the entry, keyed by field key (and `bank`). Empty when it can be sent.
Map<String, String> validateBankAccount(
  List<BankAccountField> fields, {
  required String? bankCode,
  required Map<String, String> values,
  TextFn t = defaultText,
}) {
  final errors = <String, String>{};
  if (bankCode == null || bankCode.isEmpty) errors['bank'] = t('bankAccount.error.chooseBank');
  for (final field in fields) {
    final problem = _fieldProblem(field, values[field.key], t);
    if (problem != null) errors[field.key] = problem;
  }
  return errors;
}

/// The `/verify` block for an entry: the account's country, the bank and each value entered, digits cleaned.
Map<String, dynamic> bankAccountPayload(BankAccountEntry entry) {
  final values = entry.values;
  String? present(String key) {
    final v = values[key];
    return v == null || v.trim().isEmpty ? null : v;
  }

  final accountType = present('accountType');
  final idNumber = present('idNumber');
  final registrationNumber = present('registrationNumber');
  return {
    'country': entry.country,
    'bankCode': entry.bankCode,
    'accountNumber': cleanDigits(values['accountNumber'] ?? ''),
    if (accountType != null) 'accountType': accountType,
    if (idNumber != null) 'idNumber': cleanDigits(idNumber),
    if (registrationNumber != null) 'registrationNumber': registrationNumber.trim(),
  };
}
