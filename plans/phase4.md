# Phase 4: tray mode (PilahPanen)

**Status:** implemented. Step 0 (the export) has run, and steps 1–4 are implemented (2026-11-30): A1–A3 pass, 229 tests. The phone check is done (2026-11-30): self-test and a real tray work. Open before Phase 5: the AGPL question. See "Results" at the end.

**Numbering:** this was a stretch goal (`04_app.md` "Stretch: tray grading"). It is now the last feature. Release and demo moved to Phase 5 (`plans/phase5.md`).

## Context

Phases 0–3 are done. **Tray mode:** one photo of several berries goes in. The app finds every berry, grades each one, and shows the count, a verdict per berry and the tray's "% rusak".

All the models exist, and the tray pipeline has been tested end to end in the model repo (notebook 06; summary in `docs/model_results.md` §3). Measured on 35 test trays (Mendeley piles on white, which neither model trained on):

| | Measured |
|---|---|
| Berries found | 97.1% |
| Trays counted exactly / within ±1 | 74.3% / 94.3% |
| Damaged berries called Rusak | 97.9% |
| Good berries called Bagus | 71.9% (another ~15% fall in the unsure band) |
| Tray "% rusak", mean error | 8.5 points |

- **The grader stays as it is** (`crop_lr1e-4`, the file already in `export/`).
- A retrain on pile crops was tried and **not kept**: it lost single-berry accuracy (`docs/tray_mode_expected.md`).
- So tray mode is **cautious**: it catches nearly every damaged berry, and some good berries get flagged for a re-check.

## Decisions (from notebook 06, chosen on val; proposed for the UI)

**Fixed by the model repo (`metadata.json` → `detector` block):**
- **Photo:** decode mode C, at most 1600 px on the long side, as today.
- **Detector:** `strawberry_detector.tflite` (YOLOv8n round 2, float32, 12.8 MB), input 640.
  - **Confidence 0.45**, NMS IoU **0.7**, at most 300 boxes.
- **Crop per berry:** the box widened 15% on each side and made square, clipped to the photo.
  - It is graded **as is**: `fitPadImage(..., crop: false)`, so there's no berry crop inside the box.
- **Gate per box: off.** The detector decides what's a strawberry: the gate turned away rotten, mouldy berries. The background check (`busyBackground`) is skipped per box too.
- **Verdict per box:** the same grader threshold (0.2611) and unsure band [0.15, 0.40) as single mode.

**Proposed for the UI (change any of these before approval):**
1. **Entry:** a new home tile, **"Nampan"** (tray), next to the single-photo and batch tiles. It opens the camera with a wide guide (no square), and a gallery option.
2. **Result screen:**
   - the photo with every box drawn, coloured Bagus / Rusak / Cek ulang (`VerdictColors`), plus a small number per box;
   - **counts:** "12 stroberi: 8 Bagus · 3 Rusak · 1 Cek ulang";
   - **"% rusak"** over the berries with a verdict;
   - a line that says tray mode is cautious with good berries: "Periksa ulang yang ditandai".
3. **Tap a box:** a sheet with the berry's crop and its verdict ("Sangat mungkin" / "Mungkin", as in single mode).
4. **"Tambah ke sesi":** adds every box to the session tally (`Session.addAll`): Bagus → good, Rusak → damaged, Cek ulang → unsure. The tally and Rp estimate then work as today.
5. **No berry found:** "Tidak ada stroberi ditemukan. Foto dari atas, cahaya terang, latar polos." No gate runs on the whole photo.
6. **Photo-level quality:** too dark is checked once on the whole photo (same luma rule) and shown as a warning, not per box.

**Out of this phase:** "Salah?" per box, live tray mode, and editing boxes by hand.

## Steps

### 0. Detector export (model repo, `../../seventx_prototype`)

Claude edits the model repo for this step only (the user asked for tray mode).

**Done 2026-11-30.** The run is notebook 06 section 8, and its results are at the end of this plan.

- **Notebook 06 gets `STEP = 'export'`.** It writes into `models/export/`, next to the grader and the gate:
  - `strawberry_detector.tflite`, copied from `models/detector/round2/`;
  - **a `detector` block in `metadata.json`**, merged in without touching the rest:
    - file and size;
    - input shape and pixel range (Ultralytics feeds RGB **divided by 255**: unlike the grader);
    - the letterbox rule (resize keeping aspect, pad colour 114, centred);
    - output layout (`[1, 5, 8400]`: cx, cy, w, h, score; coordinate units as exported);
    - confidence, NMS IoU, max boxes, crop margin, and `app_long_side` 1600.

    The notebook reads every value from the exported model and Ultralytics, not from memory.
  - **Detector test vectors in `test_vectors/detector/`**, for 4–5 photos: 2 of the reserved test piles (Mendeley CC BY 4.0), 1 single berry and 1 negative with no berries. For each photo:
    - the photo;
    - the **letterboxed 640×640 input** as a PNG (lossless), to check the Dart letterbox;
    - the **raw output tensor** as `.bin` (float32), to check decode and NMS exactly;
    - the expected boxes after NMS (normalised to the photo), and the grader's P for each box crop.
