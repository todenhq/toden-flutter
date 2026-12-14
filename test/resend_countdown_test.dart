import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/config/resend_countdown.dart';

import 'contact_engine_fixtures.dart';

// ─── Resend countdown ────────────────────────────────────────────────────────
//
// The `countdown` and `retryAfter` vectors: the server's Date offset, the 30 s
// cap from receipt (a device behind or ahead stays honest), rounding, and the
// Retry-After parse. Then the 429 reset and the 429 wait through the reducer.

void main() {
  test('the cap is the shared constant', () {
    expect(kResendCooldownCapMs, vectorConstants['resendCooldownCapMs']);
    expect(
        kDefaultRetryAfterSeconds, vectorConstants['defaultRetryAfterSeconds']);
  });

  group('countdown', () {
    for (final row in vectorList('countdown')) {
      test(row['name'], () {
        final receivedAt = ms(row['receivedAt'] as String);
        final offset = offsetMsOf(row['date'] as String?, receivedAt) ?? 0;
        expect(offset, row['offsetMs']);
        final at = row['resendAvailableAt'] as String?;
        if (at == null) {
          expect(row['seconds'], isNull);
          return;
        }
        final remaining = remainingMs(at, ms(row['now'] as String), offset,
            receivedAt + kResendCooldownCapMs);
        final seconds = countdownSeconds(remaining);
        expect(seconds, row['seconds']);
        expect(countdownLabel(seconds), row['label']);
      });
    }
  });

  group('retryAfter', () {
    for (final row in vectorList('retryAfter')) {
      test('${row['raw']}', () {
        expect(retryAfterSeconds(row['raw'] as String?), row['seconds']);
      });
    }
  });

  test('a minute or more reads m:ss', () {
    expect(countdownLabel(75), '1:15');
    expect(countdownLabel(0), isNull);
  });

  test(
      'the countdown ticks down from the local clock and never decrements a counter',
      () {
    final state =
        runRow(vectorRow('S2_send_200_pending_server_ahead')).step.state;
    final start = ms('2026-11-17T10:00:00.000Z');
    expect(engineView(state, nowMs: start).resendSeconds, 30);
    expect(engineView(state, nowMs: start + 12000).resendSeconds, 18);
    expect(engineView(state, nowMs: start + 30000).resend, ResendState.ready);
  });

  test('a 429 resend_too_soon resets the countdown to its time (skew applied)',
      () {
    final run = runRow(vectorRow('R8_resend_429_too_soon_resets_countdown'));
    final view = engineView(run.step.state, nowMs: run.nowMs);
    expect(view.resend, ResendState.countdown);
    expect(view.resendSeconds, 20);
  });

  test('a 429 whose time is already past still waits 5 s locally', () {
    final run =
        runRow(vectorRow('R8b_device_ahead_no_date_429_too_soon_waits'));
    final state = run.step.state;
    expect(engineView(state, nowMs: run.nowMs).resend, ResendState.retryWait);
    expect(engineView(state, nowMs: run.nowMs + 4999).resend,
        ResendState.retryWait);
    expect(
        engineView(state, nowMs: run.nowMs + 5000).resend, ResendState.ready);
  });

  test('resendAvailableAt null shows no resend control and no countdown', () {
    final run = runRow(vectorRow('S7_send_200_resend_null'));
    final view = engineView(run.step.state, nowMs: run.nowMs);
    expect(view.resend, ResendState.hidden);
    expect(view.resendSeconds, isNull);
    expect(view.resendTap, ResendTap.none);
  });
}
