import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';


const read = file => readFileSync(new URL('../../web/' + file, import.meta.url), 'utf8');
const html = read('index.html');
const script = id => {
  const match = html.match(new RegExp('<script id="' + id + '">([\\s\\S]*?)</script>'));
  assert.ok(match, id);
  return match[1];
};

function start(path, language, stored = null, wasm = true, options = {}) {
  const listeners = {};
  const elements = {};
  const timers = new Map();
  const idleCallbacks = [];
  const requests = [];
  const loaderCalls = [];
  const sessionWrites = [];
  const reloads = [];
  let takeoverFailures = 0;
  const location = new URL(path + (path.includes('?') ? '&' : '?') + 'from=map#original', 'https://example.test');
  location.reload = () => reloads.push(location.href);
  const document = {
    body: { style: {} },
    readyState: options.readyState || 'complete',
    hidden: options.hidden === true,
    documentElement: {
      setAttribute(key, value) { this[key] = value; },
      getAttribute(key) { return this[key]; },
      removeAttribute(key) { delete this[key]; },
    },
    querySelector: () => null, querySelectorAll: () => [],
    getElementById(id) {
      if (id === 'kubus-public-entity-bootstrap') return options.publicEntity ? {} : null;
      if (!html.includes('id="' + id + '"')) return null;
      return elements[id] ||= { remove() { this.removed = true; } };
    },
  };
  const navigator = {
    language,
    vendor: options.vendor || '',
    userAgent: options.userAgent || '',
    connection: options.connection,
  };
  const intl = options.chromiumCanvasKit ? {
    Segmenter: Intl.Segmenter,
    v8BreakIterator() {},
  } : Intl;
  const ctx = vm.createContext({
    location, document, navigator, URL, WebAssembly: wasm ? WebAssembly : undefined, Intl: intl,
    ...(options.chromiumCanvasKit ? { ImageDecoder: function ImageDecoder() {} } : {}),
    localStorage: { getItem: key => key === 'flutter.selected_language' ? stored : null },
    sessionStorage: { setItem: (key, value) => sessionWrites.push([key, value]) },
    setTimeout(fn, ms) { timers.set(ms, () => fn()); return ms; },
    clearTimeout(ms) { timers.delete(ms); },
    addEventListener(name, fn) { (listeners[name] ||= new Set()).add(fn); },
    removeEventListener(name, fn) { listeners[name]?.delete(fn); },
    requestIdleCallback(fn, idleOptions) { idleCallbacks.push({ fn, options: idleOptions }); return idleCallbacks.length; },
    fetch(url, init) {
      requests.push({ url: String(url), init });
      return options.fetch ? options.fetch(url, init) : Promise.resolve({ ok: true });
    },
    _flutter: { buildConfig: {}, loader: { load(loadOptions) { loaderCalls.push(loadOptions); ctx.options = loadOptions; } } },
  });
  document.addEventListener = ctx.addEventListener;
  document.removeEventListener = ctx.removeEventListener;
  ctx.window = ctx;
  if (!options.publicEntity) {
    document.getElementById('kubus-home-links');
    vm.runInContext(script('splash-screen-script'), ctx);
    vm.runInContext(script('kubus-start-watch'), ctx);
  }
  return {
    ctx, timers, reloads, elements, requests, loaderCalls, idleCallbacks, sessionWrites,
    get takeoverFailures() { return takeoverFailures; },
    retry: elements['kubus-start-retry'], message: elements['kubus-start-message'],
    emit(type, detail) { for (const fn of listeners[type] || []) fn(detail); },
    runIdle() { idleCallbacks.shift()?.fn(); },
    runTimer(ms) {
      const callback = timers.get(ms);
      if (callback) { timers.delete(ms); callback(); }
    },
    bootstrap(loader = '') {
      if (options.publicEntity) {
        ctx.kubusPublicTakeover = {
          shouldAutoStart: options.autoStart === true,
          hostElement() { return {}; },
          engineReady() {},
          bootstrapStarted() {},
          registerStartNow(fn) { ctx.startNow = fn; },
          fail() { takeoverFailures += 1; },
        };
      }
      vm.runInContext(read('flutter_bootstrap.js').replace('{{flutter_js}}', loader).replace('{{flutter_build_config}}', '')
        .replace('{{flutter_service_worker_version}}', '"fake"'), ctx);
    },
  };
}

test('splash and recovery use ES2015 syntax even when the external bundle cannot parse', () => {
  for (const id of ['splash-screen-script', 'kubus-start-watch']) {
    assert.doesNotMatch(script(id), /\?\.|\?\?|\|\|=|&&=|\b(?:async|await)\b/);
  }
  const s = start('/map', 'en', null, false);
  assert.equal(s.elements['kubus-home-links'].removed, undefined);
  assert.equal(s.ctx.document.documentElement['data-kubus-app-route'], undefined);
  assert.match(s.message.textContent, /browser/);
  assert.equal(s.timers.size, 0);
});

