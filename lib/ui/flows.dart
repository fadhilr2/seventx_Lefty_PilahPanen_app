/// Shared navigation: open the camera, pick from the gallery, show a result.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'screens/capture_screen.dart';
import 'screens/result_screen.dart';

enum PhotoSource { camera, gallery }

Future<void> openCamera(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CaptureScreen()));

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
