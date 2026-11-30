// Tray mode's pure logic (plans/phase4_steps3-4.md, step 3d): the decision per berry, the counts and
// the damaged share, the reading order, the photo luma, and the box crops on the detector vectors.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart';
import 'package:flutter_application_1/core/preprocess/pillow_ops.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_application_1/core/tray/tray_grader.dart';
import 'package:flutter_application_1/core/tray/yolo_decode.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

import 'yolo_decode_test.dart' show readRaw;

const vecDir = 'export/test_vectors';

/// A berry with a box of [w] x [h] centred at ([cx], [cy]) (normalised), graded [p].
TrayBerry berry(double p, {double cx = 0.5, double cy = 0.5, double w = 0.1, double h = 0.1, double threshold = 0.2611}) =>
    TrayBerry(Detection(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2, 0.9), const [0, 0, 1, 1], p,
        decideTrayBox(p, threshold, DecisionConfig.standard), Uint8List(0));

RgbImage solid(int w, int h, int r, int g, int b) {
  final px = Uint8List(w * h * 3);
  for (var i = 0; i < w * h; i++) {
    px[3 * i] = r;
    px[3 * i + 1] = g;
    px[3 * i + 2] = b;
  }
  return RgbImage(w, h, px);
}

void main() {
  final meta = ModelMetadata.fromJson(jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>);
  final t = meta.threshold;

  group('decideTrayBox', () {
    Decision d(double p) => decideTrayBox(p, t, DecisionConfig.standard);

    test('threshold from metadata.json', () => expect(t, closeTo(0.2611, 1e-9)));

    test('p 0.10: good, likely', () {
      expect(d(0.10).outcome, Outcome.good);
      expect(d(0.10).veryLikely, isFalse);
    });
    test('p 0.01: good, very likely', () {
      expect(d(0.01).outcome, Outcome.good);
      expect(d(0.01).veryLikely, isTrue);
    });
    test('p 0.20: unsure, verdict good', () {
      expect(d(0.20).outcome, Outcome.unsure);
      expect(d(0.20).verdict, Outcome.good);
    });
    test('p 0.30: unsure, verdict damaged', () {
      expect(d(0.30).outcome, Outcome.unsure);
      expect(d(0.30).verdict, Outcome.damaged);
    });
    test('p 0.40: damaged (the band is [0.15, 0.40))', () {
      expect(d(0.40).outcome, Outcome.damaged);
      expect(d(0.40).veryLikely, isFalse);
    });
    test('p 0.95: damaged, very likely', () {
      expect(d(0.95).outcome, Outcome.damaged);
      expect(d(0.95).veryLikely, isTrue);
    });
    test('never a non-verdict outcome other than unsure', () {
      for (var p = 0.0; p <= 1.0; p += 0.01) {
        expect(d(p).outcome, isIn([Outcome.good, Outcome.damaged, Outcome.unsure]));
      }
    });
  });

  group('tally and damaged share', () {
    test('3 good + 2 damaged + 1 unsure', () {
      final r = TrayResult(
        photoWidth: 100,
        photoHeight: 100,
        tooDark: false,
        berries: [berry(0.05), berry(0.02), berry(0.10), berry(0.90), berry(0.60), berry(0.20)],
      );
      expect(r.count, 6);
      expect(r.tally, const Tally(good: 3, damaged: 2, unsure: 1));
      expect(r.damagedShare, closeTo(0.4, 1e-9));
    });

    test('all unsure: no share', () {
      final r = TrayResult(photoWidth: 1, photoHeight: 1, tooDark: false, berries: [berry(0.2), berry(0.3)]);
      expect(r.tally, const Tally(unsure: 2));
      expect(r.damagedShare, isNull);
    });

    test('no berries: empty tally, no share', () {
      const r = TrayResult(photoWidth: 1, photoHeight: 1, tooDark: false, berries: []);
      expect(r.tally, Tally.empty);
      expect(r.damagedShare, isNull);
    });
  });

  test('orderBerries: two rows of 3, shuffled, numbered in reading order', () {
    // Top row y ~0.2 (slightly uneven), bottom row y ~0.6; p encodes the expected number.
    final top = [berry(0.01, cx: 0.2, cy: 0.21), berry(0.02, cx: 0.5, cy: 0.18), berry(0.03, cx: 0.8, cy: 0.22)];
    final bottom = [berry(0.04, cx: 0.15, cy: 0.62), berry(0.05, cx: 0.45, cy: 0.58), berry(0.06, cx: 0.85, cy: 0.6)];
    final shuffled = [bottom[2], top[1], bottom[0], top[2], bottom[1], top[0]];
    final out = orderBerries(shuffled);
    expect(out.map((b) => b.p), [0.01, 0.02, 0.03, 0.04, 0.05, 0.06]);
    expect(out.map((b) => b.number), [1, 2, 3, 4, 5, 6]);
    expect(orderBerries([]), isEmpty);
  });

  group('photoMeanLuma', () {
    test('white', () => expect(photoMeanLuma(solid(37, 23, 255, 255, 255)), closeTo(255, 0.5)));
    test('black', () => expect(photoMeanLuma(solid(37, 23, 0, 0, 0)), closeTo(0, 1e-9)));
    test('(100, 150, 50)', () {
      expect(photoMeanLuma(solid(40, 40, 100, 150, 50)), closeTo(0.299 * 100 + 0.587 * 150 + 0.114 * 50, 0.5));
    });
  });

  // The crops the grader gets, on the detector vectors. P can't be checked here (no tflite in
  // flutter test): that's the phone self-test (step 4c).
  group('crops on the detector vectors', () {
    final m = meta.detector!;
    final dv = jsonDecode(File('$vecDir/detector/detector_vectors.json').readAsStringSync()) as Map<String, dynamic>;
    for (final v in (dv['vectors'] as List).cast<Map<String, dynamic>>()) {
      test('${v['file']}', () {
        final w = v['app_width'] as int, h = v['app_height'] as int;
        final photo = thumbnail(decodeWithImagePkg(File('$vecDir/${v['file']}').readAsBytesSync()), m.appLongSide);
        expect([photo.width, photo.height], [w, h]);
        final dets = decodeYolo(readRaw('$vecDir/${v['raw_bin']}'), m, w, h);
        final want = (v['boxes'] as List).cast<Map<String, dynamic>>();
        expect(dets, hasLength(want.length));
        final means = <String>[];
        for (var i = 0; i < dets.length; i++) {
          final rect = trayCropRect(dets[i], w, h, m.cropMargin);
          expect(rect, (want[i]['crop_rect'] as List).cast<int>());
          final fp = fitPadImage(cropRgb(photo, rect), meta.crop, crop: false);
          expect(fp.pixels.length, meta.crop.size * meta.crop.size * 3);
          expect(fp.input.length, meta.crop.size * meta.crop.size * 3);
          expect(fp.box, isNull);
          // The crop keeps its aspect: the content fills the 224 square on its longer side.
          final cw = rect[2] - rect[0], ch = rect[3] - rect[1];
          if (cw >= meta.crop.size || ch >= meta.crop.size) {
            expect(fp.contentRect[2] == meta.crop.size || fp.contentRect[3] == meta.crop.size, isTrue);
          }
          final mean = fp.pixels.fold<int>(0, (a, b) => a + b) / fp.pixels.length;
          means.add('${mean.toStringAsFixed(1)} (want p ${want[i]['p_damaged']})');
        }
        // ignore: avoid_print
        print('${v['file']}: ${dets.length} boxes, crop means ${means.join(', ')}');
      });
    }
  });

  test('routeToTray: 2+ berries get the tray result', () {
    expect([0, 1, 2, 3, 18].map(routeToTray), [false, false, true, true, true]);
  });
}
