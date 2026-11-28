/// The running tally of graded berries, saved on the phone until "Sesi baru".
library;

import 'package:flutter/foundation.dart';

import '../core/revenue.dart';
import '../data/settings_store.dart';

class Session extends ChangeNotifier {
  final SettingsStore _store;
  Tally _tally;

  Session(this._store) : _tally = _store.sessionTally;

  Tally get tally => _tally;

  Future<void> add(SessionKind kind) => _set(_tally.plus(kind));
  Future<void> addAll(Iterable<SessionKind> kinds) => _set(_tally + Tally.of(kinds));
  Future<void> reset() => _set(Tally.empty);

  Future<void> _set(Tally t) async {
    _tally = t;
    notifyListeners();
    await _store.setSessionTally(t);
  }
}
