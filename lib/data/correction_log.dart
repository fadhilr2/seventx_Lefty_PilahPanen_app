/// "Salah?" corrections: a copy of the original photo plus one JSON line per correction, in
///   `root/<timestamp>.jpg` and `root/log.jsonl`.
/// exportZip() packs both for sharing. Pure Dart (dart:io), so tests can use a temp folder.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

class CorrectionEntry {
  final DateTime time;
  final String source; // PhotoSource.name: 'camera', 'gallery', 'batch' or 'live'
  final String decodeMode;
  final int width, height;
  final List<int>? box;
  final double? p;
  final double threshold;
  final String appOutcome; // Decision.outcome.name
  final String? appVerdict; // Decision.verdict?.name
  final String userLabel; // 'good', 'damaged' or 'not_strawberry'
  final String modelVersion;
  final Map<String, double> quality;

  const CorrectionEntry({
    required this.time,
    required this.source,
    required this.decodeMode,
    required this.width,
    required this.height,
    required this.box,
    required this.p,
    required this.threshold,
    required this.appOutcome,
    required this.appVerdict,
    required this.userLabel,
    required this.modelVersion,
    required this.quality,
  });

  Map<String, dynamic> toJson(String file) => {
        'time': time.toIso8601String(),
        'file': file,
        'source': source,
        'decode_mode': decodeMode,
        'width': width,
        'height': height,
        'box': box,
        'p_damaged': p,
        'threshold': threshold,
        'app_outcome': appOutcome,
        'app_verdict': appVerdict,
        'user_label': userLabel,
        'model_version': modelVersion,
        'quality': quality,
      };
}

class CorrectionLog {
  static const logName = 'log.jsonl';

  final Directory root;
  CorrectionLog(this.root);

  File get _log => File('${root.path}/$logName');

  /// Saves the original photo bytes and appends the entry. Returns the photo file name.
  Future<String> add(Uint8List jpegBytes, CorrectionEntry e) async {
    await root.create(recursive: true);
    final stamp = e.time.toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    var name = '$stamp.jpg';
    for (var i = 2; File('${root.path}/$name').existsSync(); i++) {
      name = '${stamp}_$i.jpg';
    }
    await File('${root.path}/$name').writeAsBytes(jpegBytes, flush: true);
    await _log.writeAsString('${jsonEncode(e.toJson(name))}\n', mode: FileMode.append, flush: true);
    return name;
  }

  Future<int> count() async {
    if (!await _log.exists()) return 0;
    return (await _log.readAsLines()).where((l) => l.trim().isNotEmpty).length;
  }

  /// Zips log.jsonl and the photos into [outDir]/koreksi_<time>.zip. Null when there is nothing.
  Future<File?> exportZip(Directory outDir) async {
    if (await count() == 0) return null;
    final rootPath = root.path, outPath = outDir.path;
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final path = await Isolate.run(() {
      final archive = Archive();
      final files = Directory(rootPath).listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final f in files) {
        archive.add(ArchiveFile.bytes(f.uri.pathSegments.last, f.readAsBytesSync()));
      }
      final out = File('$outPath/koreksi_$stamp.zip');
      out.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
      return out.path;
    });
    return File(path);
  }

  Future<void> clear() async {
    if (await root.exists()) await root.delete(recursive: true);
  }
}
