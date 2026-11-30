/// Self-test (Phase 0, extended in Phase 1 with quality and decision) (debug and profile builds only): runs the whole pipeline on the test vectors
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
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/decision.dart';
import '../../core/decode.dart';
import '../../core/live/yuv.dart';
import '../../core/live/yuv_synth.dart';
import '../../core/model/grader.dart';
import '../../core/preprocess/berry_crop.dart';
import '../../core/preprocess/pillow_ops.dart' show thumbnail;
import '../../core/quality.dart';
import '../../core/tray/tray_grader.dart';
import '../../features.dart';
import 'result_screen.dart' show shippedMaxSide;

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

  /// 'strawberry' or 'negative' (test_vectors.json `kind`; older vectors have none = strawberry).
  final String kind;
  final double? gate, wantGate;
  final double threshold, gateThreshold;
  final double boxTolPx;
  final QualityReport? quality;
  final Background? background;
  final Decision? decision;
  final int msDecode, msCrop, msInfer, msGate;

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
    this.kind = 'strawberry',
    this.gate,
    this.wantGate,
    this.threshold = 0,
    this.gateThreshold = 0,
    this.boxTolPx = 0,
    this.quality,
    this.background,
    this.decision,
    this.msDecode = 0,
    this.msCrop = 0,
    this.msInfer = 0,
    this.msGate = 0,
  });

  bool get hasRef => wantP != null;
  bool get isNegative => kind == 'negative';
  int get msTotal => msDecode + msCrop + msGate + msInfer;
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

  bool get pOk => !hasRef || (p != null && (p! - wantP!).abs() <= 0.02);

  /// The gate must make the same decision as the notebook (accept or reject: the negative vectors
  /// are the hardest negatives on purpose, and some are accepted), within 0.15 of its score.
  /// Not 0.02 as for the grader: the gate's softmax score moves with small pixel differences
  /// (decoder, ≤1600 px resize). First phone run, mode C: 0.097 vs 0.166, 0.848 vs 0.781.
  /// Porting bugs (/255, BGR) move scores far more than that, and flip decisions.
  bool get gateOk =>
      wantGate == null ||
      (gate != null && (gate! >= gateThreshold) == (wantGate! >= gateThreshold) && (gate! - wantGate!).abs() <= 0.15);
  String get verdict => p == null ? '-' : (p! >= threshold ? 'damaged' : 'good');
  bool get verdictOk => !hasRef || isNegative || verdict == label;
  bool get pass => error == null && sizeOk && boxOk && pOk && gateOk && verdictOk;

  String get logLine => error != null
      ? 'SELFTEST ${mode.code} $file ERROR $error'
      : 'SELFTEST ${mode.code} $file ${hasRef ? (pass ? 'PASS' : 'FAIL') : 'NOREF'} '
          'size ${w}x$h${hasRef ? ' (want ${wantW}x$wantH)' : ''} '
          'box $fullBox${hasRef ? ' (want $wantBox)' : ''} '
          'p ${p?.toStringAsFixed(5)}${hasRef ? ' (want $wantP)' : ''} $verdict '
          'gate ${gate?.toStringAsFixed(5)}${wantGate != null ? ' (want $wantGate)' : ''} '
          '$quality $background decision $decision '
          'ms decode $msDecode crop $msCrop gate $msGate infer $msInfer total $msTotal';
}

/// Phase 3: the live path (synthetic YUV420 frame -> gradeFrame) against the still path (mode C).
class _LiveRow {
  final String file;
  final String? error;
  final Decision? still, live;
  final double? pStill, pLive;
  final int ms;
  const _LiveRow(this.file, {this.error, this.still, this.live, this.pStill, this.pLive, this.ms = 0});

  static const pTol = 0.05;

  bool get pOk => (pStill == null && pLive == null) || (pStill != null && pLive != null && (pStill! - pLive!).abs() <= pTol);
  bool get pass => error == null && still?.outcome == live?.outcome && pOk;

  String get logLine => error != null
      ? 'SELFTEST live $file ERROR $error'
      : 'SELFTEST live $file ${pass ? 'PASS' : 'FAIL'} still $still p ${pStill?.toStringAsFixed(5)} '
          'live $live p ${pLive?.toStringAsFixed(5)} ms $ms';
}

