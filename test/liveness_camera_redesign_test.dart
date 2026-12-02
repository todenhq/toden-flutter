import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/immersive_layout.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/liveness_immersive.dart';
import 'package:toden_flutter/src/widgets/captured_tick.dart';
import 'package:toden_flutter/src/widgets/immersive_glass.dart';

// The liveness camera brought in line with the document camera's redesign
// (user, 2026-12-02): the same tick for a step as for a side, the line
// breathing while the camera is still looking, a black surround, the dark
// glass pills and the document camera's back and close. Mirrors the React
// Native SDK's __tests__/livenessCameraRedesign.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(390, 844), disableAnimations: still),
        child: Scaffold(body: child),
      ),
    );

double _breathOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(find.descendant(
      of: find.byType(LivenessLineBreath),
      matching: find.byType(FadeTransition),
    ))
    .opacity
    .value;

void main() {
  group('the liveness camera', () {
    final screen = _read('screens/liveness_screen.dart');

    test("shows a passed step and the selfie with the document's tick", () {
      expect(screen, matches(RegExp(r'phase == LivenessPhase\.challengePassed\)\s*CapturedTick\(')));
      expect(screen, matches(RegExp(r"phase == LivenessPhase\.complete\)\s*CapturedTick\(\s*visible: true,\s*announcement: 'Selfie taken'")));
      expect(screen, isNot(contains('LivenessScanSweep')));
      // The shutter, the tick, a breath: no longer than the scan it replaced.
      expect(kLivenessScanHoldMs, 150 + kCapturedTickDuration.inMilliseconds + 100);
      expect(kLivenessScanHoldMs, lessThanOrEqualTo(1000));
    });

    test('breathes its line only while no face is found', () {
      expect(screen, contains('phase == LivenessPhase.positioning &&\n                !faceDetected'));
    });

    testWidgets('the breath dims the line while searching', (tester) async {
      await tester.pumpWidget(_app(const LivenessLineBreath(
        searching: true,
        warning: false,
        child: SizedBox(width: 10, height: 10),
      )));
      await tester.pump(const Duration(milliseconds: 600));
      expect(_breathOpacity(tester), lessThan(1));
      await tester.pumpWidget(_app(const LivenessLineBreath(
        searching: false,
        warning: false,
        child: SizedBox(width: 10, height: 10),
      )));
      await tester.pumpAndSettle();
      expect(_breathOpacity(tester), 1);
    });

    testWidgets('never breathes on a warning or for reduced motion', (tester) async {
      await tester.pumpWidget(_app(const LivenessLineBreath(
        searching: true,
        warning: true,
        child: SizedBox(width: 10, height: 10),
      )));
      await tester.pump(const Duration(milliseconds: 600));
      expect(_breathOpacity(tester), 1);
      await tester.pumpWidget(_app(
        const LivenessLineBreath(
          key: Key('still'),
          searching: true,
          warning: false,
          child: SizedBox(width: 10, height: 10),
        ),
        still: true,
      ));
      await tester.pump(const Duration(milliseconds: 600));
      expect(_breathOpacity(tester), 1);
    });

    test('is felt: a tap for each step, a firmer one for the selfie', () {
      expect(screen, contains('if (next.phase == LivenessPhase.challengePassed) {\n          HapticFeedback.lightImpact();'));
      expect(screen, contains('} else if (next.phase == LivenessPhase.complete) {\n          HapticFeedback.mediumImpact();'));
    });
  });

  // Dark, as the document camera (user, 2026-12-02): a black scrim, the dark
  // glass pills, white lines; the light surround only in a dark room.
  group('looks like the document camera', () {
    Widget frame({bool dimRoom = false}) => LivenessImmersiveFrame(
          preview: const SizedBox.expand(),
          dimRoom: dimRoom,
          cutout: (window) => SizedBox.fromSize(size: window),
          above: (_) => const SizedBox.shrink(),
          below: const SizedBox.shrink(),
        );

    bool hasFill(WidgetTester tester, Color colour) => tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .any((b) => b.color.toARGB32() == colour.toARGB32());

    testWidgets('a black surround over a black base, at half strength', (tester) async {
      await tester.pumpWidget(_app(LivenessBlurScope(enabled: true, child: frame())));
      await tester.pumpAndSettle();
      expect(hasFill(tester, kLivenessScrim), isTrue, reason: 'the black base');
      expect(hasFill(tester, kLivenessScrim.withValues(alpha: kLivenessTint)), isTrue);
      expect(kLivenessTint, 0.5);
      expect(kLivenessFlatTint, 0.62);
    });

    testWidgets('the light background only in a dark room, where it lights the face', (tester) async {
      await tester.pumpWidget(_app(LivenessBlurScope(enabled: true, child: frame(dimRoom: true))));
      await tester.pumpAndSettle();
      expect(
        hasFill(tester, UiColorScheme.light.background.withValues(alpha: kLivenessDimRoomTint)),
        isTrue,
      );
    });

    testWidgets('the pills are dark glass with white words', (tester) async {
      await tester.pumpWidget(_app(const Column(children: [
        LivenessInstructionPill(text: 'Kindly move closer', tone: LivenessInstructionTone.warning),
        LivenessStepCount(step: 1, total: 3),
        LivenessReassurance(),
      ])));
      final pills = tester.widgetList<Container>(find.descendant(
        of: find.byType(LivenessFrostedPill),
        matching: find.byType(Container),
      ));
      expect(pills, isNotEmpty);
      for (final pill in pills) {
        final box = pill.decoration as BoxDecoration?;
        if (box == null) continue;
        expect(box.color, ImmersiveGlass.fill);
      }
      expect(tester.widget<Text>(find.text('Kindly move closer')).style!.color, ImmersiveGlass.text);
      expect(tester.widget<Text>(find.text('Step 1 of 3')).style!.color, ImmersiveGlass.text);
      expect(tester.widget<Text>(find.text('Your selfie is sent over a secure connection')).style!.color,
          ImmersiveGlass.caption);
      // The mark carries the tone: amber for a warning.
      expect(_read('screens/liveness_instruction_pill.dart'), contains('color: UiColors.warning,'));
    });

    test("the line's bed is white, red on a warning", () {
      final screen = _read('screens/liveness_screen.dart');
      expect(screen, contains('const Color.fromRGBO(255, 255, 255, 0.35)'));
      expect(screen, contains('? UiColors.error'));
    });
  });

  // The document camera's own back and close (user, 2026-12-02).
  group("the document camera's back and close", () {
    testWidgets('44pt dark glass circles at its margins', (tester) async {
      await tester.pumpWidget(_app(LivenessImmersiveControls(onBack: () {}, onClose: () {})));
      final circles = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) => (c.decoration as BoxDecoration?)?.color == ImmersiveGlass.fill)
          .toList();
      expect(circles, hasLength(2));
      final back = find.byWidget(circles.first);
      expect(tester.getSize(back), const Size(kImmersiveTopBarHeight, kImmersiveTopBarHeight));
      expect(tester.getTopLeft(back).dx, kImmersiveSideMargin);
      final close = find.byWidget(circles.last);
      expect(
        tester.getTopRight(close).dx,
        tester.getSize(find.byType(LivenessImmersiveControls)).width - kImmersiveSideMargin,
      );
    });
  });
}
