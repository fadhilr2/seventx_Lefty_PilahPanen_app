# Plan: the grading app (Flutter, native Android)

**Folder:** `../seventx_prototype_app/`, a separate repo (not built yet). This is the repo submitted as the GitHub link.
**Depends on:** `seventx_prototype_app/export/`, the files notebook 03 wrote to `models/export/` on Drive: the model, `metadata.json`, `labels.txt`, `preprocess.py` / `preprocess.js` and `test_vectors/`.
**Time:** 2–3 days.
**Decisions:**
- **A native Flutter app, Android APK, fully offline.** Submission is the mobile category.
- **UI in Bahasa Indonesia only.** All text goes in an ARB file (`app_id.arb`), so English can be added later at low cost.
- **Features:** single-berry grading with a crop preview, a shooting guide with photo checks, batch grading from the gallery, live camera mode, a session tally with advice and a revenue estimate (Rp), and a "Salah?" (wrong?) correction log.
  - Stretch goal: tray grading.
  - Not planned: harvest history, English toggle.
- **The pubspec points straight at the files in `export/`**, with no copy step. Never edit `export/` by hand; to change the model, re-export in notebook 03 and replace the folder.

## 1. The contract with the model

Everything below is read from `export/metadata.json` and `labels.txt` at start-up. Nothing is hard-coded.

| | |
| --- | --- |
| Input | An upright photo → the crop (port of `preprocess.py`) → Float32 `[1, 224, 224, 3]`, RGB, values **0–255**. **No /255**: the model rescales internally |
| Output | P(damaged) |
| Decision | **damaged if P ≥ `threshold.value`** (0.2611), else good |
| Crop parameters | `metadata.json` → `crop` (mask 256, diff 60, sat 70, line 0.8, percentiles 1/99, margin 0.15, min 50 px) |
| Pass criteria | `test_vectors.json`: box within 1% of the longer side; P within 0.02 of `p_damaged_tflite` |

**Uncertain results** (shown instead of a verdict):
- **No berry found** (crop box is null): "Ulangi di alas polos dan terang, satu buah, memenuhi bingkai."
- **Blurry or too dark:** retake hint.
- **Unsure:** P inside a band around the threshold. Start with 0.15–0.40, and tune it on the demo photos.

## 2. Architecture

```
camera plugin (capture with overlay, live frames) / image_picker (gallery, multi-select)
  → decode upright RGB (dart:ui codec applies EXIF; long side ≤ ~1,600 px)
    fallback: `image` package + bakeOrientation
  → Isolate.run: quality checks → berryBox → crop → Pillow-exact Lanczos thumbnail → pad → Float32List
  → IsolateInterpreter (tflite_flutter, 4 threads, model loaded once) → P
  → Decision (threshold, unsure band, no berry) → UI
```

Code layout (`seventx_prototype_app/`):
```
pubspec.yaml                          assets: export/strawberry_2class.tflite, metadata.json, labels.txt
export/                               from notebook 03 (tflite_variants/ git-ignored)
lib/
  main.dart
  core/
    preprocess/berry_crop.dart        port of export/preprocess.js: berryBox, fitPadImage
    quality.dart                      blur (Laplacian variance), darkness, no berry
    model/grader.dart                 loads model + metadata; grade(rgb) -> GradeResult(p, box, crop, ms)
    decision.dart                     threshold, unsure band, confidence words, kg and Rp (pure Dart)
  data/
    metadata.dart                     parses metadata.json
    settings_store.dart               shared_preferences: berry weight, prices, onboarding seen
    correction_log.dart               corrections/ + log.jsonl, zip export
  state/session.dart                  ChangeNotifier (provider)
  ui/screens/                         onboarding, home, capture, result, batch, live, summary, settings, about, self_test (debug only)
  l10n/app_id.arb
test/
  berry_crop_test.dart                crop on export/test_vectors/ vs test_vectors.json
  decision_test.dart
  quality_test.dart
```

**Packages:** `tflite_flutter`, `camera`, `image_picker`, `image`, `provider`, `shared_preferences`, `path_provider`, `share_plus`, `archive`, `flutter_localizations` / `intl`.

## 3. Phases

Each phase ends with a check. Don't start the next phase until it passes.

### Phase 0: prove the model and the crop on a real phone (day 1 morning, the gate)
1. `git init` in `seventx_prototype_app`, then `flutter create --platforms android .`. Add `tflite_variants/`, `*.zip`, `key.properties` and `*.jks` to `.gitignore`.
2. Wire the assets from `export/`. `grader.dart` loads the model and `metadata.json`.
3. **Port the crop to Dart from `export/preprocess.js`.** It already reproduces Pillow's bicubic resize, `reduce`, the thumbnail `reducing_gap` and HSV. Keep the function boundaries of `preprocess.py` (`berryBox`, `fitPadImage`).
4. `test/berry_crop_test.dart` on all 10 test vectors: box within 1%; 224×224 mean and std close to the JSON.
5. **Self-test screen** (debug builds only):
   - reads the vectors from the app's external files folder (`adb push export/test_vectors /sdcard/Android/data/<package>/files/`), so they aren't bundled;
   - runs the full pipeline and shows box and P pass/fail, and ms per photo.
