// The tester's "Test data" picker on the phone and email steps: in Sandbox
// and Development, a small control at the end of the destination field's
// label row opens a sheet of test numbers or test emails, one per outcome,
// and picking one fills the field. The list is the server's
// (`GET /sandbox/test-contacts`), answered in Sandbox and Development only,
// so the control is never drawn in Production. The environment is the
// server's (`serverConfig.environment`), never the key prefix. Mirrors the
// web SDK's lib/test-contacts.ts and the React Native SDK's lib/testContacts.ts.

import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../i18n/translate.dart' show TextFn;
import 'test_ids.dart' show TestIdTone, testIdsOffered;

export 'test_ids.dart' show TestIdTone;

/// Which step a test contact belongs to.
enum TestContactChannel {
  phone('phone'),
  email('email');

  const TestContactChannel(this.wire);

  /// How the server names it (the `channel` query parameter and field).
  final String wire;

  /// The channel the server named, or null for anything else.
  static TestContactChannel? fromWire(Object? value) => switch (value) {
        'phone' => TestContactChannel.phone,
        'email' => TestContactChannel.email,
        _ => null,
      };
}

/// One published test number or address, as the server lists it.
class TestContact {
  const TestContact({
    required this.value,
    required this.channel,
    required this.outcome,
    required this.label,
    required this.tone,
    this.country,
  });

  /// The number (E.164, e.g. "+2348021234100") or the address.
  final String value;
  final TestContactChannel channel;

  /// The number's country (ISO-2); null for an address.
  final String? country;

  /// The outcome it gives, translated through [kTestContactOutcomeKeys].
  final String outcome;

  /// The server's English label, for an outcome this SDK has no text for.
  final String label;
  final TestIdTone tone;

  /// A well-formed server row, else null.
  static TestContact? fromJson(Object? json) {
    if (json is! Map) return null;
    final value = json['value'];
    final channel = TestContactChannel.fromWire(json['channel']);
    final country = json['country'];
    final outcome = json['outcome'];
    final label = json['label'];
    final tone = switch (json['tone']) {
      'success' => TestIdTone.success,
      'warning' => TestIdTone.warning,
      'danger' => TestIdTone.danger,
      _ => null,
    };
    if (value is! String || value.trim().isEmpty) return null;
    if (channel == null || outcome is! String || label is! String || tone == null) return null;
    if (country != null && country is! String) return null;
    return TestContact(
      value: value.trim(),
      channel: channel,
      country: country is String && country.isNotEmpty ? country.toUpperCase() : null,
      outcome: outcome,
      label: label,
      tone: tone,
    );
  }
}

/// The outcomes this SDK has its own words for, per channel, each to its
/// text key. Any other outcome shows the server's label.
const Map<TestContactChannel, Map<String, String>> kTestContactOutcomeKeys = {
  TestContactChannel.phone: {
    'verified': 'testContacts.phone.outcome.verified',
    'whatsapp_undeliverable': 'testContacts.phone.outcome.whatsappUndeliverable',
    'sms_fallback_refused': 'testContacts.phone.outcome.smsFallbackRefused',
    'delivery_unknown': 'testContacts.phone.outcome.deliveryUnknown',
    'not_served': 'testContacts.phone.outcome.notServed',
    'send_limit': 'testContacts.phone.outcome.sendLimit',
    'wrong_code': 'testContacts.phone.outcome.wrongCode',
  },
  TestContactChannel.email: {
    'verified': 'testContacts.email.outcome.verified',
    'undeliverable': 'testContacts.email.outcome.undeliverable',
    'send_failed': 'testContacts.email.outcome.sendFailed',
    'wrong_code': 'testContacts.email.outcome.wrongCode',
    'send_limit': 'testContacts.email.outcome.sendLimit',
  },
};

/// PURE. Whether the "Test data" control is drawn: the server environment
/// simulates sends (Sandbox, Development) and listed at least one row.
bool testContactsControlShown({required String? environment, required List<TestContact> testContacts}) =>
    testIdsOffered(environment) && testContacts.isNotEmpty;

/// PURE. A row's label: this SDK's text for the outcome, else the server's own.
String testContactLabel(TestContact row, TextFn t) {
  final key = kTestContactOutcomeKeys[row.channel]?[row.outcome];
  return key == null ? row.label : t(key);
}

/// PURE. Only well-formed rows for [channel], so a bad row never breaks the sheet.
List<TestContact> testContactsFrom(Object? body, TestContactChannel channel) {
  final list = body is Map ? body['testContacts'] : null;
  if (list is! List) return const [];
  return [
    for (final row in list)
      if (TestContact.fromJson(row) case final TestContact parsed when parsed.channel == channel) parsed,
  ];
}

String _digits(String value) => value.replaceAll(RegExp(r'\D'), '');

/// PURE. Whether [row] is what the field holds (its row shows selected): the
/// same digits for a number, the same address for an email whatever its case.
bool testContactSelected(TestContact row, String? value) {
  final held = value?.trim() ?? '';
  if (held.isEmpty) return false;
  return switch (row.channel) {
    TestContactChannel.phone => _digits(row.value).isNotEmpty && _digits(row.value) == _digits(held),
    TestContactChannel.email => row.value.trim().toLowerCase() == held.toLowerCase(),
  };
}

/// PURE. The test contact already in the field, if any: the control then shows its outcome.
TestContact? selectedTestContact(List<TestContact> rows, String? value) {
  for (final row in rows) {
    if (testContactSelected(row, value)) return row;
  }
  return null;
}

/// PURE. How a row shows its value: a number in international format
/// ("+234 802 123 4100"), else as the server sent it; an address as it is.
String testContactShownValue(TestContact row) {
  if (row.channel == TestContactChannel.email) return row.value;
  try {
    final formatted = PhoneNumber.parse(row.value).format(format: PhoneNumberFormat.international);
    return formatted.isEmpty ? row.value : formatted;
  } catch (_) {
    return row.value;
  }
}

/// Picking a row: the field takes the value, the sheet closes, and focus
/// goes back to the field. Nothing is sent.
void pickTestContact(
  TestContact row, {
  required void Function(TestContact row) fill,
  required void Function() close,
  required void Function() refocus,
}) {
  fill(row);
  close();
  refocus();
}