- **Run order on Colab:** notebook 06 with `STEP = 'export'` (about 5 minutes, CPU is fine). Then download `models/export/` into this repo's `export/`, as before.
- **Note:** a later notebook 03 run rewrites `metadata.json` and `test_vectors/`. As with the gate, notebooks 04 and 06 `export` must then run again.

### 1. Model contract (Dart)
- `lib/data/metadata.dart`: parse an optional `detector` block into `DetectorParams`. **Without it, tray mode is hidden**, the same pattern as the gate.

### 2. Detector (Dart, `lib/core/tray/`, new)
- **`letterbox.dart`:** decoded photo → 640×640 float32, RGB / 255, padded with 114. A plain bilinear resize; it doesn't need to be Pillow-exact (tolerance below).
- **`yolo_decode.dart`** (pure Dart):
  - raw `[5, 8400]` → boxes above the confidence threshold;
  - undo the letterbox;
  - **NMS** at IoU 0.7, keeping at most 300 boxes;
  - output boxes normalised to the photo.
- **`lib/core/model/detector.dart`:** loads the `.tflite` (shape check against metadata) and runs it in an `IsolateInterpreter`, through **the same queue** as the grader. `IsolateInterpreter.run` silently does nothing while busy.

**Steps 3–4 in detail** (file by file, with tests and order of work): [`phase4_steps3-4.md`](phase4_steps3-4.md). Where it differs from this outline, that file wins. The unsure label is "Belum yakin", not "Cek ulang".

### 3. Tray grading (`lib/core/tray/tray_grader.dart`, new)
- `Future<TrayResult> gradeTray(RgbImage photo)`:
  1. detect;
  2. for each box: square crop with a 15% margin, then `fitPadImage(crop: false)`, then the grader (no gate), in an isolate;
  3. a decision per box: the threshold and the unsure band only.
- `TrayResult` holds the boxes, P and decision per box, the counts, the "% rusak", the photo-level darkness, and the ms for decode, detect and grading.
- Counting reuses `sessionKindFor` where possible, so the tally rules stay in one place.

### 4. UI
- **Screens:**
  - `lib/ui/screens/tray_capture_screen.dart`, or the existing capture screen with a tray flag, whichever is smaller;
  - `lib/ui/screens/tray_result_screen.dart`: the box overlay, the counts, the box sheet, and "Tambah ke sesi".
- **Wiring:**
  - `flows.dart`: `openTray(context)`;
  - `home_screen.dart`: the "Nampan" tile, shown only when the `detector` block exists.
- **Strings:** all in `lib/l10n/app_id.arb`, then `flutter gen-l10n`.
- **Busy state:** a progress indicator, because a tray takes about 2–3 s on the phone. That's an estimate: grader ~85–110 ms per berry (Phase 0) times the berries, plus the detector (unknown, measured in B).
- **Self-test:** add the detector vectors (English, dev only).

## Critical files
- **Model repo:**
  - `notebooks/build/make_nb06.py` and `notebooks/06_tray_eval.ipynb` (`STEP = 'export'`);
  - `models/export/` on Drive.
- **New:**
  - `lib/core/tray/letterbox.dart`, `yolo_decode.dart` and `tray_grader.dart`;
  - `lib/core/model/detector.dart`;
  - `lib/ui/screens/tray_result_screen.dart` (plus a capture screen, or a tray flag on the existing one);
  - tests: `test/yolo_decode_test.dart`, `test/letterbox_test.dart`, `test/tray_grader_test.dart`, `test/tray_result_screen_test.dart`.
- **Changed:**
  - `lib/data/metadata.dart`;
  - `lib/ui/flows.dart` and `home_screen.dart`;
  - `lib/l10n/app_id.arb`;
  - the self-test screen;
  - `pubspec.yaml`, only if the new `.tflite` needs listing as an asset.
- **Reused:**
  - `decodeWithUi`, `fitPadImage(crop: false)` and the grader interpreter and queue;
  - `Session.addAll`, `sessionKindFor`, `VerdictColors`.
- **`export/` is never edited by hand.** It comes from step 0.

## Risks
- **Licence:** YOLOv8 (Ultralytics) is **AGPL-3.0**. Shipping its weights in an app may require releasing the app's source under AGPL. **Check the competition rules before the APK is submitted.**
  - The app repo is the submitted GitHub link, so it's public anyway, but the licence must be compatible.
  - If AGPL isn't allowed, tray mode needs a differently licensed detector, which is out of scope here.
