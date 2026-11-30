/// The multi-berry detector for tray mode (metadata.json → `detector`): YOLOv8n, one class.
/// The interpreter runs in tflite_flutter's IsolateInterpreter. [Grader.detect] calls it through the
/// grader's queue, because IsolateInterpreter.run silently does nothing while busy.
library;

import 'dart:isolate';
import 'dart:typed_data';

import 'package:tflite_flutter/tflite_flutter.dart';

import '../../data/metadata.dart';
import '../live/yuv.dart';
import '../preprocess/pillow_ops.dart';
import '../tray/letterbox.dart';
import '../tray/yolo_decode.dart';

class DetectResult {
  /// Berries, best score first, boxes normalised to the photo.
  final List<Detection> detections;

  /// Size of the photo the boxes refer to.
  final int photoWidth, photoHeight;

  final int msLetterbox, msInfer, msDecode;

  const DetectResult(this.detections, this.photoWidth, this.photoHeight, this.msLetterbox, this.msInfer, this.msDecode);
}

class Detector {
  final DetectorMetadata meta;
  final Interpreter _interpreter;
  final IsolateInterpreter _isolate;

  Detector._(this.meta, this._interpreter, this._isolate);

  /// Opens `export/<file>` and checks its tensors against metadata.json.
  static Future<Detector> open(DetectorMetadata m, {required String exportDir, int threads = 4}) async {
    final it = await Interpreter.fromAsset('$exportDir/${m.file}', options: InterpreterOptions()..threads = threads);
    final input = it.getInputTensor(0), output = it.getOutputTensor(0);
    bool same(List<int> a, List<int> b) => a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);
    if (!same(input.shape, m.inputShape) || input.type != TensorType.float32) {
      throw StateError('${m.file} input ${input.shape} ${input.type}, metadata says ${m.inputShape} float32');
    }
    if (!same(output.shape, m.outputShape) || output.type != TensorType.float32) {
      throw StateError('${m.file} output ${output.shape} ${output.type}, metadata says ${m.outputShape} float32');
    }
    return Detector._(m, it, await IsolateInterpreter.create(address: it.address));
  }

  /// The whole detection for one upright photo (already at most appLongSide px). Not queued: call it
  /// through [Grader.detect].
  Future<DetectResult> detect(RgbImage photo) async {
    final sw = Stopwatch()..start();
    // Static helper, so the closure can't capture `this` (the interpreter's ports).
    final input = await _prepare(photo, meta);
    return _infer(input, photo.width, photo.height, sw.elapsedMilliseconds);
  }

  /// The same for one live camera frame (tray mode's framing aid): YUV -> upright RGB -> letterbox
  /// in one Isolate.run, then the same inference and decode. Boxes refer to the upright frame.
  /// Not queued: call it through [Grader.detectFrame].
  Future<DetectResult> detectFrame(LiveFrame frame, int rotation) async {
    final sw = Stopwatch()..start();
    final fi = await _prepareFrame(frame, rotation, meta);
    return _infer(fi.input, fi.width, fi.height, sw.elapsedMilliseconds);
  }

  Future<DetectResult> _infer(Float32List input, int width, int height, int msLetterbox) async {
    final sw = Stopwatch()..start();
    final out = Uint8List(meta.outputShape.reduce((a, b) => a * b) * 4);
    await _isolate.run(input.buffer.asUint8List(), out);
    final msInfer = sw.elapsedMilliseconds;
    sw.reset();
    final detections = decodeYolo(Float32List.view(out.buffer), meta, width, height);
    return DetectResult(detections, width, height, msLetterbox, msInfer, sw.elapsedMilliseconds);
  }

  static Future<Float32List> _prepare(RgbImage photo, DetectorMetadata m) =>
      Isolate.run(() => detectorInput(letterboxRgb(photo, m.size, m.padValue), m.size, m.layout));

  static Future<FrameInput> _prepareFrame(LiveFrame frame, int rotation, DetectorMetadata m) =>
      Isolate.run(() => detectorFrameInput(frame, rotation, m.size, m.padValue, m.layout));

  Future<void> close() async {
    await _isolate.close();
    _interpreter.close();
  }
}
