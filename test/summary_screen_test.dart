import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_application_1/data/settings_store.dart';
import 'package:flutter_application_1/l10n/app_localizations.dart';
import 'package:flutter_application_1/state/session.dart';
import 'package:flutter_application_1/ui/screens/summary_screen.dart';
import 'package:flutter_application_1/ui/widgets/price_sheet.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(SettingsStore store, Session session) => MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsStore>.value(value: store),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: const MaterialApp(
        locale: Locale('id'),
        supportedLocales: [Locale('id')],
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: SummaryScreen(),
      ),
    );

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

/// Store + session with the demo batch: 4 good, 5 damaged, 1 unsure.
Future<(SettingsStore, Session)> demo(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SettingsStore.load();
  final session = Session(store);
  await session.addAll([
    ...List.filled(4, SessionKind.good),
    ...List.filled(5, SessionKind.damaged),
    SessionKind.unsure,
  ]);
  return (store, session);
}

String norm(String s) => s.replaceAll(' ', ' ');

Finder textContaining(String s) => find.byWidgetPredicate((w) => w is Text && norm(w.data ?? '').contains(s));

void main() {
  test('Rp formatting', () {
    expect(norm(formatRp(3150.0000001)), 'Rp 3.150');
    expect(norm(formatRp(13333.33)), 'Rp 13.333');
    expect(formatKg(0.075), '0,075');
  });

  group('price input formatting', () {
    TextEditingValue type(String text, [int? cursor]) => ThousandsFormatter().formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(text: text, selection: TextSelection.collapsed(offset: cursor ?? text.length)));

    test('thousands dots as you type', () {
      expect(type('2').text, '2');
      expect(type('2000').text, '2.000');
      expect(type('20000').text, '20.000');
      expect(type('31.0000').text, '310.000'); // a digit typed after an existing dot
      expect(type('1234567').text, '1.234.567');
      expect(type('').text, '');
      expect(type('007').text, '7');
    });

    test('the cursor stays after the same digit', () {
      // "20.000" with "1" typed after the "2": raw "210.000", cursor after the "1" (offset 2).
      final v = type('210.000', 2);
      expect(v.text, '210.000');
      expect(v.selection.baseOffset, 2);
      // Deleting the "0" before the dot in "20.000": raw "2.000", cursor at 1 -> "2.000", after "2".
      expect(type('2.000', 1).selection.baseOffset, 1);
    });

    test('parse and format round trip', () {
      expect(parseThousands('31.000'), 31000);
      expect(parseThousands(''), isNull);
      expect(formatThousands(20000), '20.000');
      expect(formatThousands(null), '');
    });
  });

  testWidgets('with prices: totals, gain and gain per kg', (tester) async {
    phone(tester);
    final (store, session) =
        await tester.runAsync(() => demo({'price_fresh': 40000, 'price_process': 10000})) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    expect(textContaining('Rp 3.150'), findsOneWidget);
    expect(textContaining('Rp 1.350'), findsOneWidget);
    expect(textContaining('Rp 1.800'), findsOneWidget);
    expect(textContaining('+Rp 13.333 per kg'), findsOneWidget);
    expect(find.text('Bagus: 4'), findsOneWidget);
    expect(find.text('Rusak: 5'), findsOneWidget);
    expect(find.text('Belum yakin: 1'), findsOneWidget);
    expect(find.text('Harga jual per kg'), findsNothing); // no sheet
  });

  testWidgets('no prices: the sheet once, then the "Isi harga" card and no Rp', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(() => demo({})) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    expect(find.text('Harga jual per kg'), findsOneWidget);
    expect(find.text('contoh: 40.000'), findsOneWidget); // a hint, not a value

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Harga jual per kg'), findsNothing);
    expect(store.pricePromptSeen, isTrue);
    expect(find.text('Isi harga jual untuk melihat perkiraan pendapatan.'), findsOneWidget);
    expect(textContaining('Rp '), findsNothing);

    // Opening the summary again: no sheet.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    expect(find.text('Harga jual per kg'), findsNothing);
    expect(find.text('Isi harga'), findsOneWidget);
  });

  testWidgets('the assumptions line, and "Ubah" edits prices and weight from the summary', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(
            () => demo({'price_fresh': 40000, 'price_process': 10000, 'price_prompt_seen': true}))
        as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    expect(textContaining('Harga segar Rp 40.000/kg · olahan Rp 10.000/kg · 15 g/buah'), findsOneWidget);

    await tester.ensureVisible(find.text('Ubah')); // below the fold since the design pass
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    expect(find.text('40.000'), findsOneWidget); // the sheet opens with the current values
    expect(find.text('Batal'), findsOneWidget); // editing, not the first-time prompt
    expect(find.text('Lewati'), findsNothing);
    await tester.enterText(find.byKey(const Key('gramsPerBerry')), '20');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(store.gramsPerBerry, 20);
    expect(textContaining('· 20 g/buah'), findsOneWidget);
    // 4 good, 5 damaged at 20 g: 0.08 x 40.000 + 0.1 x 10.000 = 4.200.
    expect(textContaining('Rp 4.200'), findsOneWidget);
  });

  testWidgets('the pencil icon opens the same sheet', (tester) async {
    phone(tester);
    final (store, session) =
        await tester.runAsync(() => demo({'price_prompt_seen': true})) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    expect(find.text('Harga jual per kg'), findsNothing);
    await tester.tap(find.byTooltip('Ubah harga dan berat'));
    await tester.pumpAndSettle();
    expect(find.text('Harga jual per kg'), findsOneWidget);
  });

  testWidgets('entering prices in the sheet shows the Rp', (tester) async {
    phone(tester);
    final (store, session) = await tester.runAsync(() => demo({})) as (SettingsStore, Session);
    await tester.pumpWidget(host(store, session));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('priceFresh')), '40000');
    await tester.enterText(find.byKey(const Key('priceProcess')), '10.000'); // typed with the dot
    await tester.pump();
    expect(find.text('40.000'), findsOneWidget); // shown with the thousands dot
    expect(find.text('10.000'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(store.priceFresh, 40000);
    expect(store.priceProcess, 10000);
    expect(textContaining('Rp 3.150'), findsOneWidget);
  });
}
