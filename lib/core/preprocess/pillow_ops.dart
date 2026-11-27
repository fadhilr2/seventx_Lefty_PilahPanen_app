/// Pillow- and numpy-exact building blocks for the crop, ported from export/preprocess.js.
///
/// Pure Dart (no Flutter imports), so it runs in isolates and in plain tests. Every function
/// mirrors one in preprocess.js; keep them in step when that file changes.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// An upright RGB image, 3 bytes per pixel, row-major.
class RgbImage {
  final int width;
  final int height;
  final Uint8List px;

  RgbImage(this.width, this.height, this.px) {
    if (px.length != width * height * 3) {
      throw ArgumentError('RgbImage: ${px.length} bytes for ${width}x$height');
    }
  }
}

// ---- Pillow-compatible resampling -----------------------------------------------------------

const int _precisionBits = 32 - 8 - 2; // Pillow's fixed-point precision for 8-bit images

typedef FilterFn = double Function(double x);

class ResampleFilter {
  final double support;
  final FilterFn fn;
  const ResampleFilter._(this.support, this.fn);

  static const bicubic = ResampleFilter._(2, _bicubic);
  static const lanczos = ResampleFilter._(3, _lanczos);
}

double _bicubic(double x) {
  const a = -0.5;
  x = x.abs();
  if (x < 1) return ((a + 2) * x - (a + 3)) * x * x + 1;
  if (x < 2) return (((x - 5) * x + 8) * x - 4) * a;
  return 0;
}

double _sinc(double x) {
  if (x == 0) return 1;
  x *= math.pi;
  return math.sin(x) / x;
}

double _lanczos(double x) => (x >= -3 && x < 3) ? _sinc(x) * _sinc(x / 3) : 0;

class _Coeffs {
  final int ksize;
  final Int32List bounds; // [xmin, count] per output pixel
  final Int64List kk; // fixed-point weights, ksize per output pixel
  _Coeffs(this.ksize, this.bounds, this.kk);
}

_Coeffs _coeffs(int inSize, double in0, double in1, int outSize, ResampleFilter filter) {
  final scale = (in1 - in0) / outSize;
  final filterscale = math.max(scale, 1.0);
  final support = filter.support * filterscale;
  final ksize = support.ceil() * 2 + 1;
  final bounds = Int32List(outSize * 2);
  final kk = Int64List(outSize * ksize);
  final w = Float64List(ksize);
  for (var xx = 0; xx < outSize; xx++) {
    final center = in0 + (xx + 0.5) * scale;
    final ss = 1 / filterscale;
    var xmin = (center - support + 0.5).truncate();
    if (xmin < 0) xmin = 0;
    var xmax = (center + support + 0.5).truncate();
    if (xmax > inSize) xmax = inSize;
    xmax -= xmin;
    var ww = 0.0;
    for (var x = 0; x < xmax; x++) {
      final v = filter.fn((x + xmin - center + 0.5) * ss);
      w[x] = v;
      ww += v;
    }
    for (var x = 0; x < xmax; x++) {
      final k = ww != 0 ? w[x] / ww : w[x];
      kk[xx * ksize + x] = (k * (1 << _precisionBits) + (k < 0 ? -0.5 : 0.5)).truncate(); // as Pillow
    }
    bounds[2 * xx] = xmin;
    bounds[2 * xx + 1] = xmax;
  }
  return _Coeffs(ksize, bounds, kk);
}

/// Floor of ss / 2^22, clipped to 0..255. `>>` on int is arithmetic, so it floors negatives too.
int _clip8(int ss) {
  final v = ss >> _precisionBits;
  return v < 0 ? 0 : (v > 255 ? 255 : v);
}

