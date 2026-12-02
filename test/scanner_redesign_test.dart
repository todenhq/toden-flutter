import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/guide_outline.dart';
import 'package:toden_flutter/src/services/document_framing_gate.dart';
import 'package:toden_flutter/src/widgets/captured_tick.dart';
import 'package:toden_flutter/src/widgets/document_ghost.dart';
import 'package:toden_flutter/src/widgets/document_scan_overlay.dart';
import 'package:toden_flutter/src/widgets/document_scan_painter.dart';
import 'package:toden_flutter/src/widgets/document_viewfinder.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/immersive_controls.dart';
import 'package:toden_flutter/src/widgets/immersive_glass.dart';

// The document scanner, redesigned (2026-12-02): "mature, simpler,
// accessible". One calm frame told by shape and motion, never by colour alone;
// the dwell drawn round the frame; one pill for the document and its side; the
// camera's own white shutter. Mirrors the React Native SDK's
// __tests__/scannerRedesign.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

Widget _host(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(393, 852), disableAnimations: still),
        child: Scaffold(body: SizedBox(width: 393, height: 852, child: child)),
      ),
    );

DocumentScanOverlay _overlay({
  DocumentFraming framing = DocumentFraming.none,
  double progress = 0,
  bool captured = false,
}) =>
    DocumentScanOverlay(
      framing: framing,
      progress: progress,
      aspect: 1.586,
      captured: captured,
      capturedAnnouncement: 'Front captured',
    );

DocumentScanPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<DocumentScanPainter>()
    .single;

double _cornersOpacity(WidgetTester tester) => tester
    .widget<Opacity>(find.ancestor(of: find.byKey(kDocumentGuideCornersKey), matching: find.byType(Opacity)).first)
    .opacity;

List<String> _haptics(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments as String);
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

