// Design pass (plans/design.md): the home screen's session card and actions, and no overflow on
// a narrow phone (home, result, summary). A layout overflow fails a widget test on its own.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_application_1/data/settings_store.dart';
import 'package:flutter_application_1/l10n/app_localizations.dart';
import 'package:flutter_application_1/state/session.dart';
import 'package:flutter_application_1/ui/screens/home_screen.dart';
import 'package:flutter_application_1/ui/screens/result_screen.dart';
import 'package:flutter_application_1/ui/screens/summary_screen.dart';
import 'package:flutter_application_1/ui/theme.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(SettingsStore store, Session session, Widget home) => MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsStore>.value(value: store),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );

/// A 411 x 914 dp phone (as the other widget tests).
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

/// A small 360 x 640 dp phone.
void narrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Store + session: 4 good, 5 damaged, 1 unsure (when [filled]).
Future<(SettingsStore, Session)> setup(Map<String, Object> prefs, {bool filled = true}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SettingsStore.load();
  final session = Session(store);
  if (filled) {
    await session.addAll([
      ...List.filled(4, SessionKind.good),
      ...List.filled(5, SessionKind.damaged),
      SessionKind.unsure,
    ]);
  }
  return (store, session);
}

String norm(String s) => s.replaceAll(' ', ' ');
Finder textContaining(String s) => find.byWidgetPredicate((w) => w is Text && norm(w.data ?? '').contains(s));

const prices = {'price_fresh': 40000, 'price_process': 10000, 'price_prompt_seen': true};

void main() {
  testWidgets('an empty session says so, and the three actions are there', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(() => setup({}, filled: false)) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, const HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('PilahPanen'), findsOneWidget);
    expect(find.text('Sesi ini'), findsOneWidget);
    expect(find.text('Belum ada buah dinilai.'), findsOneWidget);
    expect(find.text('Foto'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('Banyak foto'), findsOneWidget);
  });

  testWidgets('no Nampan tile on home: tray mode is on the camera switch', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(() => setup({}, filled: false)) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, const HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Nampan'), findsNothing);
  });

  testWidgets('a session shows its counts, kg and the gain from sorting', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(() => setup(prices)) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, const HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Belum ada buah dinilai.'), findsNothing);
    expect(textContaining('0,135 kg'), findsOneWidget); // 9 graded x 15 g
    expect(textContaining('+Rp 1.800 karena disortir'), findsOneWidget);
  });

  testWidgets('without prices there is no Rp on the card', (tester) async {
    phone(tester);
    final (store, session) =
        await tester.runAsync(() => setup({'price_prompt_seen': true})) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, const HomeScreen()));
    await tester.pumpAndSettle();
    expect(textContaining('karena disortir'), findsNothing);
  });

  group('no overflow on a 360 x 640 phone', () {
    testWidgets('home', (tester) async {
      narrow(tester);
      final (store, session) = await tester.runAsync(() => setup(prices)) as (SettingsStore, Session);
      await tester.pumpWidget(host(store, session, const HomeScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final d in const [
      Decision(Outcome.good, Outcome.good, true),
      Decision(Outcome.damaged, Outcome.damaged, false),
      Decision(Outcome.busyBackground, Outcome.good, false),
    ]) {
      testWidgets('result: ${d.outcome.name}', (tester) async {
        narrow(tester);
        final (store, session) = await tester.runAsync(() => setup({})) as (SettingsStore, Session);
        await tester.pumpWidget(host(
          store,
          session,
          Scaffold(
            body: ResultView(
              decision: d,
              pixels: Uint8List(224 * 224 * 3),
              onNext: (_) {},
              onRetake: () {},
              onWrong: () {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('summary', (tester) async {
      narrow(tester);
      final (store, session) = await tester.runAsync(() => setup(prices)) as (SettingsStore, Session);
      await tester.pumpWidget(host(store, session, const SummaryScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
