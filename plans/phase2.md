# Phase 2: session tally, revenue estimate, batch from the gallery

**Status:** implemented 2026-11-28; A1–A2 pass (88 tests). B (phone) still to do.


## Context

Phase 1 is on the phone and working:
- photo → verdict, with the not-a-strawberry gate, the background check and the torch (`plans/phase1.md`, `plans/background_check.md`);
- each result stands alone, though: "Berikutnya" and "Ulangi" both just go back.

Phase 2 (model repo `plans/04_app.md` §3) turns single grades into what a farmer actually wants:
1. **How many** good and damaged berries.
2. **How much money** sorting brings in.
3. **Grading many photos at once.**

User decisions (2026-11-28):
- **Prices: ask the farmer once, with an example hint.** The app ships no price values. Prices vary by region, season and buyer, and an offline app can't update them, so a baked-in number would go stale and look official.
  - **The first time the summary opens with prices unset,** a sheet asks for "Harga jual segar per kg" and "Harga olahan per kg". The boxes start empty, with grey example hints (*contoh: 40.000* and *contoh: 10.000*); they're not prefilled.
  - **"Lewati" (skip) is allowed.** The summary then shows counts and kg, plus an "Isi harga" card. The sheet isn't shown again automatically; prices stay editable in Settings.
  - **The average berry weight does get a default** (15 g, editable). It's a physical estimate, not a market price.
- **Per-kg gain:** the summary also shows "+Rp X per kg karena disortir" (the gain divided by the total kg).
- **The session is saved on the phone** and survives closing the app, until the farmer taps **Sesi baru**.
- **What counts:**
  - good and damaged results count, including after "Tetap nilai", and add to kg and Rp;
  - unsure, too dark, blurry and busy background add to a separate **"belum yakin"** count, with no kg or Rp;
  - no berry and not a strawberry aren't counted, unless "Tetap nilai" was used to show a verdict.

## Steps

### 1. Pure-Dart maths (`lib/core/revenue.dart`, new)
- `class Tally { final int good, damaged, unsure; }` with `+`.
- `RevenueEstimate estimate(Tally t, {required double gramsPerBerry, int? priceFresh, int? priceProcess})` returns:
  - `kgGood = good × g / 1000` and `kgDamaged` the same way;
  - `rpSorted = kgGood × priceFresh + kgDamaged × priceProcess`;
  - `rpUnsorted = (kgGood + kgDamaged) × priceProcess` (the whole lot sold at the low price, per `04_app.md`);
  - `rpGain = rpSorted − rpUnsorted`;
  - `rpGainPerKg = rpGain / (kgGood + kgDamaged)`, which is null when there are 0 kg.

  All the Rp fields are null when either price is unset. Rp is rounded to whole rupiah at display time only.
- `SessionKind? sessionKindFor(Decision d, {required bool verdictShown})` returns `good`, `damaged`, `unsure` or null, following the rule above. `verdictShown` is true when `d.isVerdict` or "Tetap nilai" was tapped.

### 2. Session state (`lib/state/session.dart`, new)
- `class Session extends ChangeNotifier`:
  - holds a `Tally`;
  - `add(SessionKind)`, `addAll(Iterable<SessionKind>)`, `reset()`;
  - saved through `SettingsStore` after every change.
- `SettingsStore` (`lib/data/settings_store.dart`) gets:
  - session counts: `session_good`, `session_damaged`, `session_unsure`;
  - `gramsPerBerry` (default 15);
  - `priceFresh` and `priceProcess` (int Rp/kg, **null by default**);
  - `pricePromptSeen` (bool), so the first-time price sheet is shown once.
- `AppServices` (`lib/app.dart`) gets `session`, provided with `ChangeNotifierProvider` next to the existing `Provider<AppServices>`.