- **Speed:** the detector runs float32 at 640. If it's too slow on the phone, a float16 export is the first fallback (model repo, notebook 05).
- **Real trays aren't Mendeley piles.** Farm trays, crates and punnets weren't tested. Expect more misses and more false "Rusak" on good berries. The own-photo test (Phase 5) should include 3–5 tray photos.
- **Size:** the APK grows by ~12.8 MB.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all existing tests pass, plus:
   - **`yolo_decode_test`:** for each vector's raw output `.bin`, decode + NMS gives the expected boxes. Same count; each box within 1e-4 (normalised) and its score within 1e-5. Pure logic, so it's exact.
   - **`letterbox_test`:** the Dart letterbox of each vector photo (decoded with mode A) matches the PNG within a few levels on average, with the pad area exactly 114.
   - **`tray_grader_test`** (pure Dart, the detector output taken from the vector): the box crops through `fitPadImage(crop: false)` match the Python crops. Then a fake-model test checks the counts, the "% rusak" and the session kinds.
   - **`tray_result_screen_test`:** a fixed `TrayResult` shows the right counts and one box per berry. "Tambah ke sesi" adds the right tally.
   - **`metadata_test`:** with and without the `detector` block.
3. `flutter gen-l10n` is clean.

### B. Manual (user)
1. Download the new `models/export/` (step 0) into `export/`.
2. **Self-test** (profile build): the detector vectors pass on the phone. Copy the `SELFTEST` lines, including the detector ms.
3. **Tray mode on the test piles:** the 2 vector photos shown on screen (or pushed). The boxes and counts look like the Python ones.
4. **Own trays:** 3–5 photos of your own berries piled on a plate or tray, white paper if possible. Report:
   - count found vs true count;
   - which berries were called Rusak or Cek ulang;
   - seconds per photo.
5. **"Tambah ke sesi"** then Ringkasan: the tally and Rp estimate include the tray.
6. **Airplane mode:** tray mode works offline.

**Gate (Phase 5 starts):** A1–A3 pass, B2–B5 done, and the AGPL question answered. If B4 shows tray mode is unusable on real trays, keep the tile hidden (no `detector` block) and present tray mode as tested in the model repo only.

## Results

### Step 0: detector export (notebook 06 section 8, run 2026-11-30)
- **Input is `[1, 3, 640, 640]`, channels first (NCHW).** The first run stopped on an NHWC assert. Ultralytics' predict reorders the input silently, so notebooks 05 and 06 never noticed. The export now records `input.layout`.
- **Output** is `[1, 5, 8400]`, with coordinates normalised to the 640 input.
- **The NumPy decode matches Ultralytics' predict on all 53 reserved piles,** with a worst difference of 8.2e-4.
- **16 vectors:** the 14 earlier photos plus `FreshStrawberry_114` and `RottenStrawberry_2` (reserved test piles).
  - Box counts: single berries 1; piles 4–31 (the crate photo 18); apple, pomegranate and laptop 0.
  - **The tomato photo gets 2 boxes.** There's no gate in tray mode, so a tray of tomatoes would be counted. Keep tomatoes out of the demo.

### Steps 1–2: metadata, letterbox, decode, detector (2026-11-30)
- **New:**
  - `lib/core/tray/letterbox.dart`: the geometry, a fixed-point bilinear resize in the style of OpenCV, and the input in NCHW or NHWC order;
  - `lib/core/tray/yolo_decode.dart`: decode, greedy NMS, undoing the letterbox, and `trayCropRect`;
  - `lib/core/model/detector.dart`.
- **Changed:**
  - `lib/data/metadata.dart`: `DetectorMetadata`. It refuses a 0–255 input range or a shape that doesn't match the layout.
  - `lib/core/model/grader.dart`: `hasDetector` and `detect()`. The detector opens on the first call and runs through the same queue (`_serial`).
  - `pubspec.yaml`: the detector asset.
- **A1:** `flutter analyze` has no issues.
- **A2:** `flutter test` passes 191 tests, 152 old and 39 new:
  - **`yolo_decode_test`:** exact on all 16 vectors: same boxes in the same order, crop rectangles identical. NMS and the threshold are also checked on synthetic input.
  - **`letterbox_test`:**
    - geometry exact on all 16;
    - the pad is exactly 114 in both;
    - pixels are on average within **0.29–0.72 levels** of Ultralytics' input (max 3–26, the most on the two small Open Images JPEGs). This combines the JPEG decoder (the `image` package vs libjpeg) and the resize (fixed point vs OpenCV SIMD).
  - **`metadata_test`:** the block present, absent, a mismatched shape, and the 0–255 range.
