# Phase 5: release and demo (PilahPanen)

**Status:** draft 2026-11-29, awaiting approval. Not implemented, except the name (done in the design pass) and day 1 of the own-photo test.

**Renumbered 2026-11-30:** this was Phase 4. Tray mode, the last feature, is now Phase 4 (`plans/phase4.md`), and release comes after it.

## Context

Phases 0–3 are done. Phase 3 (live mode) has passed B1, and B3–B8 are in progress (`plans/phase3.md`).

**Submission is tomorrow, 2026-11-30.** This is Phase 1 of the hackathon: an MVP, meaning a proof-of-concept software that explains and proves the solution. The MVP is:
1. single-berry grading, offline;
2. the session tally and the Rp estimate;
3. **the evidence that it works.**

Phase 5 delivers the third part, plus a release build. Tray mode (several berries in one photo) is Phase 4, `plans/phase4.md`; this phase only adds it to the About screen, the README and the demo.

User decisions (2026-11-29):
- **App name: PilahPanen.**
- **Signing:** keep the current setup. `android/app/build.gradle.kts` already signs `release` with the debug key, which is enough for a Phase 1 demo APK. A real keystore waits for a later phase.
- **Own-photo test:** about 15–20 berries from one 250 g box, photographed 3–4 times each.
  - The "Rusak" samples will include berries damaged on purpose overnight (freeze-thaw, bruising), because there's no time for natural rot.
  - The report says so, and gives accuracy per class.

## Steps (in the order they'll be done; the accuracy tool comes first so photos can be graded early)

### 1. Own-photo accuracy test (dev only)
- **Photos:** the user's phone camera (any app), sorted on the PC into `own_photos/bagus/` and `own_photos/rusak/`, then pushed with `adb push own_photos /sdcard/Android/data/com.example.flutter_application_1/files/`.
  - Not committed and not bundled.
- **Scoring (`lib/core/accuracy.dart`, new, pure Dart):** `AccuracyReport score(Iterable<(Outcome label, Decision d)>)`. For each class it gives:
  - `n`;
  - **correct** and **wrong** verdicts (the app showed Bagus or Rusak);
  - **uncertain**: unsure, dark, blurry or busy background ("foto ulang");
  - **refused**: no berry, or not a strawberry;
  - **forced accuracy**: the grader's verdict whatever the outcome, which is what "Tetap nilai" would show.

  The headline numbers are the accuracy over shown verdicts and the share of photos that got a verdict (coverage).
- **Screen (`lib/ui/screens/accuracy_screen.dart`, new):** "Accuracy (dev)", next to Self-test on home, only when `!kReleaseMode`. It's in English, like the self-test.
  - It reads both folders, grades each photo with decode mode C, and shows a table per class plus the photos that came out wrong.
  - It logs one `ACCURACY` line per photo and a summary, which go into the results and the README.

### 2. Name: PilahPanen
- `AndroidManifest.xml`: `android:label="PilahPanen"`.
- `app_id.arb`: `appTitle` and `homeTitle` become "PilahPanen", and the subtitle stays. `capturePermissionDenied` points to "Aplikasi → PilahPanen".
- **The `applicationId` stays `com.example.flutter_application_1`.** Changing it would install as a new app, wipe the session and the corrections, and change the `adb push` paths mid-test. Change it after the hackathon.

### 3. Launcher icon
- `tool/icon/make_icon.py` (Pillow) draws a 1024×1024 PNG: a red strawberry with green leaves and a white check mark, on a light green background. It also draws a foreground-only PNG for the Android adaptive icon. Both go in `assets/icon/`.
- Add `flutter_launcher_icons` as a dev dependency, and run `dart run flutter_launcher_icons` to write the `mipmap-*` folders. This isn't an app build.
- If you have your own logo, it replaces the generated PNG and the step stays the same.

### 4. About screen ("Tentang PilahPanen")
- `lib/ui/screens/about_screen.dart` (new). Settings gets a tile, "Tentang aplikasi".
- **Content** (Indonesian, every string in the arb):
  - **How it works:** one photo, then the app finds the berry, crops it, and an AI model judges the surface. Everything runs on the phone, offline.
  - **Limits:**
    - one berry per photo in single mode;
    - tray mode: counts the berries and catches nearly every damaged one, but is cautious with good ones: some good berries are flagged "Cek ulang" or "Rusak" (numbers from `plans/phase4.md`);
    - a plain, light background;
    - only the outside of the berry is judged;
    - trained on public datasets; on photos from other sources accuracy was 63–75% (`metadata.json` `scores`);
    - the own-photo result from step 1, in one line, added once it's measured;
    - prices are the farmer's own.
  - **Model:** version and threshold, read from `metadata.json` at run time.
  - **Credits:** the three lines of `metadata.json` → `attribution`, shown as they are: Mendeley CC BY 4.0 with its DOI, Mahendra et al. 2018 (GPL), and Open Images CC BY 2.0.
- No images in it, so there's no licence risk.

### 5. Version and release config
- `pubspec.yaml`: `version: 1.0.0+1`, and set the `description`.
- **Live mode:** `liveModeEnabled` stays `true` if Phase 3 B3–B8 pass. Otherwise flip it to `false` (`plans/phase3.md`).
- Release signing doesn't change (debug key). The README says so.

### 6. README.md (replaces the Flutter template)
- What PilahPanen is, the features, and screenshots (optional, if the user adds them).
- **Build:**
  - `flutter pub get`;
  - `flutter build apk --release`;
  - the output path.
