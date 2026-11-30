/// Parses `export/metadata.json`, the contract between the model repo and this app.
/// Nothing about the model (threshold, crop settings, input shape) is hard-coded elsewhere.
library;

/// Crop settings: the `crop` block of metadata.json (see export/preprocess.py).
class CropParams {
  final int maskSize;
  final int diffMin;
  final int satMin;
  final double lineFrac;
  final double pctLo;
  final double pctHi;
  final double margin;
  final int minPixels;
  final int size;

  const CropParams({
    required this.maskSize,
    required this.diffMin,
    required this.satMin,
    required this.lineFrac,
    required this.pctLo,
    required this.pctHi,
    required this.margin,
    required this.minPixels,
    required this.size,
  });

  /// The values of the 2026-11-27 export. Only for tests of helpers: the app reads them from JSON.
  static const defaults = CropParams(
    maskSize: 256,
    diffMin: 60,
    satMin: 70,
    lineFrac: 0.8,
    pctLo: 1,
    pctHi: 99,
    margin: 0.15,
    minPixels: 50,
    size: 224,
  );

  factory CropParams.fromJson(Map<String, dynamic> j) {
    final pct = (j['percentiles'] as List).cast<num>();
    return CropParams(
      maskSize: (j['mask_size'] as num).toInt(),
      diffMin: (j['diff_min'] as num).toInt(),
      satMin: (j['sat_min'] as num).toInt(),
      lineFrac: (j['line_frac'] as num).toDouble(),
      pctLo: pct[0].toDouble(),
      pctHi: pct[1].toDouble(),
      margin: (j['margin'] as num).toDouble(),
      minPixels: (j['min_pixels'] as num).toInt(),
      size: (j['size'] as num).toInt(),
    );
  }
}

/// The "is it a strawberry?" gate: the `gate` block of metadata.json (notebook 04 in the model repo).
/// A stock ImageNet classifier on the same crop as the grader; output [1, 1] = the gate score.
class GateMetadata {
  final String file;
  final String architecture;
  final List<int> inputShape;
  final List<int> outputShape;
  final double threshold;
  final List<String> classNames;

  const GateMetadata({
    required this.file,
    required this.architecture,
    required this.inputShape,
    required this.outputShape,
    required this.threshold,
    required this.classNames,
  });

  /// Strawberry if score >= threshold (the rule in metadata.json).
  bool accepts(double score) => score >= threshold;

  factory GateMetadata.fromJson(Map<String, dynamic> j) {
    final input = j['input'] as Map<String, dynamic>;
    final range = (input['range'] as List).cast<num>();
    if (input['dtype'] != 'float32' || input['color'] != 'RGB' || range[0] != 0 || range[1] != 255) {
      throw FormatException('metadata.json gate: unexpected input contract: $input');
    }
    return GateMetadata(
      file: j['file'] as String,
      architecture: j['architecture'] as String,
      inputShape: (input['shape'] as List).cast<num>().map((e) => e.toInt()).toList(),
      outputShape: ((j['output'] as Map)['shape'] as List).cast<num>().map((e) => e.toInt()).toList(),
      threshold: ((j['threshold'] as Map)['value'] as num).toDouble(),
      classNames: (((j['score'] as Map?)?['class_names'] as List?) ?? const []).cast<String>(),
    );
  }
}

/// The multi-berry detector for tray mode: the `detector` block of metadata.json (notebook 06,
/// STEP 'export', in the model repo). YOLOv8n, one class. Unlike the grader, its input is RGB / 255.
class DetectorMetadata {
  final String file;
  final List<int> inputShape;

  /// 'NCHW' (channels first) or 'NHWC'.
  final String layout;
  final List<int> outputShape;

  /// Letterbox: the square input side and the pad colour.
  final int size;
  final int padValue;

  /// Output coordinates are normalised to the input (multiply by [size]) rather than in pixels.
  final bool coordsNormalised;

  /// Post-processing: keep a box if score > [conf]; NMS drops IoU > [nmsIou]; at most [maxDet] boxes.
  final double conf;
  final double nmsIou;
  final int maxDet;

  /// Per box: square crop with this margin on each side, graded as is (no berry crop, no gate).
  final double cropMargin;

  /// The photo is decoded at most this many pixels on its long side (as in single mode).
  final int appLongSide;

  const DetectorMetadata({
    required this.file,
    required this.inputShape,
    required this.layout,
    required this.outputShape,
    required this.size,
    required this.padValue,
    required this.coordsNormalised,
    required this.conf,
    required this.nmsIou,
    required this.maxDet,
    required this.cropMargin,
    required this.appLongSide,
  });

  /// Number of anchors in the output ([1, 5, N]).
  int get anchors => outputShape[2];

