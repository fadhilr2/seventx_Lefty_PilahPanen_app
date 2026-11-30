# Phase 4, steps 3–4: tray grading and the tray UI (implementation plan)

**Status:** implemented 2026-11-30 (results in [`phase4.md`](phase4.md) → "Steps 3–4"). Phone check done 2026-11-30 (results in `phase4.md`).

**Parent plan:** [`phase4.md`](phase4.md) has the context, the measured numbers and the risks. Steps 0–2 are done there: 191 tests pass, and `Grader.detect()`, `decodeYolo()` and `trayCropRect()` exist and are tested.

This file says exactly what to build, file by file, in order. Each part ends with its tests, so you can stop after any part with the suite still green.

## Changes from `phase4.md` (decided while writing this plan)

1. **The unsure label is "Belum yakin", not "Cek ulang".** The app already says "Belum yakin" everywhere: the outcome card, the session bar and the summary. A second word for the same thing would confuse.
2. **Per-box decision = the threshold and the unsure band only.** There are no per-box dark, blurry, background or gate checks; notebook 06 measured the pipeline without them.
   - Small crops get padded, so a per-box sharpness check would misfire.
   - Darkness is checked once, on the whole photo, and shown as a warning.
3. **One queued job per tray.** `Grader.gradeTray()` does detection and grading inside **one** `_serial` job.
   - **Don't call `detect()` or `grade()` from inside a `_serial` job:** the queue would wait for itself, and the app hangs.
4. **Camera:** the existing `CaptureScreen`, with a `tray` flag: no square guide and no live toggle, a tray hint, and the shot goes to the tray result. There's no new camera screen.

## Step 3: tray grading

### 3a. Make the crop helper public: `lib/core/preprocess/berry_crop.dart`
- Add `RgbImage cropRgb(RgbImage img, List<int> box) => _crop(img, box);`. It needs a doc comment: `box` is `[x0, y0, x1, y1]` in pixels, x1/y1 exclusive.
- Nothing else changes, so `berry_crop_test` must still pass.

### 3b. Pure tray logic: `lib/core/tray/tray_grader.dart` (new, no Flutter, no tflite)

```dart
/// One berry in a tray photo.
class TrayBerry {
  final Detection detection;   // box normalised to the photo, detector score
  final List<int> rect;        // trayCropRect(...) in photo pixels
  final double p;              // P(damaged) from the grader
  final Decision decision;     // decideTrayBox(p, ...)
  final Uint8List pixels;      // the 224x224 RGB the grader saw (for the box sheet)
  int number = 0;              // 1-based, in reading order (set by orderBerries)
}

class TrayResult {
  final int photoWidth, photoHeight;
  final List<TrayBerry> berries;      // in reading order, numbered 1..n
  final bool tooDark;                 // whole-photo mean luma < DecisionConfig.minLuma
  final int msDetect, msCrop, msGrade;
  Tally get tally;                    // Tally.of(berries.map((b) => sessionKindFor(b.decision, verdictShown: false))...)
  int get count => berries.length;
  /// Damaged share over berries with a verdict (Bagus or Rusak); null when none has one.
  double? get damagedShare;
}
```

**Functions** (all pure, all unit-tested):
- **`Decision decideTrayBox(double p, double threshold, DecisionConfig config)`:**
  - verdict = `p >= threshold ? damaged : good`;
  - `veryLikely` follows the same rule as `decide()`;
  - outcome = `unsure` if `config.unsureLow <= p < config.unsureHigh`, otherwise the verdict.
  - It never returns noBerry, tooDark, blurry, busyBackground or notStrawberry.
- **`double photoMeanLuma(RgbImage img)`:** the mean of 0.299 R + 0.587 G + 0.114 B. To stay fast, sample every 4th pixel in x and y. It's compared with `config.minLuma` (50), the same luma rule single mode uses.
- **`List<TrayBerry> orderBerries(List<TrayBerry> b)`:** reading order, so the numbers on screen run top-left to bottom-right.
  - Group by rows: two boxes share a row when their centre y differs by less than half the median box height.
  - Sort rows by y, and each row by centre x. Set `number` 1..n.

**`lib/core/revenue.dart`:** no change. `sessionKindFor(decision, verdictShown: false)` already maps good → good, damaged → damaged, unsure → unsure.

### 3c. Grade a tray: `lib/core/model/grader.dart`

