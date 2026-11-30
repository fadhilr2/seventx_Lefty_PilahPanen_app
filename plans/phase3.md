# Phase 3: live camera mode (behind a kill switch)

**Status:** implemented 2026-11-28; A1–A3 pass (144 tests). B (phone) still to do.

## Context

Phases 0–2 are done:
- photo → verdict, with the gate and the background check;
- the session tally, the revenue estimate and batch grading (`plans/phase2.md`).

Phase 3 (model repo `plans/04_app.md` §3) adds a **live camera mode**:
- the verdict updates on the preview while the farmer points the phone at berry after berry;
- **Ambil** adds the current result to the session;
- no shutter → result screen → back for every berry.

It's optional and timeboxed (~4 h). If it isn't stable on the phone, a compile-time flag hides it. Nothing else depends on it.

User decisions (2026-11-28):
- **Ambil adds directly**, and the screen stays in live mode. A snackbar says "Ditambahkan: Bagus", and its **Salah?** action logs that frame as a JPEG. As in Phase 2, Salah? only logs; it doesn't change the tally.
- **Entry point:** a **Foto / Langsung** toggle on the existing camera screen. The camera, torch, gallery button and session bar are reused.
- **Kill switch:** a compile-time const in `lib/features.dart`, overridable with `--dart-define=LIVE_MODE=false`. When it's off, the toggle isn't built at all.

Measured so far (phase0/background_check): crop ~150–190 ms on a 1,600 px still, gate ~25 ms, grader ~95 ms. A 1280×720 frame has about half the pixels, so one update should take ~250–300 ms, about 3–4 per second. The target is ≥ 2.

## Steps

### 1. Kill switch (`lib/features.dart`, new)
- `const liveModeEnabled = bool.fromEnvironment('LIVE_MODE', defaultValue: true);`
- If the timebox runs out with B2–B4 failing, flip the default to `false`. That's the whole rollback.

### 2. YUV → upright RGB (`lib/core/live/yuv.dart`, new, pure Dart)
- `class LiveFrame { width, height, List<FramePlane> planes }`, where `FramePlane` is `{Uint8List bytes, int rowStride, int pixelStride}`.
  - A plain copy of `CameraImage`, so it can go to `Isolate.run` and into tests without the camera plugin.
- `RgbImage yuvToRgb(LiveFrame f, {required int rotation})`:
  - YUV_420_888 with any row and pixel stride. Chroma pixel stride is 1 (planar) or 2 (interleaved), and rows may be padded;
  - full-range BT.601, the JPEG/CameraX convention: R = Y + 1.402 V′, G = Y − 0.344136 U′ − 0.714136 V′, B = Y + 1.772 U′, clamped to 0–255;
  - rotates by `rotation` (0/90/180/270) in the same pass, so the output is upright for the portrait-locked UI.
- The rotation comes from `CameraDescription.sensorOrientation` (back camera, portrait lock: usually 90).
- It isn't Pillow-exact and doesn't need to be. A camera frame isn't a still photo anyway, and the crop downstream is unchanged.

### 3. Grader entry point for frames (`lib/core/model/grader.dart`)
- `Future<GradeResult> gradeFrame(LiveFrame f, int rotation)` goes through the **same queue** as `grade`.
  - One `Isolate.run` does `yuvToRgb`, `fitPadImage` and `measureQuality`, so the RGB is never copied back to the main isolate.
  - It also returns the upright width and height, for the box overlay.
- Refactor `_grade` so that both entry points share the model half (gate, grader, `decide`). `grade` doesn't change.

### 4. Smoothing (`lib/core/live/smoother.dart`, new, pure Dart)
- `LiveSmoother` keeps the last 3 `GradeResult`s.
  - `stable` is the latest result whose outcome is shared by **at least 2 of the last 3**, or null.
  - Voting on outcomes, rather than averaging P, keeps every non-verdict outcome (dark, blurry, busy background, not a strawberry) consistent with `decide`.
