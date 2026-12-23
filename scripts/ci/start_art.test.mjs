// The icons, launch pictures and boot mark are drawn by scripts/brand/draw_start_art.py. This holds the committed
// files to that drawing without needing Python: the script records a hash of its inputs and of every file it wrote.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const root = resolve(import.meta.dirname, '../..');
const read = (path) => readFileSync(resolve(root, path), 'utf8').replaceAll('\r\n', '\n');
const lock = JSON.parse(read('scripts/brand/start_art.lock.json'));

function digest(path) {
  let data = readFileSync(resolve(root, path));
  if (!/\.(png|ico)$/.test(path)) data = Buffer.from(data.toString('utf8').replaceAll('\r\n', '\n'), 'utf8');
  return createHash('sha256').update(data).digest('hex');
}

const redraw = 'run: python -I scripts/brand/draw_start_art.py';

test('the drawing source and script are the ones the committed files were drawn with', () => {
  for (const [name, hash] of Object.entries(lock.sources)) {
    assert.equal(digest(`scripts/brand/${name}`), hash, `${name} changed; ${redraw}`);
  }
});

test('every drawn file matches the drawing', () => {
  const names = Object.keys(lock.files);
  assert.ok(names.length > 50, 'the lock lists the whole set');
  for (const name of names) {
    assert.ok(existsSync(resolve(root, name)), `${name} is missing; ${redraw}`);
    assert.equal(digest(name), lock.files[name], `${name} differs from the drawing; ${redraw}`);
  }
});

test('the start of the app uses the drawn files', () => {
  const res = 'android/app/src/main/res';
  assert.match(read(`${res}/mipmap-anydpi-v26/ic_launcher.xml`), /<monochrome /);
  for (const folder of ['values-v31', 'values-night-v31']) {
    assert.match(read(`${res}/${folder}/styles.xml`), /windowSplashScreenAnimatedIcon">@drawable\/ic_splash_mark</);
    assert.match(read(`${res}/${folder}/styles.xml`), /windowSplashScreenBackground">@color\/kubus_ground</);
  }
  // aapt2 refuses a file that names a style twice, and the Android build stops there.
  for (const folder of ['values', 'values-night', 'values-v31', 'values-night-v31']) {
    const names = [...read(`${res}/${folder}/styles.xml`).matchAll(/<style name="([^"]+)"/g)].map((m) => m[1]);
    assert.deepEqual([...names].sort(), ['LaunchTheme', 'NormalTheme'], `${folder}/styles.xml`);
  }
  for (const folder of ['drawable', 'drawable-v21']) {
    assert.match(read(`${res}/${folder}/launch_background.xml`), /@color\/kubus_ground[\s\S]*@drawable\/splash/);
  }
  const storyboard = read('ios/Runner/Base.lproj/LaunchScreen.storyboard');
  assert.match(storyboard, /image="LaunchImage"/);
  assert.match(storyboard, /<color key="backgroundColor" name="LaunchGround"\/>/);
  const manifest = JSON.parse(read('web/manifest.json'));
  assert.equal(manifest.background_color, '#f4f5f2');
  assert.equal(manifest.theme_color, '#f4f5f2');
});

// The first paint of the web shell: the family ground for the stored theme, else the system's.
test('the web first paint takes the stored theme before the splash is drawn', () => {
  const html = read('web/index.html');
  const script = /<script id="splash-screen-script">([\s\S]*?)<\/script>/.exec(html)[1];
  const run = (stored) => {
    const attributes = new Map();
    const listeners = {};
    runInNewContext(script, {
      window: {
        location: { pathname: '/', search: '' },
        addEventListener: (type, listener) => { listeners[type] = listener; },
        localStorage: { getItem: (key) => (key === 'flutter.app_theme_mode' ? stored : null) },
      },
      document: {
        documentElement: {
          setAttribute: (name, value) => attributes.set(name, value),
          getAttribute: (name) => attributes.get(name) ?? null,
        },
        getElementById: () => null,
        body: { style: {} },
      },
    });
    listeners['flutter-first-frame']();
    return attributes;
  };
  assert.equal(run('1').get('data-kubus-theme'), 'light');
  assert.equal(run('2').get('data-kubus-theme'), 'dark');
  assert.equal(run('0').has('data-kubus-theme'), false);
  assert.equal(run(null).has('data-kubus-theme'), false);
  assert.equal(run(null).get('data-kubus-drawn'), '', 'the boot ground leaves at the first frame');
  assert.match(html, /html:not\(\[data-kubus-drawn\]\) body \{\s*background-color: var\(--kubus-boot-ground\) !important;/);
  assert.doesNotMatch(html, /#000000/);
});
