'use strict';

// Runs web/seo-proxy.php under PHP's built-in server and checks the gateway's own answers: the method and path errors,
// the locale of those errors (gatewayLocale), the gone answer's Cache-Control pass-through, the not-found headers and the
// 503 for an origin that fails. The origin is scripted by the same router: the gateway's upstream request carries the
// gateway's own User-Agent, and the router answers those requests as the origin would.
//
// The test runs a COPY of the gateway in a temporary directory. The copy differs from web/seo-proxy.php in exactly two
// places, both asserted once: the origin address (a local address, so the request stays on the test's own server) and the
// protocol mask of the origin request (the local origin speaks plain HTTP). Nothing else is changed.
//
// Needs php-cli (CI installs it in the guardrails job; a local run needs PHP 8.x on PATH or KUBUS_PHP_BIN set).
const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const http = require('node:http');
const net = require('node:net');
const os = require('node:os');
const path = require('node:path');
const { after, before, test } = require('node:test');

const SEO_PROXY = path.join(__dirname, '..', 'web', 'seo-proxy.php');
const PHP = process.env.KUBUS_PHP_BIN || 'php';
const GATEWAY_UA = 'art.kubus-public-gateway/1.0';
const CLIENT_UA = 'kubus-gateway-test/1.0';

const ORIGIN_ROUTER = `<?php
// Written by test/seo_proxy_gateway.test.js. The gateway's own origin request (its User-Agent) gets a scripted origin
// answer; every other request runs the gateway copy next to this file.
if (($_SERVER['HTTP_USER_AGENT'] ?? '') !== '${GATEWAY_UA}') {
    require __DIR__ . '/seo-proxy.php';
    exit;
}
$path = (string) parse_url((string) $_SERVER['REQUEST_URI'], PHP_URL_PATH);
if (str_ends_with($path, '/gone')) {
    header('Cache-Control: public, max-age=3600');
    http_response_code(410);
    echo 'origin gone';
    exit;
}
if (str_ends_with($path, '/gone-uncached')) {
    http_response_code(410);
    echo 'origin gone';
    exit;
}
if (str_ends_with($path, '/missing')) {
    header('Cache-Control: public, max-age=60');
    http_response_code(404);
    echo 'origin missing';
    exit;
}
if (str_ends_with($path, '/truncated')) {
    // A declared length the body never reaches: the gateway's origin request fails, which is its 503 path.
    header('Content-Length: 500');
    echo 'short';
    exit;
}
if (str_ends_with($path, '/family-partial')) {
    header('Content-Type: text/html; charset=utf-8');
    echo '<!doctype html><html lang="en"><head><link rel="stylesheet" href="/family/kubus-squares.css"><script src="/family/kubus-squares-seed.js"></script></head><body><header>origin</header><p>partial family origin</p></body></html>';
    exit;
}
if (str_ends_with($path, '/takeover-off')) {
    header('Content-Type: text/html; charset=utf-8');
    header('X-Kubus-Takeover: off');
    echo '<!doctype html><html lang="en"><head><title>Origin</title></head><body><main id="public-document"><header>origin</header><p>origin shell</p></main></body></html>';
    exit;
}
if (in_array($path, ['/i/unknown-letter', '/i/unknown-letter/'], true)) {
    header('Content-Type: application/json; charset=utf-8');
    http_response_code(404);
    echo '{"success":false,"error":"Not found"}';
    exit;
}
if (in_array($path, ['/i/unknown-place', '/i/unknown-place/'], true)) {
    header('Content-Type: text/html; charset=utf-8');
    http_response_code(404);
    echo '<h1>origin not found</h1>';
    exit;
}
if (in_array($path, ['/i/place-1', '/i/place-1/'], true)) {
    header('Location: /en/institutions/place-1');
    http_response_code(308);
    exit;
}
header('Content-Type: text/html; charset=utf-8');
echo '<!doctype html><html lang="en"><head><title>Origin</title></head><body><header>origin</header><p>origin page</p></body></html>';
`;

