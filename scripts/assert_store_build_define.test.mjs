import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const script = resolve(dirname(fileURLToPath(import.meta.url)), 'assert_store_build_define.mjs');

function run(value, args = [], cwd = process.cwd()) {
  const env = { ...process.env };
  if (value === undefined) delete env.KUBUS_WEB3_ENABLED;
  else env.KUBUS_WEB3_ENABLED = value;
  return spawnSync(process.execPath, [script, ...args], { cwd, env, encoding: 'utf8' });
}

test('store build define accepts only exact false', () => {
  const result = run('false', ['--dart-define=KUBUS_WEB3_ENABLED=false']);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /environment and exact build arguments.*false once/i);
});

for (const value of [undefined, '', 'true', 'TRUE', '0', 'no']) {
  test(`store build define rejects ${value === undefined ? 'a missing value' : JSON.stringify(value)}`, () => {
    const result = run(value);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WEB3_ENABLED to be exactly false/);
  });
}

test('store build define rejects a conflicting dart define argument', () => {
  const result = run('false', ['--dart-define=KUBUS_WEB3_ENABLED=true']);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /KUBUS_WEB3_ENABLED.*argument/i);
});

test('store build define rejects the separated conflicting dart define form', () => {
  const result = run('false', ['--dart-define', 'KUBUS_WEB3_ENABLED=true']);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /KUBUS_WEB3_ENABLED.*argument/i);
});

test('store build define rejects a repeated dart define even when both are false', () => {
  const result = run('false', [
    '--dart-define=KUBUS_WEB3_ENABLED=false',
    '--dart-define=KUBUS_WEB3_ENABLED=false',
  ]);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /defined more than once/i);
});

test('store build define reads and rejects the switch in a define file', () => {
  const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
  try {
    const file = join(directory, 'defines.json');
    writeFileSync(file, JSON.stringify({ KUBUS_WEB3_ENABLED: true }));
    const result = run('false', [
      '--dart-define-from-file', file,
      '--dart-define=KUBUS_WEB3_ENABLED=false',
    ], directory);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WEB3_ENABLED.*define-from-file/i);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test('store build define decodes escaped switch keys in define files', () => {
  const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
  try {
    const file = join(directory, 'defines.json');
    writeFileSync(file, '{"KUBUS_WEB3_ENAB\\u004cED":false}');
    const result = run('false', [
      '--dart-define=KUBUS_WEB3_ENABLED=false',
      `--dart-define-from-file=${file}`,
    ], directory);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WEB3_ENABLED.*define-from-file/i);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});
