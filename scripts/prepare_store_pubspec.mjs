import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const sourcePath = resolve(rootDir, 'pubspec.yaml');
const generatedPath = resolve(rootDir, 'pubspec.store.yaml');
const checkOnly = process.argv.includes('--check');
const source = readFileSync(sourcePath, 'utf8');
const directPackages = [
  'solana',
  'bip39',
  'bs58',
  'reown_appkit',
  'coinbase_wallet_sdk',
  'qr_flutter',
];

if (!/^  kubus_web3_runtime:\r?\n    path: packages\/kubus_web3_runtime_real\r?$/m.test(source)) {
  throw new Error(
    'pubspec.yaml must select packages/kubus_web3_runtime_real exactly once.',
  );
}

const storePubspec = source.replace(
  /^  kubus_web3_runtime:\r?\n    path: packages\/kubus_web3_runtime_real\r?$/m,
  '  kubus_web3_runtime:\n    path: packages/kubus_web3_runtime_stub',
);
for (const name of directPackages) {
  if (new RegExp(`^  ${name}:`, 'm').test(storePubspec)) {
    throw new Error(`Store pubspec still declares forbidden package ${name}.`);
  }
}

if (checkOnly) {
  if (!existsSync(generatedPath)) {
    throw new Error('pubspec.store.yaml is missing; regenerate and review it.');
  }
  if (readFileSync(generatedPath, 'utf8') !== storePubspec) {
    throw new Error('pubspec.store.yaml drifted from pubspec.yaml.');
  }
  console.log('pubspec.store.yaml matches the generated store profile.');
} else {
  writeFileSync(generatedPath, storePubspec, 'utf8');
  console.log(`Generated ${generatedPath}`);
}
