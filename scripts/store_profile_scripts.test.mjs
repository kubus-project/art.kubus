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
import { FORBIDDEN_STORE_ARTIFACT_PATTERNS } from './store_profile_contract.mjs';

const root = () => mkdtempSync(join(tmpdir(), 'kubus-store-scripts-'));
const run = (script, args, cwd) => spawnSync(
  process.execPath,
  [script, ...args],
  { cwd, encoding: 'utf8' },
);

test('store web3 gates leave no forbidden literal in the gate source', () => {
  const paths = [
    'lib/features/web3/web3_entry_gate.dart',
    'lib/features/web3/web3_announcement_filter.dart',
  ];
  for (const path of paths) {
    const source = readFileSync(new URL(`../${path}`, import.meta.url), 'utf8')
      .toLowerCase();
    for (const entry of FORBIDDEN_STORE_ARTIFACT_PATTERNS) {
      if (entry.kind !== 'literal') continue;
      assert.equal(
        source.includes(entry.pattern.toLowerCase()),
        false,
        `${path} contains forbidden store literal: ${entry.pattern}`,
      );
    }
  }
});

test('the onboarding enum does not expose a store wallet entry name', () => {
  const screen = readFileSync(
    new URL('../lib/screens/onboarding/onboarding_flow_screen.dart', import.meta.url),
    'utf8',
  );
  const service = readFileSync(
    new URL('../lib/services/auth_onboarding_service.dart', import.meta.url),
    'utf8',
  );
  assert.match(screen, /^  walletSetup,$/m);
  assert.doesNotMatch(screen, /^  walletConnect,$/m);
  assert.match(
    screen,
    /AuthOnboardingService\.persistedStepId\(/,
  );
  assert.match(
    screen,
    /AuthOnboardingService\.normalizeStepId\(widget\.initialStepId\)/,
  );
  assert.match(
    service,
    /accountStepIdsFor\(\{required bool web3Enabled\}\)/,
  );
  assert.match(
    service,
    /String normalizeStepId\(String\? value, \{bool\? web3Enabled\}\)/,
  );
  const legacyStepId = String.fromCharCode(
    119, 97, 108, 108, 101, 116, 67, 111, 110, 110, 101, 99, 116,
  );
  assert.equal(screen.includes(legacyStepId), false);
  assert.equal(service.includes(legacyStepId), false);
  assert.match(service, /if \(web3Enabled\) 'walletSetup'/);
  assert.match(
    service,
    /return walletEnabled \? 'walletSetup' : 'account'/,
  );
  assert.match(service, /\.map\(normalizeStepId\)/);
  assert.match(screen, /progress\.completedSteps\s*\.map\(_stepFromId\)/);
  assert.match(screen, /progress\.deferredSteps\s*\.map\(_stepFromId\)/);
});

test('store suspension copy does not mention a wallet', () => {
  const english = JSON.parse(readFileSync(
    new URL('../lib/l10n/app_en.arb', import.meta.url),
    'utf8',
  ));
  const slovenian = JSON.parse(readFileSync(
    new URL('../lib/l10n/app_sl.arb', import.meta.url),
    'utf8',
  ));
  const provider = readFileSync(
    new URL('../lib/providers/security_gate_provider.dart', import.meta.url),
    'utf8',
  );

  assert.doesNotMatch(english.authAccountSuspendedMessageStore, /wallet/i);
  assert.doesNotMatch(slovenian.authAccountSuspendedMessageStore, /denarn/i);
  assert.match(
    provider,
    /AppConfig\.web3Enabled\s*\?\s*l10n\.authAccountSuspendedMessage\s*:\s*l10n\.authAccountSuspendedMessageStore/,
  );
});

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
