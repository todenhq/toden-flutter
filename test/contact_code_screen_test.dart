import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/contact_code_screen.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/contact_verification_screen.dart';
import 'package:toden_flutter/src/widgets/otp_input.dart';
import 'package:toden_flutter/src/widgets/otp_shake.dart';

import 'contact_engine_harness.dart';

// The contact step's code screen (2026-12-13, laid out as React Native's):
// the channel's hero beside "Enter the 6-digit code" and where to look, the
// test-mode pill in Sandbox and Development only, fixed cells from the start
// edge, Resend and the other channel as small pills under them, the card with
// where the code went (Change) and keeping it private, no Paste code, the
// cells' motion (none under reduced motion), and the verified beat before the
// step moves on.

const _whatsapp = PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');

late ProviderContainer _container;

Future<EngineAdapter> _codeOut(WidgetTester tester,
    {String channel = 'sms',
    String? environment,
    PhoneVerificationConfig phone = const PhoneVerificationConfig(enabled: true),
    bool still = false}) async {
  final adapter = EngineAdapter()
    ..queue('/contact/send',
        EngineReply(200, {...sendBody(delivery: 'accepted'), 'deliveryChannel': channel}));
  _container = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(VerificationConfig(
      apiKey: 'pk_test_x',
      country: 'NG',
      consentStep: false,
      phoneVerification: phone,
    )),
    verificationApiServiceProvider.overrideWithValue(EngineApi(adapter)),
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
        status: ServerConfigStatus.ready, environment: environment)),
    kYCNotifierProvider.overrideWith(VerificationNotifier.new),
  ]);
  addTearDown(_container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: _container,
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const Scaffold(
          body: SingleChildScrollView(
              child: ContactVerificationScreen(channel: 'phone')),
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.enterText(find.byType(TextField), '8031234567');
  await tester.pump();
  final whatsapp = find.text('Send code on WhatsApp');
  await tester.tap(whatsapp.evaluate().isNotEmpty ? whatsapp : find.text('Send code'));
  await settle(tester);
  return adapter;
}

void main() {
  group('the code screen words', () {
    test('by the channel that carried the code, and the email', () {
      expect(enterCodeKey(alphanumeric: false), 'contact.codeScreen.enterCode');
      expect(enterCodeKey(alphanumeric: true), 'contact.codeScreen.enterCodeAlphanumeric');
      expect(sentByKey(isPhone: true, shown: 'whatsapp'), 'contact.codeScreen.sentOnWhatsapp');
      expect(sentByKey(isPhone: true, shown: 'sms'), 'contact.codeScreen.sentBySms');
      expect(sentByKey(isPhone: false, shown: 'whatsapp'), 'contact.codeScreen.sentByEmail');
      expect(codeHintKey(isPhone: true, shown: 'whatsapp'), 'contact.codeScreen.hintWhatsapp');
      expect(codeHintKey(isPhone: true, shown: 'sms'), 'contact.codeScreen.hintSms');
      expect(codeHintKey(isPhone: false, shown: 'sms'), 'contact.codeScreen.hintEmail');
      expect(changeNameKey(isPhone: true), 'contact.codeScreen.changePhone');
      expect(changeNameKey(isPhone: false), 'contact.codeScreen.changeEmail');
    });

    test('formats a number as the phone field does, and leaves an address as typed', () {
      expect(sentDestination('+2348059958323', isPhone: true), '+234 805 995 8323');
      expect(sentDestination('a@b.co', isPhone: false), 'a@b.co');
      expect(sentDestination('not a number', isPhone: true), 'not a number');
    });

    test('the privacy line names the organisation, never Toden twice', () {
      expect(companyName(' Spendin ', 'Other'), 'Spendin');
      expect(companyName(null, 'Acme'), 'Acme');
      expect(companyName('Toden', 'Acme'), isNull);
      expect(companyName('', null), isNull);
      expect(privateCaption('Acme').key, 'contact.codeScreen.privateCompany');
      expect(privateCaption(null).key, 'contact.codeScreen.privateNoCompany');
    });

    test("an organisation's own codeSent words are noticed in any language", () {
      const custom = {
        'fr': {'contact.phone.codeSent': 'Code envoyé à {destination}.'}
      };
      expect(codeSentCustomised(custom, isPhone: true), isTrue);
      expect(codeSentCustomised(custom, isPhone: false), isFalse);
      expect(codeSentCustomised(null, isPhone: true), isFalse);
      expect(codeSentKey(isPhone: true, alphanumeric: true, channelNamed: false),
          'contact.phone.codeSentNoChannelAlphanumeric');
    });
  });

  test('the test-mode chip: Sandbox and Development only, with zeros of the code length', () {
    expect(testModeChipShown('SANDBOX'), isTrue);
    expect(testModeChipShown('DEVELOPMENT'), isTrue);
    expect(testModeChipShown('PRODUCTION'), isFalse);
    expect(testModeChipShown(null), isFalse);
    expect(testModeCode(6), '000000');
    expect(testModeCode(4), '0000');
  });

  test('motion: none under reduced motion, and a 35 ms cascade otherwise', () {
    const still = OtpMotion(still: true);
    expect([still.pop, still.fade, still.shake, still.checkDraw], everyElement(Duration.zero));
    expect(still.shakeAmplitude, 0);
    expect(still.popFrom, 1);
    expect(still.cascadeDelay(4, 0), Duration.zero);
    const moving = OtpMotion(still: false);
    expect(moving.pop, const Duration(milliseconds: 160));
    expect(moving.fade, const Duration(milliseconds: 100));
    expect(moving.shake, const Duration(milliseconds: 300));
    expect(moving.popFrom, 0.85);
    expect(moving.shakeAmplitude, 8);
    expect(moving.cascadeDelay(3, 1), const Duration(milliseconds: 70));
    expect(moving.cascadeDelay(1, 1), Duration.zero);
    expect(kVerifiedBeat, const Duration(milliseconds: 700));
  });

  testWidgets('the code screen: the hero row, the pills under the cells, then the card',
      (tester) async {
    await _codeOut(tester, channel: 'whatsapp', phone: _whatsapp);
    expect(find.text('Enter the 6-digit code'), findsOneWidget);
    expect(find.text('Open WhatsApp to find your code.'), findsOneWidget);
    expect(find.text('+234 803 123 4567'), findsOneWidget);
    expect(find.text('Sent on WhatsApp'), findsOneWidget);
    expect(find.text('Keep this code private'), findsOneWidget);
    expect(find.text('Don’t share it with anyone.'), findsOneWidget);
    expect(find.text('Didn’t get it?'), findsNothing);
    expect(find.text('Paste code'), findsNothing);
    expect(find.byKey(const Key('contact-code-test-mode')), findsNothing);
    final title = tester.getTopLeft(find.byKey(const Key('contact-code-title'))).dy;
    final cells = tester.getTopLeft(find.byKey(const ValueKey('otp-cell-0'))).dy;
    final pills = tester.getTopLeft(find.byKey(const Key('contact-code-actions'))).dy;
    final card = tester.getTopLeft(find.byKey(const Key('contact-code-card'))).dy;
    final verify = tester.getTopLeft(find.byKey(const Key('contact-primary'))).dy;
    expect(title, lessThan(cells));
    expect(cells, lessThan(pills));
    expect(pills, lessThan(card));
    expect(card, lessThan(verify));
    // The other channel sits beside Resend as a pill.
    expect(find.descendant(
        of: find.byKey(const Key('contact-code-actions')),
        matching: find.text('Get it by SMS')), findsOneWidget);
  });

  testWidgets('an SMS code hints at messages; the test-mode pill shows in Sandbox, above the cells',
      (tester) async {
    await _codeOut(tester, environment: 'SANDBOX');
    expect(find.text('Check your messages for your code.'), findsOneWidget);
    expect(find.text('Sent by SMS'), findsOneWidget);
    final pill = find.byKey(const Key('contact-code-test-mode'));
    expect(pill, findsOneWidget);
    expect(find.textContaining('Use 000000. No real code was sent.', findRichText: true), findsOneWidget);
    expect(tester.getTopLeft(pill).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('otp-cell-0'))).dy));
  });

  testWidgets('Change in the card goes back to the number, still filled, and a new send clears it',
      (tester) async {
    final adapter = await _codeOut(tester);
    await tester.tap(find.byKey(const Key('contact-code-change')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Enter the 6-digit code'), findsNothing);
    expect(find.text('Confirm your phone number'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text.replaceAll(RegExp(r'\D'), ''), '8031234567');
    adapter.queue('/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
    await tester.tap(find.text('Send code'));
    await settle(tester);
    expect(adapter.bodiesOf('/contact/send'), hasLength(2));
    expect(find.text('Enter the 6-digit code'), findsOneWidget);
  });

  testWidgets('a correct code shows the drawn check, then moves on after the beat, not before',
      (tester) async {
    final adapter = await _codeOut(tester);
    final before = _container.read(kYCNotifierProvider).currentStep;
    adapter.queue('/contact/check', const EngineReply(200, {'verified': true, 'token': 'tok_1'}));
    await tester.enterText(find.byType(TextField), '123456');
    await settle(tester);
    expect(find.byKey(const Key('contact-verified-beat')), findsOneWidget);
    expect(find.text('Number confirmed'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_container.read(kYCNotifierProvider).currentStep, before);
    await tester.pump(const Duration(milliseconds: 150));
    expect(_container.read(kYCNotifierProvider).currentStep, isNot(before));
  });

  testWidgets('the beat is dropped with the screen', (tester) async {
    final adapter = await _codeOut(tester, still: true);
    final before = _container.read(kYCNotifierProvider).currentStep;
    adapter.queue('/contact/check', const EngineReply(200, {'verified': true, 'token': 'tok_1'}));
    await tester.enterText(find.byType(TextField), '123456');
    await settle(tester);
    expect(find.byKey(const Key('contact-verified-beat')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(_container.read(kYCNotifierProvider).currentStep, before);
  });

  testWidgets('a wrong code shakes the cells, except under reduced motion', (tester) async {
    Future<double> shakeAfterSignal({required bool still}) async {
      Widget at(int signal) => MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: OtpShake(signal: signal, child: const SizedBox(width: 10, height: 10)),
            ),
          );
      await tester.pumpWidget(at(0));
      await tester.pumpWidget(at(1));
      await tester.pump(const Duration(milliseconds: 40));
      final transform = tester.widget<Transform>(find.descendant(
          of: find.byType(OtpShake), matching: find.byType(Transform)));
      final dx = transform.transform.getTranslation().x;
      await tester.pump(const Duration(milliseconds: 400));
      return dx;
    }

    expect((await shakeAfterSignal(still: false)).abs(), greaterThan(0));
    expect(await shakeAfterSignal(still: true), 0);
  });

  Future<void> pumpField(WidgetTester tester,
      {bool still = false, int wrongCount = 0, double width = 360}) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: OtpInput(
                length: 6,
                style: OtpInputStyle.segmented,
                wrongCount: wrongCount,
                status: const Text('The code expires in 4:51'),
                onCompleted: (_) {},
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  Size cell(WidgetTester tester, int i) => tester.getSize(find.byKey(ValueKey('otp-cell-$i')));

  /// The pop's Transform and Opacity around cell [i]'s character.
  (double, double) popOf(WidgetTester tester, int i) {
    final glyph = find.descendant(
        of: find.byKey(ValueKey('otp-cell-$i')), matching: find.byType(OtpCellGlyph));
    final scale = tester
        .widget<Transform>(find.descendant(of: glyph, matching: find.byType(Transform)).first)
        .transform
        .entry(0, 0);
    final opacity = tester
        .widget<Opacity>(find.descendant(of: glyph, matching: find.byType(Opacity)).first)
        .opacity;
    return (scale, opacity);
  }

  testWidgets('every cell is the same fixed box from the start edge, the focused one included',
      (tester) async {
    await pumpField(tester);
    await tester.enterText(find.byType(TextField), '12345');
    await tester.pump(const Duration(milliseconds: 400));
    final first = cell(tester, 0);
    for (var i = 1; i < 6; i++) {
      expect(cell(tester, i), first, reason: 'cell $i');
    }
    expect(first, const Size(kOtpCellWidth, kOtpCellHeight));
    final field = tester.getTopLeft(find.byType(OtpInput)).dx;
    expect(tester.getTopLeft(find.byKey(const ValueKey('otp-cell-0'))).dx, closeTo(field, 0.01));
  });

  testWidgets('narrower cells only when the width cannot hold them', (tester) async {
    await pumpField(tester, width: 280);
    final first = cell(tester, 0);
    expect(first.height, kOtpCellHeight);
    expect(first.width * 6 + kOtpCellGap * 5, closeTo(280, 0.01));
  });

  testWidgets('no Paste code: the status line sits alone under the cells', (tester) async {
    await pumpField(tester);
    expect(find.text('Paste code'), findsNothing);
    final row = find.byKey(const Key('otp-status-row'));
    expect(find.descendant(of: row, matching: find.text('The code expires in 4:51')), findsOneWidget);
    expect(tester.getTopLeft(find.text('The code expires in 4:51')).dx,
        closeTo(tester.getTopLeft(row).dx, 0.01));
  });

  testWidgets('on the real code screen a typed digit pops and the focus ring glides to the next cell',
      (tester) async {
    await _codeOut(tester, channel: 'whatsapp', phone: _whatsapp);
    final field = find.descendant(of: find.byType(OtpInput), matching: find.byType(TextField));
    double ringLeft() => tester.getTopLeft(find.byKey(const Key('otp-focus-ring'))).dx;
    final before = ringLeft();
    await tester.enterText(field, '1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final (scale, opacity) = popOf(tester, 0);
    expect(scale, inExclusiveRange(0.85, 1.0));
    expect(opacity, inExclusiveRange(0.0, 1.0));
    const pitch = kOtpCellWidth + kOtpCellGap;
    expect(ringLeft() - before, inExclusiveRange(0, pitch));
    await tester.pump(const Duration(milliseconds: 300));
    expect(popOf(tester, 0), (1.0, 1.0));
    expect(ringLeft() - before, closeTo(pitch, 0.01));
  });

  testWidgets('a wrong code on the real code screen shakes the cells and shows the error under the pills',
      (tester) async {
    final adapter = await _codeOut(tester);
    adapter.queue('/contact/check',
        const EngineReply(400, {'error': 'invalid_code', 'attemptsRemaining': 2}));
    final field = find.descendant(of: find.byType(OtpInput), matching: find.byType(TextField));
    await tester.enterText(field, '123456');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 40));
    final shake = tester.widget<Transform>(find.descendant(
        of: find.byType(OtpShake), matching: find.byType(Transform)).first);
    expect(shake.transform.getTranslation().x.abs(), greaterThan(1));
    await settle(tester);
    final alert = tester.getTopLeft(find.byKey(const Key('contact-code-alert'))).dy;
    expect(alert, greaterThan(tester.getTopLeft(find.byKey(const Key('contact-code-actions'))).dy));
    expect(alert, lessThan(tester.getTopLeft(find.byKey(const Key('contact-code-card'))).dy));
  });

  testWidgets('a typed character pops in: halfway it is growing and still fading in', (tester) async {
    await pumpField(tester);
    await tester.enterText(find.byType(TextField), '1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final (scale, opacity) = popOf(tester, 0);
    expect(scale, greaterThan(0.85));
    expect(scale, lessThan(1.0));
    expect(opacity, lessThan(1.0));
    expect(opacity, greaterThan(0.0));
    await tester.pumpAndSettle();
    expect(popOf(tester, 0), (1.0, 1.0));
  });

  testWidgets('a paste cascades left to right', (tester) async {
    await pumpField(tester);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(popOf(tester, 0).$2, greaterThan(0));
    expect(popOf(tester, 5).$2, 0);
    await tester.pumpAndSettle();
    expect(popOf(tester, 5), (1.0, 1.0));
  });

  testWidgets('a wrong code empties the field and shakes the cells mid-way', (tester) async {
    await pumpField(tester);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump(const Duration(milliseconds: 600));
    await pumpField(tester, wrongCount: 1);
    await tester.pump(const Duration(milliseconds: 25));
    final shake = tester.widget<Transform>(find.descendant(
        of: find.byType(OtpShake), matching: find.byType(Transform)).first);
    expect(shake.transform.getTranslation().x.abs(), greaterThan(2));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('no pop, cascade or shake when animations are disabled', (tester) async {
    await pumpField(tester, still: true);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      expect(popOf(tester, i), (1.0, 1.0), reason: 'cell $i');
    }
    await pumpField(tester, still: true, wrongCount: 1);
    await tester.pump(const Duration(milliseconds: 25));
    final shake = tester.widget<Transform>(find.descendant(
        of: find.byType(OtpShake), matching: find.byType(Transform)).first);
    expect(shake.transform.getTranslation().x, 0);
  });
}
