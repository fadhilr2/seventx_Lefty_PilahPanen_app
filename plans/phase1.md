# Phase 1: one photo → verdict, with the shooting guide

> **On approval, the only action is to save this plan as `plans/phase1.md`** in the app repo.
> Nothing below is implemented until the user asks for it separately.

## Context

Phase 0 proved the pipeline on the phone (`plans/phase0.md`): the Dart crop and the float16 model
pass all 10 test vectors, and decode mode C (dart:ui, long side ≤ 1,600 px) takes ~400 ms/photo.
The app itself is still a "Fase 0" placeholder. Phase 1 (`04_app.md` §3) builds the first real
flow a farmer uses: **photo (camera or gallery) → checks → verdict screen**, plus the onboarding
guide and the "Salah?" correction log. It also closes the open Phase 0 item, B3 (EXIF on a
photo taken by the phone).

Fixed decisions (from `04_app.md` and Phase 0):
- UI in **Bahasa Indonesia only**, with every string in `lib/l10n/app_id.arb`. The self-test stays English (developer tool).
- Decode with **mode C**: `decodeWithUi(bytes, maxSide: 1600)` in `lib/core/decode.dart`. Mode B is the fallback.
- The threshold comes from `metadata.json` via `Grader.meta.threshold`. Nothing about the model is hard-coded.
- Permissions: **camera only**, no INTERNET. Claude never runs app builds; the user builds.

Out of scope (later phases): session tally, kg/Rp, batch, live camera, About screen, signing.

## Steps

### 1. Packages and l10n
- `flutter pub add camera image_picker shared_preferences share_plus archive provider intl`, plus `flutter_localizations` (sdk).
- `l10n.yaml`: `arb-dir: lib/l10n`, `template-arb-file: app_id.arb`. `pubspec.yaml`: `flutter: generate: true`.
- `MaterialApp`: `locale: Locale('id')`, the localization delegates, and `supportedLocales: [Locale('id')]`.
- Lock the app to portrait (`SystemChrome.setPreferredOrientations`), so the camera preview and overlay stay simple.

### 2. App services (`lib/main.dart`, `lib/app.dart`)
- On start, load `Grader` once, along with `SettingsStore` and `CorrectionLog`. Provide them with `provider`. Show a splash while loading, and an error screen if the model fails to load.
- Routes: onboarding (first run), home, capture, result, settings, and self-test (`!kReleaseMode` only, as now).

### 3. Pure-Dart logic: decision and quality
- **`lib/core/decision.dart`**: `Decision decide(double p, double threshold, {required bool hasBerry, required QualityReport q})` returns one of:
  - `noBerry`: the box is null;
  - `tooDark` / `blurry`: a quality check failed;
  - `unsure`: P is in the band **[0.15, 0.40)** around the threshold (0.261);
  - `good` / `damaged`: damaged if `P >= threshold`.

  It also returns a confidence word: **"sangat mungkin"** when P < 0.03 (good) or P ≥ 0.90 (damaged), otherwise **"mungkin"**.

  The band and the word cut-offs are app settings in a `DecisionConfig` constant, separate from the model metadata. They are tuned on the demo photos.
- **`lib/core/quality.dart`**: `QualityReport measure(Uint8List pixels224, Rect content)`, computed on the 224×224 model input, inside the berry crop, excluding the padding:
  - **darkness:** mean luma (0.299R + 0.587G + 0.114B);
  - **blur:** the variance of the 4-neighbour Laplacian of the luma.

  Starting thresholds come from step 7's measurement. They must leave all 10 test vectors unflagged, with margin.
