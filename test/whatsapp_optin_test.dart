import 'dart:convert';
import 'dart:io';

import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/whatsapp_optin.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/contact_verification_screen.dart';
import 'package:toden_flutter/src/screens/contact_verification_settings.dart';
import 'package:toden_flutter/src/services/sdk_branding.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;
import 'package:toden_flutter/src/screens/contact_code_extras.dart' show ContactCodePill;

import 'contact_engine_harness.dart';

// The WhatsApp choice on the phone step. The rules replay the table all three
// SDKs share (test/whatsapp_optin_vectors.json): a notice's text is the "Send
// code on WhatsApp" label, Core's evidence of what the person pressed, so the
// words are pinned exactly. The widget tests drive the real screen over the
// fake HTTP adapter: WhatsApp is the default whenever Core serves it (user
// decision 2026-12-13), one "Send the code by" row under the number opens a
// sheet of the channels Core serves, a press of "Send code on WhatsApp" sends
// WhatsApp with the opt-in, "Send code" with SMS chosen sends SMS without it,
// and "Text me instead" asks for SMS. Compliance: `consent` goes ONLY with a
// press of "Send code on WhatsApp".

final Map<String, dynamic> _v =
    jsonDecode(File('test/whatsapp_optin_vectors.json').readAsStringSync())
        as Map<String, dynamic>;

// The retired v2 notice and fallback line: never on screen any more.
const _oldNotice = 'Choose how to get your';
const _oldFallback = 'If the WhatsApp code doesn’t arrive';

Map<String, Object?> _sent(String channel, {String id = 'chal_1'}) =>
    {...sendBody(challengeId: id), 'deliveryChannel': channel};

Future<void> _pump(
    WidgetTester tester, EngineAdapter adapter, PhoneVerificationConfig phone,
    {String? servedName = 'Acme Bank', String? hostName}) async {
  final container = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_x',
      country: 'NG',
      consentStep: false,
      phoneVerification: phone,
      appearance: hostName == null
          ? null
          : VerificationAppearance(companyName: hostName),
    )),
    verificationApiServiceProvider.overrideWithValue(EngineApi(adapter)),
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
      status: ServerConfigStatus.ready,
      branding: servedName == null
          ? null
          : SdkConfigBranding(companyName: servedName),
    )),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: const Scaffold(
        body: SingleChildScrollView(
            child: ContactVerificationScreen(channel: 'phone')),
      ),
    ),
  ));
  await tester.pump();
  await tester.enterText(find.byType(TextField), '8031234567');
  await tester.pump();
}

Future<void> _send(WidgetTester tester) async {
  await tester.tap(find.text('Send code'));
  await settle(tester);
}

final _row = find.byKey(const Key('contact-send-by-row'));
final _button = find.byKey(const Key('contact-send-choice'));

/// Picks [channel] on the "Send the code by" sheet.
Future<void> _pick(WidgetTester tester, String channel) async {
  await tester.tap(_row);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('contact-send-by-$channel')));
  await tester.pumpAndSettle();
}

/// Chooses [channel] (on the sheet, when it is not chosen already) and
/// presses the main button.
Future<void> _choose(WidgetTester tester, String channel) async {
  final onWhatsapp = find.text(kSendCodeOnWhatsapp).evaluate().isNotEmpty;
  if ((channel == 'whatsapp') != onWhatsapp) await _pick(tester, channel);
  await tester.tap(_button);
  await settle(tester);
}

Map<String, dynamic> _optInOf(Map<String, dynamic> body) =>
    ((body['consent'] as Map)['whatsappOptIn'] as Map).cast<String, dynamic>();

Map<String, dynamic> _lastSend(EngineAdapter adapter) =>
    adapter.bodiesOf('/contact/send').last as Map<String, dynamic>;

// Core lists WhatsApp in the served channels only when it can route it, and
// names who sends it.
const _optInOn = PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');
const _whatsappOnly = PhoneVerificationConfig(
    enabled: true, channels: ['whatsapp'], whatsappSender: 'toden');

/// An engine-mode answer (`delivery` present) on [channel], resend ready.
Map<String, Object?> _engine(String channel, {String id = 'chal_1'}) => {
      ...sendBody(challengeId: id, delivery: 'unknown'),
      'deliveryChannel': channel
    };

