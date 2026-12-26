// The Flutter check is split into parts that run side by side. These tests keep the split whole:
// every shard runs, every test file is in one shard, and the check that carries the name waits for
// every part.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { DRAFT_SKIPPED_PARTS, FLUTTER_QUALITY_PARTS, flutterQualityFailures } from './flutter_quality_gate.mjs';
import { findTestFiles, shardFiles } from './flutter_test_shard.mjs';
import { mergeLcov } from './merge_lcov.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const workflow = readFileSync(resolve(root, '.github/workflows/pr-validation.yml'), 'utf8').replaceAll('\r\n', '\n');
const jobNames = [...workflow.slice(workflow.indexOf('\njobs:')).matchAll(/^ {2}([a-z_]+):$/gm)].map((match) => match[1]);
const job = (name) => {
  const start = workflow.indexOf(`\n  ${name}:\n`);
  assert.ok(start >= 0, `${name} job exists`);
  const next = jobNames[jobNames.indexOf(name) + 1];
  return workflow.slice(start, next ? workflow.indexOf(`\n  ${next}:\n`) : undefined);
};
const shards = () => job('flutter_tests').match(/^ {8}shard: \[([\d, ]+)\]$/m)[1].split(',').map(Number);

test('split: the shard list is complete from 0 to N-1 and N is the matrix size', () => {
  const list = shards();
  assert.ok(list.length > 1);
  assert.deepEqual(list, list.map((_, index) => index));
  const tests = job('flutter_tests');
  assert.match(tests, /fail-fast: false/);
  assert.match(tests, /SHARD_TOTAL: \$\{\{ strategy\.job-total \}\}/);
  assert.match(tests, /SHARD_INDEX: \$\{\{ matrix\.shard \}\}/);
  assert.match(tests, /flutter_test_shard\.mjs --total "\$SHARD_TOTAL" --index "\$SHARD_INDEX"/);
  assert.doesNotMatch(tests, /^ {8}(include|exclude):/m, 'an include or exclude would change the matrix size');
});

test('split: every test file that flutter test discovers is in exactly one shard', () => {
  const discovered = readdirSync(resolve(root, 'test'), { recursive: true })
    .map((path) => `test/${path.replaceAll('\\', '/')}`)
    .filter((path) => path.endsWith('_test.dart'))
    .sort();
  assert.ok(discovered.length > 0);
  assert.deepEqual(findTestFiles(root), discovered);
  const total = shards().length;
  const dealt = shards().flatMap((index) => shardFiles(discovered, total, index));
  assert.equal(dealt.length, discovered.length);
  assert.deepEqual([...dealt].sort(), discovered);
  assert.throws(() => shardFiles(discovered, total, total), /Invalid shard index/);
  assert.throws(() => shardFiles(discovered, 0, 0), /Invalid shard total/);
  const script = resolve(root, 'scripts/ci/flutter_test_shard.mjs');
  for (const args of [[], ['--total', '4'], ['--total', '', '--index', '0']]) {
    const run = spawnSync(process.execPath, [script, ...args], { cwd: root, encoding: 'utf8' });
    assert.notEqual(run.status, 0, `${args.join(' ')} must not pass`);
    assert.equal(run.stdout, '');
  }
});

test('split: the named check needs every part and runs even when a part failed', () => {
  const final = job('flutter_quality');
  assert.match(final, /^ {4}name: Flutter analysis, lint, format, and tests$/m);
  const needs = final.match(/^ {4}needs: \[([^\]]+)\]$/m)[1].split(',').map((name) => name.trim());
  const parts = jobNames.filter((name) => name.startsWith('flutter_') && name !== 'flutter_quality');
  assert.deepEqual([...FLUTTER_QUALITY_PARTS].sort(), [...parts].sort(), 'the gate judges every part');
  assert.deepEqual([...needs].sort(), ['changes', 'guardrails', ...parts].sort());
  assert.ok(final.includes("if: ${{ always() && (needs.changes.outputs.full == 'true' || needs.changes.outputs.frontend == 'true') }}"));
  assert.ok(final.includes('NEEDS_JSON: ${{ toJSON(needs) }}'));
  assert.match(final, /run: node scripts\/ci\/flutter_quality_gate\.mjs/);
  assert.doesNotMatch(final, /continue-on-error/);
  for (const part of parts) {
    assert.doesNotMatch(job(part), /continue-on-error/, part);
    assert.match(job(part), /needs\.changes\.outputs\.full == 'true' \|\| needs\.changes\.outputs\.frontend == 'true'/, part);
  }
});