const freePort = () => new Promise((resolve, reject) => {
  const probe = net.createServer();
  probe.unref();
  probe.on('error', reject);
  probe.listen(0, '127.0.0.1', () => {
    const { port } = probe.address();
    probe.close(() => resolve(port));
  });
});

const exactlyOnce = (text, needle, replacement) => {
  assert.equal(text.split(needle).length - 1, 1, `the gateway contains ${needle} exactly once`);
  return text.replace(needle, replacement);
};

// No keep-alive: a kept-alive socket would hold the test process open after the last test.
const request = (port, method, requestPath) => new Promise((resolve, reject) => {
  const req = http.request({
    host: '127.0.0.1',
    port,
    method,
    path: requestPath,
    agent: false,
    headers: { 'User-Agent': CLIENT_UA, 'Accept': 'text/html', 'Content-Length': '0', 'Connection': 'close' },
  }, (res) => {
    let body = '';
    res.setEncoding('utf8');
    res.on('data', (chunk) => { body += chunk; });
    res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, body }));
  });
  req.on('error', reject);
  req.setTimeout(30000, () => req.destroy(new Error(`timeout: ${method} ${requestPath}`)));
  req.end();
});

let sandbox = null;
let server = null;
let port = 0;
let serverLog = '';

before(async () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  port = await freePort();
  sandbox = fs.mkdtempSync(path.join(os.tmpdir(), 'kubus-gateway-'));
  let copy = exactlyOnce(gateway, "const KUBUS_SEO_UPSTREAM_ORIGIN = 'https://api.kubus.site';", `const KUBUS_SEO_UPSTREAM_ORIGIN = 'http://127.0.0.1:${port}';`);
  copy = exactlyOnce(copy, '$options[CURLOPT_PROTOCOLS] = CURLPROTO_HTTPS;', '$options[CURLOPT_PROTOCOLS] = CURLPROTO_HTTP | CURLPROTO_HTTPS;');
  fs.writeFileSync(path.join(sandbox, 'seo-proxy.php'), copy);
  fs.writeFileSync(path.join(sandbox, 'router.php'), ORIGIN_ROUTER);
  fs.copyFileSync(path.join(__dirname, '..', 'web', '404.html'), path.join(sandbox, '404.html'));

  server = childProcess.spawn(PHP, ['-S', `127.0.0.1:${port}`, 'router.php'], {
    cwd: sandbox,
    // Several workers, so the gateway's origin request can be served while the gateway's own request waits on it.
    env: { ...process.env, PHP_CLI_SERVER_WORKERS: '4' },
    stdio: ['ignore', 'pipe', 'pipe'],
    windowsHide: true,
    shell: process.platform === 'win32',
  });
  server.on('error', (error) => {
    throw new Error(`php-cli is required to run the gateway test (${error.code}); install php-cli or set KUBUS_PHP_BIN`);
  });
  server.stdout.on('data', (chunk) => { serverLog += chunk; });
  server.stderr.on('data', (chunk) => { serverLog += chunk; });

  const deadline = Date.now() + 20000;
  for (;;) {
    try {
      await request(port, 'GET', '/robots.txt');
      return;
    } catch (error) {
      if (Date.now() > deadline) throw new Error(`the PHP server did not start: ${error.message}\n${serverLog}`);
      await new Promise((resolve) => setTimeout(resolve, 150));
    }
  }
});

