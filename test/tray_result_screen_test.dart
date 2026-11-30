// Tray result (plans/phase4_steps3-4.md, step 4d): a hand-made TrayResult shows the right counts and
// share, "Tambah ke sesi" adds its tally once, and the no-berry and too-dark states.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/decision.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_application_1/core/tray/tray_grader.dart';
import 'package:flutter_application_1/core/tray/yolo_decode.dart';
import 'package:flutter_application_1/data/settings_store.dart';
import 'package:flutter_application_1/state/session.dart';
import 'package:flutter_application_1/ui/screens/result_screen.dart';
import 'package:flutter_application_1/ui/screens/tray_result_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen_test.dart' show host, phone, narrow, textContaining;

final _png = Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 30)..clear(img.ColorRgb8(200, 200, 200))));

TrayBerry _berry(double p, double cx, double cy) => TrayBerry(
      Detection(cx - 0.05, cy - 0.05, cx + 0.05, cy + 0.05, 0.9),
      const [0, 0, 10, 10],
      p,
      decideTrayBox(p, 0.2611, DecisionConfig.standard),
      Uint8List(224 * 224 * 3),
    );

/// 3 good, 1 damaged, 1 unsure.
TrayResult _five({bool tooDark = false}) => TrayResult(
      photoWidth: 1600,
      photoHeight: 1200,
      tooDark: tooDark,
      berries: orderBerries([
        _berry(0.01, 0.2, 0.2),
        _berry(0.05, 0.5, 0.2),
        _berry(0.10, 0.8, 0.2),
        _berry(0.95, 0.3, 0.7),
        _berry(0.30, 0.7, 0.7),
      ]),
    );

Future<(SettingsStore, Session)> _setup() async {
  SharedPreferences.setMockInitialValues({});
  final store = await SettingsStore.load();
  return (store, Session(store));
}

Widget _view(TrayResult r) => Scaffold(body: TrayResultView(bytes: _png, result: r, onRetake: () {}));

void main() {
  testWidgets('5 berries: count, breakdown and share', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, _view(_five())));
    await tester.pump();
    expect(find.text('5 stroberi'), findsOneWidget);
    expect(textContaining('3 bagus · 1 rusak · 1 belum yakin'), findsOneWidget);
    expect(find.text('25% rusak'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(textContaining('Foto agak gelap'), findsNothing);
  });

  testWidgets('"Tambah ke sesi" adds the tally once', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, _view(_five())));
    await tester.pump();
    await tester.tap(find.text('Tambah ke sesi'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
    expect(session.tally, const Tally(good: 3, damaged: 1, unsure: 1));
    expect(find.text('Sudah ditambahkan'), findsOneWidget);
    expect(find.text('Tambah ke sesi'), findsNothing);
    final button = tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.text('Sudah ditambahkan'), matching: find.bySubtype<ButtonStyleButton>()));
    expect(button.onPressed, isNull);
  });

  testWidgets('no berries: the no-berry card and only "Foto lagi"', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    const r = TrayResult(photoWidth: 1600, photoHeight: 1200, tooDark: false, berries: []);
    await tester.pumpWidget(host(store, session, _view(r)));
    await tester.pump();
    expect(find.text('Tidak ada stroberi ditemukan'), findsOneWidget);
    expect(find.text('Foto lagi'), findsOneWidget);
    expect(find.text('Tambah ke sesi'), findsNothing);
  });

  testWidgets('too dark: the banner', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, _view(_five(tooDark: true))));
    await tester.pump();
    expect(textContaining('Foto agak gelap'), findsOneWidget);
  });

  testWidgets('tapping a box opens its sheet', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    final r = _five();
    await tester.pumpWidget(host(store, session, _view(r)));
    await tester.pump();
    // The damaged berry, centred at (0.3, 0.7) of the photo.
    final photo = tester.getRect(find.byType(AspectRatio));
    await tester.tapAt(Offset(photo.left + 0.3 * photo.width, photo.top + 0.7 * photo.height));
    await tester.pumpAndSettle();
    final n = r.berries.firstWhere((b) => b.p == 0.95).number;
    expect(find.text('Buah $n'), findsOneWidget);
    expect(find.text('Rusak'), findsOneWidget);
    expect(find.text('Sangat mungkin'), findsOneWidget);
  });

  testWidgets('no overflow on a 360 x 640 phone', (tester) async {
    narrow(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, _view(_five(tooDark: true))));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('"Coba mode Nampan" on a single result', () {
    Widget result(Decision d, {VoidCallback? onTryTray}) => Scaffold(
          body: ResultView(
            decision: d,
            pixels: Uint8List(224 * 224 * 3),
            onNext: (_) {},
            onRetake: () {},
            onWrong: () {},
            onTryTray: onTryTray,
          ),
        );
    const busy = Decision(Outcome.busyBackground, Outcome.damaged, false);

    testWidgets('shown for a busy background, and it calls back', (tester) async {
      phone(tester);
      final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
      var tapped = 0;
      await tester.pumpWidget(host(store, session, result(busy, onTryTray: () => tapped++)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coba mode Nampan'));
      expect(tapped, 1);
    });

    testWidgets('not shown without the callback (no detector, or a batch result)', (tester) async {
      phone(tester);
      final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
      await tester.pumpWidget(host(store, session, result(busy)));
      await tester.pumpAndSettle();
      expect(find.text('Coba mode Nampan'), findsNothing);
    });

    for (final d in const [
      Decision(Outcome.good, Outcome.good, false),
      Decision(Outcome.unsure, Outcome.good, false),
      Decision(Outcome.noBerry, null, false),
    ]) {
      testWidgets('not shown for ${d.outcome.name}', (tester) async {
        phone(tester);
        final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
        await tester.pumpWidget(host(store, session, result(d, onTryTray: () {})));
        await tester.pumpAndSettle();
        expect(find.text('Coba mode Nampan'), findsNothing);
      });
    }

    testWidgets('no overflow on a 360 x 640 phone', (tester) async {
      narrow(tester);
      final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
      await tester.pumpWidget(host(store, session, result(busy, onTryTray: () {})));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('TrayResultScreen(precomputed:) shows the result without grading (no AppServices)', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(_setup) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session, TrayResultScreen(bytes: _png, precomputed: _five())));
    await tester.pump();
    expect(find.text('Hasil nampan'), findsOneWidget);
    expect(find.text('5 stroberi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
