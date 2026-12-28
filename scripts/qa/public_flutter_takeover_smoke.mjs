import { chromium, firefox, request } from 'playwright';
import {
  isAbort,
  isExpectedGuestRestore,
  isGuestRestoreConsoleError,
  parseTakeoverEventDetail,
  productionGuestRestoreUrl,
  recordFullyReadAnswers,
  withoutFullyReadAnswers,
} from './public_flutter_takeover_smoke_support.mjs';

// Optional SSH SOCKS egress (see open_smoke_ssh_egress.sh): when set, both the
// browsers and the raw HTTP probes leave from the deployment host's trusted IP
// instead of the runner's greylisted datacenter IP. Playwright expects socks5://.
const smokeSocksProxy = (process.env.SMOKE_SOCKS_PROXY || '').trim();
const smokeProxyOption = smokeSocksProxy
  ? { server: smokeSocksProxy.replace(/^socks5h:/, 'socks5:') }
  : undefined;
let smokeApiContext = null;
const TIMEOUT_MS = 60000;
const PUBLIC_REST_MS = 5000;
const ENTITY_READY_TIMEOUT_MS = 180000;

async function rawFetch(url, init = {}) {
  if (!smokeProxyOption) return fetch(url, { ...init, signal: AbortSignal.timeout(TIMEOUT_MS) });
  if (!smokeApiContext) smokeApiContext = await request.newContext({ proxy: smokeProxyOption });
  const response = await smokeApiContext.fetch(url, {
    method: init.method ?? 'GET',
    headers: init.headers ?? {},
    maxRedirects: (init.redirect === 'manual' || init.redirect === 'error') ? 0 : 20,
    failOnStatusCode: false,
    timeout: TIMEOUT_MS,
  });
  const headers = response.headers();
  return {
    status: response.status(),
    headers: { get: (name) => headers[name.toLowerCase()] ?? null },
    text: () => response.text(),
  };
}

const canonicalUrl = requiredUrl('PUBLIC_TAKEOVER_URL');
const expectedCanonicalUrl = optionalUrl('PUBLIC_TAKEOVER_EXPECTED_CANONICAL_URL') || canonicalUrl;
if (expectedCanonicalUrl !== canonicalUrl) {
  ensure(['localhost', '127.0.0.1', '[::1]'].includes(new URL(canonicalUrl).hostname),
    'Metadata URL override is only allowed for a local candidate harness');
  ensure(new URL(expectedCanonicalUrl).pathname === new URL(canonicalUrl).pathname,
    'Candidate and metadata canonical paths must match exactly');
}
const missingUrl = requiredUrl('PUBLIC_TAKEOVER_MISSING_URL');
const expectTakeover = booleanFromEnv('EXPECT_PUBLIC_FLUTTER_TAKEOVER', false);
const browserNames = (process.env.PUBLIC_TAKEOVER_BROWSERS || 'chromium,firefox')
  .split(',')
  .map((value) => value.trim().toLowerCase())
  .filter(Boolean);
// Optional WAF bypass header (see smoke_production_web.sh). It is only sent to
// the deployment origin so the secret is never disclosed to third-party hosts
// (e.g. the Cloudflare beacon) that the takeover page may contact.
const smokeBypassToken = (process.env.SMOKE_BYPASS_TOKEN || '').trim();
const targetOrigin = new URL(canonicalUrl).origin;
function bypassHeadersFor(url) {
  if (!smokeBypassToken) return {};
  try {
    return new URL(url, canonicalUrl).origin === targetOrigin
      ? { 'X-Deploy-Smoke': smokeBypassToken }
      : {};
  } catch {
    return {};
  }
}
const browserViewports = [
  { name: 'desktop', viewport: { width: 1440, height: 1000 } },
  { name: 'mobile', viewport: { width: 390, height: 844 } },
];
const defaultBrowserRepetitions = process.env.GITHUB_ACTIONS
  ? 1
  : (expectTakeover ? 2 : 1);
