import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { buildStableApiStub } from './web_runtime_contract.mjs';
import { sourceDigest } from './shell_source_digest.mjs';
import {
  isExpectedGuestRestore,
  isGuestRestoreConsoleError,
  parseTakeoverEventDetail,
  productionGuestRestoreUrl,
  recordFullyReadAnswers,
  withoutFullyReadAnswers,
} from './public_flutter_takeover_smoke_support.mjs';
import { resolveBuildMetadata } from '../../scripts/resolve_ci_build_metadata.mjs';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');

test('only city names use the square face on the bundled styles, with reload and fallback', async t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1e12 });
  const { installGlobeAtmosphere } = await import('../../web/kubus_globe_atmosphere.mjs');
  const { EventEmitter } = await import('node:events');
  const events = [];
  const pen = {
    measureText: name => ({ width: name.startsWith('San ') ? 300 : 90 }),
    scale() {},
    transform: (...args) => events.push(['transform', ...args]),
    strokeText() {},
    fillText: name => events.push(['label', name, pen.font, pen.fillStyle]),
    getImageData: (x, y, width, height) => ({ width, height }),
  };
  const runtime = {
    Map: class extends EventEmitter {
      images = new Map();
      moving = false;
      width = 390;
      height = 844;
      zoom = 5;
      cities = [];
      getStyle() { return this.style; }
      setLayoutProperty(id, key, value) {
        this.style.layers.find(layer => layer.id === id).layout[key] = value;
      }
      hasImage(id) { return this.images.has(id); }
      getSource(id) { return this.style.sources[id]; }
      getLayer(id) { return this.style.layers.find(layer => layer.id === id); }
      isMoving() { return this.moving; }
      getZoom() { return this.zoom; }
      getContainer() { return { clientWidth: this.width, clientHeight: this.height }; }
      // A hundred pixels to a degree; like the real one it does not choose the
      // world copy that is on screen.
      center = 1.95;
      getCenter() { return { lng: this.center, lat: 0 }; }
      project([lng, y]) { return { x: (lng - this.center) * 100 + 195, y }; }
      querySourceFeatures(source, { sourceLayer, filter }) {
        assert.deepEqual([source, sourceLayer, filter], ['openmaptiles', 'place', ['==', 'class', 'city']]);
        return this.cities;
      }
      removeImage(id) { this.images.delete(id); }
      addImage(id, image, options) { this.images.set(id, { image, options }); }
    },
  };
  const readStyle = theme => JSON.parse(readFileSync(resolve(repoRoot, 'assets/map_styles/kubus_' + theme + '.json')));
  const platform = {
    loadFace: async () => true,
    createCanvas: () => ({ getContext: () => pen }),
  };
  installGlobeAtmosphere(runtime, platform);
  const map = new runtime.Map();
  for (const theme of ['dark', 'light']) {
    const original = readStyle(theme);
    map.style = readStyle(theme);
    // A changed style keeps the pictures that were added while it ran, and its
    // tiles may ask before the face is ready.
    map.emit('style.load');
    map.emit('styleimagemissing', { id: 'kubus-place:' + theme + ':Early' });
    await new Promise(resolve => setImmediate(resolve));
    // The other theme's pictures are gone, and nothing is drawn yet.
    assert.deepEqual([...map.images.keys()], []);
    for (const [index, layer] of map.style.layers.entries()) {
      const base = original.layers[index];
      if (!/^place_(city|city_major|capital)$/.test(layer.id)) {
        assert.deepEqual(layer, base);
        continue;
      }
      assert.deepEqual({ ...layer, layout: base.layout }, base);
      assert.ok(JSON.stringify(layer.layout['icon-image']).includes(JSON.stringify(base.layout['text-field'])));
      assert.equal(layer.layout['icon-padding'], 5);
      assert.equal(layer.layout['icon-anchor'], 'left');
      assert.equal(layer.layout['icon-allow-overlap'], undefined);
      assert.deepEqual(layer.layout['symbol-sort-key'], base.layout['symbol-sort-key']);
    }
    const prefix = 'kubus-place:' + theme + ':';
    const city = (name, [x, y], properties) => ({
      geometry: { type: 'Point', coordinates: [x / 100, y] }, properties: { name, rank: 5, ...properties },
    });
    const ask = (...names) => names.forEach(name => map.emit('styleimagemissing', { id: prefix + name }));
    const shown = () => [...map.images.keys()].map(id => id.slice(prefix.length)).sort();
    const long = 'X'.repeat(85);
    map.cities = [
      city('Črna na Koroškem', [100, 100]),
      city('Wien', [200, 200], { name_en: 'Vienna', capital: 2, rank: 1 }),
      city('Brno', [300, 300], { rank: 9 }),
      city('Sydney', [5000, 200]),
      city('Lisboa', [-900, 200]),
      city('Tromsø', [200, -900]),
      city('Cairo', [200, 5000]),
      city(long, [120, 120]),
      city('Early', [140, 140]),
    ];
    map.moving = false;
    map.zoom = 5;
    ask('Črna na Koroškem', 'Vienna', 'Brno', 'Sydney', 'Lisboa', 'Tromsø', 'Cairo', long);
    map.emit('styleimagemissing', { id: 'artwork' });
    // Asking draws nothing. The first view is about to be left by the opening
    // flight, so nothing is drawn for it either.
    assert.deepEqual(shown(), []);
    if (theme === 'dark') {
      // However long a slow connection takes to load the first view.
      t.mock.timers.tick(20000);
      map.emit('moveend');
      t.mock.timers.tick(1000);
      assert.deepEqual(shown(), []);
      map.emit('load');
      t.mock.timers.tick(100);
      map.moving = true;
      t.mock.timers.tick(1000);
      assert.deepEqual(shown(), []);
      map.moving = false;
      map.emit('moveend');
    }
    t.mock.timers.tick(1000);
    // Only named cities on screen: four are outside it, Brno is named from 7.
    assert.deepEqual(shown(), ['Early', 'Vienna', 'Črna na Koroškem'].sort());
    const id = prefix + 'Črna na Koroškem';
    assert.equal(map.images.get(id).options.pixelRatio, 2);
    const drawn = events.findLastIndex(event => event[1] === 'Črna na Koroškem');
    assert.equal(events[drawn - 1][2], Math.tan(Math.PI / 6));
    assert.match(events[drawn][2], /kubus squares/);
    assert.equal(events[drawn][3], theme === 'dark' ? '#d4dddc' : '#38484b');
    map.zoom = 7;
    map.emit('moveend');
    t.mock.timers.tick(1000);
    assert.ok(map.hasImage(prefix + 'Brno'));
    // The layers decide where names begin and end, whatever the app sets them to.
    const capital = map.getLayer('place_capital');
    const { minzoom, maxzoom } = capital;
    map.cities = [city('Capital', [100, 100], { capital: 2, rank: 1 }), city('Late', [150, 150])];
    ask('Capital', 'Late');
    for (const [zoom, drawn] of [[minzoom - .1, false], [maxzoom, false], [minzoom, true]]) {
      map.zoom = zoom;
      map.emit('moveend');
      t.mock.timers.tick(1000);
      assert.equal(map.hasImage(prefix + 'Capital'), drawn, 'zoom ' + zoom);
    }
    assert.ok(!map.hasImage(prefix + 'Late'));
    capital.minzoom = 3.7;
    map.cities = [city('Raised', [100, 100], { capital: 2, rank: 1 })];
    ask('Raised');
    map.zoom = 3.6;
    t.mock.timers.tick(1000);
    assert.ok(!map.hasImage(prefix + 'Raised'));
    capital.minzoom = minzoom;
    // A long name still reaches the screen from further away than a short one.
    map.zoom = 5;
    map.cities = [city('San Fernando del Valle de Catamarca', [-350, 100]), city('Sucre', [-350, 100]),
      city('San Salvador de Jujuy', [-600, 100])];
    map.emit('moveend');
    t.mock.timers.tick(1000);
    assert.ok(map.hasImage(prefix + 'San Fernando del Valle de Catamarca'));
    assert.ok(!map.hasImage(prefix + 'Sucre'));
    assert.ok(!map.hasImage(prefix + 'San Salvador de Jujuy'));
    // A map that grows while it moves reports only the new size.
    map.cities = [city('Wider', [900, 100]), city('Taller', [100, 1200])];
    map.emit('moveend');
    t.mock.timers.tick(1000);
    assert.ok(!map.hasImage(prefix + 'Wider') && !map.hasImage(prefix + 'Taller'));
    map.moving = true;
    [map.width, map.height] = [1440, 1300];
    map.emit('resize');
    t.mock.timers.tick(5001);
    assert.ok(map.hasImage(prefix + 'Wider') && map.hasImage(prefix + 'Taller'));
    map.moving = false;
    [map.width, map.height] = [390, 844];
    // World zoom: hundreds of requests and no name on the map.
    const before = map.images.size;
    map.zoom = 1.9;
    map.cities = Array.from({ length: 400 }, (_, i) => city('City ' + i, [i % 390, i]));
    ask(...map.cities.map(({ properties }) => properties.name));
    t.mock.timers.tick(1000);
    assert.equal(map.images.size, before);
    // A crowded screen keeps the most important ones, and pictures that left
    // the screen are released once there are too many.
    map.zoom = 5;
    map.cities.forEach(({ properties }, i) => { properties.rank = i < 120 ? 2 : 6; });
    map.emit('moveend');
    t.mock.timers.tick(1000);
    assert.deepEqual(shown().filter(name => name.startsWith('City')),
      Array.from({ length: 120 }, (_, i) => 'City ' + i).sort());
    // The far side of the globe is not on screen, whatever it projects to.
    map.transform = { isLocationOccluded: ({ lng }) => lng === 2 };
    map.cities = [city('Near', [100, 100]), city('Far', [200, 200])];
    ask('Near', 'Far');
    t.mock.timers.tick(1000);
    assert.ok(map.hasImage(prefix + 'Near'));
    assert.ok(!map.hasImage(prefix + 'Far'));
    delete map.transform;
    // Across the date line tiles give the other world's longitude.
    for (const [center, near, far] of [[179.9, -179.7, -175], [-179.9, 179.7, 175]]) {
      map.center = center;
      map.cities = [city('Near ' + center, [near * 100, 100]), city('Far ' + center, [far * 100, 100])];
      map.emit('moveend');
      t.mock.timers.tick(1000);
      assert.ok(map.hasImage(prefix + 'Near ' + center));
      assert.ok(!map.hasImage(prefix + 'Far ' + center));
    }
    map.center = 1.95;
    // A camera that follows a walk never rests, and still gets its names.
    map.moving = true;
    map.cities = [city('Kranj', [100, 100])];
    ask('Kranj');
    t.mock.timers.tick(4000);
    assert.ok(!map.hasImage(prefix + 'Kranj'));
    // Nor may tiles that keep arriving put it off for good.
    for (let i = 0; i < 10; i++) {
      t.mock.timers.tick(100);
      ask('Other');
      map.emit('sourcedata', { sourceId: 'openmaptiles', isSourceLoaded: true });
    }
    t.mock.timers.tick(1);
    assert.ok(map.hasImage(prefix + 'Kranj'));
    map.moving = false;
    // Enough large pictures: what left the screen is released.
    map.cities = Array.from({ length: 160 }, (_, i) => city('Big ' + i, [i, i]));
    ask(...map.cities.map(({ properties }) => properties.name));
    t.mock.timers.tick(1000);
    map.cities = map.cities.slice(80);
    map.emit('sourcedata', { sourceId: 'openmaptiles', isSourceLoaded: true });
    t.mock.timers.tick(1000);
    map.cities = [city('Last', [10, 10])];
    ask('Last');
    t.mock.timers.tick(1000);
    assert.ok(map.images.size < 160);
    assert.ok(map.hasImage(prefix + 'Last'));
    // The same style loaded again keeps its pictures and still counts them.
    const kept = map.images.size;
    map.style = readStyle(theme);
    map.cities.push(city('Again', [20, 20]));
    map.emit('style.load');
    // Asked while the face loads, with no event after it.
    ask('Again');
    t.mock.timers.tick(1000);
    assert.ok(!map.hasImage(prefix + 'Again'));
    await new Promise(resolve => setImmediate(resolve));
    t.mock.timers.tick(1000);
    assert.equal(map.images.size, kept + 1);
    assert.ok(map.hasImage(prefix + 'Again'));
  }
  // Nothing may be drawn after the map is gone.
  map.cities = [{ geometry: { type: 'Point', coordinates: [1, 1] }, properties: { name: 'Late', rank: 1 } }];
  map.emit('styleimagemissing', { id: 'kubus-place:light:Late' });
  map.emit('remove');
  t.mock.timers.tick(10000);
  assert.ok(!map.hasImage('kubus-place:light:Late'));
  for (const event of map.eventNames()) {
    assert.notEqual(event, 'styleimagemissing');
    assert.notEqual(event, 'resize');
  }
  // A dot that pulses changes the style in every frame, and MapLibre does not
  // report 'load' as long as it does. The names come with the complete view.
  const pulsing = new runtime.Map();
  pulsing.style = readStyle('dark');
  pulsing.cities = [{ geometry: { type: 'Point', coordinates: [1, 1] }, properties: { name: 'Ljubljana', rank: 1 } }];
  pulsing.emit('style.load');
  await new Promise(resolve => setImmediate(resolve));
  for (const event of [{ sourceId: 'openmaptiles', isSourceLoaded: false }, { sourceId: 'kubus_markers', isSourceLoaded: true }]) {
    pulsing.emit('sourcedata', event);
    t.mock.timers.tick(10000);
    assert.equal(pulsing.images.size, 0);
  }
  pulsing.emit('sourcedata', { sourceId: 'openmaptiles', isSourceLoaded: true });
  pulsing.moving = true;
  t.mock.timers.tick(1000);
  assert.equal(pulsing.images.size, 0);
  pulsing.moving = false;
  pulsing.emit('moveend');
  t.mock.timers.tick(1000);
  assert.deepEqual([...pulsing.images.keys()], ['kubus-place:dark:Ljubljana']);
  pulsing.emit('remove');
  let release;
  platform.loadFace = () => new Promise(resolve => { release = resolve; });
  const removed = new runtime.Map();
  removed.style = readStyle('light');
  removed.emit('style.load');
  removed.emit('remove');
  release();
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(removed.style, readStyle('light'));
  platform.loadFace = async () => { throw new Error('font offline'); };
  const offline = new runtime.Map();
  offline.style = readStyle('dark');
  offline.emit('style.load');
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(offline.style, readStyle('dark'));
});