test('startup uses the document language including query and saved choices', () => {
  for (const [path, browser, saved, sl] of [['/?lang=sl', 'en', 'en', true], ['/', 'sl', 'en', false],
    ['/', 'en', '"sl"', true], ['/en?locale=sl', 'sl', 'sl', false]]) {
    const s = start(path, browser, saved);
    s.timers.get(8000)();
    assert.equal(s.message.textContent, sl ? 'Še nalagam…' : 'Still loading…');
    s.ctx.kubusStart.fail();
    assert.equal(s.message.textContent, sl ? 'Tega ni bilo mogoče naložiti.' : 'This did not load.');
    assert.equal(s.retry.textContent, sl ? 'Poskusi znova' : 'Try again');
  }
});

test('90 seconds offers retry without declaring failure or losing links before a late frame', () => {
  assert.ok(html.indexOf('id="kubus-start-watch"') < html.indexOf('src="flutter_bootstrap.js"'));
  for (const [path, lang, sl] of [['/', 'en', false], ['/sl', 'en', true], ['/en', 'sl', false], ['/map', 'fr', false]]) {
    const s = start(path, lang);
    s.timers.get(8000)();
    assert.equal(s.message.textContent, sl ? 'Še nalagam…' : 'Still loading…');
    assert.ok(s.retry.hidden);
    s.timers.get(90000)();
    assert.equal(s.message.textContent, sl ? 'Še nalagam…' : 'Still loading…');
    assert.equal(s.elements['kubus-home-links'].removed, undefined);
    assert.equal(s.retry.textContent, sl ? 'Poskusi znova' : 'Try again');
    assert.equal(s.retry.hidden, false);
    assert.deepEqual(s.reloads, []);
    s.retry.onclick();
    s.retry.onclick();
    assert.deepEqual(s.reloads, ['https://example.test' + path + '?from=map#original']);
    s.emit('flutter-first-frame');
    assert.ok(s.elements['kubus-start'].removed);
  }
});

test('blocked or corrupt bootstrap and main scripts fail promptly, unrelated errors do not', () => {
  for (const file of ['flutter_bootstrap.js', 'main.dart.js']) {
    const url = 'https://example.test/' + file + '?v=3';
    for (const error of [{ target: { tagName: 'SCRIPT', src: url } }, { filename: url }]) {
      const s = start('/', 'en');
      s.emit('error', { filename: 'https://example.test/unrelated.js' });
      assert.notEqual(s.retry.hidden, false);
      s.emit('error', error);
      assert.equal(s.retry.hidden, false);
      assert.equal(s.timers.size, 0);
    }
  }
});

test('only a failed local CanvasKit download reports a stackless fetch failure on app routes', async () => {
  for (const variant of ['canvaskit.wasm', 'chromium/canvaskit.wasm?v=3']) {
    const s = start('/map', 'en');
    const reason = { message: 'Load failed', stack: '' };
    const fetch = s.ctx.fetch = () => Promise.reject(reason);
    s.bootstrap('globalThis.loaderFetch = url => fetch(url);');
    s.timers.get(90000)();
    for (const url of ['/api/items', 'https://other.test/canvaskit/canvaskit.wasm']) {
      await assert.rejects(s.ctx.loaderFetch(url), error => error === reason);
      s.emit('unhandledrejection', { reason });
      assert.equal(s.message.textContent, 'Still loading…');
    }
    await assert.rejects(s.ctx.loaderFetch(new URL('/canvaskit/' + variant, s.ctx.location)), error => error === reason);
    assert.equal(s.message.textContent, 'This did not load.');
    assert.equal(s.retry.hidden, false);
    assert.equal(s.ctx.fetch, fetch);
  }
});

const streamingLoader = 'globalThis.loaderCompile = url => WebAssembly.compileStreaming(fetch(url));';
const wasmHeaders = { headers: { 'Content-Type': 'application/wasm' } };

for (const [browser, message, variant] of [
  ['Safari', 'Load failed', 'canvaskit.wasm'],
  ['Firefox', 'NetworkError when attempting to fetch resource.', 'canvaskit.wasm'],
  ['Chrome', 'Failed to fetch', 'chromium/canvaskit.wasm?v=3'],
]) {
  test(browser + ' reports a CanvasKit body failure after HTTP 200 only for the loader', async () => {
    const s = start('/map', 'en');
    const reason = Object.assign(new TypeError(message), { stack: '' });
    const url = '/canvaskit/' + variant;
    let body;
    s.ctx.fetch = () => Promise.resolve(new Response(new ReadableStream({
      start(controller) { body = controller; },
    }), wasmHeaders));
    s.bootstrap(streamingLoader);
    s.timers.get(90000)();
    for (const compile of [
      () => s.ctx.loaderCompile('/other.wasm'),
      () => s.ctx.loaderCompile('https://other.test' + url),
      () => s.ctx.WebAssembly.compileStreaming(s.ctx.fetch(url)),
    ]) {
      const unrelated = compile();
      body.error(reason);
      await assert.rejects(unrelated, error => error === reason);
      s.emit('unhandledrejection', { reason });
      assert.equal(s.message.textContent, 'Still loading…');
    }
    const pending = s.ctx.loaderCompile(url);
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(s.message.textContent, 'Still loading…');
    body.error(reason);
    await assert.rejects(pending, error => error === reason);
    assert.equal(s.message.textContent, 'This did not load.');
    assert.equal(s.retry.hidden, false);
  });
}

