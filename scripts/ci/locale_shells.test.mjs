import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import test from 'node:test';
import vm from 'node:vm';

import { localeShell, localeShells } from '../deploy/locale_shells.mjs';

const root = readFileSync(resolve(import.meta.dirname, '../../web/index.html'), 'utf8');
const get = (html, re) => html.match(re)?.[1];
const alternates = (html) => Object.fromEntries([...html.matchAll(/<link rel="alternate" hreflang="([^"]+)" href="([^"]+)">/g)].map((m) => [m[1], m[2]]));
const jsonLd = (html) => JSON.parse(get(html, /<script type="application\/ld\+json">([\s\S]*?)<\/script>/));

test('root is its own canonical, x-default alternate, and carries the WebSite identity art.kubus', () => {
  assert.equal(get(root, /<link rel="canonical" href="([^"]+)">/), 'https://app.kubus.site/');
  assert.equal(get(root, /<meta property="og:url" content="([^"]+)">/), 'https://app.kubus.site/');
  assert.deepEqual(alternates(root), { en: 'https://app.kubus.site/en', sl: 'https://app.kubus.site/sl', 'x-default': 'https://app.kubus.site/' });
  const site = jsonLd(root)['@graph'].find((n) => n['@type'] === 'WebSite');
  assert.equal(site.name, 'art.kubus');
  assert.equal(site.url, 'https://app.kubus.site/');
  assert.equal(get(root, /<meta property="og:site_name" content="([^"]+)">/), 'art.kubus');
});

test('each bare locale root is self-canonical with reciprocal hreflang and its own language', () => {
  const shells = localeShells(root);
  for (const [file, locale] of [['index.en.html', 'en'], ['index.sl.html', 'sl']]) {
    const html = shells[file];
    assert.equal(get(html, /<link rel="canonical" href="([^"]+)">/), `https://app.kubus.site/${locale}`);
    assert.equal(get(html, /<meta property="og:url" content="([^"]+)">/), `https://app.kubus.site/${locale}`);
    assert.deepEqual(alternates(html), alternates(root), 'reciprocal alternates are identical on every shell');
    assert.match(html, new RegExp(`<html lang="${locale}">`));
    assert.equal(get(html, /<meta property="og:site_name" content="([^"]+)">/), 'art.kubus');
  }
});

test('the Slovenian shell has Slovenian title, description and Open Graph; the English one is unchanged text', () => {
  const sl = localeShell(root, 'sl');
  const en = localeShell(root, 'en');
  assert.match(get(sl, /<title>([^<]*)<\/title>/), /^art\.kubus — Odprti zemljevid/);
  assert.match(get(sl, /<meta name="description" content="([^"]+)">/), /^Odkrivaj javno umetnost/);
  assert.doesNotMatch(get(sl, /<meta name="description" content="([^"]+)">/), /Odkrivajte|Odkrijte/, 'the description uses the informal singular (ruling 32)');
  assert.equal(get(sl, /<meta property="og:locale" content="([^"]+)">/), 'sl_SI');
  assert.equal(get(sl, /<meta name="twitter:title" content="([^"]+)">/), get(sl, /<title>([^<]*)<\/title>/));
  assert.equal(get(en, /<title>([^<]*)<\/title>/), get(root, /<title>([^<]*)<\/title>/));
  assert.notEqual(get(sl, /<title>([^<]*)<\/title>/), get(en, /<title>([^<]*)<\/title>/));
});

// Every English sentence the root document carries as visitor-facing copy: the title, the descriptions and image alt
// texts in meta tags, and the WebSite description in the JSON-LD. The Slovene shell must carry none of them (contract 6.1).
const COPY_META = ['description', 'og:title', 'og:description', 'og:image:alt', 'twitter:title', 'twitter:description', 'twitter:image:alt'];
const englishCopy = (html) => {
  const copy = [get(html, /<title>([^<]*)<\/title>/)];
  for (const [, name, content] of html.matchAll(/<meta (?:name|property)="([^"]+)" content="([^"]*)">/g)) {
    if (COPY_META.includes(name)) copy.push(content);
  }
  for (const node of jsonLd(html)['@graph']) if (node.description) copy.push(node.description);
  return copy;
};

