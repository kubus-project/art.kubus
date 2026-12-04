import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const lockPath = resolve(rootDir, process.argv[2] ?? 'pubspec.store.lock');
if (!existsSync(lockPath)) {
  throw new Error(`Store lockfile not found: ${lockPath}`);
}

const lock = readFileSync(lockPath, 'utf8');
const forbidden = [
  'solana',
  'bip39',
  'bs58',
  'reown_appkit',
  'coinbase_wallet_sdk',
  'qr_flutter',
];
const present = forbidden.filter((name) =>
  new RegExp(`^  ${name}:\\s*$`, 'm').test(lock),
);
if (present.length > 0) {
  throw new Error(`Store lock contains forbidden packages: ${present.join(', ')}`);
}
console.log(`Store lock has none of: ${forbidden.join(', ')}`);
