/// Phase 0 self-test (debug and profile builds only): runs the whole pipeline on the test vectors
/// pushed to the phone and checks box and P against test_vectors.json. Developer tool, so English.
///
///   adb push export/test_vectors /sdcard/Android/data/com.example.flutter_application_1/files/
///
/// Run it in a profile build (`flutter run --profile`): debug-build timings are not meaningful.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/decode.dart';
import '../../core/model/grader.dart';
import '../../core/preprocess/berry_crop.dart';

const _pushCommand = 'adb push export/test_vectors /sdcard/Android/data/com.example.flutter_application_1/files/';

enum DecodeMode {
  a('A', 'image pkg, full size'),
  b('B', 'dart:ui, full size'),
  c('C', 'dart:ui, ≤1600 px');

  final String code;
  final String label;
  const DecodeMode(this.code, this.label);
}

class _Row {
  final String file;
  final DecodeMode mode;
  final String? error;
  final int? w, h, wantW, wantH;
  final List<int>? box, wantBox;
  final double? p, wantP;
  final String? label;
  final double threshold;
  final double boxTolPx;
  final int msDecode, msCrop, msInfer;

  _Row({
    required this.file,
    required this.mode,
    this.error,
    this.w,
    this.h,
    this.wantW,
    this.wantH,
    this.box,
    this.wantBox,
    this.p,
    this.wantP,
    this.label,
    this.threshold = 0,
    this.boxTolPx = 0,
    this.msDecode = 0,
    this.msCrop = 0,
    this.msInfer = 0,
  });

  bool get hasRef => wantP != null;
  int get msTotal => msDecode + msCrop + msInfer;
  bool get sizeOk => !hasRef || (w == wantW && h == wantH) || (mode == DecodeMode.c && _aspectOk);
  bool get _aspectOk => w != null && wantW != null && ((w! > h!) == (wantW! > wantH!));

  /// Box in full-size coordinates (mode C decodes smaller).
  List<int>? get fullBox {
    if (box == null || wantW == null || w == null || w == wantW) return box;
    final s = wantW! / w!;
    return box!.map((v) => (v * s).round()).toList();
  }

  bool get boxOk {
    if (!hasRef) return true;
    final b = fullBox;
    if (wantBox == null || b == null) return wantBox == null && b == null;
    return Iterable.generate(4).every((i) => (b[i] - wantBox![i]).abs() <= boxTolPx);
  }

  bool get pOk => !hasRef || (p! - wantP!).abs() <= 0.02;
  String get verdict => p == null ? '-' : (p! >= threshold ? 'damaged' : 'good');
  bool get verdictOk => !hasRef || verdict == label;
  bool get pass => error == null && sizeOk && boxOk && pOk && verdictOk;

  String get logLine => error != null
      ? 'SELFTEST ${mode.code} $file ERROR $error'
      : 'SELFTEST ${mode.code} $file ${hasRef ? (pass ? 'PASS' : 'FAIL') : 'NOREF'} '
          'size ${w}x$h${hasRef ? ' (want ${wantW}x$wantH)' : ''} '
          'box $fullBox${hasRef ? ' (want $wantBox)' : ''} '
          'p ${p?.toStringAsFixed(5)}${hasRef ? ' (want $wantP)' : ''} $verdict '
          'ms decode $msDecode crop $msCrop infer $msInfer total $msTotal';
}

class SelfTestScreen extends StatefulWidget {
  const SelfTestScreen({super.key});

  @override
  State<SelfTestScreen> createState() => _SelfTestScreenState();
}

class _SelfTestScreenState extends State<SelfTestScreen> {
  final _rows = <_Row>[];
  String _status = 'Press Run.';
  bool _running = false;
  Grader? _grader;

