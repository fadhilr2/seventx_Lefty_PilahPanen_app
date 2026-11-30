// The Dart decode + NMS on the detector's raw outputs, against the boxes notebook 06 (section 8) wrote
// with its NumPy decode (itself checked against Ultralytics' predict). Pure logic, so it must be exact:
// same boxes in the same order, box within 1e-4, score within 1e-5, and identical crop rectangles.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_application_1/core/tray/yolo_decode.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

const vecDir = 'export/test_vectors';

Float32List readRaw(String path) {
  final bytes = File(path).readAsBytesSync();
  final bd = ByteData.sublistView(bytes);
  return Float32List.fromList([for (var i = 0; i < bytes.length ~/ 4; i++) bd.getFloat32(i * 4, Endian.little)]);
}

void main() {
  final meta = ModelMetadata.fromJson(jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>);
  final dv = jsonDecode(File('$vecDir/detector/detector_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final vectors = (dv['vectors'] as List).cast<Map<String, dynamic>>();

  test('the export has a detector and its vectors', () {
    expect(meta.detector, isNotNull, reason: 'metadata.json has no detector block: download models/export/ again');
    expect(File('export/${meta.detector!.file}').existsSync(), isTrue);
    expect(vectors, hasLength(16));
    expect(dv['input_layout'], meta.detector!.layout);
  });

  for (final v in vectors) {
    test('decode ${v['file']} (${v['description']})', () {
      final m = meta.detector!;
      final raw = readRaw('$vecDir/${v['raw_bin']}');
      expect((v['raw_shape'] as List).cast<int>(), m.outputShape);
      final w = v['app_width'] as int, h = v['app_height'] as int;
      final got = decodeYolo(raw, m, w, h);
      final want = (v['boxes'] as List).cast<Map<String, dynamic>>();
      expect(got, hasLength(want.length), reason: 'box count');
      for (var i = 0; i < want.length; i++) {
        final b = (want[i]['box'] as List).cast<num>();
        final g = got[i];
        final diff = [g.x0 - b[0], g.y0 - b[1], g.x1 - b[2], g.y1 - b[3]].map((d) => d.abs()).reduce((a, c) => a > c ? a : c);
        expect(diff, lessThan(1e-4), reason: 'box $i: $g vs $b');
        expect((g.score - (want[i]['score'] as num)).abs(), lessThan(1e-5), reason: 'score $i');
        expect(trayCropRect(g, w, h, m.cropMargin), (want[i]['crop_rect'] as List).cast<int>(), reason: 'crop rect $i');
      }
    });
  }

  test('NMS keeps the better of two overlapping boxes and drops scores at the threshold', () {
    final m = meta.detector!;
    final n = m.anchors;
    final raw = Float32List(5 * n);
    void put(int i, double cx, double cy, double w, double h, double s) {
      raw[i] = cx / 640;
      raw[n + i] = cy / 640;
      raw[2 * n + i] = w / 640;
      raw[3 * n + i] = h / 640;
      raw[4 * n + i] = s;
    }

    put(0, 100, 100, 50, 50, 0.80);
    put(1, 102, 101, 50, 50, 0.90); // overlaps box 0 (IoU ~0.9): box 0 is dropped
    put(2, 400, 400, 60, 60, 0.70);
    put(3, 300, 300, 40, 40, m.conf); // exactly at the threshold: dropped (score > conf)
    final got = decodeYolo(raw, m, 640, 640); // a square 640 photo: no letterbox offset
    expect(got, hasLength(2));
    expect(got[0].score, closeTo(0.90, 1e-6));
    expect(got[0].x0 * 640, closeTo(77, 1e-3));
    expect(got[1].score, closeTo(0.70, 1e-6));
  });
}
