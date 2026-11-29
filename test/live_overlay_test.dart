// Live mode (plans/phase3.md): the verdict chip over the preview.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/model/grader.dart';
import 'package:flutter_application_1/core/quality.dart';
import 'package:flutter_application_1/l10n/app_localizations.dart';
import 'package:flutter_application_1/ui/widgets/live_overlay.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

GradeResult result(Decision d) =>
    GradeResult(0.1, [0, 0, 10, 10], Uint8List(0), const QualityReport(150, 500), d, 0, 0,
        imageWidth: 100, imageHeight: 100);

Widget host(GradeResult? stable) => MaterialApp(
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Center(child: LiveChip(stable: stable)),
      ),
    );

void main() {
  testWidgets('nothing stable: aim at one berry', (tester) async {
    await tester.pumpWidget(host(null));
    expect(find.text('Arahkan ke satu buah'), findsOneWidget);
  });

  testWidgets('no berry: aim at one berry', (tester) async {
    await tester.pumpWidget(host(result(const Decision(Outcome.noBerry, null, false))));
    expect(find.text('Arahkan ke satu buah'), findsOneWidget);
  });

  testWidgets('good: Bagus with the confidence word', (tester) async {
    await tester.pumpWidget(host(result(const Decision(Outcome.good, Outcome.good, true))));
    expect(find.text('Bagus'), findsOneWidget);
    expect(find.text('Sangat mungkin'), findsOneWidget);
  });

  testWidgets('damaged: Rusak', (tester) async {
    await tester.pumpWidget(host(result(const Decision(Outcome.damaged, Outcome.damaged, false))));
    expect(find.text('Rusak'), findsOneWidget);
    expect(find.text('Mungkin'), findsOneWidget);
  });

  testWidgets('unsure and too dark show the outcome title, not the verdict', (tester) async {
    await tester.pumpWidget(host(result(const Decision(Outcome.unsure, Outcome.good, false))));
    expect(find.text('Belum yakin'), findsOneWidget);
    expect(find.text('Bagus'), findsNothing);
    await tester.pumpWidget(host(result(const Decision(Outcome.tooDark, Outcome.damaged, false))));
    expect(find.text('Foto terlalu gelap'), findsOneWidget);
    expect(find.text('Rusak'), findsNothing);
  });

  test('the box painter repaints only for a new result', () {
    final a = result(const Decision(Outcome.good, Outcome.good, true));
    expect(LiveBoxPainter(a).shouldRepaint(LiveBoxPainter(a)), isFalse);
    expect(LiveBoxPainter(a).shouldRepaint(LiveBoxPainter(null)), isTrue);
  });
}
