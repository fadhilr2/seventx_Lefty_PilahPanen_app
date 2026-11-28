// The Dart crop on export/test_vectors/ against test_vectors.json (made by notebook 03 with Pillow).
// Differences here combine porting errors and JPEG decoder differences (the `image` package vs
// Pillow's libjpeg); tool/crosscheck/ separates the two.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

const statTolerance = 1.0;

void main() {
  final meta = ModelMetadata.fromJson(
    jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final tv = jsonDecode(File('export/test_vectors/test_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final vectors = (tv['vectors'] as List).cast<Map<String, dynamic>>();

  test('labels.txt matches metadata.json', () {
    meta.checkLabels(File('export/labels.txt').readAsStringSync());
  });

  // 10 strawberries from notebook 03; notebook 04 adds `kind: negative` vectors (not strawberries).
  // The crop must match on both; gate scores are checked on the phone (self-test), not here.
  test('there are 10 strawberry test vectors', () {
    expect(vectors.where((v) => (v['kind'] ?? 'strawberry') == 'strawberry'), hasLength(10));
  });

  test('metadata.json gate block (when the export has one) matches the grader input', () {
    final g = meta.gate;
    if (g == null) return; // export from before notebook 04
    expect(g.inputShape, meta.inputShape);
    expect(g.outputShape, [1, 1]);
    expect(g.threshold, inInclusiveRange(0, 1));
    expect(File('export/${g.file}').existsSync(), isTrue, reason: 'export/${g.file} (download it from Drive)');
    for (final v in vectors) {
      expect(v['gate_score'], isNotNull, reason: '${v['file']} has no gate_score: download test_vectors/ again');
    }
  });

  for (final v in vectors) {
    test('${v['file']} (${v['description']})', () {
      final image = decodeWithImagePkg(File('export/test_vectors/${v['file']}').readAsBytesSync());
      expect([image.width, image.height], [v['width'], v['height']], reason: 'decoded size (EXIF)');

      final r = fitPadImage(image, meta.crop);
      final want = (v['box'] as List?)?.cast<int>();
      final tol = 0.01 * math.max(image.width, image.height);
      if (want == null) {
        expect(r.box, isNull);
      } else {
        expect(r.box, isNotNull, reason: 'expected a box $want');
        final diff = Iterable.generate(4, (i) => (r.box![i] - want[i]).abs()).reduce(math.max);
        expect(diff, lessThanOrEqualTo(tol), reason: 'box ${r.box} vs $want');
      }

      final n = r.pixels.length;
      final mean = r.pixels.fold<int>(0, (a, b) => a + b) / n;
      final variance = r.pixels.fold<double>(0, (a, b) => a + (b - mean) * (b - mean)) / n;
      final std = math.sqrt(variance);
      final dMean = mean - (v['mean'] as num), dStd = std - (v['std'] as num);
      // ignore: avoid_print
      print('${v['file']}: box ${r.box} (want $want), '
          'mean ${mean.toStringAsFixed(3)} (Δ ${dMean.toStringAsFixed(3)}), '
          'std ${std.toStringAsFixed(3)} (Δ ${dStd.toStringAsFixed(3)})');
      expect(dMean.abs(), lessThanOrEqualTo(statTolerance), reason: 'mean');
      expect(dStd.abs(), lessThanOrEqualTo(statTolerance), reason: 'std');
      expect(r.input.length, meta.inputShape.reduce((a, b) => a * b));
    });
  }
}
