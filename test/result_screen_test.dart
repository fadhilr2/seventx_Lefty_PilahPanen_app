import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/l10n/app_localizations.dart';
import 'package:flutter_application_1/ui/screens/result_screen.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Decision d, {VoidCallback? onWrong, ValueChanged<bool>? onNext}) => MaterialApp(
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: ResultView(
          decision: d,
          pixels: Uint8List(224 * 224 * 3),
          onNext: onNext ?? (_) {},
          onRetake: () {},
          onWrong: onWrong ?? () {},
        ),
      ),
    );

/// A phone-sized window (411 x 914 logical px), so the whole result fits as on a real phone.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('good shows Bagus', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const Decision(Outcome.good, Outcome.good, true)));
    expect(find.text('Bagus'), findsOneWidget);
    expect(find.text('Sangat mungkin'), findsOneWidget);
    expect(find.text('Rusak'), findsNothing);
    expect(find.text('Salah?'), findsOneWidget);
  });

  testWidgets('damaged shows Rusak', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const Decision(Outcome.damaged, Outcome.damaged, false)));
    expect(find.text('Rusak'), findsOneWidget);
    expect(find.text('Mungkin'), findsOneWidget);
  });

  testWidgets('no berry shows the retake text and no verdict', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const Decision(Outcome.noBerry, null, false)));
    expect(find.text('Ulangi di alas polos dan terang, satu buah, memenuhi bingkai.'), findsOneWidget);
    expect(find.text('Bagus'), findsNothing);
    expect(find.text('Rusak'), findsNothing);
    expect(find.text('Tetap nilai'), findsNothing);
  });

  testWidgets('unsure hides the verdict until "Tetap nilai"', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const Decision(Outcome.unsure, Outcome.damaged, false)));
    expect(find.text('Belum yakin'), findsOneWidget);
    expect(find.text('Rusak'), findsNothing);
    await tester.tap(find.text('Tetap nilai'));
    await tester.pump();
    expect(find.text('Rusak'), findsOneWidget);
  });

  testWidgets('Salah? calls back', (tester) async {
    phone(tester);
    var tapped = false;
    await tester.pumpWidget(host(const Decision(Outcome.good, Outcome.good, true), onWrong: () => tapped = true));
    await tester.tap(find.text('Salah?'));
    expect(tapped, isTrue);
  });

  testWidgets('"Berikutnya" passes whether the verdict was shown', (tester) async {
    phone(tester);
    final got = <bool>[];
    await tester.pumpWidget(host(const Decision(Outcome.good, Outcome.good, true), onNext: got.add));
    await tester.tap(find.text('Berikutnya'));
    expect(got, [true]); // a plain verdict is shown

    await tester.pumpWidget(host(const Decision(Outcome.unsure, Outcome.damaged, false), onNext: got.add));
    await tester.tap(find.text('Berikutnya'));
    expect(got.last, isFalse); // unsure, verdict hidden
    await tester.tap(find.text('Tetap nilai'));
    await tester.pump();
    await tester.tap(find.text('Berikutnya'));
    expect(got.last, isTrue); // after "Tetap nilai"
  });

  testWidgets('busy background shows its hint, and "Tetap nilai" reveals the verdict', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const Decision(Outcome.busyBackground, Outcome.good, false)));
    expect(find.text('Alas tidak polos'), findsOneWidget);
    expect(find.text('Letakkan satu buah di alas polos dan terang (mis. nampan, talenan, atau kertas), lalu foto ulang.'), findsOneWidget);
    expect(find.text('Bagus'), findsNothing);
    await tester.tap(find.text('Tetap nilai'));
    await tester.pump();
    expect(find.text('Bagus'), findsOneWidget);
  });
}