- `reset()` is called after Ambil, so the next Ambil needs 2 new agreeing frames (~0.5 s). This keeps one berry from being counted twice.
- `SessionKind? ambilKind` is `sessionKindFor(stable.decision, verdictShown: false)`. Live mode has no "Tetap nilai", so unsure, dark, blurry and busy background count as "belum yakin", and no berry or not a strawberry disable Ambil.

### 5. Live UI on the camera screen (`lib/ui/screens/capture_screen.dart`)
- **Camera setup:** `CameraController(..., imageFormatGroup: ImageFormatGroup.yuv420)` always. This doesn't affect `takePicture` JPEGs.
- **Toggle:** a `SegmentedButton` (**Foto | Langsung**) above the shutter row, built only if `liveModeEnabled`. It isn't remembered; the screen always opens in Foto.
- **Live mode:**
  - `startImageStream`. A `_processing` flag drops frames while one is in flight, so only one is graded at a time (as `04_app.md` says).
  - Each frame is copied to a `LiveFrame` and sent to `grader.gradeFrame`, and the result goes into the smoother. The latest `LiveFrame` and result are kept for Salah?.
  - **Overlay** (`lib/ui/widgets/live_overlay.dart`, new):
    - a verdict chip at the top, in place of the hint. Green "Bagus" / red "Rusak" with the confidence word, or orange with the outcome title ("Belum yakin", "Terlalu gelap", …), or "Arahkan ke satu buah" when there's no berry or nothing is stable yet;
    - the crop box, drawn with a `CustomPainter` over the `CameraPreview`. It's scaled from the upright frame size to the preview size, and drawn only when `stable` has a box;
    - in non-release builds, a small readout ("3.4/s · 260 ms") and a `LIVE` `debugPrint` per update: ms for convert+crop, gate, infer, and the total.
  - The shutter becomes **Ambil**, enabled only when `ambilKind != null`. Ambil:
    1. `session.add(kind)`;
    2. shows the snackbar "Ditambahkan: X" (reuses `sessionAdded`), with the action **Salah?**;
    3. calls `smoother.reset()`.
  - **Salah?** from the snackbar:
    - opens `showCorrectionSheet`;
    - in one `Isolate.run`, converts the kept frame with `yuvToRgb` and encodes a JPEG with `image.encodeJpg(quality: 90)`;
    - calls `CorrectionLog.add`, with source `live` (`PhotoSource.live` is new) and decodeMode `live yuv420 WxH rot R`.
- **Lifecycle:**
  - switching back to Foto, leaving the screen and the app pausing all stop the stream;
  - on resume, the existing `_start()` reopens the camera, then restarts the stream if the screen was in Langsung;
  - the torch works in both modes.
- The Foto mode path is unchanged.

### 6. Self-test: live-path rows (`lib/ui/screens/self_test_screen.dart`, dev only)
- For each test vector:
  - decode (mode C), convert RGB → synthetic YUV420 (2×2 chroma subsampling, `test/` helper moved to `lib/core/live/yuv_synth.dart` so the screen can use it), then `yuvToRgb`, then `gradeFrame`;
  - compare with the still path. Pass if the outcome matches and |ΔP| ≤ 0.05;
  - print `SELFTEST live <name> ...` lines.
- This checks the conversion and the model on the phone without a camera.

### 7. Strings
- In `lib/l10n/app_id.arb`: `modePhoto` "Foto", `modeLive` "Langsung", `liveTake` "Ambil", `liveAim` "Arahkan ke satu buah". The chip reuses the existing verdict and outcome strings. Then run `flutter gen-l10n`.

## Critical files
- **New:**
  - `lib/features.dart`;
  - `lib/core/live/yuv.dart`, `yuv_synth.dart` and `smoother.dart`;
  - `lib/ui/widgets/live_overlay.dart`;
  - tests: `test/yuv_test.dart`, `test/live_smoother_test.dart`, `test/live_overlay_test.dart`.
