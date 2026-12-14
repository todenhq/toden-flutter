import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;

import 'contact_engine_harness.dart';

// ─── The phone step: round 5 ─────────────────────────────────────────────────
//
// On the real screen over the fake HTTP adapter:
// - a check that ends the session clears the send the engine queued behind it
//   and never runs it (decision 1, QA4-03); web and React Native pin the same;
// - after a used-up answer for the current code the engine owns the lock and
//   the legacy used-up flag is not set (decision 9, QA4-07).

/// A failed code with Resend ready; Resend tapped (answer [resend]), then a
/// full code typed while it is out, checked with [check].
Future<EngineAdapter> _resendThenType(
    WidgetTester tester, EngineReply resend, EngineReply check) async {
  final adapter = EngineAdapter();
  await pumpPhoneStep(
      tester, adapter, EngineReply(200, sendBody(delivery: 'failed')));
  adapter.queue('/contact/resend', resend);
  adapter.queue('/contact/check', check);
  await tester.tap(find.text('Resend code'));
  await tester.pump();
  await tester.enterText(find.byType(TextField), '123456');
  await tester.pump();
  return adapter;
}

void main() {
  for (final (name, status) in const [
    ('challenge_expired', 410),
    ('feature_unavailable', 404),
  ]) {
    testWidgets(
        'a check that ends the session drops the send queued by a resend '
        '$name', (tester) async {
      final adapter = await _resendThenType(
          tester,
          EngineReply(status, {'error': name},
              delay: const Duration(seconds: 2)),
          const EngineReply(409, {'error': 'session_declined'},
              delay: Duration(seconds: 5)));
      adapter.queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      await tester.pump(const Duration(seconds: 20));
      expect(adapter.paths,
          ['/contact/send', '/contact/resend', '/contact/check']);
    });
  }

  testWidgets(
      'used up for the current code leaves no legacy lock behind: resend 404 '
      'then a refused fallback send reads open', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/check',
        const EngineReply(400, {'error': 'invalid_code', 'attemptsRemaining': 0}));
    await tester.enterText(find.byType(TextField), '123456');
    await settle(tester);
    // The engine owns the lock while it is on.
    expect(codeField(tester).enabled, isFalse);
    expect(tester.widget<UiButton>(find.byKey(kContactPrimaryKey)).label,
        'Send a new code');
    adapter
      ..queue('/contact/resend',
          const EngineReply(404, {'error': 'feature_unavailable'}))
      ..queue('/contact/send',
          const EngineReply(429, {'error': 'send_rate_limited'}));
    await tester.tap(find.byKey(kContactPrimaryKey));
    await settle(tester);
    expect(adapter.paths.last, '/contact/send');
    // Web and React Native end the same way: the flag was never left set.
    expect(codeField(tester).enabled, isNot(false));
    expect(tester.widget<UiButton>(find.byKey(kContactPrimaryKey)).label, 'Verify code');
  });
}