void main() {
  group('the shared vectors', () {
    test("name Core's notices and their locale", () {
      final ids = _v['noticeIds'] as Map<String, dynamic>;
      expect(kTodenNoticeId, ids['toden']);
      expect(kOrganisationNoticeId, ids['organisation']);
      expect(kWhatsappNoticeLocale, _v['locale']);
    });

    test('word the WhatsApp button exactly', () {
      final copy = _v['copy'] as Map<String, dynamic>;
      expect(kSendCodeOnWhatsapp, copy['whatsappButton']);
    });

    test('pin each notice as the button label, word for word', () {
      for (final row in (_v['texts'] as List).cast<Map<String, dynamic>>()) {
        expect(whatsappNoticeText(row['noticeId'] as String), row['text']);
        expect(row['text'], kSendCodeOnWhatsapp);
      }
    });

    test('read the served sender', () {
      for (final row in (_v['senders'] as List).cast<Map<String, dynamic>>()) {
        expect(whatsappSenderKind(row['served']), row['kind'],
            reason: '${row['served']}');
      }
    });

    test("pick the notice, the country's channels and the default", () {
      for (final row in (_v['notices'] as List).cast<Map<String, dynamic>>()) {
        final channels = (row['channels'] as List?)?.cast<String>();
        final perCountry = (row['countryChannels'] as Map?)?.map((k, v) =>
            MapEntry(k as String, (v as List).cast<String>()));
        final country = row['country'] as String?;
        final notice = whatsappNotice(channels,
            sender: row['sender'],
            countryChannels: perCountry,
            country: country);
        expect(notice?.noticeId, row['noticeId'], reason: '$row');
        if (notice != null) expect(notice.text, kSendCodeOnWhatsapp);
        expect(
            initialPhoneChannel(channels,
                sender: row['sender'],
                countryChannels: perCountry,
                country: country),
            row['initialVia'],
            reason: '$row');
        expect(
            phoneChannelsFor(channels,
                countryChannels: perCountry, country: country),
            row['offered'],
            reason: '$row');
      }
    });

    test('send consent only for WhatsApp with a notice', () {
      for (final row in (_v['bodies'] as List).cast<Map<String, dynamic>>()) {
        final id = row['noticeId'] as String?;
        expect(
            whatsappConsent(
                row['via'] as String,
                id == null ? null : WhatsappNotice(noticeId: id, text: ''),
                DateTime.parse(row['shownAt'] as String)),
            row['consent'],
            reason: '$row');
      }
    });
  });

  test('reads the workflow settings', () {
    final config = PhoneVerificationConfig.fromJson({
      'enabled': true,
      'consent': {'whatsappOptIn': true},
      'whatsappSender': 'organisation',
      'countryChannels': {
        'gb': ['sms'],
        'NG': ['whatsapp', 'sms'],
        'KE': 'sms',
      },
    });
    expect(config.whatsappOptIn, isTrue);
    expect(config.whatsappSender, 'organisation');
    expect(config.countryChannels, {
      'GB': ['sms'],
      'NG': ['whatsapp', 'sms'],
    });
    expect(const PhoneVerificationConfig().whatsappOptIn, isFalse);
  });

  test("the simulated sender of Sandbox and Development gives Toden's notice", () {
    final config = PhoneVerificationConfig.fromJson({
      'enabled': true,
      'channels': ['sms', 'whatsapp'],
      'whatsappSender': 'simulated',
    });
    expect(config.whatsappSender, 'simulated');
    expect(whatsappSenderKind(config.whatsappSender), 'toden');
    final notice = whatsappNotice(config.channels, sender: config.whatsappSender);
    expect(notice?.noticeId, kTodenNoticeId);
    expect(notice?.text, kSendCodeOnWhatsapp);
    expect(
        initialPhoneChannel(config.channels, sender: config.whatsappSender),
        'whatsapp');
  });

  testWidgets('no choice when the workflow offers SMS only', (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, const PhoneVerificationConfig(enabled: true));
    expect(_row, findsNothing);
    expect(_button, findsNothing);
    adapter.queue('/contact/send', EngineReply(200, sendBody()));
    await _send(tester);
    expect(_lastSend(adapter).containsKey('consent'), isFalse);
    expect(_lastSend(adapter)['via'], 'sms');
  });

  testWidgets(
      'starts on WhatsApp: one "Send the code by" row named as one button, and "Send code on WhatsApp"; no notice, no fallback line',
      (tester) async {
    final handle = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    expect(find.textContaining(_oldNotice), findsNothing);
    expect(find.textContaining(_oldFallback), findsNothing);
    expect(find.textContaining('Acme Bank'), findsNothing);
    expect(find.text('Standard message rates may apply.'), findsOneWidget);
    expect(find.text('Send code'), findsNothing);
    expect(find.text('Send the code by'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    final rowData = tester.getSemantics(_row).getSemanticsData();
    expect(rowData.label, 'Send the code by WhatsApp, change');
    expect(rowData.flagsCollection.isButton, isTrue);
    final wa = find.text(kSendCodeOnWhatsapp);
    expect(tester.getTopLeft(_row).dy, lessThan(tester.getTopLeft(wa).dy));
    final waButton = find.ancestor(of: wa, matching: find.byKey(kContactPrimaryKey));
    expect(tester.widget<UiButton>(waButton).variant, UiButtonVariant.primary);
    expect(tester.getSize(waButton).height, greaterThanOrEqualTo(44));
    expect(tester.getSemantics(_button).getSemanticsData().label,
        contains(kSendCodeOnWhatsapp));
    handle.dispose();
  });

  testWidgets(
      'Change opens a sheet of only the served channels, the chosen one checked; picking SMS closes it and the button reads "Send code"',
      (tester) async {
    final handle = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await _pump(
        tester,
        adapter,
        const PhoneVerificationConfig(
            enabled: true,
            channels: ['sms', 'whatsapp', 'telegram', 'viber'],
            whatsappSender: 'toden'));
    await tester.tap(_row);
    await tester.pumpAndSettle();
    expect(find.text('Choose how you get your code'), findsOneWidget);
    final wa = find.byKey(const Key('contact-send-by-whatsapp'));
    final sms = find.byKey(const Key('contact-send-by-sms'));
    expect(wa, findsOneWidget);
    expect(sms, findsOneWidget);
    expect(find.textContaining('Telegram'), findsNothing);
    expect(find.textContaining('Viber'), findsNothing);
    SemanticsData rowOf(Finder f) => tester
        .getSemantics(find.descendant(of: f, matching: find.byType(Semantics)).first)
        .getSemanticsData();
    expect(rowOf(wa).flagsCollection.isChecked, CheckedState.isTrue);
    expect(rowOf(wa).flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(rowOf(sms).flagsCollection.isChecked, CheckedState.isFalse);
    await tester.tap(sms);
    await tester.pumpAndSettle();
    expect(find.text('Choose how you get your code'), findsNothing);
    expect(tester.getSemantics(_row).getSemanticsData().label,
        'Send the code by SMS, change');
    expect(find.text(kSendCodeOnWhatsapp), findsNothing);
    expect(find.text('Send code'), findsOneWidget);
    adapter.queue('/contact/send', EngineReply(200, sendBody()));
    await tester.tap(_button);
    await settle(tester);
    expect(_lastSend(adapter)['via'], 'sms');
    expect(_lastSend(adapter).containsKey('consent'), isFalse);
    handle.dispose();
  });

  testWidgets('no row with one channel for the number; Send goes by it',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _whatsappOnly);
    expect(_row, findsNothing);
    expect(find.text(kSendCodeOnWhatsapp), findsOneWidget);
  });

  testWidgets(
      "follows the dial code's own channel list, back to its default when it changes",
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(
        tester,
        adapter,
        const PhoneVerificationConfig(
            enabled: true,
            channels: ['sms', 'whatsapp'],
            whatsappSender: 'toden',
            countryChannels: {
              'GB': ['sms']
            }));
    // Nigeria (the flow's country): both channels, WhatsApp first.
    expect(_row, findsOneWidget);
    await _pick(tester, 'sms');
    expect(find.text('Send code'), findsOneWidget);
    final settings = ContactChannelSettings.resolve(
        const VerificationConfig(
            apiKey: 'pk_test_x',
            phoneVerification: PhoneVerificationConfig(
                enabled: true,
                channels: ['sms', 'whatsapp'],
                whatsappSender: 'toden',
                countryChannels: {
                  'GB': ['sms']
                })),
        'phone',
        country: 'GB');
    expect(settings.offeredChannels, ['sms']);
    expect(settings.whatsappNotice, isNull);
    expect(settings.showsChannelRow, isFalse);
    // A field on the GB dial code: its own list, SMS only, no row.
    await tester.pumpWidget(const SizedBox());
    await _pump(
        tester,
        EngineAdapter(),
        const PhoneVerificationConfig(
            enabled: true,
            channels: ['sms', 'whatsapp'],
            whatsappSender: 'toden',
            defaultCountry: 'GB',
            countryChannels: {
              'GB': ['sms']
            }));
    await tester.pump();
    expect(_row, findsNothing);
    expect(find.text(kSendCodeOnWhatsapp), findsNothing);
    expect(find.text('Send code'), findsOneWidget);
  });

  testWidgets(
      'a press of "Send code on WhatsApp" sends WhatsApp with the opt-in; before the engine, "Text me instead" is a send without it',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, _sent('whatsapp')));
    await _choose(tester, 'whatsapp');
    expect(adapter.bodiesOf('/contact/send'), hasLength(1));
    final first = _lastSend(adapter);
    expect(first['via'], 'whatsapp');
    final optIn = _optInOf(first);
    expect(optIn['noticeId'], 'whatsapp_otp_toden_v4');
    expect(optIn['locale'], 'en');
    expect(optIn['fallbackShown'], isFalse);
    expect(DateTime.parse(optIn['shownAt'] as String).isUtc, isTrue);
    expect(find.text(defaultText(kTextMeInsteadKey)), findsOneWidget);

    adapter.queue(
        '/contact/send', EngineReply(200, _sent('sms', id: 'chal_2')));
    await tester.tap(find.text(defaultText(kTextMeInsteadKey)));
    await settle(tester);
    final second = _lastSend(adapter);
    expect(second['via'], 'sms');
    expect(second.containsKey('consent'), isFalse);
    expect(find.text(defaultText(kTextMeInsteadKey)), findsNothing);
  });

  testWidgets('"Send code" with SMS chosen sends SMS with no opt-in',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, sendBody()));
    await _choose(tester, 'sms');
    expect(adapter.bodiesOf('/contact/send'), hasLength(1));
    expect(_lastSend(adapter)['via'], 'sms');
    expect(_lastSend(adapter).containsKey('consent'), isFalse);
    expect(find.widgetWithText(ContactCodePill, kSendCodeOnWhatsapp), findsNothing);
  });

  testWidgets(
      "sends the organisation's own notice id, with the same row, for its own account",
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(
        tester,
        adapter,
        const PhoneVerificationConfig(
            enabled: true,
            channels: ['sms', 'whatsapp'],
            whatsappSender: 'organisation'));
    expect(find.textContaining(_oldNotice), findsNothing);
    expect(_row, findsOneWidget);
    adapter.queue('/contact/send', EngineReply(200, _sent('whatsapp')));
    await _choose(tester, 'whatsapp');
    expect(_optInOf(_lastSend(adapter))['noticeId'], 'whatsapp_otp_v4');
    expect(_optInOf(_lastSend(adapter))['fallbackShown'], isFalse);
  });

  testWidgets(
      'without SMS on offer, only "Send code on WhatsApp", fallbackShown false',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _whatsappOnly);
    expect(_row, findsNothing);
    expect(find.textContaining(_oldFallback), findsNothing);
    adapter.queue('/contact/send', EngineReply(200, _sent('whatsapp')));
    await _choose(tester, 'whatsapp');
    expect(_optInOf(_lastSend(adapter))['fallbackShown'], isFalse);
  });

  testWidgets(
      'the choice shows even when Core served no organisation name, since the button names no one',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn, servedName: null);
    expect(_row, findsOneWidget);
    adapter.queue('/contact/send', EngineReply(200, _sent('whatsapp')));
    await _choose(tester, 'whatsapp');
    expect(_lastSend(adapter)['via'], 'whatsapp');
    expect(_optInOf(_lastSend(adapter))['noticeId'], 'whatsapp_otp_toden_v4');
  });

  testWidgets(
      'WhatsApp offered beside SMS with no served sender starts on SMS; without WhatsApp on offer, Send goes by SMS',
      (tester) async {
    const two =
        PhoneVerificationConfig(enabled: true, channels: ['whatsapp', 'sms']);
    await _pump(tester, EngineAdapter(), two);
    expect(_row, findsOneWidget);
    expect(find.text('Send code'), findsOneWidget);
    expect(find.text('SMS'), findsOneWidget);
    final adapter = EngineAdapter();
    await _pump(tester, adapter,
        const PhoneVerificationConfig(enabled: true, channels: ['sms']));
    expect(_row, findsNothing);
    adapter.queue('/contact/send', EngineReply(200, sendBody()));
    await _send(tester);
    expect(_lastSend(adapter)['via'], 'sms');
  });

  group("Core's 422 whatsapp_unavailable", () {
    const whatsappOnly = _whatsappOnly;
    const unavailable = EngineReply(422, {
      'error': 'whatsapp_unavailable',
      'message': 'WhatsApp is unavailable.'
    });

    Future<void> sendRefused(WidgetTester tester,
        {String? servedName, String? hostName}) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, whatsappOnly,
          servedName: servedName, hostName: hostName);
      adapter.queue('/contact/send', unavailable);
      await _choose(tester, 'whatsapp');
    }

    testWidgets('says so plainly and names the organisation to contact',
        (tester) async {
      await sendRefused(tester, servedName: 'Acme Bank');
      expect(
          find.text(
              "We can't send codes by WhatsApp right now. Please try again later or contact Acme Bank."),
          findsOneWidget);
    });

    testWidgets("names the host's organisation when Core served none",
        (tester) async {
      await sendRefused(tester, hostName: 'Host Brand');
      expect(find.textContaining('contact Host Brand.'), findsOneWidget);
    });

    testWidgets('names no organisation it does not know', (tester) async {
      await sendRefused(tester);
      expect(
          find.textContaining(
              'contact the organisation that asked you to verify.'),
          findsOneWidget);
    });
  });

  testWidgets(
      'after 422 whatsapp_unavailable with SMS offered, the row and the button switch to SMS',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue(
        '/contact/send',
        const EngineReply(422, {
          'error': 'whatsapp_unavailable',
          'message': 'WhatsApp is unavailable.'
        }));
    await _choose(tester, 'whatsapp');
    expect(find.text(kSendCodeOnWhatsapp), findsNothing);
    expect(find.text('Send code'), findsOneWidget);
    expect(find.text('SMS'), findsOneWidget);
  });

  testWidgets(
      'is not offered on the consent setting alone, without WhatsApp in the served channels',
      (tester) async {
    await _pump(tester, EngineAdapter(),
        const PhoneVerificationConfig(enabled: true, whatsappOptIn: true));
    expect(_row, findsNothing);
    expect(find.text(kSendCodeOnWhatsapp), findsNothing);
  });

  testWidgets(
      '"Text me instead" on a WhatsApp code resends the same challenge by SMS, with no opt-in',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, _engine('whatsapp')));
    adapter.queue('/contact/resend', EngineReply(200, _engine('sms')));
    await _choose(tester, 'whatsapp');
    await tester.tap(find.text(defaultText(kTextMeInsteadKey)));
    await settle(tester);
    expect(adapter.bodiesOf('/contact/send'), hasLength(1));
    final resend =
        adapter.bodiesOf('/contact/resend').single as Map<String, dynamic>;
    expect(resend['challengeId'], 'chal_1');
    expect(resend['switchTo'], 'sms');
    expect(resend['clientRequestId'], isA<String>());
    expect(resend.containsKey('consent'), isFalse);
    // The SMS code screen: no way back to "Text me instead".
    expect(find.text(defaultText(kTextMeInsteadKey)), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets(
      'after Core fell back to SMS, the "Send code on WhatsApp" link is a new press with a fresh opt-in',
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, _engine('sms')));
    await _choose(tester, 'whatsapp');
    final firstAt = _optInOf(_lastSend(adapter))['shownAt'] as String;
    adapter.queue(
        '/contact/send', EngineReply(200, _engine('whatsapp', id: 'chal_2')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.widgetWithText(ContactCodePill, kSendCodeOnWhatsapp));
    await settle(tester);
    expect(adapter.bodiesOf('/contact/send'), hasLength(2));
    final second = _optInOf(_lastSend(adapter));
    expect(_lastSend(adapter)['via'], 'whatsapp');
    expect(second['noticeId'], 'whatsapp_otp_toden_v4');
    expect(second['fallbackShown'], isFalse);
    expect(second['shownAt'], isNot(firstAt));
  });

  testWidgets(
      "the engine's own fresh send carries no opt-in: after WhatsApp the choice shows again",
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, _engine('whatsapp')));
    adapter.queue('/contact/resend',
        const EngineReply(410, {'error': 'challenge_expired'}));
    await _choose(tester, 'whatsapp');
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(adapter.bodiesOf('/contact/send'), hasLength(1));
    expect(find.text(kSendCodeOnWhatsapp), findsOneWidget);
    adapter.queue(
        '/contact/send', EngineReply(200, _engine('sms', id: 'chal_2')));
    await _choose(tester, 'sms');
    expect(adapter.bodiesOf('/contact/send'), hasLength(2));
    expect(_lastSend(adapter)['via'], 'sms');
    expect(_lastSend(adapter).containsKey('consent'), isFalse);
  });

  testWidgets(
      "the engine's own fresh send after an SMS code goes by SMS, with no opt-in",
      (tester) async {
    final adapter = EngineAdapter();
    await _pump(tester, adapter, _optInOn);
    adapter.queue('/contact/send', EngineReply(200, _engine('sms')));
    adapter.queue(
        '/contact/send', EngineReply(200, _engine('sms', id: 'chal_2')));
    adapter.queue('/contact/resend',
        const EngineReply(410, {'error': 'challenge_expired'}));
    await _choose(tester, 'sms');
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(adapter.bodiesOf('/contact/send'), hasLength(2));
    expect(_lastSend(adapter)['via'], 'sms');
    expect(_lastSend(adapter).containsKey('consent'), isFalse);
  });

  for (final code in ['consent_notice_retired', 'consent_notice_unknown']) {
    testWidgets(
        'on 400 $code, says so plainly and offers SMS when the step has it',
        (tester) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, _optInOn);
      adapter.queue('/contact/send', EngineReply(400, {'error': code}));
      await _choose(tester, 'whatsapp');
      expect(find.text(whatsappNoticeRefusedText()), findsOneWidget);
      // The row and the button switch to SMS, where the words point.
      expect(_row, findsOneWidget);
      expect(tester.getSemantics(_row).label, 'Send the code by SMS, change');
      expect(find.text(kSendCodeOnWhatsapp), findsNothing);
      adapter.queue('/contact/send', EngineReply(200, sendBody()));
      await tester.tap(_button);
      await settle(tester);
      expect(_lastSend(adapter)['via'], 'sms');
      expect(_lastSend(adapter).containsKey('consent'), isFalse);
    });

    testWidgets('on 400 $code on a WhatsApp-only step, offers no SMS',
        (tester) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, _whatsappOnly);
      adapter.queue('/contact/send', EngineReply(400, {'error': code}));
      await _choose(tester, 'whatsapp');
      expect(find.text(whatsappNoticeRefusedNoSmsText('Acme Bank')),
          findsOneWidget);
      expect(_row, findsNothing);
    });
  }

  // QA H3: the consent Core records is the text "Send code on WhatsApp", so
  // only a press of a control labelled exactly that carries whatsappOptIn.
  group('a new code for a WhatsApp step', () {
    testWidgets(
        '4.5.0 Core: "Resend code" shows the choice again, sends nothing',
        (tester) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, _optInOn);
      adapter.queue('/contact/send', EngineReply(200, _sent('whatsapp')));
      await _choose(tester, 'whatsapp');
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(adapter.bodiesOf('/contact/send'), hasLength(1));
      expect(find.text(kSendCodeOnWhatsapp), findsOneWidget);
    });

    testWidgets(
        '"Send a new code" shows the choice again; "Send code" with SMS carries no consent',
        (tester) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, _optInOn);
      adapter.queue(
          '/contact/send',
          EngineReply(200, {
            ...sendBody(delivery: 'failed', resendAt: null),
            'deliveryChannel': 'whatsapp',
          }));
      await _choose(tester, 'whatsapp');
      await tester.tap(find.text('Send a new code'));
      await settle(tester);
      expect(adapter.bodiesOf('/contact/send'), hasLength(1));
      adapter.queue(
          '/contact/send', EngineReply(200, _engine('sms', id: 'chal_2')));
      await _choose(tester, 'sms');
      expect(_lastSend(adapter)['via'], 'sms');
      expect(_lastSend(adapter).containsKey('consent'), isFalse);
    });

    testWidgets('a resend of the WhatsApp code sends no consent',
        (tester) async {
      final adapter = EngineAdapter();
      await _pump(tester, adapter, _optInOn);
      adapter.queue('/contact/send', EngineReply(200, _engine('whatsapp')));
      adapter.queue('/contact/resend', EngineReply(200, _engine('whatsapp')));
      await _choose(tester, 'whatsapp');
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      final resends = adapter.bodiesOf('/contact/resend');
      expect(resends, hasLength(1));
      expect((resends.single as Map).containsKey('consent'), isFalse);
    });
  });
}