test('the Slovenian shell carries no English copy of the root document, JSON-LD included (contract 6.1)', () => {
  const sl = localeShell(root, 'sl');
  const english = englishCopy(root);
  assert.ok(english.length >= 9, `the root carries ${english.length} copy strings; the guard must see all of them`);
  for (const sentence of english) assert.equal(sl.includes(sentence), false, `the Slovene shell still carries: ${sentence}`);
  const site = jsonLd(sl)['@graph'].find((n) => n['@type'] === 'WebSite');
  assert.match(site.description, /^Odkrivaj javno umetnost/);
  const webSite = (html) => jsonLd(html)['@graph'].find((n) => n['@type'] === 'WebSite').description;
  assert.equal(webSite(localeShell(root, 'en')), webSite(root), 'the English shell keeps the root WebSite description');
});

test('icons, approved social image and manifest are declared on the root and inherited by the shells', () => {
  for (const html of [root, localeShell(root, 'sl')]) {
    assert.match(html, /<link rel="icon" href="\/favicon\.ico" sizes="16x16 32x32 48x48">/);
    assert.match(html, /<link rel="apple-touch-icon" href="\/apple-touch-icon\.png">/);
    assert.equal(get(html, /<meta property="og:image" content="([^"]+)">/), 'https://app.kubus.site/images/social-preview.png');
    assert.equal(get(html, /<meta property="og:image:type" content="([^"]+)">/), 'image/png');
  }
});

test('a shell derivation fails loudly when the root document changes shape', () => {
  assert.throws(() => localeShell(root.replace(/<link rel="canonical"[^>]*>/, ''), 'en'), /canonical/);
  assert.throws(() => localeShell(root.replace('<html lang="en">', '<html>'), 'sl'), /html lang/);
});

test('the Apache rules serve derived shells when present and fall back to the root document otherwise', () => {
  const htaccess = readFileSync(resolve(import.meta.dirname, '../../web/.htaccess'), 'utf8');
  assert.match(htaccess, /RewriteCond %\{DOCUMENT_ROOT\}\/index\.sl\.html -f\s+RewriteRule \^sl\/\?\$ index\.sl\.html \[L\]/);
  assert.match(htaccess, /RewriteRule \^\(\?:en\|sl\)\/\?\$ index\.html \[L\]/);
});

test('the social preview: alt text, 1280x640 PNG within the size budget, byte-identical to the branding source', () => {
  const read = (p) => readFileSync(resolve(import.meta.dirname, '../..', p));
  const served = read('web/images/social-preview.png');
  assert.ok(served.equals(read('docs/branding/social-preview.png')), 'web/images copy must be byte-identical to docs/branding');
  assert.equal(served.subarray(1, 4).toString('latin1'), 'PNG');
  assert.deepEqual([served.readUInt32BE(16), served.readUInt32BE(20)], [1280, 640]);
  assert.ok(served.length <= 450 * 1024, `preview is ${served.length} bytes; keep it small enough for crawlers`);
  const en = 'art.kubus, open-source public art map';
  const sl = 'art.kubus, odprtokodni zemljevid javne umetnosti';
  assert.equal(get(root, /<meta property="og:image:alt" content="([^"]+)">/), en);
  assert.equal(get(root, /<meta name="twitter:image:alt" content="([^"]+)">/), en);
  const slHtml = localeShell(root, 'sl');
  assert.equal(get(slHtml, /<meta property="og:image:alt" content="([^"]+)">/), sl);
  assert.equal(get(slHtml, /<meta name="twitter:image:alt" content="([^"]+)">/), sl);
  assert.equal(get(root, /<meta property="og:image:width" content="([^"]+)">/), '1280');
  assert.equal(get(root, /<meta property="og:image:height" content="([^"]+)">/), '640');
});