test('SSR family assets are byte-pinned and served with usable MIME, CSP, and revalidation rules', () => {
  const hashes = {
    // Files from the canonical @kubus/family-motion 1.0.2 distribution.
    'k-cursor.js': '9e15da28b7b5a13e5f893a26f9dca93ebfd7c90cb6d1df2fd172b73100ac0ec5',
    'k-native-cursor.css': '0019d73db76b3d25324cd12485bb31cb6f3527c3fc77388ba44c3ac9bcf4adcf',
    'kubus-squares.css': '931a669fc4e78755d9a150f538dfe3d2b9b399c5d492d697781a1176ed94c40e',
    'kubus-squares.js': '6880b2cdc1fd45b552920b579a7edd6158267074eb8df2a6d7a3b77a720be5de',
    'kubus-squares-seed.js': '4a85bdc7488b925a99b2d178a4a69bb7b6118f61edd5e62e8119f7599927474c',
    'kubus-squares-data.json': 'fbf07d40c61979d7fe21e70f9370d0dca4bd204f2dccb23de3b98cf80ecf96fb',
    'kubus-squares.woff2': '5eb67b83891acf1ae003e1de034fd40ffb1be1e51cb9e3e8b18cfe3642a8b9ca',
    'kubus-squares.otf': '6d41dbaf718d1259336f625983d5ddf82af9c007ccdc9c477732ab6f78903828',
  };
  for (const [name, expected] of Object.entries(hashes)) {
    const bytes = readFileSync(resolve(repoRoot, 'web', 'family', name));
    assert.equal(createHash('sha256').update(bytes).digest('hex'), expected, `${name} matches the canonical family asset`);
  }
  const attributes = readFileSync(resolve(repoRoot, '.gitattributes'), 'utf8');
  for (const name of ['kubus-squares.css', 'kubus-squares.js', 'kubus-squares-seed.js']) {
    assert.match(attributes, new RegExp(`^web/family/${name} -text whitespace=cr-at-eol$`, 'm'), `${name} preserves canonical CRLF bytes in Git`);
  }
  assert.ok(readFileSync(resolve(repoRoot, 'web', 'family', 'tokens-member-colours.css'), 'utf8').includes('--k-member-app: #92278f'));

  const init = readFileSync(resolve(repoRoot, 'web', 'family', 'ssr-family-init.js'), 'utf8');
  assert.match(init, /import '\.\/app-cursor\.js'/);
  assert.match(init, /import \{ attach, attachHeader \} from '\.\/kubus-squares\.js'/);
  assert.match(init, /for \(const header of document\.querySelectorAll\('\[data-kubus-header\]'\)\) attachHeader\(header\)/);
  assert.match(init, /handle\.gather\(\)/);
  assert.match(init, /!\['loading', 'slow'\]\.includes\(state\)/);
  assert.match(init, /closest\('\[data-paused\]'\)/);
  assert.match(init, /\[data-takeover-mark\]\[data-kubus-squares\]\[data-member="app"\]\[data-solid\]/);
  assert.match(init, /resizeObserver\.observe\(status, \{ box: 'border-box' \}\)/);
  assert.match(init, /--kubus-takeover-band-height/);
  assert.match(init, /status\.closest\('#public-document'\)/);
  assert.match(init, /removeProperty\('--kubus-takeover-band-height'\)/);

  const familyHeaders = readFileSync(resolve(repoRoot, 'web', 'family', '.htaccess'), 'utf8');
  for (const rule of [
    'AddType text/css .css', 'AddType application/javascript .js', 'AddType application/json .json',
    'AddType font/woff2 .woff2', 'AddType font/otf .otf',
    'Header set Cache-Control "no-cache, max-age=0, must-revalidate"',
  ]) assert.ok(familyHeaders.includes(rule), `family asset serving includes ${rule}`);

  const staticHeaders = readFileSync(resolve(repoRoot, 'web', '.htaccess'), 'utf8');
  assert.match(staticHeaders, /script-src 'self'/);
  const proxy = readFileSync(resolve(repoRoot, 'web', 'seo-proxy.php'), 'utf8');
  assert.match(proxy, /script-src 'self'/);
  const designSync = readFileSync(resolve(repoRoot, 'scripts', 'sync_takeover_status_design.mjs'), 'utf8');
  assert.match(designSync, /const statusTemplate = design\.TAKEOVER_STATUS_MARKUP/);
  assert.match(designSync, /unknown takeover status placeholders/);
  assert.match(designSync, /const KUBUS_TAKEOVER_STATUS_MARKUP = '\$\{statusTemplate\}'/);
  assert.match(proxy, /strtr\(KUBUS_TAKEOVER_STATUS_MARKUP, \[/);
  for (const placeholder of ['locale', 'loading', 'failure', 'retry', 'opening', 'href', 'message', 'appLabel']) {
    assert.ok(proxy.includes(`{{${placeholder}}}`), `PHP template substitution includes {{${placeholder}}}`);
  }
  // B2 still serves B1 takeover markup: the Part A runtime owns these hooks and localized opening flow.
  for (const hook of [
    'data-kubus-takeover-status', 'data-opening-text', 'data-app-href',
    'data-kubus-takeover-message', 'data-kubus-takeover-refresh',
  ]) assert.ok(proxy.includes(hook), `the PHP fallback keeps the B1 takeover hook ${hook}`);
  const takeover = readFileSync(resolve(repoRoot, 'web', 'public_flutter_takeover.js'), 'utf8');
  assert.match(takeover, /document\.querySelector\("\[data-kubus-takeover-status\]"\)/);
  assert.match(takeover, /dataset\.openingText/);
});

const workflow = (name) => readFileSync(
  resolve(repoRoot, '.github', 'workflows', name),
  'utf8',
);
const deployAction = () => readFileSync(
  resolve(repoRoot, '.github', 'actions', 'deploy-web-artifact', 'action.yml'),
  'utf8',
);

test('takeover smoke parses the serialized Flutter event contract', () => {
  assert.deepEqual(
    parseTakeoverEventDetail('{"type":"artwork","id":"art-1","path":"/en/artworks/art-1"}'),
    { type: 'artwork', id: 'art-1', path: '/en/artworks/art-1' },
  );
  assert.equal(parseTakeoverEventDetail('{invalid'), null);
});

test('takeover smoke accepts only the verified guest restore failure', () => {
  const restore = {
    url: productionGuestRestoreUrl,
    method: 'POST',
    status: 401,
    errorCode: 'BROWSER_SESSION_INVALID',
  };
  assert.equal(isExpectedGuestRestore(restore), true);
  assert.equal(isExpectedGuestRestore({ ...restore, status: 404 }), false);
  assert.equal(isExpectedGuestRestore({ ...restore, status: 503 }), false);
  assert.equal(isExpectedGuestRestore({ ...restore, errorCode: 'OTHER' }), false);
  assert.equal(isExpectedGuestRestore({ ...restore, method: 'GET' }), false);

  const consoleError = {
    url: productionGuestRestoreUrl,
    text: 'Failed to load resource: the server responded with a status of 401 ()',
  };
  assert.equal(isGuestRestoreConsoleError(consoleError, 1), true);
  assert.equal(isGuestRestoreConsoleError(consoleError, 0), false);
  assert.equal(isGuestRestoreConsoleError({
    ...consoleError,
    url: 'https://api.kubus.site/api/artworks',
  }, 1), false);
  assert.equal(isGuestRestoreConsoleError({ ...consoleError, text: 'Application error' }, 1), false);
});

function jsonBody(response) {
  return JSON.parse(response.body);
}

test('health stubs preserve ready and writable contracts', () => {
  const ready = jsonBody(buildStableApiStub('https://api.kubus.site/health/ready'));
  const writable = jsonBody(
    buildStableApiStub('https://api.kubus.site/health/writable'),
  );

  assert.deepEqual(ready, { status: 'ok', ready: true });
  assert.equal(writable.writable, true);
  assert.equal(writable.isWritable, true);
  assert.equal(writable.role, 'primary');
});

test('stats stub reflects requested identity, scope, and counters', () => {
  const response = buildStableApiStub(
    'https://api.kubus.site/api/stats/platform/global?metrics=artworks,posts&scope=public',
  );
  const { data } = jsonBody(response);

  assert.equal(data.entityType, 'platform');
  assert.equal(data.entityId, 'global');
  assert.equal(data.scope, 'public');
  assert.deepEqual(data.metrics, ['artworks', 'posts']);
  assert.deepEqual(data.counters, { artworks: 0, posts: 0 });
});

test('collection and telemetry stubs are empty and side-effect free', () => {
  const collection = jsonBody(
    buildStableApiStub('https://api.kubus.site/api/artworks?page=1&limit=100'),
  );
  const telemetry = buildStableApiStub(
    'https://api.kubus.site/api/analytics/app',
    'POST',
  );

  assert.deepEqual(collection.data, []);
  assert.equal(collection.pagination.total, 0);
  assert.deepEqual(telemetry, { status: 204, body: '' });
});

test('API stubs reject hosts outside the explicit QA boundary', () => {
  assert.throws(
    () => buildStableApiStub('https://example.com/api/artworks'),
    /Unsupported QA API host/,
  );
});

test('immutable web artifact preserves files covered by its checksum manifest', () => {
  const buildWorkflow = workflow('web-artifact.yml');
  const deploy = deployAction();
  const stepStart = buildWorkflow.indexOf('- name: Upload immutable web artifact');
  assert.notEqual(stepStart, -1, 'CI must upload the immutable web bundle');

  const nextStep = buildWorkflow.indexOf('\n      - name:', stepStart + 1);
  const uploadStep = buildWorkflow.slice(
    stepStart,
    nextStep === -1 ? buildWorkflow.length : nextStep,
  );
  assert.match(uploadStep, /\binclude-hidden-files:\s*true\b/);
  assert.match(buildWorkflow, /sha256sum -c SHA256SUMS/);
  assert.match(
    deploy,
    /Verify provenance, checksums, and package archive[\s\S]*?\(cd build\/web && sha256sum -c SHA256SUMS\)[\s\S]*?Apply and verify host-local development protection/,
  );
  assert.doesNotMatch(buildWorkflow, /DEV_HTPASSWD_FILE|AuthUserFile/);
});

test('web-root migration remains an explicit manual deployment action', () => {
  for (const name of ['deploy-development.yml', 'release-production.yml']) {
    const caller = workflow(name);
    assert.match(caller, /bootstrap_web_root:\s*[\s\S]*?default:\s*false\s*[\s\S]*?type:\s*boolean/);
    assert.match(caller, /bootstrap_web_root: \$\{\{ github\.event_name == 'workflow_dispatch' && inputs\.bootstrap_web_root \}\}/);
  }
  const deploy = deployAction();
  assert.equal(
    (deploy.match(/if:\s*\$\{\{[^}\r\n]*inputs\.bootstrap_web_root == 'true'[^}\r\n]*\}\}/g) || []).length,
    2,
    "both bootstrap steps must require the explicit caller input to equal the string 'true'",
  );
});

