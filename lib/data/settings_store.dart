/// Small persistent settings (shared_preferences). Phase 2 adds berry weight and prices.
library;

import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  static const _kOnboardingSeen = 'onboarding_seen';

  final SharedPreferences _prefs;
  SettingsStore(this._prefs);

  static Future<SettingsStore> load() async => SettingsStore(await SharedPreferences.getInstance());

  bool get onboardingSeen => _prefs.getBool(_kOnboardingSeen) ?? false;
  Future<void> setOnboardingSeen() => _prefs.setBool(_kOnboardingSeen, true);
}
