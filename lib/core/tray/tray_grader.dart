/// Tray mode's pure logic (plans/phase4_steps3-4.md, step 3b): the decision per berry, the whole-photo
/// darkness check, the reading order and the tray's counts. No Flutter, no tflite: the models run in
/// [Grader.gradeTray].
library;

import 'dart:typed_data';

import '../../data/metadata.dart' show CropParams;
import '../decision.dart';
import '../live/yuv.dart';
import '../preprocess/berry_crop.dart';
import '../revenue.dart';
import 'yolo_decode.dart';

/// One berry in a tray photo.
class TrayBerry {
  /// The box, normalised to the photo, and the detector's score.
  final Detection detection;

  /// The graded crop, `trayCropRect(...)`, in photo pixels [x0, y0, x1, y1].
  final List<int> rect;

  /// P(damaged) from the grader.
  final double p;
  final Decision decision;

  /// The 224 x 224 RGB the grader saw (for the box sheet).
  final Uint8List pixels;

  /// 1-based, in reading order (set by [orderBerries]).
  int number = 0;

  TrayBerry(this.detection, this.rect, this.p, this.decision, this.pixels);

  double get cx => (detection.x0 + detection.x1) / 2;
  double get cy => (detection.y0 + detection.y1) / 2;
  double get area => (detection.x1 - detection.x0) * (detection.y1 - detection.y0);

  /// What this berry adds to the session (tray mode: always a kind, never null).
  SessionKind? get sessionKind => sessionKindFor(decision, verdictShown: false);
}

class TrayResult {
  final int photoWidth, photoHeight;

  /// In reading order, numbered 1..n.
  final List<TrayBerry> berries;

  /// Whole-photo mean luma below [DecisionConfig.minLuma]: shown as a warning, not per berry.
  final bool tooDark;
  final double meanLuma;
  final int msDetect, msCrop, msGrade;

  const TrayResult({
    required this.photoWidth,
    required this.photoHeight,
    required this.berries,
    required this.tooDark,
    this.meanLuma = 0,
    this.msDetect = 0,
    this.msCrop = 0,
    this.msGrade = 0,
  });

  int get count => berries.length;

  Tally get tally => Tally.of(berries.map((b) => b.sessionKind).whereType<SessionKind>());

  /// Damaged share over the berries with a verdict (Bagus or Rusak); null when none has one.
  double? get damagedShare {
    final t = tally;
    final n = t.good + t.damaged;
    return n == 0 ? null : t.damaged / n;
  }
}

/// The decision for one tray berry: the threshold and the unsure band only (no dark, blurry,
/// background or gate checks per box: notebook 06 measured the pipeline without them).
Decision decideTrayBox(double p, double threshold, DecisionConfig config) {
  final verdict = p >= threshold ? Outcome.damaged : Outcome.good;
  final veryLikely = verdict == Outcome.damaged ? p >= config.veryLikelyDamaged : p < config.veryLikelyGood;
  final outcome = (p >= config.unsureLow && p < config.unsureHigh) ? Outcome.unsure : verdict;
  return Decision(outcome, verdict, veryLikely);
}

/// Mean of 0.299 R + 0.587 G + 0.114 B over the photo, sampling every 4th pixel in x and y.
double photoMeanLuma(RgbImage img) {
  final w = img.width, h = img.height, px = img.px;
  var sum = 0.0;
  var n = 0;
  for (var y = 0; y < h; y += 4) {
    for (var x = 0; x < w; x += 4) {
      final i = (y * w + x) * 3;
      sum += 0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2];
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}

/// Reading order, so the numbers on screen run top-left to bottom-right: boxes whose centre y is
/// within half the median box height of a row's first box share that row; rows top to bottom,
/// each row left to right. Sets [TrayBerry.number] 1..n and returns the new list.
List<TrayBerry> orderBerries(List<TrayBerry> berries) {
  if (berries.isEmpty) return const [];
  final heights = [for (final b in berries) b.detection.y1 - b.detection.y0]..sort();
  final tol = heights[heights.length ~/ 2] / 2;
  final byY = [...berries]..sort((a, b) => a.cy.compareTo(b.cy));
  final rows = <List<TrayBerry>>[];
  for (final b in byY) {
    if (rows.isNotEmpty && (b.cy - rows.last.first.cy).abs() < tol) {
      rows.last.add(b);
    } else {
      rows.add([b]);
    }
  }
  final out = <TrayBerry>[];
  for (final row in rows) {
    row.sort((a, b) => a.cx.compareTo(b.cx));
    out.addAll(row);
  }
  for (var i = 0; i < out.length; i++) {
    out[i].number = i + 1;
  }
  return out;
}

/// Tray crops and the photo's luma: the part of tray grading that runs in Isolate.run.
class TrayCrops {
  final List<FitPadResult> crops;
  final double meanLuma;
  const TrayCrops(this.crops, this.meanLuma);
}

/// Each rect ([x0, y0, x1, y1] in photo pixels) cropped and fitted as is (no berry crop), plus the
/// photo's mean luma.
TrayCrops trayCrops(RgbImage photo, List<List<int>> rects, CropParams crop) => TrayCrops(
      [for (final r in rects) fitPadImage(cropRgb(photo, r), crop, crop: false)],
      photoMeanLuma(photo),
    );

/// The same for a live camera frame: converted to upright RGB in the same isolate, so the RGB never
/// crosses isolates (plans/tray_live_grade.md).
TrayCrops trayCropsFromFrame(LiveFrame frame, int rotation, List<List<int>> rects, CropParams crop) =>
    trayCrops(yuvToRgb(frame, rotation: rotation), rects, crop);

/// Foto mode (plans/foto_auto.md): a photo with at least this many detected berries gets the tray
/// result; fewer get the single-berry result (its own crop and checks), so a missed berry never
/// hurts a single photo.
const trayAutoMinBerries = 2;

bool routeToTray(int detectedBerries) => detectedBerries >= trayAutoMinBerries;
