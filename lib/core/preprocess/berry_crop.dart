/// The crop the model was trained with: crop to the berry, fit inside 224x224 (shrink only),
/// pad with the median border colour. A port of export/preprocess.js, which is a Pillow-exact
/// port of export/preprocess.py (the reference). Function boundaries follow preprocess.py.
///
/// Pure Dart: no Flutter imports, so it runs in Isolate.run and in plain tests.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../../data/metadata.dart';
import 'pillow_ops.dart';

export 'pillow_ops.dart' show RgbImage;

class FitPadResult {
  /// size x size x 3 RGB bytes, what the model sees.
  final Uint8List pixels;

  /// The same values as float32 0-255 (NO /255), shape [1, size, size, 3] when flattened.
  final Float32List input;

  /// The crop box [x0, y0, x1, y1] in the input image, or null when no berry was found.
  final List<int>? box;

  const FitPadResult(this.pixels, this.input, this.box);
}

/// Box (x0, y0, x1, y1) around the berry or pile in [img], or null if none is found.
List<int>? berryBox(RgbImage img, CropParams p) {
  final s = p.maskSize;
  final small = resample(img, s, s, ResampleFilter.bicubic);
  final bg = borderMedian(small);
  final mask = Uint8List(s * s);
  final rowCount = Int32List(s), colCount = Int32List(s);
  final spx = small.px;
  for (var i = 0; i < s * s; i++) {
    final r = spx[3 * i], g = spx[3 * i + 1], b = spx[3 * i + 2];
    final diff = (r - bg[0]).abs() + (g - bg[1]).abs() + (b - bg[2]).abs();
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
    final sat = mx == mn ? 0 : (fround((mx - mn) / mx) * 255).truncate(); // PIL HSV saturation
    if (diff > p.diffMin && sat > p.satMin) {
      mask[i] = 1;
      rowCount[i ~/ s]++;
      colCount[i % s]++;
    }
  }
  final ys = <int>[], xs = <int>[];
  for (var y = 0; y < s; y++) {
    if (rowCount[y] / s > p.lineFrac) continue;
    for (var x = 0; x < s; x++) {
      if (mask[y * s + x] == 1 && !(colCount[x] / s > p.lineFrac)) {
        ys.add(y);
        xs.add(x);
      }
    }
  }
  if (ys.length < p.minPixels) return null;
  ys.sort();
  xs.sort();
  final y0 = percentile(ys, p.pctLo) * img.height / s, y1 = percentile(ys, p.pctHi) * img.height / s;
  final x0 = percentile(xs, p.pctLo) * img.width / s, x1 = percentile(xs, p.pctHi) * img.width / s;
  final side = math.max(x1 - x0, y1 - y0) * (1 + 2 * p.margin);
  final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  return [
    math.max(0.0, cx - side / 2),
    math.max(0.0, cy - side / 2),
    math.min(img.width.toDouble(), cx + side / 2),
    math.min(img.height.toDouble(), cy + side / 2),
  ].map(roundHalfEven).toList();
}

RgbImage _crop(RgbImage img, List<int> box) {
  final x0 = box[0], y0 = box[1], w = box[2] - box[0], h = box[3] - box[1];
  final out = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    final start = ((y + y0) * img.width + x0) * 3;
    out.setRange(y * w * 3, (y + 1) * w * 3, img.px, start);
  }
  return RgbImage(w, h, out);
}

/// Upright RGB image -> the model input, plus the crop box (null if no berry was found).
FitPadResult fitPadImage(RgbImage img, CropParams p, {bool crop = true}) {
  final bg = borderMedian(img).map((v) => v.truncate()).toList();
  final box = crop ? berryBox(img, p) : null;
  var im = box != null ? _crop(img, box) : img;
  im = thumbnail(im, p.size);
  final s = p.size;
  final pixels = Uint8List(s * s * 3);
  for (var i = 0; i < s * s; i++) {
    pixels[3 * i] = bg[0];
    pixels[3 * i + 1] = bg[1];
    pixels[3 * i + 2] = bg[2];
  }
  final ox = (s - im.width) ~/ 2, oy = (s - im.height) ~/ 2;
  for (var y = 0; y < im.height; y++) {
    pixels.setRange(((y + oy) * s + ox) * 3, ((y + oy) * s + ox + im.width) * 3, im.px, y * im.width * 3);
  }
  final input = Float32List(pixels.length);
  for (var i = 0; i < pixels.length; i++) {
    input[i] = pixels[i].toDouble();
  }
  return FitPadResult(pixels, input, box);
}
