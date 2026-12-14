// The document camera's "Select camera" list, and the camera the person chose.
//
// A phone offers several cameras (the main back one, ultra wide, telephoto,
// on an iPhone the combined ones that switch between them, the front one).
// The SDK opens a combined back camera when there is one, else the first back
// camera; the person may want another, e.g. when the main lens cannot focus
// close enough on a small card.
// These name each camera in words and remember the pick for the rest of the
// app's session, so the back side and a later document open the same camera.
// On iOS the plugin's camera names are AVFoundation unique ids, so the list's
// words come from the direction and lens type, never the name; the name sent
// with an upload is iOS's own (config/camera_system_names.dart). Mirrors the web
// SDK's lib/camera-choice.ts and React Native's lib/camera-choice.ts.

import 'package:camera/camera.dart';

import '../i18n/defaults_widgets.dart';
import '../i18n/translate.dart';
import 'camera_name.dart';
import 'camera_system_names.dart';

/// One row of the camera list: the plugin's camera name and its words.
class CameraOption {
  const CameraOption({required this.name, required this.label});

  final String name;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is CameraOption && other.name == name && other.label == label;

  @override
  int get hashCode => Object.hash(name, label);

  @override
  String toString() => 'CameraOption($name, $label)';
}

/// One of the combined (virtual) back cameras: the iPhone's, and on Android a
/// logical camera over several lenses, named by its lens count as React
/// Native names it.
enum CombinedCameraKind {
  /// Four lenses (Android only).
  quad,

  /// Ultra wide, wide and telephoto.
  triple,

  /// Ultra wide and wide.
  dualWide,

  /// Wide and telephoto.
  dual,
}

/// A combined back camera, which the camera plugin does not list
/// (services/combined_cameras.dart). The plugin opens it by [name], its
/// unique id, like any other. It switches lenses by itself, the ultra wide's
/// close focus included, so a card held near stays sharp.
class CombinedCameraDescription extends CameraDescription {
  const CombinedCameraDescription({
    required super.name,
    required this.kind,
    this.neutralZoom = 1,
    super.sensorOrientation = 90,
  }) : super(
            lensDirection: CameraLensDirection.back,
            lensType: CameraLensType.unknown);

  final CombinedCameraKind kind;

  /// The zoom that frames as the wide lens does. Zoom 1 is the camera's
  /// widest lens, the ultra wide on a triple or dual wide.
  final double neutralZoom;

  @override
  bool operator ==(Object other) =>
      other is CombinedCameraDescription &&
      other.name == name &&
      other.kind == kind &&
      other.neutralZoom == neutralZoom;

  @override
  int get hashCode => Object.hash(name, kind, neutralZoom);

  @override
  String toString() => 'CombinedCameraDescription($name, $kind, $neutralZoom)';
}

/// The order a combined camera is opened in when nothing was chosen: the one
/// with the most lenses first.
const List<CombinedCameraKind> _combinedPreference = [
  CombinedCameraKind.triple,
  CombinedCameraKind.dualWide,
  CombinedCameraKind.dual,
];

int _rank(CameraDescription c) => switch (c.lensDirection) {
      CameraLensDirection.back => c is CombinedCameraDescription
          ? switch (c.kind) {
              CombinedCameraKind.dualWide => 1,
              CombinedCameraKind.dual => 2,
              CombinedCameraKind.triple => 3,
              CombinedCameraKind.quad => 4,
            }
          : switch (c.lensType) {
              CameraLensType.wide => 0,
              CameraLensType.unknown => 5,
              CameraLensType.ultraWide => 6,
              CameraLensType.telephoto => 7,
            },
      CameraLensDirection.external => 100,
      CameraLensDirection.front => 200,
    };

/// PURE. A camera's words, before any numbering.
String cameraLabel(CameraDescription camera, TextFn t) =>
    switch (camera.lensDirection) {
      CameraLensDirection.back when camera is CombinedCameraDescription =>
        t(switch (camera.kind) {
          CombinedCameraKind.quad => 'general.camera.backQuad',
          CombinedCameraKind.triple => 'general.camera.backTriple',
          CombinedCameraKind.dualWide => 'general.camera.backDualWide',
          CombinedCameraKind.dual => 'general.camera.backDual',
        }),
      CameraLensDirection.back => t(switch (camera.lensType) {
          CameraLensType.ultraWide => 'general.camera.backUltraWide',
          CameraLensType.telephoto => 'general.camera.backTelephoto',
          CameraLensType.wide || CameraLensType.unknown => 'general.camera.back',
        }),
      CameraLensDirection.front => t('general.camera.front'),
      CameraLensDirection.external => t('general.camera.external'),
    };

