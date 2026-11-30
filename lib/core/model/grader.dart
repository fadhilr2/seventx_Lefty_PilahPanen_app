/// Loads the models and metadata once, and grades one upright photo: crop (in an isolate),
/// then the gate ("is it a strawberry?", if the export has one) and the grader, each in
/// tflite_flutter's IsolateInterpreter. Both models get the same crop.
/// [Grader.gradeFrame] does the same for a live camera frame (plans/phase3.md).
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../data/metadata.dart';
import '../decision.dart';
import '../live/yuv.dart';
import '../preprocess/berry_crop.dart';
import '../quality.dart';
import '../tray/tray_grader.dart';
import '../tray/yolo_decode.dart';
import 'detector.dart';

const _exportDir = 'export';

class GradeResult {
  /// P(damaged), the model output; null when no berry was found (inference is skipped).
  final double? p;

  /// Crop box in the graded image, or null if no berry was found.
  final List<int>? box;

  /// The 224x224 RGB the model saw (for the crop preview).
  final Uint8List pixels;

  /// Brightness and sharpness of [pixels], padding excluded.
  final QualityReport quality;

  /// What to tell the user (threshold from metadata.json, the rest from DecisionConfig).
  final Decision decision;

  final int msCrop;
  final int msInfer;

  /// The gate score (metadata.json `gate`), or null when there is no gate or no berry was found.
  final double? gateScore;
  final int msGate;

  /// How plain and light the photo's border is (measured even when no berry was found).
  final Background? background;

  /// Size of the upright image [box] refers to (0 when unknown).
  final int imageWidth, imageHeight;

  const GradeResult(this.p, this.box, this.pixels, this.quality, this.decision, this.msCrop, this.msInfer,
      {this.gateScore, this.msGate = 0, this.background, this.imageWidth = 0, this.imageHeight = 0});
}

class _CropOut {
  final FitPadResult fp;
  final QualityReport quality;
  final int width, height;
  _CropOut(this.fp, this.quality, this.width, this.height);
}

/// A Foto-mode photo (plans/foto_auto.md): exactly one of [single] and [tray] is set.
class PhotoResult {
  final GradeResult? single;
  final TrayResult? tray;

  /// The detector's count (null without a detector).
  final int? detected;
  const PhotoResult({this.single, this.tray, this.detected});
}

/// One live frame in Nampan (plans/tray_live_grade.md): the detector's boxes, and the graded tray
/// when there were 1..maxGraded berries (null otherwise: boxes only).
class TrayFrameResult {
  final DetectResult detect;
  final TrayResult? tray;
  const TrayFrameResult(this.detect, this.tray);
}

/// Crop + quality: the part that runs in Isolate.run.
_CropOut _cropAndMeasure(RgbImage image, CropParams crop) {
  final fp = fitPadImage(image, crop);
  return _CropOut(fp, measureQuality(fp.pixels, crop.size, fp.contentRect), image.width, image.height);
}

class Grader {
  final ModelMetadata meta;
  DecisionConfig config = DecisionConfig.standard;
  final Interpreter _interpreter;
  final IsolateInterpreter _isolate;
  final Interpreter? _gateInterpreter;
  final IsolateInterpreter? _gateIsolate;
  Future<void> _queue = Future.value();

  /// Tray mode's detector, opened on first use (metadata.json `detector`; null if the export has none).
  Detector? _detector;
  final int _threads;

  Grader._(this.meta, this._interpreter, this._isolate, this._gateInterpreter, this._gateIsolate, this._threads);

  bool get hasGate => _gateIsolate != null;

  /// True when the export has a detector block: tray mode can be offered.
  bool get hasDetector => meta.detector != null;

  static Future<Grader> load({int threads = 4}) async {
    final meta = ModelMetadata.fromJson(
      jsonDecode(await rootBundle.loadString('$_exportDir/metadata.json')) as Map<String, dynamic>,
    );
    meta.checkLabels(await rootBundle.loadString('$_exportDir/labels.txt'));
    final interpreter = await _open(meta.modelFile, meta.inputShape, meta.outputShape, threads);
    final isolate = await IsolateInterpreter.create(address: interpreter.address);
    Interpreter? gate;
    IsolateInterpreter? gateIsolate;
    final g = meta.gate;
    if (g != null) {
      if (!_sameShape(g.inputShape, meta.inputShape)) {
        throw StateError('Gate input ${g.inputShape} differs from the grader input ${meta.inputShape}');
      }
      gate = await _open(g.file, g.inputShape, g.outputShape, threads);
      gateIsolate = await IsolateInterpreter.create(address: gate.address);
    }
    return Grader._(meta, interpreter, isolate, gate, gateIsolate, threads);
  }