test('a successful CanvasKit compile leaves global APIs and the first frame intact', async () => {
  const s = start('/map', 'en');
  const compile = WebAssembly.compileStreaming;
  const fetch = s.ctx.fetch = () => Promise.resolve(new Response(
    Uint8Array.of(0, 97, 115, 109, 1, 0, 0, 0), wasmHeaders));
  s.bootstrap(streamingLoader);
  const module = await s.ctx.loaderCompile('/canvaskit/canvaskit.wasm');
  assert.ok(module instanceof WebAssembly.Module);
  assert.equal(s.ctx.WebAssembly.compileStreaming, compile);
  assert.equal(s.ctx.fetch, fetch);
  assert.equal(s.retry.hidden, true);
  await s.ctx.options.onEntrypointLoaded({ async initializeEngine() {
    return { runApp() { s.emit('flutter-first-frame'); } };
  } });
  assert.ok(s.elements['kubus-start'].removed);
  assert.equal(s.timers.size, 0);
});

test('loader catch and detached WASM failures reach the app, a painted app never regresses', async () => {
  for (const mode of ['wasm', 'init', 'run', 'late']) {
    const s = start('/support', 'en');
    s.bootstrap();
    if (mode === 'late') s.emit('flutter-first-frame');
    s.emit('unhandledrejection', { reason: new Error('unrelated') });
    assert.notEqual(s.retry.hidden, false);
    if (mode === 'wasm' || mode === 'late') {
      s.emit('unhandledrejection', { reason: new Error('WebAssembly compilation error') });
    } else {
      await s.ctx.options.onEntrypointLoaded({ async initializeEngine() {
        if (mode === 'init') throw Error();
        return { runApp() { throw Error(); } };
      } });
    }
    assert.equal(s.retry.hidden, mode === 'late');
    assert.equal(s.timers.size, 0);
  }
});

test('forced cleanup awaits all targeted operations even if one rejects, then navigates once', async () => {
  const calls = [];
  const pending = [];
  const operation = name => () => { calls.push(name); return new Promise(resolve => pending.push(resolve)); };
  const location = new URL('https://example.test/sl?clear_sw=1&x=3#z');
  location.replace = url => calls.push(String(url));
  const worker = name => ({ active: { scriptURL: location.origin + '/' + name }, unregister: operation(name) });
  const sandbox = { URL, location, navigator: { serviceWorker: {
    getRegistrations: async () => [worker('other.js'), worker('flutter_service_worker.js')],
  } }, caches: {
    keys: async () => ['flutter-app-cache', 'other', 'flutter-temp-cache'],
    delete: key => key === 'flutter-temp-cache' ? Promise.reject(Error()) : operation(key)(),
  } };
  sandbox.window = sandbox;
  vm.runInNewContext(script('kubus-worker-cleanup'), sandbox);
  const flush = () => new Promise(resolve => setImmediate(resolve));
  await flush();
  assert.deepEqual(calls.sort(), ['flutter-app-cache', 'flutter_service_worker.js']);
  pending.shift()();
  await flush();
  assert.equal(calls.length, 2);
  pending.shift()();
  await flush();
  assert.deepEqual(calls.slice(2), ['https://example.test/sl?x=3#z']);
});

for (const file of ['.htaccess', 'family/.htaccess']) {
  test(file + ' revalidates documents, code, manifests and fonts and caches pictures for one day', () => {
    const rules = [...read(file).matchAll(/<FilesMatch "([^"]+)">\s*Header set Cache-Control "([^"]+)"/g)];
    const policy = name => rules.filter(([, pattern]) => new RegExp(pattern).test(name)).map(rule => rule[2]);
    for (const name of ['index.html', 'index.en.html', 'index.sl.html', 'kubus-web-revision.txt',
      'flutter_bootstrap.js', 'main.dart.js', 'flutter_service_worker.js', 'canvaskit.mjs', 'canvaskit.wasm',
      'AssetManifest.bin', 'FontManifest.json', 'shader.frag', 'a.css', 'icon.otf', 'sofia.woff2', 'a.woff', 'family.ttf']) {
      assert.deepEqual(policy(name), ['no-cache, max-age=0, must-revalidate'], name);
    }
    for (const ext of ['png', 'jpg', 'jpeg', 'webp', 'svg', 'gif', 'ico']) {
      assert.deepEqual(policy('light-1x.' + ext), ['public, max-age=86400'], ext);
    }
  });
}