Add one public method, plus a top-level isolate helper (top-level, so the closure can't capture `this`):

```dart
/// Tray mode: find the berries, crop each one (square, crop_margin), grade each crop as is.
/// One queued job: detection, crops and grading never interleave with grade()/gradeFrame().
Future<TrayResult> gradeTray(RgbImage photo) {
  final m = meta.detector;
  if (m == null) throw StateError('no detector');
  return _serial(() async {
    _detector ??= await Detector.open(m, exportDir: _exportDir, threads: _threads);
    final det = await _detector!.detect(photo);            // NOT this.detect(): that would queue again
    final rects = [for (final d in det.detections) trayCropRect(d, photo.width, photo.height, m.cropMargin)];
    final prep = await Isolate.run(() => _trayCrops(photo, rects, meta.crop));  // see below
    final ps = <double>[];
    for (final fp in prep.crops) { ps.add(await _run1(_isolate, fp.input)); }  // grader only, no gate
    // build TrayBerry list with decideTrayBox(p, meta.threshold, config), orderBerries, TrayResult
  });
}
```

- **`_trayCrops`** (top-level, runs in the isolate):
  - for each rect: `fitPadImage(cropRgb(photo, rect), crop, crop: false)`;
  - also `photoMeanLuma(photo)`.
  - It returns the `FitPadResult`s and the luma. Capture only `photo`, `rects` and `crop` in the closure: plain data, so it's safe to send.
- **Zero detections:** return a `TrayResult` with no berries. That's not an error; the UI shows the "no berry found" card.
- **Timing:** `msDetect` = letterbox + inference + decode from `DetectResult`; `msCrop` = the isolate step; `msGrade` = the sum of grader calls.
- `detect()` from step 2 stays: the self-test uses it.

### 3d. Tests for step 3
- **`test/tray_grader_test.dart`** (pure Dart, no tflite):
  1. **`decideTrayBox`:**
     - p = 0.10 → good, veryLikely false;
     - p = 0.01 → good, veryLikely true;
     - p = 0.20 → unsure (verdict good);
     - p = 0.30 → unsure (verdict damaged);
     - p = 0.40 → damaged (the band's upper edge is exclusive);
     - p = 0.95 → damaged, veryLikely true.
     - These use `metadata.json`'s threshold (0.2611) and `DecisionConfig.standard`.
  2. **Tally and share:** 3 good + 2 damaged + 1 unsure berries give `Tally(good: 3, damaged: 2, unsure: 1)` and `damagedShare` 0.4. All unsure gives `damagedShare` null.
  3. **`orderBerries`:** two rows of 3 boxes, given shuffled, come out numbered 1–3 left to right on the top row, then 4–6.
  4. **`photoMeanLuma`:** an all-white image gives 255 ±0.5, all-black 0, and a uniform (100, 150, 50) image gives 0.299·100 + 0.587·150 + 0.114·50 ±0.5.
  5. **Crops against the vectors**, the key parity test. For every vector in `export/test_vectors/detector/detector_vectors.json`:
     - decode the photo with mode A, then `thumbnail(…, 1600)`; the size must equal `app_width` × `app_height`;
     - run `decodeYolo` on its `raw_bin`, then `trayCropRect`, which must equal `crop_rect` (already exact in `yolo_decode_test`);
     - `fitPadImage(cropRgb(photo, rect), crop, crop: false)` must give a 224×224 crop.
     - **The test can't check `p_damaged`:** tflite doesn't run in `flutter test`. Print the crop's mean pixel for each box; P is checked on the phone (step 4c).
- **All existing tests still pass:** `flutter analyze`, then `flutter test`.

## Step 4: UI

### 4a. Strings: `lib/l10n/app_id.arb`, then `flutter gen-l10n`

| Key | Text (Indonesian) |
|---|---|
| `homeTray` | `Nampan` |
| `homeTrayHint` | `Banyak buah, satu foto` |
| `captureTrayHint` | `Foto dari atas. Semua buah masuk bingkai.` |
| `trayTitle` | `Hasil nampan` |
| `trayGrading` | `Mencari dan menilai buah…` |
| `trayCount` | `{count} stroberi` (count: int) |
| `trayBreakdown` | `{good} bagus · {damaged} rusak · {unsure} belum yakin` (3 × int) |
| `trayDamagedShare` | `{percent}% rusak` (percent: int) |
| `trayCautious` | `Mode nampan berhati-hati: periksa ulang buah yang ditandai rusak atau belum yakin.` |
| `trayNoBerry` | `Tidak ada stroberi ditemukan` |
| `trayNoBerryHint` | `Foto dari atas, di tempat terang, dengan alas polos. Semua buah masuk bingkai.` |
| `trayTooDark` | `Foto agak gelap: hasil bisa kurang tepat.` |
| `trayBerry` | `Buah {n}` (n: int) |
| `trayRetake` | `Foto lagi` |

Reuse what exists: `verdictGood`, `verdictDamaged`, `outcomeUnsure` ("Belum yakin"), `batchAdd` ("Tambah ke sesi") and `batchAdded`, plus the "Sangat mungkin" / "Mungkin" strings the result screen uses.

### 4b. Screens and navigation
- **`lib/ui/flows.dart`:**
  - `PhotoSource.tray`;
  - `openTray(context)` pushes `CaptureScreen(tray: true)`;
  - `openTrayGallery(context)` picks one photo (`pickImage`, as is), then `showTrayResult`;
  - `showTrayResult(context, bytes)` pushes `TrayResultScreen(bytes: bytes)`.
- **`lib/ui/screens/home_screen.dart`:** a third `_ActionTile` (`Icons.grid_view_outlined`, `l.homeTray`) that opens `openTray`.
  - Show it **only when `context.read<AppServices>().grader.hasDetector`**.
  - Layout: keep the row of two tiles (Galeri, Banyak foto) and add the Nampan tile as a full-width tile under it. It's the feature to show off.
- **`lib/ui/screens/capture_screen.dart`:** `const CaptureScreen({super.key, this.tray = false})`. When `tray` is true:
  - no square frame guide; a light full-frame border, plus `captureTrayHint` over the preview;
  - no "Foto | Langsung" toggle (`if (liveModeEnabled && !widget.tray)`);
  - `_shoot` calls `showTrayResult(context, bytes)` instead of `showResult`;
  - the gallery button calls `openTrayGallery`.
- **`lib/ui/screens/tray_result_screen.dart`** (new):
  - **Grading:** in `initState`, `decodeWithUi(bytes, maxSide: meta.detector!.appLongSide)`, then `grader.gradeTray(image)`. Keep the decode dimensions. Show `CircularProgressIndicator` + `trayGrading` meanwhile (about 2–3 s).
  - **Layout, top to bottom:**
    1. **The photo with the boxes.**
       - `AspectRatio(photoWidth / photoHeight)` → `Stack`: `Image.memory(bytes, fit: BoxFit.fill)` with a `CustomPaint(_BoxPainter)` on top.
       - The painter draws each box (normalised × paint size) as a 3 px rounded rect, in `VerdictColors.good`, `damaged` or `unsure`, with a filled circle in the same colour holding `number` in white.
       - `Image.memory` applies EXIF orientation the same way `decodeWithUi` does, so the boxes line up (check this in B3).
    2. **Counts card:**
       - `trayCount` large;
       - `trayBreakdown`;
       - `trayDamagedShare` (hidden when `damagedShare` is null), coloured `VerdictColors.damaged`;
       - `trayCautious` in small text;
       - `trayTooDark` as an amber banner when `tooDark`.
    3. **Buttons:** `FilledButton` with `batchAdd`, then `OutlinedButton` with `trayRetake` (pops back to the camera).
  - **Tap a box:**
    - `GestureDetector.onTapUp` → normalise the tap → pick the **smallest** box containing it (boxes can overlap) → `showModalBottomSheet`.
    - The sheet shows `trayBerry(n)`, `CropPreview(pixels, 224)`, the verdict word ("Bagus", "Rusak" or "Belum yakin") with "Sangat mungkin" / "Mungkin", and P to 2 decimals, in small text.
  - **No berries:** an outcome card with `trayNoBerry` + `trayNoBerryHint`, and only the `trayRetake` button.
  - **"Tambah ke sesi":**
    - `context.read<Session>().addAll(result.berries.map((b) => sessionKindFor(b.decision, verdictShown: false)).whereType<SessionKind>())`;
    - the button then turns into `batchAdded`, disabled, so a tray can't be added twice;
    - the `SessionBar` updates by itself.
  - **Debug log:** `debugPrint('TRAY n ${r.count} ${r.tally} share ${r.damagedShare} ms detect ${r.msDetect} crop ${r.msCrop} grade ${r.msGrade}')`. It's read in B4.
- **Out of scope** (as in `phase4.md`): "Salah?" per box, live tray mode, editing boxes.

### 4c. Self-test: `lib/ui/screens/self_test_screen.dart` (English, dev only)
- **When:** after the existing runs, if `${dir.path}/detector/detector_vectors.json` exists. The same `adb push export/test_vectors …` already copies the `detector/` folder.
- **For each detector vector, run two modes:**
  - **"T-A" (parity):** `decodeWithImagePkg` in `Isolate.run`, then `thumbnail(…, appLongSide)`, then `grader.gradeTray`.
    - Expect: **the same box count**; each expected box matched at IoU ≥ 0.9; `|p − p_damaged| ≤ 0.02`.
  - **"T-C" (shipped):** `decodeWithUi(bytes, maxSide: 1600)`, then `grader.gradeTray`.
    - Expect: **count within ±1**; matched boxes at IoU ≥ 0.8; `|p − p_damaged| ≤ 0.05`.
    - Mode C resizes differently from Pillow, so this is a sanity check, not parity.
- **Log line:**
  - `SELFTEST tray <mode> <file> PASS|FAIL n <got> (want <want>) matched <k> worst IoU <x> worst dp <y> ms detect <a> crop <b> grade <c>`.
  - The summary line adds tray pass counts and the median ms per tray.
- **Matching:** greedy, by IoU, best first, each expected box used once (the same rule as notebook 06).

### 4d. Tests for step 4
- **`test/tray_result_screen_test.dart`:**
  - **Setup:** a 1080×2400 view at dpr 2.625, like `result_screen_test`. Build `TrayResultView`, the stateless part of the screen, from a hand-made `TrayResult` and a small solid-colour PNG as the photo bytes. To make that possible, split the screen into `TrayResultScreen` (loads and grades) and `TrayResultView` (draws a given result), the same pattern as `ResultScreen` / `ResultView`.
  - **Assertions:**
    1. 5 berries (3 good, 1 damaged, 1 unsure) show "5 stroberi", "3 bagus · 1 rusak · 1 belum yakin" and "25% rusak".
    2. Tapping "Tambah ke sesi" adds `Tally(3, 1, 1)` to a `Session` backed by mock `SharedPreferences`; the button then shows "Sudah ditambahkan" and is disabled.
    3. 0 berries shows `trayNoBerry`, and there's no add button.
    4. `tooDark: true` shows the `trayTooDark` banner.
- **`test/home_screen_test.dart`:** the Nampan tile shows when the metadata has a detector. If the existing test can't swap metadata, check `hasDetector` in a small unit test instead.

## Order of work (each part leaves the suite green)
1. 3a + 3b + the pure tests in 3d (`tray_grader_test` items 1–4).
2. 3c `gradeTray`, plus item 5 (crops against the vectors).
3. 4a strings → `flutter gen-l10n`.
4. 4b `TrayResultView` + `TrayResultScreen`, plus `tray_result_screen_test`.
5. 4b flows + home tile + `CaptureScreen(tray:)`.
6. 4c self-test.
7. `flutter analyze` and `flutter test`. Then append the results to `phase4.md`, as with every phase.

## Verification

### A. Automated
1. `flutter analyze`: no issues.
2. `flutter test`: the 191 existing tests plus the new ones in 3d and 4d all pass.
3. `flutter gen-l10n` is clean, and the generated files are committed.

### B. Manual (user, profile build first, then release)
1. **Self-test:**
   - Push the vectors again: `adb push export/test_vectors /sdcard/Android/data/com.example.flutter_application_1/files/`.
   - Run **Self-test (dev)**. All `SELFTEST tray T-A` lines must PASS; T-C may show a count off by one.
   - Send the `SELFTEST tray` lines and the summary.
2. **Home:** the Nampan tile shows, and it opens the camera without the square guide and without the live toggle.
3. **Boxes line up:** photograph `FreshStrawberry_114.jpg` shown on a PC screen, or pick it from the gallery after copying it to the phone.
   - Every box sits on a berry.
   - Also try a photo taken **sideways** (rotated phone), to check the EXIF orientation of `Image.memory` against the decode.
4. **Own trays:** 3–5 photos of your own berries on a plate or tray, from above, on a light background. For each, note:
   - the true count vs the app's count;
   - which berries were Rusak or Belum yakin;
   - the `TRAY … ms` line, or the seconds.
5. **"Tambah ke sesi":** the session bar and Ringkasan include the tray. Tapping twice isn't possible.
6. **Airplane mode:** steps 3–5 work offline.

**Done when:** A1–A3 pass, B1–B6 are done, and the results are appended to `phase4.md`. Then Phase 5 (`phase5.md`) can start.
