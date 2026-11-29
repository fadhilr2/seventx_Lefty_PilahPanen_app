/// Live-mode smoothing (plans/phase3.md): a result is "stable" when at least 2 of the last 3
/// frames share its outcome. Votes on outcomes rather than averaging P, so every non-verdict
/// outcome (dark, blurry, busy background, not a strawberry) stays consistent with decide().
library;

import '../model/grader.dart';
import '../revenue.dart';

class LiveSmoother {
  static const window = 3;
  static const agree = 2;

  final _last = <GradeResult>[];

  /// The latest result whose outcome at least [agree] of the last [window] frames share, or null.
  GradeResult? get stable {
    for (final r in _last.reversed) {
      final n = _last.where((o) => o.decision.outcome == r.decision.outcome).length;
      if (n >= agree) return r;
    }
    return null;
  }

  /// The latest frame's result (stable or not).
  GradeResult? get latest => _last.isEmpty ? null : _last.last;

  void add(GradeResult r) {
    _last.add(r);
    if (_last.length > window) _last.removeAt(0);
  }

  /// After Ambil: the next Ambil needs [agree] new agreeing frames, so one berry isn't counted twice.
  void reset() => _last.clear();

  /// What Ambil adds, or null when it's disabled. Live mode has no "Tetap nilai".
  SessionKind? get ambilKind {
    final s = stable;
    return s == null ? null : sessionKindFor(s.decision, verdictShown: false);
  }
}
