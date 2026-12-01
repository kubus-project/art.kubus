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
// The design the backend must carry for contract 7.4 (fixed status panel) and 1.6 (app tokens, no retired fallbacks).
// The backend's takeoverStatusDesign.js is outside this worktree: lane B applies the patch in the lane A output folder
// (lanes/A-app-shell/lane-b-handoff/), and its own pin moves to this same value in that commit.
const DESIGN_SHA256 = '6bf6ce266d9a20c793838a428d4519f75bf58c5f891824f1aafd8c8a9a480822';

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

const cssOf = () => phpConstant(fs.readFileSync(SEO_PROXY, 'utf8'), 'KUBUS_TAKEOVER_STATUS_CSS');

test('the PHP gateway keeps layout isolation outside the pinned takeover panel CSS', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const edgeStyle = /\$takeoverStyle = '([^']+)'/.exec(php)?.[1];
  assert.ok(edgeStyle, 'the independent gateway edge stylesheet is present');
  const panelSize = '#flutter-takeover-status{font-size:16px}';
  const documentLayout = '#public-document{display:flex;flex-direction:column;flex:1 0 auto}';
  assert.ok(edgeStyle.includes(panelSize + documentLayout + '#flutter-host{'));
  assert.ok(!cssOf().includes(panelSize));
  assert.ok(!cssOf().includes(documentLayout));
});

test('contract 7.4: the status panel is position:fixed on every width, so it takes no layout space', () => {
  const css = cssOf();
  const base = /#flutter-takeover-status\{box-sizing:border-box;[^}]*\}/.exec(css)?.[0];
  assert.ok(base, 'the base status rule is in the design');
  assert.match(base, /position:fixed/, 'phones: a bottom sheet');
  assert.doesNotMatch(base, /position:relative/, 'no relative panel: it would push the h1 down');
  const wide = /@media\(min-width:760px\)\{#flutter-takeover-status\{([^}]*)\}/.exec(css)?.[1];
  assert.ok(wide, 'the wide rule is in the design');
  assert.match(wide, /position:fixed/, 'wide: still fixed');
  assert.match(wide, /right:1\.5rem;bottom:1\.5rem/, 'wide: bottom right');
});

test('contract 1.6: the status tokens are the app tokens in each colour scheme, and no retired colour is left', () => {
  const css = cssOf();
  const [light, dark] = css.split('@media(prefers-color-scheme:dark)');
  assert.ok(dark, 'the dark values are under prefers-color-scheme: dark');
  // the app's values (lib/utils/design_tokens.dart); the test is the gateway's share of contract 1.6
  const tokens = [
    ['--s-text', '--color-text', '#11181b', '#eaece7'],
    ['--s-muted', '--color-muted', '#465357', '#a3afb3'],
    ['--s-accent', '--color-accent', '#00766a', '#4ecdc4'],
    ['--s-on', '--color-on-accent', '#ffffff', '#090c0e'],
    ['--s-rule', '--color-border', '#b9c2c1', '#344147'],
    ['--s-bg', '--color-bg', '#eaece7', '#090c0e'],
    ['--s-focus', '--color-focus', '#00766a', '#4ecdc4'],
  ];
  for (const [name, docToken, lightHex, darkHex] of tokens) {
    assert.ok(light.includes(`${name}:var(${docToken},${lightHex})`), `light ${name} is ${lightHex}`);
    assert.ok(dark.includes(`${name}:var(${docToken},${darkHex})`), `dark ${name} is ${darkHex}`);
  }
  const retired = ['#315b4d', '#20251f', '#626b61', '#c9cec3', '#f4f5f1', '#fff', '#0969da', '#aeb8ab', '#9ac4ae', '#06211f', '#3a433b', '#151915', '#eef1e9', '#9bc2ff'];
  for (const hex of retired) {
    assert.doesNotMatch(css.toLowerCase(), new RegExp(`${hex}\\b`), `the retired ${hex} is gone (contract 1.6)`);
  }
});
