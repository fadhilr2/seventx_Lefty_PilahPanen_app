// Live mode (plans/phase3.md): 2 of the last 3 frames must agree; what Ambil adds.
import 'dart:typed_data';

import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/live/smoother.dart';
import 'package:flutter_application_1/core/model/grader.dart';
import 'package:flutter_application_1/core/quality.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_test/flutter_test.dart';

GradeResult result(Outcome outcome, {Outcome? verdict}) {
  final v = verdict ?? (outcome == Outcome.good || outcome == Outcome.damaged ? outcome : null);
  return GradeResult(v == null ? null : 0.5, v == null ? null : [0, 0, 10, 10], Uint8List(0),
      const QualityReport(150, 500), Decision(outcome, v, false), 0, 0);
}

void main() {
  test('nothing is stable until 2 frames agree', () {
    final s = LiveSmoother();
    expect(s.stable, isNull);
    s.add(result(Outcome.good));
    expect(s.stable, isNull);
    expect(s.latest!.decision.outcome, Outcome.good);
    s.add(result(Outcome.good));
    expect(s.stable!.decision.outcome, Outcome.good);
  });

  test('2 of 3 is enough; the stable result is the latest agreeing one', () {
    final s = LiveSmoother();
    final first = result(Outcome.damaged), last = result(Outcome.damaged);
    s
      ..add(first)
      ..add(result(Outcome.good))
      ..add(last);
    expect(s.stable, same(last));
  });

  test('3 different outcomes are not stable', () {
    final s = LiveSmoother()
      ..add(result(Outcome.good))
      ..add(result(Outcome.damaged))
      ..add(result(Outcome.unsure));
    expect(s.stable, isNull);
    expect(s.ambilKind, isNull);
  });

  test('only the last 3 frames count', () {
    final s = LiveSmoother()
      ..add(result(Outcome.good))
      ..add(result(Outcome.good))
      ..add(result(Outcome.damaged))
      ..add(result(Outcome.unsure));
    // Window: good, damaged, unsure.
    expect(s.stable, isNull);
    s.add(result(Outcome.damaged));
    expect(s.stable!.decision.outcome, Outcome.damaged);
  });

  test('reset() clears it, so the next Ambil needs 2 new agreeing frames', () {
    final s = LiveSmoother()
      ..add(result(Outcome.good))
      ..add(result(Outcome.good));
    expect(s.ambilKind, SessionKind.good);
    s.reset();
    expect(s.stable, isNull);
    expect(s.ambilKind, isNull);
    s.add(result(Outcome.good));
    expect(s.ambilKind, isNull);
  });

  group('ambilKind for every outcome (no "Tetap nilai" in live mode)', () {
    final want = {
      Outcome.good: SessionKind.good,
      Outcome.damaged: SessionKind.damaged,
      Outcome.unsure: SessionKind.unsure,
      Outcome.tooDark: SessionKind.unsure,
      Outcome.blurry: SessionKind.unsure,
      Outcome.busyBackground: SessionKind.unsure,
      Outcome.noBerry: null,
      Outcome.notStrawberry: null,
    };
    for (final e in want.entries) {
      test('${e.key.name} -> ${e.value?.name}', () {
        // Non-verdict outcomes keep a verdict (as decide() does), which Ambil must ignore.
        final verdict = switch (e.key) {
          Outcome.good || Outcome.damaged => e.key,
          Outcome.noBerry => null,
          _ => Outcome.good,
        };
        final s = LiveSmoother()
          ..add(result(e.key, verdict: verdict))
          ..add(result(e.key, verdict: verdict));
        expect(s.ambilKind, e.value);
      });
    }
  });
}
