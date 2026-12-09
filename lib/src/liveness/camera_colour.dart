import 'dart:math' as math;
import 'dart:typed_data';

// Is the camera showing colour? A feed with none is refused before the
// liveness starts and before a document is captured.
//
// Why (2026-12-09): a whole liveness recording came in black and white. It was
// an infrared camera (a computer's face-unlock camera, or night vision in a
// dark room): the skin glows evenly and there is no colour anywhere. Nothing
// checked colour, so it passed, and the checks after it that need colour (the
// screen-flash reflections, the face match against a colour ID) could not
// work. On that feed the mean chroma stayed under 0.8 on every frame, where a
// colour face reads in the tens.
//
// The measure is chroma, the distance of a pixel's colour from grey:
// hypot(Cb - 128, Cr - 128) with ITU-R BT.601 Cb and Cr on the 0..255 scale.
// Grey (R = G = B) is 0. A YUV frame carries Cb and Cr directly, so its
// chroma is read off the U and V planes (their order does not matter to the
// distance). The Android liveness recorder only reports the face's mean
// colour; the chroma of a mean colour is never more than the mean chroma, so
// the same floor is safe for both.
//
// One reading never decides: [CameraColourRules.confirmReadings] colourless
// readings in a row (about a second) say there is no colour, while one colour
// reading says there is. Samples too dark or too washed out to show colour are
// not counted, and a region with too few left is not judged at all (the
// lighting notice speaks to it). The measure and the line are Core's (the
// selfie capture check and the liveness review), so the SDK refuses what Core
// would. Mirrors the web SDK's
// lib/camera-colour.ts and the React Native SDK's liveness/cameraColour.ts,
// all three tested against the same vectors (test/camera_colour_vectors.json):
// change a rule here and in both.
//
// PURE: no Flutter. The screens feed it pixels.

/// The rules, pinned by test/camera_colour_vectors.json in every SDK.
abstract final class CameraColourRules {
  /// Mean chroma below this is no colour. The same line as Core's selfie and
  /// recording checks: the infrared feed read 0.3 to 0.8, colour faces 11 and
  /// up.
  static const double chromaFloor = 3;

  /// A sample darker than this is not counted: a colour camera loses its
  /// colour in the dark too.
  static const double lumaMin = 40;

  /// A sample brighter than this is not counted: a washed-out picture is
  /// white whatever the camera.
  static const double lumaMax = 240;

  /// A region with fewer counted samples than this share of its own is too
  /// dark (or bright) to judge.
  static const double minLitShare = 0.2;

  /// Nor one with fewer counted samples than this.
  static const int minLitSamples = 64;

  /// Colourless readings in a row before the feed is said to have no colour.
  static const int confirmReadings = 4;

  /// Colour readings in a row before a feed said to have none is believed
  /// again.
  static const int recoverReadings = 2;

  /// How often the feed is read, so [confirmReadings] is about one second.
  static const int sampleIntervalMs = 250;
}

/// What one reading says.
enum ColourReading { colour, colourless, unjudged }

/// What the readings so far say: not decided yet, colour, or no colour.
enum ColourVerdict { pending, colour, noColour }

/// The readings so far.
class ColourState {
  const ColourState({
    this.verdict = ColourVerdict.pending,
    this.colourless = 0,
    this.coloured = 0,
  });

  final ColourVerdict verdict;

  /// Colourless readings in a row.
  final int colourless;

  /// Colour readings in a row.
  final int coloured;

  @override
  bool operator ==(Object other) =>
      other is ColourState &&
      other.verdict == verdict &&
      other.colourless == colourless &&
      other.coloured == coloured;

  @override
  int get hashCode => Object.hash(verdict, colourless, coloured);
}

const ColourState kInitialColourState = ColourState();

/// A mean luma and chroma, 0..255; both `-1` when nothing was measured.
class ColourMeasure {
  const ColourMeasure(this.luma, this.chroma);

  static const none = ColourMeasure(-1, -1);

  final double luma;
  final double chroma;

  ColourReading get reading => readColour(luma, chroma);
}

/// ITU-R BT.601 luma of one colour, 0..255.
double lumaOf(num r, num g, num b) => 0.299 * r + 0.587 * g + 0.114 * b;

