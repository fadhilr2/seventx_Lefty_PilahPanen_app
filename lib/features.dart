/// Compile-time feature flags.
library;

/// Live camera mode (plans/phase3.md): the "Foto | Langsung" toggle on the camera screen.
/// The kill switch: build with `--dart-define=LIVE_MODE=false` to leave it out, or flip the default
/// if live mode isn't stable on the phone.
const liveModeEnabled = bool.fromEnvironment('LIVE_MODE', defaultValue: true);
