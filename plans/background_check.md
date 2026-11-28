# Background check: refuse photos whose background isn't plain and light

**Status:** implemented 2026-11-28; A1–A4 pass. B (phone) still to do.
**Covers:** idea 1 of the model repo's `plans/05_not_strawberry.md` (layer 1 of the chosen fix). Layer 2, the ImageNet gate, is already in the app.

## Context

- **The model and the crop only work on a plain, light background.** Both datasets are photographed that way.
- **Phase 1 showed what happens on other backgrounds.** On a screen, a keyboard or a dark room, `berryBox` treats almost everything as "berry". The box becomes the whole photo, and the grader gives a confident verdict on something it has never seen.
- **The gate catches most non-strawberries, but not the case this check is for:** a real strawberry on a cluttered or dark background. The crop is then wrong, so the verdict can't be trusted.
- **This check enforces the conditions the model needs.** It doesn't decide whether the photo is a strawberry; that's still the gate's job.

The check reads the **border of the 256×256 bicubic copy** that `berryBox` already makes, which is the same border whose median becomes the "background colour". It measures two things:
- **Plainness:** the share of the 1,024 border pixels whose colour is within `diff` (Σ|R,G,B − median| ≤ 60, the crop's own `diffMin`) of the border median. In other words, the share the crop itself would treat as background.
- **Brightness:** the luma of the border median (0.299R + 0.587G + 0.114B).

## Measurement (2026-11-28, Python on the same 256×256 copy)

The model repo's `data/manifest.csv` (1,123 strawberry photos) and the app's 14 test vectors:

| Rule | train (797) | val (165) | test (161) |
| --- | --- | --- | --- |
| plain < 0.3 **or** luma < 100 | 6 rejected (0.8%) | 5 (3.0%) | 1 (0.6%) |
| plain < 0.4 or luma < 100 | 12 (1.5%) | 5 (3.0%) | 8 (5.0%) |
| plain < 0.5 or luma < 100 | 17 (2.1%) | 6 (3.6%) | 14 (8.7%) |

- **With plain < 0.3 or luma < 100, every rejected photo is `multi_berry = 1`** (crates and piles: Fresh 131–150 and 173–177, Rotten 7, 19, 137–150). No single-berry photo in any split is rejected. The app already tells users "one berry".
- **The brightness limit adds nothing on the datasets:** the rejected sets are the same at luma 100, 120 and 150. It's there for real use, such as dark tables and screens.
- **Test vectors:**
  - The 9 single-berry strawberries have plain 0.74–1.00 and luma 207–255.
  - FreshStrawberry_176 (a crate, multi-berry) has plain 0.09 and luma 100, so it's **rejected**.
  - Negatives: the 2 Mendeley fruits (plain 0.66/0.94, luma ~220) pass, as expected, since they're on a white background and are the gate's job. The 2 Open Images photos (luma 65 and 66) are **rejected**.

**Starting thresholds:** plain ≥ **0.30** and border luma ≥ **100**. Both are app settings in `DecisionConfig`, not model contract, and are re-tuned on the phone in B3.

## Steps

### 1. Measure the background in the crop (`lib/core/preprocess/berry_crop.dart`)
- New `class Background { final double plainness; final double luma; }`.
- Split `berryBox` so the 256×256 copy and its border median are computed **once** and shared:
  - a private helper returns the small image plus `bg`;
  - `berryBox(img, p)` keeps its signature and result, so existing tests stay unchanged;
  - new `Background measureBackground(RgbImage small, List<double> bg, CropParams p)` uses the same border order as `borderMedian` (top, bottom, left, right; 1,024 values with the corners counted twice) and `p.diffMin` as the tolerance.
- `fitPadImage` returns the background too: `FitPadResult.background`, never null, because it's measured even when no box is found.
- **No change to the box, the pixels or the input.** The crop contract and `test_vectors` parity are untouched.

### 2. Decision (`lib/core/decision.dart`)
- `DecisionConfig` gets `minBorderPlainness = 0.30` and `minBorderLuma = 100`, with a comment pointing to this plan's table.
- `enum Outcome` gets `busyBackground`.
- `decide(..., Background? background)`. Order: **noBerry > busyBackground > notStrawberry > tooDark > blurry > unsure > verdict.**
  - noBerry stays first: no box means no verdict, and its hint already asks for a plain, light background.
  - busyBackground comes before the gate. When the background is wrong the crop is wrong, so the gate's answer on it means little, and the photo needs fixing first.
  - It **keeps the verdict**, so "Tetap nilai" still works, e.g. for a crate photo.
- `background == null` (old callers, tests) means the check is skipped.

### 3. Grader (`lib/core/model/grader.dart`)
- Pass `fp.background` to `decide` and add it to `GradeResult`.
- The gate and the grader still both run. That's cheap (~25 + ~95 ms) and needed for "Tetap nilai".

### 4. UI and strings
- `lib/l10n/app_id.arb`:
  - `outcomeBusyBackground`: "Alas tidak polos"
  - `outcomeBusyBackgroundHint`: "Letakkan satu buah di alas polos dan terang (mis. kertas putih), lalu foto ulang."
  - Regenerate with `flutter gen-l10n`.
- `result_screen.dart`: show it like the other uncertain outcomes (retake hint, plus "Tetap nilai").
- **Correction log:** add `border_plainness` and `border_luma` to the entry's `quality` map, so exported corrections can re-tune the thresholds.

### 5. Self-test (`lib/ui/screens/self_test_screen.dart`)
- Each row and each `SELFTEST` line shows `plain` and `bgLuma` and the decision.
- **Pass/fail stays as it is** (box, P, gate score). The background values are for reading off the phone, not a pass condition, because the notebook doesn't export them.

### 6. Reproducible measurement
- Copy the scratch script into `tool/bg_stats/bg_stats.py`. It takes the model repo and app paths and prints the table above.
- `tool/crosscheck`: `dump_test.dart` also writes plainness and luma per vector; `check.py` recomputes them with Pillow and allows **±0.01 plainness, ±1 luma** (the Dart crop is within 1 level of Pillow).

## Out of scope
- **Adding this check to the model repo's `preprocess.py` / `metadata.json`.** It's an app-side setting, like the dark and blurry checks. The model repo is only edited when asked.
- **A "mask covers most of the photo" rule.** Close-up test vectors legitimately have box ≈ whole photo.
- **Supporting crates or piles.** They get "Alas tidak polos" plus "Tetap nilai".

## Critical files
- **Changed:**
  - logic: `lib/core/preprocess/berry_crop.dart`, `lib/core/decision.dart`, `lib/core/model/grader.dart`;
  - UI and data: `lib/ui/screens/result_screen.dart`, `lib/ui/screens/self_test_screen.dart`, `lib/data/correction_log.dart` (quality map only), `lib/l10n/app_id.arb`;
  - tools and tests: `tool/crosscheck/*`, `test/decision_test.dart`, `test/result_screen_test.dart`.
- **New:** `test/background_test.dart`, `tool/bg_stats/bg_stats.py`.
- **Reused:** `borderMedian`, `resample` (`pillow_ops.dart`); `CropParams.diffMin`; the "Tetap nilai" path in `ResultView`.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all existing tests pass (the box, pixels and input are unchanged), plus:
   - **`background_test`:**
     - a synthetic white border gives plain 1.0 and luma 255;
     - half the border noisy gives plain ≈ 0.5;
     - a black border gives luma 0;
     - the 14 test vectors: the 9 single-berry strawberries and the 2 Mendeley negatives pass; FreshStrawberry_176 and the 2 Open Images negatives are flagged;
     - the values are printed.
   - **`decision_test`:**
     - busyBackground beats notStrawberry, dark, blurry and unsure;
     - noBerry beats busyBackground;
     - busyBackground keeps the verdict;
     - `background: null` skips the check;
     - edge cases: plain exactly 0.30 and luma exactly 100 pass.
   - **`result_screen_test`:** busyBackground shows "Alas tidak polos" and the hint with no verdict, and "Tetap nilai" reveals the verdict.
3. `python tool/crosscheck/check.py`: plainness and luma match Pillow within ±0.01 / ±1.
4. `python tool/bg_stats/bg_stats.py <model repo> .`: reproduces the table above.

### B. Manual (user)
1. `flutter run --profile`, then the self-test: all 14 rows still pass. The `SELFTEST` lines show FreshStrawberry_176 and the 2 Open Images vectors as `busyBackground`. Mode C time stays ≈ 470 ms; the check adds well under 5 ms.
2. **Galeri, the 14 test vectors:**
   - the 9 single-berry strawberries give the same verdict as before;
   - FreshStrawberry_176 gives "Alas tidak polos", then "Tetap nilai" → Bagus;
   - the Open Images keyboard/screen gives "Alas tidak polos".
3. **Camera, real photos (sets the thresholds):**
   - a strawberry (or any red fruit) on white paper, on a light table and on a dark table: paper and light table should pass, dark table should be refused;
   - a laptop screen and a keyboard: refused.

   Write the `SELFTEST`/correction values down here. If a plain light surface is refused, lower the thresholds in `DecisionConfig`.
4. **Salah? export:** the zip's `log.jsonl` has `border_plainness` and `border_luma`.

**Done when:** A1–A4 and B1–B4 pass, with the final thresholds and the phone values recorded in this file.

## Results

### A. Automated (2026-11-28)
- **A1:** `flutter analyze` reports no issues.
- **A2:** `flutter test` passes all 72 tests.
  - `background_test`: the Dart values match the Python table above, with only one difference: FreshStrawberry_176 has border luma 99.4 in Dart and 100 in Python, which rounds the same way. Flagged as planned: FreshStrawberry_176 and both Open Images negatives.
- **A3:** `tool/crosscheck/check.py`: all 14 vectors pass. Plainness and border luma are **identical** in Dart and Pillow (to 3 decimals and 0.1 respectively).
  - `check.mjs` still passes. It doesn't check the background, because `preprocess.js` has no background code.
- **A4:** `tool/bg_stats/bg_stats.py` (full-size decode) reproduces the table exactly. At all three plainness limits (0.3, 0.4, 0.5), **every** refused photo is `multi_berry = 1`.

### Implementation notes
- `fitPadImage` makes the 256×256 copy and its border median once. Both `measureBackground` and the box use them, so the check adds almost no time.
- `berryBox(img, p)` is unchanged on the outside. With `crop: false` the background is still measured.
- `Outcome.busyBackground` uses the icon `Icons.texture` and the strings `outcomeBusyBackground` / `outcomeBusyBackgroundHint`.

### Phone (B), 2026-11-28
- **B2 Galeri:** done by the user.
- **B3 camera:**
  - A photo of a monitor showing a strawberry → "Alas tidak polos". The crop is the whole photo, as expected: the dark bezel is the border.
  - A red sachet on white paper → the crop is tight and the border passes. The gate says "Bukan stroberi?" (correct).
  - Finding: the user's shadow can darken the white background.
- **Added after B3: a torch toggle on the camera screen** (`capture_screen.dart`, the right of the shutter).
  - It uses `FlashMode.torch` while on, and the camera now starts with `FlashMode.off` instead of the plugin's "auto", whose flash would glare on the white background.
  - If the phone has no flash, a snackbar says "Senter tidak tersedia di HP ini.".
  - No new permission is needed: the torch goes through the camera, so CAMERA is enough.
- **Torch, phone check:** the same sachet with the torch on gives a clean, evenly lit crop with no shadow. The border passes and the gate says "Bukan stroberi?".