/// Chroma of one colour: its distance from grey on the BT.601 Cb/Cr plane.
double chromaOf(num r, num g, num b) {
  final cb = -0.168736 * r - 0.331264 * g + 0.5 * b;
  final cr = 0.5 * r - 0.418688 * g - 0.081312 * b;
  return math.sqrt(cb * cb + cr * cr);
}

/// One reading from a mean luma and a chroma. Anything not a real
/// measurement is not judged.
ColourReading readColour(double luma, double chroma) {
  if (!luma.isFinite || !chroma.isFinite || luma < 0 || chroma < 0) {
    return ColourReading.unjudged;
  }
  if (luma < CameraColourRules.lumaMin || luma > CameraColourRules.lumaMax) {
    return ColourReading.unjudged;
  }
  return chroma < CameraColourRules.chromaFloor
      ? ColourReading.colourless
      : ColourReading.colour;
}

/// One reading from a single mean colour (the Android recorder's face patch).
ColourReading readColourOfRgb(List<double>? rgb) {
  if (rgb == null || rgb.length < 3) return ColourReading.unjudged;
  if (rgb.take(3).any((c) => !c.isFinite || c < 0)) {
    return ColourReading.unjudged;
  }
  return readColour(
      lumaOf(rgb[0], rgb[1], rgb[2]), chromaOf(rgb[0], rgb[1], rgb[2]));
}

/// Whether a sample of this luma is counted: neither too dark nor washed out
/// to show colour.
bool isLitLuma(double luma) =>
    luma >= CameraColourRules.lumaMin && luma <= CameraColourRules.lumaMax;

/// Whether enough of a region's samples were counted to judge it.
bool enoughLit(int lit, int total) =>
    lit >= CameraColourRules.minLitSamples &&
    lit >= total * CameraColourRules.minLitShare;

/// The sparse grid both frame measures walk: the centre half of the frame,
/// where the face (or the document) is held, about 24 by 24 samples (never
/// fewer than [CameraColourRules.minLitSamples] in a frame of any real size).
({int x0, int x1, int y0, int y1, int sx, int sy}) _centreGrid(int w, int h) {
  final x0 = w ~/ 4, x1 = w * 3 ~/ 4;
  final y0 = h ~/ 4, y1 = h * 3 ~/ 4;
  return (
    x0: x0,
    x1: x1,
    y0: y0,
    y1: y1,
    sx: math.max(1, (x1 - x0) ~/ 24),
    sy: math.max(1, (y1 - y0) ~/ 24),
  );
}

/// Mean luma and mean per-pixel chroma of a BGRA8888 frame (the iOS camera
/// stream), over the centre half on a sparse grid, counting only the lit
/// samples; [ColourMeasure.none] when too few are lit.
ColourMeasure measureBgra(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  int bytesPerPixel = 4,
}) {
  if (width <= 0 || height <= 0) return ColourMeasure.none;
  final g = _centreGrid(width, height);
  var luma = 0.0, chroma = 0.0;
  var lit = 0, total = 0;
  for (var y = g.y0; y < g.y1; y += g.sy) {
    final row = y * bytesPerRow;
    for (var x = g.x0; x < g.x1; x += g.sx) {
      final p = row + x * bytesPerPixel;
      if (p + 2 >= bytes.length) continue;
      total++;
      final b = bytes[p], gr = bytes[p + 1], r = bytes[p + 2];
      final l = lumaOf(r, gr, b);
      if (!isLitLuma(l)) continue;
      luma += l;
      chroma += chromaOf(r, gr, b);
      lit++;
    }
  }
  return enoughLit(lit, total)
      ? ColourMeasure(luma / lit, chroma / lit)
      : ColourMeasure.none;
}

/// One plane of a YUV frame: its bytes, row stride and pixel stride, and
/// where its data starts (NV21 keeps its interleaved chroma after the luma, in
/// the same buffer).
class YuvPlane {
  const YuvPlane(this.bytes,
      {required this.bytesPerRow, this.bytesPerPixel = 1, this.offset = 0});

  final Uint8List bytes;
  final int bytesPerRow;
  final int bytesPerPixel;
  final int offset;
}

