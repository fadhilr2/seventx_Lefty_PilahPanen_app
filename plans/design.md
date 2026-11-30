# Design pass: PilahPanen look and feel

**Status:** implemented 2026-11-29; A1–A3 pass (152 tests). B (phone) still to do.

## Context

The app works (Phases 0–3), but it still looks like default Flutter: a red seed colour, plain buttons and a bare home screen. Judges will see it in the demo video, and the submission is tomorrow.

The user wants a design pass first, before the rest of Phase 4.

User decisions (2026-11-29):
- **Brand: teal + amber, general.** It's about sorting harvests; strawberry is just the first proof.
  - primary `#0E6B5C` (deep teal), accent `#E8A317` (harvest amber), surface `#F7F5EF` (warm off-white), text `#1C2421`.
- **Verdict colours keep their meaning:** Bagus `#2E7D32`, Rusak `#C62828`, Belum yakin `#E07B00`.
- **No tagline.** The session summary becomes a **card** on home.
- **No logo yet:** use a generic placeholder mark, to be swapped later.
- The name **PilahPanen** (from Phase 4) is part of the branding, so it's applied here.

**Unchanged:** the grading, the decisions, the counting rule and the revenue maths. Every string that tests look for stays the same, so this is a UI-only change.

## Steps

### 1. Theme and design tokens (`lib/ui/theme.dart`, new)
- **`Brand`:** the four brand colours.
- **`VerdictColors`:** good, damaged, unsure, each with a light container tint (e.g. `#E8F5E9`, `#FDECEA`, `#FFF3E0`).
  - These replace the copies of `_good` / `_damaged` in `result_screen.dart`, `summary_screen.dart`, `batch_screen.dart` and `live_overlay.dart`.
- **`buildTheme()`**, replacing `_theme()` in `lib/app.dart`:
  - `ColorScheme.fromSeed(teal)`, with primary teal, secondary and tertiary amber, and surface off-white overridden;
  - **text:** Roboto, the built-in font (no Google Fonts: the app is offline). Body 16, titles 20–22 bold, verdict words in displayMedium bold;
  - **buttons:**
    - `FilledButton`: min height 56, radius 16, label 18 semibold;
    - `OutlinedButton` and `FilledButton.tonal`: min height 52, the same radius;
  - **cards:** flat (elevation 0), white, radius 20, a 1 px `outlineVariant` border, 16–20 padding;
  - **app bar:** surface background, left-aligned bold title, no tint when scrolled;
  - **other:** floating snackbars, and filled text fields with radius 12.
- **`AppLogo`** (`lib/ui/widgets/app_logo.dart`, new): a teal rounded square with a white `Icons.eco`, in sizes 32 / 64. It's the placeholder until the real logo exists.

### 2. Name
- `app_id.arb`: `appTitle` and `homeTitle` become "PilahPanen", and `capturePermissionDenied` points to "Aplikasi → PilahPanen".
- `AndroidManifest.xml`: `android:label="PilahPanen"`.
- `homeSubtitle` is removed (no tagline).

### 3. Home screen (`home_screen.dart`)
- **App bar:** `AppLogo(32)` + "PilahPanen", with the guide and settings icons as now.
- **Session card** (`lib/ui/widgets/session_card.dart`, new; it replaces the `SessionBar` on home):
  - title "Sesi ini" and a chevron; tapping opens the summary;
  - three big counts side by side: Bagus, Rusak and Belum yakin, each with a dot in its verdict colour;
  - below them, the total kg. When prices are set, "+Rp X karena disortir" in amber, from the existing `estimate()` (`lib/core/revenue.dart`);
  - **when empty:** "Belum ada buah dinilai." plus a one-line hint, in the same card size, so the layout doesn't jump.
- **Actions:**
  - a big primary **Foto** button (camera icon, height 64);
  - under it, two equal action tiles side by side: **Galeri** and **Banyak foto**. These are tonal cards with an icon above the label, about 96 high.
- The **Self-test (dev)** text button stays, in non-release builds only.
- The compact `SessionBar` stays on the black camera screen.

### 4. Result screen (`result_screen.dart`, layout only)
- **Verdict hero card:** full width, in the verdict's light container colour, holding:
  - the icon in a solid verdict-colour circle;
  - the confidence word ("Sangat mungkin" / "Mungkin") as a small label;
  - the verdict word in large bold;
  - the advice line.
- **Uncertain outcomes** use the same card, in the amber tint, with the outcome title and hint. **Tetap nilai** is a text button under the card.
- The crop preview goes in a card titled "Bagian yang dinilai".
- **Buttons:** **Berikutnya** as primary (56 high); **Ulangi** and **Salah?** as outlined, side by side.

### 5. Batch screen (`batch_screen.dart`)
- **Header:** the counts as four coloured chips: Bagus n, Rusak n, Belum yakin n, Tidak dihitung n (`batchSkipped` is a new string). The progress bar shows while grading.
- **Tiles:** radius 12, a 3 px border in the verdict colour, and the badge pill as now.
- **Tambah ke sesi** is a primary button at the bottom.

