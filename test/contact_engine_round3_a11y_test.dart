import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/screens/contact_resend_control.dart';
import 'package:toden_flutter/src/screens/contact_code_extras.dart' show ContactCodePill;

import 'contact_engine_harness.dart';

// ─── The phone step's accessibility, round 3 ─────────────────────────────────
//
// On the real screen over the fake HTTP adapter:
// - waiting names are `{visible label}, not available yet`, so an org's own
//   words lead them (M5R2-08);
// - a waiting "Send by {channel} instead" link looks disabled (M5R2-06);
// - a new code is announced even when its status reads the same: iOS says it
//   again, a live region empties and refills (M5R2-03);
// - when the resend control empties under the screen reader, focus goes to
//   the code field, else the primary (M5R2-05, QA2-06 A5).

const _twoChannels =
    PhoneVerificationConfig(
    enabled: true, channels: ['sms', 'whatsapp'], whatsappSender: 'toden');

Finder get _otherChannel =>
    find.widgetWithText(ContactCodePill, 'Send code on WhatsApp');

/// Every message sent on the accessibility channel, as `type: message`.
List<String> _channel(WidgetTester tester) {
  final sent = <String>[];
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility, (message) async {
    final data = (message as Map)['data'] as Map?;
    sent.add('${message['type']}: ${data?['message'] ?? ''}');
    return null;
  });
  return sent;
}

/// Puts the screen reader on the resend control.
void _focusResendControl(WidgetTester tester) {
  final node = tester.getSemantics(find.byType(ContactResendControl));
  node.owner!.performAction(node.id, SemanticsAction.didGainAccessibilityFocus);
}

// The happy path has no line (owner, 2026-12-10): these use one that still shows.
const _mayArrive =
    'Your code may still arrive. Enter it when it does, or resend the code.';

void main() {
  testWidgets('a renamed Resend leads its waiting name', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPhoneStep(
        tester,
        EngineAdapter(),
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))),
        texts: const {
          'en': {'contact.code.resend': 'Send again'},
        });
    expect(
        find.bySemanticsLabel('Send again, not available yet'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a waiting other-channel pill is muted and reads as disabled',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPhoneStep(
        tester,
        EngineAdapter(),
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))),
        phone: _twoChannels,
        servedName: 'Acme Bank');
    expect(tester.widget<ContactCodePill>(_otherChannel).onTap, isNull);
    expect(
        tester
            .getSemantics(_otherChannel)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse);
    semantics.dispose();
  });

  testWidgets('iOS: a resent code is announced though its line reads the same',
      (tester) async {
    final sent = _channel(tester);
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'unknown')));
    await tester.pump();
    adapter.queue(
        '/contact/resend', EngineReply(200, sendBody(delivery: 'unknown')));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(sent.where((m) => m == 'announce: $_mayArrive'), hasLength(2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android: a resent code empties the live region, then refills it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'unknown')));
    expect(find.bySemanticsLabel(_mayArrive), findsOneWidget);
    adapter.queue(
        '/contact/resend', EngineReply(200, sendBody(delivery: 'unknown')));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(find.text(_mayArrive), findsOneWidget);
    expect(find.bySemanticsLabel(_mayArrive), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.bySemanticsLabel(_mayArrive), findsOneWidget);
    semantics.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('an emptied resend control hands focus to the primary',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final sent = _channel(tester);
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'failed')));
    _focusResendControl(tester);
    adapter.queue('/contact/resend',
        const EngineReply(404, {'error': 'challenge_not_found'}));
    await tester.tap(find.text('Resend code'));
    await settle(tester);

    expect(find.text('Send a new code'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused?.findAncestorWidgetOfExactType<UiButton>(), isNotNull);
    expect(sent, contains('focus: '));
    semantics.dispose();
  });

  testWidgets('an emptied resend control hands focus to a live code field',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    _focusResendControl(tester);
    adapter.queue(
        '/contact/resend',
        const EngineReply(400, {
          'error': 'invalid_destination',
          'reason': 'number_type_not_supported',
        }));
    await tester.tap(find.text('Resend code'));
    await settle(tester);

    expect(find.text('Resend code'), findsNothing);
    expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue);
    semantics.dispose();
  });
}