  factory DetectorMetadata.fromJson(Map<String, dynamic> j) {
    List<int> ints(Object? l) => (l as List).cast<num>().map((e) => e.toInt()).toList();
    final input = j['input'] as Map<String, dynamic>;
    final range = (input['range'] as List).cast<num>();
    if (input['dtype'] != 'float32' || input['color'] != 'RGB' || range[0] != 0 || range[1] != 1) {
      throw FormatException('metadata.json detector: unexpected input contract: $input');
    }
    final layout = input['layout'] as String? ?? 'NHWC';
    final inShape = ints(input['shape']);
    final lb = j['letterbox'] as Map<String, dynamic>;
    final size = (lb['size'] as num).toInt();
    final expectIn = layout == 'NCHW' ? [1, 3, size, size] : [1, size, size, 3];
    if (inShape.length != 4 || Iterable.generate(4).any((i) => inShape[i] != expectIn[i])) {
      throw FormatException('metadata.json detector: input shape $inShape does not match layout $layout, size $size');
    }
    final output = j['output'] as Map<String, dynamic>;
    final outShape = ints(output['shape']);
    if (outShape.length != 3 || outShape[0] != 1 || outShape[1] != 5) {
      throw FormatException('metadata.json detector: expected output [1, 5, N], got $outShape');
    }
    final post = j['postprocess'] as Map<String, dynamic>;
    final perBox = j['per_box'] as Map<String, dynamic>;
    return DetectorMetadata(
      file: j['file'] as String,
      inputShape: inShape,
      layout: layout,
      outputShape: outShape,
      size: size,
      padValue: (lb['pad_value'] as num).toInt(),
      coordsNormalised: (output['coords'] as String).startsWith('normalised'),
      conf: (post['conf'] as num).toDouble(),
      nmsIou: (post['nms_iou'] as num).toDouble(),
      maxDet: (post['max_det'] as num).toInt(),
      cropMargin: (perBox['crop_margin'] as num).toDouble(),
      appLongSide: (j['app_long_side'] as num).toInt(),
    );
  }
}

class ModelMetadata {
  final String name;
  final String version;
  final String architecture;
  final String variant;
  final String modelFile;
  final List<int> inputShape;
  final List<int> outputShape;
  final List<String> labels;
  final double threshold;
  final CropParams crop;
  final List<String> attribution;

  /// Null for exports without a gate (before notebook 04): then every crop goes straight to the grader.
  final GateMetadata? gate;

  /// Null for exports without a detector (before notebook 06 STEP 'export'): then tray mode is hidden.
  final DetectorMetadata? detector;

  const ModelMetadata({
    required this.name,
    required this.version,
    required this.architecture,
    required this.variant,
    required this.modelFile,
    required this.inputShape,
    required this.outputShape,
    required this.labels,
    required this.threshold,
    required this.crop,
    required this.attribution,
    this.gate,
    this.detector,
  });

  factory ModelMetadata.fromJson(Map<String, dynamic> j) {
    final model = j['model'] as Map<String, dynamic>;
    final input = j['input'] as Map<String, dynamic>;
    final output = j['output'] as Map<String, dynamic>;
    final range = (input['range'] as List).cast<num>();
    if (input['dtype'] != 'float32' || input['color'] != 'RGB' || range[0] != 0 || range[1] != 255) {
      throw FormatException('metadata.json: unexpected input contract: $input');
    }
    return ModelMetadata(
      name: j['name'] as String,
      version: j['version'] as String,
      architecture: model['architecture'] as String,
      variant: model['tflite_variant'] as String,
      modelFile: model['file'] as String,
      inputShape: (input['shape'] as List).cast<num>().map((e) => e.toInt()).toList(),
      outputShape: (output['shape'] as List).cast<num>().map((e) => e.toInt()).toList(),
      labels: (j['labels'] as List).cast<String>(),
      threshold: ((j['threshold'] as Map)['value'] as num).toDouble(),
      crop: CropParams.fromJson(j['crop'] as Map<String, dynamic>),
      attribution: (j['attribution'] as List?)?.cast<String>() ?? const [],
      gate: j['gate'] == null ? null : GateMetadata.fromJson(j['gate'] as Map<String, dynamic>),
      detector: j['detector'] == null ? null : DetectorMetadata.fromJson(j['detector'] as Map<String, dynamic>),
    );
  }

  /// Fails loudly if labels.txt and metadata.json disagree.
  void checkLabels(String labelsTxt) {
    final lines = labelsTxt.split(RegExp(r'\r?\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (lines.length != labels.length || Iterable.generate(lines.length).any((i) => lines[i] != labels[i])) {
      throw StateError('labels.txt $lines does not match metadata.json labels $labels');
    }
  }
}
