import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/leave_confirm.dart';
import 'package:toden_flutter/src/i18n/customisable_texts.dart';
import 'package:toden_flutter/src/i18n/defaults_leave.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/photo_camera.dart';
import 'package:toden_flutter/src/widgets/flow_close.dart';
import 'package:toden_flutter/src/widgets/immersive_controls.dart' show kImmersiveCloseKey;
import 'package:toden_flutter/src/widgets/leave_confirm_sheet.dart';
import 'package:toden_flutter/src/widgets/verification_bottom_sheet.dart';

// ─── "Leave verification?" before the flow closes ───────────────────────────
//
// User request 2026-11-29: closing mid-verification asks first, in the house
// sheet. Keep going leaves the flow as it was; Leave closes as the X always
// did. The texts are the web and React Native SDKs', word for word.

const _web = '../sdk-react/src/i18n/groups/general-leave.ts';
const _rn = '../sdk-react-native/src/i18n/leave.ts';

Future<bool> _ask(BuildContext context) => confirmLeave(context, resumable: true);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The flow's sheet on a route of its own, as the flow presents it, over a
/// page with an Open button. [closes] counts the host's onClose.
Future<void> _pumpFlowSheet(
  WidgetTester tester, {
  required List<int> closes,
  bool asks = true,
  VoidCallback? onBack,
  bool dragToClose = false,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: VerificationBottomSheet(
                title: 'Choose your ID',
                onBack: onBack,
                onClose: () => closes.add(1),
                confirmLeave: asks ? _ask : null,
                dragToClose: dragToClose,
                child: const SizedBox(height: 200, child: Text('Step body')),
              ),
            ),
          )),
          child: const Text('Open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await _settle(tester);
  expect(find.text('Step body'), findsOneWidget);
}

