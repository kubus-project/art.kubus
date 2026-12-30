#!/usr/bin/env node
// Apache rewrite contract for web/.htaccess.
//
// Runs against a real Apache serving web/ with AllowOverride All. mod_rewrite
// behaviour cannot be inferred by reading the file: rule order, [L] termination
// and the bare-locale-versus-deeper-path split all interact, and only execution
// proves the routing is right.
//
// Architecture: /, /en, /sl and /app boot the Flutter application directly (the
// app shell is served from index.html and stays indexable). Deeper localized
// public routes (/en/artworks/:id, /sl/umetnine/:id) hand off to the SEO
// renderer via seo-proxy.php and must NOT leak the app shell. Unknown paths are
// real 404s.
//
// PHP is not required: every assertion here concerns static routing decided
// before (or at) the seo-proxy.php handoff. Without a PHP module Apache serves
// the raw seo-proxy.php file, which is enough to prove the deeper localized
// routes are rewritten away from the app shell.
//
// Usage: KUBUS_BASE=http://localhost:8081 node scripts/qa/web_routing_contract.mjs

import { readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const BASE = (process.env.KUBUS_BASE ?? 'http://localhost:8081').replace(/\/+$/, '');
const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const routeManifest = JSON.parse(await readFile(
  resolve(repoRoot, 'web', 'web_interactive_routes.json'),
  'utf8',
));
// index.html (the Flutter shell) opens with the HTML doctype; seo-proxy.php opens
// with `<?php`. These two markers, not the presence of "flutter_bootstrap.js"
// (which the gateway's own source references), are what reliably distinguish the
// two rewrite targets when Apache serves the raw .php file with no PHP module.
const APP_SHELL_DOCTYPE = /^\s*<!doctype html/i;
const GATEWAY_SOURCE = /^\s*<\?php/;

const results = [];
function record(name, ok, detail) {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}\n      ${detail}`);
}

async function fetchManual(path) {
  const res = await fetch(`${BASE}${path}`, { redirect: 'manual' });
  return { status: res.status, text: await res.text() };
}

async function expectAppShell(path) {
  const { status, text } = await fetchManual(path);
  const ok = status === 200 && APP_SHELL_DOCTYPE.test(text);
  record(`${path} boots the app shell`, ok, `${status} doctype=${APP_SHELL_DOCTYPE.test(text)} (expected 200 + index.html doctype)`);
}

async function expectGatewayHandoff(path) {
  const { status, text } = await fetchManual(path);
  // The deeper localized route must route to seo-proxy.php, NOT index.html. With
  // no PHP module the gateway source is served verbatim, so its `<?php` opener
  // (and the absence of the shell doctype) proves the rewrite target.
  const ok = status === 200 && GATEWAY_SOURCE.test(text) && !APP_SHELL_DOCTYPE.test(text);
  record(`${path} hands off to the SEO renderer`, ok, `${status} gateway=${GATEWAY_SOURCE.test(text)} shell=${APP_SHELL_DOCTYPE.test(text)} (expected 200 + gateway source)`);
}

async function expectStatus(path, expected) {
  const { status } = await fetchManual(path);
  record(`${path}`, status === expected, `${status} (expected ${expected})`);
}

// A static not-found answer is a real 404 with the headers of contract 5.5: it is never cached and never indexed.
// The document's language is part of the answer: Slovene route names get the Slovene copy without JavaScript (contract 6.1).
async function expectNotFound(path, lang = 'en') {
  const res = await fetch(`${BASE}${path}`, { redirect: 'manual' });
  const text = await res.text();
  const cacheControl = res.headers.get('cache-control');
  const robots = res.headers.get('x-robots-tag');
  const documentLang = /<html lang="([a-z]+)"/.exec(text)?.[1] ?? null;
  const ok = res.status === 404 && cacheControl === 'no-store' && robots === 'noindex, follow' && documentLang === lang;
  record(`${path} is a 404 that is never cached or indexed`, ok,
    `${res.status} cache-control=${cacheControl} x-robots-tag=${robots} lang=${documentLang} (expected 404 no-store, noindex, follow, lang=${lang})`);
}

async function expectRedirect(path, expectedStatus, expectedLocation) {
  const res = await fetch(`${BASE}${path}`, { redirect: 'manual' });
  const rawLocation = res.headers.get('location');
  const location = rawLocation === null ? null : new URL(rawLocation, `${BASE}/`).pathname;
  const ok = res.status === expectedStatus && location === expectedLocation;
  record(`${path} redirects canonically`, ok, `${res.status} ${location ?? '<no location>'} (expected ${expectedStatus} ${expectedLocation})`);
}

console.log(`web/.htaccess routing contract against ${BASE}\n`);

// --- Complete canonical interactive route surface ---------------------------
// The same manifest generates Apache's finite allowlist. Iterating it here
// proves the complete contract through real mod_rewrite rather than merely
// comparing regex strings.
for (const route of routeManifest.routes) {
  await expectAppShell(route.testUrl);
}
await expectNotFound('/support/not-a-route');

// Locale/tracking query parameters enter the app rather than redirecting: the
// launch locale is resolved inside the app and the query survives untouched.
await expectAppShell('/?lang=sl');
await expectAppShell('/?lang=en');
await expectAppShell('/?locale=en');
await expectAppShell('/?utm_source=test');
await expectAppShell('/?lang=sl&utm_source=test');

// --- Deeper localized public routes stay server-rendered --------------------
// These are owned by the SEO renderer (seo-proxy.php); they must not degrade
// into the app shell. The renderer decides eligibility and real 404s at runtime.
await expectGatewayHandoff('/en/artworks/contract-probe');
await expectGatewayHandoff('/sl/umetnine/contract-probe');
// Institution pages (own canonical per locale) are renderer-owned too, never the app shell.
await expectGatewayHandoff('/en/institutions/contract-probe');
await expectGatewayHandoff('/sl/institucije/contract-probe');

// Compact and long-form entity aliases remain renderer-owned. The PHP-less CI
// container proves the handoff target; production contract tests prove the
// renderer's canonical redirect and semantic response.
await expectGatewayHandoff('/a/contract-probe');
await expectGatewayHandoff('/i/contract-probe');
await expectGatewayHandoff('/artworks/contract-probe');

// The oldest marker query alias remains a one-hop locale-aware redirect.
await expectRedirect('/map?marker=contract-probe', 308, '/en/map/contract-probe');

// Old short record addresses inside the app namespace leave for their public page; the long ones, which the public
// pages' "Open in art.kubus" control uses, still open the app.
await expectRedirect('/app/en/a/contract-probe', 301, '/en/artworks/contract-probe');
await expectRedirect('/app/sl/a/contract-probe', 301, '/sl/umetnine/contract-probe');
await expectRedirect('/app/en/m/contract-probe', 301, '/en/map/contract-probe');
await expectRedirect('/app/sl/m/contract-probe', 301, '/sl/zemljevid/contract-probe');
await expectRedirect('/app/a/contract-probe', 301, '/a/contract-probe');
await expectAppShell('/app/en/artworks/contract-probe');
await expectAppShell('/app/sl/umetnine/contract-probe');

// --- Digital Asset Links ------------------------------------------------------
// Android verifies App Links against this exact path. It must be a real static
// file: 200, JSON, no redirect, and never the Flutter shell or the 404 document.
{
  const res = await fetch(`${BASE}/.well-known/assetlinks.json`, { redirect: 'manual' });
  const body = await res.text();
  let statements = null;
  try { statements = JSON.parse(body); } catch { /* reported below */ }
  const ok = res.status === 200
    && (res.headers.get('content-type') ?? '').startsWith('application/json')
    && Array.isArray(statements)
    && statements.some((s) => s?.target?.package_name === 'com.art.kubus'
      && (s.relation ?? []).includes('delegate_permission/common.handle_all_urls'));
  record('/.well-known/assetlinks.json is served as JSON', ok,
    `${res.status} ${res.headers.get('content-type')} (expected 200 application/json with com.art.kubus)`);
}

// --- Honest failure behaviour -----------------------------------------------
// Unknown paths are real 404s, never an indexable Flutter shell.
await expectNotFound('/__unknown-routing-probe');
await expectNotFound('/does/not/exist');
await expectGatewayHandoff('/en/__unknown-routing-probe');
await expectGatewayHandoff('/sl/__unknown-routing-probe');
await expectNotFound('/missing-runtime.js.map');
// Slovene route names the renderer does not own answer the Slovene not-found copy, still as a 404 (contract 6.1).
await expectNotFound('/umetnine/contract-probe', 'sl');
await expectNotFound('/institucije/contract-probe', 'sl');
for (const segment of ['profili', 'razstave', 'objave', 'zbirke', 'zbirateljski-predmeti']) {
  await expectNotFound(`/${segment}/contract-probe`, 'sl');
}

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} checks passed.`);
if (failed.length > 0) {
  console.log('\nFailed checks:');
  for (const f of failed) console.log(`  - ${f.name}: ${f.detail}`);
  process.exit(1);
}
