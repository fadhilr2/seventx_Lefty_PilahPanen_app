import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/live/frame_jpeg.dart';
import '../../core/live/smoother.dart';
import '../../core/live/yuv.dart';
import '../../core/model/grader.dart';
import '../../core/revenue.dart';
import '../../data/correction_log.dart';
import '../../features.dart';
import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../flows.dart';
import '../widgets/live_overlay.dart';
import '../theme.dart';
import '../widgets/session_bar.dart';
import 'result_screen.dart' show showCorrectionSheet;

/// Back camera with a square frame guide. The frame is only a guide: the crop itself finds the
/// berry anywhere in the photo.
///
/// One switch, "Nampan | Satu | Foto" (plans/mode_switch.md, plans/foto_auto.md); the camera opens in Foto:
/// - Satu: one berry, square guide; the shot goes to the single result.
/// - Nampan (when the export has a detector): a light full-frame border; the shot and the gallery go
///   to the tray result. With [trayLiveEnabled], live detector boxes and a berry count help to aim
///   (detection only); the stream stops for the shot.
/// - Langsung (with [liveModeEnabled], plans/phase3.md): camera frames are graded one at a time, the
///   verdict shows on the preview, and "Ambil" adds the stable result to the session.
class CaptureScreen extends StatefulWidget {
  final CaptureMode mode;
  const CaptureScreen({super.key, this.mode = CaptureMode.photo});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

enum CaptureMode { tray, live, photo }

enum _CamState { starting, ready, noCamera, denied, error }

class _CaptureScreenState extends State<CaptureScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  _CamState _state = _CamState.starting;
  String _error = '';
  bool _busy = false;

  /// Torch on during preview and capture: lights up the background when the user's own shadow
  /// falls on it. Kept across camera restarts (app in the background and back).
  bool _torch = false;

  late CaptureMode _mode = widget.mode;
  bool get _live => _mode == CaptureMode.live;
  bool get _tray => _mode == CaptureMode.tray;
  bool get _trayLive => _tray && trayLiveEnabled;

  /// Modes that read camera frames.
  bool get _streams => _live || _trayLive;

  /// Nampan's live preview: the newest frame's boxes, graded when there were few enough.
  TrayFrameResult? _trayFrame;

