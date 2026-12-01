'use strict';

// The bootstrap template must let a public entity page paint its server-rendered document before the Flutter
// engine competes for the main thread, without delaying app routes and without changing what the takeover
// controller sees (the script itself still runs at once and still calls bootstrapStarted).
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'web', 'flutter_bootstrap.js'), 'utf8');

// Runs the template with the Flutter placeholders stubbed and returns what happened.
function run({ entityPage, readyState = 'loading' }) {
  const calls = { loads: 0, started: 0, timers: [], idle: [], listeners: {} };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: () => { calls.loads += 1; return Promise.resolve(); } } },
    document: { readyState, getElementById: (id) => (entityPage && id === 'kubus-public-entity-bootstrap' ? {} : null) },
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

test('a public entity page tells the controller at once but holds the engine until the document has loaded and is idle', () => {
  const calls = run({ entityPage: true });
  assert.equal(calls.started, 1, 'bootstrapStarted is still called immediately');
  assert.equal(calls.loads, 0, 'the engine has not started');
  assert.ok(calls.listeners.load, 'waits for the load event');
  calls.listeners.load.fn();
  assert.equal(calls.idle.length, 1, 'then for an idle period');
  assert.equal(calls.loads, 0);
  calls.idle[0].fn();
  const go = calls.timers.find((t) => t.ms === 150);
  assert.ok(go, 'then a short settle delay');
  go.fn();
  assert.equal(calls.loads, 1);
});

test('the engine start is capped so a slow load event cannot hold the app back', () => {
  const calls = run({ entityPage: true });
  const cap = calls.timers.find((t) => t.ms === 6000);
  assert.ok(cap, 'a 6 s cap exists');
  cap.fn();
  assert.equal(calls.loads, 1);
  calls.listeners.load.fn();
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  assert.equal(calls.loads, 1, 'the engine is started exactly once');
});

test('a page that has already finished loading goes straight to the idle wait', () => {
  const calls = run({ entityPage: true, readyState: 'complete' });
  assert.equal(calls.idle.length, 1);
  assert.equal(calls.listeners.load, undefined);
});

// Ruling 60 and the 0.8.8.2 wish: the takeover script exposes registerStartNow, and the entity page's start is
// registered with it, so a visitor's wish starts the engine at once. The start stays idempotent.
function runWithTakeover({ entityPage, withHook = true, withTakeover = true }) {
  const calls = { loads: 0, timers: [], idle: [], listeners: {}, startNow: null };
  const source = SOURCE
    .replace('{{flutter_js}}', '')
    .replace('{{flutter_build_config}}', '')
    .replace('{{flutter_service_worker_version}}', '"sw-1"');
  const takeover = {
    bootstrapStarted() {},
    hostElement: () => null,
    engineReady() {},
    fail() {},
    ...(withHook ? { registerStartNow: (fn) => { calls.startNow = fn; } } : {}),
  };
  const sandbox = {
    _flutter: { buildConfig: { engineRevision: 'rev' }, loader: { load: () => { calls.loads += 1; return Promise.resolve(); } } },
    document: { readyState: 'loading', getElementById: (id) => (entityPage && id === 'kubus-public-entity-bootstrap' ? {} : null) },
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

test('the wish start stays idempotent: a wish after the 6 s cap starts the engine once', () => {
  const calls = runWithTakeover({ entityPage: true });
  calls.timers.find((t) => t.ms === 6000).fn();
  assert.equal(calls.loads, 1);
  calls.startNow();
  assert.equal(calls.loads, 1, 'the engine is started exactly once');
});

test('a takeover script without the hook (older script) keeps the engine waiting for the settle, as before', () => {
  const calls = runWithTakeover({ entityPage: true, withHook: false });
  assert.equal(calls.loads, 0);
  calls.timers.find((t) => t.ms === 6000).fn();
  assert.equal(calls.loads, 1, 'the cap still starts the engine');
});

test('the plain app shell (no takeover script) starts the engine as before, with no registration', () => {
  const app = runWithTakeover({ entityPage: false, withTakeover: false });
  assert.equal(app.loads, 1, 'an app route starts at once');
  const entity = runWithTakeover({ entityPage: true, withTakeover: false });
  assert.equal(entity.loads, 0);
  assert.equal(entity.startNow, null);
  assert.equal(entity.idle.length, 0, 'the load listener waits as before');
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
    document: { readyState: 'loading', getElementById: (id) => (id === 'kubus-public-entity-bootstrap' ? {} : null) },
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
  calls.idle[0].fn();
  calls.timers.find((t) => t.ms === 150).fn();
  assert.equal(calls.loads, 1, 'the cap, the load event and the idle wait never start the engine a second time');
});
