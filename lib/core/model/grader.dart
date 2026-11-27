/// Loads the model and metadata once, and grades one upright photo: crop (in an isolate),
/// then inference (in tflite_flutter's IsolateInterpreter).
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../data/metadata.dart';
import '../preprocess/berry_crop.dart';

const _exportDir = 'export';

class GradeResult {
  /// P(damaged), the model output.
  final double p;

  /// Crop box in the graded image, or null if no berry was found.
  final List<int>? box;

  /// The 224x224 RGB the model saw (for the crop preview).
  final Uint8List pixels;
  final int msCrop;
  final int msInfer;

  const GradeResult(this.p, this.box, this.pixels, this.msCrop, this.msInfer);
}

class Grader {
  final ModelMetadata meta;
  final Interpreter _interpreter;
  final IsolateInterpreter _isolate;
  Future<void> _queue = Future.value();

  Grader._(this.meta, this._interpreter, this._isolate);

  static Future<Grader> load({int threads = 4}) async {
    final meta = ModelMetadata.fromJson(
      jsonDecode(await rootBundle.loadString('$_exportDir/metadata.json')) as Map<String, dynamic>,
    );
    meta.checkLabels(await rootBundle.loadString('$_exportDir/labels.txt'));
    final interpreter = await Interpreter.fromAsset(
      '$_exportDir/${meta.modelFile}',
      options: InterpreterOptions()..threads = threads,
    );
    final input = interpreter.getInputTensor(0), output = interpreter.getOutputTensor(0);
    if (!_sameShape(input.shape, meta.inputShape) || input.type != TensorType.float32) {
      throw StateError('Model input ${input.shape} ${input.type}, metadata says ${meta.inputShape} float32');
    }
    if (!_sameShape(output.shape, meta.outputShape) || output.type != TensorType.float32) {
      throw StateError('Model output ${output.shape} ${output.type}, metadata says ${meta.outputShape} float32');
    }
    final isolate = await IsolateInterpreter.create(address: interpreter.address);
    return Grader._(meta, interpreter, isolate);
  }

  static bool _sameShape(List<int> a, List<int> b) =>
      a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);

  /// Grades one upright RGB photo. Calls are run one at a time: IsolateInterpreter.run
  /// silently does nothing if it is called while busy.
  Future<GradeResult> grade(RgbImage image) {
    final next = _queue.then((_) => _grade(image));
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<GradeResult> _grade(RgbImage image) async {
    final crop = meta.crop;
    final sw = Stopwatch()..start();
    final fp = await Isolate.run(() => fitPadImage(image, crop));
    final msCrop = sw.elapsedMilliseconds;
    sw.reset();
    final out = Uint8List(4);
    await _isolate.run(fp.input.buffer.asUint8List(), out);
    final msInfer = sw.elapsedMilliseconds;
    final p = ByteData.sublistView(out).getFloat32(0, Endian.host);
    return GradeResult(p, fp.box, fp.pixels, msCrop, msInfer);
  }

  Future<void> close() async {
    await _isolate.close();
    _interpreter.close();
  }
}
