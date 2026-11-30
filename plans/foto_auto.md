# Foto picks single or tray by itself; the switch becomes Nampan | Satu | Foto

**Status:** implemented 2026-11-30 (results at the end). Phone check (B) pending. Follows `tray_live_grade.md`; comes before Phase 5.

## Context
The camera switch read "Nampan | Langsung | Satu". "Satu" names a count and "Langsung" a speed, but both are for one berry, so the difference wasn't clear. The user chose **Nampan | Satu | Foto**: each live mode is named after what you point the camera at, and Foto takes a photo of anything.
- **Nampan:** live boxes and verdicts on many berries; the shutter gives the tray result.
- **Satu:** live verdict on one berry; "Ambil" adds it to the session. This is the old Langsung.
- **Foto:** a photo of one berry *or* a tray. The app picks the result.

**The routing rule in Foto:** run the detector on the photo. **2 or more berries → the tray result**; **0 or 1 → the single-berry result**, as today. A detector miss therefore never hurts a single photo, because it still takes the single path, with its crop, the not-a-strawberry check and the background check. The cost is ~0.5 s of detection per photo.

## Changes

### 1. Grading: `lib/core/model/grader.dart`
- `Future<PhotoResult> gradePhoto(RgbImage image)`, **one `_serial` job**:
  - without a detector: the single path (`_grade` with `_cropStill`);
  - otherwise `_detector!.detect(image)`. If `routeToTray(count)`, `_gradeDetections(det, …)` gives the tray result **without detecting again**. Otherwise `_grade(...)` gives the single result.
- `class PhotoResult { final GradeResult? single; final TrayResult? tray; }`: exactly one is set.
- **Pure rule** in `lib/core/tray/tray_grader.dart`: `const trayAutoMinBerries = 2; bool routeToTray(int count) => count >= trayAutoMinBerries;`
- `grade()` stays: batch and the self-test use it.

### 2. Screens
- `ResultScreen._run` (a single photo from the camera or the gallery, not `precomputed`) calls `gradePhoto`. On a tray it does `pushReplacement(TrayResultScreen(bytes, precomputed: tray))`, so Back goes where it did before.
- `TrayResultScreen` gets an optional `precomputed: TrayResult`, so it shows that result without grading again.
- Batch is unchanged (single only). "Coba mode Nampan" stays as a backup for a pile the detector undercounts.

### 3. Camera: `lib/ui/screens/capture_screen.dart`
- `CaptureMode { tray, live, photo }`, renamed from `single` to `photo`. The order is **Nampan | Satu | Foto**, and the camera opens in **Foto**.
- **A line under the switch** describes the selected mode (white70, 14 sp, centred).
- **Foto** keeps the square guide. Its chip uses `captureHint`, now "Satu buah atau nampan, dari dekat".
- The gallery button in Foto uses `openGallery` → `ResultScreen`, so it routes too. In Nampan it uses `openTrayGallery`, as now.

### 4. Strings: `lib/l10n/app_id.arb` → `flutter gen-l10n`
- **Labels:** `modeTray` "Nampan"; `modeSingle` "Satu" (now the live single mode); new `modePhoto` "Foto"; `modeLive` removed.
- **New hints:**
  - `modeTrayHint` "Banyak buah, hasil langsung di layar";
  - `modeSingleHint` "Satu buah, hasil langsung di layar";
  - `modePhotoHint` "Foto satu buah atau nampan, hasil lengkap".
- **Changed:** `captureHint` "Satu buah atau nampan, dari dekat".

### 5. Self-test: `lib/ui/screens/self_test_screen.dart`
- **New "auto" run:** for each detector vector, mode C decode, then `gradePhoto`.
- **Expected route:** tray when the vector's box count is ≥ 2, single otherwise.
- **Log:** `SELFTEST auto <file> PASS|FAIL route <tray|single> (want …) n <count>`.

## Risks
- **A non-strawberry with 2+ detections goes to the tray result,** which has no gate. The tomato vector does (2 boxes). Single mode would have said "not a strawberry". Keep tomatoes out of the demo, as already noted in `phase4.md`.
- **A single berry seen as 2 boxes** (rare after NMS) would show a tray result for one berry. It's still graded, just in the tray layout.
- **Speed:** +~0.5 s per Foto photo (detection), less in profile.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all pass, plus:
   - `routeToTray`: 0 → false, 1 → false, 2 → true, 18 → true;
   - `TrayResultScreen(precomputed:)` shows the result without `AppServices` (no grading);
   - the existing `ResultView` and tray tests still pass.
3. `flutter gen-l10n` is clean.

### B. Manual (user)
1. The switch reads **Nampan | Satu | Foto**, opens in Foto, and shows the description line for each mode.
2. **Foto, one berry:** the single result (crop, verdict, "Salah?").
3. **Foto, a tray:** the tray result. Back goes to the camera.
4. **Galeri (home) with a tray photo:** the tray result.
5. **Satu:** live mode works as Langsung did.
6. **Self-test:** the `SELFTEST auto` lines.

Append the results here.

## Results (2026-11-30)
- **Built as planned:**
  - `Grader.gradePhoto` → `PhotoResult` (single or tray, plus the detected count), reusing `_gradeDetections` and `_grade` inside one queued job;
  - `routeToTray` / `trayAutoMinBerries = 2` in `tray_grader.dart`;
  - `ResultScreen` routes and `pushReplacement`s to `TrayResultScreen(precomputed:)`, with a `FOTO route tray|single n …` debug line;
  - the switch reads **Nampan | Satu | Foto** (`CaptureMode { tray, live, photo }`), opens in Foto, and has a description line;
  - new strings `modePhoto`, `modeTrayHint`, `modeSingleHint`, `modePhotoHint`; `modeLive` removed; `captureHint` is "Satu buah atau nampan, dari dekat";
  - self-test "auto" rows (`SELFTEST auto …`, and a summary line).
- **A1:** `flutter analyze` has no issues.
- **A2:** `flutter test` passes **249 tests** (247 + `routeToTray` + `TrayResultScreen(precomputed:)` without `AppServices`).
- **A3:** `flutter gen-l10n` is clean.
- **Not tested yet:** B1–B6 on the phone.
- **Follow-up:** no text on any shutter (the user's choice). Satu's button is now the same plain shutter (`_AmbilButton` removed), enabled once a verdict is stable; "Ambil" stays as its screen-reader label.

