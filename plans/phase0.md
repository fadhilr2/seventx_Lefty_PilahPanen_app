# Phase 0: prove the model and the crop on a real phone

> **On approval, the only action is to save this plan as `plans/phase0.md`** in the app repo
> (`seventx_prototype_app/flutter_application_1/plans/`). Nothing below is implemented until
> the user asks for it separately.

## Context

The model work is done (model repo `../../seventx_prototype/`). The app repo is the default Flutter
counter app plus `export/` (the downloaded `models/export/`). Phase 0 of `04_app.md` is the gate:
before any UI, prove that **the Dart crop matches `preprocess.py`** and that **the shipped
`.tflite` gives the same P on a real Android phone**, fast enough (≤ ~2 s/photo). If this fails,
everything later is built on wrong inputs, so nothing else starts until its checks pass.

Fixed decisions (already agreed):
- Folder and package names stay as they are (`flutter_application_1`, `com.example.flutter_application_1`). Extra platform folders stay.
- `export/` is read-only. The pubspec points straight at it. `export/tflite_variants/` is git-ignored.
- Model contract (from `export/metadata.json`, never hard-coded): input Float32 `[1,224,224,3]`,
  RGB **0–255, no /255**; output `[1,1]` = P(damaged); damaged if `P >= threshold.value` (0.2611).
- Pass criteria (`export/test_vectors/test_vectors.json`): box within **1% of the longer side**,
  P within **0.02** of `p_damaged_tflite`.

## Scope

In: assets and packages, the Dart crop port, metadata parsing, the grader (model loaded once,
inference in an isolate), JPEG decoding, the crop test, a Node/Python cross-check, a self-test
screen, timing, and a release APK that installs.
Out (later phases): camera, gallery, quality checks, decision/unsure band, UI screens, ARB strings, signing.

## Steps

