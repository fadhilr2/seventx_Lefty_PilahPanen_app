/// From model output + checks to what the user is told. Pure Dart.
///
/// The threshold comes from metadata.json (the model's contract). Everything in [DecisionConfig]
/// is an app-side setting, tuned on demo photos, not part of the model.
library;

import 'preprocess/berry_crop.dart' show Background;
import 'quality.dart';

class DecisionConfig {
  /// P in [unsureLow, unsureHigh) is "unsure": too close to the threshold (0.261) to call.
  final double unsureLow;
  final double unsureHigh;

  /// "Sangat mungkin" when P < veryLikelyGood (good) or P >= veryLikelyDamaged (damaged).
  final double veryLikelyGood;
  final double veryLikelyDamaged;

  /// Below this mean luma the photo is too dark.
  final double minLuma;

  /// Below this Laplacian variance the photo is too blurry.
  final double minSharpness;

  /// The photo's border must be at least this plain (share of border pixels near the median colour)
  /// and this bright (luma of the median), or the background isn't plain and light enough.
  /// plans/background_check.md: at 0.30 / 100 the only dataset photos refused are crates and piles
  /// (multi_berry = 1); single-berry test vectors have plain >= 0.74, luma >= 207. Tune on the phone.
  final double minBorderPlainness;
  final double minBorderLuma;

  const DecisionConfig({
    this.unsureLow = 0.15,
    this.unsureHigh = 0.40,
    this.veryLikelyGood = 0.03,
    this.veryLikelyDamaged = 0.90,
    // Test vectors (2026-11-28): luma 97-180, sharpness 346-4686. Start well below; tune on the phone.
    this.minLuma = 50,
    this.minSharpness = 40,
    this.minBorderPlainness = 0.30,
    this.minBorderLuma = 100,
  });

  static const standard = DecisionConfig();
}

enum Outcome { good, damaged, unsure, noBerry, busyBackground, notStrawberry, tooDark, blurry }

class Decision {
  /// What to show first.
  final Outcome outcome;

  /// The model's call at the threshold (good or damaged), or null when there is no berry.
  /// Shown for unsure, dark or blurry photos only when the user taps "Tetap nilai".
  final Outcome? verdict;

  /// "Sangat mungkin" (true) vs "mungkin" (false), for [verdict].
  final bool veryLikely;

  const Decision(this.outcome, this.verdict, this.veryLikely);

  bool get isVerdict => outcome == Outcome.good || outcome == Outcome.damaged;

  /// Uncertain outcomes where "Tetap nilai" may show the verdict anyway.
  bool get canGradeAnyway => !isVerdict && verdict != null;

  @override
  String toString() => '${outcome.name}${verdict != null && !isVerdict ? ' (verdict ${verdict!.name})' : ''}'
      '${verdict != null ? (veryLikely ? ' very likely' : ' likely') : ''}';
}

/// [p] is null when no berry was found (inference is skipped then).
/// [isStrawberry] is the gate's answer (metadata.json `gate`), or null when the export has no gate.
/// [background] is the border check, or null to skip it.
/// Order: no berry > busy background > not a strawberry > too dark > blurry > unsure > verdict.
/// A busy background comes before the gate: the crop is wrong then, so the gate's answer on it
/// means little. It keeps the verdict too, for "Tetap nilai" (e.g. a crate photo).
/// A gate "no" still keeps the grader's verdict, for "Tetap nilai": the gate turns away a few real
/// (mostly rotten) berries, and those get "not a strawberry", never "good".
Decision decide(
  double? p,
  double threshold, {
  required bool hasBerry,
  required QualityReport quality,
  bool? isStrawberry,
  Background? background,
  DecisionConfig config = DecisionConfig.standard,
}) {
  if (!hasBerry || p == null) return const Decision(Outcome.noBerry, null, false);
  final verdict = p >= threshold ? Outcome.damaged : Outcome.good;
  final veryLikely = verdict == Outcome.damaged ? p >= config.veryLikelyDamaged : p < config.veryLikelyGood;
  final Outcome outcome;
  if (background != null &&
      (background.plainness < config.minBorderPlainness || background.luma < config.minBorderLuma)) {
    outcome = Outcome.busyBackground;
  } else if (isStrawberry == false) {
    outcome = Outcome.notStrawberry;
  } else if (quality.meanLuma < config.minLuma) {
    outcome = Outcome.tooDark;
  } else if (quality.sharpness < config.minSharpness) {
    outcome = Outcome.blurry;
  } else if (p >= config.unsureLow && p < config.unsureHigh) {
    outcome = Outcome.unsure;
  } else {
    outcome = verdict;
  }
  return Decision(outcome, verdict, veryLikely);
}
