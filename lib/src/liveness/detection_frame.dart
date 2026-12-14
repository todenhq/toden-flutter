import 'dart:math' as math;
import 'dart:typed_data';

// ─── The frame the face detector is sent ─────────────────────────────────────
//
// The iPhone's liveness frames are 1080p BGRA (CaptureConfig.livenessResolution
// is `veryHigh`, kept for the selfie and the recording), about 8 MB each.
// Sending one whole to the native detector cost a copy into the channel's
// message, another out of it and a third into the detector's pixel buffer,
// and Vision then searched 2 million pixels for a face that a quarter of them
// shows as well. The detector is sent the frame cut down to a short side of at
// least [kDetectionShortSide] instead (a 2 x 2 average per detection pixel:
// 1080 x 1920 becomes 540 x 960, 2 MB). The camera frame itself is never
// changed: the selfie, its sharpness, the colour, light and flash readings and
// the recording all keep the full frame.
//
// Everything the detectors answer is normalised to the frame (the face box's
// centre and width as fractions, angles in degrees, eye and smile scores), so
// the answer reads the same on either frame. [DetectionFrame.fullX] and
// [DetectionFrame.fullY] carry a fraction of the sent frame onto the camera
// frame exactly, for a camera size the step does not divide.
//
// Pure (dart:typed_data only), so it is tested and timed on its own.

/// The detection frame's short side is never cut below this. Vision and the
/// on-device face models find a face, its landmarks and its pose as well here
/// as at 1080p: an applicant's face spans 160 to 320 of these pixels.
const int kDetectionShortSide = 540;

/// How many camera pixels along a side make one detection pixel: the largest
/// whole step that keeps the short side at [kDetectionShortSide] or more.
/// 1 (a frame of 720p or less) means the frame is sent as it is.
int detectionStep(int width, int height) {
  final shortSide = math.min(width, height);
  return math.max(1, shortSide ~/ kDetectionShortSide);
}

/// One plane of a [DetectionFrame], in the camera plugin's terms.
class DetectionPlane {
  final Uint8List bytes;
  final int bytesPerRow;
  final int? bytesPerPixel;

  const DetectionPlane(this.bytes, {required this.bytesPerRow, this.bytesPerPixel});
}

/// The frame the detector is sent, and how it sits on the camera frame.
class DetectionFrame {
  /// The sent frame's size.
  final int width;
  final int height;

  /// Camera pixels per detection pixel along each side (1 = not cut down).
  final int step;

  /// The camera frame's size.
  final int fullWidth;
  final int fullHeight;

  final List<DetectionPlane> planes;

  const DetectionFrame({
    required this.width,
    required this.height,
    required this.step,
    required this.fullWidth,
    required this.fullHeight,
    required this.planes,
  });

  /// A horizontal fraction (0..1) of the sent frame, as a fraction of the
  /// camera frame. A detection pixel covers [step] camera pixels, so the sent
  /// frame spans `width * step` of the camera frame's [fullWidth].
  double fullX(double x) => x * width * step / fullWidth;

  /// A vertical fraction (0..1) of the sent frame, as one of the camera frame.
  double fullY(double y) => y * height * step / fullHeight;

  /// The pixel of the camera frame a pixel of the sent frame starts at.
  ({int x, int y}) fullPixel(int x, int y) => (x: x * step, y: y * step);
}

/// A 4-byte-per-pixel frame (the iPhone stream's BGRA) as the detector's
/// frame. Each detection pixel is the average of the 2 x 2 camera pixels at
/// the start of its step x step block (the whole block when the step is 2,
/// the iPhone's 1080p), per channel, so the cut-down frame keeps the edges a
/// nearest-pixel pick would break into stairs. A step of 1 returns the bytes
/// as they are, uncopied.
DetectionFrame bgraForDetection(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  int? step,
}) {
  final s = step ?? detectionStep(width, height);
  if (s <= 1) {
    return DetectionFrame(
      width: width,
      height: height,
      step: 1,
      fullWidth: width,
      fullHeight: height,
      planes: [DetectionPlane(bytes, bytesPerRow: bytesPerRow, bytesPerPixel: 4)],
    );
  }
  final ow = width ~/ s;
  final oh = height ~/ s;
  final out = Uint32List(ow * oh);
  _averagePairs(ByteData.sublistView(bytes), bytesPerRow, out, ow, oh, s);
  return DetectionFrame(
    width: ow,
    height: oh,
    step: s,
    fullWidth: width,
    fullHeight: height,
    planes: [
      DetectionPlane(out.buffer.asUint8List(), bytesPerRow: ow * 4, bytesPerPixel: 4),
    ],
  );
}