  /// Opens one .tflite from export/ and checks its tensors against metadata.json.
  static Future<Interpreter> _open(String file, List<int> inShape, List<int> outShape, int threads) async {
    final it = await Interpreter.fromAsset('$_exportDir/$file', options: InterpreterOptions()..threads = threads);
    final input = it.getInputTensor(0), output = it.getOutputTensor(0);
    if (!_sameShape(input.shape, inShape) || input.type != TensorType.float32) {
      throw StateError('$file input ${input.shape} ${input.type}, metadata says $inShape float32');
    }
    if (!_sameShape(output.shape, outShape) || output.type != TensorType.float32) {
      throw StateError('$file output ${output.shape} ${output.type}, metadata says $outShape float32');
    }
    return it;
  }

  /// One float32 output from a [1, 1] model.
  static Future<double> _run1(IsolateInterpreter it, Float32List input) async {
    final out = Uint8List(4);
    await it.run(input.buffer.asUint8List(), out);
    return ByteData.sublistView(out).getFloat32(0, Endian.host);
  }

  static bool _sameShape(List<int> a, List<int> b) =>
      a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);

  /// Grades one upright RGB photo. Calls are run one at a time: IsolateInterpreter.run
  /// silently does nothing if it is called while busy.
  Future<GradeResult> grade(RgbImage image) {
    final crop = meta.crop;
    return _enqueue(() => _cropStill(image, crop));
  }

  /// Foto mode (plans/foto_auto.md): detect first; [routeToTray] (2+ berries) -> the tray result
  /// from the same detection, otherwise the single-berry result as [grade]. Without a detector, just
  /// [grade]. One queued job.
  Future<PhotoResult> gradePhoto(RgbImage image) {
    final m = meta.detector;
    final crop = meta.crop;
    if (m == null) return grade(image).then((g) => PhotoResult(single: g));
    return _serial(() async {
      _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
      final det = await _detector!.detect(image);
      final n = det.detections.length;
      if (routeToTray(n)) {
        return PhotoResult(tray: await _gradeDetections(det, m, (rects) => _cropTray(image, rects, crop)), detected: n);
      }
      return PhotoResult(single: await _grade(() => _cropStill(image, crop)), detected: n);
    });
  }

  /// Grades one live camera frame: YUV -> upright RGB (rotated by [rotation], the sensor
  /// orientation), then the same crop and models as [grade]. The conversion and the crop share one
  /// Isolate.run, so the RGB never comes back to the main isolate. Same queue as [grade].
  Future<GradeResult> gradeFrame(LiveFrame frame, int rotation) {
    final crop = meta.crop;
    return _enqueue(() => _cropFrame(frame, rotation, crop));
  }

  // Static, so the closures sent to Isolate.run can't capture `this` (the interpreters' ports).
  static Future<_CropOut> _cropStill(RgbImage image, CropParams crop) =>
      Isolate.run(() => _cropAndMeasure(image, crop));
  static Future<_CropOut> _cropFrame(LiveFrame frame, int rotation, CropParams crop) =>
      Isolate.run(() => _cropAndMeasure(yuvToRgb(frame, rotation: rotation), crop));

  /// Finds the berries in one upright photo (tray mode). The detector is opened on the first call.
  /// Same queue as [grade]: only one interpreter call runs at a time.
  Future<DetectResult> detect(RgbImage photo) {
    final m = meta.detector;
    if (m == null) throw StateError('This export has no detector (metadata.json: no detector block)');
    return _serial(() async {
      _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
      return _detector!.detect(photo);
    });
  }

  /// Tray mode: find the berries, crop each one (square, crop_margin), grade each crop as is (no
  /// berry crop, no gate). One queued job: detection, crops and grading never interleave with
  /// grade() / gradeFrame(). Never call [detect] or [grade] from inside it: the queue would wait
  /// for itself.
  Future<TrayResult> gradeTray(RgbImage photo) {
    final m = meta.detector;
    if (m == null) throw StateError('This export has no detector (metadata.json: no detector block)');
    final crop = meta.crop;
    return _serial(() async {
      _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
      final det = await _detector!.detect(photo);
      return _gradeDetections(det, m, (rects) => _cropTray(photo, rects, crop));
    });
  }

  /// Nampan's live preview (plans/tray_live_grade.md): detect the berries in one camera frame and,
  /// when there are 1..[maxGraded] of them, grade each one as [gradeTray] does. More than that:
  /// boxes only. One queued job.
  Future<TrayFrameResult> gradeTrayFrame(LiveFrame frame, int rotation, {required int maxGraded}) {
    final m = meta.detector;
    if (m == null) throw StateError('This export has no detector (metadata.json: no detector block)');
    final crop = meta.crop;
    return _serial(() async {
      _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
      final det = await _detector!.detectFrame(frame, rotation);
      final n = det.detections.length;
      if (n == 0 || n > maxGraded) return TrayFrameResult(det, null);
      return TrayFrameResult(det, await _gradeDetections(det, m, (rects) => _cropTrayFrame(frame, rotation, rects, crop)));
    });
  }

  /// After detection, inside a queued job: the crops, the grader per crop (no gate), the decision
  /// per berry and the reading order. [cropStep] makes the crops in an isolate.
  Future<TrayResult> _gradeDetections(
      DetectResult det, DetectorMetadata m, Future<TrayCrops> Function(List<List<int>> rects) cropStep) async {
    final threshold = meta.threshold, cfg = config;
    final w = det.photoWidth, h = det.photoHeight;
    final rects = [for (final d in det.detections) trayCropRect(d, w, h, m.cropMargin)];
    final sw = Stopwatch()..start();
    final prep = await cropStep(rects);
    final msCrop = sw.elapsedMilliseconds;
    sw.reset();
    final berries = <TrayBerry>[];
    for (var i = 0; i < rects.length; i++) {
      final fp = prep.crops[i];
      final p = await _run1(_isolate, fp.input);
      berries.add(TrayBerry(det.detections[i], rects[i], p, decideTrayBox(p, threshold, cfg), fp.pixels));
    }
    return TrayResult(
      photoWidth: w,
      photoHeight: h,
      berries: orderBerries(berries),
      tooDark: prep.meanLuma < cfg.minLuma,
      meanLuma: prep.meanLuma,
      msDetect: det.msLetterbox + det.msInfer + det.msDecode,
      msCrop: msCrop,
      msGrade: sw.elapsedMilliseconds,
    );
  }

  // Static, so the closures sent to Isolate.run capture only plain data.
  static Future<TrayCrops> _cropTray(RgbImage photo, List<List<int>> rects, CropParams crop) =>
      Isolate.run(() => trayCrops(photo, rects, crop));
  static Future<TrayCrops> _cropTrayFrame(LiveFrame frame, int rotation, List<List<int>> rects, CropParams crop) =>
      Isolate.run(() => trayCropsFromFrame(frame, rotation, rects, crop));

  /// Tray mode's framing aid: the berries in one live camera frame (detection only, no grading).
  /// Same queue as the rest.
  Future<DetectResult> detectFrame(LiveFrame frame, int rotation) {
    final m = meta.detector;
    if (m == null) throw StateError('This export has no detector (metadata.json: no detector block)');
    return _serial(() async {
      _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
      return _detector!.detectFrame(frame, rotation);
    });
  }

  Future<GradeResult> _enqueue(Future<_CropOut> Function() cropStep) => _serial(() => _grade(cropStep));

  /// Runs [job] after every earlier job has finished, even one that failed.
  Future<T> _serial<T>(Future<T> Function() job) {
    final next = _queue.then((_) => job());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<GradeResult> _grade(Future<_CropOut> Function() cropStep) async {
    final sw = Stopwatch()..start();
    final c = await cropStep();
    final fp = c.fp;
    final msCrop = sw.elapsedMilliseconds;
    double? p, gateScore;
    var msInfer = 0, msGate = 0;
    if (fp.box != null) {
      if (_gateIsolate != null) {
        sw.reset();
        gateScore = await _run1(_gateIsolate, fp.input);
        msGate = sw.elapsedMilliseconds;
      }
      // The grader runs even when the gate says no, so "Tetap nilai" can still show its verdict.
      sw.reset();
      p = await _run1(_isolate, fp.input);
      msInfer = sw.elapsedMilliseconds;
    }
    final decision = decide(p, meta.threshold,
        hasBerry: fp.box != null,
        quality: c.quality,
        isStrawberry: gateScore == null ? null : meta.gate!.accepts(gateScore),
        background: fp.background,
        config: config);
    return GradeResult(p, fp.box, fp.pixels, c.quality, decision, msCrop, msInfer,
        gateScore: gateScore,
        msGate: msGate,
        background: fp.background,
        imageWidth: c.width,
        imageHeight: c.height);
  }

  Future<void> close() async {
    await _isolate.close();
    _interpreter.close();
    await _gateIsolate?.close();
    _gateInterpreter?.close();
    await _detector?.close();
  }
}
