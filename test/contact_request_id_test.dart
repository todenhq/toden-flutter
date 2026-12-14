import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_state.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/config/contact_request_id.dart';

import 'contact_engine_fixtures.dart';

// ─── Resend request ids ──────────────────────────────────────────────────────
//
// One id per tap, reused only when Core did not answer (no HTTP answer, or a
// gateway's 5xx page), so a resend that reached Core is replayed rather than
// sent twice. Any answer from Core ends the id.

void main() {
  final vectors = engineVectors['requestId'] as Map<String, dynamic>;

  test('the pattern is the shared one', () {
    expect(kClientRequestIdPattern.pattern, vectors['pattern']);
    for (final id in (vectors['valid'] as List).cast<String>()) {
      expect(isClientRequestId(id), isTrue, reason: id);
    }
    for (final id in (vectors['invalid'] as List).cast<String>()) {
      expect(isClientRequestId(id), isFalse, reason: id);
    }
  });

  test('1000 fresh ids all match and are distinct', () {
    final ids = List.generate(1000, (_) => newClientRequestId());
    expect(ids.every(isClientRequestId), isTrue);
    expect(ids.toSet(), hasLength(1000));
    expect(ids.first, hasLength(36));
  });

  test('a minted value that fails the pattern is replaced', () {
    expect(isClientRequestId(newClientRequestId(() => 'bad id')), isTrue);
  });

  test('no answer twice keeps the id for the next tap; a Core answer clears it',
      () {
    final id = vectorConstants['resendRequestId'] as String;
    final first = runRow(
        vectorRow('R20_resend_transport_failure_first_try_retries_same_id'));
    expect(first.step.effect, EngineEffect.retrySameRequest);
    expect(first.step.state.pendingRequestId, id);

    final second = runRow(vectorRow(
        'R21_resend_transport_failure_second_try_keeps_id_for_next_tap'));
    expect(second.step.state.pendingRequestId, id);
    expect(engineView(second.step.state, nowMs: second.nowMs).resendTap,
        ResendTap.resendSameId);

    // The next tap reuses the id, and Core's answer ends it.
    final tapped = engineStep(
        second.step.state, ResendStarted(second.step.state.pendingRequestId!));
    expect(tapped.state.pendingRequestId, id);
    final answered = engineStep(
      tapped.state,
      ResendAnswered(answerOf(
        vectorRow('R1_resend_200_pending_server_ahead')['response']
            as Map<String, dynamic>,
        second.nowMs,
      )),
    );
    expect(answered.requestId, RequestIdCommand.clear);
    expect(answered.state.pendingRequestId, isNull);
  });

  test('a 503 from Core ends the id: the next tap mints a new one', () {
    final run =
        runRow(vectorRow('R16_resend_503_engine_unavailable_keeps_challenge'));
    expect(run.step.state.pendingRequestId, isNull);
    expect(run.step.requestId, RequestIdCommand.clear);
  });

  test('a status answer during the automatic retry keeps the id in flight', () {
    final id = vectorConstants['resendRequestId'] as String;
    final waiting = runRow(
            vectorRow('R20_resend_transport_failure_first_try_retries_same_id'))
        .step
        .state;
    final status = vectorRow(
        'P13_status_200_after_a_lost_resend_drops_the_kept_id')['response'];
    final step = engineStep(
        waiting,
        StatusAnswered(answerOf(status as Map<String, dynamic>, 0),
            generation: engineGeneration(waiting)));
    expect(step.state.pendingRequestId, id);
    expect(step.requestId, RequestIdCommand.none);
  });
}
