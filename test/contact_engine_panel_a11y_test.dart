import 'dart:ui' show SemanticsAction;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_answer.dart';
import 'package:toden_flutter/src/config/contact_engine_state.dart';
import 'package:toden_flutter/src/config/contact_engine_view.dart';
import 'package:toden_flutter/src/config/contact_verification.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/contact_code_panel.dart';
import 'package:toden_flutter/src/screens/contact_delivery_status.dart';
import 'package:toden_flutter/src/screens/contact_resend_control.dart';
import 'package:toden_flutter/src/screens/contact_code_extras.dart' show ContactCodePill;

// ─── The engine panel's parts on hand-built views ────────────────────────────
//
// The screen cannot cross a cooldown under the test clock, so the moments a
// tap or a tick changes the panel are pinned here: the resend control keeps
// one semantics node through every state (A5), the status line has one
// announcement path per platform (A3) and the line height of web and RN (A7),
// and the resend row keeps its height when the control empties (A8).

// The happy path has no line (owner, 2026-12-10): these use lines that still show.
const _mayArrive =
    'Your code may still arrive. Enter it when it does, or resend the code.';

EngineView _view({
  ResendState resend = ResendState.ready,
  PrimaryAction primary = PrimaryAction.verify,
  int? seconds,
  String? statusKey = 'contact.delivery.unknown',
  String? noteKey,
}) =>
    EngineView(
      mode: EngineMode.engine,
      challengeId: 'chal_1',
      channel: 'sms',
      delivery: statusKey == null ? null : DeliveryStatus.unknown,
      statusKey: statusKey,
      resend: resend,
      resendSeconds: seconds,
      resendNoteKey: noteKey,
      resendTap: ResendTap.none,
      errorKey: null,
      primary: primary,
      codeField: primary == PrimaryAction.verify
          ? CodeFieldState.enabled
          : CodeFieldState.disabled,
      expiresAt: null,
      codeLength: 6,
    );

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

Widget _control(EngineView view, {bool busy = false}) =>
    ContactResendControl(view: view, busy: busy, onResend: () {});

Widget _panel(EngineView view) => ContactCodePanel(
      codeLength: 6,
      style: OtpInputStyle.segmented,
      enabled: true,
      challengeId: 'chal_1',
      onChanged: (_) {},
      onCompleted: (_) {},
      engine: view,
    );

List<String> _announcements(WidgetTester tester) {
  final said = <String>[];
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility, (message) async {
    final data = (message as Map)['data'] as Map;
    if (message['type'] == 'announce') said.add(data['message'] as String);
    return null;
  });
  return said;
}

bool _isLive(WidgetTester tester, String words) => find
    .ancestor(
        of: find.text(words),
        matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true))
    .evaluate()
    .isNotEmpty;

void main() {
  testWidgets('a tap that turns Resend into a wait keeps its semantics node',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _control(_view()));
    final ready = tester.getSemantics(find.byType(ContactCodePill));
    expect(ready.label, 'Resend code');
    expect(ready.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    await _pump(tester, _control(_view(), busy: true));
    final busy = tester.getSemantics(find.byType(ContactCodePill));
    expect(busy.id, ready.id);
    expect(busy.label, 'Resend code, not available yet');
    expect(busy.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

    await _pump(
        tester, _control(_view(resend: ResendState.countdown, seconds: 25)));
    expect(tester.getSemantics(find.byType(ContactCodePill)).id, ready.id);

    // A refusal that hides resend leaves its note on the same node.
    await _pump(
        tester,
        _control(_view(
            resend: ResendState.hidden,
            noteKey: 'contact.delivery.resendLimit')));
    final note = tester.getSemantics(find.byType(ContactResendControl));
    expect(note.id, ready.id);
    expect(note.label, startsWith('No more codes can be sent.'));
    semantics.dispose();
  });

  testWidgets('the resend row keeps its height when the control empties',
      (tester) async {
    await _pump(
        tester,
        _panel(_view(
            resend: ResendState.countdown,
            seconds: 3,
            primary: PrimaryAction.resendNew)));
    final waiting = tester.getSize(find.byType(ContactCodePanel)).height;
    await _pump(tester, _panel(_view(primary: PrimaryAction.resendNew)));
    expect(
        find.descendant(
            of: find.byType(ContactResendControl),
            matching: find.byType(ContactCodePill)),
        findsNothing);
    expect(tester.getSize(find.byType(ContactCodePanel)).height, waiting);
  });

  testWidgets('the status line is 14 px words on a 20 px line', (tester) async {
    await _pump(tester, ContactDeliveryStatus(view: _view(statusKey: null)));
    expect(tester.getSize(find.byType(ContactDeliveryStatus)).height, 20);
    await _pump(tester, ContactDeliveryStatus(view: _view()));
    expect(tester.widget<Text>(find.text(_mayArrive)).style?.fontSize, 14);
  });

  testWidgets('Android: the live region speaks, nothing is announced',
      (tester) async {
    final said = _announcements(tester);
    await _pump(tester, ContactDeliveryStatus(view: _view()));
    await tester.pump();
    expect(_isLive(tester, _mayArrive), isTrue);
    expect(said, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('iOS: announced on mount and on each change, no live region',
      (tester) async {
    final said = _announcements(tester);
    final first = _view();
    await _pump(tester, ContactDeliveryStatus(view: first));
    await tester.pump();
    expect(_isLive(tester, _mayArrive), isFalse);
    expect(said, [_mayArrive]);

    await _pump(tester, ContactDeliveryStatus(view: first));
    await _pump(
        tester,
        ContactDeliveryStatus(
            view: _view(statusKey: 'contact.delivery.expired')));
    await tester.pump();
    expect(said, [_mayArrive, 'This code has expired. Send a new one.']);
    expect(defaultTargetPlatform, TargetPlatform.iOS);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
