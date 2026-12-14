import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/camera_choice.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/services/native_document_camera.dart';

// Android's native document camera in "Select camera": the list its `start`
// answers with (DocumentCameraList.kt), named by config/camera_choice.dart
// as the plugin path names cameras, and the camera asked for on `start`.

const _t = defaultTextFn;
const _channel = MethodChannel('kyc_sdk_flutter/document_camera');

/// A Galaxy-style list: a logical back camera, the front, a standalone
/// ultra wide, a second front camera.
const _galaxy = [
  {'id': '0', 'facing': 'back', 'lens': 'triple'},
  {'id': '1', 'facing': 'front', 'lens': 'wide'},
  {'id': '2', 'facing': 'back', 'lens': 'ultraWide'},
  {'id': '3', 'facing': 'front', 'lens': 'ultraWide'},
];

List<String> _labels(Object? raw) => cameraOptions(
        NativeDocumentCamera.parseCameras(raw), _t)
    .map((o) => o.label)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the native camera list', () {
    test('is named as the plugin path names cameras, back lenses first', () {
      expect(cameraOptions(NativeDocumentCamera.parseCameras(_galaxy), _t), const [
        CameraOption(name: '0', label: 'Back triple camera'),
        CameraOption(name: '2', label: 'Back ultra wide camera'),
        CameraOption(name: '1', label: 'Front camera 1'),
        CameraOption(name: '3', label: 'Front camera 2'),
      ]);
    });

    test('names logical cameras by their lens count, as React Native does', () {
      expect(
          _labels(const [
            {'id': 'a', 'facing': 'back', 'lens': 'dual'},
            {'id': 'b', 'facing': 'back', 'lens': 'quad'},
            {'id': 'c', 'facing': 'back', 'lens': 'wide'},
            {'id': 'd', 'facing': 'back', 'lens': 'telephoto'},
            {'id': 'e', 'facing': 'external', 'lens': 'wide'},
          ]),
          [
            'Back camera',
            'Back dual camera',
            'Back quad camera',
            'Back telephoto camera',
            'External camera',
          ]);
    });

    test('reads strictly: no id, a repeated id or a non-list is left out', () {
      final cameras = NativeDocumentCamera.parseCameras(const [
        {'id': '0', 'facing': 'back', 'lens': 'wide'},
        {'id': '0', 'facing': 'front', 'lens': 'wide'},
        {'id': '', 'facing': 'back'},
        {'facing': 'back'},
        'nonsense',
        {'id': '5', 'lens': 'mystery'},
      ]);
      expect(cameras.map((c) => c.name), ['0', '5']);
      expect(cameras.last.lensDirection, CameraLensDirection.external);
      expect(cameras.last.lensType, CameraLensType.unknown);
      expect(NativeDocumentCamera.parseCameras(null), isEmpty);
      expect(NativeDocumentCamera.parseCameras('0'), isEmpty);
    });

    test('offers a choice only with two cameras or more', () {
      expect(offersCameraChoice(cameraOptions(
              NativeDocumentCamera.parseCameras(_galaxy.take(1).toList()), _t)),
          isFalse);
      expect(
          offersCameraChoice(
              cameraOptions(NativeDocumentCamera.parseCameras(_galaxy), _t)),
          isTrue);
    });

    test('a front lens is never a combined camera', () {
      final cameras = NativeDocumentCamera.parseCameras(const [
        {'id': '9', 'facing': 'front', 'lens': 'dual'},
      ]);
      expect(cameras.single, isNot(isA<CombinedCameraDescription>()));
      expect(_labels(const [
        {'id': '9', 'facing': 'front', 'lens': 'dual'},
      ]), ['Front camera']);
    });
  });

  group('start', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        if (call.method != 'start') return null;
        return {
          'textureId': 4,
          'cameras': _galaxy,
          'cameraId': (call.arguments as Map?)?['cameraId'] ?? '0',
        };
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null));

    test('sends nothing for the scan\'s default camera', () async {
      final camera = NativeDocumentCamera();
      await camera.start(analyze: false);
      await camera.start();
      expect(calls[0].arguments, {'analyze': false});
      expect(calls[1].arguments, isNull);
    });

    test('asks for the camera picked and reports the one open', () async {
      final camera = NativeDocumentCamera();
      expect(await camera.start(cameraId: '2'), 4);
      expect(calls.single.arguments, {'cameraId': '2'});
      expect(camera.cameraId, '2');
      expect(camera.cameras.map((c) => c.name), ['0', '1', '2', '3']);
      expect(cameraWireName(camera.currentCamera), 'Back ultra wide camera');
    });

    test('an older native build lists nothing and names no camera', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              _channel, (call) async => {'textureId': 4});
      final camera = NativeDocumentCamera();
      await camera.start(cameraId: '2');
      expect(camera.cameras, isEmpty);
      expect(camera.cameraId, isNull);
      expect(camera.currentCamera, isNull);
    });
  });
}