test('warm WebKit opens two more times and the shell stays visible until a genuine usable frame', async () => {
  const title = readFileSync(new URL('../qa/document_title_browser_qa.mjs', import.meta.url), 'utf8');
  assert.match(title, /browserName === 'webkit'[\s\S]*reload < 2[\s\S]*page\.reload[\s\S]*waitForUsableFrame\(page\)/);
  const { waitForUsableFrame } = await import('../qa/lib/first_frame.mjs');
  let splash = true;
  const view = { getBoundingClientRect: () => ({ width: 390, height: 844 }), contains: el => el === view };
  const ctx = {
    window: {}, innerWidth: 390, innerHeight: 844,
    getComputedStyle: el => ({ visibility: 'visible', opacity: el.opacity ?? '1' }),
    document: {
      documentElement: { hasAttribute: () => true },
      querySelector: selector => selector === 'flutter-view' ? view : splash,
      elementFromPoint: () => view,
    },
  };
  let canvas = false;
  await waitForUsableFrame({
    evaluate: async () => true,
    waitForFunction(fn) {
      const evaluate = () => vm.runInNewContext('(' + fn + ')()', ctx);
      assert.equal(evaluate(), false);
      ctx.window.__qaFirstFrame = true;
      assert.equal(evaluate(), false);
      splash = false;
      assert.equal(evaluate(), true);
      view.opacity = '0';
      assert.equal(evaluate(), false);
      view.opacity = '1';
      ctx.document.elementFromPoint = () => null;
      assert.equal(evaluate(), false);
    },
    locator(selector) {
      assert.match(selector, /canvas/);
      return { first: () => ({ evaluate: async () => true, screenshot: async () => Buffer.alloc(0), waitFor: ({ state }) => { canvas = state === 'visible'; } }) };
    },
  });
  assert.equal(canvas, true);
});

test('only an unfinished BFCache restore restarts both deadlines before a late frame', () => {
  const s = start('/', 'en');
  const expired = new Map(s.timers);
  s.emit('pageshow', { persisted: false });
  assert.deepEqual(s.timers, expired);
  expired.get(8000)();
  s.emit('pagehide', { persisted: true });
  assert.equal(s.timers.size, 0);
  s.emit('pageshow', { persisted: true });
  for (const ms of [8000, 90000]) {
    assert.equal(typeof s.timers.get(ms), 'function');
    assert.notEqual(s.timers.get(ms), expired.get(ms));
  }
  assert.equal(s.elements['kubus-start'].hidden, true);
  s.timers.get(8000)();
  assert.equal(s.retry.hidden, true);
  s.emit('flutter-first-frame');
  s.emit('pageshow', { persisted: true });
  assert.equal(s.timers.size, 0);
  assert.ok(s.elements['kubus-start'].removed);
});

test('a real failure during or after a restore remains actionable', () => {
  for (const during of [true, false]) {
    const s = start('/', 'en');
    s.emit('pagehide', { persisted: true });
    if (during) s.emit('error', { filename: 'https://example.test/main.dart.js' });
    s.emit('pageshow', { persisted: true });
    if (!during) {
      s.timers.get(90000)();
      s.emit('error', { filename: 'https://example.test/main.dart.js' });
    }
    assert.equal(s.message.textContent, 'This did not load.');
    assert.equal(s.elements['kubus-home-links'].removed, undefined);
    assert.equal(s.retry.hidden, false);
    assert.equal(s.elements['kubus-start'].hidden, false);
    assert.equal(s.timers.size, 0);
  }
});

test('a late successful frame cancels both timers without needing any failure signal', () => {
  const s = start('/sl', 'en');
  s.timers.get(8000)();
  s.emit('flutter-first-frame');
  s.emit('error', { filename: 'https://example.test/main.dart.js' });
  assert.equal(s.timers.size, 0);
  assert.equal(s.retry.hidden, true);
  assert.ok(s.elements['kubus-start'].removed);
});

test('a stalled external resource cannot hold up the shell or its watchdog', () => {
  const before = html.split('<script id="kubus-start-watch">')[0];
  assert.doesNotMatch(before, /<link[^>]+rel="stylesheet"|<script(?![^>]*(?:defer|async|type="module"))[^>]+src=/i);
  assert.match(before, /--kubus-boot-ground/);
  assert.ok(before.includes('normalizeLanguage'));
  assert.match(read('.htaccess'), /script-src [^;]*'unsafe-inline'.*style-src [^;]*'unsafe-inline'/);
});

