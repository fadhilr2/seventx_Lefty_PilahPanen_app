/// A live frame as an upright JPEG, for "Salah?" in live mode (the correction log keeps photos as
/// JPEG). Pure Dart: run it in Isolate.run.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'yuv.dart';

Uint8List frameToJpeg(LiveFrame frame, int rotation, {int quality = 90}) {
  final rgb = yuvToRgb(frame, rotation: rotation);
  final image = img.Image.fromBytes(width: rgb.width, height: rgb.height, bytes: rgb.px.buffer, numChannels: 3);
  return img.encodeJpg(image, quality: quality);
}
