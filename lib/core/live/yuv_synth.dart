/// RGB -> synthetic YUV420 camera frame: the inverse of [yuvToRgb], with 2x2 chroma subsampling
/// as on a real camera. Used by the tests and the self-test screen to check the live path on the
/// test vectors without a camera. Pure Dart.
library;

import 'dart:typed_data';

import '../preprocess/pillow_ops.dart' show RgbImage;
import 'yuv.dart';

/// [img] is upright; the frame is rotated back by [rotation] (counter-clockwise), so that
/// `yuvToRgb(frame, rotation: rotation)` is upright again.
/// [chromaPixelStride] 1 gives planar U and V, 2 gives interleaved (NV12-like, as most phones);
/// [rowPadding] adds unused bytes at the end of every row.
LiveFrame rgbToYuvFrame(RgbImage img, {int rotation = 0, int chromaPixelStride = 1, int rowPadding = 0}) {
  final src = _rotateCcw(img, ((rotation % 360) + 360) % 360);
  final w = src.width, h = src.height, px = src.px;
  final cw = (w + 1) >> 1, ch = (h + 1) >> 1;
  final yRow = w + rowPadding;
  final ys = Uint8List(yRow * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 3;
      ys[y * yRow + x] = _clamp(0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2]);
    }
  }
  final cRow = cw * chromaPixelStride + rowPadding;
  final FramePlane uPlane, vPlane;
  if (chromaPixelStride == 2) {
    // One interleaved buffer U V U V ...; the V plane starts one byte later (as on Android).
    final uv = Uint8List(cRow * ch + 1);
    _fillChroma(px, w, h, cw, ch, (cx, cy, u, v) {
      uv[cy * cRow + 2 * cx] = u;
      uv[cy * cRow + 2 * cx + 1] = v;
    });
    uPlane = FramePlane(uv, cRow, 2);
    vPlane = FramePlane(Uint8List.sublistView(uv, 1), cRow, 2);
  } else {
    final us = Uint8List(cRow * ch), vs = Uint8List(cRow * ch);
    _fillChroma(px, w, h, cw, ch, (cx, cy, u, v) {
      us[cy * cRow + cx] = u;
      vs[cy * cRow + cx] = v;
    });
    uPlane = FramePlane(us, cRow, 1);
    vPlane = FramePlane(vs, cRow, 1);
  }
  return LiveFrame(w, h, [FramePlane(ys, yRow, 1), uPlane, vPlane]);
}

/// U and V of each 2x2 block, from the block's mean RGB.
void _fillChroma(Uint8List px, int w, int h, int cw, int ch, void Function(int cx, int cy, int u, int v) put) {
  for (var cy = 0; cy < ch; cy++) {
    for (var cx = 0; cx < cw; cx++) {
      var r = 0.0, g = 0.0, b = 0.0;
      var n = 0;
      for (var dy = 0; dy < 2; dy++) {
        for (var dx = 0; dx < 2; dx++) {
          final x = 2 * cx + dx, y = 2 * cy + dy;
          if (x >= w || y >= h) continue;
          final i = (y * w + x) * 3;
          r += px[i];
          g += px[i + 1];
          b += px[i + 2];
          n++;
        }
      }
      r /= n;
      g /= n;
      b /= n;
      put(cx, cy, _clamp(128 - 0.168736 * r - 0.331264 * g + 0.5 * b), _clamp(128 + 0.5 * r - 0.418688 * g - 0.081312 * b));
    }
  }
}

int _clamp(double v) {
  final r = v.round();
  return r < 0 ? 0 : (r > 255 ? 255 : r);
}

RgbImage _rotateCcw(RgbImage img, int rot) {
  if (rot == 0) return img;
  final w = img.width, h = img.height;
  final ow = rot == 180 ? w : h, oh = rot == 180 ? h : w;
  final out = Uint8List(ow * oh * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      // Inverse of yuvToRgb's clockwise mapping.
      final int sx, sy;
      switch (rot) {
        case 90: // upright (x, y) came from sensor (y, h_s - 1 - x), sensor height = w
          sx = y;
          sy = w - 1 - x;
        case 180:
          sx = w - 1 - x;
          sy = h - 1 - y;
        default: // 270
          sx = h - 1 - y;
          sy = x;
      }
      final i = (y * w + x) * 3, o = (sy * ow + sx) * 3;
      out[o] = img.px[i];
      out[o + 1] = img.px[i + 1];
      out[o + 2] = img.px[i + 2];
    }
  }
  return RgbImage(ow, oh, out);
}
