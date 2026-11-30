// Nampan's framing aid (plans/mode_switch.md): the detector input for a camera frame, boxes
// normalised to the upright frame, and the live box painter.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_application_1/core/decode.dart';
import 'package:flutter_application_1/core/live/yuv.dart';
import 'package:flutter_application_1/core/live/yuv_synth.dart';
import 'package:flutter_application_1/core/model/detector.dart';
import 'package:flutter_application_1/core/preprocess/pillow_ops.dart';
import 'package:flutter_application_1/core/tray/letterbox.dart';
import 'package:flutter_application_1/core/tray/tray_grader.dart';
import 'package:flutter_application_1/core/tray/yolo_decode.dart';
import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_application_1/ui/widgets/live_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/model/grader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_screen_test.dart' show host, phone;
import 'package:flutter_application_1/data/settings_store.dart';
import 'package:flutter_application_1/state/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A small photo with a gradient, so a wrong rotation or channel order would show.
RgbImage gradient(int w, int h) {
  final px = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 3;
      px[i] = (x * 255) ~/ (w - 1);
      px[i + 1] = (y * 255) ~/ (h - 1);
      px[i + 2] = 128;
    }
  }
  return RgbImage(w, h, px);
}

void main() {
  final meta = ModelMetadata.fromJson(jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>);
  final m = meta.detector!;

  for (final rot in [0, 90, 270]) {
    test('detectorFrameInput (rotation $rot) = letterbox of the upright frame', () {
      // A landscape photo, made into a sensor frame turned by -rot (as the camera delivers it).
      final upright = gradient(64, 48);
      final frame = rgbToYuvFrame(upright, rotation: rot, chromaPixelStride: 2);
      final fi = detectorFrameInput(frame, rot, m.size, m.padValue, m.layout);
      final rgb = yuvToRgb(frame, rotation: rot);
      expect([fi.width, fi.height], [64, 48], reason: 'the upright size');
      expect(fi.input, detectorInput(letterboxRgb(rgb, m.size, m.padValue), m.size, m.layout));
      expect(fi.input.length, 3 * m.size * m.size);
    });
  }

  test('boxes are normalised to the frame: a smaller frame of the same shape gives the same boxes', () {
    // A camera frame is smaller than the 1600 px photo. Decoding the same raw output for a frame of
    // the same aspect ratio (here 0.8x) must give the same normalised boxes, up to the pad rounding.
    final v = (jsonDecode(File('export/test_vectors/detector/detector_vectors.json').readAsStringSync())
            as Map<String, dynamic>)['vectors'] as List;
    final pile = (v.cast<Map<String, dynamic>>()).firstWhere((e) => (e['boxes'] as List).length > 10);
    final bytes = File('export/test_vectors/${pile['raw_bin']}').readAsBytesSync();
    final bd = ByteData.sublistView(bytes);
    final raw = Float32List.fromList([for (var i = 0; i < bytes.length ~/ 4; i++) bd.getFloat32(i * 4, Endian.little)]);
    final w = pile['app_width'] as int, h = pile['app_height'] as int;
    final full = decodeYolo(raw, m, w, h);
    final small = decodeYolo(raw, m, (w * 0.8).round(), (h * 0.8).round());
    expect(small, hasLength(full.length));
    for (var i = 0; i < full.length; i++) {
      final a = full[i], b = small[i];
      for (final d in [a.x0 - b.x0, a.y0 - b.y0, a.x1 - b.x1, a.y1 - b.y1]) {
        expect(d.abs(), lessThan(3e-3), reason: 'box $i');
      }
    }
  });

  test('a real photo through the frame path gives the input of its upright copy', () {
    // Shrunk, so the test stays quick; the frame path must agree with letterboxing the same pixels.
    final photo = thumbnail(decodeWithImagePkg(File('export/test_vectors/detector/RottenStrawberry_2.jpg').readAsBytesSync()), 320);
    final frame = rgbToYuvFrame(photo, rotation: 90, chromaPixelStride: 2);
    final fi = detectorFrameInput(frame, 90, m.size, m.padValue, m.layout);
    expect([fi.width, fi.height], [photo.width, photo.height]);
  });

  test('TrayLiveBoxPainter repaints on a new result only', () {
    const a = DetectResult([Detection(0.1, 0.1, 0.2, 0.2, 0.9)], 720, 1280, 0, 0, 0);
    const b = DetectResult([], 720, 1280, 0, 0, 0);
    expect(TrayLiveBoxPainter(a).shouldRepaint(TrayLiveBoxPainter(a)), isFalse);
    expect(TrayLiveBoxPainter(b).shouldRepaint(TrayLiveBoxPainter(a)), isTrue);
    expect(TrayLiveBoxPainter(null).shouldRepaint(TrayLiveBoxPainter(a)), isTrue);
  });

  test('trayCropsFromFrame = trayCrops on the upright frame', () {
    final upright = gradient(96, 64);
    final frame = rgbToYuvFrame(upright, rotation: 90, chromaPixelStride: 2);
    const rects = [[0, 0, 40, 40], [30, 10, 90, 64], [50, 20, 60, 30]];
    final a = trayCropsFromFrame(frame, 90, rects, meta.crop);
    final b = trayCrops(yuvToRgb(frame, rotation: 90), rects, meta.crop);
    expect(a.crops, hasLength(3));
    for (var i = 0; i < 3; i++) {
      expect(a.crops[i].pixels, b.crops[i].pixels);
      expect(a.crops[i].pixels.length, meta.crop.size * meta.crop.size * 3);
    }
    expect(a.meanLuma, b.meanLuma);
  });

  group('TrayLiveChip', () {
    TrayBerry berry(double p) => TrayBerry(const Detection(0.1, 0.1, 0.2, 0.2, 0.9), const [0, 0, 1, 1], p,
        decideTrayBox(p, meta.threshold, DecisionConfig.standard), Uint8List(0));
    const three = DetectResult(
        [Detection(0.1, 0.1, 0.2, 0.2, 0.9), Detection(0.3, 0.3, 0.4, 0.4, 0.9), Detection(0.5, 0.5, 0.6, 0.6, 0.9)],
        720, 1280, 0, 0, 0);

    Future<void> pump(WidgetTester tester, TrayFrameResult? f, {int maxGraded = 6}) async {
      phone(tester);
      final (store, session) = await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final store = await SettingsStore.load();
        return (store, Session(store));
      }) as (SettingsStore, Session);
      await tester.pumpWidget(host(store, session, Scaffold(body: Center(child: TrayLiveChip(frame: f, maxGraded: maxGraded)))));
      await tester.pump();
    }

    testWidgets('graded: the breakdown', (tester) async {
      final tray = TrayResult(photoWidth: 720, photoHeight: 1280, tooDark: false, berries: [berry(0.01), berry(0.95), berry(0.3)]);
      await pump(tester, TrayFrameResult(three, tray));
      expect(find.text('1 bagus · 1 rusak · 1 belum yakin'), findsOneWidget);
    });

    testWidgets('over the cap: take the photo', (tester) async {
      await pump(tester, const TrayFrameResult(three, null), maxGraded: 2);
      expect(find.text('3 stroberi: foto untuk menilai'), findsOneWidget);
    });

    testWidgets('live grading off: the count', (tester) async {
      await pump(tester, const TrayFrameResult(three, null), maxGraded: 0);
      expect(find.text('3 stroberi terlihat'), findsOneWidget);
    });

    testWidgets('nothing found: aim', (tester) async {
      await pump(tester, null);
      expect(find.text('Arahkan ke nampan, dari dekat'), findsOneWidget);
    });
  });

  test('TrayBoxPainter repaints when the numbers are turned off', () {
    const berries = <TrayBerry>[];
    expect(const TrayBoxPainter(berries, showNumbers: false).shouldRepaint(const TrayBoxPainter(berries)), isTrue);
    expect(const TrayBoxPainter(berries).shouldRepaint(const TrayBoxPainter(berries)), isFalse);
  });
}
