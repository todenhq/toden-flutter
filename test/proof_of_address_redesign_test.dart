import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/proof_of_address_kinds.dart';
import 'package:toden_flutter/src/screens/proof_of_address_parts.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';

// Proof of address and the ID list redrawn in the chip intro's language
// (user, 2026-12-02): the kinds as one soft grouped card with a round tile per
// kind, the radio at the row's end and the period on the name's line; the two
// ways in as tiles, the camera filled and the file on the soft surface; the
// uploaded card's actions as its foot; the IDs as separate soft cards. Mirrors
// the React Native SDK's proofOfAddressRedesign and multiIdSoleOption tests.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

// Wide enough that the test font (every glyph a full square) keeps a name
// and its period on one line, as a phone's font does at 390.
Widget _host(Widget child, {double width = 390}) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: SingleChildScrollView(child: child)),
        ),
      ),
    );

void main() {
  group('the kinds', () {
    Widget kinds(PoaDocumentType value) => _host(PoaKindList(
          kinds: const [PoaDocumentType.utilityBill, PoaDocumentType.bankStatement],
          value: value,
          onChanged: (_) {},
          poa: const ProofOfAddressConfig(enabled: true),
          labelFor: (k) => k == PoaDocumentType.utilityBill ? 'Utility bill' : 'Bank statement',
        ), width: 700);

    testWidgets("are one soft card, a tile per kind, the radio at the row's end", (tester) async {
      await tester.pumpWidget(kinds(PoaDocumentType.bankStatement));
      expect(find.byType(SheetCard), findsOneWidget);
      expect(find.byType(SheetTile), findsNWidgets(2));
      expect(find.byType(SheetHairline), findsOneWidget);
      final radios = tester.widgetList<SheetRadio>(find.byType(SheetRadio)).map((r) => r.on).toList();
      expect(radios, [false, true]);
      // The radio sits to the right of the name.
      final name = tester.getCenter(find.text('Bank statement'));
      final radio = tester.getCenter(find.byType(SheetRadio).last);
      expect(radio.dx, greaterThan(name.dx));
    });

    // On every row, on the name's own line (user, 2026-12-02).
    testWidgets("show every kind's period on the name's line", (tester) async {
      await tester.pumpWidget(kinds(PoaDocumentType.utilityBill));
      expect(find.byType(PoaPeriodMark), findsNWidgets(2));
      final name = tester.getRect(find.text('Utility bill'));
      final period = tester.getRect(find.text('3 months').first);
      expect((period.center.dy - name.center.dy).abs(), lessThan(6));
      expect(period.left, greaterThan(name.right));
    });
  });

  group('the ways in', () {
    testWidgets('are two tiles side by side: the camera filled, the file on the soft surface', (tester) async {
      await tester.pumpWidget(_host(PoaUploadActions(
        capture: PoaCapture.both,
        uploading: false,
        onCamera: () {},
        onFile: () {},
      )));
      final camera = tester.getRect(find.text('Take a photo'));
      final file = tester.getRect(find.text('Upload a file'));
      // Side by side: the file to the right, the two on one band.
      expect(file.left, greaterThan(camera.right));
      expect(file.top, lessThan(camera.bottom + 40));
      expect(camera.top, lessThan(file.bottom + 40));
      final fills = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color)
          .toList();
      expect(fills, contains(UiColorScheme.light.primary));
      expect(fills, contains(UiColorScheme.light.surfaceSoft));
      expect(_read('screens/proof_of_address_parts.dart'), contains('HapticFeedback.lightImpact();'));
    });
  });

  group('the uploaded card', () {
    testWidgets('is a soft card with Replace and Remove as its foot, Remove in the error colour', (tester) async {
      await tester.pumpWidget(_host(PoaUploadedCard(
        fileName: 'bill.pdf',
        typeLabel: 'Utility bill',
        previewBytes: null,
        isPdf: true,
        onReplace: () {},
        onRemove: () {},
      )));
      final replace = tester.getRect(find.text('Replace'));
      final remove = tester.getRect(find.text('Remove'));
      expect((replace.center.dy - remove.center.dy).abs(), lessThan(1));
      expect(replace.top, greaterThan(tester.getRect(find.text('Utility bill')).bottom));
      expect(tester.widget<Text>(find.text('Remove')).style!.color, UiColors.error);
      expect(find.byType(VerticalDivider), findsOneWidget);
    });
  });

  // Separate cards, big glyphs, no chevron, and a haptic on the tap (user,
  // 2026-12-02).
  group('the ID list', () {
    test('keeps separate soft cards with big glyphs in the brand colour, a ring when chosen, a haptic', () {
      final screen = _read('screens/id_type_screen.dart');
      expect(screen, contains('HapticFeedback.lightImpact();'));
      expect(screen, contains('colors.surfaceSoft'));
      expect(screen, contains('padding: const EdgeInsets.only(bottom: 12)'));
      expect(screen, contains('width: 1.5'));
      expect(screen, isNot(contains('UiIcons.chevronRight')));
      expect(screen, isNot(contains('boxShadow')));
      expect(screen, contains('text.heading3'));
    });
  });
}
