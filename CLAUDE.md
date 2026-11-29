# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

An offline Android app (Flutter) that grades one strawberry per photo as **Bagus** (good) or **Rusak** (damaged).
- **Users:** Indonesian farmers. The UI is Indonesian only.
- **The model** comes from a separate repo, `../../seventx_prototype` (the "model repo"). It exports the files in `export/`, and its `plans/04_app.md` (copied here as `04_app.md`) is the app's master plan.
- **Phase plans and results:** `plans/` (`phase0.md`, `phase1.md`, `background_check.md`, `phase2.md`, `phase3.md`).
- **Status:** Phases 0–2 are done. Phase 3 (live camera, behind the `liveModeEnabled` kill switch in `lib/features.dart`) is implemented, and its phone check is pending. Phase 4 (release and demo) remains.

## Working rules (from the user)

- **Never run app builds** (`flutter build apk`, `flutter run`). The user builds and installs, then reports back. `flutter analyze`, `flutter test` and `flutter gen-l10n` are fine.
- **Plan first:**
  - each phase gets a plan in `plans/<name>.md`, with "A. Automated (Claude runs)" and "B. Manual (user)" verification sections;
  - approving a plan only means saving it; implement only when asked;
  - after implementing, append the results to the plan.
- **Never edit `export/` by hand.** It's the model repo's output (notebooks 03/04), replaced wholesale on re-export. Don't edit the model repo unless asked.
- **No Mahendra (GPL) images in the app.** The test vectors are Mendeley (CC BY 4.0) and Open Images (CC BY 2.0).
- **Commit only when asked.** Multi-line messages lose their line breaks in this terminal, so suggest `git commit -F <file>`.

## Commands

```
flutter analyze                          # lint (flutter_lints; platform folders excluded)
flutter test                             # all unit/widget tests (~90)
flutter test test/decision_test.dart     # one file
flutter test --plain-name "threshold"    # tests whose name contains a string
flutter gen-l10n                         # after editing lib/l10n/app_id.arb (generated files are committed)

# Crop parity with the reference Python/JS (needs Pillow + NumPy, Node):
flutter test tool/crosscheck/dump_test.dart && python tool/crosscheck/check.py && node tool/crosscheck/check.mjs
# Background-check thresholds over the model repo's dataset (a few minutes):
python tool/bg_stats/bg_stats.py ../../seventx_prototype
```

**On the phone:** the user pushes the test vectors with `adb push export/test_vectors /sdcard/Android/data/com.example.flutter_application_1/files/`, then runs the **Self-test (dev)** screen in a profile build. Each result prints a `SELFTEST` log line.

## Architecture

### The model contract (`export/metadata.json`, parsed by `lib/data/metadata.dart`)
- **Grader:** `strawberry_2class.tflite` (EfficientNet-B0, float16).
  - Input: float32 `[1,224,224,3]`, RGB 0–255, **not divided by 255**.
  - Output: `[1,1]` = P(damaged); damaged if P ≥ `threshold` (0.2611).
- **Optional `gate` block:** `gate.tflite`, a stock ImageNet MobileNetV3-Small. It outputs a "strawberry" score and takes the same input. Without the block, the app behaves as before.
- **`crop` params** drive the crop. Nothing about the model is hard-coded: `Grader.load` checks the tensor shapes against the metadata and `labels.txt`.

### The pipeline for one photo
1. **Decode:** `lib/core/decode.dart`. The shipped mode is "C": `decodeWithUi(bytes, maxSide: 1600)`, which applies EXIF orientation. Mode A (`image` package) is used only in tests and tools.
2. **Crop:** `lib/core/preprocess/berry_crop.dart` + `pillow_ops.dart`. A **Pillow-exact port** of `export/preprocess.py`:
   - fixed-point bicubic/Lanczos, Pillow's `reduce` multiplier, round-half-even;
   - `berryBox` finds the berry on a 256×256 copy (it differs from the border-median colour and is saturated);
   - `fitPadImage` crops, thumbnails to 224 and pads with the border colour. It also returns `contentRect` and a `Background` measurement (border plainness and luma) from the same 256×256 copy.

   Any change here must keep `test/berry_crop_test.dart` and `tool/crosscheck` passing: within 1 level of `preprocess.py` and 2 of `preprocess.js`.
