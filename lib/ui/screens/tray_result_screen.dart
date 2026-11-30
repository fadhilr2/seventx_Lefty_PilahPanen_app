/// Tray mode's result (plans/phase4_steps3-4.md, step 4b): the photo with a numbered box per berry,
/// the counts and "% rusak", a sheet per berry, and "Tambah ke sesi".
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/decision.dart';
import '../../core/decode.dart';
import '../../core/revenue.dart';
import '../../core/tray/tray_grader.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../theme.dart';
import '../widgets/live_overlay.dart' show TrayBoxPainter, trayVerdictColour;
import '../widgets/session_bar.dart';
import 'result_screen.dart' show CropPreview;

/// Decodes and grades one tray photo, then shows [TrayResultView]. With [precomputed] (Foto mode
/// already graded it as a tray), it shows that result without grading again.
class TrayResultScreen extends StatefulWidget {
  final Uint8List bytes;
  final TrayResult? precomputed;
  const TrayResultScreen({super.key, required this.bytes, this.precomputed});

  @override
  State<TrayResultScreen> createState() => _TrayResultScreenState();
}

class _TrayResultScreenState extends State<TrayResultScreen> {
  TrayResult? _result;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _result = widget.precomputed;
    if (_result == null) _run();
  }

  Future<void> _run() async {
    try {
      final grader = context.read<AppServices>().grader;
      final image = await decodeWithUi(widget.bytes, maxSide: grader.meta.detector!.appLongSide);
      final r = await grader.gradeTray(image);
      if (!kReleaseMode) {
        debugPrint('TRAY ${r.photoWidth}x${r.photoHeight} n ${r.count} ${r.tally} share ${r.damagedShare} '
            'luma ${r.meanLuma.toStringAsFixed(1)} ms detect ${r.msDetect} crop ${r.msCrop} grade ${r.msGrade}');
      }
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l.trayTitle)),
      body: SafeArea(
        child: _error != null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(l.resultError('$_error'))))
            : r == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [const CircularProgressIndicator(), const SizedBox(height: 16), Text(l.trayGrading)],
                    ),
                  )
                : TrayResultView(bytes: widget.bytes, result: r, onRetake: () => Navigator.of(context).pop()),
      ),
    );
  }
}

/// Draws a given tray result. "Tambah ke sesi" adds every berry once.
class TrayResultView extends StatefulWidget {
  final Uint8List bytes;
  final TrayResult result;
  final VoidCallback onRetake;
  const TrayResultView({super.key, required this.bytes, required this.result, required this.onRetake});

  @override
  State<TrayResultView> createState() => _TrayResultViewState();
}

class _TrayResultViewState extends State<TrayResultView> {
  bool _added = false;

  Future<void> _add() async {
    setState(() => _added = true);
    await context.read<Session>().addAll(widget.result.berries.map((b) => b.sessionKind).whereType<SessionKind>());
  }

  /// The smallest box holding the tap (boxes can overlap), or null.
  TrayBerry? _hit(Offset pos, Size size) {
    final x = pos.dx / size.width, y = pos.dy / size.height;
    TrayBerry? best;
    for (final b in widget.result.berries) {
      final d = b.detection;
      if (x >= d.x0 && x <= d.x1 && y >= d.y0 && y <= d.y1 && (best == null || b.area < best.area)) best = b;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final r = widget.result;
    final text = Theme.of(context).textTheme;
    final retake = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: widget.onRetake,
      icon: const Icon(Icons.photo_camera_outlined),
      label: Text(l.trayRetake),
    );
    if (r.berries.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (r.tooDark) ...[_DarkBanner(text: l.trayTooDark), const SizedBox(height: 12)],
          Container(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            decoration: BoxDecoration(color: VerdictColors.unsureContainer, borderRadius: BorderRadius.circular(24)),
            child: Column(
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: const BoxDecoration(color: VerdictColors.unsure, shape: BoxShape.circle),
                  child: const Icon(Icons.search_off, color: Colors.white, size: 52),
                ),
                const SizedBox(height: 12),
                Text(l.trayNoBerry, style: text.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(l.trayNoBerryHint,
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w500), textAlign: TextAlign.center),
              ],
            ),
          ),
          const SizedBox(height: 20),
          retake,
        ],
      );
    }
    final t = r.tally;
    final share = r.damagedShare;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const Center(child: SessionBar()),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: r.photoWidth / r.photoHeight,
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                onTapUp: (d) {
                  final b = _hit(d.localPosition, box.biggest);
                  if (b != null) showTrayBerrySheet(context, b);
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(widget.bytes, fit: BoxFit.fill, gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black12)),
                    CustomPaint(painter: TrayBoxPainter(r.berries)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (r.tooDark) ...[_DarkBanner(text: l.trayTooDark), const SizedBox(height: 12)],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.trayCount(r.count), style: text.headlineMedium),
                const SizedBox(height: 4),
                Text(l.trayBreakdown(t.good, t.damaged, t.unsure), style: text.titleMedium),
                if (share != null) ...[
                  const SizedBox(height: 4),
                  Text(l.trayDamagedShare((share * 100).round()),
                      style: text.titleLarge?.copyWith(color: VerdictColors.damaged)),
                ],
                const SizedBox(height: 8),
                Text(l.trayCautious, style: text.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _added ? null : _add,
          icon: Icon(_added ? Icons.check : Icons.add_task),
          label: Text(_added ? l.batchAdded : l.batchAdd),
        ),
        const SizedBox(height: 12),
        retake,
      ],
    );
  }
}

class _DarkBanner extends StatelessWidget {
  final String text;
  const _DarkBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: Brand.amber.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.dark_mode_outlined, color: Brand.amberText),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Brand.amberText, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// One berry: its number, the crop the grader saw, the verdict and P.
Future<void> showTrayBerrySheet(BuildContext context, TrayBerry b) {
  final l = AppLocalizations.of(context);
  final d = b.decision;
  final colour = trayVerdictColour(d.outcome);
  final word = switch (d.outcome) {
    Outcome.good => l.verdictGood,
    Outcome.damaged => l.verdictDamaged,
    _ => l.outcomeUnsure,
  };
  return showModalBottomSheet<void>(
    context: context,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.trayBerry(b.number), style: text.titleLarge),
              const SizedBox(height: 12),
              CropPreview(pixels: b.pixels, size: 224),
              const SizedBox(height: 12),
              if (d.isVerdict)
                Text(d.veryLikely ? l.confidenceVeryLikely : l.confidenceLikely,
                    style: text.titleMedium?.copyWith(color: colour)),
              Text(word, style: text.headlineMedium?.copyWith(color: colour)),
              const SizedBox(height: 4),
              Text('P ${b.p.toStringAsFixed(2)}', style: text.bodySmall),
            ],
          ),
        ),
      );
    },
  );
}