6. **Measure:** full-size vs ≤1,600 px decoding (P must still pass); EXIF rotation on a portrait photo taken with the phone; ms for decode, crop and inference.
- **Check:**
  - the crop test passes on the computer;
  - the self-test passes on a mid-range Android phone at about 2 s per photo or less;
  - a release APK installs on a phone that never had the app.
- **If `tflite_flutter` fails:** call the Android TFLite Interpreter through a small Kotlin platform channel. The crop and UI don't change.

### Phase 1: one photo → verdict, with the shooting guide (day 1 afternoon)
- **Onboarding** (first run; can be reopened): three cards: one berry, a plain light background, fill the frame.
- **Capture screen** (`camera` plugin) with a frame overlay, and a **Gallery** button (`image_picker`).
- **Quality checks** before grading: no berry, blurry, too dark; and **unsure** for P in the band (§1).
- **Result screen:**
  - the verdict, **Bagus** or **Rusak**, in large text with a colour and an icon;
  - confidence in words ("sangat mungkin", "mungkin") rather than a raw percentage;
  - the crop preview;
  - buttons **Berikutnya**, **Ulangi** and **Salah?**.
- **Correction log:** "Salah?" → pick the right label → save a copy of the photo, the label, P and the model version (`corrections/` + `log.jsonl`). Settings → **Export** zips it and shares it with `share_plus`.
- **Check:**
  - the 10 test photos give their expected verdicts in the UI;
  - a blank or non-strawberry photo gives "no berry" or "unsure", never a confident verdict;
  - a correction shows up in the exported zip.

### Phase 2: session, revenue, batch (day 2 morning)
- **Session tally** (provider): good, damaged and unsure counts, updated by every grade.
- **Summary screen:**
  - count → kg (count × average berry weight, editable, default ~15 g) → **Rp** (kg × price per kg: the fresh price for good, the processing price for damaged; both editable in Settings);
  - income when sorted vs. sold unsorted at the low price;
  - advice: good → **jual segar**; damaged → **olah** (selai, jus) or **kompos**.
- **Batch from the gallery:** `pickMultiImage` → grade one photo at a time in the isolate, with a progress bar → a grid of thumbnails with verdict badges. Tap one for its result (and "Salah?"). **Tambah ke sesi** adds them to the session.
- **Check:**
  - a mixed batch of the 10 test photos gives the right counts, kg and Rp (worked out by hand);
  - `decision_test.dart` covers the threshold, the unsure band, kg and Rp.

### Phase 3: live camera mode (day 2 afternoon, timeboxed to ~4 h)
- The `camera` image stream. Take a new frame only when the previous one is done.
- In the isolate: YUV420 → RGB, rotate by the sensor orientation, then the same crop and model.
- Draw a verdict chip and the crop box over the preview, smoothed over the last 3 frames.
- **Ambil** (capture) adds the current verdict to the session and keeps the frame for "Salah?".
- **Kill switch:** if it isn't stable on the phone by the end of the timebox, hide the entry point behind a flag. Nothing else depends on it.
- **Check:** on the phone, a real berry (or a test photo on a screen) gets the same verdict as a still capture, at about 2 updates per second or more, with no UI jank.

### Phase 4: release and demo (day 3)
- App name and launcher icon.
- **About screen:**
  - how it works, and its limits: one berry per photo; surface only; trained on two public datasets, and cross-dataset tests gave 63–75% (see `MODEL_PLAN.md`);
  - the model version and threshold, from `metadata.json`;
  - dataset credits from `metadata.json` → `attribution` (Mendeley CC BY 4.0 with its DOI, Mahendra et al. 2018, GPL).
- **Permissions:** camera only. Check that the release manifest has **no INTERNET permission**.
- **A signed release APK** (`flutter build apk --release`). Keep the keystore and `key.properties` out of git. `README.md` with the build steps.
- **Test on the team's own phone photos:** 50–100 single berries, labelled by the team. Report the accuracy honestly in `MODEL_PLAN.md`, and log the misses with "Salah?".
- **A demo script** for the video, recorded with airplane mode visible.
- **Check:** a fresh install of the exact APK file to be submitted runs the whole demo script offline.

### Stretch: tray grading (only if day 3 has time)
- Extend `berryBox` to connected components on the 256×256 mask, grade each one, and show the counts on the photo.
- Berries that touch will merge; say so in the UI.

## 4. Licences

- **No Mahendra (GPL) images** in the app or its assets. The test vectors are Mendeley only (CC BY 4.0) and aren't bundled.
- The About screen credits both datasets.

## 5. Verification

- **Computer:** `flutter test` (crop vs. test vectors, decision and revenue maths, quality checks).
- **Phone:** the self-test screen (box within 1%, P within 0.02). Record ms per photo in `MODEL_PLAN.md`.
- **Offline:** a fresh install of the release APK in airplane mode; capture, gallery, batch, live, summary and correction export all work.
- **Demo check:** a non-strawberry photo gives "no berry" or "unsure", not a confident verdict.

## 6. Submission (mobile category)

- **`.apk`:** the signed release build. `.ipa` is optional.
- **GitHub repository link:** `seventx_prototype_app`. It contains no dataset, no Mahendra photos, no keystore and no `key.properties`.
- **Proposal document**, **originality statement** (surat pernyataan orisinalitas) and **demo video**.