/// Resize [src] to (ow, oh) from the source box [x0, y0, x1, y1] (floats allowed), like Image.resize.
RgbImage resample(RgbImage src, int ow, int oh, ResampleFilter filter, [List<double>? box]) {
  box ??= [0, 0, src.width.toDouble(), src.height.toDouble()];
  final needH = ow != src.width || box[0] != 0 || box[2] != src.width;
  final needV = oh != src.height || box[1] != 0 || box[3] != src.height;
  final ch = _coeffs(src.width, box[0], box[2], ow, filter);
  final cv = _coeffs(src.height, box[1], box[3], oh, filter);
  const half = 1 << (_precisionBits - 1);
  var img = src;
  var vb = cv.bounds;
  if (needH) {
    final yFirst = cv.bounds[0];
    final yLast = cv.bounds[2 * oh - 2] + cv.bounds[2 * oh - 1];
    vb = Int32List.fromList(cv.bounds);
    for (var i = 0; i < oh; i++) {
      vb[2 * i] -= yFirst;
    }
    final th = yLast - yFirst;
    final out = Uint8List(ow * th * 3);
    final spx = src.px, kk = ch.kk, bounds = ch.bounds, ksize = ch.ksize;
    for (var y = 0; y < th; y++) {
      final row = (y + yFirst) * src.width;
      for (var xx = 0; xx < ow; xx++) {
        final xmin = bounds[2 * xx], xmax = bounds[2 * xx + 1], k = xx * ksize;
        var s0 = half, s1 = half, s2 = half;
        for (var x = 0; x < xmax; x++) {
          final p = (row + x + xmin) * 3, c = kk[k + x];
          s0 += spx[p] * c;
          s1 += spx[p + 1] * c;
          s2 += spx[p + 2] * c;
        }
        final o = (y * ow + xx) * 3;
        out[o] = _clip8(s0);
        out[o + 1] = _clip8(s1);
        out[o + 2] = _clip8(s2);
      }
    }
    img = RgbImage(ow, th, out);
  }
  if (needV) {
    final out = Uint8List(img.width * oh * 3);
    final ipx = img.px, kk = cv.kk, ksize = cv.ksize, iw = img.width;
    for (var yy = 0; yy < oh; yy++) {
      final ymin = vb[2 * yy], ymax = vb[2 * yy + 1], k = yy * ksize;
      for (var x = 0; x < iw; x++) {
        var s0 = half, s1 = half, s2 = half;
        for (var y = 0; y < ymax; y++) {
          final p = ((y + ymin) * iw + x) * 3, c = kk[k + y];
          s0 += ipx[p] * c;
          s1 += ipx[p + 1] * c;
          s2 += ipx[p + 2] * c;
        }
        final o = (yy * iw + x) * 3;
        out[o] = _clip8(s0);
        out[o + 1] = _clip8(s1);
        out[o + 2] = _clip8(s2);
      }
    }
    img = RgbImage(iw, oh, out);
  }
  return img;
}

/// Pillow's Reduce.c divides a block sum by n with a fixed-point multiplier computed in float32:
/// value = ((sum + n/2) * multiplier) >> 24. It is exact only when n is a power of two, so plain
/// rounding division (what preprocess.js does) is off by one for some blocks of e.g. 3x3.
int _reduceMultiplier(int n) => (fround(4294967296.0 / fround((256 * n).toDouble()))).truncate();

/// Box-average downscale by integer factors (Image.reduce); edge blocks average what is there.
/// Rounds like Pillow (see [_reduceMultiplier]), so this matches preprocess.py, not preprocess.js.
RgbImage reduce(RgbImage src, int fx, int fy) {
  final ow = (src.width / fx).ceil(), oh = (src.height / fy).ceil();
  final out = Uint8List(ow * oh * 3);
  final spx = src.px;
  for (var oy = 0; oy < oh; oy++) {
    for (var ox = 0; ox < ow; ox++) {
      final y1 = math.min((oy + 1) * fy, src.height), x1 = math.min((ox + 1) * fx, src.width);
      var s0 = 0, s1 = 0, s2 = 0, n = 0;
      for (var y = oy * fy; y < y1; y++) {
        for (var x = ox * fx; x < x1; x++) {
          final p = (y * src.width + x) * 3;
          s0 += spx[p];
          s1 += spx[p + 1];
          s2 += spx[p + 2];
          n++;
        }
      }
      final o = (oy * ow + ox) * 3, a = n ~/ 2, m = _reduceMultiplier(n);
      out[o] = ((s0 + a) * m) >> 24;
      out[o + 1] = ((s1 + a) * m) >> 24;
      out[o + 2] = ((s2 + a) * m) >> 24;
    }
  }
  return RgbImage(ow, oh, out);
}

