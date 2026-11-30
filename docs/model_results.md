# Model results

**Status:** as of 2026-11-30.

**Sources:**
- **Model repo** (`../../seventx_prototype`):
  - `plans/02_train_eval.md`, `plans/03_export.md`, `plans/06_gate.md` and `plans/07_detector.md`;
  - the results files on Drive (`results/crop_lr1e-4/`, `results/gate/`, `results/detector/`).
- **This repo:** `export/metadata.json`.

Every number here was measured. The numbers expected from work still in progress are in [`tray_mode_expected.md`](tray_mode_expected.md).

## What the app runs today (single-berry mode)

Each photo goes through three steps:
1. **Crop:** the photo is cropped to the berry. This is a Dart port of `preprocess.py`, Pillow-exact and checked against the test vectors.
2. **Gate:** checks that the photo shows a strawberry.
3. **Grader:** P(damaged).

| File | Model | Size | Speed (Colab CPU) | Threshold |
|---|---|---|---|---|
| `strawberry_2class.tflite` | EfficientNet-B0, float16 (run `E1_effb0_s42`, `crop_lr1e-4`) | 8.1 MB | ~30 ms/photo | damaged if P ≥ **0.261** |
| `gate.tflite` | stock ImageNet MobileNetV3-Small, float16 | 5.2 MB | ~3 ms/photo | strawberry if P(strawberry) + P(meat_loaf) ≥ **0.0541** |

Both thresholds were tuned on validation data only, never on test.

## 1. The grader (good vs damaged)

### Data

| Source | Photos used | Notes |
|---|---|---|
| Mahendra 2018 (webcam, single berries) | 732 | GPL licence: none of these photos ship in the app |
| Mendeley Fresh and Rotten Fruits (phone photos) | 400 originals (1–200 of each class) | CC BY 4.0. Files 201–737 are augmented copies and were dropped. About 1/3 of fresh and 2/3 of rotten photos show piles |

**The split:** 70 / 15 / 15, made by groups of photos that show the same berry, so a berry never sits in both train and test.
- **Validation:** 165 photos.
- **Test:** 161 photos.

### Choosing the model (validation, mean of 3 seeds)

| Model | Val accuracy | Val damaged recall | Accuracy at 95% damaged recall | Parameters |
|---|---|---|---|---|
| **EfficientNet-B0 (chosen)** | **92.1%** | **92.5%** | **92.5%** | 4.05 M |
| MobileNetV3-Small | 89.7% | 89.6% | 90.1% | 0.94 M |
| CNN from scratch (baseline) | 72.7% | 68.3% | 71.9% | 0.24 M |

**Pretraining:** pretrained backbones add 17–19 points over training from scratch.

**Grad-CAM:** EfficientNet-B0 looks at the berries, not at the background or juice stains.

### The shipped file (float16 `.tflite`, measured on the file itself)

| | Validation | Test |
|---|---|---|
| Accuracy at the shipped threshold (0.261) | 92.7% | **96.9%** |
| Damaged recall at the shipped threshold | 95.0% | **96.4%** |
| Good precision at the shipped threshold | 95.1% | 96.2% |
| Accuracy at threshold 0.5 | 92.1% | 98.1% |

- **The test set is small:** 161 photos give about ±2.6 points of uncertainty. Its Mendeley part was easy.
- **Quote it as:** "92–97% on held-out photos from the same two datasets."

### Cross-dataset (a new camera or setting)

| Trained on | Tested on | Accuracy |
|---|---|---|
| Mendeley | Mahendra | 62.7% |
| Mahendra | Mendeley | 74.9% |

**This is the most honest measure of how the model does on new photos.** Expect a drop on farm photos from Rancabali until the model is fine-tuned on local photos. The "Salah?" correction log exists to collect them.