- **Changed:**
  - `lib/core/model/grader.dart` (`gradeFrame`, the shared model half);
  - `lib/ui/screens/capture_screen.dart`;
  - `lib/ui/flows.dart` (`PhotoSource.live`);
  - `lib/ui/screens/self_test_screen.dart`;
  - `lib/l10n/app_id.arb`.
- **Reused:**
  - `fitPadImage` and `measureQuality`; `decide`; the `Grader` queue;
  - `sessionKindFor` and `Session.add`;
  - `showCorrectionSheet` and `CorrectionLog.add`;
  - the `SessionBar` and torch code in `capture_screen.dart`.
- **Untouched:** `export/`, `berry_crop.dart` and `pillow_ops.dart`, so the crop parity tests aren't affected.

## Out of scope
- "Tetap nilai" in live mode (use Foto for that).
- Live tray grading, or several berries per frame.
- Remembering the last mode, or using the front camera.
- An undo for Ambil.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all existing tests still pass, plus these new ones.
   - **`yuv_test`:**
     - an RGB pattern → synthetic YUV → `yuvToRgb` round-trips within ±4 levels, covering planar (pixel stride 1) and interleaved (pixel stride 2) chroma, with padded row strides;
     - rotations 0/90/180/270 put a marked corner pixel where expected, and swap width and height;
     - for the 10 strawberry test vectors, `decodeWithImagePkg` → synthetic YUV → `yuvToRgb` → `fitPadImage` gives a box within 2% of the longer side of the `test_vectors.json` box (looser than the stills' 1%, because of chroma subsampling).
   - **`live_smoother_test`:**
     - 2 of 3 agreeing gives `stable`, and 3 different outcomes give null;
     - `reset()` clears it;
     - `ambilKind` for every outcome: good/damaged → itself; unsure, dark, blurry, busy → unsure; no berry and not a strawberry → null.
   - **`live_overlay_test`:** with a fake stable result, the chip shows "Bagus" (or "Rusak", or an outcome title), and with no result it shows "Arahkan ke satu buah".
3. `flutter test --dart-define=LIVE_MODE=false` also passes.

### B. Manual (user)
1. `flutter run --profile`, then the self-test. The `SELFTEST live` rows pass: same outcome as the still, |ΔP| ≤ 0.05.
2. **Live mode runs:** open the camera and switch to **Langsung**.
   - The chip updates at **≥ 2/s** (the dev readout), and the preview stays smooth.
   - The box sits on the berry. Rotating the berry or moving the phone moves the box the right way, not mirrored or rotated.
3. **Same verdict as a still:** for 5 real berries on white paper (some good, some damaged), read the live chip, then switch to Foto and shoot. The verdicts match. A photo on a laptop screen is a fallback, but it may give "busy background".
4. **Ambil:**
   - Ambil on a stable Bagus adds 1, and the session bar updates. Tapping again at once is ignored until the chip re-settles;
   - Ambil is disabled when nothing is in view;
   - snackbar **Salah?** → pick a label. In Settings → export, the zip has an **upright** JPEG of the frame and a JSON line with `"source":"live"`.
5. **Lifecycle:**
   - home button in live mode, then back: the stream restarts, with no crash and no frozen preview;
   - switching to Foto and shooting works;
   - the torch works in live mode.
6. **5 minutes in live mode:** no crash, no growing lag. The phone gets warm at most.
7. **Kill switch:** a build with `--dart-define=LIVE_MODE=false` has no toggle, and Foto works as in Phase 2.
8. **Release APK, offline:** live mode works in airplane mode. Permissions are unchanged (CAMERA only, no INTERNET).

**Gate:** Phase 4 starts when A1–A3 pass and either:
- B1–B8 pass; or
- the timebox runs out, `liveModeEnabled` defaults to `false` (B7 then checks the shipped build), and the reason is written under Results.

## Results

### A. Automated (2026-11-28)
- **A1:** `flutter analyze` reports no issues.
- **A2:** `flutter test` passes all 144 tests (93 before). The new ones:
  - `yuv_test`:
    - round trip within ±3 for chroma pixel stride 1 and 2, row padding 0 and 8, at every rotation;
    - corner checks for 0/90/180/270, and a bad rotation throws;
    - `frameToJpeg` gives an upright JPEG;
    - the 10 strawberry vectors, as synthetic frames at rotation 90 with interleaved chroma: 8 boxes are identical to the still's, and the other 2 are off by 9 px (FreshStrawberry_17) and 11 px (RottenStrawberry_193), against a 2% tolerance of 40–80 px.
  - `live_smoother_test`: 2 of 3, the window of 3, `reset()`, and `ambilKind` for all 8 outcomes.
  - `live_overlay_test`: the chip texts, and when the box repaints.
- **A3:** `flutter test --dart-define=LIVE_MODE=false` also passes all 144.

### Implementation notes
- **Round-trip test pattern:** it's constant within each 2×2 block. A smooth gradient picks up ±5 from chroma subsampling alone, which would hide real conversion errors. The test-vector box check covers subsampling on real photos.
- **Grader:**
  - `grade` and `gradeFrame` share `_grade`; only the crop step differs;
  - the `Isolate.run` closures are built in static or top-level functions, so they can't capture the grader (its interpreters hold ports that can't be sent);
  - `GradeResult` gains `imageWidth` / `imageHeight`, filled by both paths.