- **Tests:** `flutter test`; the self-test and accuracy screens.
- **The model:** where it comes from (the model repo, `export/`), and the input contract in one paragraph.
- **Results:**
  - validation and test numbers from `metadata.json`;
  - cross-dataset 63–75%;
  - **the own-photo test**, per class, with how the "Rusak" berries were made.
- **Limits, licences and credits** (as on the About screen).
- No dataset images, no keystore.

### 7. Demo script (`plans/demo_script.md`, new)
A 2–3 minute video, recorded with airplane mode visible:
1. **Open:** the problem, in one sentence.
2. **Single photo:** Bagus, then Rusak, with the crop preview.
3. **"Bukan stroberi?":** a non-strawberry.
4. **Live mode:** Ambil 3 berries (only if live mode ships).
5. **Tray mode:** one photo of a tray, the boxes, the count and the % rusak, then "Tambah ke sesi".
   **Batch:** a few single-berry photos from the gallery (optional, if time).
6. **Summary:** kg, "Rp jika disortir" vs "jika dijual campur", and "+Rp/kg".
7. **"Salah?"**, then About (limits and credits).
8. **Close:** the own-photo accuracy result.

## Critical files
- **New:**
  - `lib/core/accuracy.dart`;
  - `lib/ui/screens/accuracy_screen.dart` and `about_screen.dart`;
  - `tool/icon/make_icon.py` and `assets/icon/`;
  - `plans/demo_script.md`;
  - tests: `test/accuracy_test.dart`, `test/about_screen_test.dart`.
- **Changed:**
  - `AndroidManifest.xml` (label);
  - `pubspec.yaml` (version, description, `flutter_launcher_icons`);
  - `lib/l10n/app_id.arb`;
  - `home_screen.dart` (dev button) and `settings_screen.dart` (About tile);
  - the `mipmap-*` icons;
  - `README.md`.
- **Reused:**
  - `decodeWithUi` and `Grader.grade` (as in the self-test and batch);
  - `ModelMetadata` (version, threshold, `attribution`, `scores`). `metadata.dart` may need to parse `attribution` and `scores.warning`, and `export/` itself isn't touched.
- **The model repo is untouched.** `04_app.md` says to put the own-photo result in `MODEL_PLAN.md`. Claude does that only if the user says so; otherwise it goes in the README and in this plan's results.

## Out of scope
- A real keystore, or a new `applicationId`.
- Retraining or fine-tuning the model on the own photos. There's too little time, and the same photos are the test set.
- An English UI, or Play Store assets.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all existing tests pass, plus these new ones.
   - **`accuracy_test`:** a hand-made list (e.g. 3 good shown as good, 1 good shown as damaged, 1 good unsure with verdict good, 2 damaged correct, 1 damaged refused as noBerry) gives the expected correct, wrong, uncertain and refused counts, the coverage, and the forced accuracy per class.
   - **`about_screen_test`:** the screen shows the model version and threshold, and all three attribution lines.
3. `flutter gen-l10n` is clean. `dart run flutter_launcher_icons` writes every `mipmap-*` density.
4. `grep` confirms the merged manifest source (`AndroidManifest.xml`) still removes the four permissions, and has no INTERNET.

### B. Manual (user)
1. **Accuracy run:**
   - push `own_photos/` and run **Accuracy (dev)** in a profile build;
   - send the screenshot or the `ACCURACY` lines;
   - Claude writes the result into the README and the About line.
2. **Name and icon:** the launcher shows PilahPanen with the new icon, including on the recent-apps screen.
3. **About:** Settings → Tentang aplikasi shows the limits, the model version and threshold, and the three credits.
4. **Release APK:**
   - `flutter build apk --release`, then uninstall the old app and install `build/app/outputs/flutter-apk/app-release.apk`;
   - in Android Settings → Apps → PilahPanen → Permissions, only Camera is listed.
5. **Offline demo:** in airplane mode, run the whole demo script on that exact APK. Then record the video.

**Gate (submission):**
- A1–A4 pass;
- B4–B5 pass on the APK being submitted;
- the README carries the own-photo result (B1), or says it's still pending.

## Own-photo test (in progress)

### Day 1 (2026-11-29)
- **Berries:** 16 fresh supermarket berries (250 g), 2 sides each, so 32 photos.
- **Setup:** the user's phone camera, white paper, natural light, no flash.
- **Labels:** by what each photo shows, proposed by Claude from zoomed crops and accepted by the user.
- **Graded with batch mode (Banyak foto),** release build, one batch per group.

| Group | Photos | App: Bagus | App: Rusak | Not graded |
| --- | --- | --- | --- | --- |
| Bagus | 21 | 21 | 0 | 0 |
| Rusak | 3 | 2 | 1 | 0 |
| Borderline (pale or white shoulder, unripe) | 8 | 7 | 1 | 0 |

- **No false alarms on good berries (21/21).**
- The clear lesion (`…115437`, a dark hole) was caught.
- **Missed:** a soft bruise (`…115340`) and a small brown patch by the calyx (`…115515`). Early or subtle damage looks unlike the clear rot in the training data.
- **Pale shoulders mostly count as Bagus (7/8).** They're unripe, not rotten, so they're reported apart from both classes.
- No photo was refused, so the setup works.
- **Day 2:** berries damaged on purpose overnight (freeze-thaw, bruising) add Rusak photos. Report it as "damaged on purpose".
