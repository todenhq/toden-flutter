import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/test_contacts.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/defaults_test_contacts.dart';
import 'package:toden_flutter/src/i18n/translate.dart' show defaultText;
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/contact_verification_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/phone_number_input.dart';
import 'package:toden_flutter/src/widgets/test_contacts_picker.dart';

import 'contact_engine_harness.dart';

// ─── The tester's "Test data" on the phone and email steps ──────────────────
//
// Mirrors the web SDK's lib/test-contacts and the React Native SDK's
// lib/testContacts. In Sandbox and Development only, when the server lists
// test contacts: its sheet lists the server's rows, and a pick fills the
// field (a number with its dial-code country), closes the sheet and gives the
// field focus. Nothing is sent. Synthetic numbers and example.com addresses.

const _phones = [
  TestContact(
      value: '+2348021234100',
      channel: TestContactChannel.phone,
      country: 'NG',
      outcome: 'verified',
      label: 'Verifies first time',
      tone: TestIdTone.success),
  TestContact(
      value: '+2348021234101',
      channel: TestContactChannel.phone,
      country: 'NG',
      outcome: 'whatsapp_undeliverable',
      label: 'WhatsApp fails, then text message',
      tone: TestIdTone.warning),
  TestContact(
      value: '+2348021234199',
      channel: TestContactChannel.phone,
      country: 'NG',
      outcome: 'carrier_blocked',
      label: 'Carrier blocked',
      tone: TestIdTone.danger),
];

const _emails = [
  TestContact(
      value: 'verified@example.com',
      channel: TestContactChannel.email,
      outcome: 'verified',
      label: 'Verifies first time',
      tone: TestIdTone.success),
  TestContact(
      value: 'bounce@example.com',
      channel: TestContactChannel.email,
      outcome: 'undeliverable',
      label: 'Bounces',
      tone: TestIdTone.danger),
];

Map<String, Object?> _row(String value, String channel, String outcome, String tone, {String? country}) => {
      'value': value,
      'channel': channel,
      'country': country,
      'outcome': outcome,
      'label': 'English $outcome',
      'tone': tone,
    };

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: child),
    );

/// The phone or email step over the fake server, in [environment].
Future<EngineAdapter> _pumpStep(WidgetTester tester, String channel,
    {String? environment = 'SANDBOX', Object? testContacts}) async {
  final adapter = EngineAdapter();
  if (testContacts != null) adapter.queue('/sandbox/test-contacts', EngineReply(200, testContacts));
  final container = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(const VerificationConfig(
      apiKey: 'pk_test_x',
      country: 'NG',
      consentStep: false,
      phoneVerification: PhoneVerificationConfig(enabled: true),
      emailVerification: EmailVerificationConfig(enabled: true),
    )),
    verificationApiServiceProvider.overrideWithValue(EngineApi(adapter)),
    preloadedServerConfigProvider
        .overrideWithValue(ServerSdkConfig(status: ServerConfigStatus.ready, environment: environment)),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SingleChildScrollView(child: ContactVerificationScreen(channel: channel))),
    ),
  ));
  await settle(tester);
  return adapter;
}

