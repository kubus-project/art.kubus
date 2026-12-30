import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
} from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const storeRoot = join(root, 'native/store_profile');
const backupRoot = join(storeRoot, '.restore-backup');
const inputs = [
  'android/app/src/main/AndroidManifest.xml',
  'ios/Runner/Info.plist',
  'android/build.gradle',
  'android/app/proguard-rules.pro',
];

function replaceOnce(source, pattern, replacement, label) {
  const globalPattern = new RegExp(
    pattern.source,
    pattern.flags.includes('g') ? pattern.flags : `${pattern.flags}g`,
  );
  const matches = [...source.matchAll(globalPattern)];
  if (matches.length !== 1) {
    throw new Error(`${label}: expected exactly one matching entry, found ${matches.length}.`);
  }
  return source.replace(pattern, replacement);
}

function storeTransform(path, source) {
  switch (path) {
    case 'android/app/src/main/AndroidManifest.xml': {
      const withoutCallback = replaceOnce(
        source,
        /^[\t ]*<!--[\t ]*External wallet callback for Reown AppKit[\t ]*-->\r?\n[\t ]*<intent-filter>[\s\S]*?android:host="walletconnect"\s*\/>\r?\n[\t ]*<\/intent-filter>\r?\n/m,
        '',
        path,
      );
      // A store build offers no wallet, so it asks the phone about no wallet app.
      const withoutWalletQueries = replaceOnce(
        withoutCallback,
        /(?:^[\t ]*<package android:name="(?:io\.metamask|app\.phantom|com\.solflare\.mobile)" \/>\r?\n){3}/m,
        '',
        `${path} wallet queries`,
      );
      const withoutNodeDetailRoute = replaceOnce(
        withoutWalletQueries,
        /^[\t ]*<data android:scheme="https" android:host="app\.kubus\.site" android:pathPrefix="\/n\/" \/>\r?\n/m,
        '',
        `${path} Node detail route`,
      );
      const withoutCollectibleRoutes = replaceOnce(
        withoutNodeDetailRoute,
        /^[\t ]*<data android:scheme="https" android:host="app\.kubus\.site" android:pathPrefix="\/en\/collectibles\/" \/>\r?\n[\t ]*<data android:scheme="https" android:host="app\.kubus\.site" android:pathPrefix="\/sl\/zbirateljski-predmeti\/" \/>\r?\n/m,
        '',
        `${path} collectible routes`,
      );
      const lineEnding = source.includes('\r\n') ? '\r\n' : '\n';
      // CameraX's recorder is unused; video_compress writes inside the app's
      // external-files directory, so neither plugin permission belongs in store.
      return replaceOnce(
        withoutCollectibleRoutes,
        /^([\t ]*<uses-permission android:name="android\.permission\.CAMERA" \/>)(\r?\n)/m,
        (_match, permission, ending) =>
          `${permission}${ending}` +
          `<uses-permission android:name="android.permission.RECORD_AUDIO" tools:node="remove" />${lineEnding}` +
          `<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" tools:node="remove" />${lineEnding}`,
        `${path} unused plugin permissions`,
      );
    }
    case 'ios/Runner/Info.plist': {
      let output = replaceOnce(
        source,
        /^[\t ]*<key>LSApplicationQueriesSchemes<\/key>\r?\n[\t ]*<array>\r?\n[\s\S]*?^[\t ]*<\/array>\r?\n/m,
        '',
        path,
      );
      return replaceOnce(
        output,
        /(<key>NSFaceIDUsageDescription<\/key>\r?\n[\t ]*)<string>Use Face ID to unlock the app and confirm it's you when changing security settings or using recovery options\.<\/string>/,
        '$1<string>Use Face ID to unlock the app.</string>',
        `${path} NSFaceIDUsageDescription`,
      );
    }
    case 'android/build.gradle':
      return replaceOnce(
        source,
        /^[\t ]{8}maven\s*\{\r?\n(?:(?!^[\t ]{8}maven\s*\{)[\s\S])*?url\s*=\s*uri\(['"]https:\/\/maven\.reown\.com\/releases['"]\)[\s\S]*?^[\t ]{8}\}\r?\n/m,
        '',
        path,
      );
    case 'android/app/proguard-rules.pro':
      return replaceOnce(
        source,
        /^# Solana Web3\r?\n[\s\S]*?^-dontwarn com\.reown\.\*\*\r?\n/m,
        '',
        path,
      );
    default:
      throw new Error(`Unknown native profile input: ${path}`);
  }
}

function firstDifference(expected, actual) {
  const expectedLines = expected.split(/\r?\n/);
  const actualLines = actual.split(/\r?\n/);
  const limit = Math.max(expectedLines.length, actualLines.length);
  for (let index = 0; index < limit; index += 1) {
    if (expectedLines[index] !== actualLines[index]) {
      return [
        `line ${index + 1}:`,
        `  expected: ${expectedLines[index] ?? '<end of file>'}`,
        `  actual:   ${actualLines[index] ?? '<end of file>'}`,
      ].join('\n');
    }
  }
  return 'byte difference outside line text (for example newline encoding).';
}

function assertEqualFile(expectedPath, actualPath, label) {
  if (!existsSync(expectedPath)) throw new Error(`${label}: missing ${relative(root, expectedPath)}.`);
  if (!existsSync(actualPath)) throw new Error(`${label}: missing ${relative(root, actualPath)}.`);
  const expected = readFileSync(expectedPath);
  const actual = readFileSync(actualPath);
  if (!expected.equals(actual)) {
    throw new Error(
      `${label}: ${relative(root, actualPath)} differs from ${relative(root, expectedPath)}.\n${firstDifference(expected.toString('utf8'), actual.toString('utf8'))}`,
    );
  }
}

function realPath(path) {
  const backedUp = join(backupRoot, path);
  return existsSync(backedUp) ? backedUp : join(root, path);
}

function verifyStoreSources() {
  for (const path of inputs) {
    const real = readFileSync(realPath(path), 'utf8');
    const expected = storeTransform(path, real);
    const storePath = join(storeRoot, path);
    if (!existsSync(storePath)) throw new Error(`Store native source is missing: ${relative(root, storePath)}.`);
    const actual = readFileSync(storePath, 'utf8');
    if (actual !== expected) {
      throw new Error(
        `Store native source drift: ${relative(root, storePath)} does not equal the real input with only the approved store changes.\n${firstDifference(expected, actual)}`,
      );
    }
  }
}

function verifyMaterialized() {
  for (const path of inputs) {
    assertEqualFile(join(storeRoot, path), join(root, path), 'Materialized store input');
  }
}

function apply() {
  verifyStoreSources();
  if (existsSync(backupRoot)) {
    verifyMaterialized();
  } else {
    for (const path of inputs) {
      const backup = join(backupRoot, path);
      mkdirSync(dirname(backup), { recursive: true });
      copyFileSync(join(root, path), backup);
    }
  }
  for (const path of inputs) {
    const target = join(root, path);
    mkdirSync(dirname(target), { recursive: true });
    copyFileSync(join(storeRoot, path), target);
  }
  verifyMaterialized();
  console.log('Store native profile materialized and verified.');
}

function check() {
  verifyStoreSources();
  if (existsSync(backupRoot)) verifyMaterialized();
  console.log('Store native sources match the real profile with only approved changes.');
}

function restore() {
  if (!existsSync(backupRoot)) {
    console.log('No materialized store profile is present; real inputs are already active.');
    return;
  }
  for (const path of inputs) {
    const backup = join(backupRoot, path);
    const target = join(root, path);
    if (!existsSync(backup)) throw new Error(`Cannot restore missing backup ${relative(root, backup)}.`);
    copyFileSync(backup, target);
    assertEqualFile(backup, target, 'Restored real input');
  }
  for (const entry of readdirSync(backupRoot)) {
    rmSync(join(backupRoot, entry), { recursive: true, force: true });
  }
  rmSync(backupRoot, { recursive: true, force: true });
  console.log('Real native inputs restored byte-for-byte.');
}

const modes = process.argv.slice(2);
if (modes.length !== 1 || !['--apply', '--check', '--restore'].includes(modes[0])) {
  throw new Error('Usage: node scripts/prepare_store_native.mjs --apply|--check|--restore');
}

switch (modes[0]) {
  case '--apply':
    apply();
    break;
  case '--check':
    check();
    break;
  case '--restore':
    restore();
    break;
}
