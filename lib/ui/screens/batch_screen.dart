import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/decision.dart';
import '../../core/decode.dart';
import '../../core/model/grader.dart';
import '../../core/revenue.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../flows.dart';
import 'result_screen.dart';
import 'summary_screen.dart';

class _Item {
  final XFile file;
  GradeResult? result;
  Object? error;
  int width = 0, height = 0;

  /// "Tetap nilai" tapped on this photo's result.
  bool verdictShown = false;

  _Item(this.file);

  SessionKind? get kind => result == null ? null : sessionKindFor(result!.decision, verdictShown: verdictShown);
}

/// Grades several gallery photos one at a time, shows them in a grid, and adds them to the
/// session in one go. Only the 224x224 crops are kept; the photo bytes are read again for "Salah?".
class BatchScreen extends StatefulWidget {
  final List<XFile> files;
  const BatchScreen({super.key, required this.files});

  @override
  State<BatchScreen> createState() => _BatchScreenState();
}

class _BatchScreenState extends State<BatchScreen> {
  late final List<_Item> _items = [for (final f in widget.files) _Item(f)];
  int _done = 0;
  bool _cancelled = false;
  bool _added = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _cancelled = true; // stops the loop after the current photo
    super.dispose();
  }

  Future<void> _run() async {
    final grader = context.read<AppServices>().grader;
    for (final item in _items) {
      if (_cancelled) return;
      try {
        final bytes = await item.file.readAsBytes();
        final image = await decodeWithUi(bytes, maxSide: shippedMaxSide);
        item.width = image.width;
        item.height = image.height;
        item.result = await grader.grade(image);
      } catch (e) {
        item.error = e;
      }
      if (_cancelled) return;
      setState(() => _done++);
    }
  }

  bool get _finished => _done == _items.length;

  Tally get _tally => Tally.of(_items.map((i) => i.kind).whereType<SessionKind>());

  Future<void> _open(_Item item) async {
    final r = item.result;
    if (r == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ResultScreen.precomputed(
        result: r,
        width: item.width,
        height: item.height,
        loadBytes: item.file.readAsBytes,
        source: PhotoSource.batch,
        initialVerdictShown: item.verdictShown,
        onVerdictShown: (v) => setState(() => item.verdictShown = v),
      ),
    ));
  }

  Future<void> _add() async {
    final nav = Navigator.of(context);
    await context.read<Session>().addAll(_items.map((i) => i.kind).whereType<SessionKind>());
    setState(() => _added = true);
    await nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => const SummaryScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = _tally;
    final skipped = _items.where((i) => i.result != null || i.error != null).length - t.total;
    return Scaffold(
      appBar: AppBar(title: Text(l.batchTitle)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_finished) ...[
                    LinearProgressIndicator(value: _items.isEmpty ? null : _done / _items.length),
                    const SizedBox(height: 8),
                    Text(l.batchProgress(_done, _items.length), textAlign: TextAlign.center),
                  ] else
                    Text(l.batchCounts(t.good, t.damaged, t.unsure, skipped),
                        style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
                itemCount: _items.length,
                itemBuilder: (context, i) => _Tile(item: _items[i], onTap: () => _open(_items[i])),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: _finished && !_added && !t.isEmpty ? _add : null,
                icon: const Icon(Icons.add_task),
                label: Text(_added ? l.batchAdded : l.batchAdd),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final _Item item;
  final VoidCallback onTap;
  const _Tile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = item.result;
    final l = AppLocalizations.of(context);
    if (r == null) {
      return Container(
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
        child: Center(
          child: item.error != null
              ? Tooltip(message: l.batchError, child: const Icon(Icons.broken_image_outlined))
              : const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    final (colour, icon) = switch (item.kind) {
      SessionKind.good => (const Color(0xFF2E7D32), Icons.check_circle),
      SessionKind.damaged => (const Color(0xFFC62828), Icons.warning_rounded),
      _ => (Colors.orange.shade800, Icons.help),
    };
    final label = switch (item.kind) {
      SessionKind.good => l.verdictGood,
      SessionKind.damaged => l.verdictDamaged,
      _ => r.decision.outcome == Outcome.noBerry || r.decision.outcome == Outcome.notStrawberry ? '–' : '?',
    };
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(child: CropPreview(key: ObjectKey(r), pixels: r.pixels, size: 224)),
          Positioned(
            left: 4,
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(8)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(label,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