void main() {
  group('the pure helpers', () {
    test('the control shows only in Sandbox and Development, with rows', () {
      expect(testContactsControlShown(environment: 'SANDBOX', testContacts: _phones), isTrue);
      expect(testContactsControlShown(environment: 'DEVELOPMENT', testContacts: _emails), isTrue);
      expect(testContactsControlShown(environment: 'PRODUCTION', testContacts: _phones), isFalse);
      expect(testContactsControlShown(environment: null, testContacts: _phones), isFalse);
      expect(testContactsControlShown(environment: 'SANDBOX', testContacts: const []), isFalse);
    });

    test('a row is labelled through its outcome text, else the server label', () {
      expect(testContactLabel(_phones[1], defaultText), 'WhatsApp fails, then text message');
      expect(testContactLabel(_phones[2], defaultText), 'Carrier blocked');
      expect(testContactLabel(_emails[1], defaultText), 'Bounces');
      for (final keys in kTestContactOutcomeKeys.values) {
        for (final key in keys.values) {
          expect(kTestContactsTexts.containsKey(key), isTrue, reason: key);
          expect(defaultText(key), isNot(key));
        }
      }
    });

    test('the outcome keys and English are the fixed ones, in order', () {
      expect(kTestContactOutcomeKeys[TestContactChannel.phone]!.keys, [
        'verified',
        'whatsapp_undeliverable',
        'sms_fallback_refused',
        'delivery_unknown',
        'not_served',
        'send_limit',
        'wrong_code',
      ]);
      expect(kTestContactOutcomeKeys[TestContactChannel.email]!.keys,
          ['verified', 'undeliverable', 'send_failed', 'wrong_code', 'send_limit']);
      expect(defaultText('testContacts.control'), 'Test data');
      expect(defaultText('testContacts.body'), 'Pick the outcome to simulate');
      expect(defaultText('testContacts.phone.title'), 'Test numbers');
      expect(defaultText('testContacts.email.title'), 'Test emails');
    });

    test('only well-formed rows of the channel asked for are kept', () {
      final body = {
        'testContacts': [
          _row('+2348021234100', 'phone', 'verified', 'success', country: 'NG'),
          _row('verified@example.com', 'email', 'verified', 'success'),
          _row('+2348021234101', 'phone', 'not_served', 'purple', country: 'NG'),
          {'value': 7, 'channel': 'phone', 'outcome': 'verified', 'label': 'x', 'tone': 'success'},
          {'value': '+2348021234102', 'channel': 'phone', 'country': 9, 'outcome': 'x', 'label': 'x', 'tone': 'danger'},
          {'value': '', 'channel': 'phone', 'outcome': 'x', 'label': 'x', 'tone': 'danger'},
          'nonsense',
        ],
      };
      final phones = testContactsFrom(body, TestContactChannel.phone);
      expect(phones.map((r) => r.value), ['+2348021234100']);
      expect(phones.single.country, 'NG');
      expect(phones.single.tone, TestIdTone.success);
      final emails = testContactsFrom(body, TestContactChannel.email);
      expect(emails.map((r) => r.value), ['verified@example.com']);
      expect(emails.single.country, isNull);
      expect(testContactsFrom(null, TestContactChannel.phone), isEmpty);
      expect(testContactsFrom({'testContacts': 'no'}, TestContactChannel.email), isEmpty);
    });

    test('a number is selected by its digits, an address whatever its case', () {
      expect(testContactSelected(_phones[0], '+2348021234100'), isTrue);
      expect(testContactSelected(_phones[0], '+234 802 123 4100'), isTrue);
      expect(testContactSelected(_phones[0], '+2348021234101'), isFalse);
      expect(testContactSelected(_phones[0], ''), isFalse);
      expect(testContactSelected(_phones[0], null), isFalse);
      expect(testContactSelected(_emails[1], ' Bounce@Example.com '), isTrue);
      expect(testContactSelected(_emails[1], 'verified@example.com'), isFalse);
      expect(selectedTestContact(_phones, '+234 802 123 4101'), _phones[1]);
      expect(selectedTestContact(_emails, 'someone@example.com'), isNull);
    });

    test('a number shows in international format, an address as it is', () {
      expect(testContactShownValue(_phones[0]), '+234 802 123 4100');
      expect(testContactShownValue(_emails[0]), 'verified@example.com');
      const odd = TestContact(
          value: 'not a number',
          channel: TestContactChannel.phone,
          country: 'NG',
          outcome: 'verified',
          label: 'x',
          tone: TestIdTone.success);
      expect(testContactShownValue(odd), 'not a number');
    });

    test('a pick fills, closes, then returns focus', () {
      final calls = <String>[];
      pickTestContact(_emails[1],
          fill: (r) => calls.add('fill ${r.value}'),
          close: () => calls.add('close'),
          refocus: () => calls.add('refocus'));
      expect(calls, ['fill bounce@example.com', 'close', 'refocus']);
    });
  });

  test('the server list is asked for the channel and country, and cached per country', () async {
    final adapter = EngineAdapter()
      ..queue(
          '/sandbox/test-contacts',
          EngineReply(200, {
            'testContacts': [_row('+2348021234100', 'phone', 'verified', 'success', country: 'NG')]
          }))
      ..queue('/sandbox/test-contacts', const EngineReply(404, {'error': 'test_contacts_not_available'}));
    final api = EngineApi(adapter);
    final rows = await loadTestContacts(api, TestContactChannel.phone, country: 'NG');
    expect(rows.map((r) => r.value), ['+2348021234100']);
    expect(adapter.requests.single.path, '/api/v1/sandbox/test-contacts');
    expect(adapter.requests.single.queryParameters, {'channel': 'phone', 'country': 'NG'});
    // The same country again: from the cache.
    await loadTestContacts(api, TestContactChannel.phone, country: 'NG');
    expect(adapter.requests, hasLength(1));
    // A refusal is no list, and asked again next time.
    expect(await loadTestContacts(api, TestContactChannel.email), isEmpty);
    expect(adapter.requests.last.queryParameters, {'channel': 'email'});
    await loadTestContacts(api, TestContactChannel.email);
    expect(adapter.requests, hasLength(3));
  });

  group('the control and its sheet', () {
    testWidgets('phone: the rows with the formatted number; a pick fills, closes and focuses', (tester) async {
      tester.view.physicalSize = const Size(1500, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      TestContact? filled;
      await tester.pumpWidget(_host(Column(children: [
        TestContactsControl(
            channel: TestContactChannel.phone, testContacts: _phones, onFill: (r) => filled = r, focusNode: focus),
        TextField(focusNode: focus),
      ])));

      expect(find.text('Test data'), findsOneWidget);
      expect(tester.getSize(find.byKey(kTestContactsControlKey)).height, greaterThanOrEqualTo(44));

      await tester.tap(find.byKey(kTestContactsControlKey));
      await tester.pumpAndSettle();
      expect(find.text('Test numbers'), findsOneWidget);
      expect(find.text('Pick the outcome to simulate'), findsOneWidget);
      for (final label in ['Verifies first time', 'WhatsApp fails, then text message', 'Carrier blocked']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('+234 802 123 4100'), findsOneWidget);
      expect(find.bySemanticsLabel('WhatsApp fails, then text message, +234 802 123 4101'), findsOneWidget);

      await tester.tap(find.text('WhatsApp fails, then text message'));
      await tester.pumpAndSettle();
      expect(filled, _phones[1]);
      expect(find.text('Test numbers'), findsNothing);
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('email: the address is the line under the label', (tester) async {
      tester.view.physicalSize = const Size(1500, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_host(TestContactsControl(
          channel: TestContactChannel.email, testContacts: _emails, onFill: (_) {}, focusNode: focus)));
      await tester.tap(find.byKey(kTestContactsControlKey));
      await tester.pumpAndSettle();
      expect(find.text('Test emails'), findsOneWidget);
      final label = tester.getTopLeft(find.text('Bounces'));
      final address = tester.getTopLeft(find.text('bounce@example.com'));
      expect(address.dy, greaterThan(label.dy));
      expect(address.dx, moreOrLessEquals(label.dx, epsilon: 1));
      expect(find.bySemanticsLabel('Bounces, bounce@example.com'), findsOneWidget);
    });

    testWidgets('closing the sheet fills nothing', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var fills = 0;
      await tester.pumpWidget(_host(TestContactsControl(
          channel: TestContactChannel.email, testContacts: _emails, onFill: (_) => fills++, focusNode: focus)));
      await tester.tap(find.byKey(kTestContactsControlKey));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('Test emails'))).pop();
      await tester.pumpAndSettle();
      expect(fills, 0);
    });

    testWidgets('the control takes the outcome\'s mark for the test contact in the field', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final handle = tester.ensureSemantics();
      Widget host(String value) => _host(Center(
          child: TestContactsControl(
              channel: TestContactChannel.phone,
              testContacts: _phones,
              onFill: (_) {},
              focusNode: focus,
              value: value)));
      await tester.pumpWidget(host(''));
      expect(find.byKey(const Key('test-contact-mark')), findsNothing);
      expect(find.bySemanticsLabel('Test data'), findsOneWidget);
      await tester.pumpWidget(host('+2348021234101'));
      expect(find.byKey(const Key('test-contact-mark')), findsOneWidget);
      expect(find.bySemanticsLabel('Test data, WhatsApp fails, then text message'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('the phone field reports its country and takes a whole number from above', (tester) async {
    final controller = PhoneNumberInputController();
    addTearDown(controller.dispose);
    final reported = <String?>[];
    controller.addListener(() => reported.add(controller.country));
    final emitted = <(String, bool)>[];
    await tester.pumpWidget(_host(PhoneNumberInput(
      defaultCountry: 'NG',
      autofocus: false,
      controller: controller,
      onChanged: (e164, valid) => emitted.add((e164, valid)),
    )));
    await tester.pump();
    expect(controller.country, 'NG');

    controller.fill('+254712345678', country: 'KE');
    await tester.pump();
    expect(controller.country, 'KE');
    expect(reported, ['NG', 'KE']);
    expect(emitted.last, ('+254712345678', true));
    expect(find.text('+254'), findsOneWidget);
  });

  group('on the steps', () {
    final phoneList = {
      'testContacts': [
        _row('+2348021234100', 'phone', 'verified', 'success', country: 'NG'),
        _row('+2348021234104', 'phone', 'not_served', 'danger', country: 'NG'),
      ],
    };

    testWidgets('phone: asked for the dial-code country; a pick fills the number and can be sent', (tester) async {
      tester.view.physicalSize = const Size(1500, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final adapter = await _pumpStep(tester, 'phone', testContacts: phoneList);
      final asked = adapter.requests.where((r) => r.path == '/api/v1/sandbox/test-contacts').toList();
      expect(asked.single.queryParameters, {'channel': 'phone', 'country': 'NG'});
      expect(find.byKey(kTestContactsControlKey), findsOneWidget);

      await tester.tap(find.byKey(kTestContactsControlKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Number not served'));
      await tester.pumpAndSettle();
      expect(find.text('Test numbers'), findsNothing);
      expect(find.text('802 123 4104'), findsOneWidget);
      // Nothing sent by the pick.
      expect(adapter.paths.where((p) => p == '/contact/send'), isEmpty);

      adapter.queue('/contact/send', EngineReply(200, sendBody()));
      await tester.tap(find.text('Send code'));
      await settle(tester);
      final sent = adapter.bodiesOf('/contact/send').single as Map<String, dynamic>;
      expect(sent['destination'], '+2348021234104');
    });

    testWidgets('email: a pick fills the address', (tester) async {
      tester.view.physicalSize = const Size(1500, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final adapter = await _pumpStep(tester, 'email', testContacts: {
        'testContacts': [_row('bounce@example.com', 'email', 'undeliverable', 'danger')],
      });
      final asked = adapter.requests.where((r) => r.path == '/api/v1/sandbox/test-contacts').toList();
      expect(asked.single.queryParameters, {'channel': 'email'});
      await tester.tap(find.byKey(kTestContactsControlKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bounces'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, 'bounce@example.com');
    });

    testWidgets('Production: nothing asked, no control', (tester) async {
      final adapter = await _pumpStep(tester, 'phone', environment: 'PRODUCTION', testContacts: phoneList);
      expect(adapter.paths.where((p) => p == '/sandbox/test-contacts'), isEmpty);
      expect(find.byKey(kTestContactsControlKey), findsNothing);
    });

    testWidgets('a refused list shows no control', (tester) async {
      await _pumpStep(tester, 'email', testContacts: null);
      expect(find.byKey(kTestContactsControlKey), findsNothing);
    });
  });
}
