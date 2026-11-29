/// Camera frames (YUV_420_888) -> upright RGB, for live mode (plans/phase3.md). Pure Dart: runs in
/// Isolate.run and in plain tests. Not Pillow-exact, and needn't be: a frame isn't a still photo.
library;

import 'dart:typed_data';

import '../preprocess/pillow_ops.dart' show RgbImage;

class FramePlane {
  final Uint8List bytes;
  final int rowStride;
  final int pixelStride;
  const FramePlane(this.bytes, this.rowStride, this.pixelStride);
}

/// A plain copy of a camera plugin `CameraImage` (planes Y, U, V), in sensor orientation.
class LiveFrame {
  final int width, height;
  final List<FramePlane> planes;
  const LiveFrame(this.width, this.height, this.planes);
}

/// Converts [f] to RGB (full-range BT.601, the JPEG/CameraX convention) and rotates it clockwise
/// by [rotation] degrees (0, 90, 180 or 270: the camera's sensorOrientation), so it comes out
/// upright for the portrait-locked UI. Chroma may be planar (pixel stride 1) or interleaved (2),
/// and rows may be padded.
RgbImage yuvToRgb(LiveFrame f, {required int rotation}) {
  if (f.planes.length < 3) throw ArgumentError('expected 3 planes (YUV420), got ${f.planes.length}');
  final rot = ((rotation % 360) + 360) % 360;
  if (rot % 90 != 0) throw ArgumentError('rotation $rotation is not a multiple of 90');
  final w = f.width, h = f.height;
  final yP = f.planes[0], uP = f.planes[1], vP = f.planes[2];
  final yb = yP.bytes, ub = uP.bytes, vb = vP.bytes;
  final yRow = yP.rowStride, yPix = yP.pixelStride;
  final uRow = uP.rowStride, uPix = uP.pixelStride, vRow = vP.rowStride, vPix = vP.pixelStride;
  final ow = rot == 90 || rot == 270 ? h : w, oh = rot == 90 || rot == 270 ? w : h;
  final out = Uint8List(ow * oh * 3);
  for (var y = 0; y < h; y++) {
    final cy = y >> 1;
    for (var x = 0; x < w; x++) {
      final cx = x >> 1;
      final yy = yb[y * yRow + x * yPix];
      final u = ub[cy * uRow + cx * uPix] - 128;
      final v = vb[cy * vRow + cx * vPix] - 128;
      var r = (yy + 1.402 * v).round();
      var g = (yy - 0.344136 * u - 0.714136 * v).round();
      var b = (yy + 1.772 * u).round();
      r = r < 0 ? 0 : (r > 255 ? 255 : r);
      g = g < 0 ? 0 : (g > 255 ? 255 : g);
      b = b < 0 ? 0 : (b > 255 ? 255 : b);
      // Clockwise rotation: (x, y) in the sensor image -> (ox, oy) upright.
      final int ox, oy;
      switch (rot) {
        case 90:
          ox = h - 1 - y;
          oy = x;
        case 180:
          ox = w - 1 - x;
          oy = h - 1 - y;
        case 270:
          ox = y;
          oy = w - 1 - x;
        default:
          ox = x;
          oy = y;
      }
      final o = (oy * ow + ox) * 3;
      out[o] = r;
      out[o + 1] = g;
      out[o + 2] = b;
    }
  }
  return RgbImage(ow, oh, out);
}
