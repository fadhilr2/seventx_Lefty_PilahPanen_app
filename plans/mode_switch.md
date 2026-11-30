# One camera screen for single berry and tray (mode switch)

**Status:** implemented 2026-11-30 (results at the end). Phone check (B) pending. Follows Phase 4 (`phase4.md`); comes before Phase 5.

## Context
Tray mode works on the phone (Phase 4, 2026-11-30), but it has its own entry point: the Nampan tile on home opens `CaptureScreen(tray: true)`. The user wants single-berry and tray mode on **one screen**. Detecting the mode automatically was rejected: it would put the detector, which misses some fresh berries, in front of single mode, the best-tested path, and add ~0.5 s to every photo.

**Live tray mode, as a framing aid (the user chose it):** in Nampan mode, the preview shows the detector's boxes and a berry count while you aim (detection only, ~2 updates/s). The shutter grades the still photo as now. Live *grading* per berry is out: ~4 s per frame for an 18-berry tray. The aim is the problem from the tray test: berries were found only when the camera was close, and the live boxes show that before the shot.

Otherwise this is kept small: the camera screen, a few strings and one button on a result.

## Changes

### 1. Camera mode switch: `lib/ui/screens/capture_screen.dart`
- Replace `bool _live` and the `tray` flag with `enum CaptureMode { single, tray, live }`. `CaptureScreen({this.mode = CaptureMode.single})` sets the starting mode.
- **One `SegmentedButton<CaptureMode>`** replaces the "Foto | Langsung" toggle: **Satu | Nampan | Langsung**.
  - Nampan is shown only when `context.read<AppServices>().grader.hasDetector`. Langsung is shown only with `liveModeEnabled`. If only Satu is left, there's no switch.
  - Switching to or from Langsung starts or stops the stream (the existing `_setLive` logic, keyed on the mode).
  - It must fit a 360 dp phone: short labels, and icons only if they fit.
- **Per mode:**
  - Satu: the square guide and `captureHint`; the shot goes to `showResult`.
  - Nampan: the full-frame border and `captureTrayHint`; the shot goes to `showTrayResult`.
  - Langsung: as today.
- The gallery button follows the mode: `openGallery` for Satu, `openTrayGallery` for Nampan.

### 2. Home and navigation
- `home_screen.dart`: remove the Nampan tile and the `trayEnabled` parameter. Home goes back to Foto + Galeri / Banyak foto.
- `flows.dart`: `openCamera(context, {CaptureMode mode = CaptureMode.single})`. Remove `openTray`, and keep `openTrayGallery` and `showTrayResult`.

### 3. "Coba mode Nampan" on a busy-background result
- A single photo of a pile gets `busyBackground` ("Latar belakang ramai"). On that result, a `TextButton` "Coba mode Nampan" grades **the same photo** in tray mode: `Navigator.pushReplacement` → `TrayResultScreen(bytes: …)`. No reshoot is needed.
- `ResultView` gets an optional `VoidCallback? onTryTray`. It shows the button only when the callback is set and the outcome is `busyBackground`.
- `ResultScreen` sets the callback for a single photo (not `precomputed` batch results) when the grader has a detector.

### 4. Live boxes in Nampan mode (the framing aid)
- **Kill switch:** `lib/features.dart` gets `trayLiveEnabled = bool.fromEnvironment('TRAY_LIVE', defaultValue: true)`, the same pattern as `liveModeEnabled`. When it's off, Nampan is a plain still-photo mode (section 1).
- **Detection on a frame:**
  - `lib/core/model/detector.dart`: `detectFrame(LiveFrame frame, int rotation)`. A static helper runs `yuvToRgb` (`lib/core/live/yuv.dart`), `letterboxRgb` and `detectorInput` in **one** `Isolate.run`, so the RGB never comes back to the main isolate. It returns the input and the upright width and height, then inference and `decodeYolo`, as `detect()` does.
  - `lib/core/model/grader.dart`: `detectFrame(frame, rotation)` through `_serial` (the detector opens on first use, as in `gradeTray`).
- **Camera** (`capture_screen.dart`):
  - Nampan mode starts the image stream, like Langsung, and the same frame dropping applies: one frame at a time, the rest dropped (`_processing`). The newest `DetectResult` is kept, with no smoothing.
  - **Overlay:** a new `TrayLiveBoxPainter` in `lib/ui/widgets/live_overlay.dart` draws each box in one neutral colour (white, 3 px; there are no verdicts yet). The boxes are normalised, so they scale by the preview size, the same mapping as `LiveBoxPainter`.
  - **Chip** above the preview: "{n} stroberi terlihat", or "Arahkan ke nampan, dari dekat" when n = 0.
  - **Shutter:** stop the stream, `takePicture()`, then `showTrayResult`, and restart the stream on return. Taking a picture while streaming isn't reliable on Android, so the stream is stopped first.
  - Switching to Satu stops the stream.
- **Self-test** (`self_test_screen.dart`): a "tray live" run per detector vector. The photo is turned into a synthetic YUV frame (`_synthFrame`, rotation 90) and run through `detectFrame`, then compared with `gradeTray` on the mode C still. PASS when the count is within ±1. Log: `SELFTEST traylive <file> PASS|FAIL n <live> (still <still>) ms <ms>`. The summary adds the median ms per frame.

