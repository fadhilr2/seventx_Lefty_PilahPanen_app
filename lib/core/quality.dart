/// Photo quality checks, measured on the 224x224 model input (what the model actually sees),
/// inside the photo area only: the padding is excluded. Pure Dart.
library;

import 'dart:typed_data';

class QualityReport {
  /// Mean luma (0.299R + 0.587G + 0.114B), 0-255.
  final double meanLuma;

  /// Variance of the 4-neighbour Laplacian of the luma: low means blurry.
  final double sharpness;

  const QualityReport(this.meanLuma, this.sharpness);

  @override
  String toString() => 'luma ${meanLuma.toStringAsFixed(1)}, sharpness ${sharpness.toStringAsFixed(1)}';
}

/// [pixels] is size x size x 3 RGB; [content] is [x, y, width, height] of the photo inside it.
QualityReport measureQuality(Uint8List pixels, int size, List<int> content) {
  final cx = content[0], cy = content[1], cw = content[2], ch = content[3];
  final luma = Float64List(cw * ch);
  var sum = 0.0;
  for (var y = 0; y < ch; y++) {
    for (var x = 0; x < cw; x++) {
      final p = ((cy + y) * size + cx + x) * 3;
      final l = 0.299 * pixels[p] + 0.587 * pixels[p + 1] + 0.114 * pixels[p + 2];
      luma[y * cw + x] = l;
      sum += l;
    }
  }
  final mean = cw * ch == 0 ? 0.0 : sum / (cw * ch);

  // Laplacian on the interior (1 px border skipped, so the padding never takes part).
  var n = 0, s = 0.0, s2 = 0.0;
  for (var y = 1; y < ch - 1; y++) {
    for (var x = 1; x < cw - 1; x++) {
      final i = y * cw + x;
      final lap = luma[i - cw] + luma[i + cw] + luma[i - 1] + luma[i + 1] - 4 * luma[i];
      s += lap;
      s2 += lap * lap;
      n++;
    }
  }
  final sharpness = n == 0 ? 0.0 : s2 / n - (s / n) * (s / n);
  return QualityReport(mean, sharpness);
}