const navLinks = (html) => {
  const nav = get(html, /(<nav id="kubus-home-links"[\s\S]*?<\/nav>)/);
  assert.ok(nav, 'the shell carries the home links nav');
  return [...nav.matchAll(/<a href="([^"]+)">([^<]+)<\/a>/g)].map((m) => ({ href: m[1], label: m[2] }));
};

// The six hub links of contract 2.1 (ruling 24: Cities is not held out). Each shell carries all six, in order.
test('the shell home links are real anchors to the live hubs, English on / and /en and Slovene on /sl', () => {
  const en = ['/en/artworks', '/en/artists', '/en/institutions', '/en/cities', '/en/events', '/en/map'];
  const sl = ['/sl/umetnine', '/sl/umetniki', '/sl/institucije', '/sl/mesta', '/sl/dogodki', '/sl/zemljevid'];
  assert.deepEqual(navLinks(root).map((l) => l.href), en);
  assert.deepEqual(navLinks(localeShells(root)['index.en.html']).map((l) => l.href), en);
  const slLinks = navLinks(localeShell(root, 'sl'));
  assert.deepEqual(slLinks.map((l) => l.href), sl);
  assert.deepEqual(slLinks.map((l) => l.label), ['Umetnine', 'Umetniki', 'Institucije', 'Mesta', 'Dogodki', 'Zemljevid']);
  assert.match(localeShell(root, 'sl'), /<nav id="kubus-home-links" class="kubus-home-links" aria-label="Glavna navigacija">/);
  assert.doesNotMatch(localeShell(root, 'sl'), /aria-label="Main"|>Artworks<|>Institutions<|>Events<|>Cities<|>Map</);
});

test('every shell links to the Cities hub: /en/cities on English shells, /sl/mesta on Slovene (contract 2.1, ruling 24)', () => {
  for (const html of [root, localeShells(root)['index.en.html']]) {
    assert.equal(navLinks(html).filter((l) => l.href === '/en/cities').length, 1);
  }
  assert.equal(navLinks(localeShell(root, 'sl')).filter((l) => l.href === '/sl/mesta').length, 1);
});

test('a shell without its home links nav fails the Slovene derivation loudly', () => {
  assert.throws(() => localeShell(root.replace(/<nav id="kubus-home-links"[\s\S]*?<\/nav>/, ''), 'sl'), /home links nav/);
});

// Runs the splash script of the shell (the inline script of web/index.html) against a small DOM stub. The script
// runs as the page would: its <head> part sees the pathname, and the listener for the first frame is captured.
function runShellScript(pathname, { search = '', stored = null } = {}) {
  const splashScript = get(root, /<script id="splash-screen-script">([\s\S]*?)<\/script>/);
  assert.ok(splashScript, 'the shell carries the splash script');
  const listeners = {};
  const removed = [];
  const attributes = new Map();
  const documentElement = {
    setAttribute: (name, value) => attributes.set(name, value),
    getAttribute: (name) => attributes.get(name) ?? null,
  };
  const element = (id) => (['splash', 'splash-branding', 'kubus-home-links'].includes(id) ? { remove: () => removed.push(id) } : null);
  // The head: each meta element the script may set is a stub that records its content under its selector.
  const meta = {};
  const metaElement = (selector) => ({ setAttribute: (name, value) => { meta[selector] = value; } });
  const jsonLdBlocks = [...root.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)]
    .map((match) => ({ textContent: match[1] }));
  const document = {
    documentElement,
    body: { style: {} },
    getElementById: element,
    querySelector: metaElement,
    querySelectorAll: (selector) => (selector === 'script[type="application/ld+json"]' ? jsonLdBlocks : []),
  };
  const context = {
    window: {
      location: { pathname, search },
      addEventListener: (type, listener) => { listeners[type] = listener; },
      localStorage: { getItem: (key) => (key === 'flutter.selected_language' ? stored : null) },
    },
    document,
  };
  vm.runInNewContext(splashScript, context);
  return {
    attributes,
    firstFrame: () => listeners['flutter-first-frame']?.(),
    removed,
    head: { title: document.title, meta, jsonLd: jsonLdBlocks.map((block) => block.textContent) },
  };
}

