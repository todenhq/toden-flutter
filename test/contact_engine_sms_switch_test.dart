import 'package:flutter_test/flutter_test.dart';

import 'contact_engine_controller_harness.dart';

// E2E K-WEB-SMS-SWITCH: Core's automatic SMS fallback of a WhatsApp code it
// answered `accepted` (handed to WhatsApp, not delivered). The step keeps
// asking, with backoff and a minute in all, until a status read names SMS,
// then says so and drops "Text me instead".

Map<String, dynamic> _body(String channel, int sendCount) => {
      ...engineBody('accepted', resendAt: null),
      'deliveryChannel': channel,
      'delivery': {
        'status': 'accepted',
        'sendCount': sendCount,
        'resendAvailableAt': '2026-11-17T10:00:30.000Z',
      },
    };

Future<void> _wait(WidgetTester tester, EngineHarness h, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    h.clock += 1000;
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets(
      'seen about 20 s after the send: the SMS line, no "Text me instead"',
      (tester) async {
    final h = EngineHarness();
    h.statusAnswers.addAll([
      for (var i = 0; i < 5; i++) engineHttp(200, _body('whatsapp', 1)),
      engineHttp(200, _body('sms', 2)),
    ]);
    h.controller.sendAnswered(engineHttp(200, _body('whatsapp', 1)));
    // Polls at 3, 6, 9, 12, 18 s read WhatsApp; the one at 24 s reads SMS.
    await _wait(tester, h, 20);
    expect(h.controller.view.smsFallback, isFalse);
    expect(h.controller.view.textInsteadOpen, isTrue);
    await _wait(tester, h, 5);
    expect(h.controller.view.smsFallback, isTrue);
    expect(h.controller.view.statusKey, 'contact.delivery.smsFallbackSent');
    expect(h.controller.view.textInsteadOpen, isFalse);
    final calls = h.statuses.length;
    await _wait(tester, h, 60);
    expect(h.statuses, hasLength(calls));
    h.controller.dispose();
  });

  testWidgets('asks for at most about a minute, then stops quietly',
      (tester) async {
    final h = EngineHarness();
    h.statusAnswers.addAll(
        [for (var i = 0; i < 20; i++) engineHttp(200, _body('whatsapp', 1))]);
    h.controller.sendAnswered(engineHttp(200, _body('whatsapp', 1)));
    await _wait(tester, h, 12);
    expect(h.statuses, hasLength(4));
    await _wait(tester, h, 120);
    expect(h.statuses, hasLength(10));
    expect(h.controller.view.statusKey, isNull);
    h.controller.dispose();
  });
}
