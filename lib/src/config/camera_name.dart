// The readable name of the camera a capture came from, as it is sent to the
// server: on each camera upload (`camera`) and as the face camera on
// `integrity.camera.label` / `.expected` (config/capture_cameras.dart). The
// words for a phone camera come from config/camera_choice.dart
// (cameraWireName).
//
// A camera's system name can name a person: an iPhone used as a webcam shows
// up as "Alex Jordan's iPhone Camera", and USB ids come in brackets
// ("FaceTime HD Camera (05ac:8514)"). Neither ever leaves the device:
//   - an Apple phone or tablet reads as "iPhone Camera" / "iPad Camera" (with
//     "Desk View" kept), whatever the language its owner's device name is in;
//   - anything up to a possessive ("<anything>'s ", "<anything>’s ",
//     "<anything>' ") is dropped, which is where an owner's name sits;
//   - every bracketed part is dropped: device ids, serials, "(Built-in)".
// The server applies the same rule again. Mirrors the web SDK's
// lib/camera-name.ts and React Native's lib/camera-name.ts; all three replay
// test/camera_name_vectors.json.

/// The longest camera name kept; a longer one is cut.
const int kCameraNameMaxLength = 64;

final RegExp _bracketed = RegExp(r'\([^()]*\)|\[[^\[\]]*\]|\{[^{}]*\}|<[^<>]*>');
final RegExp _unclosedBracket = RegExp(r'[(\[{<].*$');
final RegExp _possessiveOwner = RegExp("^.*['\\u2019`\\u02bc]s?(?:\\s+|\$)");
final RegExp _control = RegExp(
    r'[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069]',
    unicode: true);
final RegExp _edgePunctuation =
    RegExp(r'^[\s\-\u2013:,.;/|_]+|[\s\-\u2013:,.;/|_]+$', unicode: true);
final RegExp _spaces = RegExp(r'\s+');
final RegExp _iphone = RegExp(r'\biphone\b', caseSensitive: false);
final RegExp _ipad = RegExp(r'\bipad\b', caseSensitive: false);
final RegExp _deskView = RegExp(r'desk\s*view', caseSensitive: false);

/// An Apple phone or tablet used as a camera, by its fixed name: its owner
/// names the device itself.
String? _appleDeviceCamera(String label) {
  final device = _iphone.hasMatch(label)
      ? 'iPhone'
      : _ipad.hasMatch(label)
          ? 'iPad'
          : null;
  if (device == null) return null;
  return _deskView.hasMatch(label)
      ? '$device Desk View Camera'
      : '$device Camera';
}

/// Drops every bracketed part, nested ones included, and an unclosed one
/// with what follows it.
String _withoutBrackets(String label) {
  var current = label;
  var previous = '';
  while (previous != current) {
    previous = current;
    current = current.replaceAll(_bracketed, ' ');
  }
  return current.replaceAll(_unclosedBracket, ' ');
}

/// PURE. A camera's name fit to send, or null when nothing is left (not a
/// string, empty, or only an id). Never throws.
String? normaliseCameraName(Object? raw) {
  if (raw is! String) return null;
  final clean = raw.replaceAll(_control, ' ');
  final apple = _appleDeviceCamera(clean);
  if (apple != null) return apple;
  final named = _withoutBrackets(clean)
      .replaceAll(_possessiveOwner, '')
      .replaceAll(_spaces, ' ')
      .replaceAll(_edgePunctuation, '');
  if (named.isEmpty) return null;
  final cut = String.fromCharCodes(named.runes.take(kCameraNameMaxLength)).trim();
  return cut.isEmpty ? null : cut;
}
