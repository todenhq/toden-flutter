import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/appearance_scheme.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/verification_config.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';
import 'package:toden_flutter/src/widgets/ui_select.dart';

// Every bottom sheet drawn as the chip intro is (user, 2026-12-02), from the
// shared pieces in widgets/sheet_parts.dart. Mirrors the React Native SDK's
// __tests__/sheetsRedesign.test.ts.

String _read(String rel) => File('lib/src/$rel').readAsStringSync();

Widget _host(void Function(BuildContext) open) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(onPressed: () => open(context), child: const Text('open')),
          ),
        ),
      ),
    );

double _fontSizeOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.fontSize!;

void main() {
  group('the bottom sheets', () {
    testWidgets('give a titled sheet the larger heading and its line in the softer text', (tester) async {
      await tester.pumpWidget(_host((context) => showUiSheet<void>(
            context,
            title: 'Sheet title',
            description: 'Why it is here',
            builder: (_) => const SizedBox(height: 120),
          )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(_fontSizeOf(tester, 'Sheet title'), 20);
      expect(_fontSizeOf(tester, 'Why it is here'), 14);
      expect(tester.widget<Text>(find.text('Why it is here')).style!.color, UiColorScheme.light.textSecondary);
    });

    testWidgets('keeps the classic header for a select', (tester) async {
      await tester.pumpWidget(_host((context) => showUiSheet<void>(
            context,
            title: 'Pick one',
            classicHeader: true,
            builder: (_) => const SizedBox(height: 120),
          )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(_fontSizeOf(tester, 'Pick one'), 16);
    });

    for (final (rel, piece) in const [
      ('widgets/media_source_sheet.dart', 'SheetCard('),
      ('widgets/leave_confirm_sheet.dart', 'SheetIntro('),
      ('widgets/keep_links_sheet.dart', 'SheetNote('),
      ('screens/proof_of_address_accepted.dart', 'SheetCard('),
      ('screens/address/address_book_parts.dart', 'SheetIntro('),
      ('screens/address/saved_address_sheet_body.dart', 'SheetNote('),
    ]) {
      test('$rel is drawn from the shared pieces', () {
        expect(_read(rel), contains(piece));
      });
    }

    test('labels the address form sections in sentence case, not capitals', () {
      expect(_read('screens/address/address_detail_fields.dart'), isNot(contains('title.toUpperCase()')));
    });

    test('draws the media sources without a chevron, and the calendar on the soft card', () {
      expect(_read('widgets/media_source_sheet.dart'), isNot(contains('chevronRight')));
      expect(_read('widgets/themed_sheet.dart'), contains('color: colors.surfaceSoft'));
    });

    test('opens the wrong-country sheet left-aligned, its comparison on the soft card', () {
      final sheet = _read('widgets/wrong_country_sheet.dart');
      expect(sheet, isNot(contains('TextAlign.center,\n              style: text.heading2')));
      expect(sheet, contains('color: colors.surfaceSoft'));
    });

    // The selects keep their own style, search and header included.
    test('leaves the selects as they were', () {
      for (final rel in ['widgets/ui_select.dart', 'widgets/dial_code_picker.dart']) {
        expect(_read(rel), isNot(contains('sheet_parts.dart')), reason: rel);
        expect(_read(rel), contains('classicHeader: true'), reason: rel);
      }
    });

    // The select drawn as the country picker (user, 2026-12-02).
    testWidgets("draws the select's options as the country picker's: 56pt, filled not ticked", (tester) async {
      String? value = 'b';
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [UiColorScheme.light]),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => UiSelect<String>(
              value: value,
              searchable: true,
              options: const [
                UiSelectOption(value: 'a', label: 'Alpha'),
                UiSelectOption(value: 'b', label: 'Bravo'),
              ],
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Bravo'));
      await tester.pumpAndSettle();
      final alpha = tester.getSize(find.ancestor(of: find.text('Alpha'), matching: find.byType(InkWell)).first);
      expect(alpha.height, greaterThanOrEqualTo(56));
      final chosen = tester.widget<Material>(
        find.ancestor(of: find.text('Bravo').last, matching: find.byType(Material)).first,
      );
      expect(chosen.color, UiColorScheme.light.backgroundSecondary);
      expect(_read('widgets/ui_select.dart'), isNot(contains('UiIcons.check,')));
      expect(find.byType(OutlineInputBorder), findsNothing);
    });
  });

  // No corner rounder than the workflow's own (user, 2026-12-02); circles and
  // the sheets' own corners excepted.
  group('the corner scale', () {
    tearDown(() => UiRadius.applyScale(null));

    test('stops the larger rungs at the workflow radius, leaving circles alone', () {
      UiRadius.applyScale(6);
      expect(UiRadius.sm, 6);
      expect([UiRadius.md, UiRadius.lg, UiRadius.xl], [6, 6, 6]);
      expect(UiRadius.xs, lessThan(6));
      expect(UiRadius.full, 999);
      UiRadius.applyScale(null);
      expect([UiRadius.sm, UiRadius.md, UiRadius.lg, UiRadius.xl], [12, 12, 12, 12]);
    });

    test('draws the consent emblem, its journey card and the street view frame at the workflow radius', () {
      expect(_read('screens/consent_emblem.dart'), contains('BorderRadius.circular(UiRadius.sm)'));
      expect(_read('screens/consent_journey.dart'), contains('BorderRadius.circular(UiRadius.sm)'));
      final street = _read('screens/address/street_view_chrome.dart');
      expect(street, contains('BorderRadius.circular(UiRadius.sm)'));
      expect(street, isNot(contains('Radius.circular(16)')));
    });

    test("keeps the sheet's own corner on the display's curve", () {
      expect(_read('widgets/themed_sheet.dart'), contains('double myazaSheetRadius('));
      expect(_read('widgets/themed_sheet.dart'), contains('BorderRadius.circular(myazaSheetRadius(sheetContext))'));
    });
  });

  // The soft cards show on a white page (user, 2026-12-02).
  group('the soft card colour', () {
    test('is a shade darker than the secondary surface on a light theme, and that surface on a dark one', () {
      const light = UiColorScheme.light;
      expect(light.surfaceSoft, isNot(light.backgroundSecondary));
      expect(light.surfaceSoft.r, lessThan(light.backgroundSecondary.r));
      const dark = UiColorScheme.dark;
      expect(dark.surfaceSoft, dark.backgroundSecondary);
    });

    test("follows an org's own surface", () {
      final org = applyAppearance(
        UiColorScheme.light,
        const VerificationAppearance(surfaceColor: Color(0xFFF4F3FA)),
      );
      expect(org.surfaceSoft, isNot(const Color(0xFFF4F3FA)));
      expect(org.surfaceSoft, Color.alphaBlend(org.primary.withValues(alpha: 0.05), const Color(0xFFF4F3FA)));
    });

    // A darker shade of the flow's colour, never a grey.
    test('leans toward the brand colour, not toward grey', () {
      final shade = UiColorScheme.light.surfaceSoft;
      expect(shade.b, greaterThan(shade.r));
      expect(shade.b, greaterThan(shade.g));
    });
  });
}
