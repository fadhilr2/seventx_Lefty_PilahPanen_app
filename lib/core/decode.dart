/// JPEG -> upright RgbImage. Two decoders, compared on the phone by the self-test (Phase 0):
/// - [decodeWithImagePkg]: the `image` package, pure Dart. Works in isolates and in `flutter test`.
/// - [decodeWithUi]: Flutter's engine codec (dart:ui). Faster, and it can decode at a reduced size.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'preprocess/pillow_ops.dart';

/// Decodes with the `image` package and applies the EXIF orientation.
RgbImage decodeWithImagePkg(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Could not decode image');
  var upright = img.bakeOrientation(decoded);
  if (upright.numChannels != 3 || upright.format != img.Format.uint8) {
    upright = upright.convert(format: img.Format.uint8, numChannels: 3);
  }
  final rgb = upright.getBytes(order: img.ChannelOrder.rgb);
  return RgbImage(upright.width, upright.height, Uint8List.fromList(rgb));
}

/// Decodes with dart:ui (EXIF orientation applied by the engine). With [maxSide], the longer
/// side is shrunk to at most that many pixels by the engine (not Pillow-exact). Main isolate only.
Future<RgbImage> decodeWithUi(Uint8List bytes, {int? maxSide}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      if (maxSide == null || (w <= maxSide && h <= maxSide)) return ui.TargetImageSize();
      return w >= h ? ui.TargetImageSize(width: maxSide) : ui.TargetImageSize(height: maxSide);
    },
  );
  final frame = await codec.getNextFrame();
  final image = frame.image;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw const FormatException('Could not read decoded pixels');
    final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final n = image.width * image.height;
    final rgb = Uint8List(n * 3);
    for (var i = 0, j = 0; i < n; i++, j += 4) {
      rgb[3 * i] = rgba[j];
      rgb[3 * i + 1] = rgba[j + 1];
      rgb[3 * i + 2] = rgba[j + 2];
    }
    return RgbImage(image.width, image.height, rgb);
  } finally {
    image.dispose();
    codec.dispose();
  }
}
