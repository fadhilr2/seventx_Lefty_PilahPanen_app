/// The detector's input: the photo letterboxed into a square (Ultralytics LetterBox), RGB / 255.
/// The rules are in metadata.json → `detector.letterbox`; test/letterbox_test.dart checks them against
/// the `_input.png` files that notebook 06 wrote with Ultralytics itself.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../live/yuv.dart';
import '../preprocess/pillow_ops.dart';

/// Where the photo sits in the square input, and the numbers to undo it.
class LetterboxGeometry {
  /// Scale from photo to input pixels: min(size / height, size / width).
  final double r;

  /// The resized photo, and its offset in the square (LetterBox).
  final int newW, newH, left, top;

  /// The offsets used to map boxes back to the photo (Ultralytics scale_boxes). They are computed from
  /// width * r instead of newW, so they can differ from [left] / [top] by one pixel.
  final int padX, padY;

  const LetterboxGeometry(this.r, this.newW, this.newH, this.left, this.top, this.padX, this.padY);
}

/// Ultralytics LetterBox(auto=False, center=True) and scale_boxes. Python round() = half to even.
LetterboxGeometry letterboxGeometry(int width, int height, int size) {
  final r = math.min(size / height, size / width);
  final nw = roundHalfEven(width * r), nh = roundHalfEven(height * r);
  final dw = (size - nw) / 2, dh = (size - nh) / 2;
  return LetterboxGeometry(
    r,
    nw,
    nh,
    roundHalfEven(dw - 0.1),
    roundHalfEven(dh - 0.1),
    roundHalfEven((size - width * r) / 2 - 0.1),
    roundHalfEven((size - height * r) / 2 - 0.1),
  );
}

const _coefBits = 11; // OpenCV INTER_RESIZE_COEF_BITS
const _coefScale = 1 << _coefBits;

/// OpenCV-style bilinear weights for one axis: source index and fixed-point weights per output index.
(Int32List, Int32List) _axis(int src, int dst) {
  final idx = Int32List(dst), w0 = Int32List(dst);
  final scale = 1.0 / (dst / src); // cv::resize: scale = 1 / inv_scale
  for (var d = 0; d < dst; d++) {
    var f = fround((d + 0.5) * scale - 0.5); // computed in float, as OpenCV does
    var s = f.floor();
    f -= s;
    if (s < 0) {
      s = 0;
      f = 0;
    }
    if (s >= src - 1) {
      s = src - 1;
      f = 0;
    }
    idx[d] = s;
    w0[d] = roundHalfEven((1.0 - f) * _coefScale); // saturate_cast<short>: round to nearest
  }
  return (idx, w0);
}

/// Bilinear resize (cv2.INTER_LINEAR, fixed point). Not bit-exact with OpenCV's SIMD paths: within
/// about one level.
RgbImage resizeBilinear(RgbImage src, int ow, int oh) {
  final (xi, xw) = _axis(src.width, ow);
  final (yi, yw) = _axis(src.height, oh);
  final out = Uint8List(ow * oh * 3);
  final sw = src.width, px = src.px;
  final row0 = Int32List(ow * 3), row1 = Int32List(ow * 3);
  void hpass(int sy, Int32List dst) {
    final base = sy * sw * 3;
    for (var x = 0; x < ow; x++) {
      final s = xi[x], a0 = xw[x], a1 = _coefScale - a0;
      final p0 = base + s * 3, p1 = base + math.min(s + 1, sw - 1) * 3;
      for (var c = 0; c < 3; c++) {
        dst[x * 3 + c] = px[p0 + c] * a0 + px[p1 + c] * a1;
      }
    }
  }

  for (var y = 0; y < oh; y++) {
    final s = yi[y], b0 = yw[y], b1 = _coefScale - b0;
    hpass(s, row0);
    hpass(math.min(s + 1, src.height - 1), row1);
    final o = y * ow * 3;
    for (var i = 0; i < ow * 3; i++) {
      final v = (row0[i] * b0 + row1[i] * b1 + (1 << (2 * _coefBits - 1))) >> (2 * _coefBits);
      out[o + i] = v < 0 ? 0 : (v > 255 ? 255 : v);
    }
  }
  return RgbImage(ow, oh, out);
}

/// The letterboxed square as RGB bytes (size x size x 3): the photo resized to newW x newH, centred,
/// the rest filled with [padValue].
Uint8List letterboxRgb(RgbImage photo, int size, int padValue) {
  final g = letterboxGeometry(photo.width, photo.height, size);
  final resized = (g.newW == photo.width && g.newH == photo.height) ? photo : resizeBilinear(photo, g.newW, g.newH);
  final out = Uint8List(size * size * 3)..fillRange(0, size * size * 3, padValue);
  for (var y = 0; y < g.newH; y++) {
    out.setRange(((y + g.top) * size + g.left) * 3, ((y + g.top) * size + g.left + g.newW) * 3, resized.px,
        y * g.newW * 3);
  }
  return out;
}

/// RGB bytes (size x size x 3) -> the detector's float32 input, / 255, in [layout] order
/// ('NCHW': all R, then all G, then all B; 'NHWC': interleaved).
Float32List detectorInput(Uint8List rgb, int size, String layout) {
  final n = size * size;
  final out = Float32List(n * 3);
  if (layout == 'NCHW') {
    for (var i = 0; i < n; i++) {
      out[i] = rgb[i * 3] / 255.0;
      out[n + i] = rgb[i * 3 + 1] / 255.0;
      out[2 * n + i] = rgb[i * 3 + 2] / 255.0;
    }
  } else {
    for (var i = 0; i < n * 3; i++) {
      out[i] = rgb[i] / 255.0;
    }
  }
  return out;
}

/// The detector input for one camera frame, and the upright size the boxes refer to.
class FrameInput {
  final Float32List input;
  final int width, height;
  const FrameInput(this.input, this.width, this.height);
}

/// Camera frame (YUV420, sensor orientation) -> upright RGB ([yuvToRgb], rotated by [rotation])
/// -> letterbox -> detector input. Pure: runs in one Isolate.run, so the RGB never comes back.
FrameInput detectorFrameInput(LiveFrame frame, int rotation, int size, int padValue, String layout) {
  final rgb = yuvToRgb(frame, rotation: rotation);
  return FrameInput(detectorInput(letterboxRgb(rgb, size, padValue), size, layout), rgb.width, rgb.height);
}