test('split: a failed, cancelled, missing or wrongly skipped part fails the check', () => {
  const passed = Object.fromEntries(FLUTTER_QUALITY_PARTS.map((part) => [part, { result: 'success' }]));
  for (const tier of ['full', 'draft']) {
    assert.deepEqual(flutterQualityFailures(passed, tier), []);
    for (const part of FLUTTER_QUALITY_PARTS) {
      for (const result of ['failure', 'cancelled', undefined]) {
        assert.equal(flutterQualityFailures({ ...passed, [part]: { result } }, tier).length, 1, `${tier} ${part} ${result}`);
      }
      const skipped = flutterQualityFailures({ ...passed, [part]: { result: 'skipped' } }, tier);
      assert.equal(skipped.length, tier === 'draft' && DRAFT_SKIPPED_PARTS.includes(part) ? 0 : 1, `${tier} ${part} skipped`);
    }
  }
  assert.equal(flutterQualityFailures({ ...passed, flutter_motion: { result: 'skipped' } }, '').length, 1);
  const script = resolve(root, 'scripts/ci/flutter_quality_gate.mjs');
  const run = (needs) => spawnSync(process.execPath, [script], {
    env: { ...process.env, NEEDS_JSON: JSON.stringify(needs), TIER: 'full' },
    encoding: 'utf8',
  });
  assert.equal(run(passed).status, 0);
  assert.notEqual(run({ ...passed, flutter_tests: { result: 'failure' } }).status, 0);
  assert.notEqual(run({}).status, 0);
});

test('split: the coverage artifact is one merged report of all shards', () => {
  const first = 'SF:lib/a.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n';
  const second = 'SF:lib/a.dart\r\nDA:2,3\r\nDA:1,0\r\nLF:2\r\nLH:1\r\nend_of_record\r\nSF:lib/b.dart\r\nDA:4,0\r\nLF:1\r\nLH:0\r\nend_of_record\r\n';
  assert.equal(mergeLcov([first, second]),
    'SF:lib/a.dart\nDA:1,1\nDA:2,3\nLF:2\nLH:2\nend_of_record\nSF:lib/b.dart\nDA:4,0\nLF:1\nLH:0\nend_of_record\n');
  assert.throws(() => mergeLcov(['SF:lib/a.dart\nBRDA:1,0,0,1\nend_of_record\n']), /Unsupported lcov record/);
  const directory = mkdtempSync(join(tmpdir(), 'kubus-lcov-'));
  try {
    mkdirSync(join(directory, 'part'));
    writeFileSync(join(directory, 'part', 'lcov.info'), first);
    const run = spawnSync(process.execPath, [resolve(root, 'scripts/ci/merge_lcov.mjs'), 'coverage/lcov.info', 'part/lcov.info'], { cwd: directory });
    assert.equal(run.status, 0);
    assert.equal(readFileSync(join(directory, 'coverage', 'lcov.info'), 'utf8'), first);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
  assert.match(job('flutter_tests'), /name: flutter-coverage-part-\$\{\{ github\.sha \}\}-\$\{\{ matrix\.shard \}\}/);
  const final = job('flutter_quality');
  assert.match(final, /pattern: flutter-coverage-part-\$\{\{ github\.sha \}\}-\*/);
  assert.match(final, /merge_lcov\.mjs coverage\/lcov\.info coverage-parts\/\*\/lcov\.info/);
  assert.match(final, /name: flutter-coverage-\$\{\{ github\.sha \}\}\n/);
  // Golden failure images of two parts must never share an artifact name.
  const goldens = [...workflow.matchAll(/name: (flutter-golden-comparisons-.+)$/gm)].map((match) => match[1]);
  assert.deepEqual(goldens, [
    'flutter-golden-comparisons-${{ github.sha }}-shard-${{ matrix.shard }}',
    'flutter-golden-comparisons-${{ github.sha }}-contracts',
  ]);
});
