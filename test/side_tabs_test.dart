import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/side_tabs.dart';

// ─── The Front / Back tab on the page ────────────────────────────────────────
//
// Drawn as the React Native SDK's SegmentedTabs `surface` look (user,
// 2026-12-09: "that should be how the flutter should look like"): the
// secondary surface as the track, the pill in the background colour on a
// light theme and the border colour on a dark one, so a workflow's own border
// colour tints it; the strong label on the pill, the muted one off it; the
// workflow's corner on the track and three less on the pill; the warning dot.

Widget _host(UiColorScheme colors, {Set<int> flagged = const {}}) =>
    MaterialApp(
      theme: ThemeData(extensions: [colors]),
      home: Scaffold(
        // Unbounded height, as on the review and in the viewer.
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SideTabs(
              name: 'Side of the document',
              labels: const ['Front', 'Back'],
              selected: 0,
              onSelect: (_) {},
              flagged: flagged,
            ),
          ],
        ),
      ),
    );

ShapeDecoration _track(WidgetTester tester) => tester
    .widget<Container>(find
        .descendant(of: find.byType(SideTabs), matching: find.byType(Container))
        .first)
    .decoration! as ShapeDecoration;

ShapeDecoration _pill(WidgetTester tester) => tester
    .widget<DecoratedBox>(find
        .descendant(
            of: find.descendant(
                of: find.byType(SideTabs),
                matching: find.byType(FractionalTranslation)),
            matching: find.byType(DecoratedBox))
        .first)
    .decoration as ShapeDecoration;

Color? _label(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color;

void main() {
  testWidgets('light: a white pill on the secondary surface', (tester) async {
    const colors = UiColorScheme.light;
    await tester.pumpWidget(_host(colors));
    expect(_track(tester).color, colors.backgroundSecondary);
    expect(_pill(tester).color, colors.background);
    expect(_pill(tester).shadows, [kSideTabsPillShadow]);
    expect(_label(tester, 'Front'), colors.textDark);
    expect(_label(tester, 'Back'), colors.textMuted);
  });

  testWidgets("dark: the pill takes the workflow's border colour",
      (tester) async {
    const brand = Color(0xFF3B2F7A);
    final colors = UiColorScheme.dark.copyWith(border: brand);
    await tester.pumpWidget(_host(colors));
    expect(_track(tester).color, colors.backgroundSecondary);
    expect(_pill(tester).color, brand);
    expect(_label(tester, 'Front'), colors.textDark);
    expect(_label(tester, 'Back'), colors.textMuted);
  });

  testWidgets("the workflow's corner on the track, three less on the pill",
      (tester) async {
    await tester.pumpWidget(_host(UiColorScheme.light));
    final track = _track(tester).shape as RoundedRectangleBorder;
    final pill = _pill(tester).shape as RoundedRectangleBorder;
    expect(track.borderRadius, BorderRadius.circular(UiRadius.sm));
    expect(pill.borderRadius, BorderRadius.circular(UiRadius.sm - 3));
  });

  testWidgets('segments 36 high, as wide as each other, at least 88',
      (tester) async {
    await tester.pumpWidget(_host(UiColorScheme.light));
    final front = tester.getSize(find.text('Front'));
    expect(front.height, 20);
    final tabs = tester.getSize(find.byType(SideTabs));
    expect(tabs.height, 36 + 2 * 3);
    expect(tabs.width, greaterThanOrEqualTo(2 * 88 + 2 * 3));
    final style = tester.widget<Text>(find.text('Front')).style!;
    expect(style.fontSize, 14);
    expect(style.fontWeight, FontWeight.w600);
  });

  testWidgets('a flagged side carries a 6 point warning dot', (tester) async {
    await tester.pumpWidget(_host(UiColorScheme.light, flagged: {1}));
    final dot = find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color == kSideTabsWarning);
    expect(dot, findsOneWidget);
    expect(tester.getSize(dot), const Size(6, 6));
    expect(kSideTabsWarning, UiColors.warning);
  });
}
