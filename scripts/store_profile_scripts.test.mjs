import assert from 'node:assert/strict';
import {
  copyFileSync,
  existsSync,
  mkdtempSync,
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import test from 'node:test';

const root = () => mkdtempSync(join(tmpdir(), 'kubus-store-scripts-'));
const run = (script, args, cwd) => spawnSync(
  process.execPath,
  [script, ...args],
  { cwd, encoding: 'utf8' },
);

test('store pubspec generator is deterministic and --check detects drift', () => {
  const fixture = root();
  try {
    mkdirSync(join(fixture, 'scripts'));
    copyFileSync(new URL('../pubspec.yaml', import.meta.url), join(fixture, 'pubspec.yaml'));
    copyFileSync(
      new URL('./prepare_store_pubspec.mjs', import.meta.url),
      join(fixture, 'scripts', 'prepare_store_pubspec.mjs'),
    );
    const generator = join(fixture, 'scripts', 'prepare_store_pubspec.mjs');
    assert.equal(run(generator, [], fixture).status, 0);
    const first = readFileSync(join(fixture, 'pubspec.store.yaml'), 'utf8');
    assert.equal(run(generator, [], fixture).status, 0);
    assert.equal(readFileSync(join(fixture, 'pubspec.store.yaml'), 'utf8'), first);
    assert.equal(run(generator, ['--check'], fixture).status, 0);

    writeFileSync(join(fixture, 'pubspec.store.yaml'), `${first}# drift\n`);
    const drift = run(generator, ['--check'], fixture);
    assert.notEqual(drift.status, 0);
    assert.match(drift.stderr, /drifted from pubspec.yaml/i);
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});

const forbiddenPackages = [
  'solana',
  'bip39',
  'bs58',
  'reown_appkit',
  'coinbase_wallet_sdk',
  'qr_flutter',
];

test('store lock assertion accepts a lock without forbidden packages', () => {
  const fixture = root();
  try {
    mkdirSync(join(fixture, 'scripts'));
    copyFileSync(
      new URL('./assert_store_lock.mjs', import.meta.url),
      join(fixture, 'scripts', 'assert_store_lock.mjs'),
    );
    copyFileSync(
      new URL('./store_profile_contract.mjs', import.meta.url),
      join(fixture, 'scripts', 'store_profile_contract.mjs'),
    );
    const lock = join(fixture, 'store.lock');
    writeFileSync(lock, 'packages:\n  pointycastle:\n    dependency: "direct main"\n');
    const result = run(join(fixture, 'scripts', 'assert_store_lock.mjs'), [lock], fixture);
    assert.equal(result.status, 0, result.stderr);
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});

for (const name of forbiddenPackages) {
  test(`store lock assertion rejects transitive ${name}`, () => {
    const fixture = root();
    try {
      mkdirSync(join(fixture, 'scripts'));
      copyFileSync(
        new URL('./assert_store_lock.mjs', import.meta.url),
        join(fixture, 'scripts', 'assert_store_lock.mjs'),
      );
      copyFileSync(
        new URL('./store_profile_contract.mjs', import.meta.url),
        join(fixture, 'scripts', 'store_profile_contract.mjs'),
      );
      const lock = join(fixture, 'store.lock');
      writeFileSync(
        lock,
        `packages:\n  ${name}:\n    dependency: transitive\n    source: hosted\n`,
      );
      const result = run(join(fixture, 'scripts', 'assert_store_lock.mjs'), [lock], fixture);
      assert.notEqual(result.status, 0);
      assert.match(result.stderr, new RegExp(`forbidden packages: ${name}`));
    } finally {
      rmSync(fixture, { recursive: true, force: true });
    }
  });
}
