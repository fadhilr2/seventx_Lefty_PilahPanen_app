/// Session counts, the kg and Rp estimate, and which results count in the session. Pure Dart.
/// Prices are the farmer's own (plans/phase2.md): the app ships none.
library;

import 'decision.dart';

enum SessionKind { good, damaged, unsure }

class Tally {
  final int good, damaged, unsure;
  const Tally({this.good = 0, this.damaged = 0, this.unsure = 0});

  static const empty = Tally();

  int get total => good + damaged + unsure;
  bool get isEmpty => total == 0;

  Tally operator +(Tally o) => Tally(good: good + o.good, damaged: damaged + o.damaged, unsure: unsure + o.unsure);

  Tally plus(SessionKind k) =>
      this +
      switch (k) {
        SessionKind.good => const Tally(good: 1),
        SessionKind.damaged => const Tally(damaged: 1),
        SessionKind.unsure => const Tally(unsure: 1),
      };

  static Tally of(Iterable<SessionKind> kinds) => kinds.fold(empty, (t, k) => t.plus(k));

  @override
  bool operator ==(Object other) =>
      other is Tally && other.good == good && other.damaged == damaged && other.unsure == unsure;

  @override
  int get hashCode => Object.hash(good, damaged, unsure);

  @override
  String toString() => 'Tally(good $good, damaged $damaged, unsure $unsure)';
}

class RevenueEstimate {
  final double kgGood, kgDamaged;

  /// Good sold fresh, damaged sold for processing. Null when either price is unset.
  final double? rpSorted;

  /// Everything sold at the processing price (an unsorted lot fetches the low price).
  final double? rpUnsorted;
  final double? rpGain;

  /// [rpGain] per kg of graded berries; null with no prices or 0 kg.
  final double? rpGainPerKg;

  const RevenueEstimate(this.kgGood, this.kgDamaged, this.rpSorted, this.rpUnsorted, this.rpGain, this.rpGainPerKg);

  double get kgTotal => kgGood + kgDamaged;
  bool get hasPrices => rpSorted != null;
}

/// Unsure berries carry no kg or Rp: they aren't graded yet.
RevenueEstimate estimate(Tally t, {required double gramsPerBerry, int? priceFresh, int? priceProcess}) {
  final kgGood = t.good * gramsPerBerry / 1000, kgDamaged = t.damaged * gramsPerBerry / 1000;
  if (priceFresh == null || priceProcess == null) return RevenueEstimate(kgGood, kgDamaged, null, null, null, null);
  final sorted = kgGood * priceFresh + kgDamaged * priceProcess;
  final unsorted = (kgGood + kgDamaged) * priceProcess;
  final gain = sorted - unsorted;
  final kg = kgGood + kgDamaged;
  return RevenueEstimate(kgGood, kgDamaged, sorted, unsorted, gain, kg > 0 ? gain / kg : null);
}

/// What one result adds to the session, or null for nothing.
/// [verdictShown]: the user saw the verdict ("Tetap nilai" tapped); a plain verdict counts anyway.
/// - a verdict that was shown: good or damaged;
/// - unsure, too dark, blurry, busy background: "belum yakin";
/// - no berry, not a strawberry: nothing.
SessionKind? sessionKindFor(Decision d, {required bool verdictShown}) {
  final v = d.verdict;
  if ((d.isVerdict || verdictShown) && v != null) {
    return v == Outcome.damaged ? SessionKind.damaged : SessionKind.good;
  }
  return switch (d.outcome) {
    Outcome.unsure || Outcome.tooDark || Outcome.blurry || Outcome.busyBackground => SessionKind.unsure,
    _ => null,
  };
}
