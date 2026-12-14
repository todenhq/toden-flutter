// Reading a photo's own details from its bytes, before the SDK crops or
// re-encodes it (which strips them): the EXIF (camera, lens, settings, the
// time it was taken with its offset, the GPS position and its accuracy) and
// the XMP's HDR and depth flags. The `image` package parses the TIFF block;
// this finds the block (a JPEG's APP1 segment, an HEIC's Exif item) and keeps
// the allow-listed tags only. Raw values: the server cleans and checks them.
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const _make = 0x010f,
    _model = 0x0110,
    _orientation = 0x0112,
    _software = 0x0131,
    _dateTime = 0x0132;
const _exposureTime = 0x829a,
    _fNumber = 0x829d,
    _iso = 0x8827,
    _taken = 0x9003,
    _digitized = 0x9004;
const _offset = 0x9010,
    _offsetTaken = 0x9011,
    _offsetDigitized = 0x9012,
    _flash = 0x9209,
    _focal = 0x920a;
const _colourSpace = 0xa001,
    _pixelX = 0xa002,
    _pixelY = 0xa003,
    _focal35 = 0xa405,
    _lensMake = 0xa433,
    _lensModel = 0xa434;
const _latRef = 0x01,
    _lat = 0x02,
    _lonRef = 0x03,
    _lon = 0x04,
    _altRef = 0x05,
    _alt = 0x06;
const _gpsTime = 0x07, _dop = 0x0b, _gpsDate = 0x1d, _hError = 0x1f;

/// How far into the bytes the EXIF block is looked for (an HEIC can hold it late).
const int kExifScanBytes = 8 * 1024 * 1024;
const int _xmpScanBytes = 256 * 1024;

bool _isTiff(Uint8List b, int at) =>
    at + 4 <= b.length &&
    ((b[at] == 0x49 &&
            b[at + 1] == 0x49 &&
            b[at + 2] == 0x2a &&
            b[at + 3] == 0) ||
        (b[at] == 0x4d &&
            b[at + 1] == 0x4d &&
            b[at + 2] == 0 &&
            b[at + 3] == 0x2a));

/// The TIFF block after the first `Exif\0\0` marker followed by a TIFF header, or null.
Uint8List? findExifTiff(Uint8List bytes, [int scanLimit = kExifScanBytes]) {
  final end = (bytes.length < scanLimit ? bytes.length : scanLimit) - 14;
  for (var i = 0; i < end; i++) {
    if (bytes[i] != 0x45 ||
        bytes[i + 1] != 0x78 ||
        bytes[i + 2] != 0x69 ||
        bytes[i + 3] != 0x66 ||
        bytes[i + 4] != 0 ||
        bytes[i + 5] != 0) {
      continue;
    }
    if (!_isTiff(bytes, i + 6)) continue;
    final stop = i + 6 + 256 * 1024;
    return Uint8List.sublistView(
        bytes, i + 6, stop < bytes.length ? stop : bytes.length);
  }
  return null;
}

String? _text(img.IfdDirectory dir, int tag) {
  final v = dir[tag];
  if (v == null) return null;
  final s = v.toString().replaceAll('\u0000', '').trim();
  return s.isEmpty ? null : s;
}

num? _number(img.IfdDirectory dir, int tag, [int index = 0]) {
  final v = dir[tag];
  if (v == null || index >= v.length) return null;
  if (v.type == img.IfdValueType.rational ||
      v.type == img.IfdValueType.sRational) {
    final r = v.toRational(index);
    return r.denominator == 0 ? null : r.numerator / r.denominator;
  }
  if (v.type == img.IfdValueType.ascii) return null;
  return v.toInt(index);
}

String? _withOffset(String? date, String? offset) =>
    date == null ? null : (offset == null ? date : '$date$offset');

double? _degrees(img.IfdDirectory gps, int tag, int refTag, String negative) {
  final d = _number(gps, tag, 0),
      m = _number(gps, tag, 1),
      s = _number(gps, tag, 2);
  if (d == null) return null;
  final value = d + (m ?? 0) / 60 + (s ?? 0) / 3600;
  return _text(gps, refTag)?.toUpperCase() == negative
      ? -value
      : value.toDouble();
}

