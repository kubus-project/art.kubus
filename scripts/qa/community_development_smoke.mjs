import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdir, writeFile } from 'node:fs/promises';
import { dirname } from 'node:path';
import { chromium } from 'playwright';

const developmentOrigin = 'https://dev.kubus.site';
const apiOrigin = 'https://api.kubus.site';
const localOrigin = process.env.QA_COMMUNITY_LOOPBACK_ORIGIN;
const origin = localOrigin || developmentOrigin;
const expectedSha = process.env.QA_EXPECTED_DEPLOYED_SHA || '';
const output = process.env.QA_COMMUNITY_REPORT || 'output/playwright/artifacts/community-development.json';
const assetNames = new Set(['/flutter_bootstrap.js', '/main.dart.js', '/main.dart.js_1.part.js']);
const expectedAssets = {
  '/flutter_bootstrap.js': process.env.QA_EXPECTED_BOOTSTRAP_SHA256,
  '/main.dart.js': process.env.QA_EXPECTED_MAIN_SHA256,
};
const feedPath = '/api/community/posts';
const normalize = (value) => String(value || '').trim().replace(/\s+/gu, ' ');
const digest = (value) => createHash('sha256').update(value).digest('hex');

assert.match(expectedSha, /^[0-9a-f]{40}$/, 'Provide QA_EXPECTED_DEPLOYED_SHA as a full commit SHA.');
assert(!localOrigin || /^http:\/\/127\.0\.0\.1:[1-9][0-9]{0,4}$/.test(localOrigin), 'Use a loopback origin for artifact replay.');
for (const sha of Object.values(expectedAssets).filter(Boolean)) assert.match(sha, /^[0-9a-f]{64}$/, 'Expected asset identity must be a SHA-256 digest.');
if (process.env.QA_REQUIRE_PROMOTED_ASSET_HASHES === 'true') {
  assert(Object.values(expectedAssets).every(Boolean), 'The promotion did not provide both Flutter asset digests.');
}

const credentials = localOrigin ? undefined : {
  origin: developmentOrigin,
  username: process.env.HTTP_BASIC_USERNAME,
  password: process.env.HTTP_BASIC_PASSWORD,
};
assert(!credentials || (credentials.username && credentials.password), 'The protected development site needs HTTP Basic credentials.');
delete process.env.HTTP_BASIC_USERNAME;
delete process.env.HTTP_BASIC_PASSWORD;

function safeResource(url) {
  const { origin: resourceOrigin, pathname } = new URL(url);
  if (resourceOrigin === origin && assetNames.has(pathname)) return pathname;
  if (resourceOrigin === apiOrigin && /^\/health(?:\/writable)?$/.test(pathname)) return pathname;
  if (resourceOrigin === apiOrigin && pathname === feedPath) return feedPath;
  if (resourceOrigin === apiOrigin && pathname.startsWith(`${feedPath}/`)) return `${feedPath}/[post]`;
  if (resourceOrigin === apiOrigin && /^\/api\/(?:profiles|users)(?:\/|$)/.test(pathname)) return '/api/[profile]';
  if (resourceOrigin === origin) return '[app resource]';
  return resourceOrigin === apiOrigin ? apiOrigin : '[external resource]';
}

function consoleKind(message) {
  if (/failed to load resource/i.test(message)) return 'resource-load';
  if (/autoplay|NotAllowedError/i.test(message)) return 'media-permission';
  if (/CORS|cross.origin/i.test(message)) return 'cross-origin';
  if (/WebGL|GL Driver/i.test(message)) return 'webgl';
  if (/Flutter|unexpected null value|renderflex/i.test(message)) return 'flutter';
  return 'other';
}