test('hidden without pagehide suspends deadlines and only unfinished starts resume', () => {
  for (const state of ['loading', 'drawn', 'failed']) {
    const s = start('/', 'en');
    const old = s.timers.get(90000);
    s.ctx.document.hidden = true;
    s.emit('visibilitychange');
    assert.equal(s.timers.size, 0);
    if (state === 'drawn') s.emit('flutter-first-frame');
    if (state === 'failed') s.ctx.kubusStart.fail();
    s.ctx.document.hidden = false;
    s.emit('visibilitychange');
    assert.equal(s.timers.size, state === 'loading' ? 2 : 0);
    assert.notEqual(s.timers.get(90000), old);
    assert.equal(s.retry.hidden, state !== 'failed');
  }
});

test('the WebKit reload profile has no HTTP routing and requires real cache reuse', () => {
  const title = readFileSync(new URL('../qa/document_title_browser_qa.mjs', import.meta.url), 'utf8');
  assert.match(title, /if \(!warmReload .*installStableNetworkStubs/);
  assert.match(title, /await assertCacheReuse\(hits\)/);
  assert.doesNotMatch(title, /(?:page|ctx)\.route\(/);
});

test('a no-op Settings click cannot certify localized history', () => {
  const title = readFileSync(new URL('../qa/document_title_browser_qa.mjs', import.meta.url), 'utf8');
  assert.match(title, /await waitForSettings\(page\)/);
  assert.doesNotMatch(title, /replaces the history entry.*?, true,/);
  const check = title.slice(title.indexOf('const settingsVisible'), title.indexOf('const waitForSettings'));
  const node = { getAttribute: () => node.textContent, getBoundingClientRect: () =>
    ({ left: 10, top: 10, bottom: 40, right: 100, width: 90, height: 30 }) };
  const ctx = { document: { querySelectorAll: () => [node] }, innerHeight: 900, innerWidth: 1280,
    getComputedStyle: () => ({ visibility: 'visible' }) };
  for (const [label, expected] of [['Nastavitve', false], ['Settings', false], ['Jezik in videz', true],
    ['Poišči nastavitev', true], ['Language and appearance', true]]) {
    node.textContent = label;
    assert.equal(vm.runInNewContext(check + 'settingsVisible()', { ...ctx }), expected);
  }
});

test('the served HTML must execute the Flutter bootstrap', async () => {
  const { hasFlutterBootstrap } = await import('../qa/lib/flutter_shell.mjs');
  const tag = '<script src="flutter_bootstrap.js" async></script>';
  assert.ok(hasFlutterBootstrap(html));
  for (const inert of ['', '<!--' + tag + '-->', '<template>' + tag + '</template>',
    tag.replace('async', 'type="text/plain"'), tag.replace('async', 'nomodule'), tag.replace('src=', 'data-src=')]) {
    assert.equal(hasFlutterBootstrap(html.replace(tag, inert)), false, inert);
  }
});

test('every short record address reaches the public gateway in Apache, in PHP and in browser QA', () => {
  const pattern = (file, source) => new RegExp(readFileSync(new URL(file, import.meta.url), 'utf8').match(source)[1]);
  const apache = pattern('../../web/.htaccess', /RewriteRule (\^\(\?:a\|u\|\S+) seo-proxy\.php/);
  const gateway = pattern('../../web/seo-proxy.php', /'#(\^\/\(\?:a\|u\|\S+)#'/);
  const proxy = pattern('../qa/dev_spa_proxy.mjs', /compactDocumentPath = \/(\S+)\/;/);
  for (const letter of ['a', 'u', 'e', 'x', 'p', 'c', 'n', 'm', 'i']) {
    assert.match(`${letter}/record-1`, apache);
    assert.match(`${letter}/record-1/`, apache);
    assert.match(`/${letter}/record-1`, gateway);
    assert.match(`/${letter}/record-1/`, gateway);
    assert.match(`/${letter}/record-1`, proxy);
    assert.match(`/${letter}/record-1/`, proxy);
    assert.doesNotMatch(`${letter}/record-1//`, apache);
    assert.doesNotMatch(`/${letter}/record-1//`, gateway);
    assert.doesNotMatch(`/${letter}/record-1//`, proxy);
  }
  assert.doesNotMatch('i/record-1/more', apache);
  assert.doesNotMatch('/i/record-1/more', gateway);
});

test('public-document QA accepts one trailing slash and maps non-HTML institution 404s to the public 404', async (t) => {
  const prior = process.env.QA_WEB_ROOT;
  t.after(() => {
    if (prior === undefined) delete process.env.QA_WEB_ROOT;
    else process.env.QA_WEB_ROOT = prior;
  });
  process.env.QA_WEB_ROOT = 'web';
  const { handleProxyResponse, isPublicDocumentPath } = await import('../qa/dev_spa_proxy.mjs');
  for (const pathname of ['/i/place-1', '/i/place-1/']) assert.equal(isPublicDocumentPath(pathname), true, pathname);
  assert.equal(isPublicDocumentPath('/i/place-1//'), false, 'a second trailing slash is not a public document route');

  const webRoot = fileURLToPath(new URL('../../web/', import.meta.url));
  const serve = async (method, url, statusCode, headers, body) => {
    const result = { status: 0, headers: {}, body: '' };
    const clientRes = {
      writeHead(status, responseHeaders) { result.status = status; result.headers = responseHeaders; },
      end(value = '') { result.body = Buffer.isBuffer(value) ? value.toString('utf8') : String(value); },
    };
    const proxyRes = {
      statusCode,
      headers,
      resume() {},
      pipe(res) { res.end(body); },
    };
    await handleProxyResponse({ method, url }, clientRes, proxyRes, webRoot, true);
    return result;
  };
  const notFound = readFileSync(new URL('../../web/404.html', import.meta.url), 'utf8');
  for (const pathname of ['/i/unknown-place', '/i/unknown-place/']) {
    const get = await serve('GET', pathname, 404, { 'content-type': 'application/json; charset=utf-8' }, '{"error":"Not found"}');
    assert.equal(get.status, 404, pathname);
    assert.equal(get.headers['content-type'], 'text/html; charset=utf-8');
    assert.equal(get.headers['cache-control'], 'no-store, max-age=0');
    assert.equal(get.headers['x-robots-tag'], 'noindex, follow');
    assert.equal(get.body, notFound);
    const head = await serve('HEAD', pathname, 404, { 'content-type': 'application/json; charset=utf-8' }, '{"error":"Not found"}');
    assert.equal(head.status, 404, `HEAD ${pathname}`);
    assert.equal(head.body, '');
  }
  const htmlError = await serve('GET', '/i/unknown-place/', 404, { 'content-type': 'text/html; charset=utf-8' }, '<h1>renderer error</h1>');
  assert.equal(htmlError.body, '<h1>renderer error</h1>', 'renderer HTML errors pass through');
  const redirect = await serve('GET', '/i/place-1/', 308, { location: '/en/institutions/place-1' }, '');
  assert.equal(redirect.status, 308, 'renderer redirects pass through');
  assert.equal(redirect.headers.location, '/en/institutions/place-1');
});

test('deferred wallet failures select localized reload copy without exposing loader errors', () => {
  const lib = file => readFileSync(new URL('../../lib/' + file, import.meta.url), 'utf8');
  const service = lib('services/external_wallet_signer_service.dart');
  assert.match(service, /loadLibrary\(\)[^}]*\} catch \(error\) \{\s*_connectorLibraryLoad = null;\s*if \(.*walletReloadRequired[\s\S]*throw const WalletReloadRequired\(\);\s*\}\s*rethrow;/);
  assert.match(readFileSync(new URL('../../.github/workflows/web-artifact.yml', import.meta.url), 'utf8'),
    /--dart-define=KUBUS_WEB_REVISION=.+inputs.source_sha/);
  assert.match(lib('screens/web3/wallet/connectwallet_screen.dart'), /e is WalletReloadRequired\s*\? l10n.walletReloadRequired\s*: l10n.connectWalletWalletConnectFailedToast/);
  for (const [lang, text] of [['en', 'A newer version is ready. Reload to continue.'],
    ['sl', 'Na voljo je novejša različica. Za nadaljevanje osveži stran.']]) {
    assert.equal(JSON.parse(lib('l10n/app_' + lang + '.arb')).walletReloadRequired, text);
    assert.ok(lib('l10n/app_localizations_' + lang + '.dart').includes(text));
  }
});

test('onboarding maps the same wallet reload signal and leaves ordinary errors retryable', () => {
  const onboarding = readFileSync(new URL('../../lib/widgets/onboarding/onboarding_wallet_connect_step.dart', import.meta.url), 'utf8');
  assert.match(onboarding, /error is WalletReloadRequired\s*\? l10n.walletReloadRequired\s*: l10n.walletSetupGenericLinkError/);
});

test('only a matching bootstrap validator earns cache reuse evidence', async () => {
  const prior = process.env.QA_WEB_ROOT;
  process.env.QA_WEB_ROOT = 'web';
  try {
    const { serveStatic } = await import('../qa/dev_spa_proxy.mjs');
    async function get(url, validator) {
      const result = {};
      await serveStatic({ url, headers: { 'if-none-match': validator } }, {
        writeHead(status, headers) { Object.assign(result, { status, headers }); },
        end(bytes) { result.bytes = bytes; },
      });
      return result;
    }
    const bootstrap = '/flutter_bootstrap.js';
    const hits = async () => Number((await get('/__qa/bootstrap-revalidations')).bytes);
    const cold = await get(bootstrap);
    assert.equal(cold.status, 200);
    assert.ok(cold.bytes.length);
    assert.ok(cold.headers.etag);
    assert.equal((await get(bootstrap, '"stale"')).status, 200);
    assert.equal(await hits(), 0);
    for (const count of [1, 2]) {
      const warm = await get(bootstrap, cold.headers.etag);
      assert.equal(warm.status, 304);
      assert.equal(warm.bytes, undefined);
      assert.equal(await hits(), count);
    }
  } finally {
    if (prior === undefined) delete process.env.QA_WEB_ROOT;
    else process.env.QA_WEB_ROOT = prior;
  }
});

test('a small loading mark can give way to content within the original frame deadline', async t => {
  const { waitForUsableFrame } = await import('../qa/lib/first_frame.mjs');
  t.mock.timers.enable({ apis: ['Date'], now: 1000 });
  let samples = 0;
  const page = {
    waitForFunction() { t.mock.timers.tick(89000); },
    locator: () => ({ first: () => ({
      waitFor() {}, evaluate: async () => true,
      screenshot: async () => Buffer.alloc(1),
    }) }),
    evaluate: async () => ++samples === 2,
    waitForTimeout(ms) { t.mock.timers.tick(ms); },
  };
  await waitForUsableFrame(page);
  assert.equal(samples, 2);
  await assert.rejects(waitForUsableFrame(page), /no visible content/);
  assert.ok(Date.now() <= 181000);
});

test('shadow host opacity and a blank screenshot invalidate a hit-testable canvas', async () => {
  const { expectPaintedSurface } = await import('../qa/lib/first_frame.mjs');
  const host = { opacity: '1', getRootNode: () => ({}) };
  const canvas = { opacity: '1', getRootNode: () => ({ host }) };
  const surface = {
    evaluate: fn => vm.runInNewContext('(' + fn + ')(canvas)', {
      canvas, getComputedStyle: node => ({ visibility: 'visible', opacity: node.opacity }),
    }),
    screenshot: async () => Buffer.alloc(1),
  };
  const pixels = new Uint8ClampedArray(128 * 128 * 4);
  const page = {
    evaluate: fn => vm.runInNewContext('(' + fn + ')("")', {
      Image: class { async decode() {} },
      document: { createElement: () => ({
        getContext: () => ({ drawImage() {}, getImageData: () => ({ data: pixels }) }),
      }) },
    }),
  };
  await assert.rejects(expectPaintedSurface(page, surface), /no visible content/);
  for (const count of [1, 163]) {
    pixels.fill(255, count * 4);
    await assert.rejects(expectPaintedSurface(page, surface), /no visible content/);
    pixels.fill(0);
  }
  pixels.fill(255, 164 * 4);
  await expectPaintedSurface(page, surface);
  host.opacity = '0';
  await assert.rejects(expectPaintedSurface(page, surface), /transparent/);
});

const flushMicrotasks = () => new Promise(resolve => setImmediate(resolve));

test('a server entity page does not execute the app at rest and prefetches the exact Flutter requests in order', async () => {
  const s = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, chromiumCanvasKit: true, vendor: 'Google Inc.' });
  s.bootstrap();
  assert.equal(s.loaderCalls.length, 0, 'loading flutter_bootstrap.js does not start the engine');
  assert.equal(typeof s.ctx.startNow, 'function', 'the existing wish hook is the start entry point');

  s.emit('load');
  assert.equal(s.idleCallbacks.length, 1, 'prefetch uses the existing idle rule');
  assert.equal(s.loaderCalls.length, 0);
  s.runIdle();
  assert.equal(s.requests.length, 0, 'the low-priority timer follows idle');
  s.runTimer(150);
  for (let turn = 0; turn < 10 && s.requests.length < 5; turn += 1) await flushMicrotasks();

  assert.deepEqual(s.requests.map(({ url }) => new URL(url, s.ctx.location).pathname), [
    '/main.dart.js',
    '/canvaskit/chromium/canvaskit.js',
    '/canvaskit/chromium/canvaskit.wasm',
    '/assets/FontManifest.json',
    '/assets/AssetManifest.bin.json',
  ]);
  for (const request of s.requests) {
    assert.equal(request.init.credentials, 'same-origin');
    assert.equal(request.init.priority, 'low');
  }
  assert.equal(s.loaderCalls.length, 0, 'downloads do not execute or initialize Flutter');
  assert.equal(s.ctx.document.querySelector('script[src*="main.dart.js"]'), null);
  assert.equal(s.timers.has(8000), false, 'the slow timer does not run before a tap');
  assert.equal(s.timers.has(150000), false, 'no limit runs before a tap');
});

