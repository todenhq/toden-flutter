import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';
import 'package:toden_flutter/src/widgets/supporting_document_parts.dart';
import 'icon_finder.dart';

// Supporting documents drawn as the chip intro is (user, 2026-12-02). Mirrors
// the React Native SDK's __tests__/supportingDocumentsRedesign.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  test('is a soft card with no border, the reads label in sentence case', () {
    final card = _read('screens/supporting_document_card.dart');
    expect(card, contains('color: colors.surfaceSoft'));
    expect(card, contains('BorderRadius.circular(UiRadius.lg)'));
    expect(card, isNot(contains('border: Border.all(')));
    expect(_read('widgets/supporting_document_parts.dart'), isNot(contains('toUpperCase()')));
  });

  testWidgets('carries its place and its state on a round tile', (tester) async {
    await tester.pumpWidget(_host(const DocumentMarker(done: false, position: 2, total: 3)));
    expect(find.byType(SheetTile), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(findUiIcon(UiIcons.fileText), findsOneWidget);

    await tester.pumpWidget(_host(const DocumentMarker(done: true, position: 2, total: 3)));
    expect(find.text('2'), findsNothing);
    expect(findUiIcon(UiIcons.badgeCheck), findsOneWidget);

    // One document needs no number.
    await tester.pumpWidget(_host(const DocumentMarker(done: false, position: 1, total: 1)));
    expect(find.text('1'), findsNothing);
  });

  test('asks for the file on a soft surface, not a dashed outline', () {
    final slot = _read('screens/business_document_slot.dart');
    expect(slot, isNot(contains('DashedRoundedBorder')));
    expect(slot, contains('colors.primary.withValues(alpha: 0x24 / 255)'));
  });
}
