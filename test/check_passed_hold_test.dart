import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/check_passed_hold.dart';
import 'package:toden_flutter/src/screens/document_handover.dart';
import 'package:toden_flutter/src/screens/selfie_checking.dart';
import 'package:toden_flutter/src/widgets/captured_tick.dart';
import 'package:toden_flutter/src/widgets/ui_pulse_loader.dart';

// ─── A passed check shows its tick before the flow moves on ─────────────────
//
// "Checking your {document}" and "Checking your selfie" used to cut to the next
// step the moment the check said yes. A pass now turns the loader into the
// tick a taken selfie shows, holds it, then moves on; a failed check keeps the
// review. Mirrors the web and React Native check-passed-hold tests.

Widget _host(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: Center(child: child)),
      ),
    );

/// The title's fade-in runs on a timer; let it finish before the test ends.
Future<void> _settleEntrance(WidgetTester tester) => tester.pump(const Duration(milliseconds: 500));

/// The passed check's badge, as it stands this frame.
CapturedTickBadge _badge(WidgetTester tester) => tester.widget<CapturedTickBadge>(
      find.descendant(of: find.byKey(const Key('check-passed')), matching: find.byType(CapturedTickBadge)),
    );

/// The badge's scale this frame, across (1 when it only fades).
double _scale(WidgetTester tester) => tester
    .widget<Transform>(find.descendant(
      of: find.byKey(const Key('check-passed')),
      matching: find.byType(Transform),
    ))
    .transform
    .storage[0];

