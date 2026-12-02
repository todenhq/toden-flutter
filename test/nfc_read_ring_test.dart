import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/nfc_screen_parts.dart';
import 'package:toden_flutter/src/services/mrz_parser.dart';
import 'package:toden_flutter/src/services/nfc_reader.dart';
import 'package:toden_flutter/src/widgets/nfc_read_ring.dart';
import 'package:toden_flutter/src/widgets/nfc_scanned_summary.dart';

// The chip read, redesigned with the document scanner (2026-12-02): one ring
// that fills as the read goes, the current step in plain words, and the tick a
// captured side shows once read, in place of a checklist; the success screen
// and the details card in the chip intro's language; and the iOS sheet's words.
// Mirrors the React Native SDK's __tests__/nfcReadRing.test.ts and
// nfcSheetCopy.test.ts.

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

MrzScan _scan() => MrzScan(
      format: 'TD3',
      documentNumber: 'A12345674',
      dateOfBirth: DateTime(1990),
      dateOfExpiry: DateTime(2030),
      firstName: 'Ada',
      lastName: 'Okafor',
    );

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

void main() {
  group('the chip read ring', () {
    test('is empty while waiting, halfway into each step as it runs, and full once read', () {
      expect(nfcRingProgress(NfcReadStage.waiting), 0);
      expect(nfcRingProgress(NfcReadStage.repositionNeeded), 0);
      expect(nfcRingProgress(NfcReadStage.authenticating), closeTo(0.5 / kNfcRingSteps.length, 1e-9));
      expect(nfcRingProgress(NfcReadStage.readingPhoto), closeTo(3.5 / kNfcRingSteps.length, 1e-9));
      expect(nfcRingProgress(NfcReadStage.done), 1);
    });

    test('takes over from the illustration once the chip is found', () {
      expect(nfcRingShowing(NfcReadStage.waiting), isFalse);
      expect(nfcRingShowing(NfcReadStage.repositionNeeded), isFalse);
      expect(nfcRingShowing(NfcReadStage.authenticating), isTrue);
      final screen = _read('screens/nfc_screen.dart');
      expect(screen, contains('NfcReadRing(stage: _stage)'));
      expect(screen, isNot(contains('NfcReadProgress')));
    });

    testWidgets('says the step in plain words and to keep still, as a progress value', (tester) async {
      await tester.pumpWidget(_host(const NfcReadRing(stage: NfcReadStage.readingSecurity)));
      await tester.pumpAndSettle();
      expect(find.text(NfcReadStage.readingSecurity.label), findsOneWidget);
      expect(find.text(kNfcRingKeepStill), findsOneWidget);
      final node = tester.getSemantics(find.byType(NfcReadRing));
      expect(node.label, 'Reading the chip');
      expect(node.value, '63%, ${NfcReadStage.readingSecurity.label}');
    });

    testWidgets('closes on "Chip read" with the tick, and stops asking to keep still', (tester) async {
      await tester.pumpWidget(_host(const NfcReadRing(stage: NfcReadStage.readingPhoto)));
      await tester.pumpWidget(_host(const NfcReadRing(stage: NfcReadStage.done)));
      await tester.pumpAndSettle();
      expect(find.text('Chip read'), findsOneWidget);
      expect(find.byKey(const Key('nfc-read-ring-tick')), findsOneWidget);
      expect(find.text(kNfcRingKeepStill), findsNothing);
    });

    test('shows the tick for a moment, felt, before the success panel', () {
      final screen = _read('screens/nfc_screen.dart');
      expect(
        screen,
        matches(RegExp(r'_setStage\(NfcReadStage\.done\);\s*HapticFeedback\.mediumImpact\(\);\s*'
            r'await Future<void>\.delayed\(kNfcTickHold\);[\s\S]*_phase = _Phase\.success')),
      );
      expect(kNfcTickHold, const Duration(milliseconds: 600));
    });
  });

  group('the chip success screen', () {
    testWidgets('leads with the ringed chip mark and a plain title read as a heading', (tester) async {
      await tester.pumpWidget(_host(NfcSuccessPanel(scan: _scan(), onContinue: () {})));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('nfc-chip-portrait')), findsOneWidget);
      expect(find.text('Chip read'), findsOneWidget);
      expect(tester.getSemantics(find.text('Chip read')).flagsCollection.isHeader, isTrue);
      // The name is not repeated in the sentence: the card shows it.
      expect(find.textContaining('Ada Okafor’s'), findsNothing);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Scan again'), findsNothing);
    });

    testWidgets('says an incomplete read as an alert and offers a rescan', (tester) async {
      var retried = false;
      await tester.pumpWidget(_host(NfcSuccessPanel(
        scan: _scan(),
        missingSod: true,
        onContinue: () {},
        onRetry: () => retried = true,
      )));
      await tester.pumpAndSettle();
      expect(find.textContaining('security file could not be read'), findsOneWidget);
      await tester.ensureVisible(find.text('Scan again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan again'));
      expect(retried, isTrue);
    });
  });

  group('the chip details card', () {
    testWidgets('is the grouped card, each row one item, sentence-case labels', (tester) async {
      await tester.pumpWidget(_host(NfcScannedSummary(scan: _scan(), source: NfcDetailsSource.chip)));
      expect(find.text('Name on the chip'), findsOneWidget);
      expect(find.text('Document number'), findsOneWidget);
      expect(find.text('DOCUMENT NUMBER'), findsNothing);
      expect(find.bySemanticsLabel('Document number, A12345674'), findsOneWidget);
    });

    testWidgets('says "Name" for what the camera read', (tester) async {
      await tester.pumpWidget(_host(NfcScannedSummary(scan: _scan())));
      expect(find.text('Name'), findsOneWidget);
    });
  });

  // The iOS chip sheet is the system's own: its look is fixed, so its words
  // are all an iOS user sees during a read (2026-12-02).
  group('the iOS chip sheet', () {
    test('says how far the read is on each step', () {
      expect(nfcSheetMessage(NfcReadStage.readingPhoto), 'Reading your photo. Keep holding…\n85% done');
      expect(nfcSheetMessage(NfcReadStage.authenticating), endsWith('\n15% done'));
    });

    test('names the document in hand and where the phone goes', () {
      expect(nfcSheetWaitingMessage(ChipDocument.passport), 'Hold the top of your phone flat against your passport');
      expect(nfcSheetWaitingMessage(ChipDocument.card), 'Hold the top of your phone flat against your ID card');
      expect(nfcSheetMessage(NfcReadStage.waiting, ChipDocument.card), nfcSheetWaitingMessage(ChipDocument.card));
    });

    test("closes with the in-app tick's words", () {
      expect(kNfcSheetDone, 'Chip read');
      expect(_read('services/nfc_reader_emrtd.dart'), contains('_finish(message: kNfcSheetDone)'));
    });

    test('has no em dash anywhere', () {
      final lines = [
        for (final s in NfcReadStage.values) ...[
          nfcSheetMessage(s),
          nfcSheetMessage(s, ChipDocument.card),
          s.detail,
        ],
        kNfcSheetFinishing,
        kNfcSheetDone,
      ];
      for (final line in lines) {
        expect(line, isNot(contains('—')), reason: line);
      }
    });
  });
}
