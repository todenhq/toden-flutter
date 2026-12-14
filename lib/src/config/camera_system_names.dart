// iOS's own names for the iPhone's cameras ("Back Triple Camera", "Front
// Camera"), by the camera plugin's camera name, which on iOS is the
// AVFoundation unique id. An upload names its camera as the device does
// (config/camera_choice.dart cameraWireName), casing kept, as React Native
// does on iOS. Loaded once per app session from the SDK's iOS code
// (services/combined_cameras.dart loadSystemCameraNames); empty on Android,
// where cameras have no names and the SDK's words stand.

final Map<String, String> _names = {};

/// PURE. The channel's answer read strictly: string ids to non-empty string
/// names; anything else is left out.
Map<String, String> parseSystemCameraNames(Object? answer) {
  if (answer is! Map) return const {};
  return {
    for (final entry in answer.entries)
      if (entry.key is String &&
          (entry.key as String).isNotEmpty &&
          entry.value is String &&
          (entry.value as String).trim().isNotEmpty)
        entry.key as String: entry.value as String,
  };
}

/// Keeps the system's camera names for the rest of the app session.
void rememberSystemCameraNames(Map<String, String> names) => _names
  ..clear()
  ..addAll(names);

/// The system's own name for the camera the plugin calls [id], if known.
String? systemCameraName(String id) => _names[id];
