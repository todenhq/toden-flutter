import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/camera_choice.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/services/combined_cameras.dart';

// The iPhone's combined back cameras (services/combined_cameras.dart) in the
// document camera's "Select camera" list (config/camera_choice.dart).

CameraDescription _cam(String name, CameraLensDirection direction,
        [CameraLensType type = CameraLensType.unknown]) =>
    CameraDescription(
        name: name,
        lensDirection: direction,
        sensorOrientation: 90,
        lensType: type);

/// What the camera plugin lists on a three-lens iPhone, in its order.
final _pluginPro = [
  _cam('id:wide', CameraLensDirection.back, CameraLensType.wide),
  _cam('id:ultra', CameraLensDirection.back, CameraLensType.ultraWide),
  _cam('id:tele', CameraLensDirection.back, CameraLensType.telephoto),
  _cam('id:front', CameraLensDirection.front, CameraLensType.wide),
];

const _triple = CombinedCameraDescription(
    name: 'id:triple', kind: CombinedCameraKind.triple, neutralZoom: 2);
const _dualWide = CombinedCameraDescription(
    name: 'id:dualWide', kind: CombinedCameraKind.dualWide, neutralZoom: 2);
const _dual = CombinedCameraDescription(
    name: 'id:dual', kind: CombinedCameraKind.dual);

const _t = defaultTextFn;
const _channel = MethodChannel('kyc_sdk_flutter/combined_cameras');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('merging', () {
    test('adds the combined cameras after the plugin\'s own', () {
      expect(withCombinedCameras(_pluginPro, const [_triple, _dualWide, _dual]),
          [..._pluginPro, _triple, _dualWide, _dual]);
    });

    test('with none, the list is the plugin\'s, untouched', () {
      expect(identical(withCombinedCameras(_pluginPro, const []), _pluginPro),
          isTrue);
    });

    test('a camera the plugin already lists is described as combined, once',
        () {
      final plugin = [
        _cam('id:dualWide', CameraLensDirection.back, CameraLensType.wide),
        ..._pluginPro,
      ];
      final merged = withCombinedCameras(plugin, const [_dualWide]);
      expect(merged.length, plugin.length);
      expect(merged.first, _dualWide);
    });
  });

  group('the list', () {
    test('orders and names them as React Native does', () {
      final merged =
          withCombinedCameras(_pluginPro, const [_triple, _dualWide, _dual]);
      expect(cameraOptions(merged, _t), const [
        CameraOption(name: 'id:wide', label: 'Back camera'),
        CameraOption(name: 'id:dualWide', label: 'Back dual wide camera'),
        CameraOption(name: 'id:dual', label: 'Back dual camera'),
        CameraOption(name: 'id:triple', label: 'Back triple camera'),
        CameraOption(name: 'id:ultra', label: 'Back ultra wide camera'),
        CameraOption(name: 'id:tele', label: 'Back telephoto camera'),
        CameraOption(name: 'id:front', label: 'Front camera'),
      ]);
    });

    test('names a combined camera in the flow\'s language', () {
      String fr(String key, {TextVars? vars, String? legacy, String? fallback}) =>
          key == 'general.camera.backTriple' ? 'Triple caméra arrière' : key;
      expect(cameraLabel(_triple, fr), 'Triple caméra arrière');
    });

    test('sends the English words, never the id', () {
      expect(cameraWireName(_triple), 'Back triple camera');
      expect(cameraWireName(_dualWide), 'Back dual wide camera');
      expect(cameraWireName(_dual), 'Back dual camera');
    });
  });

  group('the camera opened', () {
    CameraDescription? open(List<CameraDescription> cameras,
            {String? chosen,
            CameraLensDirection direction = CameraLensDirection.back}) =>
        cameraToOpen(cameras, chosenName: chosen, direction: direction);

    test('prefers triple, then dual wide, then dual, then the first back', () {
      expect(open([..._pluginPro, _dual, _dualWide, _triple]), _triple);
      expect(open([..._pluginPro, _dual, _dualWide]), _dualWide);
      expect(open([..._pluginPro, _dual]), _dual);
      expect(open(_pluginPro)?.name, 'id:wide');
    });

    test('a remembered pick still wins, a combined one included', () {
      final merged = [..._pluginPro, _triple, _dual];
      expect(open(merged, chosen: 'id:ultra')?.name, 'id:ultra');
      expect(open(merged, chosen: 'id:dual'), _dual);
      expect(open(merged, chosen: 'id:gone'), _triple);
    });

    test('the front camera is never swapped for a combined one', () {
      expect(open([..._pluginPro, _triple], direction: CameraLensDirection.front)
          ?.name, 'id:front');
    });
  });

  group('the channel answer', () {
    test('is read strictly', () {
      expect(
          parseCombinedCameras([
            {'id': 'id:triple', 'kind': 'triple', 'neutralZoom': 2.0},
            {'id': 'id:dual', 'kind': 'dual', 'neutralZoom': 1},
            {'id': 'id:dualWide', 'kind': 'dualWide', 'neutralZoom': 0.5},
            {'id': 'id:triple', 'kind': 'triple', 'neutralZoom': 2.0},
            {'id': '', 'kind': 'triple'},
            {'id': 'id:quad', 'kind': 'quad'},
            {'kind': 'dual'},
            'junk',
          ]),
          const [
            _triple,
            _dual,
            CombinedCameraDescription(
                name: 'id:dualWide', kind: CombinedCameraKind.dualWide),
          ]);
      expect(parseCombinedCameras(null), isEmpty);
      expect(parseCombinedCameras({'id': 'x'}), isEmpty);
    });
  });

  group('the channel', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(_channel, null);
    });

    test('lists the iPhone\'s combined cameras', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(
          _channel,
          (call) async => call.method == 'list'
              ? [
                  {'id': 'id:triple', 'kind': 'triple', 'neutralZoom': 2.0}
                ]
              : null);
      expect(await combinedCameras(), const [_triple]);
    });

    test('an app built without the channel lists none', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await combinedCameras(), isEmpty);
    });

    test('a failing channel lists none', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(
          _channel, (call) async => throw PlatformException(code: 'x'));
      expect(await combinedCameras(), isEmpty);
    });

    test('Android never asks', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var asked = false;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        asked = true;
        return [
          {'id': 'id:triple', 'kind': 'triple'}
        ];
      });
      expect(await combinedCameras(), isEmpty);
      expect(asked, isFalse);
    });
  });
}