test('the CanvasKit prefetch mirrors Flutter browser capability detection and defaults to the full build', async () => {
  for (const options of [
    { vendor: 'Google Inc.', chromiumCanvasKit: true },
    { vendor: 'Apple Computer, Inc.', chromiumCanvasKit: false },
    { vendor: '', chromiumCanvasKit: false },
  ]) {
    const s = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, ...options });
    s.bootstrap();
    s.emit('load');
    s.runIdle();
    s.runTimer(150);
    for (let turn = 0; turn < 10 && s.requests.length < 5; turn += 1) await flushMicrotasks();
    const wasm = s.requests.find(({ url }) => url.includes('canvaskit.wasm'));
    assert.ok(wasm);
    assert.equal(new URL(wasm.url, s.ctx.location).pathname.includes('/chromium/'), options.chromiumCanvasKit);
  }
});

test('prefetch refuses save-data and slow connections without showing or starting anything', async () => {
  for (const connection of [
    { saveData: true, effectiveType: '4g' },
    { saveData: false, effectiveType: 'slow-2g' },
    { saveData: false, effectiveType: '2g' },
    { saveData: false, effectiveType: '3g' },
  ]) {
    const s = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, connection });
    s.bootstrap();
    s.emit('load');
    s.runIdle();
    s.runTimer(150);
    await flushMicrotasks();
    assert.equal(s.requests.length, 0, JSON.stringify(connection));
    assert.equal(s.loaderCalls.length, 0, JSON.stringify(connection));
  }
});

