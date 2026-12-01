// Regenerates the static not-found documents (web/404.html for English, web/404.sl.html for Slovene) and the snapshot of
// the shell they share (scripts/qa/fixtures/public_shell.json) from the backend's shell: src/services/publicSiteHeader.js
// (the header, the footer and the stylesheet), and the modules it reads for its copy and its font faces,
// src/services/publicLocaleStrings.js and src/services/seoBrandFonts.js. The snapshot records the hash of each of the
// three, so a change to any of them is visible in the snapshot's diff (contract 0.8.8.1 part 1, sections 1.1 to 1.5, 5.2).
// Apache serves these documents without Node, so they are written out here and checked by the runtime contract test.
//
// The hash of each source is taken over its LF form (scripts/qa/shell_source_digest.mjs), so a CRLF checkout of the
// backend, the one this worktree has on Windows, writes the same snapshot as an LF checkout.
//
//   node scripts/sync_public_shell.mjs <path to art.kubus-backend>
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sourceDigest } from './qa/shell_source_digest.mjs';

if (!process.argv[2]) {
  console.error('usage: node scripts/sync_public_shell.mjs <path to art.kubus-backend>');
  process.exit(2);
}

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const backend = resolve(process.argv[2]);
const sourcePaths = [
  'src/services/publicSiteHeader.js',
  'src/services/publicLocaleStrings.js',
  'src/services/seoBrandFonts.js',
];
const sourcePath = resolve(backend, sourcePaths[0]);
// The header reads its app address from the environment; the snapshot is made with the production default.
delete process.env.SEO_PUBLIC_BASE_URL;
const require = createRequire(import.meta.url);
const shell = require(sourcePath);
const { t } = require(resolve(backend, 'src/services/publicLocaleStrings.js'));

const esc = (value) => String(value == null ? '' : value)
  .replace(/&/g, '&amp;')
  .replace(/</g, '&lt;')
  .replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');

// Ruling 56: the static not-found documents keep their bytes in part A. The opening-state rule of ruling 61 styles a takeover
// control, and a static not-found page has none, so the rule is left out of these documents and out of the snapshot that
// describes them. It must be present once in the backend shell, or the sync refuses to run (a changed rule is not silently kept).
const TAKEOVER_ONLY_CSS = '.kubus-open[data-state="opening"]{color:var(--muted)}';
const backendShellCss = `${shell.SHELL_FONT_FACE_CSS}${shell.PUBLIC_SHELL_CSS}`;
// The backend shell historically applies weight 800 to the whole brand, which also bolds the upright “art.” prefix.
// Normalize only that declaration in this generated static copy; <strong><em>kubus</em></strong> retains its own weight.
const brandWeightRule = '.kubus-brand{font-size:21px;font-weight:800;line-height:1.2}';
if (backendShellCss.split(brandWeightRule).length !== 2) {
  throw new Error('the backend brand rule changed; review the static wordmark normalization');
}
const shellCss = backendShellCss.replace(brandWeightRule, '.kubus-brand{font-size:21px;font-weight:400;line-height:1.2}');
if (shellCss.split(`${TAKEOVER_ONLY_CSS}\n`).length !== 2) {
  throw new Error(`the backend shell must carry the takeover-only rule once: ${TAKEOVER_ONLY_CSS}`);
}
const css = shellCss.replace(`${TAKEOVER_ONLY_CSS}\n`, '');
const sources = sourcePaths.map((path) => ({
  path,
  sha256: sourceDigest(readFileSync(resolve(backend, path))),
}));

/** One locale's not-found document: the shell of 1 with the owner's copy (contract 5.1 and 5.2). */
function notFoundDocument(lang) {
  const skip = `<a class="skip" href="#content">${shell.visibleHtml(t(lang, 'skip'))}</a>`;
  const header = shell.renderSiteHeader(lang);
  const footer = shell.renderSiteFooter(lang);
  const artworksPath = lang === 'sl' ? '/sl/umetnine' : '/en/artworks';
  const museumsPath = lang === 'sl' ? '/sl/institucije' : '/en/institutions';
  const actions = [
    [shell.appMapHref(lang), t(lang, 'open.art_map')],
    [artworksPath, t(lang, 'browse.artworks')],
    [museumsPath, t(lang, 'browse.museums')],
  ].map(([href, label]) => `<li><a class="button" href="${esc(href)}">${shell.visibleHtml(label)}</a></li>`).join('');
  const title = `${t(lang, 'gone.title')} | art.kubus`;
  const html = [
    '<!doctype html>',
    `<html lang="${lang}">`,
    '<head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width,initial-scale=1">',
    '<meta name="robots" content="noindex, follow">',
    `<title>${esc(title)}</title>`,
    `<style>${css}</style>`,
    '</head>',
    '<body>',
    `<div data-nosnippet style="display:contents">${skip}`,
    header,
    '</div>',
    '<main id="content" class="status">',
    `<h1>${t(lang, 'gone.heading')}</h1>`,
    `<p class="lead">${shell.visibleHtml(t(lang, 'gone.line'))}</p>`,
    `<ul class="actions">${actions}</ul>`,
    '</main>',
    footer,
    '</body>',
    '</html>',
    '',
  ].join('\n');
  return { html, skip, header, footer };
}

const en = notFoundDocument('en');
const sl = notFoundDocument('sl');

writeFileSync(resolve(root, 'web', '404.html'), en.html);
writeFileSync(resolve(root, 'web', '404.sl.html'), sl.html);

const snapshot = {
  generatedBy: 'scripts/sync_public_shell.mjs',
  sources,
  css,
  locales: {
    en: { skip: en.skip, header: en.header, footer: en.footer },
    sl: { skip: sl.skip, header: sl.header, footer: sl.footer },
  },
};
mkdirSync(resolve(root, 'scripts', 'qa', 'fixtures'), { recursive: true });
writeFileSync(resolve(root, 'scripts', 'qa', 'fixtures', 'public_shell.json'), `${JSON.stringify(snapshot, null, 2)}\n`);

for (const { path, sha256 } of sources) console.log(`shell source ${path} sha256 ${sha256}`);
console.log('wrote web/404.html, web/404.sl.html, scripts/qa/fixtures/public_shell.json');
