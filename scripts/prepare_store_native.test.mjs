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

// The store preparation step exactly as the named release job runs it.
function storePreparation(job) {
  const workflow = readFileSync(new URL('../.github/workflows/mobile-release.yml', import.meta.url), 'utf8').replaceAll('\r\n', '\n');
  const block = workflow.split(/^(?=  [\w-]+:\n)/m).find((part) => part.startsWith(`  ${job}:\n`));
  assert.ok(block, `job ${job} is missing`);
  const preparation = block.match(/- name: Prepare the locked store dependency profile and native inputs\n[\s\S]*?^[ ]{8}run: \|\n((?:^[ ]{10}[^\n]*\n)+)/m)?.[1];
  assert.ok(preparation, `job ${job} has no store preparation step`);
  return preparation;
}

function runInBash(root, script, env = {}) {
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const noBuild = 'flutter() { [ "$*" = "pub get --enforce-lockfile" ] && cmp pubspec.store.yaml pubspec.yaml && cmp pubspec.store.lock pubspec.lock; }';
  return spawnSync(bash, ['--noprofile', '--norc', '-c', `${noBuild}\n${script}`], {
    cwd: root,
    env: { ...process.env, ...env },
    encoding: 'utf8',
  });
}

test('Google Play store preparation materializes the locked profile and checks native inputs', () => {
  const root = fixture();
  try {
    for (const file of ['pubspec.yaml', 'pubspec.lock', 'pubspec.store.yaml', 'pubspec.store.lock',
      'scripts/prepare_store_pubspec.mjs', 'scripts/assert_store_lock.mjs', 'scripts/store_profile_contract.mjs']) {
      copyFileSync(new URL(`../${file}`, import.meta.url), join(root, file));
    }
    const prepared = runInBash(root, storePreparation('android-store'));
    assert.equal(prepared.status, 0, prepared.error?.message || prepared.stderr);
    assert.equal(read(root, 'pubspec.yaml'), read(root, 'pubspec.store.yaml'));
    assert.equal(read(root, 'pubspec.lock'), read(root, 'pubspec.store.lock'));
    assert.doesNotMatch(read(root, nativeInputs[0]), /android:host="walletconnect"/i);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('signed iOS store preparation materializes the locked profile and checks native inputs', () => {
  const root = fixture();
  try {
    for (const file of ['pubspec.yaml', 'pubspec.lock', 'pubspec.store.yaml', 'pubspec.store.lock',
      'scripts/prepare_store_pubspec.mjs', 'scripts/assert_store_lock.mjs', 'scripts/store_profile_contract.mjs']) {
      copyFileSync(new URL(`../${file}`, import.meta.url), join(root, file));
    }
    const preparation = storePreparation('ios');
    const runPreparation = (method) => runInBash(root, preparation, { IOS_EXPORT_METHOD_RESOLVED: method });
    const refused = runPreparation('ad-hoc');
    assert.equal(refused.status, 1, refused.error?.message || refused.stderr);
    assert.match(refused.stdout, /requires an App Store export method/);
    assert.notEqual(read(root, 'pubspec.lock'), read(root, 'pubspec.store.lock'));

    const prepared = runPreparation('app-store-connect');
    assert.equal(prepared.status, 0, prepared.error?.message || prepared.stderr);
    assert.equal(read(root, 'pubspec.yaml'), read(root, 'pubspec.store.yaml'));
    assert.equal(read(root, 'pubspec.lock'), read(root, 'pubspec.store.lock'));
    assert.doesNotMatch(read(root, 'ios/Runner/Info.plist'), /LSApplicationQueriesSchemes/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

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
    assert.match(manifest, /android\.hardware\.camera\.ar" android:required="false"/);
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

test('store native inputs remove unused plugin permissions and optionalize features', () => {
  const root = fixture();
  try {
    const real = read(root, nativeInputs[0]);
    assert.equal(run(root, '--apply').status, 0);
    const store = read(root, nativeInputs[0]);
    for (const [label, manifest] of [['real', real], ['store', store]]) {
      assert.doesNotMatch(manifest, /permission\.READ_MEDIA_/, label);
      assert.match(manifest, /android\.hardware\.camera\.ar" android:required="false"/, label);
      assert.match(manifest, /android:glEsVersion="0x00030000" android:required="false" tools:replace="android:required"/, label);
      assert.match(manifest, /com\.google\.ar\.core" android:value="optional"/, label);
    }
    assert.match(real, /android:pathPrefix="\/n\/"/);
    assert.match(real, /android:pathPrefix="\/en\/collectibles\/"/);
    assert.match(real, /android:pathPrefix="\/sl\/zbirateljski-predmeti\/"/);
    assert.doesNotMatch(
      store,
      /android:pathPrefix="\/(?:n|en\/collectibles|sl\/zbirateljski-predmeti)\/"/,
    );
    for (const keptPath of ['/artwork/', '/en/artworks/', '/sl/umetnine/', '/en/collections/']) {
      assert.match(store, new RegExp(`android:pathPrefix="${keptPath.replaceAll('/', '\\/')}"`));
    }
    assert.doesNotMatch(real, /android\.permission\.(?:RECORD_AUDIO|WRITE_EXTERNAL_STORAGE)" tools:node="remove"/);
    for (const permission of ['RECORD_AUDIO', 'WRITE_EXTERNAL_STORAGE']) {
      assert.match(
        store,
        new RegExp(`android\\.permission\\.${permission}" tools:node="remove"`),
      );
    }
    // Neither the AR camera nor ARCore may be a condition for installing the app.
    const plugin = readFileSync(new URL('../third_party/kubus_ar_android/android/src/main/AndroidManifest.xml', import.meta.url), 'utf8');
    assert.match(plugin, /android\.hardware\.camera\.ar"\s+android:required="false"/);
    assert.match(plugin, /com\.google\.ar\.core"\s+android:value="optional"/);
    assert.doesNotMatch(plugin, /android:required="true"/);
    // Wallet apps are asked about only where a wallet can be used.
    assert.match(real, /<package android:name="io\.metamask" \/>/);
    assert.doesNotMatch(store, /<package |metamask|phantom|solflare/i);
    assert.match(store, /android\.intent\.action\.PROCESS_TEXT/);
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
