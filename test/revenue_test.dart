import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The demo batch (plans/phase2.md B4): 4 good, 5 damaged, 1 unsure; 15 g; Rp 40.000 / Rp 10.000.
  const demo = Tally(good: 4, damaged: 5, unsure: 1);

  test('demo numbers, worked out by hand', () {
    final e = estimate(demo, gramsPerBerry: 15, priceFresh: 40000, priceProcess: 10000);
    expect(e.kgGood, closeTo(0.060, 1e-12));
    expect(e.kgDamaged, closeTo(0.075, 1e-12));
    expect(e.rpSorted, closeTo(3150, 1e-6)); // 0.06 x 40.000 + 0.075 x 10.000
    expect(e.rpUnsorted, closeTo(1350, 1e-6)); // 0.135 x 10.000
    expect(e.rpGain, closeTo(1800, 1e-6));
    expect(e.rpGainPerKg, closeTo(13333.33, 0.01)); // 1.800 / 0.135
  });

  test('unsure berries carry no kg', () {
    final e = estimate(const Tally(unsure: 7), gramsPerBerry: 15, priceFresh: 40000, priceProcess: 10000);
    expect(e.kgTotal, 0);
    expect(e.rpSorted, 0);
    expect(e.rpGainPerKg, isNull); // 0 kg
  });

  test('no prices, or one missing: kg only, no Rp', () {
    for (final (f, p) in [(null, null), (40000, null), (null, 10000)]) {
      final e = estimate(demo, gramsPerBerry: 15, priceFresh: f, priceProcess: p);
      expect(e.kgGood, closeTo(0.06, 1e-12));
      expect(e.hasPrices, isFalse);
      expect(e.rpSorted, isNull);
      expect(e.rpUnsorted, isNull);
      expect(e.rpGain, isNull);
      expect(e.rpGainPerKg, isNull);
    }
  });

  test('zero berries gives zero', () {
    final e = estimate(Tally.empty, gramsPerBerry: 15, priceFresh: 40000, priceProcess: 10000);
    expect([e.kgTotal, e.rpSorted, e.rpUnsorted, e.rpGain], [0, 0, 0, 0]);
  });

  test('Tally arithmetic', () {
    expect(Tally.of([SessionKind.good, SessionKind.good, SessionKind.unsure]), const Tally(good: 2, unsure: 1));
    expect(const Tally(good: 1) + const Tally(damaged: 2), const Tally(good: 1, damaged: 2));
    expect(demo.total, 10);
  });

  group('what counts in the session', () {
    SessionKind? k(Outcome o, Outcome? verdict, {bool shown = false}) =>
        sessionKindFor(Decision(o, verdict, false), verdictShown: shown);

    test('verdicts count as good or damaged', () {
      expect(k(Outcome.good, Outcome.good), SessionKind.good);
      expect(k(Outcome.damaged, Outcome.damaged), SessionKind.damaged);
    });

    test('unsure, dark, blurry, busy background: "belum yakin"; after "Tetap nilai": the verdict', () {
      for (final o in [Outcome.unsure, Outcome.tooDark, Outcome.blurry, Outcome.busyBackground]) {
        expect(k(o, Outcome.damaged), SessionKind.unsure, reason: '$o');
        expect(k(o, Outcome.damaged, shown: true), SessionKind.damaged, reason: '$o shown');
        expect(k(o, Outcome.good, shown: true), SessionKind.good, reason: '$o shown');
      }
    });

    test('no berry and not a strawberry: nothing, unless "Tetap nilai" showed a verdict', () {
      expect(k(Outcome.noBerry, null), isNull);
      expect(k(Outcome.noBerry, null, shown: true), isNull); // no verdict to show
      expect(k(Outcome.notStrawberry, Outcome.good), isNull);
      expect(k(Outcome.notStrawberry, Outcome.good, shown: true), SessionKind.good);
    });
  });
}