### 3. Result screen: adding to the session (`lib/ui/screens/result_screen.dart`)
- `ResultView.onNext` becomes `ValueChanged<bool>`, which passes `verdictShown` (the existing `_gradeAnyway` state).
- `ResultScreen`:
  - **Berikutnya** calls `session.add(sessionKindFor(...))` (unless it's null), shows a short snackbar ("Ditambahkan: Bagus" or similar), then goes back to the camera or gallery;
  - **Ulangi** goes back without adding, as now.
- `ResultScreen` also accepts an already-computed `GradeResult` plus the image size, so the batch grid can open it without grading again. In that mode its "Berikutnya" only returns `verdictShown` to the caller.

### 4. Session bar and summary screen
- **`lib/ui/widgets/session_bar.dart` (new):** a small bar ("Sesi: 12 bagus · 3 rusak · 1 belum yakin") on home and on the camera screen. Tapping it opens the summary. It's hidden when the session is empty.
- **`lib/ui/screens/summary_screen.dart` (new):**
  - counts, then kg per class at the berry weight;
  - **Rp:** sorted, unsorted and the gain, in large text, with **"+Rp X per kg karena disortir"** below.
  - **If prices are unset:**
    - the first time (`!pricePromptSeen`), the price sheet opens (`lib/ui/widgets/price_sheet.dart`, new). It has two number fields with example hints, plus **Simpan** and **Lewati**. Either button sets `pricePromptSeen`;
    - after that, a card says "Isi harga jual untuk melihat perkiraan pendapatan", with a button that reopens the same sheet.
  - advice lines: Bagus → **jual segar**; Rusak → **olah (selai, jus) atau kompos**; Belum yakin → "foto ulang";
  - a small note that kg is an estimate (count × average weight);
  - **Sesi baru**, with a confirmation, resets the tally.
- Rp formatting uses `intl` `NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0)`, which gives e.g. "Rp 3.150".

### 5. Settings (`lib/ui/screens/settings_screen.dart`)
- Three new tiles at the top, under the header "Perkiraan pendapatan":
  - **Berat rata-rata per buah (g)**;
  - **Harga jual segar (Rp/kg)**;
  - **Harga olahan (Rp/kg)**.
- The weight tile opens a number dialog: digits only, a positive value. The two price tiles open the same `price_sheet` as the summary, where an empty field clears a price. While unset, a tile shows "Belum diisi".

### 6. Batch from the gallery
- **Home:** a third button, **Banyak foto**. It calls `ImagePicker().pickMultiImage(limit: 30)`, with no re-encoding, as for single photos.
- **`lib/ui/screens/batch_screen.dart` (new):**
  - Grading runs one photo at a time: read the bytes, `decodeWithUi(maxSide: 1600)`, then `grader.grade`. The grader already queues calls, so this needs no new isolate code.
  - A progress bar shows "3 / 12"; leaving the screen stops the loop.
  - Each item keeps its `XFile` path, `GradeResult`, size and `verdictShown`. The bytes are read again only when "Salah?" needs them, so 30 full JPEGs aren't held in memory.
  - **The grid:** each tile is the 224×224 crop (`CropPreview`) with a badge: green Bagus, red Rusak, orange "?" for every other outcome. Above the grid are the counts as they'll be added.
  - **Tapping a tile** opens `ResultScreen` with the precomputed result. "Tetap nilai" and "Salah?" work there; Salah? uses source `batch`, and `PhotoSource` gets `batch`. Coming back updates that tile's `verdictShown`.
  - **Tambah ke sesi** calls `session.addAll(...)`, then shows the summary. It works once; the button is then disabled.

### 7. Strings
- Every new string goes in `lib/l10n/app_id.arb`: the session bar, summary, settings tiles and dialog, batch screen and snackbars. Then regenerate with `flutter gen-l10n`.

## Critical files
- **New:**
  - logic and state: `lib/core/revenue.dart`, `lib/state/session.dart`;
  - UI: `lib/ui/widgets/session_bar.dart`, `lib/ui/widgets/price_sheet.dart`, `lib/ui/screens/summary_screen.dart`, `lib/ui/screens/batch_screen.dart`;
  - tests: `test/revenue_test.dart`, `test/session_test.dart`, `test/summary_screen_test.dart`.
- **Changed:**
  - data and app: `lib/data/settings_store.dart`, `lib/app.dart`;
  - UI: `lib/ui/flows.dart` (`PhotoSource.batch`, `openBatch`), `lib/ui/screens/result_screen.dart`, `home_screen.dart`, `capture_screen.dart` (session bar), `settings_screen.dart`;
  - strings: `lib/l10n/app_id.arb`;
  - tests: `test/result_screen_test.dart` (the `onNext` signature).
- **Reused:**
  - `Grader.grade` and its queue, plus `GradeResult` (`lib/core/model/grader.dart`);
  - `decodeWithUi` (`lib/core/decode.dart`);
  - `Decision` (`isVerdict`, `canGradeAnyway`) and `ResultView`, `CropPreview`, `showCorrectionSheet` (`result_screen.dart`);
  - `CorrectionLog.add`.

## Out of scope
- Phase 3 (live camera).
- A session history or a list of past sessions.
- Per-buyer prices.
- Exporting the session.

## Verification

### A. Automated (Claude runs)
1. `flutter analyze`: no issues.
2. `flutter test`: all existing tests still pass, plus these new ones.
   - **`revenue_test`** checks the demo numbers by hand: 4 good, 5 damaged, 15 g, Rp 40.000 and Rp 10.000.
     - kg: 0.060 good and 0.075 damaged;
     - Rp: sorted 3.150, unsorted 1.350, gain 1.800, gain per kg 13.333 (1.800 / 0.135);
     - edge cases: no prices gives null Rp; zero berries gives 0; one price unset gives null.
   - **`session_test`** (shared_preferences mock values):
     - the counting rule for every outcome, with and without "Tetap nilai";
     - `addAll` and `reset`;
     - counts survive a fresh `SettingsStore` load;
     - prices are unset by default and weight is 15.
   - **`summary_screen_test`**:
     - with prices set, it shows "Rp 3.150", the gain and "Rp 13.333 per kg";
     - on the first open with prices unset, the price sheet appears. "Lewati" closes it, and the next open shows the "Isi harga" card with no sheet and no Rp.
   - **`result_screen_test`**: "Berikutnya" passes `verdictShown` as false normally and true after "Tetap nilai".

### B. Manual (user)
1. `flutter run --profile` on the phone.
2. **Session from single photos:** grade 3 photos with "Berikutnya" and 1 with "Ulangi". The bar shows 3, not 4. Close the app (swipe it away), reopen it, and the counts are still there. Then **Sesi baru** resets them.
3. **First-time price sheet:** on a fresh install, the first summary opens the sheet, and the boxes show only grey hints. Enter Rp 40.000 and Rp 10.000. Settings should show the same values, with the weight at 15 g.
4. **Batch, hand-checked:** under **Banyak foto**, pick the 10 strawberry test vectors (`/sdcard/Pictures/strawberry_tv`).
   - The grid should show 4 Bagus, 5 Rusak and 1 "?" (FreshStrawberry_176, busy background).
   - After **Tambah ke sesi**, the summary should show 0,06 kg + 0,075 kg, Rp 3.150 sorted, Rp 1.350 unsorted, a gain of Rp 1.800 and +Rp 13.333 per kg. Use a fresh session for this.
5. **"Tetap nilai" in the batch:** open the 176 tile and tap "Tetap nilai", then go back. The tile turns Bagus, and adding gives 5 Bagus.
6. **Skip path:** reinstall, open the summary, tap "Lewati". The summary shows counts and kg, plus the "Isi harga" card, and no Rp. The sheet doesn't reappear on the next open.
7. **Batch timing:** 10 photos take about 10 × 0.5 s, with a smooth progress bar and no frozen UI. Leaving mid-batch stops it cleanly.
8. **Release APK, offline:** steps 2–4 work in airplane mode. Permissions are unchanged (CAMERA only).

**Gate:** Phase 3 starts when A1–A2 and B1–B8 pass.

## Results

### A. Automated (2026-11-28)
- **A1:** `flutter analyze` reports no issues.
- **A2:** `flutter test` passes all 88 tests. The new ones:
  - `revenue_test` (demo numbers by hand, the counting rule);
  - `session_test` (it persists, and the defaults are no prices and 15 g);
  - `summary_screen_test`:
    - Rp formatting ("Rp 3.150", "Rp 13.333");
    - the sheet appears once, "Lewati" leads to the card, and entering prices shows the Rp;
  - `result_screen_test`: `verdictShown` is passed with "Berikutnya".

### Implementation notes
- **Providers:** `SettingsStore` is now a `ChangeNotifier`. It's provided next to `Session` (`MultiProvider` in `lib/app.dart`), so the summary and settings screens update live.
- **Batch mode of the result screen:** `ResultScreen.precomputed(...)` shows a batch result without grading it again.
  - "Tetap nilai" is reported back through `onVerdictShown`, so the tile updates even if the user leaves with the back arrow.
  - "Berikutnya" doesn't add anything there; the batch adds everything with "Tambah ke sesi".
- **Batch tile badges:** Bagus/Rusak; "?" for "belum yakin"; "–" for no berry or not a strawberry (not counted).
- **Price input** is formatted as you type, with Indonesian thousands dots ("31000" shows as "31.000"; `ThousandsFormatter` in `price_sheet.dart`). Typed dots are ignored. The hints read "contoh: 40.000". Added after the user's phone check; tests now number 91.
- **Session bar:** on home under the subtitle, and above the preview on the camera screen.
- **Shortcut from the summary to the revenue settings** (added after the phone check, from user feedback):
  - a pencil icon by "Perkiraan pendapatan", and an assumptions line under the Rp ("Harga segar Rp 40.000/kg · olahan Rp 10.000/kg · 15 g/buah"), followed by **Ubah**;
  - both open the price sheet, which now has a third box for berry weight;
  - the Settings weight tile opens the same sheet, so the separate weight dialog is gone;
  - the sheet's left button reads "Lewati" on the first-time prompt and "Batal" when opened to edit;
  - tests now number 93.
- **Price sheet layout fix:** the buttons sat under Android's navigation bar. The sheet now pads by the keyboard height when the keyboard is open, otherwise by the navigation-bar height. It uses `useSafeArea`, and scrolls on short screens.