void main() {
  group('the passed check hold', () {
    test('holds the tick long enough for the person to take in the pass', () {
      expect(kCheckPassedHold, const Duration(milliseconds: 1600));
    });

    test('shows the tick, and moves on only once the hold is over', () {
      fakeAsync((async) {
        final hold = CheckPassedHold();
        var moved = 0;
        hold.start(() => moved++);
        expect(hold.passed, isTrue);
        async.elapse(kCheckPassedHold - const Duration(milliseconds: 1));
        expect(moved, 0);
        async.elapse(const Duration(milliseconds: 1));
        expect(moved, 1);
        expect(hold.passed, isFalse);
        expect(hold.over, isTrue);
      });
    });

    test('starts once however often a screen asks while it runs', () {
      fakeAsync((async) {
        final hold = CheckPassedHold();
        var moved = 0;
        hold.start(() => moved++);
        hold.start(() => moved++);
        async.elapse(kCheckPassedHold * 2);
        expect(moved, 1);
      });
    });

    test('does not move on when the step goes away in the middle of the hold', () {
      fakeAsync((async) {
        final hold = CheckPassedHold();
        var moved = 0;
        hold.start(() => moved++);
        hold.cancel();
        async.elapse(kCheckPassedHold * 2);
        expect(moved, 0);
      });
    });

    test('starts over after a retake', () {
      fakeAsync((async) {
        final hold = CheckPassedHold();
        hold.start(() {});
        async.elapse(kCheckPassedHold);
        hold.reset();
        expect(hold.over, isFalse);
        expect(hold.passed, isFalse);
      });
    });
  });

  group('the tick', () {
    testWidgets('the waiting screen shows the loader while the check runs', (tester) async {
      await tester.pumpWidget(_host(const SelfieChecking()));
      expect(find.byType(UiPulseLoader), findsOneWidget);
      expect(find.byKey(const Key('check-passed')), findsNothing);
      await _settleEntrance(tester);
    });

    testWidgets('turns the loader into the captured tick, which pops in, when the check passes', (tester) async {
      await tester.pumpWidget(_host(const DocumentHandover(documentName: 'Passport', passed: true)));
      expect(find.text('Your passport looks good'), findsOneWidget);
      expect(find.byType(UiPulseLoader), findsNothing);
      expect(find.byKey(const Key('check-passed')), findsOneWidget);
      // The same 72pt success circle a taken selfie shows.
      final circle = tester.getSize(find.byKey(const Key('captured-tick-circle')));
      expect(circle, const Size(72, 72));
      await tester.pump(const Duration(milliseconds: 40));
      expect(_badge(tester).shown, inExclusiveRange(0, 1));
      expect(_scale(tester), inExclusiveRange(0.6, 1));
      await tester.pumpAndSettle();
      expect(_badge(tester).shown, closeTo(1, 0.001));
      expect(_scale(tester), closeTo(1, 0.001));
    });

    testWidgets("sits in the loader's box, so swapping one for the other moves nothing", (tester) async {
      await tester.pumpWidget(_host(const SelfieChecking()));
      final loader = tester.getRect(find.byType(UiPulseLoader));
      await _settleEntrance(tester);
      await tester.pumpWidget(_host(const SelfieChecking(passed: true)));
      await tester.pumpAndSettle();
      final box = tester
          .getRect(find.ancestor(of: find.byKey(const Key('check-passed')), matching: find.byType(SizedBox)).first);
      expect(box, loader);
      expect(tester.getCenter(find.byKey(const Key('captured-tick-circle'))), loader.center);
    });

    testWidgets('fades in without the pop under reduced motion', (tester) async {
      await tester.pumpWidget(_host(const SelfieChecking(passed: true), still: true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_badge(tester).still, isTrue);
      expect(_badge(tester).shown, inExclusiveRange(0, 1));
      expect(_scale(tester), 1);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_badge(tester).shown, 1);
      await _settleEntrance(tester);
    });

    testWidgets('announces the pass with the existing "Done"', (tester) async {
      final said = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          said.add(message);
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
      await tester.pumpWidget(_host(const SelfieChecking(passed: true)));
      await tester.pump();
      expect(said.toString(), contains('Done'));
      expect(find.bySemanticsLabel('Done'), findsOneWidget);
      await _settleEntrance(tester);
    });
  });

  // Once the check passes the words say so too, not only the tick (user, 2026-12-11).
  group('the words once the check passed', () {
    testWidgets('the document screen says it looks good, naming it as the checking title does', (tester) async {
      await tester.pumpWidget(_host(const DocumentHandover(documentName: 'Passport', passed: true)));
      expect(find.text('Your passport looks good'), findsOneWidget);
      expect(find.text('Your photos are uploaded and checked.'), findsOneWidget);
      expect(find.text('Checking your passport'), findsNothing);
      await _settleEntrance(tester);
    });

    testWidgets('the document screen keeps the checking words while the check runs', (tester) async {
      await tester.pumpWidget(_host(const DocumentHandover(documentName: 'Passport')));
      expect(find.text('Checking your passport'), findsOneWidget);
      expect(find.text('This only takes a moment.'), findsOneWidget);
      expect(find.text('Your passport looks good'), findsNothing);
      await _settleEntrance(tester);
    });

    testWidgets('the selfie screen says it looks good', (tester) async {
      await tester.pumpWidget(_host(const SelfieChecking(passed: true)));
      expect(find.text('Your selfie looks good'), findsOneWidget);
      expect(find.text('Your selfie is uploaded and checked.'), findsOneWidget);
      expect(find.text('Checking your selfie'), findsNothing);
      await _settleEntrance(tester);
    });

    testWidgets('the selfie screen keeps the checking words while the check runs', (tester) async {
      await tester.pumpWidget(_host(const SelfieChecking()));
      expect(find.text('Checking your selfie'), findsOneWidget);
      expect(find.text('Your selfie looks good'), findsNothing);
      await _settleEntrance(tester);
    });
  });

  group('the steps that hold', () {
    test('the document handover holds on a pass, and the review Continue goes at once', () {
      final step = File('lib/src/screens/document_capture_screen.dart').readAsStringSync();
      expect(step, contains('if (_handingOver) {\n        setState(() => _checkPassed.start('));
      expect(step, contains('passed: _checkPassed.passed'));
      expect(step, contains('_checkPassed.cancel();'));
    });

    test('a fresh selfie holds on a pass before the hand-over, and a retake starts over', () {
      final step = File('lib/src/screens/liveness_screen.dart').readAsStringSync();
      expect(step, contains('if (selfieChecking || !_selfiePassed.over)'));
      expect(step, contains('passed: _selfiePassed.passed'));
      expect(step, contains('_selfiePassed.reset();'));
      expect(step, contains('_selfiePassed.cancel();'));
    });
  });
}
