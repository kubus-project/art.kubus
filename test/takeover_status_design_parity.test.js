'use strict';

// The WORLD HANDOFF design lives in the backend (src/services/takeoverStatusDesign.js) and is copied,
// byte for byte, into web/seo-proxy.php by scripts/sync_takeover_status_design.mjs. The backend test pins the
// same SHA-256, so a change to one side without the other fails CI on whichever repository is behind.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

const SEO_PROXY = path.join(__dirname, '..', 'web', 'seo-proxy.php');
// The backend's committed takeoverStatusDesign.js (its own test pins the same value). It still has position:relative
// and the old token fallbacks; contract 7.4 and 1.6 change them in the backend, and then both pins move together.
const DESIGN_SHA256 = 'cc9979fc14063256eda117691b6d8f0ca56d4d55ac4fcb1aff07c94189b131f0';

// A PHP constant defined as concatenated single-quoted literals (no escapes: the sync script refuses quotes and backslashes).
const phpConstant = (source, name) => {
  const match = new RegExp(`const ${name} = ([\\s\\S]*?);\\r?\\n`).exec(source);
  assert.ok(match, `${name} exists in seo-proxy.php`);
  return [...match[1].matchAll(/'([^']*)'/g)].map((m) => m[1]).join('');
};

test('the PHP gateway carries the pinned WORLD HANDOFF design, byte for byte', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const css = phpConstant(php, 'KUBUS_TAKEOVER_STATUS_CSS');
  const svg = phpConstant(php, 'KUBUS_TAKEOVER_GLOBE_SVG');
  const hash = crypto.createHash('sha256').update(`${css}\u0000${svg}`).digest('hex');
  assert.equal(hash, DESIGN_SHA256, 'run scripts/sync_takeover_status_design.mjs <backend> and update both pinned hashes');
});

test('the PHP gateway section carries the same structure as the backend section, without the label or note', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  for (const copy of [
    'Preparing the full interactive experience.',
    'Pripravljamo celotno interaktivno izkušnjo.',
  ]) {
    assert.ok(php.includes(copy), `gateway has ${copy}`);
  }
  assert.doesNotMatch(php, /THE WORLD IS OPENING|SVET UMETNOSTI SE ODPIRA/, 'the uppercase label copy is gone (contract 1.8)');
  assert.match(php, /\. KUBUS_TAKEOVER_GLOBE_SVG/);
  assert.match(php, /class="takeover-trace" aria-hidden="true"/);
  // child order: globe, head (message), trace, actions
  const order = ['KUBUS_TAKEOVER_GLOBE_SVG', 'class="takeover-head"', 'data-kubus-takeover-message', 'class="takeover-trace"', 'data-kubus-takeover-actions'].map((needle) => {
    const index = php.indexOf(needle, php.indexOf('function takeoverStatusMarkup'));
    assert.ok(index > 0, `${needle} in the gateway markup`);
    return index;
  });
  assert.deepEqual(order, [...order].sort((x, y) => x - y), 'child order matches the backend');
  // the actions are hidden inline until the section fails
  const markup = /function takeoverStatusMarkup[\s\S]*?\n}\n/.exec(php)[0];
  assert.match(markup, /data-kubus-takeover-actions style="display:none"/);
  // the label and the note are not in the markup, and the label has no design rule left (contract 1.8)
  assert.doesNotMatch(markup, /takeover-label|takeover-note/);
  assert.doesNotMatch(php, /takeover-label/, 'the label rule is gone from the gateway design');
  // the gateway's own locale helper and error documents sit after the design constants and must still be there
  assert.match(php, /function gatewayLocale\(\): string/);
  assert.match(php, /function sendGatewayError\(int \$status\): void/);
  // one live region, on the message only
  assert.equal(markup.match(/role="status"/g).length, 1);
  // the message sits inside the head wrapper, which closes before the trace
  assert.match(
    markup,
    /'<span class="takeover-head">'[\s\S]*?data-kubus-takeover-message[\s\S]*?'<\/span>'\s*\.\s*'<\/span>'\s*\.\s*'<span class="takeover-trace"/,
    'the message is inside takeover-head, which closes before the trace',
  );
});
