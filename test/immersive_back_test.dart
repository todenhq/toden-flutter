import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/providers/leave_question_provider.dart';
import 'package:toden_flutter/src/providers/liveness_provider.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/screens/liveness_immersive.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// ─── The system back while a camera has the whole screen ─────────────────────
//
// The full-screen liveness and document cameras replace the sheet, and with it
// the sheet's PopScope, which is what turns the system back into a step back
// or "Leave verification?". With nothing in its place, Android's back popped
// the flow's route outright: the flow closed with no question and no step
// back. It now does what the sheet's back does on the same step, which is
// what the camera's own Back and X do: a step back where there is one, else
// the question (the liveness check paused under it), Keep going returning to
// the camera, Leave telling the host once.

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

/// Consent off: the ID picker opens the flow, then the document, then the
/// selfie.
const _kyc = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  consentStep: false,
);

/// A face enrolment with consent off: the selfie IS the opening step, so its
/// camera has no Back and the back can only close.
const _selfieOnly = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  consentStep: false,
  scope: 'biometric-enrollment',
  userId: 'user_test',
);

const _server = ServerSdkConfig(status: ServerConfigStatus.ready);

const _leave = Key('leave-confirm-leave');
const _stay = Key('leave-confirm-stay');

class _Flow {
  int closes = 0;
  int completed = 0;
  late ProviderContainer container;

  VerificationState get state => container.read(kYCNotifierProvider);
  VerificationNotifier get notifier => container.read(kYCNotifierProvider.notifier);
}

/// Camera access granted, and a camera that never finishes starting: the
/// screens then hold the full-screen camera, as they do on a phone while it
/// opens, without a real camera behind it.
void _fakeCamera() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  const camera = MethodChannel('plugins.flutter.io/camera');
  final starting = Completer<Object?>();
  messenger.setMockMethodCallHandler(permissions, (call) async {
    if (call.method == 'checkPermissionStatus') return 1;
    if (call.method == 'requestPermissions') return {for (final p in call.arguments as List) p: 1};
    return null;
  });
  messenger.setMockMethodCallHandler(camera, (call) => starting.future);
  addTearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(camera, null);
  });
}

/// The session start reads the device id first: real async, then frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the flow with Verification.show, as a host app does.
Future<_Flow> _open(WidgetTester tester, VerificationConfig config) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.reset);
  _fakeCamera();
  final flow = _Flow();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationApiServiceProvider.overrideWithValue(_Api()),
      preloadedServerConfigProvider.overrideWithValue(_server),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Verification.show(
              context: context,
              config: config,
              onClose: () => flow.closes++,
            ).then((_) => flow.completed++),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await _settle(tester);
  flow.container =
      ProviderScope.containerOf(tester.element(find.byType(VerificationBottomSheet)));
  return flow;
}

/// Past the step's ready screen and into its full-screen camera.
Future<void> _openCamera(WidgetTester tester, _Flow flow) async {
  await tester.ensureVisible(find.text("I'm ready"));
  await tester.tap(find.text("I'm ready"));
  await _settle(tester);
  expect(flow.state.immersiveCapture, isTrue, reason: 'the camera has the screen');
  expect(find.byType(VerificationBottomSheet), findsNothing);
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

/// Lets the screens' own timers run out before the tree goes.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

IdTypeConfig get _passport => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == 'passport');

