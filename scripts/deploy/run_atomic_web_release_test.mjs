import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { spawnSync } from 'node:child_process';

const rootDir = resolve(import.meta.dirname, '..', '..');
const testScripts = [
  'test_web_tools.sh',
  'test_bootstrap_atomic_web_root.sh',
  'test_atomic_web_release.sh',
  'test_web_heartbeat.sh',
  'test_web_cleanup.sh',
  'test_web_recovery.sh',
  'test_web_guards.sh',
  'test_web_receipt.sh',
  'test_web_smoke.sh',
].map((script) => resolve(import.meta.dirname, script));
if ('KUBUS_TEST_BUSYBOX' in process.env) {
  if (!existsSync(process.env.KUBUS_TEST_BUSYBOX)) {
    console.error('KUBUS_TEST_BUSYBOX does not point to a BusyBox binary');
    process.exit(1);
  }
  console.log('Running host fixtures without native stat, cmp, flock or nohup');
}
const candidates = process.platform === 'win32'
  ? [
      process.env.BASH_BIN,
      'C:\\Program Files\\Git\\bin\\bash.exe',
      'C:\\Program Files\\Git\\usr\\bin\\bash.exe',
    ]
  : [process.env.BASH_BIN, 'bash'];
const bash = candidates.find((candidate) => candidate && (
  candidate === 'bash' || existsSync(candidate)
));

if (!bash) {
  console.error('Git Bash or BASH_BIN is required to exercise atomic deployment.');
  process.exit(1);
}

for (const testScript of testScripts) {
  const result = spawnSync(bash, [testScript], {
    cwd: rootDir,
    encoding: 'utf8',
    env: {
      ...process.env,
      ...(process.platform === 'win32' ? { MSYS: 'winsymlinks:nativestrict' } : {}),
    },
    stdio: 'inherit',
    shell: false,
  });

  if (result.error) {
    console.error(result.error.message);
    process.exit(1);
  }
  if (result.status !== 0) process.exit(result.status ?? 1);
}
