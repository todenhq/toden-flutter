import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/document_viewer_geometry.dart';
import 'package:toden_flutter/src/widgets/card_turn.dart';
import 'package:toden_flutter/src/widgets/document_card.dart';
import 'package:toden_flutter/src/widgets/document_viewer.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/immersive_glass.dart';
import 'package:toden_flutter/src/widgets/side_tabs.dart';

import 'icon_finder.dart';

// ─── The document viewer, and the card that opens it ─────────────────────────
//
// Zoom by the buttons and a double tap, turn a quarter at a time (on screen
// only), swipe down to close, switch sides; the card names what a tap does
// and passes its light only when motion is allowed.

/// A 1×1 PNG. Nothing here inspects the pixels.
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

final _back = Uint8List.fromList(_png);

/// A screen with a button that opens the viewer, so closing it is a pop.
Widget _app({
  List<DocumentViewerPage>? pages,
  bool still = false,
}) =>
    MaterialApp(
      // Over the navigator, so the viewer's own route sees it too.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => openDocumentViewer(
                context,
                pages: pages ??
                    [
                      DocumentViewerPage(
                          label: 'Front', image: MemoryImage(_png)),
                    ],
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester tester,
    {List<DocumentViewerPage>? pages, bool still = false}) async {
  await tester.pumpWidget(_app(pages: pages, still: still));
  await tester.tap(find.text('OPEN'));
  await tester.pumpAndSettle();
  expect(find.byType(DocumentViewer), findsOneWidget);
}

