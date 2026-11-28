import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../flows.dart';
import '../widgets/session_bar.dart';

/// Back camera with a square frame guide. The frame is only a guide: the crop itself finds the
/// berry anywhere in the photo.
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
      final controller = CameraController(back, ResolutionPreset.high, enableAudio: false);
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.only(bottom: 8), child: SessionBar(dark: true)),
            Expanded(child: _preview(l)),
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
                  _ShutterButton(enabled: _state == _CamState.ready && !_busy, busy: _busy, onTap: _shoot),
                  IconButton(
                    tooltip: _torch ? l.captureTorchOff : l.captureTorchOn,
                    iconSize: 32,
                    color: _torch ? Colors.amber : Colors.white,
                    icon: Icon(_torch ? Icons.flashlight_on : Icons.flashlight_off),
                    onPressed: _state == _CamState.ready ? _toggleTorch : null,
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
        return LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth < box.maxHeight ? box.maxWidth * 0.8 : box.maxHeight * 0.8;
            return Stack(
              alignment: Alignment.center,
              children: [
                Center(child: CameraPreview(c)),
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
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                    child: Text(l.captureHint, style: const TextStyle(color: Colors.white, fontSize: 18)),
                  ),
                ),
              ],
            );
          },
        );
    }
  }
}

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
