// A file's own details, sent with its upload as `fileMetadata` (a JSON
// object), read from the original before the SDK crops or re-encodes it. The
// original's details are kept with the bytes made from it (by a fingerprint
// of those bytes, as the photo is read back from its file before it is sent)
// and looked up at upload. Never a file name. Best effort and bounded: a
// failure sends nothing and never holds the upload back.
import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraLensDirection;

import '../../config/upload_capture.dart';
import 'exif_read.dart';

const int _kept = 32;
const Duration _readBudget = Duration(milliseconds: 1500);
final LinkedHashMap<String, Future<Map<String, Object>?>> _details =
    LinkedHashMap();

/// A cheap fingerprint of the bytes: their length and an FNV-1a hash of about 4,000 samples and the last 256 bytes.
String fileFingerprint(Uint8List bytes) {
  var hash = 0x811c9dc5;
  void mix(int byte) => hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  final step = bytes.length > 4096 ? bytes.length ~/ 4096 : 1;
  for (var i = 0; i < bytes.length; i += step) {
    mix(bytes[i]);
  }
  for (var i = bytes.length > 256 ? bytes.length - 256 : 0;
      i < bytes.length;
      i++) {
    mix(bytes[i]);
  }
  return '${bytes.length}:${hash.toRadixString(16)}';
}

/// Keeps the original's details (or their read, still running) for the bytes that will be sent.
void rememberFileMetadata(
    Uint8List sent, FutureOr<Map<String, Object>?> values) {
  final key = fileFingerprint(sent);
  _details.remove(key);
  _details[key] = Future.value(values).catchError((Object _) => null);
  while (_details.length > _kept) {
    _details.remove(_details.keys.first);
  }
}

/// The details kept for these bytes: null when none were kept.
Future<Map<String, Object>?>? fileMetadataKeptFor(Uint8List sent) =>
    _details[fileFingerprint(sent)];

/// Test hook: forgets everything.
void resetFileMetadata() => _details.clear();

/// A local time as `YYYY-MM-DDTHH:MM:SS+HH:MM`, its offset the device's own.
String localIsoWithOffset(DateTime at) {
  final t = at.toLocal();
  String two(int n) => n.abs().toString().padLeft(2, '0');
  final offset = t.timeZoneOffset.inMinutes;
  final sign = offset >= 0 ? '+' : '-';
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}T${two(t.hour)}:${two(t.minute)}:${two(t.second)}'
      '$sign${two(offset.abs() ~/ 60)}:${two(offset.abs() % 60)}';
}

/// The type the bytes are, from their signature, or null.
String? sniffMimeType(Uint8List b) {
  String ascii(int from, int to) =>
      b.length >= to ? String.fromCharCodes(b.sublist(from, to)) : '';
  if (ascii(0, 5) == '%PDF-') return 'application/pdf';
  if (b.length > 2 && b[0] == 0xff && b[1] == 0xd8) return 'image/jpeg';
  if (b.length > 4 && b[0] == 0x89 && ascii(1, 4) == 'PNG') return 'image/png';
  if (ascii(0, 4) == 'RIFF' && ascii(8, 12) == 'WEBP') return 'image/webp';
  if (ascii(4, 8) == 'ftyp') {
    return ascii(8, 12) == 'avif' ? 'image/avif' : 'image/heic';
  }
  return null;
}

/// The extension, lower case, from a name or path; never the name.
String? extensionOf(String? name) {
  final match =
      name == null ? null : RegExp(r'\.([a-zA-Z0-9]{1,10})$').firstMatch(name);
  return match?.group(1)?.toLowerCase();
}

/// The original's details: its EXIF and XMP (an image), and its type, size and extension.
Map<String, Object>? originalFileMetadata(Uint8List original,
    {String? mimeType, String? name, DateTime? lastModified}) {
  try {
    final type = sniffMimeType(original) ?? mimeType;
    final values = type == null || type == 'application/pdf'
        ? <String, Object>{}
        : imageMetadataOf(original);
    final file = <String, Object>{
      ...(values['file'] as Map<String, Object>? ?? const {}),
      if (type != null) 'mimeType': type,
      'sizeBytes': original.length,
      if (extensionOf(name) != null) 'extension': extensionOf(name)!,
      if (lastModified != null)
        'lastModified': localIsoWithOffset(lastModified),
    };
    values['file'] = file;
    return values;
  } catch (_) {
    return null;
  }
}

/// Which way a live camera faced, as the upload says it, or null when unknown.
String? cameraFacingName(CameraLensDirection? direction) => switch (direction) {
      CameraLensDirection.front => 'front',
      CameraLensDirection.back => 'back',
      CameraLensDirection.external => 'external',
      null => null,
    };

/// A camera frame's details, for a capture with no EXIF to read (a frame of
/// the image stream, or one the app encoded itself): what the capture knows,
/// the frame's size, its rate when known, the moment and the camera's facing.
Map<String, Object>? frameCaptureMetadata({
  required DateTime takenAt,
  int? width,
  int? height,
  double? frameRate,
  String? facing,
}) {
  final capture = <String, Object>{
    if (width != null && width > 0) 'frameWidth': width,
    if (height != null && height > 0) 'frameHeight': height,
    if (frameRate != null && frameRate > 0) 'frameRate': frameRate,
    'takenAt': localIsoWithOffset(takenAt),
    if (facing != null) 'facing': facing,
  };
  return {'capture': capture};
}

/// A camera still's details: its own (EXIF, type, size) first, then what the
/// capture knows, the moment and the camera's facing, for what the still
/// leaves out. Null only when nothing could be read. Never throws.
Map<String, Object>? cameraStillMetadata(Uint8List still,
    {required DateTime takenAt, String? facing}) {
  try {
    final values = originalFileMetadata(still) ?? <String, Object>{};
    final own = values['capture'] as Map<String, Object>? ?? const {};
    values['capture'] = {
      'takenAt': localIsoWithOffset(takenAt),
      if (facing != null) 'facing': facing,
      ...own,
    };
    return values;
  } catch (_) {
    return null;
  }
}

/// The `fileMetadata` an upload sends, or null. Never throws.
Future<Map<String, Object>?> uploadFileMetadata(Uint8List bytes,
    String mimeType, String type, UploadCapture? capture) async {
  try {
    final kept = fileMetadataKeptFor(bytes);
    if (kept != null) {
      return await kept.timeout(_readBudget, onTimeout: () => null);
    }
    // What these bytes are is the original: a PDF as chosen, or a photo the
    // photo library handed back (its EXIF copied across by the picker).
    if (mimeType == 'application/pdf' || capture == UploadCapture.upload) {
      return originalFileMetadata(bytes, mimeType: mimeType);
    }
    // A camera still sent as the camera wrote it keeps its EXIF; a re-encoded
    // one has none, and its size and type are not the original's.
    if (mimeType.startsWith('image/') && !type.contains('depth')) {
      final values = imageMetadataOf(bytes)..remove('file');
      return values.isEmpty ? null : values;
    }
    return null;
  } catch (_) {
    return null;
  }
}
