/// Small persistent settings (shared_preferences): onboarding, berry weight, prices, the session.
/// A ChangeNotifier, so the summary and settings screens update when a value changes.
library;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/revenue.dart';

class SettingsStore extends ChangeNotifier {
  static const _kOnboardingSeen = 'onboarding_seen';
  static const _kGrams = 'grams_per_berry';
  static const _kPriceFresh = 'price_fresh';
  static const _kPriceProcess = 'price_process';
  static const _kPricePromptSeen = 'price_prompt_seen';
  static const _kGood = 'session_good', _kDamaged = 'session_damaged', _kUnsure = 'session_unsure';

  /// A physical estimate, not a price: an average strawberry weighs roughly 10-20 g.
  static const defaultGramsPerBerry = 15.0;

  final SharedPreferences _prefs;
  SettingsStore(this._prefs);

  static Future<SettingsStore> load() async => SettingsStore(await SharedPreferences.getInstance());

  bool get onboardingSeen => _prefs.getBool(_kOnboardingSeen) ?? false;
  Future<void> setOnboardingSeen() => _prefs.setBool(_kOnboardingSeen, true);

  double get gramsPerBerry => _prefs.getDouble(_kGrams) ?? defaultGramsPerBerry;
  Future<void> setGramsPerBerry(double g) async {
    await _prefs.setDouble(_kGrams, g);
    notifyListeners();
  }

  /// Rp per kg; null until the farmer enters it (the app ships no prices).
  int? get priceFresh => _prefs.getInt(_kPriceFresh);
  int? get priceProcess => _prefs.getInt(_kPriceProcess);
  bool get hasPrices => priceFresh != null && priceProcess != null;

  /// Null or <= 0 clears a price.
  Future<void> setPrices({required int? fresh, required int? process}) async {
    Future<void> put(String k, int? v) async {
      if (v == null || v <= 0) {
        await _prefs.remove(k);
      } else {
        await _prefs.setInt(k, v);
      }
    }

    await put(_kPriceFresh, fresh);
    await put(_kPriceProcess, process);
    notifyListeners();
  }

  /// The first-time price sheet was shown (saved or skipped).
  bool get pricePromptSeen => _prefs.getBool(_kPricePromptSeen) ?? false;
  Future<void> setPricePromptSeen() => _prefs.setBool(_kPricePromptSeen, true);

  Tally get sessionTally => Tally(
        good: _prefs.getInt(_kGood) ?? 0,
        damaged: _prefs.getInt(_kDamaged) ?? 0,
        unsure: _prefs.getInt(_kUnsure) ?? 0,
      );
  Future<void> setSessionTally(Tally t) async {
    await _prefs.setInt(_kGood, t.good);
    await _prefs.setInt(_kDamaged, t.damaged);
    await _prefs.setInt(_kUnsure, t.unsure);
  }
}
