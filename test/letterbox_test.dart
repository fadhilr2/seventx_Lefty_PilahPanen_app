// The Dart letterbox against the `_input.png` files notebook 06 (section 8) wrote with Ultralytics.
// The geometry must be exact. The pixels can't be: the JPEG decoder differs (the `image` package vs
// libjpeg) and the bilinear resize isn't OpenCV's SIMD code. The shrink to app size is Pillow-exact.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/pillow_ops.dart';
import 'package:flutter_application_1/core/tray/letterbox.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const vecDir = 'export/test_vectors';
const meanTolerance = 1.5; // mean |difference| over the photo area, in levels (0-255)

void main() {
  final meta = ModelMetadata.fromJson(jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>);
  final m = meta.detector!;
  final dv = jsonDecode(File('$vecDir/detector/detector_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final vectors = (dv['vectors'] as List).cast<Map<String, dynamic>>();

  for (final v in vectors) {
    test('letterbox ${v['file']}', () {
      final w = v['app_width'] as int, h = v['app_height'] as int;
      final want = v['letterbox'] as Map<String, dynamic>;
      final g = letterboxGeometry(w, h, m.size);
      expect([g.newW, g.newH, g.left, g.top], [want['new_w'], want['new_h'], want['left'], want['top']], reason: 'geometry');

      // The app-size photo, as notebook 06 made it: upright, then Pillow thumbnail to app_long_side.
      final photo = thumbnail(decodeWithImagePkg(File('$vecDir/${v['file']}').readAsBytesSync()), m.appLongSide);
      expect([photo.width, photo.height], [w, h], reason: 'app-size photo');

      final ours = letterboxRgb(photo, m.size, m.padValue);
      final png = img.decodePng(File('$vecDir/${v['input_png']}').readAsBytesSync())!;
      expect([png.width, png.height], [m.size, m.size]);
      final theirs = png.convert(numChannels: 3).getBytes(order: img.ChannelOrder.rgb);

      var sum = 0, n = 0, worst = 0, padWrong = 0;
      for (var y = 0; y < m.size; y++) {
        for (var x = 0; x < m.size; x++) {
          final inside = x >= g.left && x < g.left + g.newW && y >= g.top && y < g.top + g.newH;
          for (var c = 0; c < 3; c++) {
            final i = (y * m.size + x) * 3 + c;
            if (inside) {
              final d = (ours[i] - theirs[i]).abs();
              sum += d;
              n++;
              worst = math.max(worst, d);
            } else if (ours[i] != m.padValue || theirs[i] != m.padValue) {
              padWrong++;
            }
          }
        }
      }
      final mean = sum / n;
      // ignore: avoid_print
      print('${v['file']}: mean |diff| ${mean.toStringAsFixed(3)}, max $worst');
      expect(padWrong, 0, reason: 'the pad must be exactly ${m.padValue} in both');
      expect(mean, lessThan(meanTolerance));
    });
  }

  test('detectorInput: NCHW puts all R, then all G, then all B, divided by 255', () {
    final rgb = Uint8List.fromList([255, 0, 51, 0, 102, 255]); // 2 pixels (size would be sqrt(2): use n = 2)
    final nchw = _input(rgb, 2, 'NCHW'), nhwc = _input(rgb, 2, 'NHWC');
    expect(nchw, [1.0, 0.0, 0.0, 0.4, 0.2, 1.0].map((e) => closeTo(e, 1e-6)).toList());
    expect(nhwc, [1.0, 0.0, 0.2, 0.0, 0.4, 1.0].map((e) => closeTo(e, 1e-6)).toList());
  });
}

/// detectorInput for a 1 x n "image" (the function only needs size * size pixels).
List<double> _input(Uint8List rgb, int pixels, String layout) {
  // detectorInput takes a square side; pad 2 pixels into a 2x2 square (4 pixels) and keep the first ones.
  final sq = Uint8List(4 * 3)..setRange(0, rgb.length, rgb);
  final out = detectorInput(sq, 2, layout);
  if (layout == 'NCHW') return [for (var c = 0; c < 3; c++) ...out.sublist(c * 4, c * 4 + pixels)];
  return out.sublist(0, pixels * 3);
}