const browserRepetitions = positiveIntegerFromEnv(
  'PUBLIC_TAKEOVER_BROWSER_REPETITIONS',
  defaultBrowserRepetitions,
);
const entityId = new URL(canonicalUrl).pathname.split('/').filter(Boolean).at(-1);

const requiredMarkup = [
  /id=["']public-document["']/,
  /id=["']flutter-host["']/,
  /<script\b[^>]*\bsrc=["']\/public_flutter_takeover\.js["']/,
  /<script\b[^>]*\bsrc=["']\/flutter_bootstrap\.js["']/,
];

function requiredUrl(name) {
  const value = (process.env[name] || '').trim();
  if (!value) {
    throw new Error(`${name} is required.`);
  }
  const parsed = new URL(value);
  if (!['https:', 'http:'].includes(parsed.protocol)) {
    throw new Error(`${name} must use HTTP or HTTPS.`);
  }
  return parsed.toString();
}

function booleanFromEnv(name, fallback) {
  const value = (process.env[name] || '').trim().toLowerCase();
  if (!value) return fallback;
  if (['1', 'true', 'yes', 'on'].includes(value)) return true;
  if (['0', 'false', 'no', 'off'].includes(value)) return false;
  throw new Error(`${name} must be a boolean.`);
}

function positiveIntegerFromEnv(name, fallback) {
  const value = (process.env[name] || '').trim();
  if (!value) return fallback;
  const parsed = Number(value);
  if (!Number.isSafeInteger(parsed) || parsed < 1 || parsed > 5) {
    throw new Error(`${name} must be an integer between 1 and 5.`);
  }
  return parsed;
}

function optionalUrl(name) {
  const value = (process.env[name] || '').trim();
  if (!value) return null;
  const parsed = new URL(value);
  if (!['https:', 'http:'].includes(parsed.protocol)) {
    throw new Error(`${name} must use HTTP or HTTPS.`);
  }
  return parsed.toString();
}

function ensure(condition, message) {
  if (!condition) throw new Error(message);
}

function containsTakeoverMarkup(html) {
  return requiredMarkup.every((pattern) => pattern.test(html));
}

function isExternalBeaconCspError(message) {
  return message.includes('static.cloudflareinsights.com/beacon.min.js')
    && /content[- ]security[- ]policy/i.test(message);
}

function isExternalBeaconCspFailure(request) {
  return request.url().includes('static.cloudflareinsights.com/beacon.min.js')
    && request.failure()?.errorText === 'csp';
}

async function fetchResponse(url) {
  const response = await rawFetch(url, {
    headers: { 'cache-control': 'no-cache', ...bypassHeadersFor(url) },
    redirect: 'manual',
  });
  return { response, body: await response.text() };
}

async function verifyRawHttp() {
  const { response, body } = await fetchResponse(canonicalUrl);
  ensure(response.status === 200, `canonical URL returned ${response.status}`);
  ensure(!response.headers.get('location'), 'canonical URL returned a redirect');
  ensure(response.headers.get('content-type')?.includes('text/html'), 'canonical URL is not HTML');
  ensure(/<h1\b[^>]*>[^<\s][\s\S]*?<\/h1>/i.test(body), 'raw SSR document has no meaningful H1');
  ensure(/<meta\b[^>]*\bname=["']description["'][^>]*\bcontent=["'][^"']+/.test(body), 'raw SSR document has no description');
  ensure(new RegExp(`<link\\b[^>]*\\brel=["']canonical["'][^>]*\\bhref=["']${escapeRegex(expectedCanonicalUrl)}["']`).test(body), 'canonical tag does not match requested URL');
  ensure(/application\/ld\+json/.test(body), 'raw SSR document has no JSON-LD');
  ensure(/BreadcrumbList/.test(body), 'raw SSR document has no BreadcrumbList');

  const hasTakeover = containsTakeoverMarkup(body);
  ensure(hasTakeover === expectTakeover, `takeover markup expected=${expectTakeover} actual=${hasTakeover}`);
  if (expectTakeover) {
    ensure(!/<link\b(?=[^>]*\brel=["']preload["'])(?=[^>]*\bas=["']script["'])(?=[^>]*\bhref=["'](?:\/)?main\.dart\.js(?:[?#][^"']*)?["'])[^>]*>/i.test(body),
      'public entity HTML must leave main.dart.js to the low-priority idle prefetch');
  }

  const { response: missingResponse, body: missingBody } = await fetchResponse(missingUrl);
  ensure(missingResponse.status === 404, `missing URL returned ${missingResponse.status}`);
  ensure(!containsTakeoverMarkup(missingBody), 'missing URL exposed takeover markup');

  if (expectTakeover) {
    for (const path of ['/public_flutter_takeover.js', '/flutter_bootstrap.js', '/main.dart.js']) {
      const assetUrl = new URL(path, canonicalUrl).toString();
      const asset = await rawFetch(assetUrl, { redirect: 'error', headers: bypassHeadersFor(assetUrl) });
      ensure(asset.status === 200, `${path} returned ${asset.status}`);
      ensure(asset.headers.get('content-type')?.includes('javascript'), `${path} has invalid MIME type`);
    }
    const serviceWorkerUrl = new URL('/flutter_service_worker.js', canonicalUrl).toString();
    const serviceWorker = await rawFetch(serviceWorkerUrl, { headers: bypassHeadersFor(serviceWorkerUrl) });
    const workerSource = await serviceWorker.text();
    ensure(serviceWorker.status === 200, `service worker returned ${serviceWorker.status}`);
    ensure(/unregister/.test(workerSource), 'service worker is not an unregister tombstone');
    ensure(!/addEventListener\s*\(\s*["']fetch["']/.test(workerSource), 'service worker intercepts fetches');
    ensure(!/RESOURCES\s*=/.test(workerSource), 'service worker has a resource manifest');
  }

  return { status: response.status, cacheControl: response.headers.get('cache-control') };
}

const QUIET_DOWNLOAD = /^(?:\/main\.dart\.js|\/assets\/FontManifest\.json|\/assets\/AssetManifest\.bin\.json|.*\/canvaskit\.(?:js|wasm))$/;

function isQuietDownload(request) {
  return request.resourceType() === 'fetch' && QUIET_DOWNLOAD.test(new URL(request.url()).pathname);
}

function escapeRegex(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

async function verifyBrowser(
  browser,
  browserName,
  viewportName,
  viewport,
  repetition,
) {
  const browserLabel = `${browserName}-${viewportName}-run-${repetition}`;
  // An explicit locale: without one, Playwright's Firefox reports navigator.languages as
  // ["undefined"] on CSP-protected pages (its injected override is blocked), and the Flutter
  // engine rejects that tag before it starts.
  const context = await browser.newContext({
    viewport,
    locale: new URL(canonicalUrl).pathname.startsWith('/sl/') ? 'sl-SI' : 'en-US',
  });
  const page = await context.newPage();
  let releaseBoot = () => {};
  if (smokeBypassToken) {
    // Inject the bypass header only for same-origin requests; third-party
    // resources the page loads must never receive the secret token.
    await page.route('**/*', async (route) => {
      const request = route.request();
      let sameOrigin = false;
      try { sameOrigin = new URL(request.url()).origin === targetOrigin; } catch { sameOrigin = false; }
      if (sameOrigin) {
        await route.continue({ headers: { ...request.headers(), 'x-deploy-smoke': smokeBypassToken } });
      } else {
        await route.continue();
      }
    });
  }
  if (expectTakeover) {
    const bootGate = new Promise((resolve) => { releaseBoot = resolve; });
    await page.route('**/flutter_bootstrap.js', async (route) => {
      await bootGate;
      await route.continue({ headers: {
        ...route.request().headers(), ...bypassHeadersFor(route.request().url()),
      } });
    });
  }
  const consoleErrors = [];
  const httpFailures = [];
  const guestRestoreChecks = [];
  let homeRailsRequests = 0;
  const mainBundleRequests = [];
  const requestedUrls = [];
  // The quiet download answers for itself: a broken address must fail here even though a tap would still open the app.
  const quietResponses = [];
  page.on('request', (request) => {
    const url = new URL(request.url());
    requestedUrls.push(request.url());
    if (request.method() === 'GET' && url.pathname === '/api/public/home-rails') {
      homeRailsRequests += 1;
    }
    if (url.pathname === '/main.dart.js') {
      mainBundleRequests.push({ resourceType: request.resourceType(), url: url.pathname });
    }
  });
  page.on('response', (response) => {
    if (isQuietDownload(response.request())) {
      quietResponses.push({ url: new URL(response.url()).pathname, status: response.status() });
    }
    if (response.status() < 400) return;
    if (response.url() === productionGuestRestoreUrl) {
      guestRestoreChecks.push((async () => {
        const body = response.status() === 401 ? await response.json().catch(() => null) : null;
        return isExpectedGuestRestore({
          url: response.url(),
          status: response.status(),
          method: response.request().method(),
          errorCode: body?.errorCode,
        });
      })());
    }
    const url = new URL(response.url());
    httpFailures.push({ status: response.status(), url: url.origin + url.pathname });
  });
  const externalBeaconCspErrors = [];
  const failedRequests = [];
  page.on('console', (message) => {
    if (message.type() !== 'error') return;
    const text = message.text();
    if (isExternalBeaconCspError(text)) {
      externalBeaconCspErrors.push(text);
      return;
    }
    consoleErrors.push({ text, url: message.location().url });
  });
  page.on('requestfailed', (request) => {
    if (isQuietDownload(request) && isAbort(request.failure()?.errorText)) return; // A tap stops it.
    if (!isExternalBeaconCspFailure(request)) {
      failedRequests.push({ url: request.url(), error: request.failure()?.errorText });
    }
  });
  await page.addInitScript(recordFullyReadAnswers);
  await page.addInitScript(() => {
    globalThis.__kubusTakeoverSmokeEvents = [];
    for (const name of ['kubus:public-entity-route-parsed', 'kubus:public-entity-ready']) {
      globalThis.addEventListener(name, (event) => {
        globalThis.__kubusTakeoverSmokeEvents.push({ name, detail: event.detail || {} });
      });
    }
  });

  try {
    const response = await page.goto(canonicalUrl, {
      waitUntil: expectTakeover ? 'commit' : 'domcontentloaded',
    });
    ensure(response?.status() === 200, `${browserLabel} canonical URL returned ${response?.status()}`);
    ensure(page.url() === canonicalUrl, `${browserLabel} rewrote canonical URL to ${page.url()}`);

    if (!expectTakeover) {
      ensure(await page.locator('h1').count() > 0, `${browserLabel} SSR page has no H1`);
      ensure(await page.locator('#flutter-host').count() === 0, `${browserLabel} saw Flutter host while takeover disabled`);
      return {
        browser: browserName,
        viewport: viewportName,
        repetition,
        takeover: false,
        consoleErrors,
        externalBeaconCspErrors,
        failedRequests,
      };
    }

    await page.locator('#public-document h1').waitFor();
    ensure(await page.locator('#public-document').evaluate((node) => !node.inert), `${browserLabel} SSR was hidden before readiness`);
    releaseBoot();
    await page.waitForLoadState('load', { timeout: 30000 });
    await page.waitForTimeout(PUBLIC_REST_MS);
    const rest = await page.evaluate(() => {
      const panel = document.querySelector('[data-kubus-takeover-status]');
      return {
        active: document.documentElement.classList.contains('kubus-takeover-active'),
        complete: document.documentElement.classList.contains('kubus-takeover-complete'),
        panelVisible: !!panel && getComputedStyle(panel).display !== 'none',
        appFrame: !!document.querySelector('flutter-view'),
        mainScriptTag: [...document.scripts].some((script) => new URL(script.src, location.href).pathname === '/main.dart.js'),
        appEvents: globalThis.__kubusTakeoverSmokeEvents,
      };
    });
    ensure(!rest.active && !rest.complete, `${browserLabel} started takeover before a tap`);
    ensure(!rest.panelVisible, `${browserLabel} painted a status panel at rest`);
    ensure(!rest.appFrame && !rest.mainScriptTag, `${browserLabel} executed the app bundle before a tap`);
    ensure(!mainBundleRequests.some((entry) => entry.resourceType === 'script'),
      `${browserLabel} executed main.dart.js before a tap`);
    ensure(rest.appEvents.length === 0, `${browserLabel} emitted app entity events before a tap`);
    const canPrefetch = await page.evaluate(() => {
      const connection = navigator.connection;
      return !connection?.saveData && !['slow-2g', '2g', '3g'].includes(connection?.effectiveType);
    });
    ensure(!canPrefetch || mainBundleRequests.some((entry) => entry.resourceType === 'fetch'),
      `${browserLabel} did not quietly prefetch main.dart.js after ${PUBLIC_REST_MS} ms at rest`);
    ensure(quietResponses.every((entry) => entry.status < 400),
      `${browserLabel} quiet download failed: ${JSON.stringify(quietResponses)}`);

    const appLink = page.locator('[data-kubus-open], a.kubus-open, [data-kubus-takeover-app], a[data-kubus-app-link]').first();
    await appLink.click();
    const opening = await appLink.evaluate((node) => {
      const panel = document.querySelector('[data-kubus-takeover-status]');
      const graphic = !!node.querySelector('img,svg,canvas,video,audio,picture,iframe,object,embed,[role="img"],[aria-hidden="true"]');
      return {
        controlState: node.getAttribute('data-state'),
        controlBusy: node.getAttribute('aria-busy'),
        text: node.textContent.trim(),
        graphic,
        capable: document.documentElement.classList.contains('kubus-takeover-capable'),
        panelVisible: !!panel && getComputedStyle(panel).display !== 'none',
        panelState: panel?.getAttribute('data-state'),
        message: panel?.querySelector('[data-kubus-takeover-message]')?.textContent || '',
      };
    });
    ensure(opening.controlState === 'opening', `${browserLabel} did not mark the tapped control opening`);
    if (opening.graphic) {
      ensure(opening.controlBusy === 'true', `${browserLabel} did not mark the graphic link busy`);
    } else {
      const expectedOpening = new URL(canonicalUrl).pathname.startsWith('/sl/')
        ? 'Odpiram art.kubus…'
        : 'Opening art.kubus…';
      ensure(opening.text === expectedOpening, `${browserLabel} did not update the text link at tap`);
    }
    if (opening.capable) {
      ensure(opening.panelVisible && opening.panelState === 'opening', `${browserLabel} did not show the reserved opening panel at tap`);
      ensure(opening.message === (new URL(canonicalUrl).pathname.startsWith('/sl/')
        ? 'Odpiram art.kubus…'
        : 'Opening art.kubus…'), `${browserLabel} opening live region did not speak the opening copy`);
    } else {
      ensure(!opening.panelVisible, `${browserLabel} showed an opening panel without reserved space`);
    }
    await page.waitForFunction(() => document.documentElement.classList.contains('kubus-takeover-complete'), null,
      { timeout: ENTITY_READY_TIMEOUT_MS });
    const state = await page.evaluate(() => ({
      events: globalThis.__kubusTakeoverSmokeEvents,
      active: document.documentElement.classList.contains('kubus-takeover-active'),
      complete: document.documentElement.classList.contains('kubus-takeover-complete'),
      ssrHidden: document.querySelector('#public-document')?.getAttribute('aria-hidden'),
      hostHidden: document.querySelector('#flutter-host')?.getAttribute('aria-hidden'),
      marks: Object.fromEntries(performance.getEntriesByType('mark').map((entry) => [entry.name, Math.round(entry.startTime)])),
      controlState: document.querySelector('[data-kubus-open], a.kubus-open, a[data-kubus-app-link]')?.getAttribute('data-state'),
    }));
    ensure(state.active && state.complete, `${browserLabel} did not activate takeover classes`);
    ensure(state.ssrHidden === 'true', `${browserLabel} left SSR active after readiness`);
    ensure(state.hostHidden === null, `${browserLabel} left Flutter host hidden after readiness`);
    const parsed = state.events.find((event) => event.name === 'kubus:public-entity-route-parsed');
    const ready = state.events.find((event) => event.name === 'kubus:public-entity-ready');
    ensure(parsed, `${browserLabel} did not emit canonical route-parsed`);
    ensure(ready, `${browserLabel} did not emit entity-ready`);
    const parsedDetail = parseTakeoverEventDetail(parsed.detail);
    const readyDetail = parseTakeoverEventDetail(ready.detail);
    ensure(parsedDetail?.id === entityId, `${browserLabel} route-parsed ID did not match requested URL`);
    ensure(parsedDetail?.path === new URL(canonicalUrl).pathname, `${browserLabel} route-parsed path did not match requested URL`);
    ensure(readyDetail?.id === entityId, `${browserLabel} entity-ready ID did not match requested URL`);
    ensure(readyDetail?.path === new URL(canonicalUrl).pathname, `${browserLabel} entity-ready path did not match requested URL`);
    ensure(parsedDetail?.type === readyDetail?.type, `${browserLabel} route-parsed type did not match entity-ready type`);
    ensure(page.url() === canonicalUrl, `${browserLabel} changed URL during takeover`);
    if (viewportName === 'desktop' && parsedDetail?.type === 'artwork') {
      ensure(homeRailsRequests === 0, `${browserLabel} started loading Home rails while opening an artwork`);
    }
    const guestRestores = await Promise.all(guestRestoreChecks);
    ensure(guestRestores.every(Boolean),
      `${browserLabel} unexpected browser-session restore response: ${JSON.stringify(httpFailures)}`);
    let guestRestoreConsoleBudget = guestRestores.length;
    const criticalConsoleErrors = consoleErrors.filter((entry) => {
      if (!isGuestRestoreConsoleError(entry, guestRestoreConsoleBudget)) return true;
      guestRestoreConsoleBudget -= 1;
      return false;
    });
    const consoleErrorMessages = criticalConsoleErrors.map(({ text }) => text);
    ensure(consoleErrorMessages.length === 0, `${browserLabel} console errors: ${consoleErrorMessages.join(' | ')}; HTTP failures: ${JSON.stringify(httpFailures)}`);
    // The page's list is read first, so a failure that arrives meanwhile is judged too.
    const judgeFailures = async () => {
      const readToEnd = await page.evaluate(() => globalThis.__kubusFullyReadAnswers);
      return withoutFullyReadAnswers(failedRequests, requestedUrls, readToEnd);
    };
    let unexplained = await judgeFailures();
    if (unexplained.length) unexplained = await judgeFailures(); // The answer may have ended after the first look.
    ensure(unexplained.length === 0, `${browserLabel} failed requests: ${JSON.stringify(unexplained)}`);
    // Someone already in the app gets it back after a reload, at the same address and without a tap.
    await page.reload({ waitUntil: 'commit' });
    await page.waitForFunction(() => document.documentElement.classList.contains('kubus-takeover-complete'), null,
      { timeout: ENTITY_READY_TIMEOUT_MS }).catch(() => {
      throw new Error(`${browserLabel} did not return to the app after a reload`);
    });
    ensure(page.url() === canonicalUrl, `${browserLabel} changed the address on reload`);
    return {
      browser: browserName,
      viewport: viewportName,
      repetition,
      takeover: true,
      restSeconds: PUBLIC_REST_MS / 1000,
      marks: state.marks,
      consoleErrors: consoleErrorMessages,
      externalBeaconCspErrors,
      failedRequests,
    };
  } finally {
    releaseBoot();
    await context.close();
  }
}

const rawHttp = await verifyRawHttp();
async function verifyFallback(browser, viewport, mode) {
  const context = await browser.newContext({
    viewport, javaScriptEnabled: mode !== 'no-js',
  });
  try {
    const page = await context.newPage();
    if (smokeBypassToken) {
      await page.route('**/*', async (route) => route.continue({ headers: {
        ...route.request().headers(), ...bypassHeadersFor(route.request().url()),
      } }));
    }
    let bundleFailure;
    if (mode === 'failed-bundle') {
      bundleFailure = page.waitForEvent('requestfailed', {
        predicate: (request) => new URL(request.url()).pathname === '/flutter_bootstrap.js',
      });
      await page.route('**/flutter_bootstrap.js', (route) => route.abort('failed'));
    }
    const response = await page.goto(canonicalUrl, { waitUntil: 'domcontentloaded' });
    ensure(response?.status() === 200, `${mode} returned ${response?.status()}`);
    if (bundleFailure) await bundleFailure;
    await page.locator('#public-document h1').waitFor();
    const state = await page.evaluate(() => ({
      semanticVisible: !document.querySelector('#public-document')?.inert,
      complete: document.documentElement.classList.contains('kubus-takeover-complete'),
      panelVisible: (() => {
        const panel = document.querySelector('[data-kubus-takeover-status]');
        return !!panel && getComputedStyle(panel).display !== 'none';
      })(),
    }));
    ensure(state.semanticVisible && !state.complete, `${mode} hid the usable semantic frame`);
    ensure(page.url() === canonicalUrl, `${mode} rewrote the entity URL`);
    if (mode === 'failed-bundle') {
      ensure(!state.panelVisible, 'a bootstrap failure before a tap must stay silent');
      const appLink = page.locator('[data-kubus-open], a.kubus-open, a[data-kubus-app-link]').first();
      const target = await appLink.getAttribute('href');
      ensure(target, 'failed bundle page has a native app address');
      await appLink.click();
      await page.waitForFunction((href) => location.pathname === new URL(href, location.href).pathname, target, { timeout: 10000 });
      ensure(page.url() === new URL(target, canonicalUrl).toString(), `${mode} did not follow the link's own app address`);
      return { mode, ...state, followedAppAddress: page.url() };
    }
    return { mode, ...state };
  } finally {
    await context.close();
  }
}
const browserTypes = { chromium, firefox };
const browserResults = [];
const fallbackResults = [];
for (const browserName of browserNames) {
  const browserType = browserTypes[browserName];
  ensure(browserType, `Unsupported browser: ${browserName}`);
  const browser = await browserType.launch({
    headless: booleanFromEnv('PUBLIC_TAKEOVER_HEADLESS', true),
    ...(smokeProxyOption ? { proxy: smokeProxyOption } : {}),
  });
  try {
    for (const { name, viewport } of browserViewports) {
      if (expectTakeover) {
        for (const mode of ['no-js', 'failed-bundle']) {
          fallbackResults.push({ browser: browserName, viewport: name,
            ...await verifyFallback(browser, viewport, mode) });
        }
      }
      for (let repetition = 1; repetition <= browserRepetitions; repetition += 1) {
        browserResults.push(
          await verifyBrowser(
            browser,
            browserName,
            name,
            viewport,
            repetition,
          ),
        );
      }
    }
  } finally {
    await browser.close();
  }
}
if (smokeApiContext) await smokeApiContext.dispose();
console.log(JSON.stringify({
  canonicalUrl,
  expectTakeover,
  browserRepetitions,
  rawHttp,
  browserResults,
  fallbackResults,
}, null, 2));