test('the home links show on the home routes and are marked off on every other shell route before first paint', () => {
  for (const home of ['/', '/en', '/en/', '/sl', '/sl/']) {
    assert.equal(runShellScript(home).attributes.has('data-kubus-app-route'), false, `${home} keeps the hub links`);
  }
  for (const app of ['/map', '/en/map', '/sl/zemljevid', '/en/artworks/0e8c3a52-0000-4000-8000-000000000000', '/sl/mesta']) {
    assert.equal(runShellScript(app).attributes.get('data-kubus-app-route'), '', `${app} hides the English hub links`);
  }
  // The rule that hides them is on the page, with a specificity above the nav's own display rule.
  assert.match(root, /html\[data-kubus-app-route\] \.kubus-home-links \{ display: none; \}/);
});

// The language of the shell, as the app resolves it: the /en or /sl prefix, then the lang or locale query, then the
// stored choice. The root shell follows the stored choice; the English root stays English.
test('each shell sets its language before first paint: the path prefix, then ?lang=, then the stored choice', () => {
  const lang = (pathname, options) => runShellScript(pathname, options).attributes.get('lang');
  assert.equal(lang('/en'), 'en');
  assert.equal(lang('/sl'), 'sl');
  assert.equal(lang('/en', { search: '?lang=sl' }), 'en', 'the path prefix wins over the query');
  assert.equal(lang('/', { search: '?lang=sl' }), 'sl');
  assert.equal(lang('/', { search: '?locale=sl' }), 'sl');
  assert.equal(lang('/', { search: '?lang=en', stored: '"sl"' }), 'en', 'the query wins over the stored choice');
  assert.equal(lang('/', { stored: '"sl"' }), 'sl', 'a stored Slovene choice reaches the root shell');
  assert.equal(lang('/', { stored: 'sl' }), 'sl', 'the stored value may be unquoted');
  assert.equal(lang('/', { search: '?lang=de' }), 'en', 'an unsupported query is ignored');
  assert.equal(lang('/'), 'en');
});

// The root shell has the English hub links in its markup and the Slovene set in a template. The script after the nav
// swaps them when the shell is Slovene, before the first frame (contract 6.1; the root is a Flutter shell, not a shell
// that the generator derives).
function runHubNavScript(lang, { englishNav = true } = {}) {
  const script = [...root.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]).find((s) => s.includes('kubus-home-links-sl'));
  assert.ok(script, 'the root shell carries the Slovene hub links script');
  const template = get(root, /<template id="kubus-home-links-sl">([\s\S]*?)<\/template>/);
  const slNav = { id: '', links: [...template.matchAll(/<a href="([^"]+)">([^<]+)<\/a>/g)].map((m) => ({ href: m[1], label: m[2] })) };
  let replaced = null;
  const nav = {
    id: 'kubus-home-links',
    querySelector: (selector) => (englishNav && selector === 'a[href="/en/artworks"]' ? {} : null),
    replaceWith: (node) => { replaced = node; },
  };
  const context = {
    document: {
      documentElement: { getAttribute: (name) => (name === 'lang' ? lang : null) },
      getElementById: (id) => {
        if (id === 'kubus-home-links') return nav;
        if (id === 'kubus-home-links-sl') return { content: { firstElementChild: { cloneNode: () => ({ ...slNav }) } } };
        return null;
      },
    },
  };
  vm.runInNewContext(script, context);
  return replaced;
}

test('a Slovene root shell shows the Slovene hub links before first paint; English and Slovene shells keep theirs', () => {
  const replaced = runHubNavScript('sl');
  assert.equal(replaced?.id, 'kubus-home-links', 'the swapped nav keeps the id the splash removal uses');
  assert.deepEqual(replaced.links.map((l) => l.href), ['/sl/umetnine', '/sl/umetniki', '/sl/institucije', '/sl/mesta', '/sl/dogodki', '/sl/zemljevid']);
  assert.deepEqual(replaced.links.map((l) => l.label), ['Umetnine', 'Umetniki', 'Institucije', 'Mesta', 'Dogodki', 'Zemljevid']);
  assert.equal(runHubNavScript('en'), null, 'the English root is not touched');
  assert.equal(runHubNavScript('sl', { englishNav: false }), null, 'a /sl shell, already Slovene, is not touched');
});

