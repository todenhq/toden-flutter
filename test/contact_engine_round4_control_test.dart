import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/screens/contact_resend_control.dart';

import 'contact_engine_fixtures.dart';

// ─── The resend control, round 4 ─────────────────────────────────────────────
//
// The control on its own, fed views from the shared rows at chosen times:
// - label in name (A11Y-02): one label leads the visible countdown and the
//   static waiting name, an org's own wording included, and the ticking time
//   never enters the name;
// - the ready text names the control on screen (A11Y-01, U1 to U2);
// - the limit and paused notes are announced once (A11Y-03, R10, R11, R14b).

/// The view of [row] [afterMs] after its own `now`.
EngineView _viewOf(String row, {int afterMs = 0}) {
  final run = runRow(vectorRow(row));
  return engineView(run.step.state, nowMs: run.nowMs + afterMs);
}

/// Every announcement sent on the accessibility channel.
List<String> _announced(WidgetTester tester) {
  final said = <String>[];
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility, (message) async {
    if ((message as Map)['type'] == 'announce') {
      said.add((message['data'] as Map)['message'] as String);
    }
    return null;
  });
  return said;
}

Future<void> _pump(WidgetTester tester, EngineView view,
    {Map<String, String>? texts}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationConfigProvider.overrideWithValue(VerificationConfig(
        apiKey: 'pk_test_x',
        texts: texts == null ? null : {'en': texts},
      )),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: ContactResendControl(view: view, busy: false, onResend: () {}),
      ),
    ),
  ));
  await tester.pump();
}

String? _name(WidgetTester tester) => tester
    .getSemantics(find.byType(ContactResendControl))
    .getSemanticsData()
    .label;

void main() {
  const r1 = 'R1_resend_200_pending_server_ahead';

  testWidgets('the countdown and its name share the default label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _viewOf(r1, afterMs: 5000));
    expect(find.text('Resend code in 0:25'), findsOneWidget);
    expect(_name(tester), 'Resend code, not available yet');
    expect(find.textContaining('{label}'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a renamed Resend leads the countdown and its name',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _viewOf(r1, afterMs: 5000),
        texts: const {'contact.code.resend': 'Send again'});
    expect(find.text('Send again in 0:25'), findsOneWidget);
    expect(_name(tester), 'Send again, not available yet');
    semantics.dispose();
  });

  testWidgets('the waiting name holds across two ticks', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _viewOf(r1, afterMs: 5000));
    final first = _name(tester);
    await _pump(tester, _viewOf(r1, afterMs: 6000));
    expect(find.text('Resend code in 0:24'), findsOneWidget);
    expect(_name(tester), first);
    semantics.dispose();
  });

  testWidgets(
      'under "Send a new code" the wait ends with its own words (U1 '
      'to U2)', (tester) async {
    final said = _announced(tester);
    await _pump(tester, _viewOf('U1_used_up_waits_for_resend'));
    await _pump(tester, _viewOf('U2_used_up_resend_ready_is_the_primary'));
    expect(said, ['You can send a new code now.']);
  });

  testWidgets('under Verify the wait ends with "You can resend the code now."',
      (tester) async {
    final said = _announced(tester);
    await _pump(tester, _viewOf(r1, afterMs: 5000));
    await _pump(tester, _viewOf(r1, afterMs: 31000));
    expect(said, ['You can resend the code now.']);
  });

  for (final (row, words) in const [
    (
      'R10_resend_429_limit_reached',
      'No more codes can be sent. Enter the last code you received.'
    ),
    (
      'R11_resend_429_paused',
      'Codes cannot be resent right now. Enter the last code you received.'
    ),
    (
      'R14b_resend_429_budget_exhausted_hides_resend',
      'Codes cannot be resent right now. Enter the last code you received.'
    ),
  ]) {
    testWidgets('$row: the note is announced once', (tester) async {
      final said = _announced(tester);
      await _pump(tester, _viewOf('S4_send_200_accepted', afterMs: 31000));
      await _pump(tester, _viewOf(row));
      await _pump(tester, _viewOf(row, afterMs: 1000));
      expect(said, [words]);
      // Not an alert: no live region above the note.
      expect(
          find.ancestor(
              of: find.text(words),
              matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.liveRegion == true)),
          findsNothing);
    });
  }
}
