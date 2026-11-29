// Live mode (plans/phase3.md): YUV420 camera frames -> upright RGB, and the crop on the result.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/live/frame_jpeg.dart';
import 'package:flutter_application_1/core/live/yuv.dart';
import 'package:flutter_application_1/core/live/yuv_synth.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A colour pattern that is constant within each 2x2 block, so chroma subsampling loses nothing
/// and the round trip only shows conversion (and stride/indexing) errors.
RgbImage gradient(int w, int h) {
  final px = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 3, bx = x >> 1, by = y >> 1;
      px[i] = 40 + bx * 12;
      px[i + 1] = 30 + by * 15;
      px[i + 2] = 200 - bx * 6 - by * 7;
    }
  }
  return RgbImage(w, h, px);
}

/// Grey [w] x [h] with a red 2x2 block in the top-left corner.
RgbImage marked(int w, int h) {
  final px = Uint8List(w * h * 3)..fillRange(0, w * h * 3, 128);
  for (var y = 0; y < 2; y++) {
    for (var x = 0; x < 2; x++) {
      final i = (y * w + x) * 3;
      px[i] = 255;
      px[i + 1] = 0;
      px[i + 2] = 0;
    }
  }
  return RgbImage(w, h, px);
}

bool isRed(RgbImage im, int x, int y) {
  final i = (y * im.width + x) * 3;
  return im.px[i] > 200 && im.px[i + 1] < 80 && im.px[i + 2] < 80;
}

int maxDiff(RgbImage a, RgbImage b) {
  expect([a.width, a.height], [b.width, b.height]);
  var m = 0;
  for (var i = 0; i < a.px.length; i++) {
    m = math.max(m, (a.px[i] - b.px[i]).abs());
  }
  return m;
}

void main() {
  group('round trip RGB -> YUV420 -> RGB', () {
    for (final stride in [1, 2]) {
      for (final pad in [0, 8]) {
        for (final rot in [0, 90, 180, 270]) {
          test('chroma pixel stride $stride, row padding $pad, rotation $rot', () {
            final src = gradient(32, 24);
            final frame = rgbToYuvFrame(src, rotation: rot, chromaPixelStride: stride, rowPadding: pad);
            expect(frame.planes[1].pixelStride, stride);
            expect(frame.planes[0].rowStride, (rot == 90 || rot == 270 ? 24 : 32) + pad);
            final back = yuvToRgb(frame, rotation: rot);
            expect(maxDiff(src, back), lessThanOrEqualTo(3));
          });
        }
      }
    }
  });

  group('rotation is clockwise by the sensor orientation', () {
    // A 6x4 sensor frame with a red block at its top-left corner.
    final frame = rgbToYuvFrame(marked(6, 4));
    test('0: top-left', () {
      final im = yuvToRgb(frame, rotation: 0);
      expect([im.width, im.height], [6, 4]);
      expect(isRed(im, 0, 0), isTrue);
    });
    test('90: top-right, width and height swapped', () {
      final im = yuvToRgb(frame, rotation: 90);
      expect([im.width, im.height], [4, 6]);
      expect(isRed(im, 3, 0), isTrue);
      expect(isRed(im, 0, 0), isFalse);
    });
    test('180: bottom-right', () {
      final im = yuvToRgb(frame, rotation: 180);
      expect([im.width, im.height], [6, 4]);
      expect(isRed(im, 5, 3), isTrue);
    });
    test('270: bottom-left', () {
      final im = yuvToRgb(frame, rotation: 270);
      expect([im.width, im.height], [4, 6]);
      expect(isRed(im, 0, 5), isTrue);
    });
    test('bad rotation throws', () {
      expect(() => yuvToRgb(frame, rotation: 45), throwsArgumentError);
    });
  });

  test('frameToJpeg gives an upright JPEG of the frame', () {
    final jpeg = frameToJpeg(rgbToYuvFrame(gradient(32, 24), rotation: 90), 90);
    final decoded = img.decodeJpg(jpeg)!;
    expect([decoded.width, decoded.height], [32, 24]);
  });

  group('the crop on a live frame matches the still (test vectors, box within 2%)', () {
    final meta = ModelMetadata.fromJson(
      jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>,
    );
    final tv = jsonDecode(File('export/test_vectors/test_vectors.json').readAsStringSync()) as Map<String, dynamic>;
    final vectors = (tv['vectors'] as List)
        .cast<Map<String, dynamic>>()
        .where((v) => (v['kind'] ?? 'strawberry') == 'strawberry');
    for (final v in vectors) {
      test('${v['file']}', () {
        final image = decodeWithImagePkg(File('export/test_vectors/${v['file']}').readAsBytesSync());
        final frame = rgbToYuvFrame(image, rotation: 90, chromaPixelStride: 2);
        final upright = yuvToRgb(frame, rotation: 90);
        final r = fitPadImage(upright, meta.crop);
        final want = (v['box'] as List?)?.cast<int>();
        if (want == null) {
          expect(r.box, isNull);
          return;
        }
        expect(r.box, isNotNull, reason: 'expected a box $want');
        final tol = 0.02 * math.max(image.width, image.height);
        final diff = Iterable.generate(4, (i) => (r.box![i] - want[i]).abs()).reduce(math.max);
        // ignore: avoid_print
        print('${v['file']}: live box ${r.box} (want $want), max diff $diff px (tol ${tol.toStringAsFixed(0)})');
        expect(diff, lessThanOrEqualTo(tol));
      });
    }
  });
}
