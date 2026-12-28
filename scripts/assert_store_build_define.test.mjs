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
  assert.match(result.stdout, /environment and all define sources.*false/i);
});

test('store build define accepts the separated command-line spelling', () => {
  const result = run('false', ['--dart-define', 'KUBUS_WEB3_ENABLED=false']);
  assert.equal(result.status, 0, result.stderr);
});

for (const value of [undefined, '', 'true', 'TRUE', '0', 'no']) {
  test(`store build define rejects ${value === undefined ? 'a missing value' : JSON.stringify(value)}`, () => {
    const result = run(value, ['--dart-define=KUBUS_WEB3_ENABLED=false']);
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

for (const [label, value] of [['boolean false', false], ['string false', 'false']]) {
  test(`store build define accepts ${label} in a define file`, () => {
    const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
    try {
      const file = join(directory, 'defines.json');
      writeFileSync(file, JSON.stringify({ KUBUS_WEB3_ENABLED: value }));
      const result = run('false', [
        '--dart-define-from-file', file,
        '--dart-define=KUBUS_WEB3_ENABLED=false',
      ], directory);
      assert.equal(result.status, 0, result.stderr);
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });
}

for (const [label, contents] of [
  ['plain dotenv false', 'KUBUS_WEB3_ENABLED=false\n'],
  ['quoted dotenv false', 'KUBUS_WEB3_ENABLED="false" # store profile\n'],
]) {
  test(`store build define accepts ${label}`, () => {
    const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
    try {
      const file = join(directory, 'defines.env');
      writeFileSync(file, contents);
      const result = run('false', [
        '--dart-define-from-file', file,
        '--dart-define=KUBUS_WEB3_ENABLED=false',
      ], directory);
      assert.equal(result.status, 0, result.stderr);
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });
}

for (const [label, value] of [
  ['boolean true', true],
  ['string False', 'False'],
  ['number zero', 0],
  ['string zero', '0'],
  ['null', null],
]) {
  test(`store build define rejects ${label} in a define file`, () => {
    const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
    try {
      const file = join(directory, 'defines.json');
      writeFileSync(file, JSON.stringify({ KUBUS_WEB3_ENABLED: value }));
      const result = run('false', [
        '--dart-define-from-file', file,
        '--dart-define=KUBUS_WEB3_ENABLED=false',
      ], directory);
      assert.equal(result.status, 1);
      assert.match(result.stderr, /KUBUS_WEB3_ENABLED in --dart-define-from-file.*must be boolean false or the string "false"/);
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });
}

test('store guard refuses a web-profile define file that enables Web3', () => {
  const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
  try {
    const sharedFile = join(directory, 'shared-defines.json');
    const webFile = join(directory, 'web-defines.json');
    writeFileSync(sharedFile, JSON.stringify({ APP_LABEL: 'test' }));
    writeFileSync(webFile, JSON.stringify({ KUBUS_WEB3_ENABLED: true }));
    const result = run('false', [
      '--dart-define-from-file', sharedFile,
      `--dart-define-from-file=${webFile}`,
      '--dart-define=KUBUS_WEB3_ENABLED=false',
    ], directory);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WEB3_ENABLED in --dart-define-from-file/);
    assert.ok(result.stderr.includes(webFile), result.stderr);
    assert.match(result.stderr, /true/);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

for (const [label, fileContents] of [
  ['unreadable', undefined],
  ['unparseable', '{ not-json'],
]) {
  test(`store build define rejects an ${label} define file`, () => {
    const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
    try {
      const file = join(directory, 'defines.json');
      if (fileContents !== undefined) writeFileSync(file, fileContents);
      const result = run('false', [
        '--dart-define=KUBUS_WEB3_ENABLED=false',
        `--dart-define-from-file=${file}`,
      ], directory);
      assert.equal(result.status, 1);
      assert.match(result.stderr, /Cannot validate --dart-define-from-file/);
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });
}

test('store build define decodes an escaped switch key and accepts false', () => {
  const directory = mkdtempSync(join(tmpdir(), 'kubus-store-define-'));
  try {
    const file = join(directory, 'defines.json');
    writeFileSync(file, '{"KUBUS_WEB3_ENAB\\u004cED":false}');
    const result = run('false', [
      '--dart-define=KUBUS_WEB3_ENABLED=false',
      `--dart-define-from-file=${file}`,
    ], directory);
    assert.equal(result.status, 0, result.stderr);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});
