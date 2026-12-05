// Regenerates the WORLD HANDOFF design constants in web/seo-proxy.php from the backend's
// src/services/takeoverStatusDesign.js (the source of truth), so the two cannot drift.
//
//   node scripts/sync_takeover_status_design.mjs <path to art.kubus-backend>
//
// test/takeover_status_design_parity.test.js pins the same SHA-256 the backend test pins.
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const backend = resolve(process.argv[2] ?? '');
if (!process.argv[2]) {
  console.error('usage: node scripts/sync_takeover_status_design.mjs <path to art.kubus-backend>');
  process.exit(2);
}
const design = createRequire(import.meta.url)(resolve(backend, 'src/services/takeoverStatusDesign.js'));
const legacyDesignText = [...design.TAKEOVER_STATUS_CSS_RULES, design.GLOBE_SVG].filter((text) => typeof text === 'string');
const statusTemplate = design.TAKEOVER_STATUS_MARKUP;
if (statusTemplate !== undefined) {
  if (typeof statusTemplate !== 'string') throw new Error('TAKEOVER_STATUS_MARKUP must be a string');
  const allowed = new Set(['locale', 'loading', 'failure', 'retry', 'opening', 'href', 'message', 'appLabel']);
  const placeholders = [...statusTemplate.matchAll(/\{\{([^{}]+)\}\}/g)].map(([, name]) => name);
  const unknown = [...new Set(placeholders.filter((name) => !allowed.has(name)))];
  if (unknown.length) throw new Error(`unknown takeover status placeholders: ${unknown.join(', ')}`);
  for (const required of allowed) {
    if (!placeholders.includes(required)) throw new Error(`TAKEOVER_STATUS_MARKUP is missing {{${required}}}`);
  }
  const withoutPlaceholders = statusTemplate.replace(/\{\{[^{}]+\}\}/g, '');
  if (withoutPlaceholders.includes('{{') || withoutPlaceholders.includes('}}')) {
    throw new Error('TAKEOVER_STATUS_MARKUP contains a malformed placeholder');
  }
}
for (const text of [...legacyDesignText, ...(statusTemplate ? [statusTemplate] : [])]) {
  if (text.includes("'") || text.includes(String.fromCharCode(92))) throw new Error('design text must not contain a quote or backslash (PHP single-quoted literal)');
}

const file = resolve(root, 'web/seo-proxy.php');
const php = readFileSync(file, 'utf8');
const nl = php.includes('\r\n') ? '\r\n' : '\n';
const start = php.indexOf('// The WORLD HANDOFF section design.');
const fallback = php.indexOf("// Tokens are the site's custom properties");
const from = start >= 0 ? start : fallback;
// The replaced range ends with the globe constant's line and nothing after it: the code that follows (the gateway's
// locale helper, sendGatewayError, ...) is not design and must survive the sync.
const globeAt = from >= 0 ? php.indexOf('const KUBUS_TAKEOVER_GLOBE_SVG = ', from) : -1;
const globeLineEnd = globeAt >= 0 ? php.indexOf(nl, globeAt) : -1;
const markupAt = from >= 0 ? php.indexOf('const KUBUS_TAKEOVER_STATUS_MARKUP = ', from) : -1;
const markupLineEnd = markupAt >= 0 ? php.indexOf(nl, markupAt) : -1;
if (from < 0 || (globeLineEnd < 0 && markupLineEnd < 0)) throw new Error('design markers not found in seo-proxy.php');
const to = Math.max(globeLineEnd >= 0 ? globeLineEnd + nl.length : 0, markupLineEnd >= 0 ? markupLineEnd + nl.length : 0);
const block = [
  "// The WORLD HANDOFF section design. A byte-identical copy of the backend's takeoverStatusDesign.js (both repositories pin the same hash in a test);",
  "// section-local tokens fall back to the document's own tokens, so it stays legible on a page without them.",
  `const KUBUS_TAKEOVER_STATUS_CSS = '${design.TAKEOVER_STATUS_CSS_RULES.join(`'${nl}    . '`)}';`,
];
if (typeof design.GLOBE_SVG === 'string') block.push('', `const KUBUS_TAKEOVER_GLOBE_SVG = '${design.GLOBE_SVG}';`);
if (statusTemplate) block.push('', `const KUBUS_TAKEOVER_STATUS_MARKUP = '${statusTemplate}';`);
block.push('');
const generatedBlock = block.join(nl);
writeFileSync(file, php.slice(0, from) + generatedBlock + php.slice(to));
console.log('seo-proxy.php design constants synced');