test('the Slovene hub links in the root template are the links of the generated Slovene shell', () => {
  const template = get(root, /<template id="kubus-home-links-sl">([\s\S]*?)<\/template>/);
  const fromTemplate = [...template.matchAll(/<a href="([^"]+)">([^<]+)<\/a>/g)].map((m) => [m[1], m[2]]);
  assert.deepEqual(fromTemplate, navLinks(localeShell(root, 'sl')).map((l) => [l.href, l.label]));
  assert.match(template, /<nav class="kubus-home-links" aria-label="Glavna navigacija">/);
});

test('the home links leave with the splash after the first Flutter frame', () => {
  const shell = runShellScript('/en');
  assert.deepEqual(shell.removed, [], 'nothing is removed before the first frame');
  shell.firstFrame();
  assert.deepEqual(shell.removed.sort(), ['kubus-home-links', 'splash', 'splash-branding'].sort());
});

test('the server-rendered Slovene copy calls to action in the informal singular (ruling 32)', () => {
  const formal = /\b(Poskusite|Odkrivajte|Poglejte|Preverite|Odprite|Pridite|Oglejte|Izberite|Kliknite|Obiščite|Preberite|Vnesite|Raziščite|Poiščite|Pojdite|Sledite)\b/;
  for (const file of ['web/seo-proxy.php', 'web/public_flutter_takeover.js', 'scripts/deploy/locale_shells.mjs']) {
    assert.doesNotMatch(readFileSync(resolve(import.meta.dirname, '../..', file), 'utf8'), formal, file);
  }
});

test('a Slovene root shell gives its head the Slovene copy of the /sl shell, so the language it declares is the language of its head', () => {
  const slShell = localeShell(root, 'sl');
  const slRoot = runShellScript('/', { search: '?lang=sl' });
  assert.equal(slRoot.attributes.get('lang'), 'sl');
  assert.equal(slRoot.head.title, get(slShell, /<title>([^<]*)<\/title>/), 'the title is the copy of the /sl shell');
  // Every meta tag that the /sl shell words differently from the root is read from the two documents, not listed here,
  // so a localised tag that the head script leaves out fails this test (the og:locale gap of 0.8.8.1 review round 11).
  // og:url is the one exception: it is the address of the page, and the root stays its own canonical (the first test
  // of this file pins that), so the root keeps its own og:url.
  const localised = [...slShell.matchAll(/<meta (name|property)="([^"]+)" content="([^"]*)">/g)]
    .filter(([, attribute, name, content]) => name !== 'og:url')
    .filter(([, attribute, name, content]) => get(root, new RegExp(`<meta ${attribute}="${name}" content="([^"]*)">`)) !== content);
  assert.ok(localised.length >= 9, `the /sl shell words ${localised.length} meta tags differently from the root; expected at least 9`);
  for (const [, attribute, name, content] of localised) {
    assert.equal(slRoot.head.meta[`meta[${attribute}="${name}"]`], content, `${name} is the copy of the /sl shell`);
  }
  assert.equal(slRoot.head.meta['meta[property="og:locale"]'], 'sl_SI', 'og:locale declares the language of the head');
  assert.equal(slRoot.head.meta['meta[property="og:locale:alternate"]'], 'en_US', 'og:locale:alternate names the English alternate');
  const webSite = slRoot.head.jsonLd.find((block) => block.includes('"@type": "WebSite"'));
  assert.equal(
    get(webSite, /"description": "([^"]*)"/),
    get(slShell, /"@type": "WebSite"[\s\S]*?"description": "([^"]*)"/),
    'the WebSite description in the structured data is the copy of the /sl shell',
  );
  // The English root and the /sl shell keep their own head: the script changes nothing for English.
  const enRoot = runShellScript('/');
  assert.equal(enRoot.attributes.get('lang'), 'en');
  assert.equal(enRoot.head.title, undefined);
  assert.deepEqual(enRoot.head.meta, {});
});