async function guardReads(context, result) {
  // Disable writes for the whole guest journey. Basic authentication is scoped
  // by the browser to the protected development origin above.
  await context.routeWebSocket('**/*', (socket) => socket.close());
  await context.route('**/*', async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (!['GET', 'HEAD', 'OPTIONS'].includes(request.method())) {
      result.suppressedWrites += 1;
      const analytics = url.origin === apiOrigin && /^\/api\/analytics(?:\/|$)/.test(url.pathname);
      return analytics ? route.fulfill({ status: 204, headers: { 'access-control-allow-origin': origin } }) : route.abort();
    }
    const apiRead = url.origin === apiOrigin && (url.pathname.startsWith('/api/') || /^\/health(?:\/writable)?$/.test(url.pathname));
    if (localOrigin && apiRead) {
      // The exact artifact compiles in the public API origin. The loopback
      // proxy forwards guest GETs only and supplies the CORS header for replay.
      const headers = {
        'access-control-allow-origin': origin,
        'access-control-allow-credentials': 'true',
        'access-control-allow-methods': 'GET, HEAD, OPTIONS',
        'access-control-allow-headers': request.headers()['access-control-request-headers'] || '*',
      };
      if (request.method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
      const response = await route.fetch({ url: `${origin}${url.pathname}${url.search}`, headers: { accept: 'application/json' } });
      return route.fulfill({ response, headers: { ...response.headers(), ...headers } });
    }
    return route.continue();
  });
}

function observe(page, result) {
  let feed = [];
  const pendingAssets = new Set();
  page.on('console', (entry) => {
    if (entry.type() !== 'error' || result.firstConsoleError) return;
    const location = entry.location();
    result.firstConsoleError = {
      phase: result.phase,
      kind: consoleKind(entry.text()),
      resource: location.url ? safeResource(location.url) : null,
      line: location.lineNumber || null,
    };
  });
  page.on('pageerror', (error) => {
    if (result.firstUncaughtError) return;
    const assetFrame = (error.stack || '').match(/(main\.dart\.js(?:_\d+\.part\.js)?):(\d+):(\d+)/);
    result.firstUncaughtError = {
      phase: result.phase,
      kind: consoleKind(error.message),
      assetFrame: assetFrame ? assetFrame.slice(1).join(':') : null,
    };
  });
  page.on('response', async (response) => {
    const { origin: responseOrigin, pathname } = new URL(response.url());
    if (response.status() >= 400 && result.failedResources.length < 20) {
      result.failedResources.push({ phase: result.phase, status: response.status(), resource: safeResource(response.url()), type: response.request().resourceType() });
    }
    if (responseOrigin === origin && assetNames.has(pathname) && response.ok()) {
      const readAsset = response.body().then((body) => {
        const sha = digest(body);
        const first = result.assetSha256[pathname];
        if ((first && first !== sha) || (expectedAssets[pathname] && expectedAssets[pathname] !== sha)) {
          result.assetMismatches.push({ path: pathname, sha });
        }
        result.assetSha256[pathname] ??= sha;
      }).catch(() => {});
      pendingAssets.add(readAsset);
      await readAsset;
      pendingAssets.delete(readAsset);
    }
    if (responseOrigin === apiOrigin && pathname === feedPath && response.request().method() === 'GET') {
      result.feedStatuses.push(response.status());
      if (!response.ok()) return;
      const body = await response.json().catch(() => null);
      const rows = body?.posts ?? body?.data;
      if (Array.isArray(rows) && rows.length) feed = rows;
    }
  });
  return { readFeed: () => feed, finishAssetReads: () => Promise.all(pendingAssets) };
}

