import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/liveness/camera_colour.dart';

// ─── The shared vectors (test/camera_colour_vectors.json) ─────────────────────
//
// A camera feed with no colour (an infrared face-unlock or night-vision
// camera) is refused before the liveness and a document capture. The web and
// React Native mirrors run the same file; the synthetic frames below stand in
// for an infrared feed and a colour camera in dim warm light.

Map<String, dynamic> _vectors() => jsonDecode(
      File('test/camera_colour_vectors.json').readAsStringSync(),
    ) as Map<String, dynamic>;

ColourReading _reading(String name) => switch (name) {
      'colour' => ColourReading.colour,
      'colourless' => ColourReading.colourless,
      _ => ColourReading.unjudged,
    };

String _verdict(ColourVerdict v) => switch (v) {
      ColourVerdict.pending => 'pending',
      ColourVerdict.colour => 'colour',
      ColourVerdict.noColour => 'no_colour',
    };

const _w = 96, _h = 72;

/// A seeded jitter like sensor noise.
class _Noise {
  int _seed = 7;
  int next(int jitter) {
    _seed = (_seed * 1103515245 + 12345) % 2147483648;
    return ((_seed / 2147483648 * 2 - 1) * jitter).round();
  }
}

bool _inFace(int x, int y) => x > 30 && x < 66 && y > 12 && y < 60;

/// A BGRA frame painted by [paint]: the same noise on all three channels is
/// brightness noise (as an infrared sensor gives), a smaller draw per channel
/// the trace of colour a codec leaves.
Uint8List _bgra(List<int> Function(int x, int y) paint, int jitter) {
  final noise = _Noise();
  final out = Uint8List(_w * _h * 4);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final rgb = paint(x, y);
      final n = noise.next(jitter);
      final i = (y * _w + x) * 4;
      out[i] = (rgb[2] + n + (noise.next(jitter) / 4).round()).clamp(0, 255);
      out[i + 1] = (rgb[1] + n + (noise.next(jitter) / 4).round()).clamp(0, 255);
      out[i + 2] = (rgb[0] + n + (noise.next(jitter) / 4).round()).clamp(0, 255);
      out[i + 3] = 255;
    }
  }
  return out;
}

List<int> _infrared(int x, int y) {
  final v = _inFace(x, y) ? 150 : 70 + (y / _h * 30).round();
  return [v, v, v];
}

List<int> _dimWarm(int x, int y) => _inFace(x, y) ? [66, 54, 46] : [50, 46, 42];

/// The same picture as an Android YUV_420_888 frame: separate U and V planes
/// at half size, BT.601 full range.
({YuvPlane y, YuvPlane u, YuvPlane v}) _yuv(
    List<int> Function(int x, int y) paint, int jitter) {
  final bgra = _bgra(paint, jitter);
  final yb = Uint8List(_w * _h);
  final ub = Uint8List((_w ~/ 2) * (_h ~/ 2));
  final vb = Uint8List((_w ~/ 2) * (_h ~/ 2));
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final i = (y * _w + x) * 4;
      final b = bgra[i], g = bgra[i + 1], r = bgra[i + 2];
      yb[y * _w + x] = lumaOf(r, g, b).round().clamp(0, 255);
      if (x.isEven && y.isEven) {
        final ci = (y ~/ 2) * (_w ~/ 2) + x ~/ 2;
        ub[ci] = (128 - 0.168736 * r - 0.331264 * g + 0.5 * b).round().clamp(0, 255);
        vb[ci] = (128 + 0.5 * r - 0.418688 * g - 0.081312 * b).round().clamp(0, 255);
      }
    }
  }
  return (
    y: YuvPlane(yb, bytesPerRow: _w),
    u: YuvPlane(ub, bytesPerRow: _w ~/ 2),
    v: YuvPlane(vb, bytesPerRow: _w ~/ 2),
  );
}

ColourMeasure _measureBgra(Uint8List b) =>
    measureBgra(b, width: _w, height: _h, bytesPerRow: _w * 4);

ColourMeasure _measureYuv(({YuvPlane y, YuvPlane u, YuvPlane v}) p) =>
    measureYuv420(width: _w, height: _h, y: p.y, u: p.u, v: p.v);

