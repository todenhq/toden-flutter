import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/widgets/card_turn.dart';
import 'package:toden_flutter/src/widgets/document_card.dart';
import 'package:toden_flutter/src/widgets/document_review.dart';
import 'package:toden_flutter/src/widgets/document_viewer.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/side_tabs.dart';

import 'icon_finder.dart';

// ─── Two-sided review ─────────────────────────────────────────────────────────
//
// The complaint this screen once had: the back image and the Continue button
// both fell below the fold on a phone, and people did not realise there was
// anything left to do. Continue is pinned now, and the review shows ONE card
// with a Front / Back tab that turns it over (user, 2026-12-09). So the
// properties worth pinning: one card, wide; the action on screen; the tab
// turning the card to the side asked for; the retake and the viewer following
// the side shown; a side with a problem flagged and shown first.

/// A 1×1 PNG. Image.memory needs real bytes; nothing here inspects the pixels.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// The back's own bytes, so which side the card shows can be told apart.
final _backPng = Uint8List.fromList(_png);

Widget _host(Widget child, {Size size = const Size(390, 640)}) => MaterialApp(
      home: Scaffold(
        body: SizedBox(width: size.width, height: size.height, child: child),
      ),
    );

DocumentReview _review({
  bool twoSided = true,
  bool isBusy = false,
  VoidCallback? onRetakeFront,
  VoidCallback? onRetakeBack,
  Set<String> problemSides = const {},
}) =>
    DocumentReview(
      front: _png,
      back: twoSided ? _backPng : null,
      aspect: 1.586,
      isBusy: isBusy,
      onRetakeFront: onRetakeFront ?? () {},
      onRetakeBack: onRetakeBack ?? () {},
      problemSides: problemSides,
      footer: const Text('CONTINUE'),
    );

/// The bytes of the picture the card shows now.
Uint8List _shown(WidgetTester tester) {
  final image = tester.widget<Image>(find.descendant(
      of: find.byKey(kDocumentReviewCardKey), matching: find.byType(Image)));
  final provider = image.image;
  final inner = provider is ResizeImage ? provider.imageProvider : provider;
  return (inner as MemoryImage).bytes;
}

/// The card's turn-over transform.
Matrix4 _turn(WidgetTester tester) => tester
    .widget<Transform>(find
        .descendant(of: find.byType(CardTurn), matching: find.byType(Transform))
        .first)
    .transform;