### Export choices
- **float16** has the same validation scores as float32 at half the size.
- **Dynamic int8** (4.6 MB) was rejected: it was 4× slower, and its predictions shifted.
- **Full int8** was rejected: 80.6% val accuracy.
- **Parity checks:**
  - `preprocess.py` vs training: max |ΔP| < 0.001;
  - TFLite vs Keras: max |ΔP| < 0.001;
  - `preprocess.js` vs `preprocess.py`: boxes within 1%.
- **The Dart crop in this app** (`test/berry_crop_test.dart`, `tool/crosscheck`): within 1 level of `preprocess.py`.

## 2. The "not a strawberry" gate

**Tested against:**
- 2,270 non-strawberry photos: 1,400 Mendeley fruits of 14 other kinds, and 870 Open Images photos (CC BY 2.0) from 24 classes;
- the grader's 161 test strawberries.

| | Tune (train + val) | Test |
|---|---|---|
| Strawberries accepted | 99.1% | **97.5%** |
| Damaged strawberries accepted | 98.1% | 95.2% |
| Non-strawberries let through | 2.6% | **2.8%** |

**Test non-strawberries let through, by kind:**
- everyday scenes (screens, keyboards, hands, desks): **0.6%**;
- other fruit (Mendeley): 2.6%;
- red look-alikes (tomato, radish, raspberry, apple): **13%**.

**Side effect:** 4 of the 84 damaged test berries that the grader catches (about 5%) get "not a strawberry" instead of "Rusak". They never get "Bagus".

## 3. The multi-berry detector (for tray mode, not in the app yet)

YOLOv8n, one class (strawberry). It's trained on 140 boxed Mendeley pile photos (1,255 berries) plus a public ripening dataset.

- **Round 2 file:** `strawberry_detector.tflite`, float32, 12.8 MB (on Drive).
- **Parity:** on 10 val photos, it finds the same boxes as the PyTorch model.

| Validation (round 2) | Precision | Recall | mAP50 |
|---|---|---|---|
| Mendeley piles (41 photos, 178 berries) | 98.3% | 97.2% | 99.5% |
| Ripening dataset (field shots, not the app's scene) | 78.9% | 78.0% | 83.7% |

These validation numbers are optimistic: validation also drove early stopping. Quote only the end-to-end test below.

### End-to-end tray test (notebook 06)

**Test set:** 53 pile photos that neither model trained on, 488 labelled berries.
- **Val:** 18 rotten piles, used to choose the settings.
- **Test:** 35 piles (13 fresh, 22 rotten), 381 berries.

**Pipeline, as the app will run it:**
1. The photo is shrunk to 1600 px.
2. The detector runs at confidence 0.45.
3. Each box is widened 15% and made square.
4. The crop is graded by the shipped grader.

| Test (35 piles) | Gate per box on (pre-registered) | **Gate per box off (shipped setting)** |
|---|---|---|
| Berries found (detector recall) | 84.5% | **97.1%** |
| Boxes that are berries (precision) | 95.8% | **96.4%** |
| Trays counted exactly / within ±1 | 42.9% / 60.0% | **74.3% / 94.3%** |
| Damaged berries called damaged | 97.4% | **97.9%** |
| Good berries called good | 71.6% | **71.9%** |
| Tray "% damaged" error vs truth | 8.7 pts | **8.5 pts** |

- **The gate per box was turned off after the test** (post hoc, disclosed): it rejected heavily rotten, mouldy berries, which ImageNet doesn't see as strawberries.
- **Open problem: pile bias.** 28% of good berries in fresh trays are called damaged, and another 15% fall in the unsure band. The grader learned "pile = rotten" from whole-pile training photos. The fix in progress is in [`tray_mode_expected.md`](tray_mode_expected.md).

## Reference points (not head-to-head comparisons)
- **Sustika et al. 2018:** 96.49% (VGG-16, a different dataset, 64×64 px).
- **Mahendra et al. 2018:** 90.73% (SVM + SURF on the Mahendra photos, 5-fold cross-validation, re-shots not grouped).
- Our data, splits and models differ from both.
