import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/camera_choice.dart';
import 'package:toden_flutter/src/config/camera_system_names.dart';

// On iOS an upload names its camera as the device does ("Back Triple
// Camera", casing kept), from the SDK's iOS code; on Android, which names no
// camera, the SDK's words stand, as React Native's. Synthetic values only.

const _backId = 'com.apple.avfoundation.avcapturedevice.built-in_video:0';
const _frontId = 'com.apple.avfoundation.avcapturedevice.built-in_video:1';

CameraDescription _cam(String name, CameraLensDirection direction) =>
    CameraDescription(
      name: name,
      lensDirection: direction,
      sensorOrientation: 90,
    );

void main() {
  tearDown(() => rememberSystemCameraNames(const {}));

  group('parseSystemCameraNames', () {
    test('reads string ids to names, leaving out anything else', () {
      expect(
        parseSystemCameraNames({
          _backId: 'Back Triple Camera',
          '': 'Nameless',
          _frontId: '  ',
          7: 'Seven',
          'x': 3,
        }),
        {_backId: 'Back Triple Camera'},
      );
      expect(parseSystemCameraNames(null), isEmpty);
      expect(parseSystemCameraNames(['Back Camera']), isEmpty);
    });
  });

  group('cameraWireName with iOS names', () {
    test('sends the device’s own name, casing kept', () {
      rememberSystemCameraNames(
          {_backId: 'Back Triple Camera', _frontId: 'Front Camera'});
      expect(cameraWireName(_cam(_backId, CameraLensDirection.back)),
          'Back Triple Camera');
      expect(cameraWireName(_cam(_frontId, CameraLensDirection.front)),
          'Front Camera');
    });

    test('keeps the SDK’s words where the system named no camera (Android)', () {
      expect(cameraWireName(_cam('0', CameraLensDirection.back)), 'Back camera');
      expect(cameraWireName(_cam('1', CameraLensDirection.front)),
          'Front camera');
    });

    test('never sends an owner’s name, even from a system name', () {
      rememberSystemCameraNames({_backId: "Alex Jordan's Webcam (046d:085e)"});
      expect(cameraWireName(_cam(_backId, CameraLensDirection.back)), 'Webcam');
    });
  });
}
