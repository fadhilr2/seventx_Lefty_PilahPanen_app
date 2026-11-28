import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_application_1/data/correction_log.dart';
import 'package:flutter_test/flutter_test.dart';

CorrectionEntry entry(String label, DateTime t) => CorrectionEntry(
      time: t,
      source: 'gallery',
      decodeMode: 'C',
      width: 1200,
      height: 1600,
      box: [1, 2, 3, 4],
      p: 0.9,
      threshold: 0.2611,
      appOutcome: 'damaged',
      appVerdict: 'damaged',
      userLabel: label,
      modelVersion: '2026-11-27',
      quality: {'mean_luma': 150.0, 'sharpness': 500.0},
    );

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('corr_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('two corrections: 2 JSON lines, 2 photos, zip with 3 files', () async {
    final log = CorrectionLog(Directory('${tmp.path}/corrections'));
    expect(await log.count(), 0);
    expect(await log.exportZip(tmp), isNull);

    final t = DateTime(2026, 11, 28, 10, 0, 0);
    final a = await log.add(Uint8List.fromList([1, 2, 3]), entry('good', t));
    final b = await log.add(Uint8List.fromList([4, 5]), entry('not_strawberry', t)); // same time: unique name
    expect(a, isNot(b));
    expect(await log.count(), 2);

    final lines = File('${log.root.path}/log.jsonl').readAsLinesSync();
    expect(lines, hasLength(2));
    final first = jsonDecode(lines[0]) as Map<String, dynamic>;
    expect(first['file'], a);
    expect(first['user_label'], 'good');
    expect(first['p_damaged'], 0.9);
    expect(first['model_version'], '2026-11-27');
    expect((jsonDecode(lines[1]) as Map)['user_label'], 'not_strawberry');

    final zip = (await log.exportZip(tmp))!;
    final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync());
    expect(archive.map((f) => f.name).toSet(), {CorrectionLog.logName, a, b});
    expect(archive.findFile(a)!.content, [1, 2, 3]);

    await log.clear();
    expect(await log.count(), 0);
  });
}
