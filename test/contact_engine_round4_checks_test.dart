import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;
import 'package:toden_flutter/src/screens/contact_code_extras.dart' show ContactCodePill;

import 'contact_engine_harness.dart';

// ─── The phone step: checks and the code they checked, round 4 ───────────────
//
// On the real screen over the fake HTTP adapter:
// - a used-up answer about an OLDER code (a resend landed while the check was
//   out) does not lock the resent code: the field stays open and empty, and
//   the alert says the code is no longer valid (decision 1, QA3-01, SEC-13);
//   one about the current code still locks (U13);
// - a send the engine asked for, queued behind a check, waits at most 15 s
//   and is then dropped; the screen keeps the ready state for a tap
//   (decision 3, SEC-14).

const _usedUpCopy = 'Too many incorrect attempts. Request a new code.';
const _noLongerValid = 'This code is no longer valid. Request a new one.';

EngineReply _wrong(int attemptsRemaining, {Duration delay = Duration.zero}) =>
    EngineReply(
        400, {'error': 'invalid_code', 'attemptsRemaining': attemptsRemaining},
        delay: delay);

UiButton _primary(WidgetTester tester) =>
    tester.widget<UiButton>(find.byKey(kContactPrimaryKey));

/// A failed code with Resend ready; Resend tapped, its answer [resend]; then
/// a full code typed while it is out, checked with [check].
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
  for (final (name, usedUp) in [
    ('no attempts left', _wrong(0, delay: const Duration(seconds: 5))),
    (
      'too many attempts',
      const EngineReply(429, {'error': 'too_many_attempts'},
          delay: Duration(seconds: 5))
    ),
  ]) {
    testWidgets('$name for the code before a resend keeps the new code open',
        (tester) async {
      final adapter = await _resendThenType(
          tester,
          EngineReply(200, sendBody(delivery: 'pending'),
              delay: const Duration(seconds: 2)),
          usedUp);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(adapter.paths,
          ['/contact/send', '/contact/resend', '/contact/check']);
      expect(find.text(_noLongerValid), findsOneWidget);
      expect(find.text(_usedUpCopy), findsNothing);
      expect(codeField(tester).enabled, isNot(false));
      expect(_primary(tester).label, 'Verify code');
    });
  }

  testWidgets('used up for the current code still locks it', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/check', _wrong(0));
    await tester.enterText(find.byType(TextField), '123456');
    await settle(tester);
    expect(find.text(_usedUpCopy), findsOneWidget);
    expect(codeField(tester).enabled, isFalse);
    expect(_primary(tester).label, 'Send a new code');
  });

  testWidgets('a stale used-up answer leaves no lock for a legacy fallback',
      (tester) async {
    // The step's own used-up flag drives the legacy panel: after a stale
    // answer it must stay clear, so a later fallback to 4.5.0 is not locked.
    final adapter = await _resendThenType(
        tester,
        EngineReply(200, sendBody(delivery: 'pending'),
            delay: const Duration(seconds: 2)),
        _wrong(0, delay: const Duration(seconds: 5)));
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    adapter
      ..queue('/contact/resend',
          const EngineReply(404, {'error': 'feature_unavailable'}))
      ..queue('/contact/send',
          const EngineReply(429, {'error': 'send_rate_limited'}));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    expect(adapter.paths.last, '/contact/send');
    expect(codeField(tester).enabled, isNot(false));
    expect(_primary(tester).label, 'Verify code');
  });

  for (final (name, status, legacy) in const [
    ('feature_unavailable', 404, true),
    ('challenge_expired', 410, false),
  ]) {
    testWidgets(
        'resend $name behind a check over 15 s sends nothing, and '
        'the ready control sends on a tap', (tester) async {
      final adapter = await _resendThenType(
          tester,
          EngineReply(status, {'error': name},
              delay: const Duration(seconds: 2)),
          _wrong(2, delay: const Duration(seconds: 20)));
      adapter.queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
      await tester.pump(const Duration(seconds: 21));
      await settle(tester);
      expect(adapter.paths,
          ['/contact/send', '/contact/resend', '/contact/check']);
      if (legacy) {
        final link = find.widgetWithText(ContactCodePill, 'Resend code');
        expect(tester.widget<ContactCodePill>(link).onTap, isNotNull);
        await tester.tap(link);
      } else {
        expect(_primary(tester).label, 'Send a new code');
        expect(_primary(tester).onPressed, isNotNull);
        await tester.tap(find.byKey(kContactPrimaryKey));
      }
      await settle(tester);
      expect(adapter.paths.last, '/contact/send');
      expect(adapter.paths, hasLength(4));
    });

    testWidgets('resend $name behind a check of 13 s still sends once',
        (tester) async {
      final adapter = await _resendThenType(
          tester,
          EngineReply(status, {'error': name},
              delay: const Duration(seconds: 2)),
          _wrong(2, delay: const Duration(seconds: 15)));
      adapter.queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
      await tester.pump(const Duration(seconds: 16));
      await settle(tester);
      expect(adapter.paths, [
        '/contact/send',
        '/contact/resend',
        '/contact/check',
        '/contact/send',
      ]);
    });
  }
}
