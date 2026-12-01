'use strict';

// The backend owns the takeover CSS and placeholder markup. This gateway copy is regenerated from the same exports.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

const SEO_PROXY = path.join(__dirname, '..', 'web', 'seo-proxy.php');
const DESIGN_SHA256 = 'd1c2455665e4214a8ecfcc61ff5ea6ce919cb5411be9dff291f148f2c9172897';

const phpConstant = (source, name) => {
  const match = new RegExp(`const ${name} = ([\\s\\S]*?);\\r?\\n`).exec(source);
  assert.ok(match, `${name} exists in seo-proxy.php`);
  return [...match[1].matchAll(/'([^']*)'/g)].map((m) => m[1]).join('');
};

test('the PHP gateway pins the backend takeover CSS and placeholder markup bytes', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const css = phpConstant(php, 'KUBUS_TAKEOVER_STATUS_CSS');
  const markup = phpConstant(php, 'KUBUS_TAKEOVER_STATUS_MARKUP');
  const hash = crypto.createHash('sha256').update(`${css}\u0000${markup}`).digest('hex');
  assert.equal(hash, DESIGN_SHA256, 'run scripts/sync_takeover_status_design.mjs <backend> after backend design changes');
});

test('the shared PHP status template carries the app mark, all substitutions and Part A hooks', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const markup = phpConstant(php, 'KUBUS_TAKEOVER_STATUS_MARKUP');
  const placeholders = [...new Set([...markup.matchAll(/\{\{([^{}]+)\}\}/g)].map(([, name]) => name))].sort();
  assert.deepEqual(placeholders, ['appLabel', 'failure', 'href', 'loading', 'locale', 'message', 'opening', 'retry'].sort());
  assert.match(markup, /data-takeover-mark data-kubus-squares data-member="app" data-solid/);
  assert.match(markup, /aria-label="app.kubus"/);
  assert.match(markup, /data-opening-text="\{\{opening\}\}"/);
  assert.match(markup, /data-app-href="\{\{href\}\}"/);
  assert.match(markup, /data-kubus-takeover-refresh/);
  assert.match(markup, /data-kubus-takeover-app/);
  assert.match(markup, /role="status" aria-live="polite"/);
  assert.doesNotMatch(markup, /takeover-globe|takeover-trace|takeover-label|takeover-note/);

  const render = /function takeoverStatusMarkup[\s\S]*?\n}\n/.exec(php)?.[0];
  assert.ok(render, 'the PHP status renderer remains in place');
  assert.match(render, /defined\('KUBUS_TAKEOVER_STATUS_MARKUP'\)/);
  assert.match(render, /strtr\(KUBUS_TAKEOVER_STATUS_MARKUP/);
  for (const placeholder of placeholders) assert.ok(render.includes(`'{{${placeholder}}}'`), `PHP substitutes {{${placeholder}}}`);
  assert.match(render, /'\{\{appLabel\}\}' => \$copy\['app'\]/);
  assert.match(render, /KUBUS_TAKEOVER_GLOBE_SVG/, 'the legacy B1 status-rendering branch remains as a fallback');
});

test('the status panel reserves occupied space and lays out failure controls safely', () => {
  const css = phpConstant(fs.readFileSync(SEO_PROXY, 'utf8'), 'KUBUS_TAKEOVER_STATUS_CSS');
  assert.match(css, /position:fixed;inset:auto 0 0/);
  assert.match(css, /min-height:calc\(55px \+ env\(safe-area-inset-bottom\)\)/);
  assert.match(css, /padding-bottom:var\(--kubus-takeover-band-height,calc\(55px \+ env\(safe-area-inset-bottom\)\)\)/);
  assert.match(css, /data-state=failed.*min-height:calc\(108px \+ env\(safe-area-inset-bottom\)\)/);
  assert.match(css, /padding-bottom:var\(--kubus-takeover-band-height,calc\(180px \+ env\(safe-area-inset-bottom\)\)\)/);
  assert.match(css, /@media\(max-width:420px\)/);
  assert.match(css, /prefers-color-scheme:dark/);
  assert.doesNotMatch(css, /@keyframes/);
});

test('PHP gateway error handling remains after the generated design constants', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(php, /function gatewayLocale\(\): string/);
  assert.match(php, /function sendGatewayError\(int \$status\): void/);
});
