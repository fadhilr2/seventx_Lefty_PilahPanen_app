/// Compile-time feature flags.
library;

/// Live camera mode (plans/phase3.md): the "Foto | Langsung" toggle on the camera screen.
/// The kill switch: build with `--dart-define=LIVE_MODE=false` to leave it out, or flip the default
/// if live mode isn't stable on the phone.
const liveModeEnabled = bool.fromEnvironment('LIVE_MODE', defaultValue: true);

/// Tray mode's framing aid (plans/mode_switch.md): live detector boxes and a berry count while
/// aiming in Nampan mode. Build with `--dart-define=TRAY_LIVE=false` to leave it out: Nampan is then
/// a plain still-photo mode.
const trayLiveEnabled = bool.fromEnvironment('TRAY_LIVE', defaultValue: true);

/// Nampan's live preview grades the berries when it finds at most this many (plans/tray_live_grade.md):
/// each one costs ~0.2 s per update. More: white boxes only. `--dart-define=TRAY_LIVE_MAX=0` never
/// grades live.
const trayLiveMaxGraded = int.fromEnvironment('TRAY_LIVE_MAX', defaultValue: 6);
