// The silent front-camera frame's own details (services/file_metadata),
// kept by the bytes uploaded: Android's frame is re-encoded from a camera
// still, read for its EXIF first; iOS's is encoded from a stream frame, which
// has none, so it records what the capture knows (the frame's size, the
// moment, the camera's facing). Synthetic photos only.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:toden_flutter/src/services/file_metadata/file_metadata.dart';
import 'package:toden_flutter/src/services/silent_front_camera.dart';

final _taken = DateTime(2024, 9, 1, 10, 22, 40);

Uint8List _still({bool exif = true}) {
  final image = img.Image(width: 96, height: 128);
  img.fill(image, color: img.ColorRgb8(90, 90, 90));
  if (exif) {
    image.exif.imageIfd[0x010f] = img.IfdValueAscii('Synthetic');
    image.exif.imageIfd[0x0110] = img.IfdValueAscii('Test Phone 1');
    image.exif.exifIfd[0x9003] = img.IfdValueAscii('2024:09:01 10:22:33');
    image.exif.exifIfd[0x9011] = img.IfdValueAscii('+01:00');
  }
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  setUp(resetFileMetadata);

  test('Android: the still\'s EXIF is kept for the re-encoded frame, with the facing', () async {
    final jpeg = await encodeSilentStill(_still(), takenAt: _taken, facing: 'front');
    final sent = await uploadFileMetadata(jpeg, 'image/jpeg', 'silent_capture', null);
    final capture = sent!['capture'] as Map<String, Object>;
    expect(capture, containsPair('make', 'Synthetic'));
    expect(capture, containsPair('takenAt', '2024:09:01 10:22:33+01:00'));
    expect(capture, containsPair('facing', 'front'));
    expect(sent['file'], containsPair('mimeType', 'image/jpeg'));
  });

  test('Android: a still with no EXIF still says when and with which camera side', () async {
    final jpeg = await encodeSilentStill(_still(exif: false), takenAt: _taken, facing: 'front');
    final sent = await uploadFileMetadata(jpeg, 'image/jpeg', 'silent_capture', null);
    expect(sent!['capture'], {'takenAt': localIsoWithOffset(_taken), 'facing': 'front'});
  });

  test('iOS: a stream frame records its size, the moment and the facing', () async {
    const width = 64, height = 96;
    final bgra = Uint8List(width * height * 4)..fillRange(0, width * height * 4, 120);
    final jpeg = await encodeSilentStreamFrame(
      bytes: bgra,
      width: width,
      height: height,
      bytesPerRow: width * 4,
      takenAt: _taken,
      facing: 'front',
    );
    final sent = await uploadFileMetadata(jpeg!, 'image/jpeg', 'silent_capture', null);
    expect(sent, {
      'capture': {
        'frameWidth': width,
        'frameHeight': height,
        'takenAt': localIsoWithOffset(_taken),
        'facing': 'front',
      }
    });
  });

  test('both camera paths go through the encoders that keep the details', () {
    final source = File('lib/src/services/silent_front_camera.dart').readAsStringSync();
    final grab = source.substring(source.indexOf('Future<Uint8List?> _grab('),
        source.indexOf('Future<Uint8List?> encodeSilentStreamFrame('));
    expect(grab, contains('return encodeSilentStreamFrame('));
    expect(grab, contains('return encodeSilentStill(bytes'));
    expect(grab, isNot(contains('processSelfieFrame(')));
    expect(grab, isNot(contains('processSelfieStreamStill(')));
  });
}
