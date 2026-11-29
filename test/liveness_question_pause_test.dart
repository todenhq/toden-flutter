import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/providers/leave_question_provider.dart';
import 'package:toden_flutter/src/providers/liveness_provider.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/verification_bottom_sheet.dart';

// ─── The liveness check while "Leave verification?" is up ────────────────────
//
// The question opens over the liveness camera. Before, the challenge's clock
// kept running underneath, and frames kept being judged: someone who stopped
// to read it came back to "Time's up", a failed check that counts against the
// workflow's maxLivenessAttempts, and a Leave after that had already recorded
// one. Now nothing timed runs while it is up, Keep going starts the current
// challenge again with a full clock, and a break seen meanwhile starts the run
// again from positioning, never a failure.

LivenessFaceData _face({double centreX = 0.5, int faceCount = 1}) => LivenessFaceData(
      headEulerAngleX: 0,
      headEulerAngleY: 0,
      headEulerAngleZ: 0,
      smilingProbability: 0,
      leftEyeOpenProbability: 1,
      rightEyeOpenProbability: 1,
      faceSizeRatio: 0.4,
      faceCenterX: centreX,
      faceCenterY: 0.5,
      faceCount: faceCount,
    );

const _timeout = 8;

class _Run {
  _Run() {
    container = ProviderContainer(overrides: [
      verificationConfigProvider.overrideWithValue(const VerificationConfig(
        apiKey: 'pk_test_x',
        livenessGestureSet: 'directions',
        livenessConfig: LivenessConfig(timeoutPerChallenge: _timeout),
      )),
      directionPlanRequestProvider.overrideWithValue(null),
    ]);
    container.listen<LivenessState>(livenessNotifierProvider, (_, next) => phases.add(next.phase));
    notifier.clock = () => now;
  }

  late final ProviderContainer container;
  final List<LivenessPhase> phases = [];
  int now = 0;

  LivenessNotifier get notifier => container.read(livenessNotifierProvider.notifier);
  LivenessState get state => container.read(livenessNotifierProvider);

  void frame(int at, [LivenessFaceData? face]) {
    now = at;
    notifier.processFrame(face ?? _face());
  }

  set question(bool open) => container.read(leaveQuestionOpenProvider.notifier).state = open;

  /// Into the first challenge: held still through the ready pause.
  void toChallenge() {
    notifier.startDetection();
    frame(0);
    frame(1500);
    expect(state.phase, LivenessPhase.challenge);
    expect(state.timeoutRemaining, _timeout);
  }

  void dispose() => container.dispose();
}

void main() {
  testWidgets("the challenge's clock stops while the question is up", (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.toChallenge();
    await tester.pump(const Duration(seconds: 3));
    expect(run.state.timeoutRemaining, _timeout - 3);

    run.question = true;
    await tester.pump(const Duration(seconds: 60));
    expect(run.state.phase, LivenessPhase.challenge);
    expect(run.state.timeoutRemaining, _timeout - 3);
    expect(run.phases, isNot(contains(LivenessPhase.failed)));
  });

  testWidgets('Keep going starts the current challenge again with a full clock', (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.toChallenge();
    final asked = run.state.activeChallenge;
    await tester.pump(const Duration(seconds: 5));
    run.question = true;
    await tester.pump(const Duration(seconds: 30));

    run.question = false;
    expect(run.state.phase, LivenessPhase.challenge);
    expect(run.state.activeChallenge, asked);
    expect(run.state.timeoutRemaining, _timeout);
    // And the clock runs again from there.
    await tester.pump(const Duration(seconds: _timeout - 1));
    expect(run.state.phase, LivenessPhase.challenge);
    await tester.pump(const Duration(seconds: 1));
    expect(run.state.phase, LivenessPhase.failed);
  });

  testWidgets('Leave records no failed attempt', (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.toChallenge();
    run.question = true;
    // Leave keeps the question's pause: the flow closes underneath it.
    for (var t = 0; t < 30; t++) {
      run.frame(1500 + t * 1000);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(run.phases, isNot(contains(LivenessPhase.failed)));
    run.dispose();
    await tester.pump(const Duration(seconds: 30));
    expect(run.phases, isNot(contains(LivenessPhase.failed)));
  });

  testWidgets('the ready pause does not run on while the question is up', (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.notifier.startDetection();
    run.frame(0);
    run.question = true;
    run.frame(1500);
    run.frame(3000);
    expect(run.state.phase, LivenessPhase.positioning);
    run.question = false;
    // It starts again from Keep going.
    run.frame(3100);
    expect(run.state.phase, LivenessPhase.positioning);
    run.frame(4600);
    expect(run.state.phase, LivenessPhase.challenge);
    run.dispose(); // its clock is running
  });

  testWidgets('a different face while it is up starts the run again, never a failure', (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.toChallenge();
    run.question = true;
    // The face jumps across the frame: a substitution, which mid-challenge
    // fails the check outright.
    run.frame(2000, _face(centreX: 0.95));
    expect(run.state.phase, LivenessPhase.challenge);
    run.question = false;
    expect(run.state.phase, LivenessPhase.positioning);
    expect(run.state.completedCount, 0);
    expect(run.phases, isNot(contains(LivenessPhase.failed)));
  });

  testWidgets('a second face while it is up does the same', (tester) async {
    final run = _Run();
    addTearDown(run.dispose);
    run.toChallenge();
    run.question = true;
    run.frame(2000, _face(faceCount: 2));
    expect(run.state.multipleFaces, isFalse);
    run.question = false;
    expect(run.state.phase, LivenessPhase.positioning);
    expect(run.phases, isNot(contains(LivenessPhase.failed)));
  });

  group('the flow', () {
    testWidgets('marks the question open while it is up, and Keep going clears it', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          verificationApiServiceProvider.overrideWithValue(_Api()),
          preloadedServerConfigProvider.overrideWithValue(const ServerSdkConfig(status: ServerConfigStatus.ready)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: VerificationWidget(
              config: VerificationConfig(
                apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
                country: 'NG',
                consentStep: false,
                emailVerification: EmailVerificationConfig(enabled: true),
              ),
            ),
          ),
        ),
      ));
      await _settle(tester);
      final flow = ProviderScope.containerOf(tester.element(find.byType(VerificationBottomSheet)));
      expect(flow.read(leaveQuestionOpenProvider), isFalse);

      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      expect(find.text('Leave verification?'), findsOneWidget);
      expect(flow.read(leaveQuestionOpenProvider), isTrue);

      await tester.tap(find.byKey(const Key('leave-confirm-stay')));
      await _settle(tester);
      expect(flow.read(leaveQuestionOpenProvider), isFalse);

      // Leave keeps it: the flow closes underneath the pause.
      await tester.tap(find.byKey(kFlowCloseKey));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('leave-confirm-leave')));
      await _settle(tester);
      expect(flow.read(leaveQuestionOpenProvider), isTrue);
      await tester.pump(const Duration(seconds: 2));
    });
  });
}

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

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}
