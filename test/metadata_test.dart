// metadata.json parsing, with and without the `gate` block that notebook 04 adds.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_application_1/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shape of notebook 04's gate block (values from its 2026-11-28 run).
Map<String, dynamic> gateBlock(Map<String, dynamic> input) => {
      'file': 'gate.tflite',
      'architecture': 'MobileNetV3-Small',
      'weights': 'imagenet (stock, no training)',
      'tflite_variant': 'float16',
      'input': input,
      'output': {'shape': [1, 1], 'meaning': 'gate score'},
      'score': {
        'name': 's2',
        'classes': [949, 962],
        'class_names': ['strawberry', 'meat_loaf'],
        'rule': 'strawberry if score >= threshold',
      },
      'threshold': {'value': 0.0541, 'rule': '...'},
    };

void main() {
  final base = jsonDecode(File('export/metadata.json').readAsStringSync()) as Map<String, dynamic>;

  test('an export without a gate block parses, with gate == null', () {
    final j = Map<String, dynamic>.from(base)..remove('gate');
    expect(ModelMetadata.fromJson(j).gate, isNull);
  });

  test('the gate block parses', () {
    final j = Map<String, dynamic>.from(base)..['gate'] = gateBlock(base['input'] as Map<String, dynamic>);
    final g = ModelMetadata.fromJson(j).gate!;
    expect(g.file, 'gate.tflite');
    expect(g.inputShape, [1, 224, 224, 3]);
    expect(g.outputShape, [1, 1]);
    expect(g.threshold, 0.0541);
    expect(g.classNames, ['strawberry', 'meat_loaf']);
    expect(g.accepts(0.0541), isTrue);
    expect(g.accepts(0.0540), isFalse);
  });

  test('a gate with a different input contract is refused', () {
    final input = Map<String, dynamic>.from(base['input'] as Map)..['range'] = [0, 1];
    final j = Map<String, dynamic>.from(base)..['gate'] = gateBlock(input);
    expect(() => ModelMetadata.fromJson(j), throwsFormatException);
  });

  // The detector block (notebook 06 STEP 'export'): tray mode. Without it, tray mode is hidden.
  test('an export without a detector block parses, with detector == null', () {
    final j = Map<String, dynamic>.from(base)..remove('detector');
    expect(ModelMetadata.fromJson(j).detector, isNull);
  });

  test('the shipped detector block parses', () {
    final d = ModelMetadata.fromJson(base).detector!;
    expect(d.file, 'strawberry_detector.tflite');
    expect(d.layout, 'NCHW');
    expect(d.inputShape, [1, 3, 640, 640]);
    expect(d.outputShape, [1, 5, 8400]);
    expect(d.anchors, 8400);
    expect([d.size, d.padValue], [640, 114]);
    expect(d.coordsNormalised, isTrue);
    expect([d.conf, d.nmsIou, d.maxDet], [0.45, 0.7, 300]);
    expect([d.cropMargin, d.appLongSide], [0.15, 1600]);
  });

  test('a detector whose input shape does not match its layout is refused', () {
    final det = jsonDecode(jsonEncode(base['detector'])) as Map<String, dynamic>;
    (det['input'] as Map)['shape'] = [1, 640, 640, 3]; // NHWC shape, but layout says NCHW
    final j = Map<String, dynamic>.from(base)..['detector'] = det;
    expect(() => ModelMetadata.fromJson(j), throwsFormatException);
  });

  test('a detector fed 0-255 (like the grader) is refused: it expects RGB / 255', () {
    final det = jsonDecode(jsonEncode(base['detector'])) as Map<String, dynamic>;
    (det['input'] as Map)['range'] = [0, 255];
    final j = Map<String, dynamic>.from(base)..['detector'] = det;
    expect(() => ModelMetadata.fromJson(j), throwsFormatException);
  });
}
