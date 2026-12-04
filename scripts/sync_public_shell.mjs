// Regenerates static not-found documents and the shell snapshot by calling the backend's renderNotFound(). This keeps
// the same public head, square mark, header, footer, links and copy as its 404/gone response.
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
  'src/services/seoPublicPagesService.js',
  'src/services/publicSiteHeader.js',
  'src/services/publicLocaleStrings.js',
  'src/services/seoBrandFonts.js',
  'src/services/publicFamilyMarks.generated.json',
];
// The backend shell reads its app address from the environment; the snapshot uses the production default.
delete process.env.SEO_PUBLIC_BASE_URL;
const require = createRequire(import.meta.url);
const renderNotFound = require(resolve(backend, 'src/services/seoPublicPagesService.js')).renderNotFound;
if (typeof renderNotFound !== 'function') throw new Error('backend must export renderNotFound(locale)');

// Ruling 56: the static not-found documents keep their bytes in part A. The opening-state rule of ruling 61 styles a takeover
// control, and a static not-found page has none, so the rule is left out of these documents and out of the snapshot that
// describes them. It must be present once in the backend shell, or the sync refuses to run (a changed rule is not silently kept).
const TAKEOVER_ONLY_CSS = '.kubus-open[data-state="opening"]{color:var(--muted)}';
const sources = sourcePaths.map((path) => ({
  path,
  sha256: sourceDigest(readFileSync(resolve(backend, path))),
}));

/** Use the backend's actual not-found response, then remove the one takeover-only style rule (ruling 56). */
function notFoundDocument(lang) {
  const generated = renderNotFound(lang).replace(/[\t ]+$/gm, '');
  const styleMatch = generated.match(/<style>([\s\S]*?)<\/style>/);
  const skipMatch = generated.match(/<a class="skip" href="#content">[\s\S]*?<\/a>/);
  const headerMatch = generated.match(/<header class="kubus-header"[\s\S]*?<\/header>/);
  const footerMatch = generated.match(/<footer class="kubus-footer"[\s\S]*?<\/footer>/);
  if (!styleMatch || !skipMatch || !headerMatch || !footerMatch) {
    throw new Error(`backend renderNotFound(${lang}) omitted the public head, skip link, header, or footer`);
  }
  const css = styleMatch[1];
  if (css.split(TAKEOVER_ONLY_CSS).length !== 2) {
    throw new Error(`backend not-found shell must carry the takeover-only rule once: ${TAKEOVER_ONLY_CSS}`);
  }
  const staticCss = css.replace(TAKEOVER_ONLY_CSS, '');
  const html = generated.replace(styleMatch[0], `<style>${staticCss}</style>`);
  return { html, skip: skipMatch[0], header: headerMatch[0], footer: footerMatch[0], css: staticCss };
}

const en = notFoundDocument('en');
const sl = notFoundDocument('sl');

writeFileSync(resolve(root, 'web', '404.html'), en.html);
writeFileSync(resolve(root, 'web', '404.sl.html'), sl.html);

const snapshot = {
  generatedBy: 'scripts/sync_public_shell.mjs',
  sources,
  css: en.css,
  locales: {
    en: { skip: en.skip, header: en.header, footer: en.footer },
    sl: { skip: sl.skip, header: sl.header, footer: sl.footer },
  },
};
mkdirSync(resolve(root, 'scripts', 'qa', 'fixtures'), { recursive: true });
writeFileSync(resolve(root, 'scripts', 'qa', 'fixtures', 'public_shell.json'), `${JSON.stringify(snapshot, null, 2)}\n`);

for (const { path, sha256 } of sources) console.log(`shell source ${path} sha256 ${sha256}`);
console.log('wrote web/404.html, web/404.sl.html, scripts/qa/fixtures/public_shell.json');
