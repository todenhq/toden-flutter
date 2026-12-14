import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/sheet_bar.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';

// The universal sheet header (all SDKs, user 2026-12-12): the iOS large-title
// sheet. The handle and the close sit in a pinned bar; the hero, the large
// title and its line scroll in the body under it; once the title has gone
// under the bar a compact title fades into the bar and a hairline shows.
// Mirrors the web SDK's sheet-pinned-bar.test.tsx and the RN SDK's
// sheetPinnedBar.test.ts.

Widget _host({bool disableAnimations = false}) => MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      // Above the navigator, so the sheet's own route reads it too.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showUiSheet<void>(
                  context,
                  isScrollControlled: true,
                  title: 'Test IDs',
                  description: 'Pick one to fill the field.',
                  heroIcon: UiIcons.flaskConical,
                  builder: (_) => const SingleChildScrollView(
                    child: SheetBodyPadding(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UiSheetLargeTitle(),
                          SizedBox(height: 2000, child: Text('rows')),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
      ),
    );

/// The sheet body's scroll view, dragged at its middle.
final _body = find.byType(SingleChildScrollView);

double _opacityOf(WidgetTester tester, Key key) => tester.widget<AnimatedOpacity>(find.byKey(key)).opacity;

Future<void> _openSheet(WidgetTester tester, {bool disableAnimations = false}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(disableAnimations: disableAnimations));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _scrollBody(WidgetTester tester, double by) async {
  await tester.drag(_body, Offset(0, -by));
  await tester.pumpAndSettle();
}

void main() {
  test('collapses once the title foot is under the bar foot', () {
    expect(sheetTitleCollapsed(140, 52), isFalse);
    expect(sheetTitleCollapsed(52, 52), isTrue);
    expect(sheetTitleCollapsed(-10, 52), isTrue);
    expect(sheetBarFade(disableAnimations: false), const Duration(milliseconds: 180));
    expect(sheetBarFade(disableAnimations: true), Duration.zero);
  });

  testWidgets('the close button stays in the pinned bar when the body scrolls', (tester) async {
    await _openSheet(tester);
    final closeBefore = tester.getRect(find.byType(UiSheetCloseButton));
    final handleBefore = tester.getRect(find.byKey(kUiSheetHandleKey));
    await _scrollBody(tester, 400);
    expect(tester.getRect(find.byType(UiSheetCloseButton)), closeBefore);
    expect(tester.getRect(find.byKey(kUiSheetHandleKey)), handleBefore);
    // The close is in the bar, above the body.
    expect(
      find.descendant(of: find.byKey(kUiSheetBarKey), matching: find.byType(UiSheetCloseButton)),
      findsOneWidget,
    );
  });

  testWidgets('the hero, the title and its line scroll with the body', (tester) async {
    await _openSheet(tester);
    final heroBefore = tester.getRect(find.byType(SheetHero));
    final barBottom = tester.getRect(find.byKey(kUiSheetBarKey)).bottom;
    // At the top the hero sits under the bar, not beside the close.
    expect(heroBefore.top, greaterThanOrEqualTo(barBottom));
    final titleBefore = tester.getRect(find.text('Test IDs').first);
    await tester.drag(_body, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(SheetHero)).top, lessThan(heroBefore.top));
    expect(tester.getRect(find.text('Test IDs').first).top, lessThan(titleBefore.top));
  });

  testWidgets('the compact title is hidden at the top and shown once the title has scrolled past', (tester) async {
    await _openSheet(tester);
    expect(_opacityOf(tester, kUiSheetCompactTitleKey), 0);
    await _scrollBody(tester, 400);
    expect(_opacityOf(tester, kUiSheetCompactTitleKey), 1);
    expect(
      find.descendant(of: find.byKey(kUiSheetCompactTitleKey), matching: find.text('Test IDs')),
      findsOneWidget,
    );
    // Scrolling back up reverses it.
    await tester.drag(_body, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, kUiSheetCompactTitleKey), 0);
  });

  testWidgets('the compact title is hidden from screen readers; the large title stays the header', (tester) async {
    final semantics = tester.ensureSemantics();
    await _openSheet(tester);
    await _scrollBody(tester, 400);
    expect(
      find.ancestor(of: find.byKey(kUiSheetCompactTitleKey), matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
    final headers = tester.semantics
        .simulatedAccessibilityTraversal()
        .where((node) => node.label == 'Test IDs')
        .toList();
    expect(headers, hasLength(1));
    expect(headers.single.getSemanticsData().flagsCollection.isHeader, isTrue);
    semantics.dispose();
  });

  testWidgets('the hairline shows only when collapsed', (tester) async {
    await _openSheet(tester);
    expect(_opacityOf(tester, kUiSheetHairlineKey), 0);
    await _scrollBody(tester, 400);
    expect(_opacityOf(tester, kUiSheetHairlineKey), 1);
  });

  testWidgets('reduced motion swaps the compact title and the hairline at once', (tester) async {
    await _openSheet(tester, disableAnimations: true);
    expect(tester.widget<AnimatedOpacity>(find.byKey(kUiSheetCompactTitleKey)).duration, Duration.zero);
    expect(tester.widget<AnimatedOpacity>(find.byKey(kUiSheetHairlineKey)).duration, Duration.zero);
    await _scrollBody(tester, 400);
    expect(_opacityOf(tester, kUiSheetCompactTitleKey), 1);
  });

  testWidgets('animates the swap over 180ms otherwise', (tester) async {
    await _openSheet(tester);
    expect(tester.widget<AnimatedOpacity>(find.byKey(kUiSheetCompactTitleKey)).duration, kUiSheetBarFade);
  });

  testWidgets('a titled sheet whose body does not place the title still shows it', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () => showUiSheet<void>(
              context,
              title: 'Plain',
              builder: (_) => const SizedBox(height: 120, child: Text('body')),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(UiSheetLargeTitle), matching: find.text('Plain')), findsOneWidget);
  });
}