void main() {
  group('the frame', () {
    test('never turns green or amber: its states are shape and motion', () {
      for (final rel in ['widgets/document_scan_overlay.dart', 'widgets/document_scan_painter.dart']) {
        expect(_read(rel), isNot(matches(RegExp(r'UiColors\.(success|warning)'))), reason: rel);
        expect(_read(rel), isNot(contains('sweep')), reason: rel);
      }
    });

    testWidgets('dims the surround, darker once the document is held', (tester) async {
      await tester.pumpWidget(_host(_overlay()));
      expect(_painter(tester).scrim, kDocumentScrimOpen);
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.holding, progress: 0.2)));
      expect(_painter(tester).scrim, kDocumentScrimLocked);
      await tester.pumpWidget(const SizedBox());
    });

    test('draws the dwell as a line round the frame, from top centre', () {
      expect(roundedRectPerimeter(100, 60, 0), 320);
      expect(roundedRectPerimeter(100, 60, 10), closeTo(320 - 80 + 20 * 3.141592653589793, 1e-9));
      expect(outlineStart(const Rect.fromLTWH(0, 0, 100, 60)), const Offset(50, 0));
      final metric = roundedRectOutline(const Rect.fromLTWH(0, 0, 100, 60), 10).computeMetrics().single;
      expect(metric.getTangentForOffset(0)!.position, const Offset(50, 0));
      // The scan's shutter no longer draws it: the frame does.
      expect(_read('widgets/document_viewfinder.dart'), contains('showProgress: false'));
    });

    testWidgets('breathes only while searching, and not at all with reduced motion', (tester) async {
      await tester.pumpWidget(_host(_overlay()));
      await tester.pump(const Duration(milliseconds: 450));
      expect(_cornersOpacity(tester), lessThan(1));
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.adjust)));
      await tester.pump(const Duration(milliseconds: 450));
      expect(_cornersOpacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_host(_overlay(), still: true));
      await tester.pump(const Duration(milliseconds: 450));
      expect(_cornersOpacity(tester), 1);
    });

    testWidgets('taps lightly as the document is held, and firmer as it is taken', (tester) async {
      final calls = _haptics(tester);
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.adjust)));
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.holding, progress: 0.1)));
      expect(calls, ['HapticFeedbackType.lightImpact']);
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.ready, progress: 1)));
      expect(calls, ['HapticFeedbackType.lightImpact'], reason: 'held to ready is one hold');
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.ready, progress: 1, captured: true)));
      expect(calls.last, 'HapticFeedbackType.mediumImpact');
      await tester.pump(kCapturedTickDuration);
      await tester.pumpWidget(const SizedBox());
    });
  });

  // The line glides between the gate's reports instead of jumping at each one
  // (2026-12-02: "can the animation be smoother?").
  group('the dwell line between reports', () {
    test('runs on to the end at the rate the reports show', () {
      // 0.2 to 0.4 in 300 ms: the remaining 0.6 takes 900 ms.
      expect(dwellAnimation(const DwellReport(0.2, 1000), const DwellReport(0.4, 1300)),
          const DwellStep(1, Duration(milliseconds: 900)));
    });

    test('eases to the first report, before there is a rate to go by', () {
      expect(dwellAnimation(null, const DwellReport(0.15, 1000)),
          const DwellStep(0.15, Duration(milliseconds: 220)));
    });

    test('closes at once on capture, and draws back quickly when the document is lost', () {
      expect(dwellAnimation(const DwellReport(0.8, 1000), const DwellReport(1, 1100)),
          const DwellStep(1, Duration(milliseconds: 140)));
      expect(dwellAnimation(const DwellReport(0.6, 1000), const DwellReport(0, 1100)),
          const DwellStep(0, Duration(milliseconds: 180)));
    });

    test('keeps a sane pace when reports are odd', () {
      expect(dwellAnimation(const DwellReport(0.5, 1000), const DwellReport(0.5001, 3000)).duration,
          const Duration(milliseconds: 4000));
      expect(dwellAnimation(const DwellReport(0.1, 1000), const DwellReport(0.99, 1001)).duration,
          const Duration(milliseconds: 120));
    });

    testWidgets('is what the frame draws, gliding rather than jumping', (tester) async {
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.holding, progress: 0.3)));
      expect(_painter(tester).drawn, 0);
      await tester.pump(const Duration(milliseconds: 110));
      final mid = _painter(tester).drawn;
      expect(mid, greaterThan(0));
      expect(mid, lessThan(0.3));
      await tester.pump(const Duration(milliseconds: 200));
      expect(_painter(tester).drawn, closeTo(0.3, 1e-6));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the instruction', () {
    testWidgets('shows an icon only where it adds meaning, the warning amber', (tester) async {
      Future<void> pill(ImmersiveHintTone tone) =>
          tester.pumpWidget(_host(Center(child: ImmersiveHintPill(text: 'Do this', tone: tone))));
      for (final tone in [ImmersiveHintTone.neutral, ImmersiveHintTone.action]) {
        await pill(tone);
        expect(find.byType(UiIcon), findsNothing, reason: '$tone');
      }
      await pill(ImmersiveHintTone.ready);
      expect(tester.widget<UiIcon>(find.byType(UiIcon)).color, ImmersiveGlass.text);
      await pill(ImmersiveHintTone.warning);
      expect(tester.widget<UiIcon>(find.byType(UiIcon)).color, isNot(ImmersiveGlass.text));
      // The words are always white.
      expect(tester.widget<Text>(find.text('Do this')).style!.color, ImmersiveGlass.text);
    });
  });

  group('the top bar', () {
    testWidgets('says the document and its side in one pill, read as one heading', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(DocumentViewfinder(
        controller: null,
        isLoading: false,
        error: null,
        isBack: true,
        isProcessing: false,
        guideAspect: 1.586,
        onCapture: () {},
        hintLabel: "Driver's licence",
        onBack: () {},
      )));
      expect(find.text('· Back'), findsOneWidget);
      expect(find.text('BACK'), findsNothing);
      expect(find.bySemanticsLabel("Driver's licence, back of the document"), findsOneWidget);
      expect(_read('widgets/immersive_controls.dart'), isNot(contains('class _SideBadge')));
      handle.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the shutter', () {
    Future<BoxDecoration> disc(WidgetTester tester, {VoidCallback? onCapture, bool busy = false}) async {
      await tester.pumpWidget(_host(Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 120,
          child: ImmersiveBottomRow(onUpload: null, uploadLabel: 'Upload', onCapture: onCapture, busy: busy),
        ),
      )));
      return tester.widget<AnimatedContainer>(find.byKey(kDocumentShutterDiscKey)).decoration! as BoxDecoration;
    }

    testWidgets('is a solid white disc when it can fire and hollow glass while held back', (tester) async {
      expect((await disc(tester, onCapture: () {})).color, Colors.white);
      expect((await disc(tester)).color, ImmersiveGlass.fill);
      expect((await disc(tester, busy: true)).color, Colors.white);
    });

    testWidgets('says why it is held back', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 120,
          child: ImmersiveBottomRow(
            onUpload: null,
            uploadLabel: 'Upload',
            onCapture: null,
            disabledReason: 'Show all four corners',
          ),
        ),
      )));
      expect(find.bySemanticsLabel('Capture photo. Show all four corners'), findsOneWidget);
      handle.dispose();
    });
  });

  // A side taken shows a tick in the frame, as the liveness step does after
  // each step (2026-12-02), before the flow moves on.
  group('the captured tick', () {
    testWidgets('is a green wash and a ticked circle in the frame, said aloud', (tester) async {
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          final data = (message as Map)['data'] as Map;
          if (data['message'] case final String words) said.add(words);
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.ready, progress: 1)));
      expect(find.byType(CapturedTick), findsNothing);
      await tester.pumpWidget(_host(_overlay(framing: DocumentFraming.ready, progress: 1, captured: true)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('captured-tick-circle')), findsOneWidget);
      expect(said, contains('Front captured'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('fades in rather than popping with reduced motion', (tester) async {
      await tester.pumpWidget(_host(
        const Center(child: SizedBox(width: 200, height: 120, child: CapturedTick(visible: true))),
        still: true,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final scale = tester.widget<Transform>(
        find.ancestor(of: find.byKey(const Key('captured-tick-circle')), matching: find.byType(Transform)).first,
      );
      expect(scale.transform.getMaxScaleOnAxis(), 1);
      await tester.pump(const Duration(milliseconds: 200));
    });

    test('holds the hand-over for a moment, and holds auto-capture and the shutter meanwhile', () {
      final screen = _read('screens/document_capture_screen.dart');
      expect(kCapturedTickDuration, const Duration(milliseconds: 600));
      expect(screen, contains('setState(() => _sideCaptured = true);\n      await Future<void>.delayed(kCapturedTickDuration);'));
      expect(screen, contains('captured: _sideCaptured,'));
    });
  });

  // A second look at the scanner (2026-12-02): the sample washed the window
  // milky, a passport was labelled "Front", and a held shutter was a grey blob.
  group('the scanner, second pass', () {
    test('draws the sample lighter and for less time, so the document behind it shows', () {
      expect(kDocumentGhostOpacity, 0.38);
      expect(kDocumentGhostDuration, const Duration(milliseconds: 3500));
    });

    test('names the side only for a document with a back', () {
      expect(_read('screens/document_capture_screen.dart'), contains('twoSided: isTwoSided,'));
      expect(_read('widgets/document_viewfinder.dart'), contains('isBack: twoSided ? isBack : null,'));
    });
  });
}
