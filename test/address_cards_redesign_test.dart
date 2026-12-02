import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/address_book.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/screens/address/address_book_parts.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';

// The address screens drawn as the chip intro is (user, 2026-12-02): the hero
// in soft rings, one soft grouped card with round tinted tiles and hairlines.
// Mirrors the React Native SDK's __tests__/addressCardsRedesign.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

void main() {
  test('the address intro numbers its three steps on their tiles', () {
    expect(_read('screens/address/address_intro_gate.dart'), contains('AskReasons(reasons: _steps(t), numbered: true)'));
    expect(_read('widgets/background_ask_parts.dart'), contains('SheetNumberBadge(number: i + 1)'));
    // The pill and the stage labels are gone, kept as not shown for the
    // shared texts contract.
    expect(_read('screens/address/address_intro_gate.dart'), isNot(contains("'address.intro.badge'")));
    // Out of the shared contract entirely (2026-12-02): no longer offered.
    expect(_read('i18n/customisable_texts.dart'), isNot(contains("'address.intro.step1.stage'")));
  });

  group('the saved address sheet', () {
    test('opens with the hero in its rings, left-aligned', () {
      final parts = _read('screens/address/address_book_parts.dart');
      expect(parts, contains('SheetIntro(icon: icon, title: title, description: description)'));
      expect(parts, isNot(contains('TextAlign.center')));
    });

    testWidgets('puts the addresses in one soft card, the radio at the end', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: SavedAddressList(
            addresses: const [
              SavedAddress(entryId: 'a', label: '1 High Street'),
              SavedAddress(entryId: 'b', label: '2 Low Road'),
            ],
            selected: 'b',
            onSelect: (_) {},
          ),
        ),
      ));
      expect(find.byType(SheetCard), findsOneWidget);
      expect(find.byType(SheetHairline), findsOneWidget);
      expect(tester.widgetList<SheetRadio>(find.byType(SheetRadio)).map((r) => r.on), [false, true]);
    });
  });

  test("the success screen's address check is the soft grouped card, its steps keeping when each happens, the first done", () {
    final card = _read('widgets/presence_blocks.dart');
    expect(card, contains('AskReasons('));
    expect(card, contains("stage: t('address.presence.step\$n.stage')"));
    expect(card, contains('done: n == 1'));
    expect(card, isNot(contains('toUpperCase')));
    expect(card, contains('const _LiveDot()'));
  });
}
