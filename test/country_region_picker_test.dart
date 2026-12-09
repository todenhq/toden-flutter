import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/widgets/country_flag.dart';
import 'package:toden_flutter/src/widgets/country_option_tile.dart';
import 'package:toden_flutter/src/widgets/country_region_picker.dart';
import 'package:toden_flutter/src/widgets/geo_badge.dart';

// ─── The picker pins the suggested countries ─────────────────────────────────
//
// The likely countries (config/id_country_suggestions.dart) sit at the very
// top, tagged, and nowhere else: a row that appeared twice would read as two
// countries. It is still subject to the
// search, so a query that excludes it drops the pin rather than keeping a row
// that does not match. Mirrors the web SDK's CountryRegionPicker.

Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: SizedBox(height: 600, child: child)),
    );

List<String> tileCodes(WidgetTester tester) =>
    tester.widgetList<CountryOptionTile>(find.byType(CountryOptionTile))
        .map((t) => t.code)
        .toList();

void main() {
  const codes = ['NG', 'GH', 'FR', 'US', 'KE', 'BR'];

  testWidgets('a country row is big enough for a thumb: a 44px ringed flag in a 76px row',
      (tester) async {
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      onSelect: (_) {},
    )));
    await tester.pump();

    final row = find.byType(CountryOptionTile).first;
    expect(tester.getSize(row).height, greaterThanOrEqualTo(76));
    final flag = find.descendant(of: row, matching: find.byType(UiFlagMark));
    expect(tester.widget<UiFlagMark>(flag).size, 44);
  });

  testWidgets('the geo country is first, tagged, and not repeated in its region',
      (tester) async {
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      suggested: const ['gh'],
      onSelect: (_) {},
    )));
    await tester.pump();

    final tiles = tileCodes(tester);
    expect(tiles.first, 'GH');
    expect(tiles.where((c) => c == 'GH').length, 1);
    expect(find.widgetWithText(GeoBadge, 'Suggested'), findsOneWidget);
    // Africa still lists the other two, alphabetically.
    expect(tiles.sublist(1, 3), ['KE', 'NG']);
  });

  testWidgets('a search that excludes the geo country drops the pin',
      (tester) async {
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      suggested: const ['GH'],
      onSelect: (_) {},
    )));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'fr');
    await tester.pump();

    expect(tileCodes(tester), ['FR']);
    expect(find.byType(GeoBadge), findsNothing);
  });

  testWidgets('a guess the workflow does not offer pins nothing', (tester) async {
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      suggested: const ['JP'],
      onSelect: (_) {},
    )));
    await tester.pump();

    expect(find.byType(GeoBadge), findsNothing);
    expect(tileCodes(tester).first, 'GH');
  });

  testWidgets('tapping the pinned row picks that country', (tester) async {
    String? picked;
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      suggested: const ['GH'],
      onSelect: (c) => picked = c,
    )));
    await tester.pump();
    await tester.tap(find.byType(CountryOptionTile).first);
    expect(picked, 'GH');
  });

  testWidgets('several suggestions sit on top in the order suggested, none picked',
      (tester) async {
    await tester.pumpWidget(host(CountryRegionPicker(
      codes: codes,
      selected: null,
      suggested: const ['NG', 'FR'],
      onSelect: (_) {},
    )));
    await tester.pump();

    final tiles = tileCodes(tester);
    expect(tiles.sublist(0, 2), ['NG', 'FR']);
    expect(tiles.where((c) => c == 'NG' || c == 'FR').length, 2);
    expect(find.widgetWithText(GeoBadge, 'Suggested'), findsNWidgets(2));
    expect(
      tester.widgetList<CountryOptionTile>(find.byType(CountryOptionTile)).where((t) => t.isSelected),
      isEmpty,
    );
  });
}