void main() {
  testWidgets('one card, at the width of the column, not two stacked',
      (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();

    expect(find.byType(DocumentCard), findsOneWidget);
    final card = tester.getRect(find.byKey(kDocumentReviewCardKey));
    final footer = tester.getRect(find.byKey(kDocumentReviewFooterKey));
    expect(card.width, greaterThan(390 * 0.9),
        reason: 'the card is wide enough to read');
    expect(card.bottom, lessThanOrEqualTo(footer.top),
        reason: 'the card is in view without scrolling');
  });

  testWidgets("Retake draws the React Native SDK's refresh glyph, 14 points",
      (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    final icon = findUiIcon(UiIcons.refreshCw);
    expect(icon, findsOneWidget);
    expect(tester.widget<UiIcon>(icon).size, 14);
  });

  testWidgets('the Front / Back tab sits above the card', (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    final tab = tester.getRect(find.byType(SideTabs));
    final card = tester.getRect(find.byKey(kDocumentReviewCardKey));
    expect(tab.bottom, lessThanOrEqualTo(card.top));
    expect(find.byKey(kDocumentReviewFrontKey), findsOneWidget);
    expect(find.byKey(kDocumentReviewBackKey), findsOneWidget);
  });

  testWidgets('tapping Back turns the card over to the back', (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    expect(identical(_shown(tester), _png), isTrue);

    await tester.tap(find.byKey(kDocumentReviewBackKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_turn(tester).entry(0, 2), isNot(closeTo(0, 1e-3)),
        reason: 'it turns, it does not cut');
    expect(identical(_shown(tester), _png), isTrue,
        reason: 'the front until the card is edge on');

    await tester.pumpAndSettle();
    expect(identical(_shown(tester), _backPng), isTrue);
    expect(_turn(tester).entry(0, 2), closeTo(0, 1e-9));
    expect(find.bySemanticsLabel('View the back larger'), findsOneWidget);

    await tester.tap(find.byKey(kDocumentReviewFrontKey));
    await tester.pumpAndSettle();
    expect(identical(_shown(tester), _png), isTrue);
    expect(find.bySemanticsLabel('View the front larger'), findsOneWidget);
  });

  testWidgets('a sideways swipe on the card turns it too', (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    await tester.fling(
        find.byKey(kDocumentReviewCardKey), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(identical(_shown(tester), _backPng), isTrue);
    await tester.fling(
        find.byKey(kDocumentReviewCardKey), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(identical(_shown(tester), _png), isTrue);
  });

  testWidgets('a flick turns the card the way the finger goes', (tester) async {
    Future<double> slant(TextDirection dir, Offset by) async {
      await tester.pumpWidget(_host(
          Directionality(textDirection: dir, child: _review()),
          size: const Size(390, 640)));
      await tester.pump();
      await tester.fling(find.byKey(kDocumentReviewCardKey), by, 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final angle = _turn(tester).entry(0, 2);
      await tester.pumpAndSettle();
      expect(identical(_shown(tester), _backPng), isTrue,
          reason: 'the flick towards the start of the line shows the back');
      await tester.pumpWidget(const SizedBox());
      return angle;
    }

    final ltrLeft = await slant(TextDirection.ltr, const Offset(-200, 0));
    final rtlRight = await slant(TextDirection.rtl, const Offset(200, 0));
    expect(ltrLeft, isNot(closeTo(0, 1e-3)));
    expect(rtlRight.sign, -ltrLeft.sign,
        reason:
            'the finger went the other way, so the card turns the other way');
  });

  testWidgets('the retake under the card retakes the side shown, and says so',
      (tester) async {
    var front = 0, back = 0;
    await tester.pumpWidget(_host(_review(
      onRetakeFront: () => front++,
      onRetakeBack: () => back++,
    )));
    await tester.pump();
    expect(find.text('Retake front'), findsOneWidget);

    await tester.tap(find.byKey(kDocumentReviewBackKey));
    await tester.pumpAndSettle();
    expect(find.text('Retake back'), findsOneWidget);
    await tester.tap(find.byKey(kDocumentReviewRetakeKey));
    await tester.pumpAndSettle();
    expect((front, back), (0, 1));
  });

  testWidgets('a side with a problem has a dot, and the card opens on it',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(_review(problemSides: {'back'})));
    await tester.pump();
    expect(identical(_shown(tester), _backPng), isTrue);
    expect(find.text('Retake back'), findsOneWidget);
    final dots = find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color == kSideTabsWarning);
    expect(dots, findsOneWidget);
    expect(
        tester.getRect(dots).left,
        greaterThan(
            tester.getRect(find.byKey(kDocumentReviewFrontKey)).right - 1),
        reason: 'on the Back tab');
    expect(
        tester.getSemantics(find.byKey(kDocumentReviewBackKey)),
        matchesSemantics(
          label: 'Back, needs a new photo',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ));
    handle.dispose();
  });

  testWidgets('a problem found after the review opened turns the card to it',
      (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    expect(identical(_shown(tester), _png), isTrue);
    await tester.pumpWidget(_host(_review(problemSides: {'back'})));
    await tester.pumpAndSettle();
    expect(identical(_shown(tester), _backPng), isTrue);
  });

  testWidgets('the action stays on screen with both sides captured',
      (tester) async {
    // A short phone — the case that produced the original complaint.
    await tester.pumpWidget(_host(_review(), size: const Size(360, 560)));
    await tester.pump();

    final footer = tester.getRect(find.byKey(kDocumentReviewFooterKey));
    expect(footer.bottom, lessThanOrEqualTo(560),
        reason: 'Continue must never require scrolling to find');
    expect(find.text('CONTINUE'), findsOneWidget);
  });

  testWidgets('the action clears the home indicator', (tester) async {
    // The sheet's full-viewport branch pads left/right/top only, so a footer
    // that does not carry its own bottom inset lands ON the home indicator —
    // which is exactly how it first shipped.
    const inset = 34.0; // a modern iPhone's bottom safe area
    tester.view.viewPadding = const FakeViewPadding(bottom: inset * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_review(), size: const Size(390, 800)));
    await tester.pump();

    final footer = tester.getRect(find.byKey(kDocumentReviewFooterKey));
    final button = tester.getRect(find.text('CONTINUE'));
    expect(footer.bottom - button.bottom, greaterThanOrEqualTo(inset),
        reason: 'the button must sit clear of the indicator, not on it');
  });

  testWidgets('says both sides were captured', (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    expect(find.text('Both sides captured'), findsOneWidget);
  });

  testWidgets('a single-sided document keeps its caption, and no tab',
      (tester) async {
    await tester.pumpWidget(_host(_review(twoSided: false)));
    await tester.pump();
    expect(find.text('Photo captured'), findsOneWidget);
    expect(find.byType(SideTabs), findsNothing);
    expect(find.byType(CardTurn), findsNothing);
    final label = tester.getRect(find.text('Front'));
    final card = tester.getRect(find.byKey(kDocumentReviewCardKey));
    expect(label.bottom, lessThanOrEqualTo(card.top));
    expect(find.text('Retake'), findsOneWidget);
  });

  testWidgets('tapping the card opens the viewer on the side shown',
      (tester) async {
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    await tester.tap(find.byKey(kDocumentReviewBackKey));
    await tester.pumpAndSettle();

    expect(find.byType(DocumentViewer), findsNothing);
    await tester.tap(find.byKey(kDocumentReviewCardKey));
    await tester.pumpAndSettle();

    final viewer = find.byKey(kDocumentReviewZoomKey);
    expect(viewer, findsOneWidget);
    expect(find.descendant(of: viewer, matching: find.text('Retake back')),
        findsOneWidget);
    // The tab names both sides; the title is the side opened.
    expect(find.descendant(of: viewer, matching: find.text('Front')),
        findsOneWidget);
    expect(find.descendant(of: viewer, matching: find.text('Back')),
        findsNWidgets(2));
  });

  testWidgets('retaking from the viewer closes it and retakes', (tester) async {
    var retookBack = false;
    await tester.pumpWidget(
      _host(_review(onRetakeBack: () => retookBack = true)),
    );
    await tester.pump();

    await tester.tap(find.byKey(kDocumentReviewBackKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(kDocumentReviewCardKey));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byKey(kDocumentReviewZoomKey),
        matching: find.text('Retake back')));
    await tester.pumpAndSettle();

    expect(retookBack, isTrue);
    expect(find.byType(DocumentViewer), findsNothing,
        reason: 'the viewer closes before the camera reopens');
  });

  testWidgets('the viewer is opaque and offers a way out', (tester) async {
    // It first tinted the theme background at 97% opacity, which on the dark
    // theme is nearly the colour behind it — tapping a photo looked like it did
    // nothing at all.
    await tester.pumpWidget(_host(_review()));
    await tester.pump();
    await tester.tap(find.byKey(kDocumentReviewCardKey));
    await tester.pumpAndSettle();

    final stage = tester.widget<Material>(find
        .descendant(
            of: find.byType(DocumentViewer), matching: find.byType(Material))
        .first);
    expect(stage.color!.a, greaterThan(0.9),
        reason: 'the viewer must read as a new layer, not a tint');

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing);
  });

  testWidgets('uploading disables retake', (tester) async {
    await tester.pumpWidget(_host(_review(isBusy: true)));
    await tester.pump();

    // Matched by PREDICATE, not `find.byType(TextButton)`: that finder compares
    // the EXACT runtime type, and `TextButton.icon` builds a private
    // `_TextButtonWithIcon` SUBCLASS on Flutter 3.27 — the declared floor, and
    // the version CI runs — while newer Flutter returns a plain TextButton. So
    // the byType form matched the buttons locally and matched NOTHING on 3.27,
    // which is why this test passed on every dev machine and failed the moment
    // CI started running the suite. ButtonStyleButton is the shared base class,
    // so the predicate holds on both.
    final buttons = tester.widgetList<ButtonStyleButton>(
      find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(buttons.isNotEmpty, isTrue,
        reason: 'the retake control must be in the tree to be disabled');
    expect(buttons.every((b) => b.onPressed == null), isTrue,
        reason: 'a retake mid-upload would race the upload it is replacing');
  });

  testWidgets('the card sits at the top, not floating mid-screen',
      (tester) async {
    await tester.pumpWidget(_host(_review(), size: const Size(390, 900)));
    await tester.pump();

    final card = tester.getRect(find.byKey(kDocumentReviewCardKey));
    expect(card.top, lessThan(250),
        reason: 'the photo is what the user checks first');
  });
}
