import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contact_engine_harness.dart';

// ─── The phone step's error card in engine mode (M5R2-10) ────────────────────
//
// One announcement path per platform, as for the status line: on iOS the
// error is announced through the explicit path and has no live region; on
// Android it has ONE live region. An error and a status that change in the
// same frame go out as one iOS announcement, the error first, so neither
// cuts the other off. Legacy mode keeps 4.5.0's card.

const _sendFailed = 'We could not send the code. Please try again.';
const _failedLine = 'We could not send the code. Resend the code to try again.';

/// A resend 502 `send_failed` whose delivery is `failed`: the alert and the
/// status line change in the same frame (row R13).
Future<void> _resendFails(WidgetTester tester) async {
  final adapter = EngineAdapter();
  await pumpPhoneStep(
      tester, adapter, EngineReply(200, sendBody(delivery: 'accepted')));
  await tester.pump();
  adapter.queue(
      '/contact/resend',
      const EngineReply(502, {
        'error': 'send_failed',
        'challengeId': 'chal_1',
        'delivery': {'status': 'failed', 'sendCount': 2},
      }));
  await tester.tap(find.text('Resend code'));
  await settle(tester);
}

int _liveRegionsAbove(WidgetTester tester, String words) => find
    .ancestor(
        of: find.text(words),
        matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true))
    .evaluate()
    .length;

void main() {
  testWidgets('iOS: the error and the status go out as one announcement',
      (tester) async {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
        SystemChannels.accessibility, (message) async {
      if ((message as Map)['type'] == 'announce') {
        said.add((message['data'] as Map)['message'] as String);
      }
      return null;
    });
    await _resendFails(tester);
    expect(find.text(_sendFailed), findsOneWidget);
    expect(_liveRegionsAbove(tester, _sendFailed), 0);
    // The happy path has no line, so only the failure is announced.
    expect(said, ['$_sendFailed $_failedLine']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android: the error card has one live region', (tester) async {
    await _resendFails(tester);
    expect(_liveRegionsAbove(tester, _sendFailed), 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