void main() {
  final data = _vectors();

  group('camera colour rules (shared vectors)', () {
    test('are the shared rules', () {
      final rules = data['rules'] as Map<String, dynamic>;
      expect(CameraColourRules.chromaFloor, rules['chromaFloor']);
      expect(CameraColourRules.lumaMin, rules['lumaMin']);
      expect(CameraColourRules.lumaMax, rules['lumaMax']);
      expect(CameraColourRules.confirmReadings, rules['confirmReadings']);
      expect(CameraColourRules.recoverReadings, rules['recoverReadings']);
      expect(CameraColourRules.sampleIntervalMs, rules['sampleIntervalMs']);
      expect(CameraColourRules.minLitShare, rules['minLitShare']);
      expect(CameraColourRules.minLitSamples, rules['minLitSamples']);
    });

    for (final raw in data['lit'] as List) {
      final v = raw as Map<String, dynamic>;
      test('counts ${v['name']} as ${v['expect'] ? 'enough' : 'too few'}', () {
        expect(enoughLit(v['lit'] as int, v['total'] as int), v['expect']);
      });
    }

    test('counts a sample lit only within the luma band', () {
      expect(isLitLuma(39.9), isFalse);
      expect(isLitLuma(40), isTrue);
      expect(isLitLuma(240), isTrue);
      expect(isLitLuma(240.1), isFalse);
    });

    for (final raw in data['readings'] as List) {
      final v = raw as Map<String, dynamic>;
      test('reads ${v['name']} as ${v['expect']}', () {
        final got = readColour(
            (v['luma'] as num).toDouble(), (v['chroma'] as num).toDouble());
        expect(got, _reading(v['expect'] as String));
      });
    }

    for (final raw in data['rgb'] as List) {
      final v = raw as Map<String, dynamic>;
      test('reads the mean colour ${v['name']} as ${v['expect']}', () {
        final rgb = [for (final c in v['rgb'] as List) (c as num).toDouble()];
        expect(readColourOfRgb(rgb), _reading(v['expect'] as String));
      });
    }

    test('does not judge a missing mean colour', () {
      expect(readColourOfRgb(null), ColourReading.unjudged);
      expect(readColourOfRgb([double.nan, 1, 1]), ColourReading.unjudged);
    });

    for (final raw in data['sequences'] as List) {
      final v = raw as Map<String, dynamic>;
      test(v['name'] as String, () {
        final readings = (v['readings'] as List).cast<String>();
        final verdicts = (v['verdicts'] as List).cast<String>();
        final holds = (v['holds'] as List).cast<bool>();
        final tripped = (v['tripped'] as List).cast<bool>();
        var state = kInitialColourState;
        for (var i = 0; i < readings.length; i++) {
          final next = nextColourState(state, _reading(readings[i]));
          expect(_verdict(next.verdict), verdicts[i], reason: 'reading $i');
          expect(colourHoldsStart(next), holds[i], reason: 'holds after $i');
          expect(colourTripped(state, next), tripped[i], reason: 'tripped at $i');
          state = next;
        }
      });
    }
  });

  group('frame measures', () {
    test('catch an infrared-like grey picture with margin (BGRA)', () {
      final m = _measureBgra(_bgra(_infrared, 6));
      expect(m.chroma, lessThan(CameraColourRules.chromaFloor / 2));
      expect(m.reading, ColourReading.colourless);
    });

    test('never catch a colour camera in dim warm light (BGRA)', () {
      final m = _measureBgra(_bgra(_dimWarm, 4));
      expect(m.luma, greaterThanOrEqualTo(CameraColourRules.lumaMin));
      expect(m.chroma, greaterThan(CameraColourRules.chromaFloor));
      expect(m.reading, ColourReading.colour);
    });

    test('catch the infrared picture and pass the warm one as YUV', () {
      final ir = _measureYuv(_yuv(_infrared, 6));
      expect(ir.chroma, lessThan(CameraColourRules.chromaFloor / 2));
      expect(ir.reading, ColourReading.colourless);
      expect(_measureYuv(_yuv(_dimWarm, 4)).reading, ColourReading.colour);
    });

    test('read NV21, its interleaved chroma after the luma, the same way', () {
      final p = _yuv(_dimWarm, 4);
      // V then U, interleaved, after the luma plane, in one buffer.
      const cw = _w ~/ 2, ch = _h ~/ 2;
      final nv21 = Uint8List(_w * _h + cw * ch * 2)..setAll(0, p.y.bytes);
      for (var i = 0; i < cw * ch; i++) {
        nv21[_w * _h + i * 2] = p.v.bytes[i];
        nv21[_w * _h + i * 2 + 1] = p.u.bytes[i];
      }
      final m = measureYuv420(
        width: _w,
        height: _h,
        y: YuvPlane(nv21, bytesPerRow: _w),
        u: YuvPlane(nv21, bytesPerRow: _w, bytesPerPixel: 2, offset: _w * _h + 1),
        v: YuvPlane(nv21, bytesPerRow: _w, bytesPerPixel: 2, offset: _w * _h),
      );
      expect(m.chroma, closeTo(_measureYuv(p).chroma, 0.001));
    });

    test('still catch a grey face in a dark room: only lit samples count', () {
      List<int> greyFaceInDark(int x, int y) {
        final v = _inFace(x, y) ? 150 : 12;
        return [v, v, v];
      }

      final bgra = _measureBgra(_bgra(greyFaceInDark, 3));
      expect(bgra.luma, greaterThan(140), reason: 'the dark room is not averaged in');
      expect(bgra.reading, ColourReading.colourless);
      expect(_measureYuv(_yuv(greyFaceInDark, 3)).reading, ColourReading.colourless);
    });

    test('pass a colour face in a dark room on its lit samples alone', () {
      final m = _measureBgra(
          _bgra((x, y) => _inFace(x, y) ? [150, 118, 100] : [10, 9, 8], 3));
      expect(m.chroma, greaterThan(CameraColourRules.chromaFloor));
      expect(m.reading, ColourReading.colour);
    });

    test('do not judge a region with too few lit samples', () {
      // A small lit patch, under a fifth of the samples, in a dark frame.
      final patch = _bgra(
          (x, y) => (x > 40 && x < 50 && y > 30 && y < 40) ? [150, 150, 150] : [10, 10, 10],
          2);
      expect(_measureBgra(patch).reading, ColourReading.unjudged);
    });

    test('take at least the minimum of samples from a small frame', () {
      // A 96 by 72 frame lit end to end is judged, so its grid is big enough.
      final m = _measureBgra(_bgra((_, __) => [120, 120, 120], 0));
      expect(m.reading, ColourReading.colourless);
    });

    test('skip a frame too dark to judge', () {
      final dark = _bgra((_, __) => [18, 16, 15], 2);
      expect(_measureBgra(dark).reading, ColourReading.unjudged);
      expect(_measureYuv(_yuv((_, __) => [18, 16, 15], 2)).reading,
          ColourReading.unjudged);
    });

    test('say nothing for an empty frame', () {
      expect(measureBgra(Uint8List(0), width: 0, height: 0, bytesPerRow: 0).reading,
          ColourReading.unjudged);
    });
  });

  group('CameraColourWatch', () {
    test('reads at most once per interval and trips once', () {
      var now = DateTime(2026, 12, 9);
      final watch = CameraColourWatch(clock: () => now);
      expect(watch.due(), isTrue);
      expect(watch.due(), isFalse, reason: 'same instant');
      final trips = <bool>[];
      for (var i = 0; i < 5; i++) {
        trips.add(watch.add(ColourReading.colourless));
        now = now.add(const Duration(milliseconds: CameraColourRules.sampleIntervalMs));
        expect(watch.due(), isTrue);
      }
      expect(trips, [false, false, false, true, false]);
      expect(watch.state.verdict, ColourVerdict.noColour);
      watch.reset();
      expect(watch.state, kInitialColourState);
    });

    test('one frame never refuses the feed', () {
      final watch = CameraColourWatch();
      watch.add(ColourReading.colourless);
      expect(watch.state.verdict, isNot(ColourVerdict.noColour));
      expect(
          CameraColourRules.confirmReadings * CameraColourRules.sampleIntervalMs,
          greaterThanOrEqualTo(1000));
    });
  });
}
