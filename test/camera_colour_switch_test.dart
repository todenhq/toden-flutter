import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/selfie_capture_check.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/config/workflow_merge.dart';
import 'package:toden_flutter/src/liveness/camera_colour.dart';
import 'package:toden_flutter/src/liveness/camera_colour_switch.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/liveness_types.dart';
import 'package:toden_flutter/src/providers/liveness_provider.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/verification_flow_scope.dart';

// ─── The platform's off switch for the camera colour check ───────────────────
//
// Core serves `cameraColourCheck: false` (workflow config, session start
// snapshot, GET /config) when the platform has the check off for the
// organisation; absent or true leaves it on. Off, the check does not run at
// all, and no host config can turn it back on (2026-12-09).

const _props = VerificationConfig(apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');

LivenessFaceData _face() => const LivenessFaceData(
      headEulerAngleX: 0,
      headEulerAngleY: 0,
      headEulerAngleZ: 0,
      smilingProbability: 0,
      leftEyeOpenProbability: 1,
      rightEyeOpenProbability: 1,
      faceSizeRatio: 0.4,
      faceCenterX: 0.5,
      faceCenterY: 0.5,
    );

ColourState _after(List<ColourReading> readings) =>
    readings.fold(kInitialColourState, nextColourState);

final _noColour = _after(const [
  ColourReading.colourless,
  ColourReading.colourless,
  ColourReading.colourless,
  ColourReading.colourless,
]);

/// The liveness state machine in a container, the switch as [on] says.
class _Liveness {
  _Liveness({bool? on}) {
    container = ProviderContainer(overrides: [
      verificationConfigProvider.overrideWithValue(const VerificationConfig(
        apiKey: 'pk_test_x',
        livenessGestureSet: 'directions',
        livenessMode: 'gestures',
      )),
      directionPlanRequestProvider.overrideWithValue(null),
      if (on != null) cameraColourCheckProvider.overrideWith((ref) => on),
    ]);
    container.listen(livenessNotifierProvider, (_, __) {});
    notifier.clock = () => now;
  }

  late final ProviderContainer container;
  int now = 0;

  LivenessNotifier get notifier => container.read(livenessNotifierProvider.notifier);
  LivenessState get state => container.read(livenessNotifierProvider);

  void runFrames() {
    for (var at = 0; at <= 5000; at += 100) {
      now = at;
      notifier.processFrame(_face());
    }
  }

  void dispose() => container.dispose();
}

class _Api extends VerificationApiService {
  _Api({required this.served, required this.session})
      : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final SdkConfigResponse served;
  final SessionStartResponse session;

  @override
  Future<SdkConfigResponse> config() async => served;

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      session;

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

/// A prop-configured flow (no workflow resolved, so /config is fetched) whose
/// /config and session start answer as given. Waits for both.
Future<ProviderContainer> _mountFlow({
  bool configSays = true,
  Map<String, dynamic>? snapshot,
  ServerSdkConfig? preloaded,
}) async {
  final c = ProviderContainer(overrides: [
    ...verificationFlowOverrides(_props, preloaded),
    verificationApiServiceProvider.overrideWithValue(_Api(
      served: SdkConfigResponse(
        environment: 'SANDBOX',
        idTypes: const [],
        cameraColourCheck: configSays,
      ),
      session: SessionStartResponse(
        sessionId: 'hs_colour',
        resumed: false,
        configSnapshot: snapshot,
      ),
    )),
  ]);
  c.read(kYCNotifierProvider);
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  bool settled() {
    final s = c.read(kYCNotifierProvider);
    return s.sessionId != null &&
        (preloaded != null || s.serverConfig.status != ServerConfigStatus.loading);
  }

  while (!settled() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('reading the served value', () {
    test('only a real false turns the check off', () {
      expect(cameraColourCheckServed(false), isFalse);
      expect(cameraColourCheckServed(null), isTrue);
      expect(cameraColourCheckServed(true), isTrue);
      expect(cameraColourCheckServed('false'), isTrue);
      expect(cameraColourCheckServed(0), isTrue);
    });

    test('GET /config: top-level cameraColourCheck, absent is on', () {
      SdkConfigResponse parse(Map<String, dynamic> extra) =>
          SdkConfigResponse.fromJson({'environment': 'SANDBOX', 'idTypes': [], ...extra});
      expect(parse({}).cameraColourCheck, isTrue);
      expect(parse({'cameraColourCheck': true}).cameraColourCheck, isTrue);
      expect(parse({'cameraColourCheck': false}).cameraColourCheck, isFalse);
    });

    test('GET /workflows/:id: the workflow config, or the mapped applicant workflow\'s, can turn it off', () {
      bool served(Map<String, dynamic> config, {Map<String, dynamic>? applicant}) =>
          WorkflowResolution.fromJson({
            'workflow': {'id': 'wf_1', 'name': 'Demo', 'version': 1},
            'config': config,
            if (applicant != null)
              'applicantWorkflow': {'id': 'aw_1', 'name': 'Applicant', 'version': 1, 'config': applicant},
          }).cameraColourCheck;
      expect(served({'country': 'NG'}), isTrue);
      expect(served({'country': 'NG', 'cameraColourCheck': true}), isTrue);
      expect(served({'country': 'NG', 'cameraColourCheck': false}), isFalse);
      expect(served({'country': 'NG'}, applicant: {'cameraColourCheck': false}), isFalse);
      expect(served({'country': 'NG'}, applicant: {'country': 'KE'}), isTrue);
    });
  });

  group('an integrator cannot set it', () {
    test('the merge leaves the host config alone: the switch rides only the served config', () {
      final merged = workflowConfigFor(
        _props,
        WorkflowFlowConfig.fromJson({'country': 'NG', 'cameraColourCheck': false}),
        null,
      );
      // Merging the served flow changes the flow's keys and nothing else: the
      // switch is not a VerificationConfig value a host could pass or copy.
      expect(merged.country, 'NG');
      expect(merged.apiKey, _props.apiKey);
    });

    test('the flow scope takes the switch from the served config, whatever the host passed', () {
      ProviderContainer scope(ServerSdkConfig? preloaded) =>
          ProviderContainer(overrides: verificationFlowOverrides(_props, preloaded));

      final absent = scope(null);
      addTearDown(absent.dispose);
      expect(absent.read(cameraColourCheckProvider), isTrue);

      final on = scope(const ServerSdkConfig(status: ServerConfigStatus.ready));
      addTearDown(on.dispose);
      expect(on.read(cameraColourCheckProvider), isTrue);

      final off = scope(const ServerSdkConfig(
          status: ServerConfigStatus.ready, cameraColourCheck: false));
      addTearDown(off.dispose);
      expect(off.read(cameraColourCheckProvider), isFalse);
    });
  });

  group('the flow', () {
    test('GET /config with cameraColourCheck: false turns it off', () async {
      final c = await _mountFlow(configSays: false);
      addTearDown(c.dispose);
      expect(c.read(kYCNotifierProvider).serverConfig.cameraColourCheck, isFalse);
      expect(c.read(cameraColourCheckProvider), isFalse);
    });

    test('the session start snapshot with cameraColourCheck: false turns it off', () async {
      final c = await _mountFlow(snapshot: {'country': 'NG', 'cameraColourCheck': false});
      addTearDown(c.dispose);
      expect(c.read(cameraColourCheckProvider), isFalse);
    });

    test('absent or true everywhere leaves it on', () async {
      final absent = await _mountFlow(snapshot: {'country': 'NG'});
      addTearDown(absent.dispose);
      expect(absent.read(cameraColourCheckProvider), isTrue);

      final on = await _mountFlow(snapshot: {'country': 'NG', 'cameraColourCheck': true});
      addTearDown(on.dispose);
      expect(on.read(cameraColourCheckProvider), isTrue);
    });

    test('a later on never switches back on what an earlier source turned off', () async {
      final c = await _mountFlow(
        preloaded: const ServerSdkConfig(status: ServerConfigStatus.ready, cameraColourCheck: false),
        snapshot: {'country': 'NG', 'cameraColourCheck': true},
      );
      addTearDown(c.dispose);
      expect(c.read(cameraColourCheckProvider), isFalse);
    });
  });

  group('the liveness', () {
    test('on (absent): a camera with no colour holds the start and says why', () {
      final run = _Liveness();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_noColour);
      expect(run.state.colourHeld, isTrue);
      expect(run.state.noColour, isTrue);
      run.runFrames();
      expect(run.state.phase, LivenessPhase.positioning);
    });

    test('off: nothing holds, nothing is said, and the liveness starts', () {
      final run = _Liveness(on: false);
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_noColour);
      expect(run.state.colourHeld, isFalse);
      expect(run.state.noColour, isFalse);
      run.runFrames();
      expect(run.state.phase, isNot(LivenessPhase.positioning));
    });

    test('turned off after a hold: the next verdict lets go', () {
      final run = _Liveness();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_noColour);
      expect(run.state.noColour, isTrue);
      run.container.read(cameraColourCheckProvider.notifier).state = false;
      run.notifier.setCameraColour(kInitialColourState);
      expect(run.state.colourHeld, isFalse);
      expect(run.state.noColour, isFalse);
    });
  });

  group('the document capture and the selfie check', () {
    test('off: no colour never holds a capture nor shows the notice', () {
      expect(colourCheckHolds(on: true, state: _noColour), isTrue);
      expect(colourCheckSaysNoColour(on: true, state: _noColour), isTrue);
      expect(colourCheckHolds(on: false, state: _noColour), isFalse);
      expect(colourCheckSaysNoColour(on: false, state: _noColour), isFalse);
      // A first colourless reading holds only while the check is on.
      final first = _after(const [ColourReading.colourless]);
      expect(colourCheckHolds(on: true, state: first), isTrue);
      expect(colourCheckHolds(on: false, state: first), isFalse);
    });

    test('off: a no_colour selfie answer asks for no retake; other problems still do', () {
      final noColour = SelfieCaptureCheckResult.fromJson(
          {'face': true, 'usable': false, 'problem': 'dark', 'reason': 'no_colour'});
      expect(selfieRetakeAdvice(noColour, 0),
          const SelfieRetakeAdvice(problem: 'no_colour', canContinue: false));
      expect(selfieRetakeAdvice(noColour, 0, colourCheck: false), isNull);
      final noFace = SelfieCaptureCheckResult.fromJson({'face': false, 'problem': 'no_face'});
      expect(selfieRetakeAdvice(noFace, 0, colourCheck: false),
          const SelfieRetakeAdvice(problem: 'no_face', canContinue: false));
    });
  });
}