### 1. Packages and assets (`pubspec.yaml`)
- `flutter pub add tflite_flutter image path_provider`.
- Assets: `export/strawberry_2class.tflite`, `export/metadata.json`, `export/labels.txt`.
  **Not** `test_vectors/` (they aren't bundled).
- Android: raise `minSdk` in `android/app/build.gradle.kts` if `tflite_flutter` needs it (check
  its README). No other manifest changes; the main manifest already has no INTERNET permission.

### 2. Metadata (`lib/data/metadata.dart`)
- `ModelMetadata.fromJson`: version, model file, input shape, threshold, the `crop` block → `CropParams`
  (maskSize 256, diffMin 60, satMin 70, lineFrac 0.8, pctLo/pctHi 1/99, margin 0.15, minPixels 50, size 224), attribution.
- `CropParams` also has a `const` default equal to the values above, **only** for tests of
  helpers. The app always builds it from the JSON.
- On load, check that `labels.txt` equals `metadata.labels` (`good`, `damaged`). If they differ, fail loudly.

### 3. Crop port (`lib/core/preprocess/berry_crop.dart`): pure Dart, no Flutter imports
Port `export/preprocess.js` line for line. Keep the function boundaries of `preprocess.py`.
- `class RgbImage { int width, height; Uint8List px; }` (packed RGB, 3 bytes per pixel).
- `List<int>? berryBox(RgbImage img, CropParams p)`.
- `FitPadResult fitPadImage(RgbImage img, CropParams p, {bool crop = true})` returns
  `pixels` (224·224·3 `Uint8List`), `input` (`Float32List`, the same values with no /255) and `box`.
- Private helpers mirror the JS: `_coeffs`, `_resample` (bicubic / lanczos), `_reduce`,
  `_thumbnail` (the reducing_gap pre-reduction and the aspect rounding), `_borderMedian`,
  `_percentile` (numpy linear), `_roundHalfEven` (Python `round`), `_crop`.
- Points where Dart differs from JS, where porting bugs hide:
  - Fixed-point sums are `int` (64-bit). Replace `Math.floor(ss / (1<<22))` with `ss >> 22`, an arithmetic shift, which floors negatives too. Coefficients use `(k * (1<<22) + (k<0 ? -0.5 : 0.5)).truncate()`.
  - `Math.fround`: HSV saturation goes through a `Float32List(1)` round-trip before `* 255` and truncation.
  - JS `Math.trunc(x) || 1` becomes `x.truncate() == 0 ? 1 : x.truncate()`.
  - Use `Float64List` for the medians and sorts, and `Int32List` for the bounds.
  - The background (`bg`) for padding is `borderMedian(full image)` truncated. The mask's `bg` is the border median of the 256×256 copy, not truncated.

### 4. Decoding (`lib/core/decode.dart`)
Two decoders, both returning an upright `RgbImage`:
- `decodeWithImagePkg(bytes)`: `image` package `decodeJpg` + `bakeOrientation`, then RGB bytes. It is pure Dart, so it runs inside an isolate and in `flutter test`.
- `decodeWithUi(bytes, {int? maxSide})`: `ui.instantiateImageCodec` (with an optional
  target size for the ≤1,600 px variant), then `toByteData(rawRgba)`, then dropping alpha. It runs on the main isolate.
Which one ships is decided by the measurements in step 7 (see `04_app.md` §2).

### 5. Grader (`lib/core/model/grader.dart`)
- `Grader.load()`: read the metadata and labels from assets, then `Interpreter.fromAsset('export/strawberry_2class.tflite', options: threads 4)`, wrapped in `IsolateInterpreter`. Assert that the input tensor is `[1,224,224,3]` float32 and the output is `[1,1]`.
- `Future<GradeResult> grade(RgbImage img)`: `Isolate.run(() => fitPadImage(...))`, then
  `isolateInterpreter.run(input reshaped [1,224,224,3], output [1,1])`.
  `GradeResult(p, box, pixels, msCrop, msInfer)`.
- **Fallback, only if `tflite_flutter` won't load or run:** a Kotlin platform channel to the
  Android TFLite Interpreter. The crop and grader API stay the same.

### 6. Tests (computer)
- `test/berry_crop_test.dart`: for each of the 10 vectors in `test_vectors.json`, read the file from
  `export/test_vectors/` (dart:io; `flutter test` runs from the project root), decode it with
  `decodeWithImagePkg` and run `fitPadImage` with `CropParams` from `export/metadata.json`. Check that:
  - the decoded width and height equal the JSON values (this proves EXIF is applied);
  - the box is within 1% of the longer side (null boxes must match null);
  - the mean and std of the 224×224 pixels are within **±1.0** of the JSON. Print the actual
    differences, because the gap comes from the decoder (the `image` package vs Pillow's libjpeg).
- `test/berry_crop_helpers_test.dart`: `_roundHalfEven` (0.5→0, 1.5→2, 2.5→2), percentile,
  even/odd median, a uniform image giving a `null` box, and a small image that skips the thumbnail.
  Use `@visibleForTesting` wrappers.
- **Pixel-exact cross-check** (`tool/crosscheck/`). This separates porting errors from decoder
  differences, which the 1% box tolerance would hide.
  - A Dart test (tag `crosscheck`) writes the decoded RGB and the Dart 224×224 output for each vector to `build/crosscheck/`.
  - `tool/crosscheck/check.mjs` (Node) loads `export/preprocess.js`, runs it on the **same** decoded RGB, and compares the results. The target is a max abs diff ≤ 1 and an identical box.
  - `tool/crosscheck/check.py` does the same with `export/preprocess.py` (`Image.fromarray` on the raw RGB, then `fit_pad_image`).
  - Node 26 and Python with Pillow 12 / NumPy 2.4 are installed on this machine.

### 7. Self-test screen (`lib/ui/screens/self_test_screen.dart`) and a minimal `main.dart`
- `main.dart`: a minimal app whose home screen has one button, **Self-test**. It is shown when
  `!kReleaseMode`, so it also works in **profile** builds, where timings are meaningful (debug JIT times are not).
- Reads `test_vectors.json` and the JPEGs from
  `getExternalStorageDirectory()/test_vectors/`, which is
  `/sdcard/Android/data/com.example.flutter_application_1/files/test_vectors/`.
- For each vector and each decode mode (**A** `image` package full size, **B** dart:ui full size,
  **C** dart:ui ≤1,600 px), it shows:
  - the decoded size against the JSON (the EXIF check);
  - box pass/fail (for mode C, the box is scaled back to full-size coordinates first);
  - P against `p_damaged_tflite`, pass/fail at 0.02, and the verdict against the label;
  - ms for decode, crop and inference, and the total.
- A summary row: all pass / number failed, and the median total ms per mode.
- Shows a clear message if the folder is missing, with the `adb push` command.

### 8. Release APK
- **The user runs** `flutter build apk --release` (debug signing is fine for Phase 0; real signing
  is Phase 4). Claude doesn't run release builds; it only inspects the APK once it exists.

## Critical files
- New: `lib/core/preprocess/berry_crop.dart`, `lib/core/decode.dart`, `lib/core/model/grader.dart`,
  `lib/data/metadata.dart`, `lib/ui/screens/self_test_screen.dart`, `test/berry_crop_test.dart`,
  `test/berry_crop_helpers_test.dart`, `tool/crosscheck/check.mjs`, `tool/crosscheck/check.py`, `plans/phase0.md`.
- Changed: `pubspec.yaml`, `lib/main.dart`, maybe `android/app/build.gradle.kts` (minSdk).
- Reference, read only: `export/preprocess.js` (port source), `export/preprocess.py` (spec),
  `export/metadata.json`, `export/test_vectors/test_vectors.json`.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: the crop test passes on all 10 vectors (box ≤ 1%, mean/std ±1.0, sizes match), and the helper tests pass.
3. Cross-check: `flutter test --tags crosscheck`, then `node tool/crosscheck/check.mjs` and
   `python tool/crosscheck/check.py`. Dart = JS = Python on the same RGB (max diff ≤ 1, same boxes).
4. After the user's release build (B0): `aapt dump permissions build/app/outputs/flutter-apk/app-release.apk`
   shows **no INTERNET**.
5. If a phone is attached (`adb devices`): push the vectors, `flutter run --profile`, and read the self-test results from the log.

### B. Manual (user, on a mid-range Android phone)
0. Run `flutter build apk --release` and confirm it succeeds (then Claude runs A4).
1. Enable USB debugging and connect the phone. Push the vectors:
   `adb push export/test_vectors /sdcard/Android/data/com.example.flutter_application_1/files/`
2. `flutter run --profile`, open **Self-test**, then **Run**. Expect all 10 to pass (box and P) in mode A
   and mode B, and the total **≤ ~2 s/photo**. Note whether mode C (≤1,600 px) still passes on P, and note its time.
3. Take a **portrait photo of a strawberry with the phone camera**, copy it into the same folder, and check
   that it decodes upright in mode B (EXIF). (The self-test lists extra JPEGs without JSON entries as "no reference": it shows the size, the box and P only.)
4. Uninstall the app, then install the release APK on a phone that never had it
   (`adb install build/app/outputs/flutter-apk/app-release.apk`, or copy the file over) and check that it opens.
5. Copy the timings (decode, crop and inference ms, plus the chosen decode mode) into `MODEL_PLAN.md`
   in the model repo. Claude will supply the lines.

## Results (2026-11-28)

- **A1–A3 passed.** `flutter analyze` is clean, and `flutter test` passes 21/21. The crop on the 10 vectors is within 1% on the box, and within 0.5 on mean/std.
  - Cross-check: Dart vs `preprocess.py` max diff 1 (≤21 of 150,528 values). Dart vs `preprocess.js` max diff 2.
  - Change from the plan: the Dart `reduce` copies Pillow's fixed-point rounding (Reduce.c). `preprocess.js` doesn't, which is why it is "within a level or two" of Pillow. So the Dart port follows Python, not JS, and `check.py` is the strict check.
  - Change from the plan: the cross-check dump is `tool/crosscheck/dump_test.dart`, run by path, not by tag.
  - Change from the plan: the helpers are in `lib/core/preprocess/pillow_ops.dart`.
- **Android build fix:** `tflite_flutter` 0.12.1 sets Java 11 and no Kotlin target. `android/build.gradle.kts` pins its Kotlin `jvmTarget` to 11.
- **Emulator (Pixel 6 AVD, debug):** all 30 runs pass (10 vectors × modes A/B/C).
- **Phone (profile build): all 30 pass.** Median ms/photo: **A 1,470, B 1,002, C 398**. Mode C splits into decode ~110–140, crop ~150–190 and infer ~85–110.
  - Largest mode-C box drift: RottenStrawberry_193, 35 px of the 40 px allowed. P and the verdict are unaffected.
- **Decision: the app decodes with mode C** (dart:ui, longer side ≤ 1,600 px). Mode B is the fallback.
- **B3 (EXIF on a phone photo):** not done (no strawberry at hand). Moved to Phase 1, where the capture screen shoots portrait photos.
- **B0 / B4 (release APK):** built (72 MB); installed on the phone; it opens and shows "Fase 0".
- **A4:** passed, no INTERNET permission. The first build also had READ_PHONE_STATE and READ/WRITE_EXTERNAL_STORAGE.
  - The manifest merger implied them because `org.tensorflow.lite.gpu.api` declares no targetSdkVersion.
  - They are removed with `tools:node="remove"` in `android/app/src/main/AndroidManifest.xml`. The self-test reads the app's own external folder, which needs no permission.
  - Confirmed on the rebuilt APK (2026-11-28 03:22): the only permission left is the standard `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.

**Phase 0: done.** The open item, B3 (EXIF on a phone photo), is checked in Phase 1.

**Gate:** Phase 1 starts only when A1–A4 and B0, B2–B4 pass. If P fails on the phone while the crop
cross-check passes, the problem is the runtime (tflite_flutter / float16 delegate). Try 1 thread
and no delegate, then the Kotlin fallback.