String? _gpsWhen(img.IfdDirectory gps) {
  final day = _text(gps, _gpsDate);
  final h = _number(gps, _gpsTime, 0),
      m = _number(gps, _gpsTime, 1),
      s = _number(gps, _gpsTime, 2);
  if (day == null || h == null || m == null || s == null) return null;
  String two(num n) => n.floor().toString().padLeft(2, '0');
  return '$day ${two(h)}:${two(m)}:${two(s)}Z';
}

Map<String, Object> _compact(Map<String, Object?> m) => {
      for (final e in m.entries)
        if (e.value != null) e.key: e.value!
    };

/// The allow-listed EXIF of a TIFF block, in the upload's groups, or null when it is not one.
Map<String, Object>? exifValues(Uint8List tiff) {
  try {
    final exif = img.ExifData.fromInputBuffer(img.InputBuffer(tiff));
    if (exif.isEmpty) return null;
    final ifd0 = exif.imageIfd;
    final e = exif.exifIfd;
    final gps = exif.gpsIfd;
    final flash = _number(e, _flash);
    final colour = _number(e, _colourSpace);
    final altitude = _number(gps, _alt);
    final hadLocation = gps.containsKey(_lat) || gps.containsKey(_lon);
    return _compact({
      'capture': _compact({
        'takenAt': _withOffset(_text(e, _taken), _text(e, _offsetTaken)),
        'digitizedAt':
            _withOffset(_text(e, _digitized), _text(e, _offsetDigitized)),
        'make': _text(ifd0, _make),
        'model': _text(ifd0, _model),
        'lensMake': _text(e, _lensMake),
        'lensModel': _text(e, _lensModel),
        'iso': _number(e, _iso),
        'exposureTime': _number(e, _exposureTime),
        'fNumber': _number(e, _fNumber),
        'focalLength': _number(e, _focal),
        'focalLength35mm': _number(e, _focal35),
        'flashFired': flash == null ? null : (flash.toInt() & 1) == 1,
        'orientation': _number(ifd0, _orientation),
        'colourSpace': colour == 1
            ? 'sRGB'
            : colour == 2
                ? 'Adobe RGB'
                : colour == 0xffff
                    ? 'Uncalibrated'
                    : null,
      }),
      'file': _compact(
          {'width': _number(e, _pixelX), 'height': _number(e, _pixelY)}),
      'software': _compact({
        'name': _text(ifd0, _software),
        'modifiedAt': _withOffset(_text(ifd0, _dateTime), _text(e, _offset))
      }),
      'location': _compact({
        'latitude': _degrees(gps, _lat, _latRef, 'S'),
        'longitude': _degrees(gps, _lon, _lonRef, 'W'),
        'altitude': altitude == null
            ? null
            : (_number(gps, _altRef) == 1 ? -altitude : altitude),
        'accuracy': _number(gps, _hError),
        'dop': _number(gps, _dop),
        'takenAt': _gpsWhen(gps),
      }),
      'hadLocation': hadLocation,
    }..removeWhere((_, v) => v is Map && v.isEmpty));
  } catch (_) {
    return null;
  }
}

/// HDR and depth flags from the XMP packet near the start of the bytes, when it names them.
Map<String, bool> xmpFlagsOf(Uint8List bytes) {
  final window = bytes.length < _xmpScanBytes
      ? bytes
      : Uint8List.sublistView(bytes, 0, _xmpScanBytes);
  final text = String.fromCharCodes(window);
  final start = text.indexOf('<x:xmpmeta');
  if (start < 0) return const {};
  final xmp = text.substring(start);
  return {
    if (RegExp(r'hdrgm:Version|HDRGainMap|apdi:', caseSensitive: false)
        .hasMatch(xmp))
      'hdr': true,
    if (RegExp(r'GDepth:|depthmap|DepthData', caseSensitive: false)
        .hasMatch(xmp))
      'depth': true,
  };
}

/// An image's own details from its bytes (EXIF and XMP), or an empty map.
Map<String, Object> imageMetadataOf(Uint8List bytes) {
  final tiff = findExifTiff(bytes);
  final values = Map<String, Object>.of(
      tiff == null ? const {} : (exifValues(tiff) ?? const {}));
  final flags = xmpFlagsOf(bytes);
  if (flags.isNotEmpty) {
    values['capture'] = {
      ...(values['capture'] as Map<String, Object>? ?? const {}),
      ...flags
    };
  }
  return values;
}
