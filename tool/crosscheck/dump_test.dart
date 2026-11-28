// Cross-check, step 1: decode each test vector with the `image` package and write
//   build/crosscheck/<name>.rgb      the decoded upright RGB (what all three ports get as input)
//   build/crosscheck/<name>.dart.rgb the Dart 224x224x3 output
//   build/crosscheck/<name>.json     {width, height, box, border_plainness, border_luma}
// Then check.mjs (preprocess.js) and check.py (preprocess.py) run on the same .rgb and compare.
// Run: flutter test tool/crosscheck/dump_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final meta = ModelMetadata.fromJson(
    jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final tv = jsonDecode(File('export/test_vectors/test_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final out = Directory('build/crosscheck')..createSync(recursive: true);

  for (final v in (tv['vectors'] as List).cast<Map<String, dynamic>>()) {
    final name = (v['file'] as String).replaceAll('.jpg', '');
    test('dump $name', () {
      final image = decodeWithImagePkg(File('export/test_vectors/${v['file']}').readAsBytesSync());
      final r = fitPadImage(image, meta.crop);
      File('${out.path}/$name.rgb').writeAsBytesSync(image.px);
      File('${out.path}/$name.dart.rgb').writeAsBytesSync(r.pixels);
      File('${out.path}/$name.json')
          .writeAsStringSync(jsonEncode({
            'width': image.width,
            'height': image.height,
            'box': r.box,
            'border_plainness': r.background.plainness,
            'border_luma': r.background.luma,
          }));
    });
  }
}
