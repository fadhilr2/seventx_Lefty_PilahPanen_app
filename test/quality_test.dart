import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/core/quality.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

const s = 224;

/// A 224x224 checkerboard (sharp) in [content], padding of [pad] elsewhere.
Uint8List board({int cell = 8, int bright = 200, int dark = 60, List<int> content = const [0, 0, s, s], int pad = 0}) {
  final px = Uint8List(s * s * 3)..fillRange(0, s * s * 3, pad);
  for (var y = content[1]; y < content[1] + content[3]; y++) {
    for (var x = content[0]; x < content[0] + content[2]; x++) {
      final v = ((x ~/ cell) + (y ~/ cell)).isEven ? bright : dark;
      px.fillRange((y * s + x) * 3, (y * s + x) * 3 + 3, v);
    }
  }
  return px;
}

/// Box blur of radius r (repeated, roughly Gaussian).
Uint8List blur(Uint8List src, int r, int passes) {
  var a = Uint8List.fromList(src);
  for (var k = 0; k < passes; k++) {
    final b = Uint8List(a.length);
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        for (var c = 0; c < 3; c++) {
          var sum = 0, n = 0;
          for (var dy = -r; dy <= r; dy++) {
            for (var dx = -r; dx <= r; dx++) {
              final yy = (y + dy).clamp(0, s - 1), xx = (x + dx).clamp(0, s - 1);
              sum += a[(yy * s + xx) * 3 + c];
              n++;
            }
          }
          b[(y * s + x) * 3 + c] = sum ~/ n;
        }
      }
    }
    a = b;
  }
  return a;
}

void main() {
  const cfg = DecisionConfig.standard;
  const full = [0, 0, s, s];

  test('sharp board is sharp, blurred board is blurry', () {
    final sharp = measureQuality(board(), s, full);
    final soft = measureQuality(blur(board(), 3, 3), s, full);
    expect(sharp.sharpness, greaterThan(cfg.minSharpness));
    expect(soft.sharpness, lessThan(cfg.minSharpness));
  });

  test('dark image is dark', () {
    final q = measureQuality(board(bright: 40, dark: 10), s, full);
    expect(q.meanLuma, lessThan(cfg.minLuma));
    expect(measureQuality(board(), s, full).meanLuma, greaterThan(cfg.minLuma));
  });

  test('padding is excluded', () {
    const content = [50, 0, 124, s];
    // Same content, very different padding: same result.
    final a = measureQuality(board(content: content, pad: 0), s, content);
    final b = measureQuality(board(content: content, pad: 255), s, content);
    expect(a.meanLuma, closeTo(b.meanLuma, 1e-9));
    expect(a.sharpness, closeTo(b.sharpness, 1e-9));
  });

  test('none of the 10 test vectors is flagged', () {
    final meta = ModelMetadata.fromJson(
      jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>,
    );
    var minLuma = double.infinity, minSharp = double.infinity;
    for (final f in Directory('export/test_vectors').listSync().whereType<File>().where((f) => f.path.endsWith('.jpg'))) {
      final r = fitPadImage(decodeWithImagePkg(f.readAsBytesSync()), meta.crop);
      final q = measureQuality(r.pixels, meta.crop.size, r.contentRect);
      // ignore: avoid_print
      print('${f.uri.pathSegments.last}: $q');
      minLuma = math.min(minLuma, q.meanLuma);
      minSharp = math.min(minSharp, q.sharpness);
      expect(q.meanLuma, greaterThan(cfg.minLuma), reason: f.path);
      expect(q.sharpness, greaterThan(cfg.minSharpness), reason: f.path);
    }
    // ignore: avoid_print
    print('min luma $minLuma (limit ${cfg.minLuma}), min sharpness $minSharp (limit ${cfg.minSharpness})');
  });
}