- **Frame for "Salah?":** each result keeps its frame in an `Expando`, so Salah? logs the frame of the *stable* result Ambil used, not whatever frame came last.
- **Camera:** `ResolutionPreset.high` (CameraX analysis up to 1280×720) and `ImageFormatGroup.yuv420`, for both modes. In live mode the square guide is replaced by the crop box.
- **Frame bytes aren't copied:** the CameraX plugin hands each frame over as fresh Dart buffers.
- **Self-test:** the live rows use rotation 90 and interleaved chroma (the common phone layout), and come after the A/B/C rows. The summary gets a "Live path" line.
- **Files:** `lib/features.dart`; `lib/core/live/{yuv,yuv_synth,smoother,frame_jpeg}.dart`; `lib/ui/widgets/live_overlay.dart`. `CorrectionEntry.source` now documents `batch` and `live`.

### B. Manual (2026-11-29, in progress)
- **B1 passes.** Self-test in a profile build:
  - A, B and C: all pass, 14 of 14 each (median 1,495, 1,057 and 408 ms/photo);
  - **live path (synthetic YUV, rotation 90): all pass, 14 of 14, median 398 ms/frame.** Every outcome matches the still, and P agrees to 0.001 in the rows shown.
  - On the full-size test photos, convert + crop + models takes 458–606 ms per frame.
- **B2, partly:** on a Royco sachet on white paper, the chip said "Bukan stroberi?" and Ambil was disabled. The box sat on the sachet, so the rotation and box mapping are right. The readout showed 2.0/s and 682 ms, just at the ≥ 2/s target.
- **B3 passes** on one real supermarket berry on white paper, two sides (2026-11-29):
  - the red front: Mungkin Bagus, both live and in Foto;
  - the back, with a pale, white patch by the calyx: Mungkin Rusak live, and Sangat mungkin Rusak in Foto. Foto is more confident because the still is sharper and higher-resolution than a 720p frame.
  - **The app judges only the side in view.** A berry damaged on one side gets Bagus from its clean side, so the farmer should check the other side too. Say this in the About screen and the proposal.
  - **Blur:** one live frame was clearly motion-blurred and still got a verdict, not "Foto buram". `minSharpness` (40) was deliberately set low in Phase 1. Tune it on the own-berry photos later, not before submission.
- **Still to do:** B4–B8.
