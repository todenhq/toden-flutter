import 'package:flutter_test/flutter_test.dart';

import 'contact_engine_controller_harness.dart';
import 'contact_engine_harness.dart';

// One timer on the code screen (owner, 2026-12-10): the resend countdown
// only. The code's expiry still applies; when it passes, one line says so
// and Resend is open, with nothing else ticking.

const _expired = 'This code has expired. Send a new one.';

void main() {
  testWidgets('no expiry timer and no line while all is well', (tester) async {
    await pumpPhoneStep(tester, EngineAdapter(),
        EngineReply(200, sendBody(delivery: 'accepted')));
    expect(find.textContaining('expires in'), findsNothing);
    expect(find.text('Code sent'), findsNothing);
    expect(find.text(_expired), findsNothing);
  });

  testWidgets('an expired code says so and opens Resend', (tester) async {
    await pumpPhoneStep(
        tester,
        EngineAdapter(),
        EngineReply(200,
            {...sendBody(delivery: 'accepted'), 'expiresAt': inSeconds(-1)}));
    expect(find.text(_expired), findsOneWidget);
    expect(find.text('Resend code'), findsOneWidget);
  });

  testWidgets(
      'the controller updates once when the code expires, with nothing ticking',
      (tester) async {
    final h = EngineHarness();
    var updates = 0;
    h.controller
        .sendAnswered(engineHttp(200, engineBody('accepted', resendAt: null)));
    h.controller.addListener(() => updates++);
    expect(h.controller.view.expired, isFalse);
    h.clock = engineNow + 600000;
    await tester.pump(const Duration(seconds: 601));
    expect(updates, 1);
    expect(h.controller.view.expired, isTrue);
    expect(h.controller.view.statusKey, 'contact.delivery.expired');
    h.controller.dispose();
  });
}
