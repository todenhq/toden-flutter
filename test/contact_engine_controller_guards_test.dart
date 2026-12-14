import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';

import 'contact_engine_controller_harness.dart';

// ─── The engine controller: its own guards ───────────────────────────────────
//
// What the controller enforces whatever its caller does: a kept request id is
// dropped once Core has since answered for the challenge or after 60 s, so a
// later tap cannot replay an old attempt as a new code (M5-SEC-06); the status
// poll has one budget per code across restarts (M5-SEC-03); and no resend
// starts beside another request, and nothing runs after dispose (M5-SEC-08).

/// Sends a failed code with resend ready, then loses both tries of a resend,
/// so the controller keeps that tap's request id.
Future<EngineHarness> _lostResend(WidgetTester tester) async {
  final h = EngineHarness();
  h.controller.sendAnswered(engineHttp(
      200, engineBody('failed', resendAt: '2026-11-17T09:59:00.000Z')));
  h.resendAnswers.addAll([null, null]);
  await h.controller.resend();
  await tester.pump(const Duration(seconds: 1));
  expect(h.resends, hasLength(2));
  expect(h.controller.view.resendTap, ResendTap.resendSameId);
  return h;
}

void main() {
  testWidgets('a code used up after a lost resend gets a NEW request id',
      (tester) async {
    final h = await _lostResend(tester);
    h.controller.codeUsedUp();
    expect(h.controller.view.primary, PrimaryAction.resendNew);
    h.resendAnswers.add(engineHttp(200, engineBody('accepted')));
    await h.controller.resend();
    expect(h.resends, hasLength(3));
    expect(h.resends[2], isNot(h.resends[0]));
    h.controller.dispose();
  });

  testWidgets(
      'a kept request id is reused for 60 s, then a tap mints a new one',
      (tester) async {
    final h = await _lostResend(tester);
    h.clock += 59999;
    expect(h.controller.view.resendTap, ResendTap.resendSameId);
    h.clock += 1;
    expect(h.controller.view.resendTap, ResendTap.resend);
    h.resendAnswers.add(engineHttp(200, engineBody('accepted')));
    await h.controller.resend();
    expect(h.resends[2], isNot(h.resends[0]));
    h.controller.dispose();
  });

  testWidgets('a replay after the poll budget is spent fetches nothing more',
      (tester) async {
    final h = EngineHarness();
    final pending = engineHttp(200, engineBody('pending', resendAt: null));
    h.controller.sendAnswered(pending);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(10));
    for (var i = 0; i < 5; i++) {
      h.controller.sendAnswered(pending);
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(10));
    // The line does not go back to "Sending your code" with no poll behind it.
    expect(h.controller.view.delivery, isNot(equals(null)));
    expect(h.controller.view.delivery!.name, 'unknown');
    h.controller.dispose();
  });

  testWidgets('a resent code gets its own poll budget', (tester) async {
    final h = EngineHarness();
    final pending = engineHttp(
        200, engineBody('pending', resendAt: '2026-11-17T09:59:00.000Z'));
    h.statusAnswers.addAll(List.filled(10, pending));
    h.controller.sendAnswered(pending);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(10));
    final resent = engineBody('pending', resendAt: null)
      ..['delivery'] = {'status': 'pending', 'sendCount': 2};
    h.resendAnswers.add(engineHttp(200, resent));
    await h.controller.resend();
    await tester.pump(const Duration(seconds: 3));
    expect(h.statuses, hasLength(11));
    h.controller.dispose();
  });

  testWidgets('no resend starts while another request of the step is in flight',
      (tester) async {
    final h = EngineHarness();
    h.controller.sendAnswered(engineHttp(
        200, engineBody('failed', resendAt: '2026-11-17T09:59:00.000Z')));
    h.inFlight = true;
    await h.controller.resend();
    expect(h.resends, isEmpty);
    expect(h.controller.state.pendingRequestId, isNull);
    h.controller.dispose();
  });

  testWidgets('two resend taps before the next frame post one resend',
      (tester) async {
    // The view still reads "ready" while attempt 1 is out, so only the
    // controller's own flag stops a second paid resend (M5-SEC-08, QA4-03).
    final h = EngineHarness();
    h.controller.sendAnswered(engineHttp(
        200, engineBody('failed', resendAt: '2026-11-17T09:59:00.000Z')));
    expect(h.controller.view.resend, ResendState.ready);
    h.resendAnswers.addAll([
      engineHttp(200, engineBody('accepted')),
      engineHttp(200, engineBody('accepted')),
    ]);
    final first = h.controller.resend();
    final second = h.controller.resend();
    await Future.wait([first, second]);
    expect(h.resends, hasLength(1));
    h.controller.dispose();
  });

  testWidgets('an answer reduced after dispose starts no poll and no ticker',
      (tester) async {
    final h = EngineHarness();
    h.controller.dispose();
    h.controller.sendAnswered(engineHttp(
        200, engineBody('pending', resendAt: '2026-11-17T10:00:20.000Z')));
    await tester.pump(const Duration(seconds: 30));
    expect(h.statuses, isEmpty);
    expect(h.applied, isEmpty);
  });
}