double _scale(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value
    .getMaxScaleOnAxis();

/// The picture's turn: the Transform holding the sized picture (the first
/// one under the InteractiveViewer is its own zoom).
Transform _turn(WidgetTester tester) => tester.widget<Transform>(find
    .descendant(
        of: find.byType(InteractiveViewer),
        matching: find
            .byWidgetPredicate((w) => w is Transform && w.child is SizedBox))
    .first);

void main() {
  testWidgets('Zoom in and Zoom out step the scale, within the limits',
      (tester) async {
    await _open(tester);
    expect(_scale(tester), 1);

    await tester.tap(find.bySemanticsLabel('Zoom in'));
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(kViewerZoomStep, 1e-6));

    for (var i = 0; i < 6; i++) {
      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await tester.pumpAndSettle();
    }
    expect(_scale(tester), closeTo(kViewerMaxScale, 1e-6));

    await tester.tap(find.bySemanticsLabel('Fit to screen'));
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(1, 1e-6));
  });

  testWidgets('a double tap zooms in, and a second goes back to fit',
      (tester) async {
    await _open(tester);
    final centre = tester.getCenter(find.byType(InteractiveViewer));

    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centre);
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(kViewerDoubleTapScale, 1e-6));

    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centre);
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(1, 1e-6));
  });

  testWidgets('Rotate turns the picture a quarter, on screen only',
      (tester) async {
    final image = MemoryImage(_png);
    await _open(tester,
        pages: [DocumentViewerPage(label: 'Front', image: image)]);
    expect(_turn(tester).transform.getRotation().entry(1, 0), closeTo(0, 1e-9));

    await tester.tap(find.bySemanticsLabel('Rotate'));
    await tester.pumpAndSettle();
    // A quarter turn clockwise: sin(90°) in the rotation.
    expect(_turn(tester).transform.getRotation().entry(1, 0),
        closeTo(math.sin(math.pi / 2), 1e-9));

    // The picture shown is the one given, untouched.
    final shown = tester.widget<Image>(find.descendant(
        of: find.byType(DocumentViewer), matching: find.byType(Image)));
    expect(identical(shown.image, image), isTrue);
  });

  testWidgets('a turn starts from fit, so the turned picture is seen whole',
      (tester) async {
    await _open(tester);
    await tester.tap(find.bySemanticsLabel('Zoom in'));
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(1));

    await tester.tap(find.bySemanticsLabel('Rotate'));
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(1, 1e-6));
  });

  testWidgets('a swipe down closes it', (tester) async {
    await _open(tester);
    await tester.drag(find.byType(InteractiveViewer), const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing);
  });

  testWidgets('a short drag springs back and stays open', (tester) async {
    await _open(tester);
    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(InteractiveViewer)));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsOneWidget);
  });

  testWidgets('Close, the system back and Escape all leave', (tester) async {
    await _open(tester);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing);

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing);

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing);
  });

  testWidgets('with two sides, the switch moves between them', (tester) async {
    await _open(tester, pages: [
      DocumentViewerPage(label: 'Front', image: MemoryImage(_png)),
      DocumentViewerPage(label: 'Back', image: MemoryImage(_back)),
    ]);
    // Title plus the switch's own.
    expect(find.text('Front'), findsNWidgets(2));
    expect(find.text('Back'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Back'), findsNWidgets(2));
    final shown = tester.widget<Image>(find.descendant(
        of: find.byType(DocumentViewer), matching: find.byType(Image)));
    expect(identical((shown.image as MemoryImage).bytes, _back), isTrue);
  });

  List<DocumentViewerPage> twoSides() => [
        DocumentViewerPage(label: 'Front', image: MemoryImage(_png)),
        DocumentViewerPage(label: 'Back', image: MemoryImage(_back)),
      ];

  /// The turn-over's transform: the one CardTurn draws round the stage.
  Matrix4 flip(WidgetTester tester) => tester
      .widget<Transform>(find
          .descendant(
              of: find.byType(CardTurn), matching: find.byType(Transform))
          .first)
      .transform;

  Uint8List shownBytes(WidgetTester tester) => (tester
          .widget<Image>(find.descendant(
              of: find.byType(DocumentViewer), matching: find.byType(Image)))
          .image as MemoryImage)
      .bytes;

  testWidgets('Close sits at the top right, the title centred', (tester) async {
    await _open(tester);
    final close = tester.getRect(find.bySemanticsLabel('Close'));
    final screen = tester.getRect(find.byType(DocumentViewer));
    expect(close.center.dx, greaterThan(screen.width * 0.75));
    expect(close.top, lessThan(screen.height * 0.2));
    expect(
        tester.getCenter(find.text('Front')).dx, closeTo(screen.width / 2, 1));
  });

  testWidgets('in a right-to-left language Close sits at the top left',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: DocumentViewer(pages: twoSides()),
      ),
    ));
    await tester.pumpAndSettle();
    final close = tester.getRect(find.bySemanticsLabel('Close'));
    expect(close.center.dx, lessThan(800 * 0.25));
  });

  testWidgets(
      'switching sides turns the picture over, the face changing edge on',
      (tester) async {
    await _open(tester, pages: twoSides());
    expect(flip(tester).entry(0, 2), closeTo(0, 1e-9),
        reason: 'square on at rest');

    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // A quarter of the way: the front, turning away.
    expect(flip(tester).entry(0, 2), isNot(closeTo(0, 1e-3)));
    expect(identical(shownBytes(tester), _png), isTrue);
    final leaving = flip(tester).entry(0, 2).sign;

    await tester.pumpAndSettle();
    expect(identical(shownBytes(tester), _back), isTrue);
    expect(flip(tester).entry(0, 2), closeTo(0, 1e-9));

    // And back the other way.
    await tester.tap(find.text('Front').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(flip(tester).entry(0, 2).sign, isNot(leaving),
        reason: 'back to front turns the other way');
    await tester.pumpAndSettle();
    expect(identical(shownBytes(tester), _png), isTrue);
  });

  testWidgets('a zoomed picture comes back to fit before it turns over',
      (tester) async {
    await _open(tester, pages: twoSides());
    await tester.tap(find.bySemanticsLabel('Zoom in'));
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(1));

    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(flip(tester).entry(0, 2), closeTo(0, 1e-9),
        reason: 'it does not turn while it is still zoomed');
    await tester.pumpAndSettle();
    expect(identical(shownBytes(tester), _back), isTrue);
    expect(_scale(tester), closeTo(1, 1e-6));
  });

  testWidgets('with reduced motion the sides fade, they do not turn',
      (tester) async {
    await _open(tester, pages: twoSides(), still: true);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(flip(tester).entry(0, 2), closeTo(0, 1e-9));
    final fading = tester.widget<Opacity>(find
        .descendant(of: find.byType(CardTurn), matching: find.byType(Opacity))
        .first);
    expect(fading.opacity, lessThan(1));
    await tester.pumpAndSettle();
    expect(identical(shownBytes(tester), _back), isTrue);
  });

  testWidgets("the side tab's pill slides, and says which side is shown",
      (tester) async {
    await _open(tester, pages: twoSides());
    final handle = tester.ensureSemantics();
    expect(tester.getSemantics(find.byType(SideTabs).last),
        matchesSemantics(label: 'Side of the document'));
    // The pill: the only FractionalTranslation in the tab.
    FractionalTranslation pill() => tester.widget(find.descendant(
        of: find.byType(SideTabs),
        matching: find.byType(FractionalTranslation)));
    expect(pill().translation.dx, 0);

    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pill().translation.dx, inExclusiveRange(0, 1),
        reason: 'it slides, it does not jump');
    await tester.pumpAndSettle();
    expect(pill().translation.dx, 1);
    handle.dispose();
  });

  // User, 2026-12-11: an uploaded page must be as large as the room allows,
  // not a small picture in a lot of black. At fit the picture is contained
  // in the whole stage: one side meets the stage's, the shape is kept.
  for (final (name, aspect, size) in [
    ('a portrait page', 88 / 114, const Size(390, 844)),
    ('a portrait page on a wide window', 88 / 114, const Size(1000, 820)),
    ('a landscape card', 1.586, const Size(390, 844)),
    ('a landscape card on a phone turned sideways', 1.586, const Size(844, 390)),
  ]) {
    testWidgets('at fit $name fills the stage, contained', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Bytes of its own, so no picture decoded by an earlier test lends
      // this one its 1:1 shape: the page's shape is the one given.
      await _open(tester, pages: [
        DocumentViewerPage(
            label: 'Document',
            image: MemoryImage(Uint8List.fromList(_png)),
            aspect: aspect),
      ]);
      final stage =
          tester.getRect(find.byKey(const ValueKey('kyc.viewer.stageClip')));
      final picture = tester.getRect(find.byType(Image));
      expect(picture.width / picture.height, closeTo(aspect, 1e-3));
      expect(picture.width, lessThanOrEqualTo(stage.width + 0.5));
      expect(picture.height, lessThanOrEqualTo(stage.height + 0.5));
      final fill = math.max(
          picture.width / stage.width, picture.height / stage.height);
      expect(fill, closeTo(1, 1e-3), reason: 'no margin inside the stage');
      expect(picture.center.dx, closeTo(stage.center.dx, 0.5));
      expect(picture.center.dy, closeTo(stage.center.dy, 0.5));
    });
  }

  testWidgets('a zoomed picture stays clipped to its stage, under no control',
      (tester) async {
    await _open(tester, pages: [
      DocumentViewerPage(
        label: 'Front',
        image: MemoryImage(_png),
        actionLabel: 'Retake front',
        onAction: () {},
      ),
    ]);
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await tester.pumpAndSettle();
    }
    expect(_scale(tester), closeTo(kViewerMaxScale, 1e-6));

    // The picture, zoomed, is far larger than the room it has...
    final stage = find.byKey(const ValueKey('kyc.viewer.stageClip'));
    final clip = tester.getRect(stage);
    final picture = tester.renderObject<RenderBox>(find.byType(Image));
    final drawn = MatrixUtils.transformRect(
        picture.getTransformTo(null), Offset.zero & picture.size);
    expect(drawn.height, greaterThan(clip.height));

    // ...and a hard-edged clip holds it there, between the title and tabs
    // above and the buttons below, which stay on top and tappable.
    expect(tester.widget<ClipRect>(stage).clipBehavior, Clip.hardEdge);
    for (final above in [find.text('Front'), find.bySemanticsLabel('Close')]) {
      expect(tester.getRect(above).bottom, lessThanOrEqualTo(clip.top),
          reason: '$above');
    }
    for (final below in [
      'Zoom out',
      'Zoom in',
      'Rotate',
      'Fit to screen',
      'Retake front',
    ]) {
      expect(tester.getRect(find.bySemanticsLabel(below)).top,
          greaterThanOrEqualTo(clip.bottom),
          reason: below);
    }
    await tester.tap(find.text('Retake front'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentViewer), findsNothing,
        reason: 'the button under a zoomed picture still takes the tap');
  });

  testWidgets(
      "draws the React Native SDK's glyphs: minus, plus, refresh, collapse, cancel",
      (tester) async {
    await _open(tester, pages: [
      DocumentViewerPage(
        label: 'Front',
        image: MemoryImage(_png),
        actionLabel: 'Retake front',
        onAction: () {},
      ),
    ]);
    expect(findUiIcon(UiIcons.x), findsOneWidget);
    expect(findUiIcon(UiIcons.minus), findsOneWidget);
    expect(findUiIcon(UiIcons.plus), findsOneWidget);
    expect(findUiIcon(UiIcons.minimize2), findsOneWidget);
    // Rotate, and the Retake under the buttons.
    expect(findUiIcon(UiIcons.refreshCw), findsNWidgets(2));
    final sizes = {
      for (final icon in [UiIcons.x, UiIcons.minus, UiIcons.minimize2])
        icon: tester.widget<UiIcon>(findUiIcon(icon)).size,
    };
    expect(sizes.values, [20, 22, 22]);
  });

  testWidgets("the glass tab is React Native's: white pill, black word",
      (tester) async {
    await _open(tester, pages: twoSides());
    final tabs = find.byType(SideTabs);
    final track = tester.widget<Container>(
        find.descendant(of: tabs, matching: find.byType(Container)).first);
    final trackShape = track.decoration! as ShapeDecoration;
    expect(trackShape.color, ImmersiveGlass.fill);
    expect(
        (trackShape.shape as StadiumBorder).side.color, ImmersiveGlass.border);
    final pill = tester.widget<DecoratedBox>(find.descendant(
        of: find.byType(FractionalTranslation),
        matching: find.byType(DecoratedBox)));
    expect((pill.decoration as ShapeDecoration).color, const Color(0xFFFFFFFF));
    expect(
        tester
            .widget<Text>(
                find.descendant(of: tabs, matching: find.text('Front')))
            .style!
            .color,
        const Color(0xFF000000));
    expect(
        tester
            .widget<Text>(
                find.descendant(of: tabs, matching: find.text('Back')))
            .style!
            .color,
        ImmersiveGlass.text);
    expect(
        tester
            .getSize(find.descendant(of: tabs, matching: find.text('Front')))
            .height,
        20);
    // A 44 segment, the 3 inset and the 1 hairline each side, as React Native.
    expect(tester.getSize(tabs).height, 44 + 2 * 3 + 2 * 1);
  });

  testWidgets('a page action closes the viewer, then runs', (tester) async {
    var retakes = 0;
    await _open(tester, pages: [
      DocumentViewerPage(
        label: 'Front',
        image: MemoryImage(_png),
        actionLabel: 'Retake front',
        onAction: () => retakes++,
      ),
    ]);
    await tester.tap(find.text('Retake front'));
    await tester.pumpAndSettle();
    expect(retakes, 1);
    expect(find.byType(DocumentViewer), findsNothing);
  });

  testWidgets('every control is a labelled button of a usable size',
      (tester) async {
    await _open(tester);
    for (final label in [
      'Close',
      'Zoom in',
      'Zoom out',
      'Rotate',
      'Fit to screen',
    ]) {
      final size = tester.getSize(find.bySemanticsLabel(label));
      expect(size.width, greaterThanOrEqualTo(44), reason: label);
      expect(size.height, greaterThanOrEqualTo(44), reason: label);
    }
  });

  group('the card', () {
    Widget card({bool still = false, VoidCallback? onOpen}) => MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: DocumentCard(
                    image: MemoryImage(_png),
                    aspect: 1.586,
                    semanticLabel: 'View the front larger',
                    onOpen: onOpen ?? () {},
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('is the document shape, inside its ring', (tester) async {
      await tester.pumpWidget(card());
      final ratio = tester.getSize(find.byType(AspectRatio));
      expect(ratio.width / ratio.height, closeTo(1.586, 0.01));
      expect(find.byType(CustomPaint), findsWidgets);
      await tester.pumpAndSettle();
    });

    testWidgets('a tap opens it, and says so to a screen reader',
        (tester) async {
      var opened = 0;
      await tester.pumpWidget(card(onOpen: () => opened++));
      await tester.tap(find.bySemanticsLabel('View the front larger'));
      expect(opened, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('passes its light once when motion is allowed', (tester) async {
      await tester.pumpWidget(card());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('and never with reduced motion', (tester) async {
      await tester.pumpWidget(card(still: true));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
