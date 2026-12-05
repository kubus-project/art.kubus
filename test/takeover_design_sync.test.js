'use strict';

// scripts/sync_takeover_status_design.mjs rewrites the design constants of web/seo-proxy.php. It must replace only those
// constants: the gateway's own code that follows them (gatewayLocale, sendGatewayError, ...) must survive the sync.
// The test runs the real script on a copy of the gateway and a fixture backend, in a temporary directory.
const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

const REPO = path.join(__dirname, '..');
const SYNC_SCRIPT = path.join(REPO, 'scripts', 'sync_takeover_status_design.mjs');
const SEO_PROXY = path.join(REPO, 'web', 'seo-proxy.php');

const FIXTURE_RULES = [
  '#flutter-takeover-status{color:#111}',
  '#flutter-takeover-status[hidden]{display:none}',
];
const FIXTURE_SVG = '<span class="takeover-globe" aria-hidden="true">fixture</span>';

const phpConstant = (source, name) => {
  const match = new RegExp(`const ${name} = ([\\s\\S]*?);\\r?\\n`).exec(source);
  assert.ok(match, `${name} exists`);
  return [...match[1].matchAll(/'([^']*)'/g)].map((m) => m[1]).join('');
};

function withSandbox(run) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'kubus-design-sync-'));
  try {
    fs.mkdirSync(path.join(root, 'scripts'));
    fs.mkdirSync(path.join(root, 'web'));
    fs.mkdirSync(path.join(root, 'backend', 'src', 'services'), { recursive: true });
    fs.copyFileSync(SYNC_SCRIPT, path.join(root, 'scripts', 'sync_takeover_status_design.mjs'));
    fs.copyFileSync(SEO_PROXY, path.join(root, 'web', 'seo-proxy.php'));
    fs.writeFileSync(
      path.join(root, 'backend', 'src', 'services', 'takeoverStatusDesign.js'),
      `'use strict';\nconst TAKEOVER_STATUS_CSS_RULES = ${JSON.stringify(FIXTURE_RULES)};\n`
        + `const GLOBE_SVG = ${JSON.stringify(FIXTURE_SVG)};\n`
        + 'module.exports = { TAKEOVER_STATUS_CSS_RULES, TAKEOVER_STATUS_CSS: TAKEOVER_STATUS_CSS_RULES.join(\'\'), GLOBE_SVG };\n',
    );
    return run({
      php: () => fs.readFileSync(path.join(root, 'web', 'seo-proxy.php'), 'utf8'),
      sync: () => childProcess.execFileSync(process.execPath, [path.join(root, 'scripts', 'sync_takeover_status_design.mjs'), path.join(root, 'backend')], { encoding: 'utf8' }),
    });
  } finally {
    fs.rmSync(root, { recursive: true, force: true });
  }
}

test('the design sync replaces the design constants and keeps the gateway code that follows them', () => {
  withSandbox(({ php, sync }) => {
    const before = php();
    assert.match(before, /function gatewayLocale\(\): string/, 'the gateway starts with its locale helper');
    sync();
    const after = php();
    assert.match(after, /function gatewayLocale\(\): string/, 'gatewayLocale survives the sync');
    assert.match(after, /function sendGatewayError\(int \$status\): void/, 'sendGatewayError survives the sync');
    assert.equal(phpConstant(after, 'KUBUS_TAKEOVER_STATUS_CSS'), FIXTURE_RULES.join(''), 'the CSS is the backend fixture');
    assert.equal(phpConstant(after, 'KUBUS_TAKEOVER_GLOBE_SVG'), FIXTURE_SVG, 'the globe is the backend fixture');
    // The text between the globe constant and the locale helper keeps its blank-line spacing.
    assert.match(after, /const KUBUS_TAKEOVER_GLOBE_SVG = '[^\n]*';\r?\n\r?\n\/\/ The locale of a request comes from its path/);
    // Everything before the design section is untouched.
    const head = before.slice(0, before.indexOf('// The WORLD HANDOFF section design.'));
    assert.equal(after.slice(0, head.length), head);
  });
});

test('running the design sync twice gives the same file', () => {
  withSandbox(({ php, sync }) => {
    sync();
    const once = php();
    sync();
    assert.equal(php(), once);
  });
});