async function enableSemantics(page) {
  await page.locator('flutter-view').first().waitFor({ state: 'attached', timeout: 45_000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await page.locator('flt-semantics').first().waitFor({ state: 'attached', timeout: 15_000 });
}

async function chooseVisiblePost(page, readFeed) {
  const deadline = Date.now() + 25_000;
  while (Date.now() < deadline) {
    const posts = readFeed().map(({ id, content, author }) => ({
      id,
      caption: normalize(content).slice(0, 40),
      profileId: normalize(author?.userId) || normalize(author?.walletAddress) || normalize(author?.username),
      authorNames: [author?.username, author?.displayName].map(normalize).filter(Boolean),
    })).filter(({ id, caption, profileId, authorNames }) => id && caption.length >= 8 && profileId && authorNames.length);
    const matches = await page.locator('flt-semantics[role="button"]').evaluateAll((nodes, captions) => {
      return nodes.map((node) => {
        const label = (node.getAttribute('aria-label') || node.textContent || '').trim().replace(/\s+/gu, ' ');
        const { x, y, width, height } = node.getBoundingClientRect();
        return { index: captions.findIndex((caption) => label.startsWith(caption)), x: x + width / 2, y: y + height / 2 };
      }).filter(({ index, y }) => index >= 0 && y > 0 && y < innerHeight - 80);
    }, posts.map((post) => post.caption));
    if (matches.length) return { post: posts[matches[0].index], point: matches[0] };
    await page.waitForTimeout(300);
  }
  assert.fail('No visible post caption matched the public Community response.');
}

async function assertHealthyFrame(page) {
  assert.equal(await page.getByText('An unexpected error occurred', { exact: true }).count(), 0, 'Flutter rendered its unexpected-error widget.');
}

function assertAppDocument(response) {
  assert(response?.ok() && new URL(response.url()).origin === origin, 'The app document did not load at the requested origin.');
}

async function postDetailAuthor(page, post) {
  // The phone has inline Back, the desktop shell owns its title, and the
  // author's whole row is a button. Identify the opened post in both layouts.
  await page.getByRole('button', { name: 'Back', exact: true }).first().waitFor({ state: 'visible', timeout: 12_000 });
  const target = await page.waitForFunction(({ names, caption }) => {
    const label = (node) => (node.getAttribute('aria-label') || node.textContent || '').trim();
    const groups = 'flt-semantics[role="group"]';
    for (const group of document.querySelectorAll(groups)) {
      // An opened post's own text is plain text: only the author is a button.
      const rows = [...group.querySelectorAll('flt-semantics')].filter((node) => (
        node.closest(groups) === group && !node.querySelector('flt-semantics')
      ));
      const body = rows.findIndex((node) => label(node).replace(/\s+/gu, ' ').startsWith(caption));
      if (body < 1) continue;
      const profile = rows.slice(0, body).find((node) => node.getAttribute('role') === 'button' && label(node).split('\n').some(
        (part) => names.includes(part.trim().replace(/^@/u, '').replace(/\s+/gu, ' ').toLowerCase()),
      ));
      if (profile) return profile;
    }
    return null;
  }, { names: post.authorNames.map((name) => name.toLowerCase()), caption: post.caption }, { timeout: 12_000 });
  return target.asElement();
}

async function verifyRevision(context) {
  const revision = await context.request.get(`${origin}/kubus-web-revision.txt`, { maxRedirects: 0 });
  assert.equal(revision.status(), 200, 'Could not read the deployed revision marker.');
  const servedSha = (await revision.text()).trim();
  assert(servedSha === expectedSha, 'The deployed revision differs from the requested SHA.');
  return servedSha;
}

async function runCase(browser, result) {
  const context = await browser.newContext({
    viewport: result.viewport,
    hasTouch: result.viewport.width < 600,
    reducedMotion: 'reduce',
    locale: 'en-US',
    serviceWorkers: 'block',
    httpCredentials: credentials,
  });
  try {
    result.servedRevision = await verifyRevision(context);
    await guardReads(context, result);
    const page = await context.newPage();
    const { readFeed, finishAssetReads } = observe(page, result);
    result.phase = 'fresh-community';
    assertAppDocument(await page.goto(`${origin}/community`, { waitUntil: 'domcontentloaded' }));
    await enableSemantics(page);
    const { post, point } = await chooseVisiblePost(page, readFeed);
    await assertHealthyFrame(page);
    result.completed.push(result.phase);

    result.phase = 'post-detail';
    await page.mouse.click(point.x, point.y);
    await page.waitForURL((url) => url.origin === origin && url.pathname.endsWith(`/posts/${post.id}`), { timeout: 12_000 });
    const author = await postDetailAuthor(page, post);
    await assertHealthyFrame(page);
    result.completed.push(result.phase);

    result.phase = 'author-profile';
    const box = await author.boundingBox();
    assert(box && box.y + box.height / 2 < result.viewport.height, 'The selected author target is outside the viewport.');
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
    await page.waitForURL((url) => {
      const match = url.pathname.match(/\/(?:profiles|profili)\/([^/]+)$/u);
      return url.origin === origin && match && decodeURIComponent(match[1]) === post.profileId;
    }, { timeout: 15_000 });
    await page.getByText('Follow', { exact: true }).first().waitFor({ state: 'attached', timeout: 15_000 });
    await page.waitForFunction((names) => [...document.querySelectorAll('flt-semantics')].some((node) => {
      const label = node.getAttribute('aria-label') || node.textContent || '';
      return label.split('\n').some((part) => names.includes(part.trim().replace(/^@/u, '').toLowerCase()));
    }), post.authorNames.map((name) => name.toLowerCase()), { timeout: 15_000 });
    await assertHealthyFrame(page);
    result.completed.push(result.phase);

    result.phase = 'shell-navigation';
    assertAppDocument(await page.goto(`${origin}/app`, { waitUntil: 'domcontentloaded' }));
    await enableSemantics(page);
    const navigationTarget = page.getByRole('button', { name: /^(?:Community|Connect)$/u }).first();
    const navigationBox = await navigationTarget.boundingBox({ timeout: 15_000 });
    assert(navigationBox, 'The app shell did not offer Community navigation.');
    await page.mouse.click(navigationBox.x + navigationBox.width / 2, navigationBox.y + navigationBox.height / 2);
    // Both layouts use CommunityFeedSections, which exposes selectable buttons.
    await page.getByRole('button', { name: 'Following', exact: true }).first().waitFor({ state: 'attached', timeout: 15_000 });
    await chooseVisiblePost(page, readFeed);
    assert(new URL(page.url()).origin === origin, 'Community navigation left the requested origin.');
    await assertHealthyFrame(page);
    result.completed.push(result.phase);

    result.phase = 'warm-community-reload';
    assertAppDocument(await page.goto(`${origin}/community`, { waitUntil: 'domcontentloaded' }));
    assertAppDocument(await page.reload({ waitUntil: 'domcontentloaded' }));
    await enableSemantics(page);
    await chooseVisiblePost(page, readFeed);
    await assertHealthyFrame(page);
    await finishAssetReads();
    assert(result.assetSha256['/main.dart.js'] && result.assetSha256['/flutter_bootstrap.js'], 'The Flutter entrypoint asset identity was unavailable.');
    assert(result.assetMismatches.length === 0, 'A served Flutter asset differs from the expected or first-served digest.');
    result.revisionAfterReload = await verifyRevision(context);
    result.completed.push(result.phase);
  } finally {
    // Let pending guest reads finish before closing the loopback replay context.
    if (localOrigin) await context.unrouteAll({ behavior: 'wait' });
    await context.close();
  }
}

const report = { target: localOrigin ? 'immutable artifact replay' : 'protected development site', expectedSha, expectedAssets, session: 'Flutter guest', cases: [] };
const browser = await chromium.launch();
try {
  for (const viewport of [{ width: 390, height: 844 }, { width: 1440, height: 900 }]) {
    const result = { viewport, phase: 'preflight', completed: [], feedStatuses: [], assetSha256: {}, assetMismatches: [], failedResources: [], suppressedWrites: 0 };
    report.cases.push(result);
    try {
      await runCase(browser, result);
    } catch (error) {
      // Assertion text is controlled here. Playwright errors can include the
      // app session's content, URL, and request metadata.
      result.failure = error.name === 'AssertionError' ? error.message : error.name;
      process.exitCode = 1;
    }
  }
} finally {
  await browser.close();
  await mkdir(dirname(output), { recursive: true });
  await writeFile(output, `${JSON.stringify(report, null, 2)}\n`);
  for (const result of report.cases) {
    console.log(`${result.viewport.width}×${result.viewport.height} ${result.failure ? `failed at ${result.phase}: ${result.failure}` : 'passed'}`);
  }
}
