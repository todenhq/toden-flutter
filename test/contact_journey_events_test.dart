import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/utils/step_log.dart';
import 'package:toden_flutter/toden_flutter.dart' show UiButton;

import 'contact_engine_harness.dart';

// ─── The contact step's drop-off events (4.5.0), with the phone code engine ──
//
// A code asked for again is `code_resent`, a wrong code is `code_invalid`.
// The engine moved the step's calls into contact_verification_calls.dart and
// its resend into the engine controller, so these pin that both modes still
// record them, the engine's accepted resend included.

List<String> _events() => ((StepLog.snapshot()?['events'] as List?) ?? const [])
    .cast<Map<String, dynamic>>()
    .map((e) => '${e['code']}:${e['detail']}')
    .toList();

Future<void> _type(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField), code);
  await settle(tester);
}

void main() {
  setUp(StepLog.reset);

  testWidgets('flag-off Core: Resend is code_resent, a wrong code code_invalid',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(tester, adapter, EngineReply(200, sendBody()));
    expect(_events(), isEmpty);
    adapter
      ..queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')))
      ..queue(
          '/contact/check',
          const EngineReply(
              400, {'error': 'invalid_code', 'attemptsRemaining': 2}));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    await _type(tester, '111111');
    expect(_events(), ['code_resent:phone', 'code_invalid:phone']);
  });

  testWidgets('engine mode: an accepted resend is code_resent', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester,
        adapter,
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(-1))));
    adapter.queue(
        '/contact/resend',
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(adapter.paths, ['/contact/send', '/contact/resend']);
    expect(_events(), ['code_resent:phone']);
  });

  testWidgets('engine mode: a resend 404 falls back and is code_resent once',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter
      ..queue('/contact/resend',
          const EngineReply(404, {'error': 'feature_unavailable'}))
      ..queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(
        adapter.paths, ['/contact/send', '/contact/resend', '/contact/send']);
    expect(_events(), ['code_resent:phone']);
  });

  testWidgets('a right code records nothing', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/check',
        const EngineReply(200, {'verified': true, 'token': 'tok_1'}));
    await _type(tester, '222222');
    expect(adapter.paths, ['/contact/send', '/contact/check']);
    expect(_events(), isEmpty);
  });

  testWidgets('engine mode: "Send a new code" over a code is code_resent',
      (tester) async {
    // REL-03: Core can send no more codes for this one and its delivery
    // failed, so the primary sends a new code, as web and RN record it.
    final adapter = EngineAdapter();
    await pumpPhoneStep(tester, adapter,
        EngineReply(200, sendBody(delivery: 'failed', resendAt: null)));
    adapter.queue(
        '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
    await tester.tap(find.widgetWithText(UiButton, 'Send a new code'));
    await settle(tester);
    expect(adapter.paths, ['/contact/send', '/contact/send']);
    expect(_events(), ['code_resent:phone']);
  });
}