test('a hidden server page waits for visibility before it schedules any prefetch', async () => {
  const s = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, hidden: true });
  s.bootstrap();
  s.emit('load');
  assert.equal(s.idleCallbacks.length, 0);
  assert.equal(s.requests.length, 0);
  s.ctx.document.hidden = false;
  s.emit('visibilitychange');
  await flushMicrotasks();
  assert.equal(s.idleCallbacks.length, 1);
  s.runIdle();
  s.runTimer(150);
  await flushMicrotasks();
  assert.equal(s.requests.length, 5);
  assert.equal(s.loaderCalls.length, 0);
});

test('a tap stops remaining quiet prefetches and starts the app only through the registered wish hook', async () => {
  let releaseFirst;
  const s = start('/en/artworks/art-1', 'en', null, true, {
    publicEntity: true,
    fetch: () => new Promise(resolve => { releaseFirst = () => resolve({ ok: true }); }),
  });
  s.bootstrap();
  s.emit('load');
  s.runIdle();
  s.runTimer(150);
  await flushMicrotasks();
  assert.equal(s.requests.length, 1, 'the first request has not completed');
  assert.equal(s.loaderCalls.length, 0);
  s.ctx.startNow();
  assert.equal(s.loaderCalls.length, 1, 'the tap starts through the existing hook');
  assert.equal(s.timers.has(150000), false, 'the limit after a tap belongs to the takeover controller alone');
  releaseFirst();
  for (let turn = 0; turn < 4; turn += 1) await flushMicrotasks();
  assert.equal(s.requests.length, 1, 'no second prefetch begins after the tap');
});

