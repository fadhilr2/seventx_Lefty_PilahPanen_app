"""Background check (plans/background_check.md): border plainness and brightness of each photo,
on the same 256x256 bicubic copy that berry_box uses (export/preprocess.py).

    python tool/bg_stats/bg_stats.py <model repo> [<app repo>]

Prints, per split of <model repo>/data/manifest.csv, how many strawberry photos each rule would
refuse (and whether they are multi_berry), then the values for the app's test vectors.
Needs Pillow and NumPy. Reading all ~1,100 photos at full size takes a few minutes.
"""
import csv
import sys
from pathlib import Path

import numpy as np
from PIL import Image

APP = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(APP / 'export'))
from preprocess import DIFF_MIN, MASK_SIZE, load_image  # noqa: E402

# The app's starting thresholds (lib/core/decision.dart DecisionConfig).
MIN_PLAIN, MIN_LUMA = 0.30, 100


def border_stats(a):
    """(plainness, luma) of RGB array `a`: the share of border pixels within DIFF_MIN of the border
    median, and the luma of that median. Same border and median as berry_box."""
    small = np.asarray(Image.fromarray(a).resize((MASK_SIZE, MASK_SIZE)), dtype=np.int16)
    border = np.concatenate([small[0], small[-1], small[:, 0], small[:, -1]])
    bg = np.median(border, axis=0)
    plain = float((np.abs(border - bg).sum(-1) <= DIFF_MIN).mean())
    return plain, float(bg @ [0.299, 0.587, 0.114])


def stats(path):
    return border_stats(np.asarray(load_image(path)))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    model = Path(sys.argv[1])
    app = Path(sys.argv[2]) if len(sys.argv) > 2 else APP
    rows = []
    for r in csv.DictReader(open(model / 'data' / 'manifest.csv', newline='')):
        rows.append((r, *stats(model / r['path'])))
    for split in ('train', 'val', 'test'):
        sub = [x for x in rows if x[0]['split'] == split]
        print(f'{split} (n={len(sub)}):')
        for pt in (0.3, 0.4, 0.5):
            rej = [x for x in sub if x[1] < pt or x[2] < MIN_LUMA]
            multi = sum(x[0]['multi_berry'] == '1' for x in rej)
            print(f'   plain < {pt} or luma < {MIN_LUMA}: {len(rej)} refused ({100 * len(rej) / len(sub):.1f}%), '
                  f'{multi} of them multi_berry')
            if pt == MIN_PLAIN:
                for x in rej:
                    print(f'      {x[0]["path"]} plain {x[1]:.2f} luma {x[2]:.0f} multi_berry {x[0]["multi_berry"]}')
    print('test vectors:')
    for f in sorted((app / 'export' / 'test_vectors').glob('*.jpg')):
        p, l = stats(f)
        print(f'   {f.name}: plain {p:.2f} luma {l:.0f} -> {"pass" if p >= MIN_PLAIN and l >= MIN_LUMA else "REFUSED"}')


if __name__ == '__main__':
    main()
