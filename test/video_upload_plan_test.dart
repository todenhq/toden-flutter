import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/capture_config.dart';
import 'package:toden_flutter/src/services/media_compress_service.dart'
    show kMaxUploadBytes, kMinVideoBytes;
import 'package:toden_flutter/src/services/video_upload_plan.dart';
import 'package:video_compress/video_compress.dart';

// ─── A recorded clip reaches Core whenever something that fits can be sent ──
//
// Core sends a passed verification to review when a scanned side has no
// recording, so every clip dropped here costs an honest applicant a manual
// review. A clip used to be dropped when its file was read as empty (still
// being written), and the original was sent whatever its size when the
// encoder failed, which for an iPhone clip is over Core's limit.

const _mb = 1024 * 1024;

/// What each encode gives: a size in bytes, null to fail, or -1 to take 30 s
/// and then fail (a timeout).
class _Ops implements VideoShrinkOps<String> {
  _Ops(this.lengths, this.results);

  /// The original's length at each measurement; the last one repeats.
  final List<int> lengths;
  final List<int?> results;
  final tried = <String>[];
  final timeouts = <Duration>[];
  final pauses = <Duration>[];
  var reads = 0;
  var measured = 0;
  DateTime clock = DateTime(2026, 12, 8);

  int get _length => lengths[measured < lengths.length ? measured : lengths.length - 1];

  @override
  Future<int> lengthOf(String path) async {
    final length = _length;
    measured++;
    return length;
  }

  @override
  Future<Uint8List> read(String path) async {
    reads++;
    return Uint8List(lengths.last);
  }

  @override
  Future<Uint8List?> compress(String path, String preset, Duration timeout) async {
    final result = tried.length < results.length ? results[tried.length] : null;
    tried.add(preset);
    timeouts.add(timeout);
    if (result == -1) {
      clock = clock.add(const Duration(seconds: 30));
      return null;
    }
    return result == null ? null : Uint8List(result);
  }

  @override
  Future<void> pause(Duration duration) async => pauses.add(duration);
}

const _limits = VideoShrinkLimits<String>(
  targetBytes: 5 * _mb,
  maxBytes: 25 * _mb,
  minBytes: 10000,
  presets: ['medium', '640x480', 'low'],
  budget: Duration(seconds: 45),
);

Future<PreparedVideo?> _prepare(_Ops ops) =>
    prepareVideoForUpload('/clip.mp4', ops: ops, limits: _limits, now: () => ops.clock);

