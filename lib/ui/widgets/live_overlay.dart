/// Live mode overlays (plans/phase3.md): the verdict chip above the preview and the crop box on it.
library;

import 'package:flutter/material.dart';

import '../../core/decision.dart';
import '../../core/model/grader.dart';
import '../../core/model/detector.dart';
import '../../core/tray/tray_grader.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

const _good = VerdictColors.good;
const _damaged = VerdictColors.damaged;

/// The stable live result: green Bagus / red Rusak with the confidence word, orange with the
/// outcome title, or "Arahkan ke satu buah" when there's no berry or nothing is stable yet.
class LiveChip extends StatelessWidget {
  final GradeResult? stable;
  const LiveChip({super.key, required this.stable});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final d = stable?.decision;
    final (Color colour, String? small, String title) = switch (d?.outcome) {
      null || Outcome.noBerry => (Colors.black54, null, l.liveAim),
      Outcome.good => (_good, d!.veryLikely ? l.confidenceVeryLikely : l.confidenceLikely, l.verdictGood),
      Outcome.damaged => (_damaged, d!.veryLikely ? l.confidenceVeryLikely : l.confidenceLikely, l.verdictDamaged),
      Outcome.busyBackground => (VerdictColors.unsure, null, l.outcomeBusyBackground),
      Outcome.notStrawberry => (VerdictColors.unsure, null, l.outcomeNotStrawberry),
      Outcome.tooDark => (VerdictColors.unsure, null, l.outcomeTooDark),
      Outcome.blurry => (VerdictColors.unsure, null, l.outcomeBlurry),
      Outcome.unsure => (VerdictColors.unsure, null, l.outcomeUnsure),
    };
    final verdict = d != null && d.isVerdict;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.symmetric(horizontal: verdict ? 24 : 16, vertical: 8),
      decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(24)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (small != null) Text(small, style: const TextStyle(color: Colors.white, fontSize: 14)),
          Text(title,
              style: TextStyle(
                  color: Colors.white, fontSize: verdict ? 28 : 18, fontWeight: verdict ? FontWeight.bold : null)),
        ],
      ),
    );
  }
}

/// Draws [result]'s crop box, scaled from the upright frame to the painted area (the preview).
class LiveBoxPainter extends CustomPainter {
  final GradeResult? result;
  LiveBoxPainter(this.result);

  @override
  void paint(Canvas canvas, Size size) {
    final r = result, box = r?.box;
    if (r == null || box == null || r.imageWidth == 0 || r.imageHeight == 0) return;
    final sx = size.width / r.imageWidth, sy = size.height / r.imageHeight;
    final colour = switch (r.decision.outcome) {
      Outcome.good => _good,
      Outcome.damaged => _damaged,
      _ => VerdictColors.unsure,
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTRB(box[0] * sx, box[1] * sy, box[2] * sx, box[3] * sy), const Radius.circular(8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = colour,
    );
  }

  @override
  bool shouldRepaint(LiveBoxPainter old) => old.result != result;
}

/// Tray mode's framing aid (plans/mode_switch.md): every box the detector found in the newest frame,
/// in one neutral colour (nothing is graded yet). Boxes are normalised to the upright frame, which
/// fills the preview, so they scale by the painted size (as [LiveBoxPainter]).
class TrayLiveBoxPainter extends CustomPainter {
  final DetectResult? result;
  TrayLiveBoxPainter(this.result);

  @override
  void paint(Canvas canvas, Size size) {
    final r = result;
    if (r == null) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white;
    for (final d in r.detections) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(d.x0 * size.width, d.y0 * size.height, d.x1 * size.width, d.y1 * size.height),
            const Radius.circular(6)),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(TrayLiveBoxPainter old) => old.result != result;
}

/// Bagus / Rusak / Belum yakin, for tray boxes.
Color trayVerdictColour(Outcome o) => switch (o) {
      Outcome.good => VerdictColors.good,
      Outcome.damaged => VerdictColors.damaged,
      _ => VerdictColors.unsure,
    };

/// Each graded berry's box (normalised x paint size) in its verdict colour, with its number in a circle.
class TrayBoxPainter extends CustomPainter {
  final List<TrayBerry> berries;

  /// The berry's number in a circle (the tray result); off on the live preview.
  final bool showNumbers;
  const TrayBoxPainter(this.berries, {this.showNumbers = true});

  static const _radius = 11.0;

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in berries) {
      final d = b.detection;
      final colour = trayVerdictColour(b.decision.outcome);
      final rect = Rect.fromLTRB(d.x0 * size.width, d.y0 * size.height, d.x1 * size.width, d.y1 * size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = colour,
      );
      if (!showNumbers) continue;
      final c = Offset(
        (rect.left + _radius).clamp(_radius, size.width - _radius),
        (rect.top + _radius).clamp(_radius, size.height - _radius),
      );
      canvas.drawCircle(c, _radius, Paint()..color = colour);
      final tp = TextPainter(
        text: TextSpan(
            text: '${b.number}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(TrayBoxPainter old) => old.berries != berries || old.showNumbers != showNumbers;
}

/// Nampan's live chip (plans/tray_live_grade.md): the breakdown when the frame was graded,
/// "{n} stroberi: foto untuk menilai" over the cap, "{n} stroberi terlihat" when live grading is
/// off, or "Arahkan ke nampan, dari dekat" before anything is found.
class TrayLiveChip extends StatelessWidget {
  final TrayFrameResult? frame;

  /// The live grading cap ([trayLiveMaxGraded]); 0 = never graded live.
  final int maxGraded;
  const TrayLiveChip({super.key, required this.frame, required this.maxGraded});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = frame?.detect.detections.length ?? 0;
    final tray = frame?.tray;
    final String text;
    if (n == 0) {
      text = l.trayLiveAim;
    } else if (tray != null) {
      final t = tray.tally;
      text = l.trayBreakdown(t.good, t.damaged, t.unsure);
    } else if (maxGraded > 0) {
      text = l.trayLiveTooMany(n);
    } else {
      text = l.trayLiveCount(n);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(color: n > 0 ? Brand.teal : Colors.black54, borderRadius: BorderRadius.circular(24)),
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: n > 0 ? 18 : 17, fontWeight: n > 0 ? FontWeight.bold : null)),
    );
  }
}
