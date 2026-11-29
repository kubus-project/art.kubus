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
const DESIGN_SHA256 = '67d5646157a09d963ed6a56de79407cf6246f5923760a904b773549f463c7ce5';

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
  // the label and the note are not in the markup (their design rules are removed with the next design sync)
  assert.doesNotMatch(markup, /takeover-label|takeover-note/);
  // one live region, on the message only
  assert.equal(markup.match(/role="status"/g).length, 1);
  // the message sits inside the head wrapper, which closes before the trace
  assert.match(
    markup,
    /'<span class="takeover-head">'[\s\S]*?data-kubus-takeover-message[\s\S]*?'<\/span>'\s*\.\s*'<\/span>'\s*\.\s*'<span class="takeover-trace"/,
    'the message is inside takeover-head, which closes before the trace',
  );
});