void main() {
  group('the full-screen document camera', () {
    testWidgets('the system back steps back to the ID picker, as its Back does', (tester) async {
      final flow = await _open(tester, _kyc);
      flow.notifier.setIdType(_passport);
      flow.notifier.goToStep(VerificationStep.documentCapture);
      await _settle(tester);
      await _openCamera(tester, flow);

      await _systemBack(tester);

      expect(flow.closes, 0, reason: 'the flow did not close');
      expect(flow.completed, 0);
      expect(flow.state.currentStep, VerificationStep.idType);
      expect(flow.state.immersiveCapture, isFalse);
      expect(find.byType(VerificationBottomSheet), findsOneWidget);
      expect(find.text('Leave verification?'), findsNothing);
      await _finish(tester);
    });
  });

  group('the full-screen liveness camera', () {
    testWidgets('mid-flow, the system back steps back, as its Back does', (tester) async {
      final flow = await _open(tester, _kyc);
      flow.notifier.setIdType(_passport);
      flow.notifier.goToStep(VerificationStep.liveness);
      await _settle(tester);
      await _openCamera(tester, flow);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);

      await _systemBack(tester);

      expect(flow.closes, 0, reason: 'the flow did not close');
      expect(flow.completed, 0);
      expect(flow.state.currentStep, VerificationStep.documentCapture);
      expect(find.text('Leave verification?'), findsNothing);
      expect(find.byType(VerificationBottomSheet), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('with no step behind it, the system back asks; Keep going keeps the camera',
        (tester) async {
      final flow = await _open(tester, _selfieOnly);
      expect(flow.state.currentStep, VerificationStep.liveness);
      await _openCamera(tester, flow);
      expect(find.bySemanticsLabel('Back'), findsNothing);

      await _systemBack(tester);

      expect(find.text('Leave verification?'), findsOneWidget);
      expect(flow.closes, 0);
      expect(flow.completed, 0);
      expect(flow.container.read(leaveQuestionOpenProvider), isTrue,
          reason: 'the liveness check waits while the question is up');
      expect(flow.container.read(livenessNotifierProvider.notifier).pausedForQuestion, isTrue);

      await tester.tap(find.byKey(_stay));
      await _settle(tester);

      expect(find.text('Leave verification?'), findsNothing);
      expect(flow.container.read(leaveQuestionOpenProvider), isFalse);
      expect(flow.state.currentStep, VerificationStep.liveness);
      expect(flow.state.immersiveCapture, isTrue, reason: 'back on the camera');
      expect(find.byType(LivenessImmersiveControls), findsOneWidget);
      expect(flow.closes, 0);
      await _finish(tester);
    });

    testWidgets('Leave closes the flow and tells the host once, with no failed check',
        (tester) async {
      final flow = await _open(tester, _selfieOnly);
      final phases = <LivenessPhase>[];
      flow.container.listen<LivenessState>(
          livenessNotifierProvider, (_, next) => phases.add(next.phase));
      await _openCamera(tester, flow);

      await _systemBack(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      await tester.tap(find.byKey(_leave));
      await _settle(tester);

      expect(find.byType(LivenessImmersiveControls), findsNothing);
      expect(find.text('Open').hitTestable(), findsOneWidget, reason: 'the host app again');
      expect(flow.closes, 1, reason: 'the host hears one close');
      expect(flow.completed, 1, reason: "Verification.show's Future completes");
      expect(phases, isNot(contains(LivenessPhase.failed)));
      await _finish(tester);
    });

    testWidgets("the camera's X still asks, and Leave tells the host once", (tester) async {
      final flow = await _open(tester, _selfieOnly);
      await _openCamera(tester, flow);

      await tester.tap(find.bySemanticsLabel('Close'));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      await tester.tap(find.byKey(_leave));
      await _settle(tester);

      expect(flow.closes, 1);
      expect(flow.completed, 1);
      expect(find.byType(LivenessImmersiveControls), findsNothing);
      await _finish(tester);
    });

    testWidgets('a second back while the question is up is Keep going, not a second question',
        (tester) async {
      final flow = await _open(tester, _selfieOnly);
      await _openCamera(tester, flow);

      await _systemBack(tester);
      await _systemBack(tester);

      expect(flow.closes, 0);
      expect(flow.completed, 0);
      expect(find.text('Leave verification?'), findsNothing);
      expect(flow.state.immersiveCapture, isTrue);
      await _finish(tester);
    });
  });
}
