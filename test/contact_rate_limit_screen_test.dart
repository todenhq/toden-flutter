import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/widgets/ui_button.dart';
import 'package:toden_flutter/src/screens/contact_verification_actions.dart' show kContactPrimaryKey;

import 'contact_engine_harness.dart';

// A send limit on the phone step, on the real screen: the alert says why, a
// known wait holds Send and counts down in its words, and a screen reader
// hears the words once, as first shown (owner request, 2026-12-10;
// config/contact_rate_limit.dart). The countdown itself is pinned by the
// shared vectors (rows RL1 to RL11).

const _wait =
    'A code was just sent to this number. You can ask for a new one in 2 minutes.';

UiButton _send(WidgetTester tester) => tester.widget<UiButton>(
    find.ancestor(of: find.text('Send code'), matching: find.byKey(kContactPrimaryKey)));

void main() {
  testWidgets('a known wait counts down and holds Send', (tester) async {
    final semantics = tester.ensureSemantics();
    final adapter = EngineAdapter();
    await pumpPhoneStep(
        tester,
        adapter,
        const EngineReply(429, {
          'error': 'send_rate_limited',
          'reason': 'destination_limit',
          'retryAfterSeconds': 120,
        }));
    expect(find.text(_wait), findsOneWidget);
    expect(_send(tester).onPressed, isNull);
    expect(find.bySemanticsLabel(_wait), findsOneWidget);
    await tester.tap(find.text('Send code'));
    await settle(tester);
    expect(adapter.paths, ['/contact/send']);
    semantics.dispose();
  });

  for (final (reason, words) in [
    (
      'destination_limit',
      'This number has had several codes recently. Please wait a few minutes and try again.'
    ),
    (
      'org_limit',
      "We can't send a code right now. Please try again in a few minutes."
    ),
    (
      null,
      "We can't send a code right now. Please wait a moment and try again."
    ),
  ]) {
    testWidgets('$reason without a wait says why and leaves Send on',
        (tester) async {
      await pumpPhoneStep(
          tester,
          EngineAdapter(),
          EngineReply(429, {
            'error': 'send_rate_limited',
            if (reason != null) 'reason': reason,
          }));
      expect(find.text(words), findsOneWidget);
      expect(_send(tester).onPressed, isNotNull);
    });
  }
}