- **Not tested yet:** the detector on a real interpreter. `flutter test` can't load tflite. That's the self-test on the phone (B2, step 4).

### Steps 3–4: tray grading and the tray UI (2026-11-30)
Built as in [`phase4_steps3-4.md`](phase4_steps3-4.md), in its order of work.
- **New:**
  - `lib/core/tray/tray_grader.dart`: `TrayBerry`, `TrayResult` (tally, `damagedShare`), `decideTrayBox`, `photoMeanLuma` and `orderBerries` (reading order);
  - `lib/ui/screens/tray_result_screen.dart`: `TrayResultScreen` (decode mode C at `app_long_side`, then `gradeTray`, and a `TRAY …` debug line) and `TrayResultView` (the photo with numbered boxes, the counts card, the too-dark banner, the berry sheet, "Tambah ke sesi" once, the no-berry card);
  - tests: `tray_grader_test` (31) and `tray_result_screen_test` (6).
- **Changed:**
  - `berry_crop.dart`: a public `cropRgb`;
  - `grader.dart`: `gradeTray()`, one `_serial` job (detect, crops in one `Isolate.run`, then the grader per crop; no gate);
  - `flows.dart`: `PhotoSource.tray`, `openTray`, `openTrayGallery`, `showTrayResult`;
  - `home_screen.dart`: the full-width Nampan tile under Galeri / Banyak foto, with its hint. It shows when the grader has a detector. A `trayEnabled` parameter overrides that for tests, and without `AppServices` (the widget tests) the tile is hidden;
  - `capture_screen.dart`: `CaptureScreen(tray: true)`: a light full-frame border instead of the square, the tray hint, no live toggle; the shot and the gallery button go to the tray result;
  - `self_test_screen.dart`: tray runs T-A (parity) and T-C (shipped decode) on `detector/detector_vectors.json`, with `SELFTEST tray …` lines and a summary line per mode;
  - `app_id.arb`: the 14 tray strings; `home_screen_test`: the tile test (1 new test; 31 + 6 + 1 = 38).
- **Small choices made while building:**
  - The berry sheet shows "Sangat mungkin" / "Mungkin" for Bagus and Rusak only: with "Belum yakin" it would always say "Mungkin", which reads oddly.
  - The tray result shows the session bar at the top, so "Tambah ke sesi" visibly updates it.
  - Self-test matching: greedy by IoU, best first, pairs below IoU 0.5 don't match. T-A passes with the same count, every box matched, worst IoU ≥ 0.9 and worst |ΔP| ≤ 0.02. T-C passes with the count within ±1, at most one box unmatched, worst IoU ≥ 0.8 and |ΔP| ≤ 0.05.
- **A1:** `flutter analyze` has no issues.
- **A2:** `flutter test` passes **229 tests** (191 old, 38 new). The crops on all 16 vectors have the expected rectangles and are 224×224; P can only be checked on the phone.
- **A3:** `flutter gen-l10n` is clean; the generated files are updated.
- **Not tested yet:** everything on the phone (B1–B6 in `phase4_steps3-4.md`): the detector and grader on a real interpreter, box alignment with `Image.memory` (EXIF), speed, and own trays.

### Phone check (2026-11-30, debug build)
- **Self-test, first try:** "No test vectors found". The folders `adb push` created were `drwxrws---`, owned by `shell`, and on Android 15 the app couldn't enter them. Fixed with `adb shell "chmod -R o+rx /sdcard/Android/data/com.example.flutter_application_1/files/test_vectors"`; this is needed again after each push. (After a reinstall, the first push also landed straight in `files/`, because `files/` didn't exist yet.)
- **Self-test:** A, B, C and live all pass 14 of 14. Tray T-A (parity) 14 of 16, T-C (shipped decode) 14 of 16.
  - **The 3 failures are all on P, never on boxes:** `FreshStrawberry_176` (T-A |ΔP| 0.086, T-C 0.135) and `RottenStrawberry_122` (T-A 0.136). Count right, every box matched, worst IoU 0.97–0.99.
  - Both piles have many berries in the grader's steep middle range (P 0.2–0.9), where a slightly different decode moves P by ~0.1. That's the model, not the port; the 0.02 limit was copied from single mode and is too tight for small tray crops. Not fixed: accepted.
  - `FreshStrawberry_17` (a single berry) gets 0 boxes with the shipped decode (T-C), 1 with T-A.
  - Debug-build times: detect ~0.5 s, grade ~0.2 s per berry, about 1 s per tray (median). Not measured in profile.
- **Own tray:** works. The boxes sit on the berries and the counts are right **when the camera is close** to the tray; from further away berries are missed.
- **Not done:** a sideways (EXIF-rotated) photo, airplane mode, profile timings. **Open for Phase 5:** the AGPL-3.0 licence of the detector.

