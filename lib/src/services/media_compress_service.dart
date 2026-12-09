import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:video_compress/video_compress.dart';

import '../config/capture_config.dart';
import 'video_upload_plan.dart';

export 'video_upload_plan.dart' show PreparedVideo;

/// Post-capture compression for videos and still images.
///
/// Compression strategy (see [CaptureConfig] for the knobs):
///   * **Video** — sent as it is when already under
///     [CaptureConfig.videoTargetBytes], else re-encoded with
///     [CaptureConfig.videoPresets] in turn (video_upload_plan.dart).
///   * **Selfie still** — moderate. JPEG quality 80 within 1080×1080.
///   * **Document still** — conservative (OCR-critical). JPEG quality 90, never
///     scaled below 1080 px, so small text (ID numbers, dates) stays readable.
///
/// Both `video_compress` and `flutter_image_compress` run their heavy work on
/// native platform threads, so awaiting them does not block the Dart UI
/// isolate — callers should still show their existing loading state.

// ─── Debug size logging ─────────────────────────────────────────────────────

void _logSize(String label, int beforeBytes, int afterBytes) {
  if (!kDebugMode) return;
  String kb(int b) => '${(b / 1024).toStringAsFixed(1)} KB';
  final pct = beforeBytes > 0
      ? (100 - afterBytes / beforeBytes * 100).toStringAsFixed(0)
      : '0';
  debugPrint('[Verification] $label: ${kb(beforeBytes)} → ${kb(afterBytes)} (-$pct%)');
}

// ─── Video ──────────────────────────────────────────────────────────────────

/// The largest file Core's upload takes (kyc-core routes/sdk/upload.ts): a
/// larger one is refused outright, so retrying it cannot help.
const int kMaxUploadBytes = 25 * 1024 * 1024;

/// An encoder result smaller than this is no recording to Core (its
/// MIN_RECORDING_BYTES).
const int kMinVideoBytes = 10000;

/// The bytes to upload for the recording at [inputPath]: the clip as it is
/// when already small, else the first encode under the target, else the
/// smallest file that fits [kMaxUploadBytes] (video_upload_plan.dart). Empty
/// bytes when the recording is empty; null when nothing that fits could be
/// made. [label] is used only for debug logging.
///
/// It used to fall back to the original on any encoder failure whatever its
/// size, and the original of an iPhone clip is over Core's limit; and a clip
/// whose file was still being written could be read as empty.
Future<PreparedVideo?> prepareVideo(String inputPath, {String label = 'video'}) async {
  final prepared = await prepareVideoForUpload<VideoQuality>(
    inputPath,
    ops: const _PluginVideoOps(),
    limits: const VideoShrinkLimits(
      targetBytes: CaptureConfig.videoTargetBytes,
      maxBytes: kMaxUploadBytes,
      minBytes: kMinVideoBytes,
      presets: CaptureConfig.videoPresets,
      budget: CaptureConfig.videoShrinkBudget,
    ),
  );
  if (kDebugMode) {
    final original = await _lengthOrZero(inputPath);
    if (prepared == null) {
      debugPrint('[Verification] $label: nothing under the upload limit (${original ~/ 1024} KB)');
    } else {
      _logSize(label, original, prepared.bytes.length);
    }
  }
  return prepared;
}

/// Every video_compress call in the SDK goes through this: the plugin takes
/// one encode at a time and throws for a second.
final SerialQueue _encodeQueue = SerialQueue();

/// How long a timed-out encode is given to stop before the next one starts.
const Duration _cancelSettle = Duration(seconds: 3);

Future<int> _lengthOrZero(String path) async {
  try {
    final file = File(path);
    return await file.exists() ? await file.length() : 0;
  } catch (_) {
    return 0;
  }
}

class _PluginVideoOps implements VideoShrinkOps<VideoQuality> {
  const _PluginVideoOps();

  @override
  Future<int> lengthOf(String path) => _lengthOrZero(path);

  @override
  Future<Uint8List> read(String path) => File(path).readAsBytes();

  @override
  Future<void> pause(Duration duration) => Future<void>.delayed(duration);

  @override
  Future<Uint8List?> compress(String path, VideoQuality preset, Duration timeout) {
    return _encodeQueue.run(() async {
      final work = VideoCompress.compressVideo(
        path,
        quality: preset,
        deleteOrigin: false,
      );
      try {
        final info = await work.timeout(timeout);
        // A cancelled encode answers with the INPUT's details (iOS).
        if (info == null || info.isCancel == true) return null;
        final outPath = info.path;
        if (outPath == null || outPath == path) return null;
        final out = File(outPath);
        if (!await out.exists()) return null;
        final bytes = await out.readAsBytes();
        // Read, so the next encode may reuse the name: on Android the plugin
        // names its output by the second and the input, and a second encode
        // of one clip in the same second writes over the first.
        unawaited(out.delete().then((_) {}, onError: (Object _) {}));
        return bytes;
      } on TimeoutException {
        await VideoCompress.cancelCompression();
        // The plugin stays busy until the native side answers.
        await work.then((_) {}, onError: (Object _) {}).timeout(
              _cancelSettle,
              onTimeout: () {},
            );
        return null;
      } catch (_) {
        // A failed encode, or the plugin refusing a second one (StateError).
        return null;
      }
    });
  }
}

// ─── Still images ─────────────────────────────────────────────────────────────
//
// The SELFIE still is handled by `processSelfieImage` in image_service.dart
// (orientation + exposure lift + sharp encode), not here — it needs pixel-level
// brightness work that flutter_image_compress can't do.

/// Compresses a DOCUMENT still — conservative/OCR-critical (quality 90, never
/// scaled below 1080 px). Returns the original bytes unchanged if compression
/// fails so OCR never receives nothing.
Future<Uint8List> compressDocumentImage(Uint8List bytes, {String label = 'document still'}) async {
  try {
    final out = await FlutterImageCompress.compressWithList(
      bytes,
      quality: CaptureConfig.documentImageQuality,
      minWidth: CaptureConfig.documentMinWidth,
      minHeight: CaptureConfig.documentMinHeight,
    );
    if (out.isEmpty) return bytes;
    _logSize(label, bytes.length, out.length);
    return out;
  } catch (_) {
    return bytes;
  }
}