  @override
  void dispose() {
    _grader?.close();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _rows.clear();
      _status = 'Loading model…';
    });
    try {
      final ext = await getExternalStorageDirectory();
      final dir = Directory('${ext?.path}/test_vectors');
      final jsonFile = File('${dir.path}/test_vectors.json');
      if (ext == null || !jsonFile.existsSync()) {
        setState(() => _status = 'No test vectors found in ${dir.path}.\nPush them with:\n$_pushCommand');
        return;
      }
      final sw = Stopwatch()..start();
      _grader ??= await Grader.load();
      debugPrint('SELFTEST model loaded in ${sw.elapsedMilliseconds} ms');
      final grader = _grader!;
      final tv = jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      final refs = {
        for (final v in (tv['vectors'] as List).cast<Map<String, dynamic>>()) v['file'] as String: v,
      };
      final extra = dir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(n) && !refs.containsKey(n))
          .toList()
        ..sort();
      final files = [...refs.keys, ...extra];

      for (final mode in DecodeMode.values) {
        for (final file in files) {
          setState(() => _status = 'Mode ${mode.code}: $file');
          final row = await _runOne(grader, File('${dir.path}/$file'), mode, refs[file]);
          debugPrint(row.logLine);
          setState(() => _rows.add(row));
        }
      }
      setState(() => _status = _summary());
      for (final line in _summary().split('\n')) {
        debugPrint('SELFTEST $line');
      }
    } catch (e, st) {
      debugPrint('SELFTEST error $e\n$st');
      setState(() => _status = 'Error: $e');
    } finally {
      setState(() => _running = false);
    }
  }

  Future<_Row> _runOne(Grader grader, File f, DecodeMode mode, Map<String, dynamic>? ref) async {
    final name = f.uri.pathSegments.last;
    try {
      final bytes = await f.readAsBytes();
      final sw = Stopwatch()..start();
      final RgbImage image = switch (mode) {
        DecodeMode.a => await Isolate.run(() => decodeWithImagePkg(bytes)),
        DecodeMode.b => await decodeWithUi(bytes),
        DecodeMode.c => await decodeWithUi(bytes, maxSide: 1600),
      };
      final msDecode = sw.elapsedMilliseconds;
      final r = await grader.grade(image);
      final wantW = ref?['width'] as int?, wantH = ref?['height'] as int?;
      return _Row(
        file: name,
        mode: mode,
        w: image.width,
        h: image.height,
        wantW: wantW,
        wantH: wantH,
        box: r.box,
        wantBox: (ref?['box'] as List?)?.cast<int>(),
        p: r.p,
        wantP: (ref?['p_damaged_tflite'] as num?)?.toDouble(),
        label: ref?['label'] as String?,
        threshold: grader.meta.threshold,
        boxTolPx: 0.01 * math.max(wantW ?? image.width, wantH ?? image.height),
        msDecode: msDecode,
        msCrop: r.msCrop,
        msInfer: r.msInfer,
      );
    } catch (e) {
      return _Row(file: name, mode: mode, error: '$e');
    }
  }

  String _summary() {
    final lines = <String>[];
    for (final mode in DecodeMode.values) {
      final rows = _rows.where((r) => r.mode == mode).toList();
      if (rows.isEmpty) continue;
      final withRef = rows.where((r) => r.hasRef).toList();
      final failed = withRef.where((r) => !r.pass).length + rows.where((r) => r.error != null).length;
      final ms = rows.where((r) => r.error == null).map((r) => r.msTotal).toList()..sort();
      final median = ms.isEmpty ? 0 : ms[ms.length ~/ 2];
      lines.add('${mode.code} (${mode.label}): '
          '${failed == 0 ? 'ALL PASS' : '$failed FAILED'} of ${withRef.length}, median $median ms/photo');
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Self-test')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: _running ? null : _run, child: Text(_running ? 'Running…' : 'Run')),
                const SizedBox(height: 12),
                SelectableText(_status, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _rows.length,
              itemBuilder: (context, i) => _RowTile(_rows[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  final _Row r;
  const _RowTile(this.r);

  @override
  Widget build(BuildContext context) {
    final colour = r.error != null || (r.hasRef && !r.pass)
        ? Colors.red
        : (r.hasRef ? Colors.green : Colors.grey);
    String mark(bool ok) => ok ? '✓' : '✗';
    final detail = r.error ??
        [
          'size ${r.w}×${r.h}${r.hasRef ? ' ${mark(r.sizeOk)}' : ''}',
          'box ${r.fullBox}${r.hasRef ? ' ${mark(r.boxOk)}' : ''}',
          'P ${r.p?.toStringAsFixed(4)}${r.hasRef ? ' vs ${r.wantP} ${mark(r.pOk)}' : ''} → ${r.verdict}'
              '${r.hasRef ? ' ${mark(r.verdictOk)}' : ''}',
          'ms: decode ${r.msDecode}, crop ${r.msCrop}, infer ${r.msInfer} = ${r.msTotal}',
        ].join('\n');
    return ListTile(
      dense: true,
      leading: CircleAvatar(backgroundColor: colour, radius: 14, child: Text(r.mode.code)),
      title: Text('${r.file}${r.hasRef ? '' : ' (no reference)'}'),
      subtitle: Text(detail),
      isThreeLine: true,
    );
  }
}
