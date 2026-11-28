import 'package:flutter_application_1/core/revenue.dart';
import 'package:flutter_application_1/data/settings_store.dart';
import 'package:flutter_application_1/state/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('defaults: no prices, 15 g, empty session, prompt not seen', () async {
    final s = await SettingsStore.load();
    expect(s.priceFresh, isNull);
    expect(s.priceProcess, isNull);
    expect(s.hasPrices, isFalse);
    expect(s.gramsPerBerry, 15);
    expect(s.pricePromptSeen, isFalse);
    expect(s.sessionTally, Tally.empty);
  });

  test('add, addAll, reset, and the counts survive a fresh load', () async {
    final store = await SettingsStore.load();
    final session = Session(store);
    var notified = 0;
    session.addListener(() => notified++);

    await session.add(SessionKind.good);
    await session.addAll([SessionKind.damaged, SessionKind.damaged, SessionKind.unsure]);
    expect(session.tally, const Tally(good: 1, damaged: 2, unsure: 1));
    expect(notified, 2);

    // As after closing and reopening the app.
    final again = Session(await SettingsStore.load());
    expect(again.tally, const Tally(good: 1, damaged: 2, unsure: 1));

    await again.reset();
    expect(Session(await SettingsStore.load()).tally, Tally.empty);
  });

  test('prices and weight are saved; empty or zero clears a price', () async {
    final s = await SettingsStore.load();
    await s.setPrices(fresh: 40000, process: 10000);
    await s.setGramsPerBerry(20);
    await s.setPricePromptSeen();
    final again = await SettingsStore.load();
    expect([again.priceFresh, again.priceProcess, again.gramsPerBerry], [40000, 10000, 20]);
    expect(again.pricePromptSeen, isTrue);

    await again.setPrices(fresh: null, process: 0);
    expect(again.priceFresh, isNull);
    expect(again.priceProcess, isNull);
  });
}
