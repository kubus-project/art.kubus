'use strict';

// A failed engine start must reach the takeover controller. When only canvaskit.wasm fails, the Flutter loader rejects
// detached promises that no catch handler in flutter_bootstrap.js sees; the template listens for those until the engine
// is ready. Unrelated rejections must never count. A request that simply hangs is the takeover controller's to handle.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'web', 'flutter_bootstrap.js'), 'utf8');

function run({ entityPage = true, engineStartRemainingMs } = {}) {
  const state = { fails: 0, ready: 0, loaderOptions: null, listeners: {}, timers: [], cleared: [] };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: (options) => { state.loaderOptions = options; return new Promise(() => {}); } } },
    location: { href: 'https://example.test/en/artworks/1', origin: 'https://example.test' },
    document: {
      readyState: 'complete',
      hidden: false,
      documentElement: { classList: { contains: () => false } },
      getElementById: (id) => (entityPage && id === 'kubus-public-entity-bootstrap' ? {} : null),
    },
    navigator: { connection: { saveData: true } },
    setTimeout: (fn, ms) => { const id = state.timers.length + 1; state.timers.push({ fn, ms, id }); return id; },
    clearTimeout: (id) => { state.cleared.push(id); },
    requestIdleCallback: (fn) => { fn(); },
    addEventListener: (name, fn) => { (state.listeners[name] ||= []).push(fn); },
    removeEventListener: (name, fn) => { state.listeners[name] = (state.listeners[name] || []).filter((x) => x !== fn); },
    kubusPublicTakeover: entityPage ? {
      bootstrapStarted() {},
      hostElement: () => null,
      registerStartNow: (fn) => { state.startNow = fn; },
      engineReady: () => { state.ready += 1; },
      fail: () => { state.fails += 1; },
      ...(engineStartRemainingMs === undefined ? {} : { engineStartRemainingMs: () => engineStartRemainingMs }),
    } : undefined,
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(source, sandbox);
  // A public page starts the engine when the visitor asks for the app.
  state.startNow?.();
  state.reject = (reason) => { for (const fn of [...(state.listeners.unhandledrejection || [])]) fn({ reason }); };
  return state;
}

const rejection = (message, stack = '') => Object.assign(new TypeError(message), { stack });

test('a CanvasKit asset rejection before the engine is ready fails the takeover once', () => {
  const s = run();
  assert.ok(s.loaderOptions, 'engine start was called');
  s.reject(rejection("Failed to execute 'compile' on 'WebAssembly': HTTP status code is not ok"));
  assert.equal(s.fails, 1);
  s.reject(rejection('Failed to fetch', 'at k (http://x/flutter_bootstrap.js:6:1689)'));
  assert.equal(s.fails, 1, 'the watch is removed after the first failure');
});

test('a loader fetch rejection raised from the bootstrap file fails the takeover', () => {
  const s = run();
  s.reject(rejection('Failed to fetch', 'TypeError: Failed to fetch\n    at k (http://localhost/flutter_bootstrap.js:6:1689)'));
  assert.equal(s.fails, 1);
});

test('unrelated rejections, including service worker ones, never fail the takeover', () => {
  const s = run();
  s.reject(rejection('boom', 'at somewhere (http://x/analytics.js:1:1)'));
  s.reject('a plain string');
  s.reject(rejection('Failed to register a ServiceWorker', 'at k (http://x/flutter_bootstrap.js:6:1)'));
  assert.equal(s.fails, 0);
});

test('once the engine is ready the watch is gone: later rejections do nothing', async () => {
  const s = run();
  await s.loaderOptions.onEntrypointLoaded({ initializeEngine: async () => ({ runApp: async () => {} }) });
  assert.equal(s.ready, 1);
  s.reject(rejection("Failed to execute 'compile' on 'WebAssembly': nope"));
  assert.equal(s.fails, 0);
});

test('a synchronous engine failure still fails exactly once and stops the watch', async () => {
  const s = run();
  await s.loaderOptions.onEntrypointLoaded({ initializeEngine: async () => { throw new Error('init failed'); } });
  assert.equal(s.fails, 1);
  s.reject(rejection('Failed to fetch', 'at k (http://x/flutter_bootstrap.js:6:1)'));
  assert.equal(s.fails, 1);
});

test('a start that only hangs is never failed or reported ready by the bootstrap', () => {
  const s = run();
  const before = s.timers.length;
  s.startNow();
  assert.equal(s.timers.length, before, 'the engine start sets no limit of its own');
  for (const timer of s.timers) timer.fn();
  assert.equal(s.fails, 0, 'a slow line is not a failure');
  assert.equal(s.ready, 0, 'no fake readiness');
});

test('a mixed-version controller deadline still fails a stalled engine at the remaining budget', () => {
  const s = run({ engineStartRemainingMs: 2750 });
  const deadline = s.timers.find((timer) => timer.ms === 2750);
  assert.ok(deadline, 'the old controller supplied the remaining engine budget');
  deadline.fn();
  assert.equal(s.fails, 1, 'a stalled engine reaches the old controller failure path');
  assert.equal(s.ready, 0);
});

test('the mixed-version deadline clears on readiness, while the current controller has no duplicate', async () => {
  const oldController = run({ engineStartRemainingMs: 2750 });
  const deadline = oldController.timers.find((timer) => timer.ms === 2750);
  assert.ok(deadline, 'the old controller supplied the remaining engine budget');
  await oldController.loaderOptions.onEntrypointLoaded({ initializeEngine: async () => ({ runApp: async () => {} }) });
  assert.equal(oldController.ready, 1);
  assert.ok(oldController.cleared.includes(deadline.id), 'readiness cancels the legacy deadline');

  const currentController = run();
  assert.equal(currentController.timers.length, 0, 'the current controller keeps sole ownership of its deadline');
});

test('an app route (no takeover) installs nothing and cannot throw', () => {
  const s = run({ entityPage: false });
  assert.ok(s.loaderOptions);
  assert.equal((s.listeners.unhandledrejection || []).length, 0);
  assert.equal(s.timers.some((x) => x.ms === 150000), false);
});

test('Firefox and Safari bare fetch errors (empty stack) fail the takeover; a foreign script stack does not', () => {
  for (const message of ['NetworkError when attempting to fetch resource.', 'Load failed', 'Failed to fetch']) {
    const s = run();
    s.reject(rejection(message, ''));
    assert.equal(s.fails, 1, message);
  }
  const foreign = run();
  foreign.reject(rejection('Failed to fetch', 'at track (http://x/analytics.js:1:1)'));
  foreign.reject(rejection('Load failed', 'at x (http://x/other.js:2:2)'));
  assert.equal(foreign.fails, 0);
});

test("Safari's wasm MIME-type rejection (a 404 or 503 for canvaskit.wasm) fails the takeover", () => {
  const s = run();
  s.reject(rejection("Unexpected response MIME type. Expected 'application/wasm'", ''));
  assert.equal(s.fails, 1);
});