/// Mean luma and mean per-sample chroma, hypot(U - 128, V - 128), of a 4:2:0
/// YUV frame (Android), over the centre half on a sparse grid, counting only
/// the lit samples; [ColourMeasure.none] when too few are lit. The chroma
/// planes are half the size of the luma plane each way.
ColourMeasure measureYuv420({
  required int width,
  required int height,
  required YuvPlane y,
  required YuvPlane u,
  required YuvPlane v,
}) {
  if (width <= 0 || height <= 0) return ColourMeasure.none;
  final g = _centreGrid(width, height);
  var luma = 0.0, chroma = 0.0;
  var lit = 0, total = 0;
  for (var py = g.y0; py < g.y1; py += g.sy) {
    for (var px = g.x0; px < g.x1; px += g.sx) {
      final yi = y.offset + py * y.bytesPerRow + px * y.bytesPerPixel;
      final ui = u.offset + (py ~/ 2) * u.bytesPerRow + (px ~/ 2) * u.bytesPerPixel;
      final vi = v.offset + (py ~/ 2) * v.bytesPerRow + (px ~/ 2) * v.bytesPerPixel;
      if (yi >= y.bytes.length || ui >= u.bytes.length || vi >= v.bytes.length) {
        continue;
      }
      total++;
      final l = y.bytes[yi].toDouble();
      if (!isLitLuma(l)) continue;
      final cu = u.bytes[ui] - 128, cv = v.bytes[vi] - 128;
      luma += l;
      chroma += math.sqrt(cu * cu + cv * cv);
      lit++;
    }
  }
  return enoughLit(lit, total)
      ? ColourMeasure(luma / lit, chroma / lit)
      : ColourMeasure.none;
}

/// The state after one more reading.
ColourState nextColourState(ColourState state, ColourReading reading) {
  switch (reading) {
    case ColourReading.unjudged:
      return state;
    case ColourReading.colour:
      final coloured = state.coloured + 1;
      final stillNone = state.verdict == ColourVerdict.noColour &&
          coloured < CameraColourRules.recoverReadings;
      return ColourState(
        verdict: stillNone ? ColourVerdict.noColour : ColourVerdict.colour,
        coloured: coloured,
      );
    case ColourReading.colourless:
      final colourless = state.colourless + 1;
      return ColourState(
        verdict: colourless >= CameraColourRules.confirmReadings
            ? ColourVerdict.noColour
            : state.verdict,
        colourless: colourless,
      );
  }
}

/// Whether the liveness (or a document capture) must wait. It waits while the
/// feed has no colour, and while a first colourless reading has not yet been
/// answered either way, so the liveness can never start in the second it
/// takes to decide. A colour feed's stray grey frame does not hold it.
bool colourHoldsStart(ColourState state) =>
    state.verdict == ColourVerdict.noColour ||
    (state.verdict == ColourVerdict.pending && state.colourless > 0);

/// Whether this reading turned the verdict to no colour: the moment to tell
/// the journey.
bool colourTripped(ColourState before, ColourState after) =>
    before.verdict != ColourVerdict.noColour &&
    after.verdict == ColourVerdict.noColour;

/// Reads a camera feed's colour at most once per
/// [CameraColourRules.sampleIntervalMs] and keeps the state. [read] returns
/// null when it is not time yet; otherwise the state after this reading and
/// whether it just tripped.
class CameraColourWatch {
  CameraColourWatch({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  DateTime? _lastAt;
  ColourState _state = kInitialColourState;

  ColourState get state => _state;

  /// Whether it is time for another reading (and marks it taken).
  bool due() {
    final now = _clock();
    final last = _lastAt;
    if (last != null &&
        now.difference(last).inMilliseconds < CameraColourRules.sampleIntervalMs) {
      return false;
    }
    _lastAt = now;
    return true;
  }

  /// Folds one reading in; true when the feed has just been found colourless.
  bool add(ColourReading reading) {
    final before = _state;
    _state = nextColourState(before, reading);
    return colourTripped(before, _state);
  }

  void reset() {
    _lastAt = null;
    _state = kInitialColourState;
  }
}
