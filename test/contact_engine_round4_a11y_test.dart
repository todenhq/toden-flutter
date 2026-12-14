import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';

import 'contact_engine_harness.dart';

// ─── The phone step's accessibility, round 4 ─────────────────────────────────
//
// On the real screen over the fake HTTP adapter:
// - a waiting "Send a new code" is named as waiting while its resend is in
//   flight too, from the same label it shows (A11Y-08, A11Y-02);
// - a resend 404 `feature_unavailable` hands focus to the code field, whether
//   the send it falls back to answers or fails (A11Y-05, R3);
// - a refused first send is announced on iOS without a live region, and
//   Android keeps 4.5.0's card (A11Y-09);
// - a limit note is announced once, never as an alert (A11Y-03, R10).

const _wrongLast = EngineReply(400, {
  'error': 'invalid_code',
  'attemptsRemaining': 0,
});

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

/// A code sent and accepted with Resend ready, then its last attempt used.
Future<EngineAdapter> _usedUp(WidgetTester tester) async {
  final adapter = EngineAdapter();
  await pumpPhoneStep(
      tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
  adapter.queue('/contact/check', _wrongLast);
  await tester.enterText(find.byType(TextField), '123456');
  await settle(tester);
  return adapter;
}

const _sendTime = Duration(seconds: 2);

bool _fieldFocused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

void main() {
  testWidgets('a "Send a new code" whose resend is in flight is named waiting',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = await _usedUp(tester);
    expect(find.bySemanticsLabel('Send a new code'), findsOneWidget);
    adapter.queue(
        '/contact/resend',
        EngineReply(200, sendBody(delivery: 'pending'),
            delay: const Duration(seconds: 2)));
    await tester.tap(find.text('Send a new code'));
    await tester.pump();
    expect(find.bySemanticsLabel('Send a new code, not available yet'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    semantics.dispose();
  });

  for (final (name, answer) in [
    ('answers', EngineReply(200, sendBody(), delay: _sendTime)),
    ('fails',
        const EngineReply(429, {'error': 'send_rate_limited'}, delay: _sendTime)),
  ]) {
    testWidgets(
        'a resend 404 hands focus to the code field when the send '
        '$name', (tester) async {
      final semantics = tester.ensureSemantics();
      final sent = _channel(tester);
      final adapter = EngineAdapter();
      await pumpPhoneStep(
          tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      adapter.queue('/contact/resend',
          const EngineReply(404, {'error': 'feature_unavailable'}));
      adapter.queue('/contact/send', answer);
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      // At once, while the send it falls back to is out.
      expect(
          adapter.paths, ['/contact/send', '/contact/resend', '/contact/send']);
      expect(sent, contains('focus: '));
      // And on the field, typing, once that send has answered.
      await tester.pump(_sendTime);
      await settle(tester);
      expect(_fieldFocused(tester), isTrue);
      semantics.dispose();
    });
  }

  testWidgets('a resend 410 sends a fresh code without moving focus',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final sent = _channel(tester);
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/resend',
        const EngineReply(410, {'error': 'challenge_expired'}));
    adapter.queue('/contact/send', EngineReply(200, sendBody(), delay: _sendTime));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    await tester.pump(_sendTime);
    await settle(tester);
    expect(
        adapter.paths, ['/contact/send', '/contact/resend', '/contact/send']);
    expect(sent.where((m) => m.startsWith('focus')), isEmpty);
    semantics.dispose();
  });

  const refused = EngineReply(400, {
    'error': 'invalid_destination',
    'reason': 'number_type_not_supported',
  });
  const refusal =
      'This number cannot receive verification codes. Use a mobile number.';
  int liveRegionsAbove(String words) => find
      .ancestor(
          of: find.text(words),
          matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true))
      .evaluate()
      .length;

  testWidgets('iOS: a refused first send is announced, with no live region',
      (tester) async {
    final sent = _channel(tester);
    await pumpPhoneStep(tester, EngineAdapter(), refused);
    expect(find.text(refusal), findsOneWidget);
    expect(sent, contains('announce: $refusal'));
    expect(liveRegionsAbove(refusal), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android: a refused first send keeps 4.5.0\'s card',
      (tester) async {
    final sent = _channel(tester);
    await pumpPhoneStep(tester, EngineAdapter(), refused);
    expect(find.text(refusal), findsOneWidget);
    expect(sent.where((m) => m.startsWith('announce')), isEmpty);
    final wrapper = find.ancestor(
        of: find.byType(UiAlert),
        matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true));
    expect(wrapper, findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a limit note is announced once, not as an alert',
      (tester) async {
    final sent = _channel(tester);
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/resend',
        const EngineReply(429, {'error': 'resend_limit_reached'}));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    const note = 'No more codes can be sent. Enter the last code you received.';
    expect(find.text(note), findsOneWidget);
    expect(sent.where((m) => m.startsWith('announce')), ['announce: $note']);
    expect(find.byType(UiAlert), findsNothing);
  });
}
