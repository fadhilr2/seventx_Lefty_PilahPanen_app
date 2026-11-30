# Live verdicts on Nampan's boxes (tray live grading)

**Status:** implemented and phone-checked 2026-11-30 (results at the end). Follows `mode_switch.md`; comes before Phase 5.

## Context
Nampan's live preview (`plans/mode_switch.md`, phone-checked 2026-11-30) draws white boxes and a count while aiming. The user wants the verdict on each live box (green Bagus / red Rusak / orange Belum yakin), like Langsung does for one berry. Grading costs ~0.2 s per berry per update. So live grading is **capped at 6 berries**: above that the boxes stay white, and the chip says to take the photo. The shutter and the tray result are unchanged: the photo result is still the real answer. The user called this the last feature before Phase 5.

## Changes

### 1. Grading a frame: `lib/core/model/grader.dart`
- **Refactor, no behaviour change:** move the part of `gradeTray` after detection into `_gradeDetections(DetectResult det, Future<_TrayCrops> Function(List<List<int>> rects) cropStep)`. It covers the rects (`trayCropRect` with `det.photoWidth`/`photoHeight`), the crops, the grader per crop, `decideTrayBox`, `orderBerries` and the `TrayResult`. `gradeTray` = `_detector.detect(photo)` + `_gradeDetections(det, (r) => _cropTray(photo, r, crop))`.
- **New:** `Future<TrayFrameResult> gradeTrayFrame(LiveFrame frame, int rotation, {required int maxGraded})`, one `_serial` job:
  1. `_detector!.detectFrame(frame, rotation)` (exists);
  2. if `det.detections.length > maxGraded` (or is 0), return `TrayFrameResult(det, null)`: boxes only;
  3. otherwise `_gradeDetections(det, (r) => _cropTrayFrame(frame, rotation, r, crop))`.
- **`_cropTrayFrame`:** static, wrapping a new top-level `_trayCropsFromFrame(frame, rotation, rects, crop)` = `_trayCrops(yuvToRgb(frame, rotation: rotation), rects, crop)`, in one `Isolate.run`. The frame is converted again in that isolate, so the RGB never crosses isolates. That's ~1280×720, cheap next to inference.
- **`class TrayFrameResult { final DetectResult detect; final TrayResult? tray; }`** in the same file. `tray` is null when not graded.

### 2. Cap: `lib/features.dart`
- `const trayLiveMaxGraded = int.fromEnvironment('TRAY_LIVE_MAX', defaultValue: 6);`, next to `trayLiveEnabled`. `TRAY_LIVE_MAX=0` keeps the white boxes only (the previous behaviour).

### 3. Camera: `lib/ui/screens/capture_screen.dart`
- `_onFrame` in Nampan calls `grader.gradeTrayFrame(frame, rotation, maxGraded: trayLiveMaxGraded)` instead of `detectFrame`, and keeps the newest `TrayFrameResult` (no smoothing). The `TRAYLIVE …` debug line adds `graded <n>` and the grade ms.
- **Overlay:**
  - when `tray != null`, draw `TrayBoxPainter(tray.berries)`. It moves from `tray_result_screen.dart` to `lib/ui/widgets/live_overlay.dart`, so both screens use it. It gets `showNumbers` (true on the result, false live) and keeps the verdict colours;
  - otherwise, `TrayLiveBoxPainter(detect)` (white), as now.
- **Chip** (`TrayLiveChip`, now taking the `TrayFrameResult?`):
  - graded: `trayBreakdown(good, damaged, unsure)` ("2 bagus · 1 rusak · 0 belum yakin");
  - more than the cap: `trayLiveTooMany(n)` ("{n} stroberi: foto untuk menilai");
  - none: `trayLiveAim`, as now.

### 4. Strings: `lib/l10n/app_id.arb` → `flutter gen-l10n`
- New: `trayLiveTooMany` "{count} stroberi: foto untuk menilai" (count: int).
- `trayLiveCount` stays: it's used when the cap is 0.

### 5. Self-test: `lib/ui/screens/self_test_screen.dart`
- The "tray live" run calls `gradeTrayFrame(frame, 90, maxGraded: trayLiveMaxGraded)`.
- **Log:** `SELFTEST traylive <file> PASS|FAIL n <live> (still <still>) graded <k> ms <ms>`.
- **PASS** stays "count within ±1". The ms now includes grading.