- **`FitPadResult` gets `contentRect`**: where the thumbnail was pasted, in `lib/core/preprocess/berry_crop.dart`. That's needed to exclude the padding.
- **`Grader.grade`** runs `fitPadImage`, then `measure`, in the same `Isolate.run`. `GradeResult` gains `quality`. Inference is skipped when the box is null (there's no verdict to show).

### 4. Screens (`lib/ui/screens/`)
- **`onboarding_screen.dart`**: three swipeable cards with Material icons (no photos; no Mahendra images ever): *satu buah*, *alas polos dan terang*, *penuhi bingkai*. "Mulai" sets the `onboardingSeen` flag. It can be reopened from home (a "?" icon) and from settings.
- **`home_screen.dart`**: two large buttons, **Foto** (camera) and **Galeri**; a settings icon; the self-test button in non-release builds.
- **`capture_screen.dart`**: the `camera` plugin, back camera, `ResolutionPreset.high`, `enableAudio: false`.
  - The overlay is a centred square frame with the hint *"Satu buah, penuhi bingkai"*.
  - A shutter button calls `takePicture()`, reads the JPEG bytes, and opens the result screen.
  - A gallery button is here too.
  - If camera permission is denied, show a message with a button to the app settings.
- **Gallery** (from home or capture): `ImagePicker().pickImage(source: gallery)`, with no `imageQuality` or `maxWidth`, so the photo isn't re-encoded.
- **`result_screen.dart`**: takes the JPEG bytes and the source (camera/gallery).
  - It runs decode (mode C) and then `grader.grade`, with a spinner meanwhile.
  - **Verdict:** **Bagus** (green, check icon) or **Rusak** (red, warning icon) in large text, plus the confidence word. Or, for the uncertain outcomes:
    - `noBerry`: "Ulangi di alas polos dan terang, satu buah, memenuhi bingkai."
    - `blurry` / `tooDark`: a retake hint.
    - `unsure`: "Belum yakin. Foto ulang dari dekat."
  - **Crop preview:** the 224×224 the model saw, drawn with `ui.decodeImageFromPixels` (RGBA).
  - **Buttons:** **Berikutnya** (next photo), **Ulangi** (retake) and **Salah?**. In Phase 1, Berikutnya and Ulangi both return to capture. Phase 2 adds the result to the session only on Berikutnya.
  - For blurry, dark or unsure results, a secondary **Tetap nilai** button shows the verdict anyway. This is useful for test photos shown on a screen.
- **`settings_screen.dart`** (minimal for now): *Ekspor koreksi* (zip + share), *Hapus koreksi* (with a confirmation), and *Lihat panduan* (onboarding).

### 5. Correction log (`lib/data/correction_log.dart`)
- `CorrectionLog(Directory root)`: `root` is `getApplicationDocumentsDirectory()/corrections/`. It takes a `Directory`, so tests can use a temp folder.
- **"Salah?"** opens a bottom sheet: *Seharusnya: Bagus / Rusak / Bukan stroberi*. On choice:
  - copy the **original JPEG bytes** to `corrections/<timestamp>.jpg`;
  - append one JSON line to `corrections/log.jsonl` with: time, file, source, decode mode, size, box, P, threshold, app verdict, user label, model version (`metadata.version`), app version;
  - show a snackbar: "Tersimpan".
- **`exportZip()`**, run in an isolate with `archive`: zip `log.jsonl` and the photos into a temp file, then share it with `share_plus` (`Share.shareXFiles`). If the log is empty, say so instead of sharing an empty zip.

### 6. Settings store (`lib/data/settings_store.dart`)
- `shared_preferences`: `onboardingSeen` only for now. Phase 2 adds berry weight and prices.

### 7. Self-test additions
- Add the quality metrics (mean luma, Laplacian variance) and the decision (with the unsure band) to each self-test row and `SELFTEST` log line. Then the thresholds can be read off the phone for the 10 vectors and for the user's own photos.

### 8. Android
- No manifest changes expected: the `camera` plugin adds CAMERA, and `image_picker` uses the system photo picker.
- If the merged release manifest shows **RECORD_AUDIO**, storage or any other unneeded permission, remove it with `tools:node="remove"`, the same as in Phase 0.

## Critical files
- New:
  - logic: `lib/app.dart`, `lib/core/decision.dart`, `lib/core/quality.dart`;
  - data: `lib/data/settings_store.dart`, `lib/data/correction_log.dart`;
  - screens: `lib/ui/screens/{onboarding,home,capture,result,settings}_screen.dart`;
  - strings: `lib/l10n/app_id.arb`, `l10n.yaml`;
  - tests: `test/decision_test.dart`, `test/quality_test.dart`, `test/correction_log_test.dart`, `test/result_screen_test.dart`;
  - `plans/phase1.md`.
- Changed: `pubspec.yaml`, `lib/main.dart`, `lib/core/model/grader.dart` (quality, skip on no berry), `lib/core/preprocess/berry_crop.dart` (`contentRect`), `lib/ui/screens/self_test_screen.dart`, possibly `android/app/src/main/AndroidManifest.xml`.
- Reused:
  - `decodeWithUi` (`lib/core/decode.dart`), `Grader` / `GradeResult` (`lib/core/model/grader.dart`), `fitPadImage` (`lib/core/preprocess/berry_crop.dart`);
  - `ModelMetadata` (`lib/data/metadata.dart`; version, threshold, attribution);
  - the self-test vector loading (`lib/ui/screens/self_test_screen.dart`).

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all Phase 0 tests still pass, plus these new ones.
   - `decision_test`: the threshold edge (P = 0.2611 is damaged), both edges of the unsure band, the confidence words, and noBerry/blurry/dark taking priority over P.
   - `quality_test`: a sharp synthetic image vs the same image blurred; a dark image; padding excluded. All 10 test vectors are **not** flagged. The test prints their luma and Laplacian values to set the thresholds.
   - `correction_log_test`: in a temp folder, two corrections give 2 JSON lines and 2 photos, and the zip contains all 3 files.
   - `result_screen_test`: a widget test with fake `GradeResult`s. Good shows "Bagus", damaged shows "Rusak", and noBerry shows the retake text with no verdict.
3. After the user's release build: `aapt dump permissions` shows **CAMERA only** (plus `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`), and no INTERNET.

### B. Manual (user)
0. `flutter run --profile` on the phone, or the emulator for the flow only. After the code is done: `flutter build apk --release`, then Claude runs A3.
1. **Onboarding:** shown on first run only; it can be reopened from home.
2. **10 test photos through the UI:** put them in the phone gallery with
   `adb push export/test_vectors /sdcard/Pictures/strawberry_tv`. Open each from **Galeri**: 5 show **Bagus** and 5 show **Rusak**, as their labels say. (If they don't appear, reboot or open them once in the Files app, so the media scanner finds them.)
3. **Camera + EXIF (closes Phase 0 B3):** take a **portrait** photo with the in-app camera (any object will do). The crop preview must be upright, not sideways. Do the same with a landscape photo.
4. **Not a strawberry:** a photo of a plain table or wall gives the "no berry" message; a dark room gives *gelap*; a shaken photo gives *buram*. Then try 3–5 everyday objects (a cup, a hand, a book) and note what each gives. Any **confident** verdict on an obvious non-strawberry is written down in `plans/phase1.md` as a known limit. (A colour-based "not a strawberry" check could be added later, but it has to be tuned so it never rejects mouldy, brown berries.)
5. **Salah?:** correct two results, then Settings → *Ekspor koreksi*. Share to yourself (e.g. Google Drive or WhatsApp) and check that the zip has `log.jsonl` and 2 photos, with the right labels.
6. **Permissions:** first camera use asks for **camera** only; denying it shows the message and the settings button.
7. Install the release APK on the phone and run steps 2, 3 and 5 offline (airplane mode).

**Gate:** Phase 2 starts when A1–A3 and B1–B7 pass, or B4's confident non-strawberry verdicts are recorded as a known limit.

## Implementation notes (2026-11-28)

- **A1–A2 passed:** `flutter analyze` is clean, and `flutter test` passes 37/37 (Phase 0's 21 plus 16 new).
- **Quality thresholds** (`DecisionConfig` in `lib/core/decision.dart`): too dark if luma < 50; blurry if sharpness < 40.
  - The 10 test vectors measure luma 97–180 and sharpness 346–4,686, so they are far from both limits.
  - The limits are cautious first guesses. Read the real values off the self-test rows (now shown per photo) and tune them.
- **Changes from the plan:**
  - **No "open app settings" button** when camera permission is denied. That would need an extra package. The message says where to allow the camera (Pengaturan HP → Aplikasi → …), and *Coba lagi* retries. The camera also reopens on its own when the user returns to the app.
  - **The correction log has no app version** (it would need `package_info_plus`). It does log the model version, decode mode, P, threshold, box and quality.
  - **The result screen is split** into `ResultScreen`, which decodes and grades, and `ResultView`, which only displays. The widget test covers `ResultView`.
  - **Navigation:** `lib/ui/flows.dart` (open camera, pick from gallery, show result).
  - **Self-test grader:** it now uses the app's shared grader instead of loading its own.
- **Android:** `camera_android_camerax` declares RECORD_AUDIO (for video). It is removed in `AndroidManifest.xml`, since the app only takes photos (`enableAudio: false`).
- **B2 passed (2026-11-28):** all 10 test photos are right through Galeri on the phone, 5 Bagus and 5 Rusak.
- **Known limit, seen in testing:** a camera photo of a **screen** showing a strawberry with white mould got "Sangat mungkin Bagus".
  - The crop took in most of the monitor, including the browser tabs.
  - The photo is out of distribution (screen glare, white low-saturation mould).
  - Don't demo by photographing a screen.
- **Strings:** the generated l10n files (`lib/l10n/app_localizations*.dart`) are written by `flutter gen-l10n` / `flutter run` from `app_id.arb`. Edit the ARB, not the generated files.

## Status: paused after Phase 1 (2026-11-28)

- **B3 passed:** portrait photos from the in-app camera are upright in the crop preview. This closes Phase 0's EXIF item.
- **B4 failed:** a laptop screen showing a car game got "Mungkin Rusak".
  - The model has no "not a strawberry" answer.
  - On screen photos the crop box becomes the whole photo, because the border is the dark bezel or keyboard.
- **Decision:** fix this in the model, not the app (a "not a strawberry" class, or a gate model). See the model repo's `plans/05_not_strawberry.md`.
  - App development stops at Phase 1 until the new model is exported. Swapping it means replacing `export/` plus small changes to `Grader` and `decide()` (listed in that document, §6).
- **Not yet done:** B5 (Salah? + export), B6/B7 and A3 (release APK permissions, offline run).
