import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;

import 'contact_engine_harness.dart';

// ─── The phone step: a code checked while a resend is under way ──────────────
//
// Round 3, decision 3, at the screen (the driver half the shared rows cannot
// see): a code typed while a resend is in flight is checked (M5R2-02), Verify
// stays tappable, and a send the engine itself asks for (a resend 404
// `feature_unavailable` or 410) waits for that check and then runs once,
// unless the check verified the code.

const _slow = Duration(seconds: 2);
const _slower = Duration(seconds: 5);

/// A failed code with Resend ready; Resend tapped, its answer [resend] held
/// for 2 s; then [code] typed while it is out.
Future<EngineAdapter> _resendThenType(WidgetTester tester, EngineReply resend,
    {String code = '123456', EngineReply? check}) async {
  final adapter = EngineAdapter();
  await pumpPhoneStep(
      tester, adapter, EngineReply(200, sendBody(delivery: 'failed')));
  adapter.queue('/contact/resend', resend);
  if (check != null) adapter.queue('/contact/check', check);
  await tester.tap(find.text('Resend code'));
  await tester.pump();
  await tester.enterText(find.byType(TextField), code);
  await tester.pump();
  return adapter;
}

void main() {
  testWidgets('a full code typed during a resend is checked once',
      (tester) async {
    final adapter = await _resendThenType(
        tester, const EngineReply(503, {'error': 'engine_unavailable'}, delay: _slow),
        check: const EngineReply(400, {
          'error': 'invalid_code',
          'attemptsRemaining': 2,
        }));
    await tester.pump(_slower);
    await settle(tester);
    expect(
        adapter.paths, ['/contact/send', '/contact/resend', '/contact/check']);
  });

  testWidgets('Verify stays tappable while a resend is in flight',
      (tester) async {
    final adapter = await _resendThenType(
        tester, const EngineReply(503, {'error': 'engine_unavailable'}, delay: _slow),
        code: '12345',
        check: const EngineReply(400, {
          'error': 'invalid_code',
          'attemptsRemaining': 2,
        }));
    expect(adapter.paths, ['/contact/send', '/contact/resend']);
    final verify = tester.widget<UiButton>(find.byKey(kContactPrimaryKey));
    expect(verify.label, 'Verify code');
    expect(verify.onPressed, isNotNull);
    await tester.tap(find.byKey(kContactPrimaryKey));
    await tester.pump(_slower);
    await settle(tester);
    expect(
        adapter.paths, ['/contact/send', '/contact/resend', '/contact/check']);
  });

  for (final refusal in const [
    EngineReply(404, {'error': 'feature_unavailable'}, delay: _slow),
    EngineReply(410, {'error': 'challenge_expired'}, delay: _slow),
  ]) {
    final name = (refusal.body as Map)['error'];
    testWidgets('resend $name with a check out sends once, after the check',
        (tester) async {
      final adapter = await _resendThenType(tester, refusal,
          check: const EngineReply(
              400, {'error': 'invalid_code', 'attemptsRemaining': 0},
              delay: _slower));
      adapter.queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
      await tester.pump(_slow);
      await settle(tester);
      expect(adapter.paths,
          ['/contact/send', '/contact/resend', '/contact/check']);
      await tester.pump(_slower);
      await settle(tester);
      expect(adapter.paths, [
        '/contact/send',
        '/contact/resend',
        '/contact/check',
        '/contact/send',
      ]);
    });

    testWidgets('resend $name with a check out sends nothing once verified',
        (tester) async {
      final adapter = await _resendThenType(tester, refusal,
          check: const EngineReply(200, {'verified': true, 'token': 'tok_1'},
              delay: _slower));
      await tester.pump(_slow);
      await settle(tester);
      await tester.pump(_slower);
      await settle(tester);
      expect(adapter.paths,
          ['/contact/send', '/contact/resend', '/contact/check']);
    });
  }
}
