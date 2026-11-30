/// The detector's raw output -> berry boxes in the photo. A line-by-line port of `decode()` in the
/// model repo's notebook 06 (section 8), which was checked against Ultralytics' own predict on all 53
/// reserved piles. Pure Dart; test/yolo_decode_test.dart checks it exactly against the test vectors.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../../data/metadata.dart';
import '../preprocess/pillow_ops.dart';
import 'letterbox.dart';

/// One berry: a box normalised to the photo (0..1), and the detector's score.
class Detection {
  final double x0, y0, x1, y1, score;
  const Detection(this.x0, this.y0, this.x1, this.y1, this.score);

  @override
  String toString() => 'Detection(${[x0, y0, x1, y1].map((v) => v.toStringAsFixed(4)).join(', ')}, '
      '${score.toStringAsFixed(3)})';
}

/// Raw output [1, 5, N] (rows cx, cy, w, h, score) for a photo of [photoW] x [photoH] -> boxes, best first.
/// Keeps score > conf; greedy NMS drops a box whose IoU with a kept one is > nmsIou; at most maxDet.
List<Detection> decodeYolo(Float32List raw, DetectorMetadata m, int photoW, int photoH) {
  final n = m.anchors;
  if (raw.length != 5 * n) throw ArgumentError('decodeYolo: ${raw.length} values, expected ${5 * n}');
  final unit = m.coordsNormalised ? m.size.toDouble() : 1.0;

  // Candidates above the threshold, as xyxy in input pixels.
  final cand = <int>[];
  for (var i = 0; i < n; i++) {
    if (raw[4 * n + i] > m.conf) cand.add(i);
  }
  final k = cand.length;
  final bx0 = Float64List(k), by0 = Float64List(k), bx1 = Float64List(k), by1 = Float64List(k);
  final score = Float64List(k);
  for (var j = 0; j < k; j++) {
    final i = cand[j];
    final cx = raw[i] * unit, cy = raw[n + i] * unit, w = raw[2 * n + i] * unit, h = raw[3 * n + i] * unit;
    bx0[j] = cx - w / 2;
    by0[j] = cy - h / 2;
    bx1[j] = cx + w / 2;
    by1[j] = cy + h / 2;
    score[j] = raw[4 * n + i];
  }

  // Best score first; ties keep the anchor order (numpy argsort(-s, kind='stable')).
  final order = List<int>.generate(k, (j) => j);
  _stableSortDesc(order, score);

  final area = Float64List(k);
  for (var j = 0; j < k; j++) {
    area[j] = (bx1[j] - bx0[j]) * (by1[j] - by0[j]);
  }
  final keep = <int>[];
  var rest = order;
  while (rest.isNotEmpty && keep.length < m.maxDet) {
    final i = rest.first;
    keep.add(i);
    final next = <int>[];
    for (final j in rest.skip(1)) {
      final ix0 = math.max(bx0[i], bx0[j]), iy0 = math.max(by0[i], by0[j]);
      final ix1 = math.min(bx1[i], bx1[j]), iy1 = math.min(by1[i], by1[j]);
      final inter = math.max(0.0, ix1 - ix0) * math.max(0.0, iy1 - iy0);
      if (inter / (area[i] + area[j] - inter + 1e-9) <= m.nmsIou) next.add(j);
    }
    rest = next;
  }

  // Undo the letterbox (scale_boxes), clip to the photo, normalise.
  final g = letterboxGeometry(photoW, photoH, m.size);
  double ux(double v) => math.min(math.max((v - g.padX) / g.r, 0.0), photoW.toDouble()) / photoW;
  double uy(double v) => math.min(math.max((v - g.padY) / g.r, 0.0), photoH.toDouble()) / photoH;
  return [for (final i in keep) Detection(ux(bx0[i]), uy(by0[i]), ux(bx1[i]), uy(by1[i]), score[i])];
}

/// Stable sort of [idx] by [key] descending (merge sort: List.sort isn't guaranteed stable).
void _stableSortDesc(List<int> idx, Float64List key) {
  if (idx.length < 2) return;
  final tmp = List<int>.filled(idx.length, 0);
  void sort(int lo, int hi) {
    if (hi - lo < 2) return;
    final mid = (lo + hi) >> 1;
    sort(lo, mid);
    sort(mid, hi);
    var a = lo, b = mid, o = lo;
    while (a < mid && b < hi) {
      tmp[o++] = key[idx[b]] > key[idx[a]] ? idx[b++] : idx[a++];
    }
    while (a < mid) {
      tmp[o++] = idx[a++];
    }
    while (b < hi) {
      tmp[o++] = idx[b++];
    }
    for (var i = lo; i < hi; i++) {
      idx[i] = tmp[i];
    }
  }

  sort(0, idx.length);
}

/// The crop graded for one berry, in photo pixels [x0, y0, x1, y1]: a square around the box centre,
/// side = longer box side * (1 + 2 * margin), clipped to the photo, rounded as Python round().
List<int> trayCropRect(Detection d, int photoW, int photoH, double margin) {
  final cx = (d.x0 + d.x1) / 2 * photoW, cy = (d.y0 + d.y1) / 2 * photoH;
  final side = math.max((d.x1 - d.x0) * photoW, (d.y1 - d.y0) * photoH) * (1 + 2 * margin);
  return [
    math.max(0.0, cx - side / 2),
    math.max(0.0, cy - side / 2),
    math.min(photoW.toDouble(), cx + side / 2),
    math.min(photoH.toDouble(), cy + side / 2),
  ].map(roundHalfEven).toList();
}
