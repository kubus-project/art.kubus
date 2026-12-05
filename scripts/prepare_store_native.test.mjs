import assert from 'node:assert/strict';
import {
  copyFileSync,
  cpSync,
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

const nativeInputs = [
  'android/app/src/main/AndroidManifest.xml',
  'ios/Runner/Info.plist',
  'android/build.gradle',
  'android/app/proguard-rules.pro',
];

function fixture() {
  const root = mkdtempSync(join(tmpdir(), 'kubus-store-native-'));
  mkdirSync(join(root, 'scripts'), { recursive: true });
  for (const relativePath of nativeInputs) {
    const target = join(root, relativePath);
    mkdirSync(join(target, '..'), { recursive: true });
    copyFileSync(new URL(`../${relativePath}`, import.meta.url), target);
  }
  cpSync(new URL('../native/store_profile', import.meta.url),
    join(root, 'native/store_profile'), { recursive: true });
  copyFileSync(new URL('./prepare_store_native.mjs', import.meta.url),
    join(root, 'scripts/prepare_store_native.mjs'));
  return root;
}

function run(root, mode) {
  return spawnSync(process.execPath,
    [join(root, 'scripts/prepare_store_native.mjs'), mode],
    { cwd: root, encoding: 'utf8' });
}

function read(root, relativePath) {
  return readFileSync(join(root, relativePath), 'utf8');
}

test('apply removes five web3 native entries and preserves required entries', () => {
  const root = fixture();
  try {
    const applied = run(root, '--apply');
    assert.equal(applied.status, 0, applied.stderr);

    const manifest = read(root, nativeInputs[0]);
    const plist = read(root, nativeInputs[1]);
    const gradle = read(root, nativeInputs[2]);
    const rules = read(root, nativeInputs[3]);

    assert.doesNotMatch(manifest, /android:host="walletconnect"/i);
    assert.doesNotMatch(plist, /LSApplicationQueriesSchemes|metamask|phantom|solflare/i);
    assert.doesNotMatch(
      gradle,
      /maven\.reown\.com|com\.reown|com\.walletconnect|foundation\.walletconnect/i,
    );
    assert.doesNotMatch(rules, /Solana Web3|Reown WalletKit|org\.sol4k|org\.bitcoinj|com\.reown/i);
    assert.match(plist, /<string>Use Face ID to unlock the app\.<\/string>/);
    assert.doesNotMatch(plist, /recovery phrase/i);

    assert.match(manifest, /android\.permission\.CAMERA/);
    assert.match(manifest, /android\.hardware\.camera\.ar/);
    assert.match(manifest, /android:host="app\.kubus\.site" android:pathPrefix="\/m\//);
    assert.match(plist, /<string>artkubus<\/string>/);
    assert.match(plist, /NSCameraUsageDescription/);
    assert.match(plist, /Connect directly to your kubus Node/);
    assert.match(gradle, /mavenCentral\(\)/);
    assert.match(gradle, /jitpack\.io/);
    assert.match(rules, /ARCore/);
    assert.match(rules, /androidx\.camera/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('--check reports canonical native drift with the offending line', () => {
  const root = fixture();
  try {
    const manifestPath = join(root, nativeInputs[0]);
    const original = readFileSync(manifestPath, 'utf8');
    writeFileSync(manifestPath, original.replace('android:label="art.kubus"',
      'android:label="art.kubus changed"'));

    const checked = run(root, '--check');
    assert.notEqual(checked.status, 0);
    assert.match(checked.stderr, /AndroidManifest\.xml/);
    assert.match(checked.stderr, /art\.kubus changed/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('--restore returns every real native input byte-for-byte', () => {
  const root = fixture();
  try {
    const originals = nativeInputs.map((path) => readFileSync(join(root, path)));
    const applied = run(root, '--apply');
    assert.equal(applied.status, 0, applied.stderr);
    const restored = run(root, '--restore');
    assert.equal(restored.status, 0, restored.stderr);

    nativeInputs.forEach((path, index) => {
      assert.deepEqual(readFileSync(join(root, path)), originals[index], path);
    });
    assert.equal(existsSync(join(root, 'native/store_profile/.restore-backup')), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('workflow native profile sequence applies, checks, then restores the real inputs', () => {
  const root = fixture();
  try {
    const originals = nativeInputs.map((path) => readFileSync(join(root, path)));
    const applied = run(root, '--apply');
    assert.equal(applied.status, 0, applied.stderr);
    assert.match(applied.stdout, /materialized and verified/i);

    const checked = run(root, '--check');
    assert.equal(checked.status, 0, checked.stderr);
    assert.match(checked.stdout, /match the real profile/i);

    const restored = run(root, '--restore');
    assert.equal(restored.status, 0, restored.stderr);
    assert.match(restored.stdout, /restored byte-for-byte/i);
    nativeInputs.forEach((path, index) => {
      assert.deepEqual(readFileSync(join(root, path)), originals[index], path);
    });
    assert.equal(existsSync(join(root, 'native/store_profile/.restore-backup')), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
