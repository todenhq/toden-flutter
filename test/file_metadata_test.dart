// A file's own details, read before the SDK crops or re-encodes it and sent
// with its upload as `fileMetadata`. Synthetic photos only: a small JPEG the
// image package writes, with a made-up camera, date and GPS position
// (0.5 N, 0.25 W).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
// ignore: implementation_imports
import 'package:image/src/util/rational.dart' show Rational;
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/services/file_metadata/exif_read.dart';
import 'package:toden_flutter/src/services/file_metadata/file_metadata.dart';

Uint8List syntheticJpeg({bool withGps = true}) {
  final image = img.Image(width: 16, height: 12);
  final exif = image.exif;
  exif.imageIfd[0x010f] = img.IfdValueAscii('Synthetic');
  exif.imageIfd[0x0110] = img.IfdValueAscii('Test Phone 1');
  exif.exifIfd[0x9003] = img.IfdValueAscii('2024:09:01 10:22:33');
  exif.exifIfd[0x9011] = img.IfdValueAscii('+01:00');
  exif.exifIfd[0x8827] = img.IfdValueShort(64);
  exif.exifIfd[0x829a] = img.IfdValueRational(1, 125);
  if (withGps) {
    exif.gpsIfd[0x01] = img.IfdValueAscii('N');
    exif.gpsIfd[0x02] = img.IfdValueRational.list(
        [Rational(0, 1), Rational(30, 1), Rational(0, 1)]);
    exif.gpsIfd[0x03] = img.IfdValueAscii('W');
    exif.gpsIfd[0x04] = img.IfdValueRational.list(
        [Rational(0, 1), Rational(15, 1), Rational(0, 1)]);
    exif.gpsIfd[0x1f] = img.IfdValueRational(8, 1);
  }
  return img.encodeJpg(image);
}

void main() {
  setUp(resetFileMetadata);

  test(
      'reads the camera, the date with its offset and the GPS position from a photo',
      () {
    final values = imageMetadataOf(syntheticJpeg());
    expect(values['capture'], containsPair('make', 'Synthetic'));
    expect(values['capture'], containsPair('model', 'Test Phone 1'));
    expect(values['capture'],
        containsPair('takenAt', '2024:09:01 10:22:33+01:00'));
    expect(values['capture'], containsPair('iso', 64));
    expect(values['capture'], containsPair('exposureTime', 0.008));
    expect(values['location'],
        {'latitude': 0.5, 'longitude': -0.25, 'accuracy': 8.0});
    expect(values['hadLocation'], true);
  });

  test('says there was no location when the photo carried none', () {
    final values = imageMetadataOf(syntheticJpeg(withGps: false));
    expect(values['hadLocation'], false);
    expect(values.containsKey('location'), false);
  });

  test('reads the original\'s type, size and extension, never its name', () {
    final jpeg = syntheticJpeg();
    final values = originalFileMetadata(jpeg, name: 'Jane Doe passport.JPG')!;
    expect(values['file'], {
      'mimeType': 'image/jpeg',
      'sizeBytes': jpeg.length,
      'extension': 'jpg'
    });
    expect(values.toString(), isNot(contains('Jane')));
  });

  test('sends the details kept for re-encoded bytes, read from their original',
      () async {
    final original = syntheticJpeg();
    final sent = Uint8List.fromList([0xff, 0xd8, 1, 2, 3, 4, 0xff, 0xd9]);
    rememberFileMetadata(sent, originalFileMetadata(original));
    // Read back from a file: equal bytes, another list.
    final details = await uploadFileMetadata(Uint8List.fromList(sent),
        'image/jpeg', 'document_front', UploadCapture.camera);
    expect((details!['capture'] as Map)['make'], 'Synthetic');
    expect((details['file'] as Map)['sizeBytes'], original.length);
  });

  test(
      'reads a picked file or a PDF as sent, and a re-encoded camera still gives nothing',
      () async {
    final picked = await uploadFileMetadata(syntheticJpeg(), 'image/jpeg',
        'proof_of_address', UploadCapture.upload);
    expect((picked!['capture'] as Map)['make'], 'Synthetic');
    final pdf = await uploadFileMetadata(
        Uint8List.fromList('%PDF-1.7 synthetic'.codeUnits),
        'application/pdf',
        'proof_of_address',
        UploadCapture.upload);
    expect(pdf, {
      'file': {'mimeType': 'application/pdf', 'sizeBytes': 18}
    });
    final plain = img.encodeJpg(img.Image(width: 4, height: 4));
    expect(
        await uploadFileMetadata(plain, 'image/jpeg', 'selfie', null), isNull);
  });

  test('never throws on bytes it cannot read', () {
    expect(findExifTiff(Uint8List.fromList([1, 2, 3])), isNull);
    final broken = Uint8List.fromList([
      ...'Exif'.codeUnits,
      0,
      0,
      0x4d,
      0x4d,
      0,
      0x2a,
      0,
      0,
      0,
      8,
      0xff,
      0xff
    ]);
    expect(() => imageMetadataOf(broken), returnsNormally);
  });

  test('writes the local time with its offset', () {
    expect(localIsoWithOffset(DateTime(2026, 1, 2, 3, 4, 5)),
        matches(RegExp(r'^2026-01-02T03:04:05[+-]\d{2}:\d{2}$')));
  });
}