/// Phase 4: one tray vector (test_vectors/detector/detector_vectors.json) through [Grader.gradeTray].
/// "T-A" (parity): image package decode + Pillow thumbnail, as notebook 06 did.
/// "T-C" (shipped): dart:ui at most 1600 px, which resizes differently: a sanity check.
class _TrayRow {
  final String file;
  final bool parity;
  final String? error;
  final int got, want, matched;
  final double worstIou, worstDp;
  final int msDetect, msCrop, msGrade;
  const _TrayRow(this.file, this.parity,
      {this.error,
      this.got = 0,
      this.want = 0,
      this.matched = 0,
      this.worstIou = 1,
      this.worstDp = 0,
      this.msDetect = 0,
      this.msCrop = 0,
      this.msGrade = 0});

  String get mode => parity ? 'T-A' : 'T-C';
  int get msTotal => msDetect + msCrop + msGrade;

  bool get pass {
    if (error != null) return false;
    if (parity) return got == want && matched == want && worstIou >= 0.9 && worstDp <= 0.02;
    return (got - want).abs() <= 1 && matched >= want - 1 && worstIou >= 0.8 && worstDp <= 0.05;
  }

  String get logLine => error != null
      ? 'SELFTEST tray $mode $file ERROR $error'
      : 'SELFTEST tray $mode $file ${pass ? 'PASS' : 'FAIL'} n $got (want $want) matched $matched '
          'worst IoU ${worstIou.toStringAsFixed(3)} worst dp ${worstDp.toStringAsFixed(4)} '
          'ms detect $msDetect crop $msCrop grade $msGrade';
}

/// Nampan's framing aid: the vector photo as a synthetic YUV frame through [Grader.detectFrame],
/// against [Grader.detect] on the mode C still. PASS when the counts differ by at most one.
class _TrayLiveRow {
  final String file;
  final String? error;
  final int live, still, graded, ms;
  const _TrayLiveRow(this.file, {this.error, this.live = 0, this.still = 0, this.graded = 0, this.ms = 0});

  bool get pass => error == null && (live - still).abs() <= 1;

  String get logLine => error != null
      ? 'SELFTEST traylive $file ERROR $error'
      : 'SELFTEST traylive $file ${pass ? 'PASS' : 'FAIL'} n $live (still $still) graded $graded ms $ms';
}

/// Foto mode's routing (plans/foto_auto.md): the vector photo (mode C) through [Grader.gradePhoto].
/// Expected: the tray result when the vector has 2+ boxes, the single result otherwise.
class _AutoRow {
  final String file;
  final String? error;
  final bool tray, wantTray;
  final int detected, ms;
  const _AutoRow(this.file, {this.error, this.tray = false, this.wantTray = false, this.detected = 0, this.ms = 0});

  bool get pass => error == null && tray == wantTray;
  String _r(bool t) => t ? 'tray' : 'single';

  String get logLine => error != null
      ? 'SELFTEST auto $file ERROR $error'
      : 'SELFTEST auto $file ${pass ? 'PASS' : 'FAIL'} route ${_r(tray)} (want ${_r(wantTray)}) n $detected ms $ms';
}

/// Greedy matching, best IoU first, each box used once (notebook 06). Pairs below [minIou] don't
/// match. Returns (matched, worst IoU among matches, worst |dp| among matches).
(int, double, double) _matchTray(TrayResult r, List<Map<String, dynamic>> want, {double minIou = 0.5}) {
  double iou(List<double> a, List<double> b) {
    final ix = math.max(0.0, math.min(a[2], b[2]) - math.max(a[0], b[0]));
    final iy = math.max(0.0, math.min(a[3], b[3]) - math.max(a[1], b[1]));
    final inter = ix * iy;
    final u = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter;
    return u <= 0 ? 0 : inter / u;
  }

  final pairs = <(double, int, int)>[];
  for (var i = 0; i < r.berries.length; i++) {
    final d = r.berries[i].detection;
    for (var j = 0; j < want.length; j++) {
      final b = (want[j]['box'] as List).cast<num>().map((v) => v.toDouble()).toList();
      final v = iou([d.x0, d.y0, d.x1, d.y1], b);
      if (v >= minIou) pairs.add((v, i, j));
    }
  }
  pairs.sort((a, b) => b.$1.compareTo(a.$1));
  final usedI = <int>{}, usedJ = <int>{};
  var worstIou = 1.0, worstDp = 0.0;
  for (final (v, i, j) in pairs) {
    if (usedI.contains(i) || usedJ.contains(j)) continue;
    usedI.add(i);
    usedJ.add(j);
    worstIou = math.min(worstIou, v);
    worstDp = math.max(worstDp, (r.berries[i].p - (want[j]['p_damaged'] as num).toDouble()).abs());
  }
  return (usedI.length, worstIou, worstDp);
}