3. **Grade:** `lib/core/model/grader.dart`.
   - Crop and quality (`lib/core/quality.dart`: luma and Laplacian sharpness on the 224×224 input, padding excluded) run in `Isolate.run`.
   - Then the gate and the grader run through `tflite_flutter`'s `IsolateInterpreter`.
   - **Calls are serialized through a queue**, because `IsolateInterpreter.run` silently does nothing while busy.
   - Inference is skipped when no box is found.
4. **Decide:** `lib/core/decision.dart`, pure Dart.
   - Priority: **noBerry > busyBackground > notStrawberry > tooDark > blurry > unsure (P in [0.15, 0.40)) > good/damaged**.
   - Every non-verdict outcome except noBerry keeps the verdict, so "Tetap nilai" (grade anyway) can show it.
   - The thresholds in `DecisionConfig` are app-side settings, not model contract. The background-check thresholds (plain ≥ 0.30, border luma ≥ 100) come from `plans/background_check.md`.

### Live mode (`plans/phase3.md`)
- **The camera screen's "Foto | Langsung" toggle** is built only when `liveModeEnabled` is set (`--dart-define=LIVE_MODE=false` turns it off).
- **Pipeline:**
  - `startImageStream` (YUV420);
  - one frame at a time, the rest dropped;
  - `Grader.gradeFrame`: `yuvToRgb` (`lib/core/live/yuv.dart`, rotated by `sensorOrientation`) plus the same crop, in one `Isolate.run`, then the same models and queue.
- **`LiveSmoother`:** a result is stable when 2 of the last 3 frames share its outcome. **Ambil** adds `sessionKindFor(stable, verdictShown: false)`, then resets.
- **`Isolate.run` closures** are built in static or top-level functions, so they never capture the grader or screen state.

### App layer
- **`lib/app.dart`:** `AppServices.load()` loads everything once: grader, `SettingsStore`, `CorrectionLog`, `Session`. They're provided through `provider`.
  - `SettingsStore` (shared_preferences) and `Session` are `ChangeNotifier`s.
  - `Session` persists the tally in `SettingsStore`.
- **Revenue:** `lib/core/revenue.dart`, pure Dart.
  - `Tally`, `estimate()` (kg = count × grams per berry; Rp sorted vs. unsorted at the processing price; gain per kg);
  - `sessionKindFor()`, the counting rule.
  - **The app ships no prices.** The farmer enters them in `ui/widgets/price_sheet.dart`, which uses thousands-dot formatting.
- **Screens:** `lib/ui/screens/`. Navigation goes through `lib/ui/flows.dart`.
  - `ResultScreen` grades a photo, and "Berikutnya" adds it to the session.
  - `ResultScreen.precomputed` shows a batch result without grading it again.
  - The self-test screen is shown only when `!kReleaseMode`.
- **Corrections:** "Salah?" saves the original JPEG and one JSON line to `corrections/` (`lib/data/correction_log.dart`). Settings exports them as a zip.
- **Strings:** every UI string goes in `lib/l10n/app_id.arb` (locale `id`). The self-test screen stays English.

### Tests
- **Phone-sized widget tests:** `result_screen_test` and `summary_screen_test` set a 1080×2400 view at dpr 2.625, because a `ListView` built in the default 800×600 test window doesn't build its lower items.
- **Async setup:** in `testWidgets`, run `SharedPreferences` setup through `tester.runAsync`.

### Android
- `android/build.gradle.kts` pins the Kotlin `jvmTarget` to 11 for the `tflite_flutter` subproject. Without it, the build fails with "Inconsistent JVM-target".
- `AndroidManifest.xml` removes permissions that plugins pull in, using `tools:node="remove"`: phone state, storage and RECORD_AUDIO. The release APK should request **CAMERA only**, with no INTERNET.
