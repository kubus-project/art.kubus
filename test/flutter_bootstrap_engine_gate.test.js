'use strict';

// A public entity page stays the server's page until the visitor asks for the app; the files are only fetched
// quietly. Someone who already had the app open in this tab gets it back by itself. App routes start at once, and
// the takeover controller sees the script run at once and call bootstrapStarted.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'web', 'flutter_bootstrap.js'), 'utf8');

// The parts of a document and address the template reads.
function page({ entityPage, publicHost = false, readyState = 'loading', autoStart = false }) {
  return {
    location: { href: 'https://example.test/en/artworks/1', origin: 'https://example.test' },
    URL,
    document: {
      readyState,
      hidden: false,
      documentElement: { classList: { contains: (name) => autoStart && name === 'kubus-takeover-auto-start' } },
      addEventListener() {},
      removeEventListener() {},
      getElementById: (id) => {
        if (entityPage && id === 'kubus-public-entity-bootstrap') return {};
        if (publicHost && id === 'flutter-host') return {};
        return null;
      },
    },
  };
}

// Runs the template with the Flutter placeholders stubbed and returns what happened.
function run({ entityPage, readyState = 'loading', autoStart = false, connection }) {
  const calls = { loads: 0, started: 0, timers: [], idle: [], listeners: {}, fetched: [] };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: () => { calls.loads += 1; return Promise.resolve(); } } },
    ...page({ entityPage, readyState, autoStart }),
    navigator: { connection },
    fetch: (url) => { calls.fetched.push(url); return Promise.resolve({ ok: true }); },
    setTimeout: (fn, ms) => { calls.timers.push({ fn, ms }); return calls.timers.length; },
    requestIdleCallback: (fn, opts) => { calls.idle.push({ fn, opts }); },
    addEventListener: (name, fn, opts) => { calls.listeners[name] = { fn, opts }; },
    kubusPublicTakeover: { bootstrapStarted: () => { calls.started += 1; }, hostElement: () => null, engineReady() {}, fail() {} },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(source, sandbox);
  return calls;
}

test('an app route starts the engine immediately', () => {
  const calls = run({ entityPage: false });
  assert.equal(calls.loads, 1);
  assert.equal(calls.started, 1);
});

test('a public entity page tells the controller at once and never starts the engine by itself', async () => {
  const calls = run({ entityPage: true });
  assert.equal(calls.started, 1, 'bootstrapStarted is still called immediately');
  assert.equal(calls.timers.length, 0, 'no timer stands ready to switch the page');
  assert.ok(calls.listeners.load, 'the quiet download waits for the load event');
  calls.listeners.load.fn();
  assert.equal(calls.fetched.length, 0, 'and then for an idle period');
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  await new Promise(setImmediate);
  assert.equal(calls.fetched[0], '/main.dart.js', 'the files are fetched');
  assert.equal(calls.loads, 0, 'and the page stays as it is');
});

test('a slow connection or data saving downloads nothing', () => {
  for (const connection of [{ saveData: true }, { effectiveType: '3g' }]) {
    const calls = run({ entityPage: true, connection });
    calls.listeners.load.fn();
    assert.equal(calls.idle.length, 0);
    assert.equal(calls.loads, 0);
  }
});

test('someone already in the app gets the app back after load and idle, once', () => {
  const calls = run({ entityPage: true, autoStart: true });
  assert.equal(calls.loads, 0, 'the page is painted first');
  calls.listeners.load.fn();
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  assert.equal(calls.loads, 1);
  calls.timers.find((t) => t.ms === 6000).fn();
  assert.equal(calls.idle.length, 1, 'the ceiling asks for nothing more');
  assert.equal(calls.loads, 1, 'the engine is started exactly once');
});

test('for someone already in the app a picture that never loads holds the app back 6 s at most', () => {
  const calls = run({ entityPage: true, autoStart: true });
  const ceiling = calls.timers.find((t) => t.ms === 6000);
  assert.ok(ceiling, 'a 6 s ceiling exists');
  ceiling.fn();
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  assert.equal(calls.loads, 1);
  calls.listeners.load.fn();
  assert.equal(calls.loads, 1, 'the late load event starts nothing more');
});

test('a page that has already finished loading goes straight to the idle wait', () => {
  const calls = run({ entityPage: true, readyState: 'complete' });
  assert.equal(calls.idle.length, 1);
  assert.equal(calls.listeners.load, undefined);
});

