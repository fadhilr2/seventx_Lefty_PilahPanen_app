/// Shared navigation: open the camera, pick from the gallery (one or many), show a result.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'screens/batch_screen.dart';
import 'screens/capture_screen.dart';
import 'screens/result_screen.dart';
import 'screens/summary_screen.dart';
import 'screens/tray_result_screen.dart';

enum PhotoSource { camera, gallery, batch, live, tray }

/// The camera, starting in [mode] (Nampan, Satu or Foto: plans/mode_switch.md, plans/foto_auto.md).
Future<void> openCamera(BuildContext context, {CaptureMode mode = CaptureMode.photo}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CaptureScreen(mode: mode)));

/// Picks one photo, as is (no re-encoding: no imageQuality or maxWidth), and shows its result.
Future<void> openGallery(BuildContext context) async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null || !context.mounted) return;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return;
  await showResult(context, bytes, PhotoSource.gallery);
}

Future<void> showResult(BuildContext context, Uint8List bytes, PhotoSource source) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResultScreen(bytes: bytes, source: source)));

/// Most photos one batch grades (each takes ~0.5 s on the phone).
const batchLimit = 30;

/// Picks up to [batchLimit] photos, as is, and grades them as a batch.
Future<void> openBatch(BuildContext context) async {
  final files = await ImagePicker().pickMultiImage(limit: batchLimit);
  if (files.isEmpty || !context.mounted) return;
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => BatchScreen(files: files.take(batchLimit).toList())));
}

/// Picks one tray photo, as is, and shows its tray result.
Future<void> openTrayGallery(BuildContext context) async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null || !context.mounted) return;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return;
  await showTrayResult(context, bytes);
}

Future<void> showTrayResult(BuildContext context, Uint8List bytes) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TrayResultScreen(bytes: bytes)));

Future<void> openSummary(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SummaryScreen()));