void main() {
  group('prepareVideoForUpload', () {
    test('sends a clip already under the target as it is, with no encode', () async {
      final ops = _Ops([2 * _mb], []);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 2 * _mb);
      expect(prepared.shrunk, isFalse);
      expect(ops.tried, isEmpty);
    });

    test('waits for a file still being written before reading it', () async {
      // A recorder can hand over its path before the file is finished: read
      // at once, it was empty and the clip was dropped.
      final ops = _Ops([0, 0, 1 * _mb, 2 * _mb, 2 * _mb], []);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 2 * _mb);
      expect(ops.pauses.length, 4);
    });

    test('an empty recording is reported as empty, after waiting for it', () async {
      final ops = _Ops([0], []);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes, isEmpty);
      expect(ops.pauses.length, _limits.settleChecks);
      expect(ops.tried, isEmpty);
    });

    test('sends the first encode under the target', () async {
      final ops = _Ops([30 * _mb], [3 * _mb]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 3 * _mb);
      expect(prepared.shrunk, isTrue);
      expect(ops.tried, ['medium']);
    });

    test('goes on past an encode that fails, or writes nothing', () async {
      // The Android encoder answers "done" with an empty file when it judges
      // the clip needs no work.
      final ops = _Ops([30 * _mb], [null, 0, 2 * _mb]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 2 * _mb);
      expect(ops.tried, ['medium', '640x480', 'low']);
    });

    test('tries the next preset when an encode is still over the target', () async {
      final ops = _Ops([30 * _mb], [7 * _mb, 4 * _mb]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 4 * _mb);
      expect(ops.tried, ['medium', '640x480']);
    });

    test('sends the smallest encode that fits Core when none reached the target', () async {
      final ops = _Ops([30 * _mb], [9 * _mb, 7 * _mb, 8 * _mb]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 7 * _mb);
      expect(prepared.shrunk, isTrue);
    });

    test('sends the original when every encode failed and it fits Core', () async {
      final ops = _Ops([12 * _mb], [null, null, null]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 12 * _mb);
      expect(prepared.shrunk, isFalse);
    });

    test('prefers the original to a larger encode', () async {
      final ops = _Ops([8 * _mb], [9 * _mb, null, null]);
      final prepared = await _prepare(ops);
      expect(prepared!.bytes.length, 8 * _mb);
      expect(prepared.shrunk, isFalse);
    });

    test('drops a clip only when nothing fits Core', () async {
      final ops = _Ops([40 * _mb], [30 * _mb, null, null]);
      expect(await _prepare(ops), isNull);
      expect(ops.reads, 0);
    });

    test('gives each encode only what is left of the budget, then stops', () async {
      final ops = _Ops([40 * _mb], [-1, -1, 2 * _mb]);
      expect(await _prepare(ops), isNull);
      expect(ops.tried, ['medium', '640x480']);
      expect(ops.timeouts, [const Duration(seconds: 45), const Duration(seconds: 15)]);
    });
  });

  group('SerialQueue', () {
    test('runs one task at a time, in order, and goes on after a failure', () async {
      final queue = SerialQueue();
      final log = <String>[];
      final release = Completer<void>();
      final first = queue.run(() async {
        log.add('first start');
        await release.future;
        log.add('first end');
        throw StateError('first failed');
      });
      final second = queue.run(() async {
        log.add('second');
        return 2;
      });
      await Future<void>.delayed(Duration.zero);
      expect(log, ['first start']);
      release.complete();
      await expectLater(first, throwsStateError);
      expect(await second, 2);
      expect(log, ['first start', 'first end', 'second']);
    });
  });

  group('video size settings', () {
    test("never send more than Core's upload takes, and aim for 5 MB", () {
      expect(kMaxUploadBytes, 25 * _mb); // kyc-core routes/sdk/upload.ts
      expect(kMinVideoBytes, 10000); // kyc-core liveness-capture MIN_RECORDING_BYTES
      expect(CaptureConfig.videoTargetBytes, 5 * _mb);
      expect(CaptureConfig.videoPresets.first, VideoQuality.MediumQuality);
      expect(CaptureConfig.videoPresets.last, VideoQuality.LowQuality);
    });

    test('the document and liveness uploads go through prepareVideo', () {
      final doc = File('lib/src/screens/document_capture_screen.dart').readAsStringSync();
      final liveness = File('lib/src/screens/liveness_screen.dart').readAsStringSync();
      expect(doc, contains('await prepareVideo('));
      expect(liveness, contains('await prepareVideo('));
      expect(doc, isNot(contains('compressVideoToBytes')));
    });

    test('every encode goes through the one queue', () {
      final src = File('lib/src/services/media_compress_service.dart').readAsStringSync();
      expect(RegExp(r'VideoCompress\.compressVideo\(').allMatches(src).length, 1);
      expect(src, contains('_encodeQueue.run('));
    });
  });

  group('Android recorders', () {
    // A frame of a stopped clip must never open an encoder on the next clip's
    // thread: its muxer truncates the stopped clip's file.
    for (final name in ['DocumentVideoRecorder.kt', 'LivenessRecorder.kt']) {
      test('$name encodes a frame only into the clip it was taken for', () {
        final src = File('android/src/main/kotlin/co/toden/flutter/$name').readAsStringSync();
        expect(src, contains('if (!recording || path != videoPath) return@post'));
        expect(src, contains('@Volatile private var videoPath'));
        expect(src, isNot(contains('encoderHandler?.post')));
      });
    }
  });
}
