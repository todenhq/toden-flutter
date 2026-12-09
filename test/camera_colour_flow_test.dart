import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/capture_hints.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/liveness/camera_colour.dart';
import 'package:toden_flutter/src/liveness/face_detection.dart';
import 'package:toden_flutter/src/liveness/liveness_types.dart';
import 'package:toden_flutter/src/liveness/spoken_prompts.dart';
import 'package:toden_flutter/src/providers/liveness_provider.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';
import 'package:toden_flutter/src/services/document_framing_gate.dart';
import 'package:toden_flutter/src/utils/step_log.dart';
import 'package:toden_flutter/src/widgets/immersive_glass.dart';

// ─── A camera with no colour, through the liveness and the document camera ───
//
// An infrared or night-vision feed (2026-12-09) holds the liveness in
// positioning and the document camera's shutter, says so in the flow's
// language, and is counted on the journey as `camera_no_colour`.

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

class _Run {
  _Run() {
    container = ProviderContainer(overrides: [
      verificationConfigProvider.overrideWithValue(const VerificationConfig(
        apiKey: 'pk_test_x',
        livenessGestureSet: 'directions',
        livenessMode: 'gestures',
      )),
      directionPlanRequestProvider.overrideWithValue(null),
    ]);
    container.listen(livenessNotifierProvider, (_, __) {});
    notifier.clock = () => now;
  }

  late final ProviderContainer container;
  int now = 0;

  LivenessNotifier get notifier =>
      container.read(livenessNotifierProvider.notifier);
  LivenessState get state => container.read(livenessNotifierProvider);

  void frame(int at) {
    now = at;
    notifier.processFrame(_face());
  }

  void dispose() => container.dispose();
}

ColourState _after(List<ColourReading> readings) =>
    readings.fold(kInitialColourState, nextColourState);

const _ir = ColourReading.colourless;
const _colour = ColourReading.colour;

void main() {
  group('the liveness', () {
    test('does not start while the camera shows no colour, and says why', () {
      final run = _Run();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_after([_ir, _ir, _ir, _ir]));
      expect(run.state.noColour, isTrue);
      expect(run.state.colourHeld, isTrue);
      for (var at = 0; at <= 5000; at += 100) {
        run.frame(at);
      }
      expect(run.state.phase, LivenessPhase.positioning);
    });

    test('is held, silently, while a first grey reading is answered', () {
      final run = _Run();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_after([_ir]));
      expect(run.state.colourHeld, isTrue);
      expect(run.state.noColour, isFalse);
      run.frame(0);
      run.frame(2000);
      expect(run.state.phase, LivenessPhase.positioning);
    });

    test('starts on its own once colour returns', () {
      final run = _Run();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_after([_ir, _ir, _ir, _ir]));
      run.frame(0);
      run.frame(1600);
      expect(run.state.phase, LivenessPhase.positioning);
      run.notifier.setCameraColour(_after([_ir, _ir, _ir, _ir, _colour, _colour]));
      expect(run.state.noColour, isFalse);
      expect(run.state.colourHeld, isFalse);
      run.frame(1700);
      run.frame(3300);
      expect(run.state.phase, LivenessPhase.challenge);
    });

    test('a colour feed starts as before', () {
      final run = _Run();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.notifier.setCameraColour(_after([_colour]));
      run.frame(0);
      run.frame(1500);
      expect(run.state.phase, LivenessPhase.challenge);
    });

    test('is not interrupted once it has started', () {
      final run = _Run();
      addTearDown(run.dispose);
      run.notifier.startDetection();
      run.frame(0);
      run.frame(1500);
      expect(run.state.phase, LivenessPhase.challenge);
      run.notifier.setCameraColour(_after([_ir, _ir, _ir, _ir]));
      expect(run.state.noColour, isFalse);
      expect(run.state.colourHeld, isFalse);
    });

    test('says the sentence once when the colour goes', () {
      const before = LivenessState(phase: LivenessPhase.positioning);
      const after = LivenessState(phase: LivenessPhase.positioning, noColour: true);
      expect(spokenPrompts(before, after, (raw) => raw), [kNoColourLine]);
      expect(spokenPrompts(after, after, (raw) => raw), isEmpty);
      expect(presenceInstruction(kNoColourLine, (key, {fallback, legacy, vars}) => key),
          'general.camera.noColour');
    });
  });

  group('the document camera', () {
    test('says the sentence as its hint, as a warning', () {
      expect(documentHintText(DocumentHint.noColour, label: 'ID card'), kNoColourLine);
      expect(documentHintIsAction(DocumentHint.noColour), isTrue);
      expect(
        immersiveHintTone(
            hint: DocumentHint.noColour,
            framing: DocumentFraming.adjust,
            blocked: false),
        ImmersiveHintTone.warning,
      );
    });
  });

  group('the journey', () {
    setUp(() {
      StepLog.reset();
      StepLog.record(VerificationStep.liveness);
    });
    tearDown(() => StepLog.onSaveNeeded = null);

    test('records camera_no_colour, without a detail, and saves at once', () {
      var saves = 0;
      StepLog.onSaveNeeded = () => saves++;
      StepLog.recordEvent('camera_no_colour', detail: 'anything');
      final events = (StepLog.snapshot()!['events'] as List).cast<Map<String, dynamic>>();
      expect(events.single['code'], 'camera_no_colour');
      expect(events.single['step'], 'liveness');
      expect(events.single.containsKey('detail'), isFalse);
      expect(saves, 1);
    });
  });
}