/// The 2 x 2 average, two pixels (8 bytes) a load: one 64-bit read from each
/// row takes a pixel and its right neighbour, `(x & y) + (((x ^ y) & 0xFE..) >> 1)`
/// is the floor of each byte's mean with no carry between bytes (the two rows),
/// and the same over the two 32-bit halves gives the pixel (the two columns).
/// Read through [ByteData], so it runs alike whatever the bytes' alignment
/// (the camera plugin's plane is a view into its message, at any offset).
/// The 1080p frame takes about 1.7 ms AOT on an Apple-silicon Mac, as long as
/// the channel took to encode the whole frame, and the message is a quarter.
void _averagePairs(
    ByteData src, int bytesPerRow, Uint32List out, int ow, int oh, int s) {
  const byteLanes = 0xFEFEFEFEFEFEFEFE;
  const lanes = 0xFEFEFEFE;
  final stepBytes = s * 4;
  var o = 0;
  for (var oy = 0; oy < oh; oy++) {
    var top = oy * s * bytesPerRow;
    var bottom = top + bytesPerRow;
    for (var ox = 0; ox < ow; ox++) {
      final x = src.getUint64(top, Endian.little);
      final y = src.getUint64(bottom, Endian.little);
      final rows = (x & y) + (((x ^ y) & byteLanes) >>> 1);
      final left = rows & 0xFFFFFFFF;
      final right = rows >>> 32;
      out[o++] = (left & right) + (((left ^ right) & lanes) >> 1);
      top += stepBytes;
      bottom += stepBytes;
    }
  }
}

/// An NV21 frame (a [width] x [height] luma plane, rows [bytesPerRow] apart,
/// then the interleaved V/U plane at half size) as the detector's frame, by
/// taking every step-th sample. The sent size is kept even, as NV21 needs.
/// Null when the bytes are not a whole NV21 frame; the caller then sends the
/// frame as it is.
DetectionFrame? nv21ForDetection(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  int? step,
}) {
  final s = step ?? detectionStep(width, height);
  final lumaSize = bytesPerRow * height;
  if (bytesPerRow < width || bytes.length < lumaSize + bytesPerRow * (height ~/ 2)) {
    return null;
  }
  if (s <= 1) {
    return DetectionFrame(
      width: width,
      height: height,
      step: 1,
      fullWidth: width,
      fullHeight: height,
      planes: [DetectionPlane(bytes, bytesPerRow: bytesPerRow)],
    );
  }
  final ow = (width ~/ s) & ~1;
  final oh = (height ~/ s) & ~1;
  final out = Uint8List(ow * oh * 3 ~/ 2);
  var o = 0;
  for (var oy = 0; oy < oh; oy++) {
    final row = oy * s * bytesPerRow;
    for (var ox = 0; ox < ow; ox++) {
      out[o++] = bytes[row + ox * s];
    }
  }
  // A V/U pair covers 2 x 2 luma samples; the sent pair (cx, cy) covers sent
  // luma (2cx, 2cy), which is camera luma (2cx * s, 2cy * s): pair (cx * s, cy * s).
  for (var cy = 0; cy < oh ~/ 2; cy++) {
    final row = lumaSize + cy * s * bytesPerRow;
    for (var cx = 0; cx < ow ~/ 2; cx++) {
      final i = row + cx * s * 2;
      out[o++] = bytes[i];
      out[o++] = bytes[i + 1];
    }
  }
  return DetectionFrame(
    width: ow,
    height: oh,
    step: s,
    fullWidth: width,
    fullHeight: height,
    planes: [DetectionPlane(out, bytesPerRow: ow)],
  );
}
