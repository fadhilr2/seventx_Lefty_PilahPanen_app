import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/preprocess/berry_crop.dart' show Background;
import 'package:flutter_application_1/core/quality.dart';
import 'package:flutter_test/flutter_test.dart';

const t = 0.2611; // metadata.json threshold
const ok = QualityReport(150, 500);

Decision d(double? p, {bool berry = true, QualityReport q = ok}) => decide(p, t, hasBerry: berry, quality: q);

void main() {
  test('clear good and damaged', () {
    expect(d(0.0).outcome, Outcome.good);
    expect(d(0.99).outcome, Outcome.damaged);
  });

  test('threshold edge: P == threshold is damaged (verdict)', () {
    expect(d(t).verdict, Outcome.damaged);
    expect(d(t - 1e-6).verdict, Outcome.good);
  });

  test('unsure band is [0.15, 0.40)', () {
    expect(d(0.1499).outcome, Outcome.good);
    expect(d(0.15).outcome, Outcome.unsure);
    expect(d(0.3999).outcome, Outcome.unsure);
    expect(d(0.40).outcome, Outcome.damaged);
    // Unsure still knows the verdict, for "Tetap nilai".
    expect(d(0.2).verdict, Outcome.good);
    expect(d(0.3).verdict, Outcome.damaged);
    expect(d(0.3).canGradeAnyway, isTrue);
  });

  test('confidence words', () {
    expect(d(0.01).veryLikely, isTrue);
    expect(d(0.03).veryLikely, isFalse);
    expect(d(0.10).veryLikely, isFalse);
    expect(d(0.89).veryLikely, isFalse);
    expect(d(0.90).veryLikely, isTrue);
  });

  test('no berry beats everything, and has no verdict', () {
    final r = d(null, berry: false, q: const QualityReport(10, 1));
    expect(r.outcome, Outcome.noBerry);
    expect(r.verdict, isNull);
    expect(r.canGradeAnyway, isFalse);
  });

  test('dark beats blurry beats unsure beats verdict', () {
    expect(d(0.99, q: const QualityReport(20, 1)).outcome, Outcome.tooDark);
    expect(d(0.99, q: const QualityReport(150, 1)).outcome, Outcome.blurry);
    expect(d(0.2, q: const QualityReport(150, 1)).outcome, Outcome.blurry);
    expect(d(0.99, q: const QualityReport(20, 1)).verdict, Outcome.damaged);
  });

  group('gate', () {
    Decision g(double p, bool? isStrawberry, {QualityReport q = ok}) =>
        decide(p, t, hasBerry: true, quality: q, isStrawberry: isStrawberry);

    test('no gate (null) changes nothing', () {
      expect(g(0.99, null).outcome, Outcome.damaged);
      expect(g(0.0, null).outcome, Outcome.good);
    });

    test('gate yes: the usual verdict', () {
      expect(g(0.99, true).outcome, Outcome.damaged);
      expect(g(0.2, true).outcome, Outcome.unsure);
    });

    test('gate no: "not a strawberry", but the verdict is kept for "Tetap nilai"', () {
      final r = g(0.99, false);
      expect(r.outcome, Outcome.notStrawberry);
      expect(r.verdict, Outcome.damaged);
      expect(r.isVerdict, isFalse);
      expect(r.canGradeAnyway, isTrue);
    });

    test('order: no berry > not a strawberry > dark > blurry', () {
      expect(decide(null, t, hasBerry: false, quality: ok, isStrawberry: false).outcome, Outcome.noBerry);
      expect(g(0.99, false, q: const QualityReport(20, 1)).outcome, Outcome.notStrawberry);
      expect(g(0.99, false, q: const QualityReport(150, 1)).outcome, Outcome.notStrawberry);
    });
  });

  group('background', () {
    const plain = Background(0.9, 220);
    const busy = Background(0.1, 220);
    const dark = Background(0.9, 60);
    Decision b(double? p, Background? bg, {bool berry = true, bool? gate, QualityReport q = ok}) =>
        decide(p, t, hasBerry: berry, quality: q, isStrawberry: gate, background: bg);

    test('null skips the check; a plain, light border changes nothing', () {
      expect(b(0.99, null).outcome, Outcome.damaged);
      expect(b(0.99, plain).outcome, Outcome.damaged);
      expect(b(0.0, plain).outcome, Outcome.good);
    });

    test('a busy or a dark border is refused, and keeps the verdict', () {
      for (final bg in [busy, dark]) {
        final r = b(0.0, bg);
        expect(r.outcome, Outcome.busyBackground);
        expect(r.verdict, Outcome.good);
        expect(r.canGradeAnyway, isTrue);
      }
    });

    test('edges: plain exactly 0.30 and luma exactly 100 pass', () {
      expect(b(0.0, const Background(0.30, 100)).outcome, Outcome.good);
      expect(b(0.0, const Background(0.2999, 100)).outcome, Outcome.busyBackground);
      expect(b(0.0, const Background(0.30, 99.99)).outcome, Outcome.busyBackground);
    });

    test('order: no berry > busy background > not a strawberry > dark > blurry > unsure', () {
      expect(b(null, busy, berry: false).outcome, Outcome.noBerry);
      expect(b(0.99, busy, gate: false).outcome, Outcome.busyBackground);
      expect(b(0.99, busy, q: const QualityReport(20, 1)).outcome, Outcome.busyBackground);
      expect(b(0.99, busy, q: const QualityReport(150, 1)).outcome, Outcome.busyBackground);
      expect(b(0.2, busy).outcome, Outcome.busyBackground);
      expect(b(0.99, plain, gate: false).outcome, Outcome.notStrawberry);
    });
  });
}