  // Live mode.
  bool _processing = false;
  final _smoother = LiveSmoother();
  final _frames = Expando<LiveFrame>(); // the frame behind each result, for "Salah?"
  final _updates = <int>[]; // ms timestamps of the last updates (dev readout)
  int _lastMs = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Release the camera in the background; reopen it on return (e.g. after granting permission).
    // Disposing the controller also stops the live image stream; _start() restarts it.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      final c = _controller;
      _controller = null;
      c?.dispose();
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _start();
    }
  }

  Future<void> _start() async {
    setState(() => _state = _CamState.starting);
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _state = _CamState.noCamera);
        return;
      }
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      // YUV420 frames for live mode; takePicture still gives a JPEG.
      final controller = CameraController(back, ResolutionPreset.high,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      // Off by default, not the plugin's "auto": an automatic flash glares on the white background.
      await _applyFlash(controller, _torch);
      setState(() {
        _controller = controller;
        _state = _CamState.ready;
      });
      if (_streams) await _startStream();
    } on CameraException catch (e) {
      final denied = e.code.contains('Access') || e.code.toLowerCase().contains('permission');
      setState(() {
        _state = denied ? _CamState.denied : _CamState.error;
        _error = e.description ?? e.code;
      });
    }
  }

  /// Returns false if the device can't do it (no flash unit).
  Future<bool> _applyFlash(CameraController c, bool torch) async {
    try {
      await c.setFlashMode(torch ? FlashMode.torch : FlashMode.off);
      return true;
    } on CameraException {
      return false;
    }
  }

  Future<void> _toggleTorch() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final want = !_torch;
    if (await _applyFlash(c, want)) {
      if (mounted) setState(() => _torch = want);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).captureTorchUnavailable)));
    }
  }

  Future<void> _shoot() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _busy) return;
    final tray = _tray;
    setState(() => _busy = true);
    // Taking a picture while streaming isn't reliable on Android: stop the framing aid first.
    if (_trayLive) await _stopStream();
    try {
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (tray) {
        await showTrayResult(context, bytes);
      } else {
        await showResult(context, bytes, PhotoSource.camera);
      }
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).captureError(e.description ?? e.code))));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _trayFrame = null;
        });
        if (_trayLive) await _startStream();
      }
    }
  }

  // ---- Live mode ----

  Future<void> _setMode(CaptureMode mode) async {
    if (mode == _mode) return;
    final wasStreaming = _streams;
    setState(() {
      _mode = mode;
      _smoother.reset();
      _updates.clear();
      _trayFrame = null;
    });
    if (_streams && !wasStreaming) {
      await _startStream();
    } else if (!_streams && wasStreaming) {
      await _stopStream();
    }
  }

  Future<void> _startStream() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isStreamingImages) return;
    try {
      await c.startImageStream(_onFrame);
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).captureError(e.description ?? e.code))));
        setState(() => _mode = CaptureMode.photo);
      }
    }
  }

  Future<void> _stopStream() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || !c.value.isStreamingImages) return;
    try {
      await c.stopImageStream();
    } on CameraException {
      // Already stopped (e.g. the camera closed).
    }
  }

  /// Takes a new frame only when the previous one is done; the rest are dropped.
  void _onFrame(CameraImage image) {
    final c = _controller;
    if (_processing || !_streams || c == null || !mounted) return;
    _processing = true;
    final frame = LiveFrame(
      image.width,
      image.height,
      [for (final p in image.planes) FramePlane(p.bytes, p.bytesPerRow, p.bytesPerPixel ?? 1)],
    );
    final rotation = c.description.sensorOrientation;
    final grader = context.read<AppServices>().grader;
    final sw = Stopwatch()..start();
    if (_trayLive) {
      grader.gradeTrayFrame(frame, rotation, maxGraded: trayLiveMaxGraded).then((r) {
        if (!mounted || !_trayLive) return;
        _tick(sw);
        if (!kReleaseMode) {
          final d = r.detect, t = r.tray;
          debugPrint('TRAYLIVE ${d.photoWidth}x${d.photoHeight} rot $rotation n ${d.detections.length} '
              'graded ${t?.count ?? 0} ${t?.tally ?? ''} ms letterbox ${d.msLetterbox} infer ${d.msInfer} '
              'decode ${d.msDecode} crop ${t?.msCrop ?? 0} grade ${t?.msGrade ?? 0} total $_lastMs');
        }
        setState(() => _trayFrame = r);
      }, onError: (Object e) {
        if (!kReleaseMode) debugPrint('TRAYLIVE error $e');
      }).whenComplete(() => _processing = false);
      return;
    }
    grader.gradeFrame(frame, rotation).then((r) {
      if (!mounted || !_live) return;
      _frames[r] = frame;
      _tick(sw);
      if (!kReleaseMode) {
        debugPrint('LIVE ${frame.width}x${frame.height} rot $rotation ${r.decision} p ${r.p?.toStringAsFixed(4)} '
            'gate ${r.gateScore?.toStringAsFixed(4)} ms convert+crop ${r.msCrop} gate ${r.msGate} '
            'infer ${r.msInfer} total $_lastMs');
      }
      setState(() => _smoother.add(r));
    }, onError: (Object e) {
      if (!kReleaseMode) debugPrint('LIVE error $e');
    }).whenComplete(() => _processing = false);
  }

  /// Dev readout: updates in the last 2 s and the last frame's ms.
  void _tick(Stopwatch sw) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _updates
      ..add(now)
      ..removeWhere((t) => now - t > 2000);
    _lastMs = sw.elapsedMilliseconds;
  }

  Future<void> _ambil() async {
    final kind = _smoother.ambilKind;
    final r = _smoother.stable;
    if (kind == null || r == null) return;
    final frame = _frames[r];
    final rotation = _controller?.description.sensorOrientation ?? 0;
    setState(_smoother.reset);
    await context.read<Session>().add(kind);
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    final what = switch (kind) {
      SessionKind.good => l.verdictGood,
      SessionKind.damaged => l.verdictDamaged,
      SessionKind.unsure => l.outcomeUnsure,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l.sessionAdded(what)),
        duration: const Duration(seconds: 4),
        action: frame == null
            ? null
            : SnackBarAction(label: l.buttonWrong, onPressed: () => _liveWrong(r, frame, rotation)),
      ));
  }

  /// "Salah?" on an Ambil: logs the frame (as an upright JPEG). Like Phase 2, it doesn't change the tally.
  Future<void> _liveWrong(GradeResult r, LiveFrame frame, int rotation) async {
    final label = await showCorrectionSheet(context);
    if (label == null || !mounted) return;
    final services = context.read<AppServices>();
    final bytes = await _jpegInIsolate(frame, rotation);
    await services.corrections.add(
      bytes,
      CorrectionEntry(
        time: DateTime.now(),
        source: PhotoSource.live.name,
        decodeMode: 'live yuv420 ${frame.width}x${frame.height} rot $rotation',
        width: r.imageWidth,
        height: r.imageHeight,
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
    final ready = _state == _CamState.ready;
    final hasTray = context.read<AppServices>().grader.hasDetector;
    // Order on the switch: Nampan | Satu | Foto (the user's choice, 2026-11-30). Opens in Foto.
    final modes = [if (hasTray) CaptureMode.tray, if (liveModeEnabled) CaptureMode.live, CaptureMode.photo];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.only(bottom: 8), child: SessionBar(dark: true)),
            Expanded(child: _preview(l)),
            if (modes.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SegmentedButton<CaptureMode>(
                  style: SegmentedButton.styleFrom(
                    foregroundColor: Colors.white,
                    selectedForegroundColor: Colors.white,
                    selectedBackgroundColor: Brand.teal,
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  showSelectedIcon: false,
                  segments: [
                    for (final m in modes)
                      ButtonSegment(
                        value: m,
                        label: Text(switch (m) {
                          CaptureMode.tray => l.modeTray,
                          CaptureMode.live => l.modeSingle,
                          CaptureMode.photo => l.modePhoto,
                        }),
                      ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: ready && !_busy ? (s) => _setMode(s.first) : null,
                ),
              ),
            if (modes.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  switch (_mode) {
                    CaptureMode.tray => l.modeTrayHint,
                    CaptureMode.live => l.modeSingleHint,
                    CaptureMode.photo => l.modePhotoHint,
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: l.homeGallery,
                    iconSize: 32,
                    color: Colors.white,
                    icon: const Icon(Icons.photo_library_outlined),
                    onPressed: () => _tray ? openTrayGallery(context) : openGallery(context),
                  ),
                  if (_live)
                    _ShutterButton(
                        enabled: ready && _smoother.ambilKind != null, busy: false, semanticLabel: l.liveTake, onTap: _ambil)
                  else
                    _ShutterButton(
                        enabled: ready && !_busy, busy: _busy, onTap: _shoot),
                  IconButton(
                    tooltip: _torch ? l.captureTorchOff : l.captureTorchOn,
                    iconSize: 32,
                    color: _torch ? Colors.amber : Colors.white,
                    icon: Icon(_torch ? Icons.flashlight_on : Icons.flashlight_off),
                    onPressed: ready ? _toggleTorch : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(AppLocalizations l) {
    final c = _controller;
    switch (_state) {
      case _CamState.starting:
        return const Center(child: CircularProgressIndicator());
      case _CamState.noCamera:
        return _CamMessage(text: l.captureNoCamera);
      case _CamState.denied:
        return _CamMessage(text: l.capturePermissionDenied, onRetry: _start, retryLabel: l.captureRetry);
      case _CamState.error:
        return _CamMessage(text: l.captureError(_error), onRetry: _start, retryLabel: l.captureRetry);
      case _CamState.ready:
        if (c == null || !c.value.isInitialized) return const Center(child: CircularProgressIndicator());
        final stable = _live ? _smoother.stable : null;
        return LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth < box.maxHeight ? box.maxWidth * 0.8 : box.maxHeight * 0.8;
            return Stack(
              alignment: Alignment.center,
              children: [
                Center(
                  child: Stack(
                    children: [
                      CameraPreview(c),
                      if (_live) Positioned.fill(child: CustomPaint(painter: LiveBoxPainter(stable))),
                      if (_trayLive)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _trayFrame?.tray != null
                                ? TrayBoxPainter(_trayFrame!.tray!.berries, showNumbers: false)
                                : TrayLiveBoxPainter(_trayFrame?.detect),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_tray)
                  Positioned.fill(
                    child: Container(
                      margin: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white54, width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  )
                else if (!_live)
                  Container(
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                Positioned(
                  top: 16,
                  child: _live
                      ? LiveChip(stable: stable)
                      : _trayLive
                      ? TrayLiveChip(frame: _trayFrame, maxGraded: trayLiveMaxGraded)
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                          child: Text(_tray ? l.captureTrayHint : l.captureHint, style: const TextStyle(color: Colors.white, fontSize: 18)),
                        ),
                ),
                if (_streams && !kReleaseMode)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      color: Colors.black54,
                      child: Text('${(_updates.length / 2).toStringAsFixed(1)}/s · $_lastMs ms',
                          style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
              ],
            );
          },
        );
    }
  }
}

/// Top-level, so the closure sent to Isolate.run can't capture the screen's state.
Future<Uint8List> _jpegInIsolate(LiveFrame frame, int rotation) => Isolate.run(() => frameToJpeg(frame, rotation));

class _ShutterButton extends StatelessWidget {
  final bool enabled;
  final bool busy;

  /// For screen readers only (Satu: "Ambil"); the button itself has no text.
  final String? semanticLabel;
  final VoidCallback onTap;
  const _ShutterButton({required this.enabled, required this.busy, this.semanticLabel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? Colors.white : Colors.white38,
            border: Border.all(color: Brand.teal, width: 5),
          ),
          child: busy ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()) : null,
        ),
      ),
    );
  }
}

class _CamMessage extends StatelessWidget {
  final String text;
  final VoidCallback? onRetry;
  final String? retryLabel;
  const _CamMessage({required this.text, this.onRetry, this.retryLabel});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 64),
            const SizedBox(height: 16),
            Text(text, style: const TextStyle(color: Colors.white, fontSize: 16), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: Text(retryLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