### 6. Summary screen (`summary_screen.dart`)
- **One "Hasil" card** with the three counts, in the same style as the home session card, and the kg and advice per class.
- **Revenue card:**
  - "Jika disortir" in large type;
  - "Jika dijual campur" below it;
  - the gain and "+Rp/kg" in a green-tinted box;
  - the assumptions line and **Ubah** as now.
- The "Isi harga" card and **Sesi baru** keep the new card and button styles.

### 7. Everything else picks up the theme
- **Onboarding:** the card icons sit in a teal-tinted circle; the page dots are teal.
- **Settings and the price sheet:** no layout change; they get the theme.
- **Camera screen:** stays black. The segmented toggle's selected colour and the shutter ring become teal; the live chip keeps the verdict colours (via `VerdictColors`).

### 8. Strings
- New: `homeSessionTitle` "Sesi ini", `homeSessionEmpty` "Belum ada buah dinilai.", `homeSessionHint` "Foto buah, lalu tekan Berikutnya.", `batchSkipped` "Tidak dihitung".
- Changed: `appTitle`, `homeTitle`, `capturePermissionDenied`.
- Removed: `homeSubtitle`.
- Then run `flutter gen-l10n`.

## Critical files
- **New:**
  - `lib/ui/theme.dart`;
  - `lib/ui/widgets/app_logo.dart` and `session_card.dart`;
  - `test/home_screen_test.dart`.
- **Changed:**
  - `lib/app.dart` (theme);
  - screens: `home_screen.dart`, `result_screen.dart`, `batch_screen.dart`, `summary_screen.dart`, `onboarding_screen.dart`, `capture_screen.dart` (accent colours only);
  - `lib/ui/widgets/live_overlay.dart` (`VerdictColors`);
  - `lib/l10n/app_id.arb` and `AndroidManifest.xml`.
- **Reused:**
  - `Session` / `Tally` and `estimate()` for the session card;
  - `openSummary`, `openCamera`, `openGallery` and `openBatch` (`lib/ui/flows.dart`);
  - `CropPreview`, `formatRp` and `formatKg`.

## Out of scope
- The launcher icon, the About screen, the README and the version. Those are the rest of Phase 4, done after this.
- Any logic or decision change; a dark theme; custom fonts; animations beyond what's already there.

## Verification

### A. Automated (Claude runs)
1. `flutter gen-l10n` is clean, and `flutter analyze` reports no issues.
2. `flutter test`: all 144 existing tests still pass. They find widgets by text, and every text they use stays the same. New:
   - **`home_screen_test`** (phone-sized view, `SharedPreferences` mock via `tester.runAsync`):
     - an empty session shows "Belum ada buah dinilai.";
     - a session of 4 good, 5 damaged and 1 unsure shows those counts;
     - with prices Rp 40.000 / 10.000 at 15 g, it shows "+Rp 1.800";
     - the Foto, Galeri and Banyak foto buttons are present.
3. No overflow on a narrow phone: run the home, result and summary widget tests at 360×640 dp, failing on any overflow error.

### B. Manual (user)
1. `flutter run --profile`, then screenshot:
   - home, empty and with a session;
   - a Bagus, a Rusak and a "Belum yakin" result;
   - batch, summary and settings;
   - the onboarding, and the camera in Foto and Langsung.
2. **Readability:** text and buttons are easy to read and tap at arm's length, and in daylight.
3. **Name:** the launcher label reads PilahPanen (the icon comes in Phase 4).
4. **Nothing else changed:** a batch of the `own_photos/bagus` album still gives 21 Bagus.

## Results

### A. Automated (2026-11-29)
- **A1:** `flutter gen-l10n` is clean, and `flutter analyze` reports no issues.
- **A2:** `flutter test` passes all 152 tests (144 + 8 new in `home_screen_test`).
  - One existing test needed a scroll: in `summary_screen_test`, **Ubah** is now below the fold, so the test calls `ensureVisible` before tapping. The text it finds is unchanged.
- **A3:** the 360×640 dp overflow tests caught a real problem: the home app-bar title row (logo + "PilahPanen") overflowed. The title is now `Flexible` with an ellipsis, which also protects phones with a large system font.
  - Result (good, damaged, busy background) and summary had no overflow.

### Implementation notes
- **New files:**
  - `lib/ui/theme.dart`: `Brand`, `VerdictColors`, `buildTheme()`. `Brand.amberText` (`#8A5E00`) is a darker amber for text on white, because `#E8A317` is too light to read there;
  - `lib/ui/widgets/app_logo.dart`, the placeholder mark;
  - `lib/ui/widgets/session_card.dart` (`SessionCard`, `SessionCount`).
- **Summary:** the counts sit in one card as before, with the same "Bagus: 4" text, which the tests find. The gain and "+Rp/kg" are in a green-tinted box.
- **Strings:**
  - new: `homeSessionTitle`, `homeSessionEmpty`, `homeSessionHint`, `homeSessionGain` ("+{amount} karena disortir"), `batchSkipped`;
  - removed: `homeSubtitle`, and `batchCounts` (the batch header is now chips).
- **The launcher label** is PilahPanen (`AndroidManifest.xml`). The icon is still Flutter's default, to be replaced in Phase 4.
- **White background** (after the user's review): `Brand.surface` changed from the warm off-white `#F7F5EF` to white. Cards stay white with their 1 px grey border. Tests still pass (152).
