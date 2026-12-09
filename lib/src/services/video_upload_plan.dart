import 'dart:async';
import 'dart:typed_data';

// Making a recorded clip fit to upload, kept apart from the plugins so the
// choices are tested on their own (test/video_upload_plan_test.dart).
// media_compress_service.dart runs it with the real files and video_compress.
//
// Core sends a passed verification to review when a document side was scanned
// with the camera and no recording of it arrived, so a clip that is dropped
// costs an honest applicant a manual review. A clip is therefore dropped only
// when it is empty, or when nothing that fits Core's upload limit could be made
// of it:
//
//   1. The recording is waited for until its file has stopped growing, so a
//      clip still being finalised is not read as empty or half written.
//   2. A clip already under the target is sent as it is, untouched: no
//      encoder is asked to do anything it might fail at.
//   3. Otherwise each preset is tried in turn, and the first result under the
//      target is sent. A preset that fails, times out or writes nothing (the
//      Android encoder can answer "done" with an empty file) goes on to the
//      next.
//   4. When none reached the target, the smallest result that fits Core's
//      limit is sent, the original included.

/// A video made ready to upload: its bytes, and whether they were shrunk
/// (false: these are the recording's own bytes, sent as they were).
typedef PreparedVideo = ({Uint8List bytes, bool shrunk});

/// What [prepareVideoForUpload] needs from the platform.
abstract interface class VideoShrinkOps<P> {
  /// The file's length in bytes; 0 when it is missing.
  Future<int> lengthOf(String path);

  Future<Uint8List> read(String path);

  /// [path] re-encoded with [preset], or null when it failed or took longer
  /// than [timeout]. Never runs two at once.
  Future<Uint8List?> compress(String path, P preset, Duration timeout);

  Future<void> pause(Duration duration);
}

class VideoShrinkLimits<P> {
  const VideoShrinkLimits({
    required this.targetBytes,
    required this.maxBytes,
    required this.minBytes,
    required this.presets,
    required this.budget,
    this.settleChecks = 8,
    this.settleInterval = const Duration(milliseconds: 150),
  });

  /// A clip is brought under this when it can be: quick on a phone hotspot.
  final int targetBytes;

  /// The largest file Core's upload takes; nothing bigger is ever sent.
  final int maxBytes;

  /// An encoder result smaller than this is no recording (a broken encode).
  final int minBytes;

  /// Tried in order until one is under [targetBytes].
  final List<P> presets;

  /// The time all the encodes of one clip may take together.
  final Duration budget;

  /// How often, and how far apart, the file is measured while it settles.
  final int settleChecks;
  final Duration settleInterval;
}

/// The bytes to upload for the recording at [path]. Empty bytes when the
/// recording is empty; null when nothing that fits Core's limit could be made.
Future<PreparedVideo?> prepareVideoForUpload<P>(
  String path, {
  required VideoShrinkOps<P> ops,
  required VideoShrinkLimits<P> limits,
  DateTime Function() now = DateTime.now,
}) async {
  final length = await _settledLength(path, ops, limits);
  if (length == 0) return (bytes: Uint8List(0), shrunk: false);
  if (length <= limits.targetBytes) {
    return (bytes: await ops.read(path), shrunk: false);
  }

  final started = now();
  Uint8List? best;
  for (final preset in limits.presets) {
    final left = limits.budget - now().difference(started);
    if (left <= Duration.zero) break;
    final out = await ops.compress(path, preset, left);
    if (out == null || out.length < limits.minBytes) continue;
    if (out.length <= limits.targetBytes) return (bytes: out, shrunk: true);
    if (best == null || out.length < best.length) best = out;
  }

  final bestFits = best != null && best.length <= limits.maxBytes;
  final originalFits = length <= limits.maxBytes;
  if (bestFits && (!originalFits || best.length < length)) {
    return (bytes: best, shrunk: true);
  }
  if (originalFits) return (bytes: await ops.read(path), shrunk: false);
  return null;
}

/// The recording's length once it has stopped changing: a native recorder can
/// hand over its path a moment before the file is fully written. 0 when the
/// file never appeared or stayed empty.
Future<int> _settledLength<P>(
  String path,
  VideoShrinkOps<P> ops,
  VideoShrinkLimits<P> limits,
) async {
  var last = await ops.lengthOf(path);
  for (var i = 0; i < limits.settleChecks; i++) {
    await ops.pause(limits.settleInterval);
    final next = await ops.lengthOf(path);
    if (next > 0 && next == last) return next;
    last = next;
  }
  return last;
}

/// Runs one task at a time, in the order they were given. video_compress
/// takes one encode at a time and throws for a second, so every encode in the
/// SDK goes through one of these.
class SerialQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() task) {
    final result = _tail.then((_) => task());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
