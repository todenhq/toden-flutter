import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_state.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/screens/contact_engine_controller.dart';

import 'contact_engine_controller_harness.dart';

// ─── The engine controller: timers and the network ───────────────────────────
//
// The automatic retry of a resend that got no answer from Core reuses the
// SAME request id; the next tap reuses it too; a Core answer ends it. The
// status poll runs every 3 s, at most 10 times, and stops on a terminal
// status or when the controller is disposed. testWidgets for its fake timers.

void main() {
  testWidgets(
      'no answer from Core: one automatic retry with the same id, then the next tap reuses it',
      (tester) async {
    final h = EngineHarness();
    h.controller.sendAnswered(engineHttp(
        200, engineBody('failed', resendAt: '2026-11-17T09:59:00.000Z')));
    h.resendAnswers.addAll([
      null,
      null,
      engineHttp(200, engineBody('accepted', resendAt: null)),
      null
    ]);

    await h.controller.resend();
    expect(h.controller.view.resend, ResendState.busy);
    await tester.pump(const Duration(seconds: 1));
    expect(h.resends, hasLength(2));
    expect(h.resends[1], h.resends[0]);
    expect(h.controller.state.pendingRequestId, h.resends[0]);
    expect(h.controller.view.resendTap, ResendTap.resendSameId);

    await h.controller.resend();
    expect(h.resends[2], h.resends[0]);
    expect(h.controller.state.pendingRequestId, isNull);
    h.controller.dispose();
  });

  testWidgets(
      'a pending code is polled every 3 s, at most 10 times, then reads unknown',
      (tester) async {
    final h = EngineHarness();
    h.controller
        .sendAnswered(engineHttp(200, engineBody('pending', resendAt: null)));
    await tester.pump(const Duration(milliseconds: 2999));
    expect(h.statuses, isEmpty);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    expect(h.statuses, hasLength(10));
    expect(h.controller.view.delivery?.name, 'unknown');
    h.controller.dispose();
  });

  testWidgets('a terminal status stops the poll; dispose stops it too',
      (tester) async {
    final h = EngineHarness();
    h.statusAnswers
        .add(engineHttp(200, engineBody('accepted', resendAt: null)));
    h.controller
        .sendAnswered(engineHttp(200, engineBody('unknown', resendAt: null)));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 30));
    expect(h.statuses, hasLength(1));
    // Delivered: no line on the happy path (owner, 2026-12-10).
    expect(h.controller.view.delivery?.name, 'accepted');
    expect(h.controller.view.statusKey, isNull);
    // The code's expiry has a timer of its own (the expired line).
    h.controller.dispose();

    final other = EngineHarness();
    other.controller
        .sendAnswered(engineHttp(200, engineBody('pending', resendAt: null)));
    other.controller.dispose();
    await tester.pump(const Duration(seconds: 30));
    expect(other.statuses, isEmpty);
  });

  testWidgets('a status refusal stops polling quietly and writes no alert',
      (tester) async {
    final h = EngineHarness();
    h.statusAnswers.add(
        engineHttp(503, {'error': 'engine_unavailable', 'message': 'Busy.'}));
    h.controller
        .sendAnswered(engineHttp(200, engineBody('pending', resendAt: null)));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 30));
    expect(h.statuses, hasLength(1));
    expect(h.controller.state.error, isNull);
    expect(h.controller.view.delivery?.name, 'unknown');
    expect(h.applied.last, EngineCall.status);
    expect(engineGeneration(h.controller.state), 1);
    h.controller.dispose();
  });
}
