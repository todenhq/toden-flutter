import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';

// The grouped card inside a bottom sheet runs to the sheet's edges (user,
// 2026-12-11): the sheet body's padding is no longer applied twice. Mirrors
// the React Native SDK's __tests__/sheetBleed.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

const double _width = 374;

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: _width, child: child),
        ),
      ),
    );

/// The card's soft surface, as laid out.
Rect _cardRect(WidgetTester tester) => tester.getRect(
    find.descendant(of: find.byType(SheetCard), matching: find.byType(ColoredBox)).first);

List<Widget> _rows({VoidCallback? onFirst, VoidCallback? onSecond}) => [
      SheetRow(first: true, icon: UiIcons.camera, title: 'Back camera', onTap: onFirst),
      SheetRow(first: false, icon: UiIcons.camera, title: 'Front camera', onTap: onSecond),
    ];

void main() {
  group('the grouped card in a sheet body', () {
    testWidgets('spans the sheet from edge to edge with square sides', (tester) async {
      await tester.pumpWidget(_host(SheetBodyPadding(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [const Text('Select camera'), SheetCard(children: _rows())],
        ),
      )));
      final card = _cardRect(tester);
      expect(card.left, 0);
      expect(card.width, _width);
      expect(find.descendant(of: find.byType(SheetCard), matching: find.byType(ClipRRect)), findsNothing);
      // The rule between the rows runs the full width too.
      expect(tester.getRect(find.byType(SheetHairline)).width, _width);
    });

    testWidgets("puts each row's leading tile at the body's padding, under the title", (tester) async {
      await tester.pumpWidget(_host(SheetBodyPadding(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [const Text('Select camera'), SheetCard(children: _rows())],
        ),
      )));
      final tiles = tester.getRect(find.byType(SheetTile).first);
      expect(tiles.left, kSheetBodyInset);
      expect(tester.getRect(find.text('Select camera')).left, kSheetBodyInset);
      // The row's height is unchanged: 16 above and below a 40pt tile.
      expect(tester.getRect(find.byType(SheetRow).first).height, 40 + 2 * UiSpacing.md);
    });

    testWidgets("takes a tap in the body's side padding on the row there, and nothing else there", (tester) async {
      var first = 0;
      var second = 0;
      var button = 0;
      await tester.pumpWidget(_host(SheetBodyPadding(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetCard(children: _rows(onFirst: () => first++, onSecond: () => second++)),
            const SizedBox(height: 8),
            TextButton(onPressed: () => button++, child: const Text('Cancel')),
          ],
        ),
      )));
      final firstRow = tester.getRect(find.byType(SheetRow).first);
      final secondRow = tester.getRect(find.byType(SheetRow).last);
      await tester.tapAt(Offset(4, firstRow.center.dy));
      await tester.tapAt(Offset(_width - 4, secondRow.center.dy));
      expect(first, 1);
      expect(second, 1);
      // A tap beside the button, in the padding, is not the button's.
      await tester.tapAt(Offset(4, tester.getCenter(find.text('Cancel')).dy));
      expect(button, 0);
    });

    testWidgets('runs to the edges inside a scroll view as well', (tester) async {
      await tester.pumpWidget(_host(SingleChildScrollView(
        child: SheetBodyPadding(child: SheetCard(children: _rows())),
      )));
      final card = _cardRect(tester);
      expect(card.left, 0);
      expect(card.width, _width);
    });

    testWidgets("is as wide as the house sheet's panel", (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showUiSheet<void>(
                  context,
                  title: 'Select camera',
                  builder: (_) => SheetBodyPadding(child: SheetCard(children: _rows())),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.ancestor(of: find.byType(SheetCard), matching: find.byType(Material)).first);
      final card = _cardRect(tester);
      expect(card.left, panel.left);
      expect(card.width, panel.width);
      expect(tester.getRect(find.byType(SheetTile).first).left - panel.left, kSheetBodyInset);
    });
  });

  group('the grouped card on a screen', () {
    testWidgets('keeps its corner, its inset and its 16pt rows', (tester) async {
      await tester.pumpWidget(_host(Padding(
        padding: const EdgeInsets.symmetric(horizontal: UiSpacing.lg),
        child: SheetCard(children: _rows()),
      )));
      final card = _cardRect(tester);
      expect(card.left, UiSpacing.lg);
      expect(card.width, _width - 2 * UiSpacing.lg);
      final clip = tester.widget<ClipRRect>(
          find.descendant(of: find.byType(SheetCard), matching: find.byType(ClipRRect)).first);
      expect(clip.borderRadius, BorderRadius.circular(UiRadius.lg));
      expect(tester.getRect(find.byType(SheetTile).first).left, UiSpacing.lg + UiSpacing.md);
    });
  });

  // Every sheet with a grouped card sits it in a SheetBodyPadding.
  for (final rel in const [
    'widgets/camera_chooser.dart',
    'widgets/media_source_sheet.dart',
    'widgets/sample_document_action.dart',
    'screens/proof_of_address_accepted.dart',
    'screens/address/saved_address_sheet_body.dart',
    'screens/address/save_address_sheet.dart',
  ]) {
    test('$rel gives its card the body padding', () {
      final source = _read(rel);
      expect(source, contains('SheetBodyPadding('));
      expect(source, isNot(contains('padding: kSheetBodyPadding')));
    });
  }
}