/// Image.thumbnail((size, size), LANCZOS) on a non-JPEG image: shrink only, keep aspect, reducing_gap 2.
RgbImage thumbnail(RgbImage src, int size) {
  if (size >= src.width && size >= src.height) return src;
  final aspect = src.width / src.height;
  var x = size, y = size;
  int roundAspect(double n, double Function(int) key) {
    final a = n.floor(), b = n.ceil();
    final best = key(b) < key(a) ? b : a;
    return math.max(best, 1);
  }

  if (x / y >= aspect) {
    x = roundAspect(y * aspect, (n) => (aspect - n / y).abs());
  } else {
    final xx = x;
    y = roundAspect(x / aspect, (n) => n == 0 ? 0 : (aspect - xx / n).abs());
  }
  if (x == src.width && y == src.height) return src;
  var fx = (src.width / x / 2).truncate();
  if (fx == 0) fx = 1;
  var fy = (src.height / y / 2).truncate();
  if (fy == 0) fy = 1;
  var img = src;
  var box = [0.0, 0.0, src.width.toDouble(), src.height.toDouble()];
  if (fx > 1 || fy > 1) {
    img = reduce(src, fx, fy);
    box = [0.0, 0.0, src.width / fx, src.height / fy];
  }
  return resample(img, x, y, ResampleFilter.lanczos, box);
}

// ---- numpy / Python helpers -----------------------------------------------------------------

/// numpy median: the mean of the two middle values for even counts.
double median(List<num> vals) {
  final s = Float64List.fromList([for (final v in vals) v.toDouble()])..sort();
  final n = s.length;
  return n.isOdd ? s[(n - 1) ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// np.median(concatenate([a[0], a[-1], a[:,0], a[:,-1]]), axis=0): per-channel median of the border.
List<double> borderMedian(RgbImage img) {
  final w = img.width, h = img.height, px = img.px;
  final out = <double>[];
  for (var c = 0; c < 3; c++) {
    final v = Float64List(2 * w + 2 * h);
    var i = 0;
    for (var x = 0; x < w; x++) {
      v[i++] = px[x * 3 + c].toDouble();
    }
    for (var x = 0; x < w; x++) {
      v[i++] = px[((h - 1) * w + x) * 3 + c].toDouble();
    }
    for (var y = 0; y < h; y++) {
      v[i++] = px[(y * w) * 3 + c].toDouble();
    }
    for (var y = 0; y < h; y++) {
      v[i++] = px[(y * w + w - 1) * 3 + c].toDouble();
    }
    out.add(median(v));
  }
  return out;
}

/// numpy 'linear' percentile of an already sorted list.
double percentile(List<int> sorted, double q) {
  final i = (q / 100) * (sorted.length - 1);
  final lo = i.floor(), hi = i.ceil();
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (i - lo);
}

/// Python's round(): halves go to the even neighbour.
int roundHalfEven(double v) {
  final f = v.floor();
  final d = v - f;
  if (d > 0.5) return f + 1;
  if (d < 0.5) return f;
  return f.isEven ? f : f + 1;
}

final Float32List _f32 = Float32List(1);

/// JS Math.fround: round a double to the nearest float32.
double fround(double v) {
  _f32[0] = v;
  return _f32[0];
}