/// Top-level, so the closure sent to Isolate.run can't capture the screen's state.
Future<RgbImage> _decodeParity(Uint8List bytes, int longSide) =>
    Isolate.run(() => thumbnail(decodeWithImagePkg(bytes), longSide));

/// Rotation used for the synthetic frames: most back cameras have sensorOrientation 90.
const _liveRotation = 90;

/// Top-level, so the closure sent to Isolate.run can't capture the screen's state.
Future<LiveFrame> _synthFrame(RgbImage image) =>
    Isolate.run(() => rgbToYuvFrame(image, rotation: _liveRotation, chromaPixelStride: 2));

class SelfTestScreen extends StatefulWidget {
  const SelfTestScreen({super.key});

  @override
  State<SelfTestScreen> createState() => _SelfTestScreenState();
}

class _SelfTestScreenState extends State<SelfTestScreen> {
  final _rows = <_Row>[];
  final _liveRows = <_LiveRow>[];
  final _trayRows = <_TrayRow>[];
  final _trayLiveRows = <_TrayLiveRow>[];
  final _autoRows = <_AutoRow>[];
  String _status = 'Press Run.';
  bool _running = false;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _rows.clear();
      _liveRows.clear();
      _trayRows.clear();
      _trayLiveRows.clear();
      _autoRows.clear();
      _status = 'Loading model…';
    });
    // The app's shared grader (loaded once at start); it uses the app's DecisionConfig.
    final grader = context.read<AppServices>().grader;
    try {
      final ext = await getExternalStorageDirectory();
      final dir = Directory('${ext?.path}/test_vectors');
      final jsonFile = File('${dir.path}/test_vectors.json');
      if (ext == null || !jsonFile.existsSync()) {
        setState(() => _status = 'No test vectors found in ${dir.path}.\nPush them with:\n$_pushCommand');
        return;
      }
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
      for (final file in files) {
        setState(() => _status = 'Live path: $file');
        final row = await _runLive(grader, File('${dir.path}/$file'));
        debugPrint(row.logLine);
        setState(() => _liveRows.add(row));
      }
      final trayJson = File('${dir.path}/detector/detector_vectors.json');
      if (grader.hasDetector && trayJson.existsSync()) {
        final dv = jsonDecode(await trayJson.readAsString()) as Map<String, dynamic>;
        for (final parity in [true, false]) {
          for (final v in (dv['vectors'] as List).cast<Map<String, dynamic>>()) {
            setState(() => _status = 'Tray ${parity ? 'T-A' : 'T-C'}: ${v['file']}');
            final row = await _runTray(grader, dir, v, parity);
            debugPrint(row.logLine);
            setState(() => _trayRows.add(row));
          }
        }
        for (final v in (dv['vectors'] as List).cast<Map<String, dynamic>>()) {
          setState(() => _status = 'Tray live: ${v['file']}');
          final row = await _runTrayLive(grader, dir, v['file'] as String);
          debugPrint(row.logLine);
          setState(() => _trayLiveRows.add(row));
        }
        for (final v in (dv['vectors'] as List).cast<Map<String, dynamic>>()) {
          setState(() => _status = 'Foto auto: ${v['file']}');
          final row = await _runAuto(grader, dir, v['file'] as String, routeToTray((v['boxes'] as List).length));
          debugPrint(row.logLine);
          setState(() => _autoRows.add(row));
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
        kind: (ref?['kind'] as String?) ?? 'strawberry',
        gate: r.gateScore,
        wantGate: grader.hasGate ? (ref?['gate_score'] as num?)?.toDouble() : null,
        threshold: grader.meta.threshold,
        gateThreshold: grader.meta.gate?.threshold ?? 0,
        boxTolPx: 0.01 * math.max(wantW ?? image.width, wantH ?? image.height),
        quality: r.quality,
        background: r.background,
        decision: r.decision,
        msDecode: msDecode,
        msCrop: r.msCrop,
        msInfer: r.msInfer,
        msGate: r.msGate,
      );
    } catch (e) {
      return _Row(file: name, mode: mode, error: '$e');
    }
  }

  Future<_LiveRow> _runLive(Grader grader, File f) async {
    final name = f.uri.pathSegments.last;
    try {
      final image = await decodeWithUi(await f.readAsBytes(), maxSide: 1600);
      final still = await grader.grade(image);
      final frame = await _synthFrame(image);
      final sw = Stopwatch()..start();
      final live = await grader.gradeFrame(frame, _liveRotation);
      return _LiveRow(name,
          still: still.decision, live: live.decision, pStill: still.p, pLive: live.p, ms: sw.elapsedMilliseconds);
    } catch (e) {
      return _LiveRow(name, error: '$e');
    }
  }

  Future<_TrayRow> _runTray(Grader grader, Directory dir, Map<String, dynamic> v, bool parity) async {
    final file = v['file'] as String;
    try {
      final bytes = await File('${dir.path}/$file').readAsBytes();
      final side = grader.meta.detector!.appLongSide;
      final image = parity ? await _decodeParity(bytes, side) : await decodeWithUi(bytes, maxSide: side);
      final r = await grader.gradeTray(image);
      final want = (v['boxes'] as List).cast<Map<String, dynamic>>();
      final (matched, worstIou, worstDp) = _matchTray(r, want);
      return _TrayRow(file, parity,
          got: r.count,
          want: want.length,
          matched: matched,
          worstIou: worstIou,
          worstDp: worstDp,
          msDetect: r.msDetect,
          msCrop: r.msCrop,
          msGrade: r.msGrade);
    } catch (e) {
      return _TrayRow(file, parity, error: '$e');
    }
  }

  Future<_TrayLiveRow> _runTrayLive(Grader grader, Directory dir, String file) async {
    try {
      final image =
          await decodeWithUi(await File('${dir.path}/$file').readAsBytes(), maxSide: grader.meta.detector!.appLongSide);
      final still = await grader.detect(image);
      final frame = await _synthFrame(image);
      final sw = Stopwatch()..start();
      final live = await grader.gradeTrayFrame(frame, _liveRotation, maxGraded: trayLiveMaxGraded);
      return _TrayLiveRow(file,
          live: live.detect.detections.length,
          still: still.detections.length,
          graded: live.tray?.count ?? 0,
          ms: sw.elapsedMilliseconds);
    } catch (e) {
      return _TrayLiveRow(file, error: '$e');
    }
  }

  Future<_AutoRow> _runAuto(Grader grader, Directory dir, String file, bool wantTray) async {
    try {
      final image = await decodeWithUi(await File('${dir.path}/$file').readAsBytes(), maxSide: shippedMaxSide);
      final sw = Stopwatch()..start();
      final r = await grader.gradePhoto(image);
      return _AutoRow(file,
          tray: r.tray != null, wantTray: wantTray, detected: r.detected ?? 0, ms: sw.elapsedMilliseconds);
    } catch (e) {
      return _AutoRow(file, error: '$e');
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
    if (_liveRows.isNotEmpty) {
      final failed = _liveRows.where((r) => !r.pass).length;
      final ms = _liveRows.where((r) => r.error == null).map((r) => r.ms).toList()..sort();
      lines.add('Live path (synthetic YUV, rot $_liveRotation): '
          '${failed == 0 ? 'ALL PASS' : '$failed FAILED'} of ${_liveRows.length}, '
          'median ${ms.isEmpty ? 0 : ms[ms.length ~/ 2]} ms/frame');
    }
    for (final parity in [true, false]) {
      final rows = _trayRows.where((r) => r.parity == parity).toList();
      if (rows.isEmpty) continue;
      final passed = rows.where((r) => r.pass).length;
      final ms = rows.where((r) => r.error == null).map((r) => r.msTotal).toList()..sort();
      lines.add('Tray ${rows.first.mode} (${parity ? 'parity' : 'shipped decode'}): $passed of ${rows.length} PASS, '
          'median ${ms.isEmpty ? 0 : ms[ms.length ~/ 2]} ms/tray');
    }
    if (_trayLiveRows.isNotEmpty) {
      final passed = _trayLiveRows.where((r) => r.pass).length;
      final ms = _trayLiveRows.where((r) => r.error == null).map((r) => r.ms).toList()..sort();
      lines.add('Tray live (synthetic YUV, rot $_liveRotation): $passed of ${_trayLiveRows.length} PASS, '
          'median ${ms.isEmpty ? 0 : ms[ms.length ~/ 2]} ms/frame');
    }
    if (_autoRows.isNotEmpty) {
      final passed = _autoRows.where((r) => r.pass).length;
      final ms = _autoRows.where((r) => r.error == null).map((r) => r.ms).toList()..sort();
      lines.add('Foto auto route: $passed of ${_autoRows.length} PASS, '
          'median ${ms.isEmpty ? 0 : ms[ms.length ~/ 2]} ms/photo');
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
              itemCount: _rows.length + _liveRows.length + _trayRows.length + _trayLiveRows.length + _autoRows.length,
              itemBuilder: (context, i) => i < _rows.length
                  ? _RowTile(_rows[i])
                  : i < _rows.length + _liveRows.length
                      ? _LiveRowTile(_liveRows[i - _rows.length])
                      : i < _rows.length + _liveRows.length + _trayRows.length
                          ? _TrayRowTile(_trayRows[i - _rows.length - _liveRows.length])
                          : i < _rows.length + _liveRows.length + _trayRows.length + _trayLiveRows.length
                              ? _TrayLiveRowTile(_trayLiveRows[i - _rows.length - _liveRows.length - _trayRows.length])
                              : _AutoRowTile(
                                  _autoRows[i - _rows.length - _liveRows.length - _trayRows.length - _trayLiveRows.length]),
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
              '${r.hasRef && !r.isNegative ? ' ${mark(r.verdictOk)}' : ''}',
          if (r.gate != null || r.wantGate != null)
            'gate ${r.gate?.toStringAsFixed(4)}${r.wantGate != null ? ' vs ${r.wantGate} ${mark(r.gateOk)}' : ''}'
                '${r.isNegative ? ' (negative)' : ''}',
          '${r.quality}, ${r.background} → ${r.decision}',
          'ms: decode ${r.msDecode}, crop ${r.msCrop}, gate ${r.msGate}, infer ${r.msInfer} = ${r.msTotal}',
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

class _LiveRowTile extends StatelessWidget {
  final _LiveRow r;
  const _LiveRowTile(this.r);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(backgroundColor: r.pass ? Colors.green : Colors.red, radius: 14, child: const Text('L')),
      title: Text('${r.file} (live path)'),
      subtitle: Text(r.error ??
          'still ${r.still} P ${r.pStill?.toStringAsFixed(4)}\n'
              'live ${r.live} P ${r.pLive?.toStringAsFixed(4)} (|ΔP| ≤ ${_LiveRow.pTol})\n'
              'ms (convert+crop+models): ${r.ms}'),
      isThreeLine: true,
    );
  }
}

class _TrayRowTile extends StatelessWidget {
  final _TrayRow r;
  const _TrayRowTile(this.r);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(
          backgroundColor: r.pass ? Colors.green : Colors.red, radius: 14, child: Text(r.parity ? 'TA' : 'TC')),
      title: Text('${r.file} (tray ${r.mode})'),
      subtitle: Text(r.error ??
          'boxes ${r.got} (want ${r.want}), matched ${r.matched}\n'
              'worst IoU ${r.worstIou.toStringAsFixed(3)}, worst |ΔP| ${r.worstDp.toStringAsFixed(4)}\n'
              'ms: detect ${r.msDetect}, crop ${r.msCrop}, grade ${r.msGrade} = ${r.msTotal}'),
      isThreeLine: true,
    );
  }
}

class _TrayLiveRowTile extends StatelessWidget {
  final _TrayLiveRow r;
  const _TrayLiveRowTile(this.r);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(backgroundColor: r.pass ? Colors.green : Colors.red, radius: 14, child: const Text('TL')),
      title: Text('${r.file} (tray live)'),
      subtitle: Text(r.error ?? 'live ${r.live} boxes vs still ${r.still} (±1), graded ${r.graded}\nms per frame: ${r.ms}'),
    );
  }
}

class _AutoRowTile extends StatelessWidget {
  final _AutoRow r;
  const _AutoRowTile(this.r);

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(backgroundColor: r.pass ? Colors.green : Colors.red, radius: 14, child: const Text('F')),
      title: Text('${r.file} (Foto auto)'),
      subtitle: Text(r.error ??
          'route ${r.tray ? 'tray' : 'single'} (want ${r.wantTray ? 'tray' : 'single'}), detected ${r.detected}, ms ${r.ms}'),
    );
  }
}
