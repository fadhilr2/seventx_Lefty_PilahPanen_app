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
from preprocess import fit_pad_image  # noqa: E402

DIR = ROOT / 'build' / 'crosscheck'
MAX_DIFF = 1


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
        ok = box == meta['box'] and diff.max() <= MAX_DIFF
        failed += not ok
        print(f"{'PASS' if ok else 'FAIL'} {name}: box py {box} dart {meta['box']}, "
              f"max diff {diff.max()}, {int((diff > 0).sum())} values differ")
    print(f'{failed} FAILED' if failed else f'all {len(names)} passed (Dart == preprocess.py)')
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