/// English words for the wire: the catalogue's own English, so a name reads
/// as the list shows it in English.
String _englishText(String key,
        {TextVars? vars, String? legacy, String? fallback}) =>
    kWidgetTexts[key] ?? fallback ?? key;

/// A camera's name as sent to the server (an upload's `camera`, the face
/// camera on `integrity.camera`), normalised. On iOS the device's own name
/// for it ("Back Triple Camera"), casing kept, once the SDK's iOS code has
/// given the names (config/camera_system_names.dart). Otherwise (Android,
/// where cameras have no names) the list's words in English whatever the
/// screen's language, since this is data, not copy. Never the plugin's
/// camera name itself, which on iOS is an AVFoundation unique id. Null for
/// no camera.
String? cameraWireName(CameraDescription? camera) => camera == null
    ? null
    : normaliseCameraName(systemCameraName(camera.name)) ??
        normaliseCameraName(cameraLabel(camera, _englishText));

/// PURE. The front camera's name as sent to the server, for a camera the
/// plugin does not describe (the Android liveness recorder's).
String frontCameraWireName() => _englishText('general.camera.front');

/// PURE. The cameras in order, named: back lenses first (the main one
/// leading, then the combined ones: dual wide, dual, triple, quad), then any
/// external camera, then the front. Two that would read
/// the same ("Back camera") are numbered ("Back camera 1", "Back camera 2"),
/// as a phone that reports no lens types lists them.
List<CameraOption> cameraOptions(List<CameraDescription> cameras, TextFn t) {
  final indexed = [for (var i = 0; i < cameras.length; i++) (i, cameras[i])]
    ..sort((a, b) {
      final byRank = _rank(a.$2).compareTo(_rank(b.$2));
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  final named = [
    for (final (_, c) in indexed) (c.name, cameraLabel(c, t)),
  ];
  final counts = <String, int>{};
  for (final (_, label) in named) {
    counts[label] = (counts[label] ?? 0) + 1;
  }
  final seen = <String, int>{};
  return [
    for (final (name, label) in named)
      if ((counts[label] ?? 0) < 2)
        CameraOption(name: name, label: label)
      else
        CameraOption(
          name: name,
          label: t('general.camera.numberedKind',
              vars: {'camera': label, 'n': seen[label] = (seen[label] ?? 0) + 1}),
        ),
  ];
}

/// PURE. Whether the person has a real choice: two cameras or more.
bool offersCameraChoice(List<CameraOption> options) => options.length > 1;

/// PURE. The camera to open: the one chosen, while it is still there, else
/// for the back a combined camera (triple, then dual wide, then dual), else
/// the first facing [direction], else the first of all. Null with none.
CameraDescription? cameraToOpen(
  List<CameraDescription> cameras, {
  required String? chosenName,
  required CameraLensDirection direction,
}) {
  if (cameras.isEmpty) return null;
  for (final c in cameras) {
    if (chosenName != null && c.name == chosenName) return c;
  }
  if (direction == CameraLensDirection.back) {
    for (final kind in _combinedPreference) {
      for (final c in cameras) {
        if (c is CombinedCameraDescription && c.kind == kind) return c;
      }
    }
  }
  return cameras.firstWhere((c) => c.lensDirection == direction,
      orElse: () => cameras.first);
}

/// PURE. The plugin's [cameras] with the [combined] back cameras added after
/// them. A camera the plugin already lists under the same id is replaced by
/// its combined description, so it is named and opened as one.
List<CameraDescription> withCombinedCameras(
  List<CameraDescription> cameras,
  List<CombinedCameraDescription> combined,
) {
  if (combined.isEmpty) return cameras;
  final byName = {for (final c in combined) c.name: c};
  final listed = {for (final c in cameras) c.name};
  return [
    for (final c in cameras) byName[c.name] ?? c,
    for (final c in combined)
      if (!listed.contains(c.name)) c,
  ];
}

String? _chosen;

/// The camera chosen earlier in this app session, if any.
String? chosenCameraName() => _chosen;

/// Remembers the person's pick for the rest of the session (null forgets).
void rememberCamera(String? name) => _chosen = name;