test('a prefetch error is silent, stops the list, and never takes the tap away', async () => {
  const s = start('/en/artworks/art-1', 'en', null, true, {
    publicEntity: true,
    fetch: () => Promise.reject(new Error('offline')),
  });
  s.bootstrap();
  s.emit('load');
  s.runIdle();
  s.runTimer(150);
  for (let turn = 0; turn < 4; turn += 1) await flushMicrotasks();
  assert.equal(s.requests.length, 1);
  assert.equal(s.takeoverFailures, 0);
  s.ctx.startNow();
  assert.equal(s.loaderCalls.length, 1, 'the page link carries this very address: without the start a tap would only reload it');
});

test('someone already in the app gets it back once, even when the page never finishes loading', () => {
  for (const loadArrives of [false, true]) {
    const s = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, readyState: 'loading', autoStart: true });
    s.bootstrap();
    assert.equal(s.loaderCalls.length, 0);
    if (loadArrives) s.emit('load');
    s.runTimer(6000);
    assert.equal(s.idleCallbacks.length, 1, 'one start is scheduled, whichever comes first');
    s.runIdle();
    s.runTimer(150);
    assert.equal(s.loaderCalls.length, 1);
  }
  const rest = start('/en/artworks/art-1', 'en', null, true, { publicEntity: true, readyState: 'loading' });
  rest.bootstrap();
  assert.equal(rest.timers.has(6000), false, 'a first visit keeps the server page');
});

test('ordinary app routes still start immediately without entity prefetch', () => {
  const s = start('/map', 'en');
  s.bootstrap();
  assert.equal(s.loaderCalls.length, 1);
  assert.equal(s.requests.length, 0);
});

test('the first painted app frame writes only a guarded session marker', () => {
  const s = start('/map', 'en');
  s.bootstrap();
  assert.deepEqual(s.sessionWrites, []);
  s.emit('flutter-first-frame');
  assert.equal(s.sessionWrites.length, 1);
  assert.equal(s.sessionWrites[0][1], '1');
  assert.match(s.sessionWrites[0][0], /kubus.*started/i);
});

test('a sessionStorage denial cannot turn the first app frame into a startup failure', () => {
  const s = start('/map', 'en');
  s.ctx.sessionStorage = { setItem() { throw new Error('denied'); } };
  s.bootstrap();
  assert.doesNotThrow(() => s.emit('flutter-first-frame'));
  assert.equal(s.takeoverFailures, 0);
});