## Reused
`Detector.detectFrame`, `detectorFrameInput`, `yuvToRgb`, `_trayCrops`, `_cropTray`, `trayCropRect`, `decideTrayBox`, `orderBerries`, `TrayResult` / `TrayBerry` (`lib/core/tray/tray_grader.dart`), `TrayBoxPainter`'s colours, `trayBreakdown`, `_serial`.

## Risks
- **Speed:** each update takes detection (~1–2 s in your debug build) plus 0.2 s per graded berry. Up to 6 berries, that's ~1–2.5 s per update in profile. Usable when holding still, not smooth.
- **Flicker:** a borderline berry (P near 0.15 / 0.40) can change colour between updates; there's no smoothing per berry. The photo result is still the answer.
- **Lag:** boxes come from a frame that's 1–2 s old, so they sit slightly off the berries while the phone moves (seen on the phone already).

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all 241 existing tests still pass (`gradeTray` is refactored, not changed: `tray_grader_test`'s crops-on-vectors tests are unchanged), plus:
   - `_trayCropsFromFrame` gives the same crops as `_trayCrops` on `yuvToRgb(frame)` for a synthetic frame (`rgbToYuvFrame`). This is exposed for testing through a public wrapper, `trayCropsFromFrameForTest`, or by making the helper public in `tray_grader.dart`, whichever is smaller;
   - `TrayLiveChip`: graded shows the breakdown, over the cap shows "… foto untuk menilai", empty shows the aim text;
   - `TrayBoxPainter` in `live_overlay.dart`: `tray_result_screen_test` still passes after the move.
3. `flutter gen-l10n` is clean.

### B. Manual (user, profile build if possible)
1. Nampan with 2–6 berries: the boxes turn green / red / orange, and the chip shows the breakdown. Note the updates per second from the corner readout.
2. Nampan with more than 6 berries: white boxes and "… foto untuk menilai".
3. The shutter still gives the tray result, and it should mostly agree with the live colours.
4. Self-test: the `SELFTEST traylive` lines pass; send them with the ms.

Append the results to `plans/tray_live_grade.md`.

## Results (2026-11-30)
- **Built as planned:**
  - `Grader.gradeTrayFrame` (one queued job: `detectFrame`, then, for 1..`maxGraded` berries, the same `_gradeDetections` that `gradeTray` now uses) and `TrayFrameResult`;
  - `trayLiveMaxGraded` (`TRAY_LIVE_MAX`, default 6) in `lib/features.dart`;
  - the camera draws `TrayBoxPainter(showNumbers: false)` in verdict colours when the frame was graded, and white boxes otherwise;
  - `TrayLiveChip` shows the breakdown, "{n} stroberi: foto untuk menilai", the count (cap 0) or the aim text;
  - the `TRAYLIVE …` line adds `graded`, the tally and the crop and grade ms;
  - the self-test's `SELFTEST traylive` lines add `graded <k>`.
- **Small choice:** the crop helpers moved from `grader.dart` into the pure `lib/core/tray/tray_grader.dart` as public `trayCrops` / `trayCropsFromFrame` (with `TrayCrops`), so the frame path can be unit-tested. `TrayBoxPainter` and `trayVerdictColour` moved to `lib/ui/widgets/live_overlay.dart`.
- **A1:** `flutter analyze` has no issues.
- **A2:** `flutter test` passes **247 tests** (241 + 6 in `tray_live_test`: frame crops equal crops of the upright frame; the chip's four states; the painter repaints when the numbers are turned off). The refactored `gradeTray` keeps every earlier tray test green.
- **A3:** `flutter gen-l10n` is clean (`trayLiveTooMany`).
- **Not tested yet:** B1–B4 on the phone.
- **Phone check (debug build):** 6 berries are graded live (5 bagus, 1 belum yakin, verdict colours on the boxes, ~0.5 updates/s, ~2.3 s per update). 7 berries give white boxes and "7 stroberi: foto untuk menilai" (~1 update/s). The user: "It works great."
