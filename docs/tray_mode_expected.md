# Tray mode: expected results (work in progress)

**Status:** as of 2026-11-30. One photo of a tray goes in; the app returns the number of berries, a verdict for each berry, and the tray's "% damaged".

- **Measured so far:** [`model_results.md`](model_results.md) §3.
- **Design** (model repo `../../seventx_prototype`):
  - `plans/07_detector.md`: the detector and the tray evaluation;
  - `plans/08_pile_crops.md`: the grader fix in progress.

The numbers below are either **measured** today, or **targets** written down before the next run. The targets are the bar a new grader must pass to ship. They are not predictions.

## Where it stands

| Step | Status |
|---|---|
| Detector (YOLOv8n round 2) | **Done.** Finds 97% of berries on the tray test |
| End-to-end tray test with the shipped grader | **Done.** Counting works; good berries are over-flagged (pile bias) |
| Grader fix: pile crops | **Tried, not kept** (2026-11-30). Single-berry val accuracy fell from 92.1% to 89.5%, mostly on Mahendra webcam photos, so keep rule 1 failed |
| Comparison on the tray test | Not run: the rule stops at the first failure |
| Detector export for the app (`metadata.json` block, test vectors for YOLO decode and NMS) | To do |
| Tray mode in this app ("Phase 5") | To do: needs its own plan in `plans/` |

## The grader fix (tried 2026-11-30, not kept)

**Result:** keep rule 1 failed, so tray mode stays with today's grader (`crop_lr1e-4`), and the "today" column below is what tray mode delivers for now. The next step isn't decided yet. Details are in the model repo, `plans/08_pile_crops.md` → Results.

- **Problem:** in fresh trays, 28% of good berries are called damaged. The grader learned "pile = rotten" from whole-pile training photos, and it has never seen one berry cut out of a pile.
- **Fix:**
  - 542 crops of single berries (271 good + 271 damaged), cut from the boxed **training** piles exactly as tray mode cuts them;
  - added to the grader's training set, with the same frozen settings;
  - the whole-pile photos are kept, and the 35 test piles are never used for training.
- **Keep rules** (decided before the run; both must pass, otherwise tray mode ships with today's grader):
  1. **Single-berry validation is no worse:** accuracy ≥ 92.1% and damaged recall ≥ 92.5% (mean of 3 seeds).
  2. **On the tray test** (gate off, confidence 0.45): good berries called good rise by **at least 5 points** (71.9% → **≥ 76.9%**), while damaged berries called damaged stay at **≥ 97%**.

## Expected tray-mode numbers (35 test piles, 381 berries)

| | Today (measured, shipped grader) | Target if the fix is kept |
|---|---|---|
| Berries found | 97.1% | same: the detector doesn't change |
| Trays counted exactly / within ±1 | 74.3% / 94.3% | same |
| Damaged berries called damaged | 97.9% | ≥ 97% |
| Good berries called good | 71.9% | **≥ 76.9%** |
| Good berries in the unsure band | 15% | should drop. No bar was set |
| Tray "% damaged" error | 8.5 points | should drop. No bar was set |

**Caveats to say when quoting these numbers:**
- **The test set will have been used to choose between two graders,** so it is partly a selection set. The tray numbers can read a little optimistic.
- **The detector numbers may also read a little high.** The detector pre-filled the boxes for labelling (the good/damaged labels were not pre-filled).
- **The tray test is Mendeley piles on a white background, not farm trays.** Expect a drop on real Rancabali trays, as with single berries (cross-dataset accuracy was 63–75%).
- **The per-berry labels nearly follow the pile:** every berry in a rotten pile is damaged, and only 1 berry in a fresh pile is. Mixed trays aren't tested yet.

## Settings the app will use (from notebook 06, chosen on val)

| Setting | Value |
|---|---|
| Photo decode | at most 1600 px on the long side (decode mode C, as today) |
| Detector | `strawberry_detector.tflite` (round 2, float32, 12.8 MB), input 640, confidence **0.45**, NMS IoU **0.7** |
| Crop per berry | box widened 15% on each side, squared, graded **as is** (no berry crop inside the box) |
| Gate per box | **off**. The detector decides what is a strawberry (the gate turned away rotten, mouldy berries) |
| Background check (`busyBackground`) | skipped per box |
| Grader threshold and unsure band | as single-berry mode (`metadata.json` threshold, unsure band [0.15, 0.40)) |

**Still unknown until it runs on the phone:**
- the detector's speed;
- the time for one grader call per berry. That's about 30 ms per call on a Colab CPU, so roughly 0.3–0.5 s extra for a 10–15 berry tray before phone overhead.

## What would change these expectations
- **If the fix fails a keep rule,** the next try drops the whole-pile photos from the grader's training.
- **If good recall stays low,** tray mode can still ship counting and damaged-berry flagging, with good berries shown as "Cek ulang" (check again) rather than "Bagus".
- **Own phone photos** (`own_photos/`) are the first real check outside the datasets.
