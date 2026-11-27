// Cross-check, step 2 (JS): run export/preprocess.js on the RGB that Dart decoded and compare it
// with the Dart output. Run after `flutter test tool/crosscheck/dump_test.dart`:
//   node tool/crosscheck/check.mjs
import { createRequire } from 'node:module';
import { readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';

const require = createRequire(import.meta.url);
const root = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, '$1')), '../..');
const { preprocess } = require(path.join(root, 'export/preprocess.js'));
const dir = path.join(root, 'build/crosscheck');
// preprocess.js rounds Image.reduce exactly, Pillow does not, so the JS port is "within a level or two"
// of Pillow (its own header). The Dart port follows Pillow; check.py is the strict check (max diff 1).
const MAX_DIFF = 2;

const names = readdirSync(dir).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5)).sort();
if (names.length === 0) { console.error(`no dumps in ${dir}; run the dump test first`); process.exit(2); }
let failed = 0;
for (const name of names) {
  const meta = JSON.parse(readFileSync(path.join(dir, `${name}.json`), 'utf8'));
  const rgb = readFileSync(path.join(dir, `${name}.rgb`));
  const dart = readFileSync(path.join(dir, `${name}.dart.rgb`));
  const js = preprocess({ width: meta.width, height: meta.height, data: rgb });
  let maxDiff = 0, nDiff = 0;
  for (let i = 0; i < js.pixels.length; i++) {
    const d = Math.abs(js.pixels[i] - dart[i]);
    if (d) nDiff++;
    if (d > maxDiff) maxDiff = d;
  }
  const sameBox = JSON.stringify(js.box) === JSON.stringify(meta.box);
  const ok = sameBox && maxDiff <= MAX_DIFF && js.pixels.length === dart.length;
  if (!ok) failed++;
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}: box js ${JSON.stringify(js.box)} dart ${JSON.stringify(meta.box)}, ` +
              `max diff ${maxDiff}, ${nDiff} values differ`);
}
console.log(failed ? `${failed} FAILED` : `all ${names.length} passed (Dart within ${MAX_DIFF} of preprocess.js)`);
process.exit(failed ? 1 : 0);
