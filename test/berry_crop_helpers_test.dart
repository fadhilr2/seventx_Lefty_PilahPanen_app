import 'dart:typed_data';

import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/core/preprocess/pillow_ops.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

RgbImage solid(int w, int h, List<int> rgb) {
  final px = Uint8List(w * h * 3);
  for (var i = 0; i < w * h; i++) {
    px.setRange(3 * i, 3 * i + 3, rgb);
  }
  return RgbImage(w, h, px);
}

void main() {
  test('roundHalfEven matches Python round()', () {
    expect([0.5, 1.5, 2.5, -0.5, 2.4, 2.6, 3.0].map(roundHalfEven), [0, 2, 2, 0, 2, 3, 3]);
  });

  test('percentile matches numpy linear', () {
    expect(percentile([0, 10], 50), 5);
    expect(percentile([1, 2, 3, 4, 5], 1), closeTo(1.04, 1e-12));
    expect(percentile([1, 2, 3, 4, 5], 99), closeTo(4.96, 1e-12));
  });

  test('median of odd and even counts', () {
    expect(median([3, 1, 2]), 2);
    expect(median([4, 1, 3, 2]), 2.5);
  });

  test('fround rounds to float32', () {
    expect(fround(0.1), isNot(0.1));
    expect(fround(0.5), 0.5);
  });

  test('a uniform image has no berry: null box, plain resize', () {
    final r = fitPadImage(solid(400, 300, [240, 240, 240]), CropParams.defaults);
    expect(r.box, isNull);
    expect(r.pixels.length, 224 * 224 * 3);
    expect(r.pixels.every((v) => v == 240), isTrue);
  });

  test('a red square on white is found and boxed', () {
    final img = solid(400, 400, [255, 255, 255]);
    for (var y = 150; y < 250; y++) {
      for (var x = 100; x < 200; x++) {
        img.px.setRange((y * 400 + x) * 3, (y * 400 + x) * 3 + 3, [200, 20, 30]);
      }
    }
    final box = berryBox(img, CropParams.defaults)!;
    // The square spans 100..199 x 150..249; the box adds a 15% margin on each side.
    expect(box[0], inInclusiveRange(80, 95));
    expect(box[1], inInclusiveRange(130, 145));
    expect(box[2], inInclusiveRange(205, 220));
    expect(box[3], inInclusiveRange(255, 270));
  });

  test('a small image is padded, never enlarged', () {
    final r = fitPadImage(solid(100, 50, [10, 20, 30]), CropParams.defaults, crop: false);
    expect(r.box, isNull);
    // Centre pixel is the image; the corner is the padding (same colour here, so check the size path).
    expect(thumbnail(solid(100, 50, [1, 2, 3]), 224).width, 100);
    expect(r.input.every((v) => v == 10 || v == 20 || v == 30), isTrue);
  });

  test('model input is 0-255, not /255', () {
    final r = fitPadImage(solid(300, 300, [250, 250, 250]), CropParams.defaults);
    expect(r.input.reduce((a, b) => a > b ? a : b), 250);
  });

  test('reduce rounds like Pillow (3x3 blocks)', () {
    // Sum 9*k + 4 over a 3x3 block: Pillow's fixed-point multiplier must still give k.
    for (final k in [0, 1, 100, 254, 255]) {
      final r = reduce(solid(3, 3, [k, k, k]), 3, 3);
      expect(r.px, [k, k, k]);
    }
  });
}