after(async () => {
  if (server && server.exitCode === null && server.signalCode === null) {
    const exited = new Promise((resolve) => server.once('exit', resolve));
    server.kill();
    await exited;
  }
  // Release the server's pipes, so a wrapper that outlived the server cannot keep the test process open.
  if (server) {
    server.stdout.destroy();
    server.stderr.destroy();
    server.unref();
  }
  if (sandbox) {
    try {
      // Windows keeps a directory busy until the server process has let go of it, hence the retries.
      fs.rmSync(sandbox, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
    } catch (error) {
      console.warn(`could not remove the gateway test directory ${sandbox}: ${error.message}`);
    }
  }
});

// The gateway's own error copy (contract 6.2 gateway.*): [title, message] per locale. The page shows them as <h1> and <p>.
const GATEWAY_COPY = {
  method: {
    en: ['Method not allowed', 'This public document supports only GET and HEAD requests.'],
    sl: ['Metoda ni dovoljena', 'Ta javni dokument podpira samo zahteve GET in HEAD.'],
  },
  unavailable: {
    en: ['Public pages temporarily unavailable', 'Please try again shortly.'],
    sl: ['Javne strani so začasno nedosegljive', 'Poskusi znova čez nekaj trenutkov.'],
  },
};
const hasCopy = (body, [title, message]) => body.includes(`<h1>${title}</h1>`) && body.includes(`<p>${message}</p>`);

test('a method other than GET or HEAD is refused with Allow, no store and noindex; the page is in the path locale', async () => {
  const english = await request(port, 'POST', '/en/map/x');
  assert.equal(english.status, 405);
  assert.equal(english.headers.allow, 'GET, HEAD');
  assert.equal(english.headers['cache-control'], 'no-store, max-age=0');
  assert.equal(english.headers['x-robots-tag'], 'noindex, follow');
  assert.match(english.body, /<html lang="en">/);
  assert.ok(hasCopy(english.body, GATEWAY_COPY.method.en), 'the English method copy');
  assert.equal(english.headers['content-security-policy'], "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'");
  const css = /<head>.*?<style>(.*?)<\/style>.*?<\/head>/s.exec(english.body)?.[1];
  assert.ok(css, 'the gateway error document includes its own stylesheet');
  assert.ok(Buffer.byteLength(css, 'utf8') <= 2048, 'the inline stylesheet fits the size budget');
  assert.doesNotMatch(english.body, /<script\b|<header\b/i);

  const slovene = await request(port, 'POST', '/sl/zemljevid/x');
  assert.equal(slovene.status, 405);
  assert.match(slovene.body, /<html lang="sl">/);
  assert.ok(hasCopy(slovene.body, GATEWAY_COPY.method.sl), 'the Slovene method copy');
  assert.ok(slovene.body.includes('Razišči umetnine'), 'the Slovene browse link');
  assert.doesNotMatch(slovene.body, /Method not allowed|Page not found|Something went wrong|Browse artworks|temporarily unavailable/, 'no English chrome on a Slovene error');
});

test('the locale of a gateway error comes from the path: /sl and /sl/... are Slovene, /slack and other paths are English', async () => {
  assert.ok(hasCopy((await request(port, 'POST', '/sl')).body, GATEWAY_COPY.method.sl), '/sl is Slovene');
  assert.ok(hasCopy((await request(port, 'POST', '/sl?lang=sl')).body, GATEWAY_COPY.method.sl), '/sl?query is Slovene');
  assert.ok(hasCopy((await request(port, 'POST', '/slack')).body, GATEWAY_COPY.method.en), '/slack is not the Slovene locale');
  assert.ok(hasCopy((await request(port, 'POST', '/en/map/x')).body, GATEWAY_COPY.method.en), '/en is English');
});

test('a path outside the public set answers 404 in English, not indexed and not stored', async () => {
  const response = await request(port, 'GET', '/not-a-public-path');
  assert.equal(response.status, 404);
  assert.equal(response.headers['cache-control'], 'no-store, max-age=0');
  assert.equal(response.headers['x-robots-tag'], 'noindex, follow');
  assert.match(response.body, /<h1>Page not found<\/h1>/);
});

test('the gateway honors the origin takeover-off response and leaves its page unchanged', async () => {
  const response = await request(port, 'GET', '/en/artworks/takeover-off');
  assert.equal(response.status, 200);
  assert.match(response.body, /<p>origin shell<\/p>/);
  assert.doesNotMatch(response.body, /public_flutter_takeover\.js|flutter-takeover-status/);
});

test('a short institution address the origin does not know answers like any unknown address', async () => {
  for (const requestPath of ['/i/unknown-letter', '/i/unknown-letter/']) {
    for (const method of ['GET', 'HEAD']) {
      const response = await request(port, method, requestPath);
      assert.equal(response.status, 404, `${method} ${requestPath}`);
      assert.equal(response.headers['content-type'], 'text/html; charset=utf-8');
      assert.match(response.headers['cache-control'], /no-store/);
      assert.equal(response.headers['x-robots-tag'], 'noindex, follow');
      assert.equal(response.body, method === 'GET' ? fs.readFileSync(path.join(sandbox, '404.html'), 'utf8') : '');
    }
  }
});

test('an origin that knows the short institution address keeps its own redirect and not-found page', async () => {
  for (const requestPath of ['/i/place-1', '/i/place-1/']) {
    const known = await request(port, 'GET', requestPath);
    assert.equal(known.status, 308, requestPath);
    assert.equal(known.headers.location, '/en/institutions/place-1');
    const head = await request(port, 'HEAD', requestPath);
    assert.equal(head.status, 308, `HEAD ${requestPath}`);
    assert.equal(head.headers.location, '/en/institutions/place-1');
    assert.equal(head.body, '');
  }
  for (const requestPath of ['/i/unknown-place', '/i/unknown-place/']) {
    const missing = await request(port, 'GET', requestPath);
    assert.equal(missing.status, 404, requestPath);
    assert.equal(missing.body, '<h1>origin not found</h1>');
  }
});

test('a gone answer keeps the origin Cache-Control, and is stored as no-store when the origin sends none', async () => {
  const kept = await request(port, 'GET', '/en/map/gone');
  assert.equal(kept.status, 410);
  assert.equal(kept.headers['cache-control'], 'public, max-age=3600', 'the origin lifetime passes through for 410');
  assert.equal(kept.headers['x-robots-tag'], 'noindex, follow');
  assert.equal(kept.body, 'origin gone');

  const uncached = await request(port, 'GET', '/en/map/gone-uncached');
  assert.equal(uncached.status, 410);
  assert.equal(uncached.headers['cache-control'], 'no-store, max-age=0');
});

test('an origin 404 is not stored, whatever the origin says about its own lifetime', async () => {
  const response = await request(port, 'GET', '/sl/zemljevid/missing');
  assert.equal(response.status, 404);
  assert.equal(response.headers['cache-control'], 'no-store, max-age=0', 'only 410 keeps the origin lifetime');
  assert.equal(response.headers['x-robots-tag'], 'noindex, follow');
  assert.equal(response.body, 'origin missing', 'the origin 404 body passes through unchanged');
});

test('an origin that fails gives the gateway 503 in the path locale', async () => {
  const slovene = await request(port, 'GET', '/sl/zemljevid/truncated');
  assert.equal(slovene.status, 503);
  assert.equal(slovene.headers['cache-control'], 'no-store, max-age=0');
  assert.match(slovene.body, /<html lang="sl">/);
  assert.ok(hasCopy(slovene.body, GATEWAY_COPY.unavailable.sl), 'the Slovene 503 copy');
  assert.doesNotMatch(slovene.body, /temporarily unavailable/, 'no English 503 copy on a Slovene page');

  const english = await request(port, 'GET', '/en/map/truncated');
  assert.equal(english.status, 503);
  assert.ok(hasCopy(english.body, GATEWAY_COPY.unavailable.en), 'the English 503 copy');
});

test('a takeover page on /sl is injected with the Slovene pending copy and the origin answer is otherwise unchanged', async () => {
  const response = await request(port, 'GET', '/sl/zemljevid/0e8c3a52-0000-4000-8000-000000000000');
  assert.equal(response.status, 200);
  assert.match(response.body, /id="flutter-takeover-status"/);
  assert.match(response.body, /Pripravljamo celotno interaktivno izkušnjo\./);
  assert.match(response.body, /id="flutter-host"[^>]*data-locale="sl"/);
  assert.match(response.body, /<style id="kubus-takeover-edge-style">#flutter-takeover-status\{font-size:16px\}#public-document\{display:flex;flex-direction:column;flex:1 0 auto\}#flutter-host\{/);
  assert.match(response.body, /<p>origin page<\/p>/);
});

test('a B1 origin document receives missing B3 family assets once and preserves its existing tags', async () => {
  const response = await request(port, 'GET', '/en/artworks/family-partial');
  assert.equal(response.status, 200);
  assert.match(response.body, /id="flutter-takeover-status"/);
  assert.match(response.body, /<p>partial family origin<\/p>/);
  for (const tag of [
    '<link rel="stylesheet" href="/family/kubus-squares.css">',
    '<link rel="stylesheet" href="/family/tokens-member-colours.css">',
    '<script src="/family/kubus-squares-seed.js"></script>',
    '<script type="module" src="/family/ssr-family-init.js"></script>',
  ]) assert.equal(response.body.split(tag).length - 1, 1, `${tag} appears once`);
});

// Ruling 55 and 64: the panel the gateway injects links to the entity's app address (not the map), with rel="nofollow",
// data-app-href carries the same address, the opening text is there, and the panel is injected exactly once.
test('a takeover page on /en gets the entity app address on its panel link and data-app-href, the opening text, and one panel', async () => {
  const id = '0e8c3a52-0000-4000-8000-000000000000';
  const response = await request(port, 'GET', `/en/artworks/${id}`);
  assert.equal(response.status, 200);
  const address = `/app/en/artworks/${id}`;
  assert.equal(response.body.split('id="flutter-takeover-status"').length - 1, 1, 'the panel is injected exactly once');
  assert.ok(response.body.includes(`data-app-href="${address}"`), 'data-app-href carries the entity address');
  assert.ok(response.body.includes(`data-kubus-takeover-app href="${address}" rel="nofollow"`), 'the panel link is the entity address, nofollow');
  assert.ok(response.body.includes('data-opening-text="Opening art.kubus…"'), 'the opening text is on the panel');
  assert.doesNotMatch(response.body, /href="\/map\?lang=en"/, 'the panel does not point at the map');
});

// Ruling 55 and 64: for an id with ! ' ( ) * the gateway's panel is the backend's panel for that id, byte for byte. The
// apostrophe is &#39; on both sides (the gateway encodes it as the backend does).
test('an id with ! \' ( ) * gets the same panel as the backend for that id, EN and SL', async () => {
  const backend = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures', 'backend-takeover-markup.json'), 'utf8'));
  for (const [locale, route] of [['en', '/en/artworks/'], ['sl', '/sl/umetnine/']]) {
    const response = await request(port, 'GET', `${route}${backend.id}`);
    assert.equal(response.status, 200);
    assert.equal(response.body.split('id="flutter-takeover-status"').length - 1, 1, 'the panel is injected exactly once');
    const start = response.body.indexOf('<div id="flutter-takeover-status"');
    assert.notEqual(start, -1, 'the panel is in the body');
    const panel = response.body.slice(start, response.body.indexOf('</div>', start) + '</div>'.length);
    assert.equal(panel, backend[locale].panel, `${locale}: the gateway panel is the backend panel for this id, byte for byte`);
  }
});

// Review finding: the host element carries the backend's bytes as well as the panel. The backend writes the host's id, path,
// type and locale with escapeHtml, which writes an apostrophe as &#39;; the gateway wrote &#039; in the host's id and path.
test('the host element of an id with an apostrophe is the backend host, byte for byte (&#39; in id and path), EN and SL', async () => {
  const backend = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures', 'backend-takeover-markup.json'), 'utf8'));
  for (const [locale, route] of [['en', '/en/artworks/'], ['sl', '/sl/umetnine/']]) {
    const response = await request(port, 'GET', `${route}${backend.id}`);
    assert.equal(response.status, 200);
    const host = response.body.match(/<div id="flutter-host"[^>]*><\/div>/)?.[0];
    assert.equal(
      host,
      `<div id="flutter-host" aria-hidden="true" inert data-entity-type="artwork" data-entity-id="a&#39;b(1)!*" data-entity-path="${route}a&#39;b(1)!*" data-locale="${locale}"></div>`,
      `${locale}: the host element is written as the backend writes it`,
    );
  }
});
