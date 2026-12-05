import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const script = resolve(dirname(fileURLToPath(import.meta.url)), 'assert_store_build_define.mjs');

function run(value) {
  const env = { ...process.env };
  if (value === undefined) delete env.KUBUS_WEB3_ENABLED;
  else env.KUBUS_WEB3_ENABLED = value;
  return spawnSync(process.execPath, [script], { env, encoding: 'utf8' });
}

test('store build define accepts only exact false', () => {
  const result = run('false');
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /exactly false/);
});

for (const value of [undefined, '', 'true', 'TRUE', '0', 'no']) {
  test(`store build define rejects ${value === undefined ? 'a missing value' : JSON.stringify(value)}`, () => {
    const result = run(value);
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WEB3_ENABLED to be exactly false/);
  });
}
