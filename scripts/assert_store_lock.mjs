import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { FORBIDDEN_STORE_PACKAGES } from './store_profile_contract.mjs';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const lockPath = resolve(rootDir, process.argv[2] ?? 'pubspec.store.lock');
if (!existsSync(lockPath)) {
  throw new Error(`Store lockfile not found: ${lockPath}`);
}

const lock = readFileSync(lockPath, 'utf8');
const present = FORBIDDEN_STORE_PACKAGES.filter((name) =>
  new RegExp(`^  ${name}:\\s*$`, 'm').test(lock),
);
if (present.length > 0) {
  throw new Error(`Store lock contains forbidden packages: ${present.join(', ')}`);
}
console.log(`Store lock has none of: ${FORBIDDEN_STORE_PACKAGES.join(', ')}`);