void main() {
  group('when closing asks first', () {
    test('mid-flow', () {
      for (final step in [
        VerificationStep.idType,
        VerificationStep.documentCapture,
        VerificationStep.liveness,
        VerificationStep.addressCollection,
        VerificationStep.bankAccount,
      ]) {
        expect(asksBeforeLeaving(step: step, ended: false), isTrue, reason: '$step');
      }
    });

    test('not on the opening consent screen, before anything is entered', () {
      expect(asksBeforeLeaving(step: VerificationStep.consent, ended: false), isFalse);
    });

    test('not once submitted, nor on a screen that ends the flow', () {
      expect(asksBeforeLeaving(step: VerificationStep.submitted, ended: false), isFalse);
      expect(asksBeforeLeaving(step: VerificationStep.liveness, ended: true), isFalse);
    });

    test('never with disableClose', () {
      expect(asksBeforeLeaving(step: VerificationStep.liveness, ended: false, disableClose: true), isFalse);
    });

    test('promises a way back only with a session that saves progress', () {
      expect(progressResumable('ses_1'), isTrue);
      expect(progressResumable(null), isFalse);
      expect(progressResumable(''), isFalse);
      expect(defaultText(leaveDescriptionKey(true)), 'Your progress is saved, so you can come back and finish later.');
      expect(defaultText(leaveDescriptionKey(false)), "Your progress won't be saved, so you'll need to start again.");
    });
  });

  group('the header X', () {
    testWidgets('asks first; Keep going leaves the flow open', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes);
      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      expect(find.text('Your progress is saved, so you can come back and finish later.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('leave-confirm-stay')));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.text('Step body'), findsOneWidget);
      expect(closes, isEmpty);
    });

    testWidgets('Leave closes as the X does where nothing is asked, telling the host once', (tester) async {
      final asked = <int>[];
      await _pumpFlowSheet(tester, closes: asked);
      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('leave-confirm-leave')));
      await _settle(tester);
      expect(find.text('Step body'), findsNothing);
      expect(find.text('Open'), findsOneWidget);

      final direct = <int>[];
      await _pumpFlowSheet(tester, closes: direct, asks: false);
      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.text('Step body'), findsNothing);
      // Once each: the X used to tell the host, then its pop told it again.
      expect(asked, hasLength(1));
      expect(direct, hasLength(1));
    });

    testWidgets('a second tap while the question is up opens no second one', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes);
      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      // The barrier covers the X; the system back is the question's own way out.
      expect(find.text('Leave verification?'), findsOneWidget);
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await _settle(tester);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.text('Step body'), findsOneWidget);
      expect(closes, isEmpty);
    });

    testWidgets('is a labelled button for a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpFlowSheet(tester, closes: []);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      handle.dispose();
    });
  });

  group('the system back on the first step', () {
    testWidgets('asks first, and Leave closes', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes);
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      expect(find.text('Step body'), findsOneWidget);
      await tester.tap(find.byKey(const Key('leave-confirm-leave')));
      await _settle(tester);
      expect(find.text('Step body'), findsNothing);
      expect(closes, hasLength(1));
    });

    testWidgets('mid-flow still walks back a step', (tester) async {
      var backs = 0;
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes, onBack: () => backs++);
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await _settle(tester);
      expect(backs, 1);
      expect(find.text('Leave verification?'), findsNothing);
      expect(closes, isEmpty);
    });

    testWidgets('closes at once where nothing is asked, as before', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes, asks: false);
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await _settle(tester);
      expect(find.text('Step body'), findsNothing);
      expect(closes, hasLength(1));
    });
  });

  group('the drag down on the iOS sheet', () {
    testWidgets('asks first, and springs back under the question', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes, dragToClose: true);
      await tester.drag(find.text('Choose your ID'), const Offset(0, 300));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('leave-confirm-stay')));
      await _settle(tester);
      expect(find.text('Step body'), findsOneWidget);
      expect(tester.getTopLeft(find.byType(VerificationBottomSheet)).dy, 0);
      expect(closes, isEmpty);
    });

    testWidgets('a short drag springs back and asks nothing', (tester) async {
      await _pumpFlowSheet(tester, closes: [], dragToClose: true);
      await tester.timedDrag(find.text('Choose your ID'), const Offset(0, 40), const Duration(seconds: 1));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.text('Step body'), findsOneWidget);
    });

    testWidgets('closes at once where nothing is asked', (tester) async {
      final closes = <int>[];
      await _pumpFlowSheet(tester, closes: closes, asks: false, dragToClose: true);
      await tester.drag(find.text('Choose your ID'), const Offset(0, 300));
      await _settle(tester);
      expect(find.text('Step body'), findsNothing);
      expect(closes, hasLength(1));
    });

    testWidgets('is off without dragToClose (the full-screen page, disableClose)', (tester) async {
      await _pumpFlowSheet(tester, closes: []);
      await tester.drag(find.text('Choose your ID'), const Offset(0, 300));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.text('Step body'), findsOneWidget);
    });
  });

  group('the photo camera X', () {
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissions, (call) async {
          if (call.method == 'checkPermissionStatus') return 0;
          return null;
        }));
    tearDown(() =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(permissions, null));

    Future<void> pumpCamera(WidgetTester tester, {required void Function() flowClose}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: FlowClose(
            onClose: flowClose,
            confirmLeave: _ask,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => openPhotoCamera(context, title: 'Proof of address'),
                  child: const Text('Take a photo'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Take a photo'));
      await _settle(tester);
      expect(find.byType(PhotoCameraScreen), findsOneWidget);
    }

    testWidgets('asks over the camera; Keep going returns to it', (tester) async {
      var flowClosed = 0;
      await pumpCamera(tester, flowClose: () => flowClosed++);
      await tester.tap(find.byKey(kImmersiveCloseKey));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('leave-confirm-stay')));
      await _settle(tester);
      expect(find.byType(PhotoCameraScreen), findsOneWidget);
      expect(flowClosed, 0);
    });

    testWidgets('Leave closes the camera, then the flow, once', (tester) async {
      var flowClosed = 0;
      await pumpCamera(tester, flowClose: () => flowClosed++);
      await tester.tap(find.byKey(kImmersiveCloseKey));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('leave-confirm-leave')));
      await _settle(tester);
      expect(find.byType(PhotoCameraScreen), findsNothing);
      expect(flowClosed, 1);
    });
  });

  group('the question', () {
    testWidgets('says progress is lost where nothing saves it', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LeaveConfirmSheet(resumable: false))));
      expect(find.text("Your progress won't be saved, so you'll need to start again."), findsOneWidget);
    });

    testWidgets('Keep going comes first, and both answers are 44pt or more', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LeaveConfirmSheet(resumable: true))));
      final stay = tester.getRect(find.byKey(const Key('leave-confirm-stay')));
      final leave = tester.getRect(find.byKey(const Key('leave-confirm-leave')));
      expect(stay.top, lessThan(leave.top));
      expect(stay.height, greaterThanOrEqualTo(44));
      expect(leave.height, greaterThanOrEqualTo(44));
    });
  });

  group('its texts', () {
    test('resolve through the catalogue and are not customisable (the editor\'s 300 cap)', () {
      for (final entry in kLeaveTexts.entries) {
        expect(resolveText(entry.key), entry.value);
        expect(kCustomisableTextKeys.contains(entry.key), isFalse, reason: entry.key);
        expect(entry.value.contains('—'), isFalse, reason: entry.key);
      }
    });

    final present = File(_web).existsSync() && File(_rn).existsSync();
    test('are the web and React Native SDKs\', word for word', () {
      final web = File(_web).readAsStringSync();
      final rn = File(_rn).readAsStringSync();
      for (final entry in kLeaveTexts.entries) {
        final quoted = entry.value.contains("'") ? '"${entry.value}"' : "'${entry.value}'";
        expect(web, contains("key: '${entry.key}'"));
        expect(web, contains('default: $quoted'));
        expect(rn, contains("'${entry.key}': $quoted"));
      }
    }, skip: present ? false : 'needs the monorepo: the web and RN SDKs are not here');
  });
}
