// The iPhone's combined back cameras (triple, dual wide, dual), added to the
// camera plugin's list for the document camera's "Select camera".
//
// The camera plugin lists only the single lenses on iOS. A combined camera
// switches between them by itself, the ultra wide's close focus included, so
// a card held near stays sharp. The plugin opens any camera by its unique id,
// so the SDK's own iOS code (ios/.../CombinedCameras.swift) only lists them
// and the plugin opens them as it opens the others. Anywhere else (Android,
// an app built before this channel, a simulator, a refusal) the list is the
// plugin's own, unchanged.

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/camera_choice.dart';
import '../config/camera_system_names.dart';

const MethodChannel _channel = MethodChannel('kyc_sdk_flutter/combined_cameras');

const Map<String, CombinedCameraKind> _kinds = {
  'triple': CombinedCameraKind.triple,
  'dualWide': CombinedCameraKind.dualWide,
  'dual': CombinedCameraKind.dual,
};

/// PURE. The channel's answer read strictly: an entry with no id or an
/// unknown kind is left out, a zoom that is not a number of 1 or more reads
/// as 1, and an id seen twice is kept once.
List<CombinedCameraDescription> parseCombinedCameras(Object? answer) {
  if (answer is! List) return const [];
  final seen = <String>{};
  final cameras = <CombinedCameraDescription>[];
  for (final entry in answer) {
    if (entry is! Map) continue;
    final id = entry['id'];
    final kind = _kinds[entry['kind']];
    if (id is! String || id.isEmpty || kind == null || !seen.add(id)) continue;
    final zoom = entry['neutralZoom'];
    cameras.add(CombinedCameraDescription(
      name: id,
      kind: kind,
      neutralZoom:
          zoom is num && zoom.isFinite && zoom >= 1 ? zoom.toDouble() : 1,
    ));
  }
  return cameras;
}

/// The combined back cameras on this iPhone; none anywhere else, and none
/// when the channel is missing or fails.
Future<List<CombinedCameraDescription>> combinedCameras() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return const [];
  try {
    return parseCombinedCameras(await _channel.invokeMethod<Object?>('list'));
  } catch (_) {
    return const [];
  }
}

Future<void>? _namesLoad;

/// Loads iOS's own camera names once per app session, for the name each
/// upload sends (config/camera_system_names.dart). Nothing on Android, which
/// names no camera, and nothing when the channel is missing or fails: the
/// SDK's words stand then.
Future<void> loadSystemCameraNames() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
    return Future<void>.value();
  }
  return _namesLoad ??= () async {
    try {
      rememberSystemCameraNames(
          parseSystemCameraNames(await _channel.invokeMethod<Object?>('names')));
    } catch (_) {
      // The SDK's words stand.
    }
  }();
}

/// The camera plugin's cameras, with this iPhone's combined back cameras
/// added (config/camera_choice.dart withCombinedCameras), once iOS's own
/// names for them are known.
Future<List<CameraDescription>> availableCamerasWithCombined() async {
  await loadSystemCameraNames();
  return withCombinedCameras(await availableCameras(), await combinedCameras());
}
