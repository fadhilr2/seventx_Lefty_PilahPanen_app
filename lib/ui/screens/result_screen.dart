import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/decision.dart';
import '../../core/decode.dart';
import '../../core/model/grader.dart';
import '../../core/revenue.dart';
import '../../data/correction_log.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../flows.dart';

/// The decode mode the app ships with (Phase 0: mode C, dart:ui, longer side <= 1600 px).
const shippedMaxSide = 1600;
const shippedDecodeMode = 'C (dart:ui, max 1600 px)';

/// Decodes and grades one photo, then shows [ResultView]. "Berikutnya" adds it to the session.
///
/// [ResultScreen.precomputed] shows a result the batch screen already graded: nothing is graded
/// again and nothing is added to the session (the batch adds them all at once); "Tetap nilai" is
/// reported through [onVerdictShown].
class ResultScreen extends StatefulWidget {
  /// The original photo bytes, for "Salah?" (read on demand in batch mode).
  final Future<Uint8List> Function() loadBytes;
  final PhotoSource source;
  final GradeResult? precomputed;
  final int width, height;
  final bool initialVerdictShown;
  final ValueChanged<bool>? onVerdictShown;

  ResultScreen({super.key, required Uint8List bytes, required this.source})
      : loadBytes = (() async => bytes),
        precomputed = null,
        width = 0,
        height = 0,
        initialVerdictShown = false,
        onVerdictShown = null;

  const ResultScreen.precomputed({
    super.key,
    required GradeResult result,
    required this.width,
    required this.height,
    required this.loadBytes,
    required this.source,
    this.initialVerdictShown = false,
    this.onVerdictShown,
  }) : precomputed = result;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  GradeResult? _result;
  int _w = 0, _h = 0;
  Object? _error;

  bool get _batchMode => widget.precomputed != null;

  @override
  void initState() {
    super.initState();
    if (_batchMode) {
      _result = widget.precomputed;
      _w = widget.width;
      _h = widget.height;
    } else {
      _run();
    }
  }

  /// "Berikutnya": add the result to the session (single photos only), then go back.
  Future<void> _next(bool verdictShown) async {
    final r = _result;
    if (!_batchMode && r != null) {
      final kind = sessionKindFor(r.decision, verdictShown: verdictShown);
      if (kind != null) {
        await context.read<Session>().add(kind);
        if (mounted) {
          final l = AppLocalizations.of(context);
          final what = switch (kind) {
            SessionKind.good => l.verdictGood,
            SessionKind.damaged => l.verdictDamaged,
            SessionKind.unsure => l.outcomeUnsure,
          };
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(l.sessionAdded(what)), duration: const Duration(seconds: 2)));
        }
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _run() async {
    try {
      final grader = context.read<AppServices>().grader;
      final image = await decodeWithUi(await widget.loadBytes(), maxSide: shippedMaxSide);
      final r = await grader.grade(image);
      if (mounted) {
        setState(() {
          _result = r;
          _w = image.width;
          _h = image.height;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _wrong() async {
    final r = _result;
    if (r == null) return;
    final label = await showCorrectionSheet(context);
    if (label == null || !mounted) return;
    final services = context.read<AppServices>();
    final bytes = await widget.loadBytes();
    await services.corrections.add(
      bytes,
      CorrectionEntry(
        time: DateTime.now(),
        source: widget.source.name,
        decodeMode: shippedDecodeMode,
        width: _w,
        height: _h,
        box: r.box,
        p: r.p,
        threshold: services.grader.meta.threshold,
        appOutcome: r.decision.outcome.name,
        appVerdict: r.decision.verdict?.name,
        userLabel: label,
        modelVersion: services.grader.meta.version,
        quality: {
          'mean_luma': r.quality.meanLuma,
          'sharpness': r.quality.sharpness,
          if (r.background != null) 'border_plainness': r.background!.plainness,
          if (r.background != null) 'border_luma': r.background!.luma,
        },
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).correctionSaved)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l.resultTitle)),
      body: SafeArea(
        child: _error != null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(l.resultError('$_error'))))
            : r == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [const CircularProgressIndicator(), const SizedBox(height: 16), Text(l.resultGrading)],
                    ),
                  )
                : ResultView(
                    decision: r.decision,
                    pixels: r.pixels,
                    initialVerdictShown: widget.initialVerdictShown,
                    onVerdictShown: widget.onVerdictShown,
                    onNext: _next,
                    onRetake: () => Navigator.of(context).pop(),
                    onWrong: _wrong,
                  ),
      ),
    );
  }
}

