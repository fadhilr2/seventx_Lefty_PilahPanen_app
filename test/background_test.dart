// The border check (plans/background_check.md): synthetic borders, then the test vectors.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/core/preprocess/pillow_ops.dart' show borderMedian;
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

/// A [s] x [s] image filled with [rgb]; [paint] may change pixels.
RgbImage solid(int s, List<int> rgb, [void Function(Uint8List px, int x, int y)? paint]) {
  final px = Uint8List(s * s * 3);
  for (var y = 0; y < s; y++) {
    for (var x = 0; x < s; x++) {
      final i = (y * s + x) * 3;
      px[i] = rgb[0];
      px[i + 1] = rgb[1];
      px[i + 2] = rgb[2];
      paint?.call(px, x, y);
    }
  }
  return RgbImage(s, s, px);
}

Background bgOf(RgbImage small) => measureBackground(small, borderMedian(small), CropParams.defaults);

void main() {
  const cfg = DecisionConfig.standard;
  bool passes(Background b) => b.plainness >= cfg.minBorderPlainness && b.luma >= cfg.minBorderLuma;

  test('a white border is fully plain and bright', () {
    final b = bgOf(solid(256, [255, 255, 255]));
    expect(b.plainness, 1.0);
    expect(b.luma, closeTo(255, 1e-9));
  });

  test('a black border is plain but dark', () {
    final b = bgOf(solid(256, [0, 0, 0]));
    expect(b.plainness, 1.0);
    expect(b.luma, 0);
    expect(passes(b), isFalse);
  });

  test('a black top edge on a white photo: the rest of the border is plain', () {
    // Border = 4 x 256 = 1,024 values; the top edge (256) plus its 2 corners in the side edges are black.
    final b = bgOf(solid(256, [255, 255, 255], (px, x, y) {
      if (y == 0) px.fillRange(x * 3, x * 3 + 3, 0);
    }));
    expect(b.plainness, closeTo((1024 - 258) / 1024, 1e-9));
    expect(b.luma, closeTo(255, 1e-9));
  });

  test('the measurement runs on the mask copy inside fitPadImage, even with no berry', () {
    final r = fitPadImage(solid(600, [200, 200, 200]), CropParams.defaults);
    expect(r.box, isNull);
    expect(r.background.plainness, 1.0);
    expect(r.background.luma, closeTo(200, 1e-9));
  });

  group('test vectors', () {
    final meta = ModelMetadata.fromJson(
      jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>,
    );
    final tv = jsonDecode(File('export/test_vectors/test_vectors.json').readAsStringSync()) as Map<String, dynamic>;
    // Flagged on purpose (plans/background_check.md): a crate photo and the two dark Open Images negatives.
    bool expectFlag(String file) => file == 'FreshStrawberry_176.jpg' || file.startsWith('neg_openimages_');

    for (final v in (tv['vectors'] as List).cast<Map<String, dynamic>>()) {
      final file = v['file'] as String;
      test('$file ${expectFlag(file) ? 'is flagged' : 'passes'}', () {
        final image = decodeWithImagePkg(File('export/test_vectors/$file').readAsBytesSync());
        final b = fitPadImage(image, meta.crop).background;
        // ignore: avoid_print
        print('$file: $b');
        expect(passes(b), !expectFlag(file), reason: '$b');
      });
    }
  });
}