### 5. Strings: `lib/l10n/app_id.arb`, then `flutter gen-l10n`
- New: `modeSingle` "Satu", `modeTray` "Nampan", `resultTryTray` "Coba mode Nampan", `trayLiveCount` "{count} stroberi terlihat" (count: int), `trayLiveAim` "Arahkan ke nampan, dari dekat".
- Changed: `captureTrayHint` becomes "Foto dari atas, dari dekat. Semua buah masuk bingkai." (closeness is what made the tray test work).
- Removed if unused: `homeTray`, `homeTrayHint`, `modePhoto`.

## Reused
`showResult`, `openGallery`, `openTrayGallery`, `showTrayResult` (`lib/ui/flows.dart`); `TrayResultScreen` (`lib/ui/screens/tray_result_screen.dart`); `_setLive`, `_startStream`, `_stopStream`, `_onFrame`'s frame dropping, and the tray border and hint already in `capture_screen.dart`; `Grader.hasDetector` and `_serial`; `yuvToRgb`, `letterboxRgb`, `detectorInput`, `decodeYolo`; `LiveBoxPainter`'s mapping; the self-test's `_synthFrame`.

## Risks
- **Speed:** detection took 0.36–0.56 s per photo in a debug build. Live boxes will update about 2–3 times a second in profile, and less in debug. That's fine for aiming, but the phone runs warm while Nampan is open.
- **Live boxes ≠ the graded photo:** stream frames are 1280×720, and the photo is up to 1600 px. The live count can differ from the result by a berry or two. It's a guide.
- **Shutter delay:** stopping the stream before `takePicture()` adds a short pause. If it misbehaves on the phone, `TRAY_LIVE=false` turns the framing aid off.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all pass. Update `home_screen_test`: there's no Nampan tile, and the old tile test is removed. New `ResultView` tests: "Coba mode Nampan" shows for `busyBackground` with `onTryTray` set; it doesn't show for other outcomes or without the callback; and there's no overflow on a 360×640 phone. `CaptureScreen` itself can't be widget-tested (camera plugin).
3. `flutter gen-l10n` is clean.
4. New pure tests:
   - the frame-input helper equals `detectorInput(letterboxRgb(yuvToRgb(frame, rotation), …))` on a synthetic frame (`rgbToYuvFrame`);
   - `decodeYolo` on the frame's upright size gives boxes normalised to that size;
   - `TrayLiveBoxPainter.shouldRepaint` changes with a new result.

### B. Manual (user, on the phone)
1. The camera shows **Satu | Nampan | Langsung** without overflow. Each mode shows its own guide and hint.
2. Satu → photo → single result. Nampan → photo → tray result. Langsung works as before, and switching away stops it.
3. The gallery button in Nampan mode opens a tray result.
4. A single photo of a pile → "Latar belakang ramai" → **Coba mode Nampan** → the tray result for the same photo.
5. Home has no Nampan tile.
6. **Live boxes:** in Nampan, boxes follow the berries as you move, and the count goes up as you get closer. Note the rough update rate in a profile build. The shutter still opens the tray result, and the camera works again on return.
7. **Self-test:** the `SELFTEST traylive` lines pass (count within ±1). Send them with the summary.

Append the results to `plans/mode_switch.md`.

## Results (2026-11-30)
- **Built as planned:**
  - `CaptureMode { single, tray, live }` and one **Satu | Nampan | Langsung** switch (labels only, no icons, to fit 360 dp);
  - live boxes and a count in Nampan: `Grader.detectFrame` → `Detector.detectFrame`, with `detectorFrameInput` (`lib/core/tray/letterbox.dart`: YUV → upright → letterbox in one `Isolate.run`), `TrayLiveBoxPainter` and `TrayLiveChip` (`lib/ui/widgets/live_overlay.dart`), a `TRAYLIVE …` debug line per frame, and the `TRAY_LIVE` kill switch in `lib/features.dart`;
  - the shutter in Nampan stops the stream, takes the picture, shows the tray result and restarts the stream on return;
  - home without the Nampan tile; `openCamera(context, mode: …)`; `openTray` removed;
  - "Coba mode Nampan" on a busy-background single result, which grades the same photo as a tray (`pushReplacement`);
  - strings `modeSingle`, `modeTray`, `trayLiveCount`, `trayLiveAim`, `resultTryTray`; `captureTrayHint` now says "dari dekat"; `homeTray`, `homeTrayHint` and `modePhoto` removed;
  - self-test: a "tray live" run per detector vector (`SELFTEST traylive …`, plus a summary line).
- **One change from the plan:** "Coba mode Nampan" is a tonal `FilledButton`, not a `TextButton`, so it's easy to see.
- **A1:** `flutter analyze` has no issues.
- **A2:** `flutter test` passes **241 tests**:
  - `tray_live_test` (6): the frame input equals the letterbox of the upright frame at rotations 0, 90 and 270; a smaller frame of the same shape gives the same normalised boxes (within 3e-3); a real photo through the frame path; the painter repaints only on a new result;
  - `tray_result_screen_test`: "Coba mode Nampan" is shown only for a busy background with the callback set, and doesn't overflow on 360×640;
  - `home_screen_test`: there's no Nampan tile.
- **A3:** `flutter gen-l10n` is clean.
- **Not tested yet:** everything in B (the camera screen can't be widget-tested).

## Follow-up (2026-11-30)
- **Phone check:** the switch, Nampan's live boxes and the tray result work (with `tray_live_grade.md`).
- **Order changed to Nampan | Langsung | Satu** (the user's choice). The camera still opens in Satu.
- **Satu is kept:** it grades the full 1600 px photo (Langsung grades a 720p frame), and its result screen has the crop, "Tetap nilai", "Salah?" with the photo, and "Coba mode Nampan". It's also the fallback when live mode is off.