/// Bottom sheet for "Salah?": returns 'good', 'damaged', 'not_strawberry', or null if dismissed.
Future<String?> showCorrectionSheet(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l.correctionTitle, style: Theme.of(context).textTheme.titleLarge),
          ),
          ListTile(
            leading: const Icon(Icons.check_circle, color: _good),
            title: Text(l.verdictGood),
            onTap: () => Navigator.pop(context, 'good'),
          ),
          ListTile(
            leading: const Icon(Icons.warning_rounded, color: _damaged),
            title: Text(l.verdictDamaged),
            onTap: () => Navigator.pop(context, 'damaged'),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: Text(l.correctionNotStrawberry),
            onTap: () => Navigator.pop(context, 'not_strawberry'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

const _good = Color(0xFF2E7D32);
const _damaged = Color(0xFFC62828);

/// Shows one decision: the verdict (or why there is none), the crop preview and the buttons.
class ResultView extends StatefulWidget {
  final Decision decision;
  final Uint8List pixels;

  /// "Berikutnya", with whether the verdict was shown (a verdict, or "Tetap nilai" tapped).
  final ValueChanged<bool> onNext;
  final VoidCallback onRetake;
  final VoidCallback onWrong;

  /// "Tetap nilai" already tapped (batch: reopening a tile).
  final bool initialVerdictShown;

  /// Called when "Tetap nilai" is tapped.
  final ValueChanged<bool>? onVerdictShown;

  const ResultView({
    super.key,
    required this.decision,
    required this.pixels,
    required this.onNext,
    required this.onRetake,
    required this.onWrong,
    this.initialVerdictShown = false,
    this.onVerdictShown,
  });

  @override
  State<ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<ResultView> {
  late bool _gradeAnyway = widget.initialVerdictShown;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final d = widget.decision;
    final showVerdict = d.isVerdict || (_gradeAnyway && d.verdict != null);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (showVerdict) _Verdict(d) else _Uncertain(d.outcome),
        if (!showVerdict && d.canGradeAnyway) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () {
                setState(() => _gradeAnyway = true);
                widget.onVerdictShown?.call(true);
              },
              child: Text(l.gradeAnyway),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text(l.cropPreview, style: Theme.of(context).textTheme.labelLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Center(child: CropPreview(pixels: widget.pixels, size: 224)),
        const SizedBox(height: 32),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: const TextStyle(fontSize: 18)),
          onPressed: () => widget.onNext(showVerdict),
          child: Text(l.buttonNext),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: widget.onRetake,
                child: Text(l.buttonRetake),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: widget.onWrong,
                child: Text(l.buttonWrong),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Verdict extends StatelessWidget {
  final Decision d;
  const _Verdict(this.d);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final good = d.verdict == Outcome.good;
    final colour = good ? _good : _damaged;
    return Column(
      children: [
        Icon(good ? Icons.check_circle : Icons.warning_rounded, color: colour, size: 96),
        Text(d.veryLikely ? l.confidenceVeryLikely : l.confidenceLikely,
            style: Theme.of(context).textTheme.titleMedium),
        Text(good ? l.verdictGood : l.verdictDamaged,
            style: Theme.of(context).textTheme.displayMedium?.copyWith(color: colour, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(good ? l.adviceGood : l.adviceDamaged,
            style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
      ],
    );
  }
}

class _Uncertain extends StatelessWidget {
  final Outcome outcome;
  const _Uncertain(this.outcome);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final (icon, title, hint) = switch (outcome) {
      Outcome.noBerry => (Icons.search_off, l.outcomeNoBerry, l.outcomeNoBerryHint),
      Outcome.busyBackground => (Icons.texture, l.outcomeBusyBackground, l.outcomeBusyBackgroundHint),
      Outcome.notStrawberry => (Icons.block, l.outcomeNotStrawberry, l.outcomeNotStrawberryHint),
      Outcome.tooDark => (Icons.dark_mode_outlined, l.outcomeTooDark, l.outcomeTooDarkHint),
      Outcome.blurry => (Icons.blur_on, l.outcomeBlurry, l.outcomeBlurryHint),
      _ => (Icons.help_outline, l.outcomeUnsure, l.outcomeUnsureHint),
    };
    return Column(
      children: [
        Icon(icon, size: 96, color: Colors.orange.shade800),
        Text(title, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(hint, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Draws size x size RGB bytes (what the model saw).
class CropPreview extends StatefulWidget {
  final Uint8List pixels;
  final int size;
  const CropPreview({super.key, required this.pixels, required this.size});

  @override
  State<CropPreview> createState() => _CropPreviewState();
}

class _CropPreviewState extends State<CropPreview> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    final n = widget.size * widget.size;
    final rgba = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      rgba[4 * i] = widget.pixels[3 * i];
      rgba[4 * i + 1] = widget.pixels[3 * i + 1];
      rgba[4 * i + 2] = widget.pixels[3 * i + 2];
      rgba[4 * i + 3] = 255;
    }
    ui.decodeImageFromPixels(rgba, widget.size, widget.size, ui.PixelFormat.rgba8888, (img) {
      if (mounted) {
        setState(() => _image = img);
      } else {
        img.dispose();
      }
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 224,
        height: 224,
        child: _image == null
            ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest)
            : RawImage(image: _image, fit: BoxFit.contain),
      ),
    );
  }
}
