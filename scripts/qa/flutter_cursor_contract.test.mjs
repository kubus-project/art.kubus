import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const read = (path) => readFileSync(resolve(repoRoot, path), 'utf8');

test('the Flutter web engine writes pointer to the body and clears it on exit', () => {
  const css = read('web/family/flutter-cursor.css');
  assert.ok(css.includes('body[style*="cursor: pointer"]'));
  assert.doesNotMatch(css, /body\s*\{|\[style\*="cursor:"\]/);
});

test('Flutter pointer surfaces use the loaded native family cursor contract', () => {
  const loader = read('web/family/app-cursor.js');
  const shell = read('web/index.html');
  const publicEntry = read('web/family/ssr-family-init.js');
  const nativeCursor = read('web/family/k-native-cursor.css');
  const cursorRuntime = read('web/family/k-cursor.js');
  const flutterCursor = read('web/family/flutter-cursor.css');

  assert.match(shell, /family\/app-cursor\.js/);
  assert.match(publicEntry, /import '\.\/app-cursor\.js'/);
  assert.match(loader, /k-native-cursor\.css/);
  assert.match(loader, /flutter-cursor\.css/);

  assert.match(
    flutterCursor,
    /@media\s*\(pointer:\s*fine\)\s+and\s+\(hover:\s*hover\)\s+and\s+\(forced-colors:\s*none\)/,
  );
  assert.match(
    flutterCursor,
    /:is\(flt-glass-pane,\s*flutter-view\)\[style\*="cursor: pointer"\]/,
  );
  assert.match(
    flutterCursor,
    /cursor:\s*var\(--k-family-cursor-cube,\s*pointer\)\s*!important/,
  );
  assert.doesNotMatch(flutterCursor, /flt-platform-view|maplibregl|pointerdown|pointermove|setInterval/);
  assert.doesNotMatch(flutterCursor, /prefers-reduced-motion/);

  assert.match(nativeCursor, /cursor:\s*var\(--k-family-cursor-arrow,\s*auto\)/);
  assert.match(nativeCursor, /cursor:\s*text/);
  assert.match(cursorRuntime, /--k-family-cursor-cube-\$\{id\}/);
  assert.match(cursorRuntime, /--k-family-cursor-cube',\s*palette\[currentMember\]\.cube/);
});
