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
import '../widgets/session_bar.dart';
import 'result_screen.dart' show showCorrectionSheet;

/// Back camera with a square frame guide. The frame is only a guide: the crop itself finds the
/// berry anywhere in the photo.
///
/// With [liveModeEnabled], a "Foto | Langsung" toggle switches to live mode (plans/phase3.md):
/// camera frames are graded one at a time, the verdict shows on the preview, and "Ambil" adds the
/// stable result to the session.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

enum _CamState { starting, ready, noCamera, denied, error }

class _CaptureScreenState extends State<CaptureScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  _CamState _state = _CamState.starting;
  String _error = '';
  bool _busy = false;

  /// Torch on during preview and capture: lights up the background when the user's own shadow
  /// falls on it. Kept across camera restarts (app in the background and back).
  bool _torch = false;

  // Live mode.
  bool _live = false;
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
      if (_live) await _startStream();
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
    setState(() => _busy = true);
    try {
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      if (mounted) await showResult(context, bytes, PhotoSource.camera);
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).captureError(e.description ?? e.code))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Live mode ----

  Future<void> _setLive(bool live) async {
    if (live == _live) return;
    setState(() {
      _live = live;
      _smoother.reset();
      _updates.clear();
    });
    if (live) {
      await _startStream();
    } else {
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
        setState(() => _live = false);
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
    if (_processing || !_live || c == null || !mounted) return;
    _processing = true;
    final frame = LiveFrame(
      image.width,
      image.height,
      [for (final p in image.planes) FramePlane(p.bytes, p.bytesPerRow, p.bytesPerPixel ?? 1)],
    );
    final rotation = c.description.sensorOrientation;
    final grader = context.read<AppServices>().grader;
    final sw = Stopwatch()..start();
    grader.gradeFrame(frame, rotation).then((r) {
      if (!mounted || !_live) return;
      _frames[r] = frame;
      final now = DateTime.now().millisecondsSinceEpoch;
      _updates
        ..add(now)
        ..removeWhere((t) => now - t > 2000);
      _lastMs = sw.elapsedMilliseconds;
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
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.only(bottom: 8), child: SessionBar(dark: true)),
            Expanded(child: _preview(l)),
            if (liveModeEnabled)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SegmentedButton<bool>(
                  style: SegmentedButton.styleFrom(
                    foregroundColor: Colors.white,
                    selectedForegroundColor: Colors.black,
                    selectedBackgroundColor: Colors.white,
                  ),
                  segments: [
                    ButtonSegment(value: false, label: Text(l.modePhoto), icon: const Icon(Icons.photo_camera_outlined)),
                    ButtonSegment(value: true, label: Text(l.modeLive), icon: const Icon(Icons.videocam_outlined)),
                  ],
                  selected: {_live},
                  onSelectionChanged: ready && !_busy ? (s) => _setLive(s.first) : null,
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
                    onPressed: () => openGallery(context),
                  ),
                  if (_live)
                    _AmbilButton(label: l.liveTake, enabled: ready && _smoother.ambilKind != null, onTap: _ambil)
                  else
                    _ShutterButton(enabled: ready && !_busy, busy: _busy, onTap: _shoot),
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
                    ],
                  ),
                ),
                if (!_live)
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
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                          child: Text(l.captureHint, style: const TextStyle(color: Colors.white, fontSize: 18)),
                        ),
                ),
                if (_live && !kReleaseMode)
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
  final VoidCallback onTap;
  const _ShutterButton({required this.enabled, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled ? Colors.white : Colors.white38,
          border: Border.all(color: Colors.white70, width: 4),
        ),
        child: busy ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()) : null,
      ),
    );
  }
}

/// Live mode's shutter: adds the stable result to the session.
class _AmbilButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  const _AmbilButton({required this.label, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 76,
        height: 76,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled ? Colors.white : Colors.white38,
          border: Border.all(color: Colors.white70, width: 4),
        ),
        child: Text(label, style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold)),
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
