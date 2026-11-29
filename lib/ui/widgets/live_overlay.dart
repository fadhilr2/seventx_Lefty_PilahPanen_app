/// Live mode overlays (plans/phase3.md): the verdict chip above the preview and the crop box on it.
library;

import 'package:flutter/material.dart';

import '../../core/decision.dart';
import '../../core/model/grader.dart';
import '../../l10n/app_localizations.dart';

const _good = Color(0xFF2E7D32);
const _damaged = Color(0xFFC62828);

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
      Outcome.busyBackground => (Colors.orange.shade800, null, l.outcomeBusyBackground),
      Outcome.notStrawberry => (Colors.orange.shade800, null, l.outcomeNotStrawberry),
      Outcome.tooDark => (Colors.orange.shade800, null, l.outcomeTooDark),
      Outcome.blurry => (Colors.orange.shade800, null, l.outcomeBlurry),
      Outcome.unsure => (Colors.orange.shade800, null, l.outcomeUnsure),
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
      _ => Colors.orange.shade700,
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