test('CI build metadata keeps semantic versions manual and increments Android-safe builds', () => {
  const first = resolveBuildMetadata({
    version: '0.7.0',
    buildDate: '2026-07-14',
    runNumber: 42,
  });
  const next = resolveBuildMetadata({
    version: '0.7.0',
    buildDate: '2026-07-14',
    runNumber: 43,
  });
  const tomorrow = resolveBuildMetadata({
    version: '0.7.0',
    buildDate: '2026-07-15',
    runNumber: 1,
  });
  const dailyLimit = resolveBuildMetadata({
    version: '0.7.0',
    buildDate: '2026-07-14',
    runNumber: 10000,
  });

  assert.deepEqual(first, {
    version: '0.7.0',
    buildDate: '2026-07-14',
    buildNumber: 261950042,
  });
  assert.ok(next.buildNumber > first.buildNumber);
  assert.equal(dailyLimit.buildNumber, 261960000);
  assert.ok(tomorrow.buildNumber > next.buildNumber);
  assert.throws(
    () => resolveBuildMetadata({ version: '0.7', buildDate: '2026-07-14', runNumber: 1 }),
    /X\.Y\.Z/,
  );
});

test('release artifact workflows propagate generated metadata to platform builds', () => {
  const web = workflow('web-artifact.yml');
  const mobile = workflow('mobile-release.yml');
  const config = readFileSync(resolve(repoRoot, 'lib', 'config', 'config.dart'), 'utf8');

  assert.match(web, /id: metadata[\s\S]*?resolve_ci_build_metadata\.mjs/);
  assert.match(web, /--build-number="\$\{\{ steps\.metadata\.outputs\.build_number \}\}"/);
  assert.match(mobile, /build_number: \$\{\{ steps\.metadata\.outputs\.build_number \}\}/);
  assert.equal((mobile.match(/--build-number="?\$\{\{ needs\.source\.outputs\.build_number \}\}"/g) || []).length, 4);
  assert.match(config, /String\.fromEnvironment\(\s*'KUBUS_APP_VERSION'/);
  assert.match(config, /int\.fromEnvironment\(\s*'KUBUS_BUILD_NUMBER'/);
});

test('Android PR compilation stays unsigned and signing remains release-only', () => {
  const validation = workflow('pr-validation.yml');
  const mobile = workflow('mobile-release.yml');
  const androidJob = validation.slice(validation.indexOf('\n  android:'), validation.indexOf('\n  ios:'));

  assert.match(androidJob, /needs\.changes\.outputs\.android == 'true'/);
  assert.match(androidJob, /flutter build apk --release/);
  assert.doesNotMatch(androidJob, /ANDROID_KEYSTORE|android-release/);
  assert.match(mobile, /environment: android-release/);
  assert.match(mobile, /ANDROID_KEYSTORE_BASE64/);
});

test('mobile publication is explicit, master-derived, and immutable', () => {
  const mobile = workflow('mobile-release.yml');

  assert.match(mobile, /tags: \['v\*'\]/);
  assert.match(mobile, /git merge-base --is-ancestor "\$sha" origin\/master/);
  assert.doesNotMatch(mobile, /workflow_run|branches:\s*\[?master/);
  assert.match(mobile, /environment: android-release/);
  assert.match(mobile, /environment: ios-release/);
  assert.match(mobile, /allowUpdates:\s*false/);
  assert.match(mobile, /replacesArtifacts:\s*false/);
  // A publishing run refuses a tag that already has a release before building.
  assert.match(mobile, /\[ "\$publish" = true \] && gh release view "\$tag"/);
  // Per-platform SHA256SUMS are merged into one asset instead of colliding.
  assert.match(mobile, /find release -type f ! -name SHA256SUMS -print0/);
  assert.match(mobile, /artifacts: dist\/\*/);
});

test('manual mobile builds resolve the requested tag commit from master', () => {
  const mobile = workflow('mobile-release.yml');
  const source = mobile.slice(mobile.indexOf('\n  source:'), mobile.indexOf('\n  android:'));

  assert.match(mobile, /targets:[\s\S]*?options: \[android, ios, both\]/);
  assert.match(source, /\[ "\$EVENT_REF" = refs\/heads\/master \] \|\| fail/);
  assert.match(source, /sha="\$\(git rev-parse --verify "refs\/tags\/\$tag\^\{commit\}"\)"/);
  assert.doesNotMatch(source, /SOURCE_SHA: \$\{\{ github\.sha \}\}/);
  // Version metadata is read from the tagged tree, so the checkout precedes it.
  assert.ok(source.indexOf('git checkout --quiet --detach "$sha"') > 0);
  assert.ok(source.indexOf('git checkout --quiet --detach "$sha"') < source.indexOf('resolve_ci_build_metadata.mjs'));
  assert.match(source, /IOS_RELEASE_ENABLED: \$\{\{ vars\.IOS_RELEASE_ENABLED \}\}/);
  assert.match(mobile, /if: \$\{\{ needs\.source\.outputs\.build_android == 'true' \}\}/);
});

test('iOS publication signs a configured IPA from exact CI inputs before attaching it', () => {
  const mobile = workflow('mobile-release.yml');
  const signing = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'configure_ios_signing.sh'), 'utf8');
  const releaseConfig = readFileSync(resolve(repoRoot, 'ios', 'Flutter', 'Release.xcconfig'), 'utf8');
  const buildConfig = readFileSync(resolve(repoRoot, 'scripts', 'prepare_public_build_config.mjs'), 'utf8');
  const project = readFileSync(
    resolve(repoRoot, 'ios', 'Runner.xcodeproj', 'project.pbxproj'),
    'utf8',
  );

  const iosJob = mobile.slice(mobile.indexOf('\n  ios:'), mobile.indexOf('\n  ios-unsigned:'));
  assert.match(iosJob, /if: \$\{\{ needs\.source\.outputs\.ios_mode == 'signed' \}\}/);
  assert.match(mobile, /environment: ios-release/);
  assert.match(mobile, /IOS_DISTRIBUTION_CERTIFICATE_BASE64/);
  assert.match(mobile, /IOS_PROVISIONING_PROFILE_BASE64/);
  // Signing tools come from the workflow revision and run before the toolchain.
  assert.match(iosJob, /ref: \$\{\{ github\.sha \}\}\r?\n\s+path: \.release-tools\r?\n\s+sparse-checkout: scripts\/deploy/);
  assert.ok(iosJob.indexOf('configure_ios_signing.sh') < iosJob.indexOf('subosito/flutter-action'));
  assert.match(signing, /inspect_ios_profile\.mjs/);
  // Cleanup targets are exported before any decoded material is written.
  assert.ok(signing.indexOf('IOS_SIGNING_KEYCHAIN=') < signing.indexOf('base64 --decode'));
  assert.match(signing, /rm -f "\$certificate_path"/);
  // The identity is the matched certificate's own name, never a fixed role.
  assert.match(signing, /CODE_SIGN_IDENTITY\[sdk=iphoneos\*\] = \$signing_identity/);
  assert.doesNotMatch(signing, /CODE_SIGN_IDENTITY\[sdk=iphoneos\*\] = Apple Distribution/);
  assert.match(iosJob, /CFBundleShortVersionString/);
  assert.match(iosJob, /TeamIdentifier=\$EXPECTED_TEAM_ID/);
  assert.match(iosJob, /\$IOS_PROFILE_UUID/);
  assert.match(iosJob, /get-task-allow/);
  assert.match(iosJob, /ios-build\.json/);
  assert.match(mobile, /flutter build ipa --release/);
  assert.match(mobile, /codesign --verify --deep --strict/);
  assert.match(mobile, /ncipollo\/release-action@[0-9a-f]{40}/);
  assert.match(mobile, /security delete-keychain/);
  assert.match(
    releaseConfig,
    /KUBUS_IOS_BUNDLE_ID=com\.art\.kubus\r?\n#include\? "Release-CI\.xcconfig"/,
  );
  assert.match(releaseConfig, /#include\? "Release-CI\.xcconfig"/);
  assert.match(releaseConfig, /#include\? "Google-CI\.xcconfig"/);
  assert.match(buildConfig, /Google-CI\.xcconfig/);
  assert.match(buildConfig, /KUBUS_GOOGLE_REVERSED_IOS_CLIENT_ID/);
  const appBundleIds = project
    .match(/PRODUCT_BUNDLE_IDENTIFIER = "\$\(KUBUS_IOS_BUNDLE_ID\)";/g) ?? [];
  assert.equal(appBundleIds.length, 3, 'all Runner configurations must share the production bundle ID');
});

test('Flutter index positions art.kubus as an open art map', () => {
  const html = readFileSync(resolve(repoRoot, 'web', 'index.html'), 'utf8');

  assert.match(html, /<title>art\.kubus — Open Art Map and Community Platform<\/title>/);
  assert.match(html, /open, community-led art map/);
  assert.match(html, /"@type": "WebSite"/);
  assert.match(html, /<link rel="canonical" href="https:\/\/app\.kubus\.site\/">/);
  assert.match(html, /"@type": "Organization"/);
  assert.match(html, /"@type": "WebApplication"/);
  assert.doesNotMatch(html, /<meta name="keywords"/);
  assert.doesNotMatch(html, /icons\/Icon-512\.png[^\n]*twitter:image/);
  assert.doesNotMatch(html, /explicitLang|slTitle|legacyHeads/);
});

test('canonical public takeover waits for exact entity readiness and keeps root assets', () => {
  const bootstrap = readFileSync(
    resolve(repoRoot, 'web', 'flutter_bootstrap.js'),
    'utf8',
  );
  const takeover = readFileSync(
    resolve(repoRoot, 'web', 'public_flutter_takeover.js'),
    'utf8',
  );

  assert.match(bootstrap, /entrypointBaseUrl:\s*"\/"/);
  assert.match(bootstrap, /assetBase:\s*"\/"/);
  assert.match(bootstrap, /canvasKitBaseUrl:\s*"\/canvaskit\/"/);
  assert.match(bootstrap, /engineConfig\.hostElement = takeoverHost/);
  assert.match(bootstrap, /flutterServiceWorkerVersion\s*=\s*\{\{flutter_service_worker_version\}\}/);
  assert.match(bootstrap, /__kubusBuildVersion/);
  assert.match(bootstrap, /serviceWorkerVersion:\s*flutterServiceWorkerVersion/);
  assert.match(takeover, /kubus:public-entity-ready/);
  assert.match(takeover, /kubus:public-entity-route-parsed/);
  assert.match(takeover, /public_entity_route_parsed/);
  assert.match(takeover, /value\.type === expected\.type/);
  assert.match(takeover, /value\.id === expected\.id/);
  assert.match(takeover, /value\.path === expected\.path/);
  assert.match(takeover, /const atEntityPath = \(\) => typeof expected\.path === "string" && !expected\.path\.endsWith\("\/"\)/);
  assert.match(takeover, /globalThis\.location\.pathname === expected\.path \|\| globalThis\.location\.pathname === `\$\{expected\.path\}\//);
  assert.match(takeover, /value\.locale === expected\.locale &&\s+atEntityPath\(\)/);
  assert.match(takeover, /publicDocument\.inert = true/);
  assert.match(takeover, /host\.setAttribute\("aria-hidden", "true"\)/);
  assert.match(takeover, /onBootstrapResourceError/);
  assert.match(takeover, /flutter_takeover_failed/);
  // Firefox can deliver a deferred bootstrap failure before this script listens; the failed request must
  // still be detected from Resource Timing, and failure must stay a single idempotent transition.
  assert.match(takeover, /getEntriesByType\?\.\("resource"\)/);
  assert.match(takeover, /responseStatus === 0 \|\| latest\.responseStatus >= 400/);
  assert.match(takeover, /document\.addEventListener\("DOMContentLoaded", verifyBootstrapRequest\)/);
  assert.doesNotMatch(takeover, /setTimeout\([^)]*,\s*2000\)/);
});

test('the private page of a prepared 3D view survives a reload', () => {
  const htaccess = readFileSync(resolve(repoRoot, 'web', '.htaccess'), 'utf8');
  const rules = [...htaccess.matchAll(/^\s*RewriteRule (\S+) index\.html \[L\]/gm)]
    .map(([, pattern]) => new RegExp(pattern))
    .filter((pattern) => !pattern.test(''));
  const served = (path) => rules.some((pattern) => pattern.test(path));
  assert.ok(served('prepared-scan/contract-scan'), '/prepared-scan/<id> boots the app');
  assert.ok(!served('prepared-scan'), 'without an id it is not a page');
  assert.ok(!served('prepared-scan/a/b'), 'nothing deeper is a page');
});

test('web routing reserves public HTML, interactive app and real 404 surfaces', () => {
  const htaccess = readFileSync(resolve(repoRoot, 'web', '.htaccess'), 'utf8');
  const gateway = readFileSync(resolve(repoRoot, 'web', 'seo-proxy.php'), 'utf8');
  const notFound = readFileSync(resolve(repoRoot, 'web', '404.html'), 'utf8');
  const routeManifest = JSON.parse(readFileSync(
    resolve(repoRoot, 'web', 'web_interactive_routes.json'),
    'utf8',
  ));

  assert.match(htaccess, /seo-proxy\.php \[L,QSA\]/);
  assert.doesNotMatch(htaccess, /\[P,L,NE\]/);
  assert.match(htaccess, /\^app\(\?:\/\.\*\)\?\$ index\.html/);
  assert.match(htaccess, /Unknown paths are real 404s/);
  assert.match(htaccess, /RewriteRule \^ - \[R=404,L\]/);
  assert.match(htaccess, /BEGIN GENERATED WEB INTERACTIVE ROUTES/);
  assert.doesNotMatch(htaccess, /RewriteRule \^\.\*\$? index\.html/);
  // The static not-found documents are served by the ErrorDocument above, so they answer 404 and must carry the
  // not-found headers of contract 5.5. `always` keeps them on the error response. 404.sl.html is the Slovene copy.
  assert.match(htaccess, /<FilesMatch "\^404\(\?:\\\.sl\)\?\\\.html\$">\s*Header always set Cache-Control "no-store"\s*Header always set X-Robots-Tag "noindex, follow"\s*<\/FilesMatch>/);
  // Slovene route names that reach the ErrorDocument get the Slovene copy, still as a 404 (contract 6.1).
  for (const line of [
    'RewriteCond %{ENV:REDIRECT_STATUS} ^404$',
    'RewriteRule ^404\\.html$ 404.sl.html [L]',
  ]) {
    assert.ok(htaccess.includes(line), `the Slovene not-found rule is missing: ${line}`);
  }
  // The rule names exactly the Slovene route names the app builds (ShareEntityTypeX.publicWords, and any
  // `locale == 'sl' ? '<segment>'` in lib/) plus the two the renderer owns and the app does not build (umetniki, mesta). A Slovene segment missing from the rule gets
  // the English not-found page without JavaScript, so the set is pinned in both directions.
  const slovene = new Set(['sl', 'umetniki', 'mesta']);
  const kinds = readFileSync(resolve(repoRoot, 'lib', 'services', 'share', 'share_types.dart'), 'utf8');
  const words = [...kinds.matchAll(/ShareEntityType\.\w+ => \('[^']+', '([^']+)'\)/g)];
  assert.equal(words.length, 9, 'every kind of record has its English and its Slovene route word');
  for (const [, segment] of words) slovene.add(segment);
  for (const file of readdirSync(resolve(repoRoot, 'lib'), { recursive: true })) {
    if (!String(file).endsWith('.dart')) continue;
    const source = readFileSync(resolve(repoRoot, 'lib', String(file)), 'utf8');
    for (const [, segment] of source.matchAll(/locale == 'sl' \? '([^']+)'/g)) slovene.add(segment);
  }
  const slovenePattern = htaccess.match(/RewriteCond %\{THE_REQUEST\} \^\(\?:GET\|HEAD\)\\s\/\(\?:([^)]*)\)/);
  assert.ok(slovenePattern, 'the Slovene not-found rule has a THE_REQUEST route-name pattern');
  assert.deepEqual(
    new Set(slovenePattern[1].split('|')),
    slovene,
    'the Slovene not-found rule names every Slovene route name the app builds, and no other',
  );
  const refreshPaths = new Set(routeManifest.routes.map((route) => route.path));
  for (const required of [
    '/', '/en', '/sl', '/app', '/main', '/map', '/community', '/onboarding',
    '/register', '/sign-in', '/secure-account', '/verify-email', '/support',
    '/verify-email/success', '/forgot-password', '/reset-password',
  ]) {
    assert.ok(refreshPaths.has(required), `missing canonical refresh route ${required}`);
  }
  assert.match(gateway, /const KUBUS_SEO_UPSTREAM_ORIGIN = 'https:\/\/api\.kubus\.site'/);
  assert.match(gateway, /\$method !== 'GET' && \$method !== 'HEAD'/);
  assert.match(gateway, /CURLOPT_FOLLOWLOCATION => false/);
  assert.match(gateway, /CURLOPT_PROTOCOLS/);
  assert.match(gateway, /X-Robots-Tag: noindex, follow/);
  assert.match(gateway, /Cache-Control: no-store, max-age=0/);
  assert.match(gateway, /if \(\$status >= 400\)/);
  assert.doesNotMatch(gateway, /HTTP_(?:AUTHORIZATION|COOKIE)/);
  assert.doesNotMatch(gateway, /getenv\s*\(/);
  assert.match(notFound, /<meta name="robots" content="noindex, follow">/);
  assert.match(notFound, /href="\/en\/artworks"/);
});

test('the static not-found documents use the backend public shell and family assets in both locales', () => {
  // The documents are generated through backend renderNotFound(); the snapshot records its shared shell.
  const snapshot = JSON.parse(readFileSync(resolve(repoRoot, 'scripts', 'qa', 'fixtures', 'public_shell.json'), 'utf8'));
  // The snapshot records the backend page shell, header, copy, font faces, and generated server SVG fixture.
  assert.deepEqual(
    snapshot.sources.map((source) => source.path),
    [
      'src/services/seoPublicPagesService.js',
      'src/services/publicSiteHeader.js',
      'src/services/publicLocaleStrings.js',
      'src/services/seoBrandFonts.js',
      'src/services/publicFamilyMarks.generated.json',
    ],
    'the snapshot records every backend input of the shell',
  );
  const documents = {
    en: readFileSync(resolve(repoRoot, 'web', '404.html'), 'utf8'),
    sl: readFileSync(resolve(repoRoot, 'web', '404.sl.html'), 'utf8'),
  };
  const anchors = (block) => [...block.matchAll(/<a (?:class="[^"]*" )?href="([^"]*)"[^>]*>(.*?)<\/a>/g)]
    .map((match) => [match[1], match[2]]);
  const section = (block, tag) => block.match(new RegExp(`<${tag}[^>]*>([\\s\\S]*?)</${tag}>`))[1];
  const styleOf = (page) => page.match(/<style>([\s\S]*?)<\/style>/)[1];
  const strongKubus = /<strong><em>kubus(?:u)?<\/em><\/strong>/g;
  // The gateway's error page names the artworks hub with the same words on each locale (ruling 32, contract 6.2).
  const gatewayBrowse = Object.fromEntries(
    [...readFileSync(resolve(repoRoot, 'web', 'seo-proxy.php'), 'utf8')
      .matchAll(/'(en|sl)' => \['(\/[^']*)', '([^']*)'\]/g)]
      .map(([, locale, href, label]) => [locale, [href, label]]),
  );
  const copy = {
    en: {
      title: 'Not on kubus any more | art.kubus',
      heading: '<h1>Oops, this is no longer on <strong><em>kubus</em></strong>.</h1>',
      line: '<p class="lead">This is no longer on <strong><em>kubus</em></strong>.</p>',
      next: '<p>But there is a lot of art that is. Come and find some.</p>',
      nav: ['/en/artworks', '/en/artists', '/en/institutions', '/en/cities', '/en/events', '/en/map'],
      actions: [
        ['https://app.kubus.site/map?lang=en', 'Open the art map'],
        ['/en/artworks', 'Browse artworks'],
        ['/en/institutions', 'Museums and galleries'],
      ],
      footer: ['/en', '/en/map', '/en/institutions', '/en/cities', 'https://art.kubus.site/'],
    },
    sl: {
      title: 'Ni več na kubusu | art.kubus',
      heading: '<h1>Ups, tega na <strong><em>kubusu</em></strong> ni več.</h1>',
      line: '<p class="lead">Tega na <strong><em>kubusu</em></strong> ni več.</p>',
      next: '<p>Je pa tu še veliko umetnosti. Pridi in jo razišči.</p>',
      nav: ['/sl/umetnine', '/sl/umetniki', '/sl/institucije', '/sl/mesta', '/sl/dogodki', '/sl/zemljevid'],
      actions: [
        ['https://app.kubus.site/map?lang=sl', 'Odpri zemljevid'],
        ['/sl/umetnine', 'Razišči umetnine'],
        ['/sl/institucije', 'Muzeji in galerije'],
      ],
      footer: ['/sl', '/sl/zemljevid', '/sl/institucije', '/sl/mesta', 'https://art.kubus.site/sl/'],
    },
  };
  for (const [locale, expected] of Object.entries(copy)) {
    const page = documents[locale];
    const head = page.slice(0, page.indexOf('<body>'));
    const body = page.slice(page.indexOf('<body'));
    const shell = snapshot.locales[locale];

    // Page level (contract 5.2): the shared public shell, noindex, and no entity metadata or Flutter takeover.
    assert.match(head, new RegExp(`<html lang="${locale}">`), `${locale} language`);
    assert.ok(head.includes(`<title>${expected.title}</title>`), `${locale} title`);
    assert.match(head, /<meta name="robots" content="noindex, follow">/, `${locale} robots`);
    assert.doesNotMatch(page, /public_flutter_takeover|flutter_bootstrap|id="flutter-host"|kubus:app-ready|kubus:public-entity|application\/ld\+json|rel="canonical"|hreflang|og:image|twitter:image/i, `${locale} starts no app or entity metadata`);
    assert.match(head, /href="\/family\/kubus-squares\.css"/);
    assert.match(head, /href="\/family\/tokens-member-colours\.css"/);
    assert.match(head, /<script src="\/family\/kubus-squares-seed\.js"><\/script>/);
    assert.match(head, /<script type="module" src="\/family\/ssr-family-init\.js"><\/script>/);
    assert.doesNotMatch(page, /Space Mono|space-mono|eyebrow|kicker|pill|chip|counter/i, `${locale} no mono or template furniture`);
    assert.match(head, /url\("\/seo-fonts\/sofia-sans-latin\.woff2"\)/, `${locale} Sofia Sans from the site`);
    assert.doesNotMatch(page, /url\("(?!\/|data:)/, `${locale} no third-party font or image`);
    for (const [url] of page.matchAll(/https?:\/\/[^"\s)]+/g)) {
      const cleanUrl = url.replace(/[">']+$/g, '');
      if (cleanUrl === 'http://www.w3.org/2000/svg') continue;
      assert.match(cleanUrl, /^https:\/\/(?:(?:app|art|node)\.kubus\.site|kubus\.site)(?:\/|$)/);
    }

    // The shell is the backend's (contract 1.1 and 1.2): stylesheet, skip link, header and footer are the snapshot's bytes.
    assert.equal(styleOf(page), snapshot.css, `${locale} stylesheet is the backend shell`);
    assert.ok(body.includes(shell.skip), `${locale} skip link is the backend's`);
    assert.ok(body.includes(shell.header), `${locale} header is the backend's`);
    assert.ok(body.includes(shell.footer), `${locale} footer is the backend's`);

    // Copy (contract 5.1): one semantic gone heading, the owner's lede, and the same public routes.
    assert.equal([...body.matchAll(/<h1(?:\s|>)/g)].length, 1, `${locale} has one semantic h1`);
    assert.match(body, /<h1 class="square-public-heading sq-gone"/);
    assert.match(body, locale === 'en' ? /aria-label="oops\."/ : /aria-label="ups\."/, `${locale} square gone label`);
    assert.match(styleOf(page), /@font-face\{font-family:"kubus squares";src:url\("\/family\/kubus-squares\.woff2"\)/, `${locale} serves the square title font`);
    assert.ok(body.includes(expected.line), `${locale} line`);
    assert.ok(body.includes(expected.next), `${locale} localized follow-up`);
    assert.match(shell.header, /data-kubus-squares data-member="app" data-solid/);
    assert.match(shell.header, new RegExp(`https://app\\.kubus\\.site/map\\?lang=${locale}`));
    const footerNavs = [...shell.footer.matchAll(/<nav[^>]*>([\s\S]*?)<\/nav>/g)].map(([, nav]) => nav);
    assert.deepEqual(anchors(footerNavs[0]).map(([href]) => href), expected.nav, `${locale} Explore footer links preserve header order`);
    const actionsBlock = body.match(/<ul class="actions">([\s\S]*?)<\/ul>/)[1];
    assert.deepEqual(anchors(actionsBlock), expected.actions, `${locale} action links`);
    assert.deepEqual(anchors(footerNavs[1]).map(([href]) => href), expected.footer, `${locale} footer links`);
    const [browseHref, browseLabel] = gatewayBrowse[locale];
    assert.deepEqual(
      expected.actions.find(([href]) => href === browseHref),
      [browseHref, browseLabel],
      `${locale} artworks action names the hub as the gateway does`,
    );
    // Visible text: every "kubus" is bold italic (contract 1.10); attribute values and the header's hook are not copy.
    const visible = body
      .replace(/<span class="kubus-squares__label">[^<]*<\/span>/g, '')
      .replace(/\s(?:href|lang|hidden|class|aria-label|id|style)="[^"]*"/g, '')
      .replace(/\sdata-[a-zA-Z0-9-]+(?:="[^"]*")?/g, '')
      .replace(strongKubus, '');
    assert.doesNotMatch(visible, /kubus/i, `${locale} plain kubus in visible text`);
    if (locale === 'sl') {
      // Slovene chrome carries no English word from the contract's denylist (6.6).
      assert.doesNotMatch(
        body.replace(/<[^>]+>/g, ' '),
        /\b(Opening hours|Admission|Free|Paid|Website|Visit|Nearby|Related|Artworks|Artists|Institutions|Cities|Events|Map|Open|Monday to Sunday|Mon to Sun|closed|Authorship|attribution|Posted by|Read more|Cultural institution|Reviewed|ODbL|Previous|Next|Main|Breadcrumb|Retry|Something)\b/i,
      );
    }
  }
  // The two documents differ only in language and copy: the same stylesheet bytes (contract 1.1).
  assert.equal(styleOf(documents.en), styleOf(documents.sl));
});

// Review finding, ruling 56: the answers of the not-found pages do not change in part A. The opening-state rule (ruling 61)
// styles a takeover control, which a static not-found page never has, so it is left out of these documents and of the
// snapshot that describes them.
test('the static not-found documents and their snapshot carry no takeover-only opening rule (ruling 56)', () => {
  const snapshot = JSON.parse(readFileSync(resolve(repoRoot, 'scripts', 'qa', 'fixtures', 'public_shell.json'), 'utf8'));
  for (const name of ['404.html', '404.sl.html']) {
    const page = readFileSync(resolve(repoRoot, 'web', name), 'utf8');
    assert.doesNotMatch(page, /data-state="opening"/, `${name} carries no takeover-only rule`);
  }
  assert.doesNotMatch(snapshot.css, /data-state="opening"/, 'the snapshot stylesheet is the stylesheet of the static documents');
});

test('a shell source is digested over its LF text, so a CRLF checkout of the backend writes the snapshot an LF checkout writes', () => {
  const lf = Buffer.from('export const a = 1;\nexport const b = 2;\n');
  const crlf = Buffer.from('export const a = 1;\r\nexport const b = 2;\r\n');
  assert.equal(sourceDigest(lf), 'fbfbcf152280f449324deb51f60768d8da86a478715a2929ea2a5de316acc3b3');
  assert.equal(sourceDigest(crlf), sourceDigest(lf), 'a CRLF line ending is not content');
  assert.notEqual(sourceDigest(Buffer.from('a\rb')), sourceDigest(Buffer.from('a\nb')), 'a lone CR is content');
  assert.equal(sourceDigest(Buffer.from('Odkrivaj čšž\r\n')), sourceDigest(Buffer.from('Odkrivaj čšž\n')), 'non-ASCII bytes are digested unchanged');
  const sync = readFileSync(resolve(repoRoot, 'scripts', 'sync_public_shell.mjs'), 'utf8');
  assert.match(sync, /sha256: sourceDigest\(readFileSync\(resolve\(backend, path\)\)\)/, 'the snapshot digests each source with the shared digest');
  assert.doesNotMatch(sync, /createHash\('sha256'\)\.update\(readFileSync/, 'the raw bytes of a checkout are never hashed');
  for (const source of JSON.parse(readFileSync(resolve(repoRoot, 'scripts', 'qa', 'fixtures', 'public_shell.json'), 'utf8')).sources) {
    assert.match(source.sha256, /^[0-9a-f]{64}$/, `${source.path} carries a sha256`);
  }
});

test('production smoke verifies direct app entry and unknown-route status', () => {
  const smoke = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'smoke_production_web.sh'), 'utf8');

  // Root, /en and /sl now boot the Flutter application directly; Flutter is
  // required at the locale entries rather than being a failure signal.
  assert.match(smoke, /for route in app onboarding register support en sl; do[\s\S]*?flutter_shell\.mjs" "\$work_dir\/\$route\.html"/);
  assert.match(smoke, /if root_status=.*\)" &&[\s\S]*?flutter_shell\.mjs" "\$work_dir\/root\.html"/);
  assert.doesNotMatch(smoke, /public HTML unexpectedly loads the interactive app bundle/i);
  assert.match(smoke, /__deploy_unknown_\$SOURCE_SHA/);
  assert.match(smoke, /write-out '%\{http_code\}'.* = 404/);
  assert.match(smoke, /--header 'Cache-Control: no-cache'/);
  assert.match(smoke, /--header 'Pragma: no-cache'/);
  assert.doesNotMatch(smoke, /deploy_sha=/);
});

test('deployed public takeover smoke remains opt-in and verifies the complete handoff', () => {
  const smoke = readFileSync(
    resolve(repoRoot, 'scripts', 'qa', 'public_flutter_takeover_smoke.mjs'),
    'utf8',
  );
  const qaPackage = readFileSync(resolve(repoRoot, 'scripts', 'qa', 'package.json'), 'utf8');
  const buildWorkflow = workflow('web-artifact.yml');

  assert.match(qaPackage, /"qa:public-takeover": "node \.\/public_flutter_takeover_smoke\.mjs"/);
  assert.match(smoke, /EXPECT_PUBLIC_FLUTTER_TAKEOVER/);
  assert.match(smoke, /id=\["'\]public-document/);
  assert.match(smoke, /id=\["'\]flutter-host/);
  assert.match(smoke, /public_flutter_takeover\\\.js/);
  assert.match(smoke, /flutter_bootstrap\\\.js/);
  assert.match(smoke, /kubus:public-entity-ready/);
  assert.match(smoke, /did not emit canonical route-parsed/);
  assert.match(smoke, /route-parsed ID did not match requested URL/);
  assert.match(smoke, /route-parsed path did not match requested URL/);
  assert.match(smoke, /kubus-takeover-complete/);
  assert.match(smoke, /flutter_service_worker\.js/);
  assert.match(smoke, /name: 'desktop', viewport: \{ width: 1440, height: 1000 \}/);
  assert.match(smoke, /name: 'mobile', viewport: \{ width: 390, height: 844 \}/);
  assert.match(smoke, /PUBLIC_TAKEOVER_BROWSER_REPETITIONS/);
  assert.match(smoke, /expectTakeover \? 2 : 1/);
  assert.match(smoke, /const browser = await browserType\.launch/);
  assert.match(smoke, /finally \{\s*await browser\.close\(\);/);
  // The WAF bypass secret must be scoped to the deployment origin (raw fetches
  // and per-request Playwright routing) and never broadcast context-wide.
  assert.match(smoke, /function bypassHeadersFor\(/);
  assert.match(smoke, /\.origin === targetOrigin/);
  assert.doesNotMatch(smoke, /extraHTTPHeaders/);
  // Playwright routing injects the header only on the same-origin branch.
  assert.match(
    smoke,
    /if \(sameOrigin\) \{\s*await route\.continue\(\{ headers: \{ \.\.\.request\.headers\(\), 'x-deploy-smoke': smokeBypassToken \} \}\);\s*\} else \{\s*await route\.continue\(\);/,
  );
  assert.match(buildWorkflow, /--dart-define=PUBLIC_FLUTTER_TAKEOVER_ENABLED=true/);
  assert.match(buildWorkflow, /--dart-define=SEO_PUBLIC_PAGES_ENABLED=true/);
});

test('production SEO contract scopes the WAF header to the origin and classifies 415 without leaking the token', () => {
  const contract = readFileSync(
    resolve(repoRoot, 'scripts', 'qa', 'production_seo_contract.mjs'),
    'utf8',
  );
  // The header set is derived from the token and only spread into same-origin
  // requests (all fetches target `${ORIGIN}${path}`); no absolute external URL
  // is ever fetched with the bypass header.
  assert.match(contract, /const BYPASS_HEADERS = SMOKE_BYPASS_TOKEN \? \{ 'X-Deploy-Smoke': SMOKE_BYPASS_TOKEN \} : \{\};/);
  assert.match(contract, /httpFetch\(`\$\{ORIGIN\}\$\{path\}`/);
  assert.doesNotMatch(contract, /fetch\(`https?:\/\/\$\{?(?!ORIGIN)/);
  // A 415 anywhere is surfaced as a WAF diagnosis, never as a content failure,
  // and the token value is never printed.
  assert.match(contract, /if \(response\.status === 415\) wafBlockObserved = true;/);
  assert.match(contract, /WAF diagnosis \(token value never shown\)/);
  assert.doesNotMatch(contract, /console\.(log|error)\([^\n]*SMOKE_BYPASS_TOKEN/);
});

test('production smoke fails closed on a WAF 415 with a token-safe diagnosis', () => {
  const smoke = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'smoke_production_web.sh'), 'utf8');
  const diagnostics = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'waf_smoke_diagnostics.sh'), 'utf8');

  // The smoke sources the shared diagnosis and calls it before failing the root
  // assertion; it still dies (fail closed) -- a 415 is never a pass.
  assert.match(smoke, /waf_smoke_diagnostics\.sh/);
  assert.match(smoke, /waf_diagnose "\$origin" "\$root_status" ""/);
  assert.match(smoke, /die "root did not boot the Flutter application/);
  // The diagnosis never echoes the token and requires a Netcup investigation
  // rather than applying the former Domenca host exception.
  assert.doesNotMatch(diagnostics, /echo[^\n]*\$SMOKE_BYPASS_TOKEN|printf[^\n]*\$SMOKE_BYPASS_TOKEN/);
  assert.match(diagnostics, /Verify the Netcup response.*Netcup support/);
  assert.match(diagnostics, /do not apply the old Domenca rule/);
});

test('smoke clients route through the SSH SOCKS egress when SMOKE_SOCKS_PROXY is set', () => {
  const prodSmoke = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'smoke_production_web.sh'), 'utf8');
  const devSmoke = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'smoke_development_web.sh'), 'utf8');
  const seo = readFileSync(resolve(repoRoot, 'scripts', 'qa', 'production_seo_contract.mjs'), 'utf8');
  const takeover = readFileSync(resolve(repoRoot, 'scripts', 'qa', 'public_flutter_takeover_smoke.mjs'), 'utf8');

  // curl clients add --proxy from SMOKE_SOCKS_PROXY, only when it is set.
  for (const smoke of [prodSmoke, devSmoke]) {
    assert.match(smoke, /SMOKE_SOCKS_PROXY/);
    assert.match(smoke, /smoke_proxy_args=\(--proxy "\$SMOKE_SOCKS_PROXY"\)/);
  }

  // Node SEO contract routes through Playwright's SOCKS-capable request API only
  // when proxying (no new dependency), and adapts it to the fetch shape.
  assert.match(seo, /const SMOKE_SOCKS_PROXY = \(process\.env\.SMOKE_SOCKS_PROXY \?\? ''\)\.trim\(\);/);
  assert.match(seo, /await import\('playwright'\)/);
  assert.match(seo, /await httpFetch\(`\$\{ORIGIN\}\$\{path\}`/);

  // Playwright takeover routes both the browsers and the raw probes through the
  // proxy; the raw probes go through an API request context, browsers via launch.
  assert.match(takeover, /const smokeSocksProxy = \(process\.env\.SMOKE_SOCKS_PROXY \|\| ''\)\.trim\(\);/);
  assert.match(takeover, /\.\.\.\(smokeProxyOption \? \{ proxy: smokeProxyOption \} : \{\}\)/);
  assert.match(takeover, /await rawFetch\(/);
  assert.doesNotMatch(takeover, /await fetch\(/);
});

test('production deployment enforces and can roll back the canonical takeover smoke', () => {
  const deploy = deployAction();
  const release = workflow('release-production.yml');
  const smoke = readFileSync(resolve(repoRoot, 'scripts', 'deploy', 'smoke_production_web.sh'), 'utf8');

  // The composite action consumes takeover configuration as inputs; a composite
  // action cannot read the `vars` context directly.
  assert.match(deploy, /EXPECT_PUBLIC_FLUTTER_TAKEOVER: \$\{\{ inputs\.expect_public_flutter_takeover/);
  assert.match(deploy, /PUBLIC_TAKEOVER_URL: \$\{\{ inputs\.public_takeover_url \}\}/);
  assert.match(deploy, /PUBLIC_TAKEOVER_MISSING_URL: \$\{\{ inputs\.public_takeover_missing_url \}\}/);

  // The environment-bound production caller forwards those variables from `vars`.
  assert.match(release, /expect_public_flutter_takeover: \$\{\{ vars\.EXPECT_PUBLIC_FLUTTER_TAKEOVER \}\}/);
  assert.match(release, /public_takeover_url: \$\{\{ vars\.PUBLIC_TAKEOVER_URL \}\}/);
  assert.match(release, /public_takeover_missing_url: \$\{\{ vars\.PUBLIC_TAKEOVER_MISSING_URL \}\}/);

  assert.match(deploy, /npx --no-install playwright install --with-deps chromium firefox[\s\S]*id: promote/);
  assert.match(smoke, /npm --prefix scripts\/qa run qa:public-takeover/);
  assert.match(
    deploy,
    /id: production_smoke[\s\S]*?smoke_production_web\.sh[\s\S]*?Roll back failed post-promotion smoke[\s\S]*?steps\.production_smoke\.outcome == 'failure'/,
  );
});

test('web deployment retries SSH reachability before mutating the release root', () => {
  const deploy = deployAction();

  assert.match(deploy, /Wait for SSH deployment endpoint/);
  assert.match(deploy, /for attempt in 1 2 3 4 5 6/);
  assert.match(deploy, /timeout 15 bash -c/);
  assert.match(deploy, /no remote files were changed/);
  assert.match(
    deploy,
    /Wait for SSH deployment endpoint[\s\S]*?Prepare versioned incoming directory/,
  );
});

test('runtime smoke does not trigger the service-worker reload escape hatch', () => {
  const smoke = readFileSync(
    resolve(repoRoot, 'scripts', 'qa', 'web_runtime_smoke.mjs'),
    'utf8',
  );

  assert.match(smoke, /page\.goto\(`\$\{appUrl\}\/`/);
  assert.doesNotMatch(smoke, /page\.goto\([^\n]*clear_sw/);
  assert.doesNotMatch(smoke, /isExpectedRequestFailure/);
});

test('an aborted report is set aside only for an answer the page read to its end', () => {
  const url = 'https://api.kubus.site/api/art-markers?limit=80';
  const aborted = { url, error: 'net::ERR_ABORTED' };
  const left = withoutFullyReadAnswers;
  assert.deepEqual(left([aborted], [url], [url]), []);
  assert.deepEqual(left([aborted, aborted], [url, url], [url, url]), []);
  assert.deepEqual(left([aborted], [url], []), [aborted], 'a request that was cut off');
  assert.deepEqual(left([aborted], [url, url], [url]), [aborted], 'one of two was cut off');
  assert.deepEqual(left([aborted], [url], [`${url}&page=2`]), [aborted], 'another address');
  const refused = { url, error: 'net::ERR_CONNECTION_REFUSED' };
  assert.deepEqual(left([refused], [url], [url]), [refused], 'any other error');
});

test('an answer counts as read only when its body ended before the reader was closed', async () => {
  const kept = { fetch: globalThis.fetch, getReader: ReadableStream.prototype.getReader };
  const proto = ReadableStreamDefaultReader.prototype;
  const { read, cancel } = proto;
  const answer = (url, open) => {
    const body = new ReadableStream({ start(c) { c.enqueue(new Uint8Array([1])); if (!open) c.close(); } });
    return { ok: true, url, body };
  };
  globalThis.fetch = async (url) => answer(url, url.endsWith('open'));
  try {
    recordFullyReadAnswers();
    const whole = (await fetch('https://x/whole')).body.getReader();
    while (!(await whole.read()).done);
    await whole.cancel();
    const { body } = await fetch('https://x/open');
    const cut = body.getReader();
    await cut.read();
    const waiting = cut.read();
    await cut.cancel();
    assert.equal((await waiting).done, true);
    cut.releaseLock();
    assert.equal((await body.getReader().read()).done, true, 'opened again after the cancel');
    assert.deepEqual(globalThis.__kubusFullyReadAnswers, ['https://x/whole']);
  } finally {
    globalThis.fetch = kept.fetch;
    ReadableStream.prototype.getReader = kept.getReader;
    Object.assign(proto, { read, cancel });
    delete globalThis.__kubusFullyReadAnswers;
  }
});
