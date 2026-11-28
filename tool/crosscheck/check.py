"""Cross-check, step 2 (Python): run export/preprocess.py (the reference) on the RGB that Dart
decoded and compare it with the Dart output. Needs Pillow and NumPy. Run after
`flutter test tool/crosscheck/dump_test.dart`:
    python tool/crosscheck/check.py
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'export'))
sys.path.insert(0, str(ROOT / 'tool' / 'bg_stats'))
from preprocess import fit_pad_image  # noqa: E402
from bg_stats import border_stats  # noqa: E402  (tool/bg_stats)

DIR = ROOT / 'build' / 'crosscheck'
MAX_DIFF = 1
MAX_PLAIN_DIFF = 0.01  # background check (plans/background_check.md)
MAX_LUMA_DIFF = 1.0


def main():
    names = sorted(p.stem for p in DIR.glob('*.json'))
    if not names:
        sys.exit(f'no dumps in {DIR}; run the dump test first')
    failed = 0
    for name in names:
        meta = json.loads((DIR / f'{name}.json').read_text())
        w, h = meta['width'], meta['height']
        rgb = np.frombuffer((DIR / f'{name}.rgb').read_bytes(), np.uint8).reshape(h, w, 3)
        dart = np.frombuffer((DIR / f'{name}.dart.rgb').read_bytes(), np.uint8).reshape(224, 224, 3)
        py, box = fit_pad_image(Image.fromarray(rgb))
        diff = np.abs(py.astype(int) - dart.astype(int))
        box = list(box) if box is not None else None
        plain, luma = border_stats(rgb)
        d_plain = abs(plain - meta.get('border_plainness', float('nan')))
        d_luma = abs(luma - meta.get('border_luma', float('nan')))
        ok = (box == meta['box'] and diff.max() <= MAX_DIFF
              and d_plain <= MAX_PLAIN_DIFF and d_luma <= MAX_LUMA_DIFF)
        failed += not ok
        print(f"{'PASS' if ok else 'FAIL'} {name}: box py {box} dart {meta['box']}, "
              f"max diff {diff.max()}, {int((diff > 0).sum())} values differ, "
              f"plain py {plain:.3f} dart {meta.get('border_plainness', float('nan')):.3f}, "
              f"bgLuma py {luma:.1f} dart {meta.get('border_luma', float('nan')):.1f}")
    print(f'{failed} FAILED' if failed else f'all {len(names)} passed (Dart == preprocess.py)')
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
