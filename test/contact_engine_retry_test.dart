import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';

import 'contact_engine_controller_harness.dart';

// ─── The engine controller: checks, the retry and the poll budget ────────────
//
// Round 3 of the M5 review, the driver half of the shared rules:
// - a 409 `send_in_progress` gets the status poll a fresh budget, even after
//   the code's 10 polls are spent (decision 2, rows R12c to R12f);
// - the resend's automatic retry waits behind a check, re-checking every
//   second, and is dropped after 15 s with its id kept (decision 3, R20c);
// - the poll skips while that retry is scheduled.

const _past = '2026-11-17T09:59:00.000Z';

/// A failed code with Resend ready, then a resend whose first try is lost
/// while a check is out.
Future<EngineHarness> _lostBehindCheck(WidgetTester tester) async {
  final h = EngineHarness();
  h.controller
      .sendAnswered(engineHttp(200, engineBody('failed', resendAt: _past)));
  h.resendAnswers.add(null);
  await h.controller.resend();
  h.inFlight = true;
  expect(h.resends, hasLength(1));
  return h;
}

void main() {
  testWidgets(
      'a 409 send_in_progress after a spent budget polls again, 10 more times',
      (tester) async {
    final h = EngineHarness();
    final pending = engineHttp(200, engineBody('pending', resendAt: _past));
    h.statusAnswers.addAll(List.filled(25, pending));
    h.controller.sendAnswered(pending);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(10));
    expect(h.controller.view.resend, ResendState.ready);

    h.resendAnswers.add(engineHttp(409, {'error': 'send_in_progress'}));
    await h.controller.resend();
    expect(h.controller.view.resend, ResendState.busy);
    expect(h.controller.view.delivery?.name, 'pending');
    await tester.pump(const Duration(milliseconds: 2999));
    expect(h.statuses, hasLength(10));
    expect(h.controller.view.resend, ResendState.busy);
    await tester.pump(const Duration(milliseconds: 1));
    expect(h.statuses, hasLength(11));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(20));
    expect(h.controller.view.delivery?.name, 'unknown');
    h.controller.dispose();
  });

  testWidgets('the poll skips while the automatic retry is scheduled',
      (tester) async {
    final h = EngineHarness(retryDelay: const Duration(seconds: 5));
    h.controller
        .sendAnswered(engineHttp(200, engineBody('pending', resendAt: _past)));
    h.resendAnswers.addAll([null, engineHttp(200, engineBody('accepted'))]);
    await h.controller.resend();
    expect(h.controller.state.retryPending, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(h.statuses, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    expect(h.resends, hasLength(2));
    h.controller.dispose();
  });

  testWidgets('the retry waits for a check that answers inside 15 s',
      (tester) async {
    final h = await _lostBehindCheck(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(h.resends, hasLength(1));
    expect(h.controller.view.resend, ResendState.busy);
    await tester.pump(const Duration(seconds: 13));
    expect(h.resends, hasLength(1));

    h.inFlight = false;
    h.resendAnswers.add(engineHttp(200, engineBody('accepted')));
    await tester.pump(const Duration(seconds: 1));
    expect(h.resends, hasLength(2));
    expect(h.resends[1], h.resends[0]);
    expect(h.controller.state.pendingRequestId, isNull);
    h.controller.dispose();
  });

  testWidgets(
      'a check still out after 15 s drops the retry; the id is kept for 60 s',
      (tester) async {
    final h = await _lostBehindCheck(tester);
    final applied = h.applied.length;
    h.clock += 15999;
    await tester.pump(const Duration(milliseconds: 15999));
    expect(h.controller.state.retryPending, isTrue);
    h.clock += 1;
    await tester.pump(const Duration(milliseconds: 1));
    expect(h.resends, hasLength(1));
    expect(h.controller.state.retryPending, isFalse);
    expect(h.controller.state.pendingRequestIdAt, h.clock);
    expect(h.controller.view.resendTap, ResendTap.resendSameId);
    // The check that held the retry owns the alert: nothing is written.
    expect(h.applied, hasLength(applied));

    // Nothing more goes out on its own, and a tap inside 60 s reuses the id.
    await tester.pump(const Duration(seconds: 30));
    expect(h.resends, hasLength(1));
    h.inFlight = false;
    h.clock += 59999;
    h.resendAnswers.add(engineHttp(200, engineBody('accepted')));
    await h.controller.resend();
    expect(h.resends, [h.resends[0], h.resends[0]]);
    h.controller.dispose();
  });
}