// Ruling 60 and the 0.8.8.2 wish: the takeover script exposes registerStartNow, and the entity page's start is
// registered with it, so a visitor's wish starts the engine at once. The start stays idempotent.
function runWithTakeover({ entityPage, publicHost = false, withHook = true, withTakeover = true, autoStart = false, hostElement = null }) {
  const calls = { loads: 0, timers: [], idle: [], listeners: {}, startNow: null };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const takeover = {
    bootstrapStarted() {},
    hostElement: () => hostElement,
    engineReady() {},
    fail() {},
    ...(withHook ? { registerStartNow: (fn) => { calls.startNow = fn; } } : {}),
  };
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: () => { calls.loads += 1; return Promise.resolve(); } } },
    ...page({ entityPage, publicHost, autoStart }),
    navigator: { connection: { saveData: true } },
    fetch: () => Promise.resolve({ ok: true }),
    setTimeout: (fn, ms) => { calls.timers.push({ fn, ms }); return calls.timers.length; },
    requestIdleCallback: (fn) => { calls.idle.push({ fn }); },
    addEventListener: (name, fn) => { calls.listeners[name] = { fn }; },
    ...(withTakeover ? { kubusPublicTakeover: takeover } : {}),
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(source, sandbox);
  return calls;
}

test('a wish starts the engine at once: the entity page registers its start with the takeover', () => {
  const calls = runWithTakeover({ entityPage: true });
  assert.equal(typeof calls.startNow, 'function', 'the start is registered with registerStartNow');
  assert.equal(calls.loads, 0, 'nothing starts before the wish, as before');
  calls.startNow();
  assert.equal(calls.loads, 1, 'the wish starts the engine now, without the load and idle wait');
});

test('the wish start stays idempotent: a wish after the app came back by itself starts nothing more', () => {
  const calls = runWithTakeover({ entityPage: true, autoStart: true });
  calls.listeners.load.fn();
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  assert.equal(calls.loads, 1);
  calls.startNow();
  assert.equal(calls.loads, 1, 'the engine is started exactly once');
});

test('a takeover script without the hook (older script) leaves the page as it is', () => {
  const calls = runWithTakeover({ entityPage: true, withHook: false });
  calls.listeners.load.fn();
  assert.equal(calls.loads, 0);
});

test('the plain app shell (no takeover script) starts the engine as before, with no registration', () => {
  const app = runWithTakeover({ entityPage: false, withTakeover: false });
  assert.equal(app.loads, 1, 'an app route starts at once');
  const entity = runWithTakeover({ entityPage: true, withTakeover: false });
  assert.equal(entity.loads, 0);
  assert.equal(entity.startNow, null);
  assert.equal(entity.idle.length, 0, 'the load listener waits as before');
});

test('a takeover host without the bootstrap JSON still waits for an explicit app start', () => {
  const calls = runWithTakeover({ entityPage: false, publicHost: true, hostElement: {} });
  assert.equal(calls.loads, 0, 'a takeover host never starts the engine automatically');
  assert.equal(typeof calls.startNow, 'function', 'the takeover still receives the start hook');
  calls.startNow();
  assert.equal(calls.loads, 1, 'an explicit app start loads the engine');
});

test('a public host without its controller never auto-starts, including for a saved app session', () => {
  const calls = runWithTakeover({ entityPage: false, publicHost: true, withTakeover: false, autoStart: true });
  assert.equal(calls.loads, 0, 'the server page is left in place before load');
  calls.listeners.load?.fn();
  calls.idle[0]?.fn();
  for (const timer of calls.timers) timer.fn();
  assert.equal(calls.loads, 0, 'load and idle leave the page in place without the controller');
});

test('the bootstrap registers its start through the takeover object, guarded so a missing hook never throws', () => {
  assert.match(SOURCE, /takeover\?\.registerStartNow\?\.\(go\);/);
});

// A wish recorded before flutter_bootstrap.js registers: the takeover calls the start at once, on registration. The engine
// starts then, with no timer and no idle wait, and the cap, the load event and the idle wait never start it a second time.
test('a wish recorded before the engine registers starts it at once, and the later timers never start it again', () => {
  const calls = { loads: 0, timers: [], idle: [], listeners: {} };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: () => { calls.loads += 1; return Promise.resolve(); } } },
    ...page({ entityPage: true, autoStart: true }),
    setTimeout: (fn, ms) => { calls.timers.push({ fn, ms }); return calls.timers.length; },
    requestIdleCallback: (fn) => { calls.idle.push({ fn }); },
    addEventListener: (name, fn) => { calls.listeners[name] = { fn }; },
    kubusPublicTakeover: {
      bootstrapStarted() {},
      hostElement: () => null,
      engineReady() {},
      fail() {},
      // The owed start: the wish is already recorded, so the registration calls the start.
      registerStartNow: (fn) => { fn(); },
    },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(source, sandbox);
  assert.equal(calls.loads, 1, 'the owed wish starts the engine at the registration');

  calls.timers.find((t) => t.ms === 6000).fn();
  calls.listeners.load.fn();
  assert.equal(calls.idle.length, 0, 'nothing more is waited for');
  assert.equal(calls.loads, 1, 'the ceiling and the load event never start the engine a second time');
});
