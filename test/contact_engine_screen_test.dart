import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/screens/contact_delivery_status.dart';

import 'contact_engine_harness.dart';

// ─── The phone step with Core's phone code engine ────────────────────────────
//
// Flag-OFF Core (no `delivery` in any answer) is 4.5.0 exactly: the same
// requests and no engine UI. Flag-ON answers bring the status line, the
// server's cooldown and `/contact/resend`, with the fallbacks the design
// names. Pinned through the real API service over a fake HTTP adapter.

const _invalid =
    EngineReply(400, {'error': 'invalid_code', 'attemptsRemaining': 2});
const _usedUp =
    EngineReply(400, {'error': 'invalid_code', 'attemptsRemaining': 0});

Future<void> _type(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField), code);
  await settle(tester);
}

void main() {
  testWidgets('flag-off parity: 4.5.0 requests, no engine UI', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(tester, adapter, EngineReply(200, sendBody()));
    expect(find.byType(ContactDeliveryStatus), findsNothing);
    expect(find.textContaining('Resend code in'), findsNothing);

    adapter.queue(
        '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
    await tester.tap(find.text('Resend code'));
    await settle(tester);
    adapter
      ..queue('/contact/check', _invalid)
      ..queue('/contact/check',
          const EngineReply(200, {'verified': true, 'token': 'tok_1'}));
    await _type(tester, '111111');
    await _type(tester, '222222');

    expect(adapter.paths,
        ['/contact/send', '/contact/send', '/contact/check', '/contact/check']);
    final sends = adapter.bodiesOf('/contact/send');
    expect(sends[0], sends[1]);
    expect(sends[0], {
      'channel': 'phone',
      'destination': '+2348031234567',
      'via': 'sms',
      'codeLength': 6,
      'maxAttempts': 3,
    });
  });

  testWidgets(
      'resend 404 feature_unavailable falls back to /contact/send in the same tap',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    // The happy path has no line (owner, 2026-12-10).
    expect(find.text('Code sent'), findsNothing);
    adapter
      ..queue('/contact/resend',
          const EngineReply(404, {'error': 'feature_unavailable'}))
      ..queue(
          '/contact/send', EngineReply(200, sendBody(challengeId: 'chal_2')));
    await tester.tap(find.text('Resend code'));
    await settle(tester);

    expect(
        adapter.paths, ['/contact/send', '/contact/resend', '/contact/send']);
    final sends = adapter.bodiesOf('/contact/send');
    expect(sends[0], sends[1]);
    final resend = adapter.bodiesOf('/contact/resend').single as Map;
    expect(resend['challengeId'], 'chal_1');
    expect(
        resend['clientRequestId'], matches(RegExp(r'^[A-Za-z0-9_-]{8,64}$')));
    // The fallback's legacy answer puts the step back on 4.5.0's panel.
    expect(find.byType(ContactDeliveryStatus), findsNothing);
  });

  testWidgets(
      '503 keeps the typed code and the challenge, and shows the server message',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'failed')));
    await tester.enterText(find.byType(TextField), '123');
    await tester.pump();
    adapter.queue(
        '/contact/resend',
        const EngineReply(503, {
          'error': 'engine_unavailable',
          'message': 'Phone codes are taking a short break.',
        }));
    await tester.tap(find.text('Resend code'));
    await settle(tester);

    expect(find.text('Phone codes are taking a short break.'), findsOneWidget);
    expect(codeField(tester).controller?.text, '123');
    expect(adapter.paths, ['/contact/send', '/contact/resend']);
    expect(
        find.text('We could not send the code. Resend the code to try again.'),
        findsOneWidget);
  });

  testWidgets(
      'resendAvailableAt null renders no resend control and no countdown',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(tester, adapter,
        EngineReply(200, sendBody(delivery: 'accepted', resendAt: null)));
    expect(find.text('Resend code'), findsNothing);
    expect(find.textContaining('Resend code in'), findsNothing);
    // One timer at most: no expiry countdown either (owner, 2026-12-10).
    expect(find.textContaining('expires in'), findsNothing);
  });

  testWidgets('the status line is a live region', (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'unknown')));
    final live = find.ancestor(
      of: find.text('Your code may still arrive. Enter it when it does, or resend the code.'),
      matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true),
    );
    expect(live, findsOneWidget);
  });

  testWidgets(
      'the waiting control keeps one static accessible name while it ticks',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester,
        adapter,
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))));
    expect(find.textContaining('Resend code in 0:'), findsOneWidget);
    final waiting = find.bySemanticsLabel('Resend code, not available yet');
    expect(waiting, findsOneWidget);
    final before = tester.getSemantics(waiting).label;
    await tester.pump(const Duration(seconds: 1));
    expect(
        tester
            .getSemantics(
                find.bySemanticsLabel('Resend code, not available yet'))
            .label,
        before);
    expect(find.bySemanticsLabel(RegExp(r'0:\d\d')), findsNothing);
    semantics.dispose();
  });

  testWidgets('a used-up engine code with resend ready posts /contact/resend',
      (tester) async {
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
    adapter.queue('/contact/check', _usedUp);
    await _type(tester, '111111');
    expect(codeField(tester).enabled, isFalse);
    // The primary is the resend; the separate control renders nothing.
    expect(find.text('Send a new code'), findsOneWidget);
    expect(find.text('Resend code'), findsNothing);

    adapter.queue(
        '/contact/resend',
        EngineReply(
            200, sendBody(delivery: 'accepted', resendAt: inSeconds(30))));
    await tester.tap(find.text('Send a new code'));
    await settle(tester);
    expect(
        adapter.paths, ['/contact/send', '/contact/check', '/contact/resend']);
    expect(codeField(tester).enabled, isTrue);
    expect(find.text('Verify code'), findsOneWidget);
  });
}
