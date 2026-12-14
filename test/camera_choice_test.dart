import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/camera_choice.dart';
import 'package:toden_flutter/src/config/immersive_layout.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/widgets/camera_chooser.dart';
import 'package:toden_flutter/src/widgets/icons/icons.dart';
import 'package:toden_flutter/src/widgets/immersive_controls.dart';
import 'package:toden_flutter/src/widgets/sheet_parts.dart';
import 'package:toden_flutter/src/widgets/themed_sheet.dart';

// The document camera's "Select camera" list (config/camera_choice.dart) and
// its button and sheet (widgets/camera_chooser.dart).

CameraDescription _cam(String name, CameraLensDirection direction,
        [CameraLensType type = CameraLensType.unknown]) =>
    CameraDescription(
        name: name,
        lensDirection: direction,
        sensorOrientation: 90,
        lensType: type);

/// A three-lens phone, in the plugin's order. The names are the platform's
/// ids, never shown.
final _proPhone = [
  _cam('id:front', CameraLensDirection.front, CameraLensType.wide),
  _cam('id:tele', CameraLensDirection.back, CameraLensType.telephoto),
  _cam('id:wide', CameraLensDirection.back, CameraLensType.wide),
  _cam('id:ultra', CameraLensDirection.back, CameraLensType.ultraWide),
];

const _t = defaultTextFn;

void main() {
  group('the camera list', () {
    test('names each camera in words, the main back camera first, the front last',
        () {
      expect(cameraOptions(_proPhone, _t), const [
        CameraOption(name: 'id:wide', label: 'Back camera'),
        CameraOption(name: 'id:ultra', label: 'Back ultra wide camera'),
        CameraOption(name: 'id:tele', label: 'Back telephoto camera'),
        CameraOption(name: 'id:front', label: 'Front camera'),
      ]);
    });

    test('numbers cameras that would read the same, when no lens type is known',
        () {
      final android = [
        _cam('0', CameraLensDirection.back),
        _cam('1', CameraLensDirection.front),
        _cam('2', CameraLensDirection.back),
      ];
      expect(cameraOptions(android, _t).map((o) => o.label),
          ['Back camera 1', 'Back camera 2', 'Front camera']);
    });

    test('names an external camera plainly', () {
      expect(cameraLabel(_cam('usb', CameraLensDirection.external), _t),
          'External camera');
    });

    test('offers a choice only with two cameras or more', () {
      expect(offersCameraChoice(cameraOptions(_proPhone, _t)), isTrue);
      expect(offersCameraChoice(cameraOptions(_proPhone.take(1).toList(), _t)),
          isFalse);
    });
  });

  group('the camera opened', () {
    tearDown(() => rememberCamera(null));

    test('is the chosen one while it is listed, else the first back camera', () {
      String? open(String? chosen) => cameraToOpen(_proPhone,
              chosenName: chosen, direction: CameraLensDirection.back)
          ?.name;
      expect(open('id:ultra'), 'id:ultra');
      expect(open('id:gone'), 'id:tele');
      expect(open(null), 'id:tele');
      expect(
          cameraToOpen(const [],
              chosenName: null, direction: CameraLensDirection.back),
          isNull);
    });

    test('is remembered for the rest of the session', () {
      expect(chosenCameraName(), isNull);
      rememberCamera('id:tele');
      expect(chosenCameraName(), 'id:tele');
    });
  });

  group('the top bar button', () {
    Widget bar({required CameraChoice choice, VoidCallback? onClose}) =>
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: kImmersiveTopBarHeight,
              child: ImmersiveTopBar(
                onBack: () {},
                country: null,
                documentLabel: 'Passport',
                isBack: false,
                onClose: onClose,
                cameraChoice: choice,
              ),
            ),
          ),
        );

    CameraChoice choiceOf(List<CameraDescription> cameras,
            {ValueChanged<String>? onChoose}) =>
        CameraChoice(
          options: cameraOptions(cameras, _t),
          currentName: 'id:wide',
          onChoose: onChoose ?? (_) {},
        );

    testWidgets('sits at the end of the bar, 44 across, named for what it does',
        (tester) async {
      await tester.pumpWidget(bar(choice: choiceOf(_proPhone)));
      final button = tester.getRect(find.byKey(kCameraChooserKey));
      expect(button.height, kImmersiveTopBarHeight);
      expect(button.width, kImmersiveTopBarHeight);
      expect(button.right, 390 - kImmersiveSideMargin);
      expect(find.bySemanticsLabel('Switch camera'), findsOneWidget);
    });

    testWidgets('is not drawn with one camera, nor beside photo mode’s close',
        (tester) async {
      await tester.pumpWidget(bar(choice: choiceOf(_proPhone.take(1).toList())));
      expect(find.byKey(kCameraChooserKey), findsNothing);
      await tester.pumpWidget(bar(choice: choiceOf(_proPhone), onClose: () {}));
      expect(find.byKey(kCameraChooserKey), findsNothing);
      expect(find.byKey(kImmersiveCloseKey), findsOneWidget);
    });

    testWidgets('opens "Select camera", marks the one in use and switches on a pick',
        (tester) async {
      String? picked;
      await tester.pumpWidget(
          bar(choice: choiceOf(_proPhone, onChoose: (n) => picked = n)));
      await tester.tap(find.byKey(kCameraChooserKey));
      await tester.pumpAndSettle();
      expect(find.text('Select camera'), findsOneWidget);
      expect(find.text('In use'), findsOneWidget);
      await tester.tap(find.text('Back ultra wide camera'));
      await tester.pumpAndSettle();
      expect(picked, 'id:ultra');
      expect(find.text('Select camera'), findsNothing);
    });

    testWidgets(
        'the sheet opens as the others do: the switch glyph in its rings, the '
        'close in the pinned bar, the title under them', (tester) async {
      await tester.pumpWidget(bar(choice: choiceOf(_proPhone)));
      await tester.tap(find.byKey(kCameraChooserKey));
      await tester.pumpAndSettle();

      final hero = find.byType(SheetHero);
      expect(hero, findsOneWidget);
      expect(tester.widget<SheetHero>(hero).icon, UiIcons.switchCamera);
      final heroBox = tester.getRect(hero);
      final close = tester.getRect(find.byType(UiSheetCloseButton));
      final title = tester.getRect(find.text('Select camera'));

      // The close at the top end, in the pinned bar above the hero (the
      // hero scrolls with the list, user 2026-12-12).
      expect(close.bottom, lessThanOrEqualTo(heroBox.top));
      expect(close.left, greaterThan(heroBox.right));
      expect(close.right, greaterThan(title.right));
      // The title under the hero, starting where it starts, in the sheet's
      // larger heading.
      expect(title.top, greaterThanOrEqualTo(heroBox.bottom));
      expect(title.left, heroBox.left);
      final style = tester.widget<Text>(find.text('Select camera')).style;
      expect(style?.fontSize,
          tester.element(hero).myazaText.heading2.fontSize);
      // And the camera rows under the title.
      expect(tester.getRect(find.text('Back camera')).top,
          greaterThan(title.bottom));
    });

    testWidgets('a pick of the camera in use changes nothing', (tester) async {
      String? picked;
      await tester.pumpWidget(
          bar(choice: choiceOf(_proPhone, onChoose: (n) => picked = n)));
      await tester.tap(find.byKey(kCameraChooserKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back camera'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });
  });
}
