import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../liveness/selfie_pick.dart' show PixelRect;

// ─── A region of a camera frame, read straight from its bytes ────────────────
//
// The iPhone's liveness frames are 1080p BGRA (CaptureConfig.livenessResolution),
// 8 MB each. Turning one into the selfie through the image package's general
// path (Image.fromBytes, which reorders every pixel's channels, then copyCrop,
// then copyResize with averaging) took about a third of a second before the
// JPEG encoder even started, measured AOT on an Apple-silicon Mac (2026-12-12:
// 130 + 78 + 129 ms), while the person looked at a camera that had stopped
// asking anything of them. Reading the region and averaging it down in one
// pass over the bytes gives the same pixels in about 6 ms. Pure, so it runs
// in the encoder's isolate and is tested on its own.

/// [rect] of a 4-byte-per-pixel frame ([width] x [height], rows
/// [bytesPerRow] apart), scaled to [outWidth] x [outHeight] by averaging the
/// source pixels each output pixel covers (the image package's
/// `Interpolation.average`), mirrored left to right when [mirror], as a
/// 3-channel RGB image ready for the JPEG encoder. [bgra] says the frame's
/// channel order (the iPhone stream); otherwise RGBA. The rectangle is
/// clamped to the frame. Never enlarges: an output larger than [rect] is
/// taken at [rect]'s size.
img.Image frameRegionRgb(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  required PixelRect rect,
  required int outWidth,
  required int outHeight,
  bool bgra = true,
  bool mirror = false,
}) {
  final left = rect.x.clamp(0, width - 1);
  final top = rect.y.clamp(0, height - 1);
  final right = (rect.x + rect.width).clamp(left + 1, width);
  final bottom = (rect.y + rect.height).clamp(top + 1, height);
  final regionWidth = right - left;
  final regionHeight = bottom - top;
  final ow = outWidth.clamp(1, regionWidth);
  final oh = outHeight.clamp(1, regionHeight);

  // The source columns each output column covers, mirrored when asked.
  final xFrom = Int32List(ow);
  final xTo = Int32List(ow);
  for (var ox = 0; ox < ow; ox++) {
    final from = left + (ox * regionWidth) ~/ ow;
    var to = left + ((ox + 1) * regionWidth) ~/ ow;
    if (to <= from) to = from + 1;
    final at = mirror ? ow - 1 - ox : ox;
    xFrom[at] = from;
    xTo[at] = to;
  }

  final red = bgra ? 2 : 0;
  final blue = bgra ? 0 : 2;
  final out = Uint8List(ow * oh * 3);
  var o = 0;
  for (var oy = 0; oy < oh; oy++) {
    final yFrom = top + (oy * regionHeight) ~/ oh;
    var yTo = top + ((oy + 1) * regionHeight) ~/ oh;
    if (yTo <= yFrom) yTo = yFrom + 1;
    for (var ox = 0; ox < ow; ox++) {
      final from = xFrom[ox];
      final to = xTo[ox];
      var r = 0, g = 0, b = 0, n = 0;
      for (var y = yFrom; y < yTo; y++) {
        var i = y * bytesPerRow + from * 4;
        for (var x = from; x < to; x++) {
          if (i + 3 >= bytes.length) break;
          r += bytes[i + red];
          g += bytes[i + 1];
          b += bytes[i + blue];
          n++;
          i += 4;
        }
      }
      if (n > 0) {
        out[o] = r ~/ n;
        out[o + 1] = g ~/ n;
        out[o + 2] = b ~/ n;
      }
      o += 3;
    }
  }
  return img.Image.fromBytes(
    width: ow,
    height: oh,
    bytes: out.buffer,
    numChannels: 3,
  );
}
