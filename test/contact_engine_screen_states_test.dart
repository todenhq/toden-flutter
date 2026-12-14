import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;
import 'package:toden_flutter/src/screens/contact_code_extras.dart' show ContactCodePill;

import 'contact_engine_harness.dart';

// ─── The phone step in engine mode: what a tap leaves on screen ──────────────
//
// A resend in flight keeps the code field typed into and focused, as on web
// and React Native (A6); the "Send by {channel} instead" link waits for the
// cooldown like Resend does, so taps cannot buy sends and polls (M5-SEC-03);
// a waiting "Send a new code" is named for what it says (A4).

const _twoChannels =
    PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');

Finder get _otherChannel =>
    find.widgetWithText(ContactCodePill, 'Send code on WhatsApp');

bool _codeFocused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

void main() {
  testWidgets('a resend in flight keeps the field enabled, focused and typed',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'failed')));
    await tester.enterText(find.byType(TextField), '123');
    await tester.pump();
    expect(_codeFocused(tester), isTrue);
    adapter.queue('/contact/resend',
        const EngineReply(503, {'error': 'engine_unavailable'}));
    await tester.tap(find.text('Resend code'));
    await tester.pump();

    // In flight: the resend control is busy, the field is not.
    expect(
        tester
            .widget<ContactCodePill>(find.widgetWithText(ContactCodePill, 'Resend code')).onTap,
        isNull);
    expect(codeField(tester).enabled, isTrue);
    expect(_codeFocused(tester), isTrue);
    expect(tester.widget<UiButton>(find.byKey(kContactPrimaryKey)).isLoading, isFalse);
    expect(tester.widget<UiButton>(find.byKey(kContactPrimaryKey)).onPressed, isNull);

    await settle(tester);
    expect(adapter.paths.last, '/contact/resend');
    expect(codeField(tester).enabled, isTrue);
    expect(_codeFocused(tester), isTrue);
    expect(codeField(tester).controller?.text, '123');
  });

  testWidgets('the other-channel link waits for the resend cooldown',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester,
        adapter,
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))),
        phone: _twoChannels, servedName: 'Acme Bank');
    expect(_otherChannel, findsOneWidget);
    expect(tester.widget<ContactCodePill>(_otherChannel).onTap, isNull);
  });

  testWidgets('the other-channel link sends once resend is ready',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'unknown')),
        phone: _twoChannels, servedName: 'Acme Bank');
    expect(tester.widget<ContactCodePill>(_otherChannel).onTap, isNotNull);
  });

  testWidgets('a waiting "Send a new code" keeps its visible words in its name',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester,
        adapter,
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))));
    adapter.queue(
        '/contact/check',
        const EngineReply(
            400, {'error': 'invalid_code', 'attemptsRemaining': 0}));
    await tester.enterText(find.byType(TextField), '111111');
    await settle(tester);

    expect(find.text('Send a new code'), findsOneWidget);
    expect(find.bySemanticsLabel('Send a new code, not available yet'),
        findsOneWidget);
    expect(find.bySemanticsLabel('Resend code, not available yet'),
        findsOneWidget);
    semantics.dispose();
  });
}
