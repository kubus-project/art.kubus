import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, copyFileSync, readFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import test from 'node:test';

for (const flag of [undefined, 'false', 'true', 'TRUE', 'invalid']) {
  test(`public build Community flag ${flag ?? 'default'}`, () => {
    const root = mkdtempSync(join(tmpdir(), 'kubus-community-build-'));
    try {
      mkdirSync(join(root, 'scripts'));
      mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
      copyFileSync(new URL('./prepare_public_build_config.mjs', import.meta.url), join(root, 'scripts', 'prepare_public_build_config.mjs'));
      const env = { ...process.env, KUBUS_BUILD_PROFILE: 'web', KUBUS_WEB3_ENABLED: 'true', KUBUS_BACKEND_URL: 'https://api.example.test',
        KUBUS_GOOGLE_CLIENT_ID: 'public-client', KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
        KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com' };
      delete env.KUBUS_COMMUNITY_MULTI_MEDIA_ENABLED;
      delete env.KUBUS_APP_VERSION;
      delete env.KUBUS_BUILD_NUMBER;
      delete env.KUBUS_BUILD_DATE;
      if (flag !== undefined) env.KUBUS_COMMUNITY_MULTI_MEDIA_ENABLED = flag;
      const result = spawnSync(process.execPath, [join(root, 'scripts', 'prepare_public_build_config.mjs')], { env, encoding: 'utf8' });
      assert.equal(result.status, flag === 'invalid' ? 1 : 0, result.stderr);
      if (flag === 'invalid') return;
      const defines = JSON.parse(readFileSync(join(root, '.dart_tool', 'public-build-defines.json')));
      // Enabled unless a build explicitly passes false (the rollback switch).
      assert.equal(defines.COMMUNITY_MULTI_MEDIA_ENABLED, flag === undefined ? true : flag.toLowerCase() === 'true');
      assert.equal(typeof defines.COMMUNITY_MULTI_MEDIA_ENABLED, 'boolean');
      assert.equal(defines.KUBUS_BACKEND_URL, env.KUBUS_BACKEND_URL);
      assert.equal(defines.ANALYTICS_APP_ENABLED, true);
    } finally { rmSync(root, { recursive: true, force: true }); }
  });
}

for (const flag of [undefined, 'false', 'true', 'invalid']) {
  test(`public build Community video autoplay ${flag ?? 'default'}`, () => {
    const root = mkdtempSync(join(tmpdir(), 'kubus-autoplay-build-'));
    try {
      mkdirSync(join(root, 'scripts'));
      mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
      copyFileSync(new URL('./prepare_public_build_config.mjs', import.meta.url), join(root, 'scripts', 'prepare_public_build_config.mjs'));
      const env = { ...process.env, KUBUS_BUILD_PROFILE: 'web', KUBUS_WEB3_ENABLED: 'true', KUBUS_BACKEND_URL: 'https://api.example.test',
        KUBUS_GOOGLE_CLIENT_ID: 'public-client', KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
        KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com' };
      delete env.KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED;
      delete env.KUBUS_APP_VERSION;
      delete env.KUBUS_BUILD_NUMBER;
      delete env.KUBUS_BUILD_DATE;
      if (flag !== undefined) env.KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED = flag;
      const result = spawnSync(process.execPath, [join(root, 'scripts', 'prepare_public_build_config.mjs')], { env, encoding: 'utf8' });
      assert.equal(result.status, flag === 'invalid' ? 1 : 0, result.stderr);
      if (flag === 'invalid') return;
      const defines = JSON.parse(readFileSync(join(root, '.dart_tool', 'public-build-defines.json')));
      // On by default in every build; a build passes false only as a kill switch.
      assert.equal(defines.COMMUNITY_VIDEO_AUTOPLAY_ENABLED, flag === undefined ? true : flag === 'true');
    } finally { rmSync(root, { recursive: true, force: true }); }
  });
}

const workflow = (name) => readFileSync(new URL(`../.github/workflows/${name}`, import.meta.url), 'utf8');

for (const name of ['web-artifact.yml', 'deploy-development.yml', 'release-production.yml']) {
  test(`${name} defaults Community multi-media to enabled`, () => {
    const text = workflow(name);
    assert.match(text, /community_multi_media_enabled:[\s\S]*?required: false\s+default: true\s+type: boolean/);
  });
}

test('development push builds are enabled and only a manual dispatch can opt out', () => {
  // A push carries no inputs, so a bare `inputs.x == true` would silently build
  // the disabled variant.
  assert.match(
    workflow('deploy-development.yml'),
    /community_multi_media_enabled: \$\{\{ github\.event_name != 'workflow_dispatch' \|\| inputs\.community_multi_media_enabled \}\}/,
  );
});

test('the artifact records the capability it was built with', () => {
  assert.match(workflow('web-artifact.yml'), /kubus-community-build\.json[\s\S]*COMMUNITY_MULTI_MEDIA_ENABLED: defines\.COMMUNITY_MULTI_MEDIA_ENABLED/);
});

for (const flag of [undefined, 'false', 'true', 'invalid']) {
  test(`public build Community video posters ${flag ?? 'default'}`, () => {
    const root = mkdtempSync(join(tmpdir(), 'kubus-posters-build-'));
    try {
      mkdirSync(join(root, 'scripts'));
      mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
      copyFileSync(new URL('./prepare_public_build_config.mjs', import.meta.url), join(root, 'scripts', 'prepare_public_build_config.mjs'));
      const env = { ...process.env, KUBUS_BUILD_PROFILE: 'web', KUBUS_WEB3_ENABLED: 'true', KUBUS_BACKEND_URL: 'https://api.example.test',
        KUBUS_GOOGLE_CLIENT_ID: 'public-client', KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
        KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com' };
      delete env.KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED;
      delete env.KUBUS_APP_VERSION;
      delete env.KUBUS_BUILD_NUMBER;
      delete env.KUBUS_BUILD_DATE;
      if (flag !== undefined) env.KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED = flag;
      const result = spawnSync(process.execPath, [join(root, 'scripts', 'prepare_public_build_config.mjs')], { env, encoding: 'utf8' });
      assert.equal(result.status, flag === 'invalid' ? 1 : 0, result.stderr);
      if (flag === 'invalid') return;
      const defines = JSON.parse(readFileSync(join(root, '.dart_tool', 'public-build-defines.json')));
      // On by default; a build passes false only as a kill switch for poster capture and upload.
      assert.equal(defines.COMMUNITY_VIDEO_POSTERS_ENABLED, flag === undefined ? true : flag === 'true');
    } finally { rmSync(root, { recursive: true, force: true }); }
  });
}

// An unset repository variable reaches the script as an empty string, which must mean the default.
test('an empty repository variable keeps both video switches on', () => {
  const root = mkdtempSync(join(tmpdir(), 'kubus-empty-vars-'));
  try {
    mkdirSync(join(root, 'scripts'));
    mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
    copyFileSync(new URL('./prepare_public_build_config.mjs', import.meta.url), join(root, 'scripts', 'prepare_public_build_config.mjs'));
      const env = { ...process.env, KUBUS_BUILD_PROFILE: 'web', KUBUS_WEB3_ENABLED: 'true', KUBUS_BACKEND_URL: 'https://api.example.test',
      KUBUS_GOOGLE_CLIENT_ID: 'public-client', KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
      KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com',
      KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED: '', KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED: '' };
    const result = spawnSync(process.execPath, [join(root, 'scripts', 'prepare_public_build_config.mjs')], { env, encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
    const defines = JSON.parse(readFileSync(join(root, '.dart_tool', 'public-build-defines.json')));
    assert.equal(defines.COMMUNITY_VIDEO_AUTOPLAY_ENABLED, true);
    assert.equal(defines.COMMUNITY_VIDEO_POSTERS_ENABLED, true);
  } finally { rmSync(root, { recursive: true, force: true }); }
});

// Every release path that runs the prepare step must map both repository variables
// (mobile-release.yml: Android APK, Android store AAB, signed iOS and unsigned iOS).
for (const [name, expected] of [['web-artifact.yml', 1], ['mobile-release.yml', 4], ['ios-unsigned-build.yml', 1]]) {
  test(`${name} maps the video repository variables into every prepare step`, () => {
    const text = workflow(name);
    const autoplay = 'KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED: ${{ vars.KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED }}';
    const posters = 'KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED: ${{ vars.KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED }}';
    assert.equal(text.split(autoplay).length - 1, expected);
    assert.equal(text.split(posters).length - 1, expected);
  });
}

test('the artifact records both video switches it was built with', () => {
  assert.match(workflow('web-artifact.yml'), /COMMUNITY_VIDEO_AUTOPLAY_ENABLED: defines\.COMMUNITY_VIDEO_AUTOPLAY_ENABLED, COMMUNITY_VIDEO_POSTERS_ENABLED: defines\.COMMUNITY_VIDEO_POSTERS_ENABLED/);
});

function runDevelopmentBuild(extra) {
  const root = mkdtempSync(join(tmpdir(), 'kubus-dev-backend-'));
  try {
    mkdirSync(join(root, 'scripts'));
    mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
    copyFileSync(new URL('./prepare_public_build_config.mjs', import.meta.url), join(root, 'scripts', 'prepare_public_build_config.mjs'));
      const env = { ...process.env, KUBUS_BUILD_PROFILE: 'web', KUBUS_WEB3_ENABLED: 'true', KUBUS_BACKEND_URL: 'https://api.kubus.site',
      KUBUS_GOOGLE_CLIENT_ID: 'public-client', KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
      KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com', ...extra };
    for (const name of ['KUBUS_APP_VERSION', 'KUBUS_BUILD_NUMBER', 'KUBUS_BUILD_DATE']) delete env[name];
    if (extra.KUBUS_DEVELOPMENT_BACKEND_URL === undefined) delete env.KUBUS_DEVELOPMENT_BACKEND_URL;
    const result = spawnSync(process.execPath, [join(root, 'scripts', 'prepare_public_build_config.mjs')], { env, encoding: 'utf8' });
    let defines = null;
    if (result.status === 0) defines = JSON.parse(readFileSync(join(root, '.dart_tool', 'public-build-defines.json')));
    return { result, defines };
  } finally { rmSync(root, { recursive: true, force: true }); }
}

test('a development build refuses to build without a staging backend', () => {
  const { result } = runDevelopmentBuild({ KUBUS_REQUIRE_STAGING_BACKEND: 'true' });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /KUBUS_DEVELOPMENT_BACKEND_URL/);
});

for (const bad of [
  'https://api.kubus.site', 'http://staging.example.test',
  'https://localhost', 'https://127.0.0.1', 'https://10.0.0.5', 'https://staging',
  'https://staging.example.test/api', 'https://user:pw@staging.example.test', 'not a url',
]) {
  test(`a development build rejects backend ${bad}`, () => {
    const { result } = runDevelopmentBuild({
      KUBUS_REQUIRE_STAGING_BACKEND: 'true', KUBUS_DEVELOPMENT_BACKEND_URL: bad,
    });
    assert.equal(result.status, 1, result.stderr);
  });
}

test('a development build targets the single staging API origin', () => {
  const { result, defines } = runDevelopmentBuild({
    KUBUS_REQUIRE_STAGING_BACKEND: 'true',
    KUBUS_DEVELOPMENT_BACKEND_URL: 'https://staging-api.example.test',
  });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(defines.BACKEND_BASE_URL, 'https://staging-api.example.test');
  assert.equal(defines.KUBUS_BACKEND_URL, 'https://staging-api.example.test');
});

test('a build that is not deployed is unchanged and ignores the development backend', () => {
  const { result, defines } = runDevelopmentBuild({
    KUBUS_DEVELOPMENT_BACKEND_URL: 'https://staging-api.example.test',
  });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(defines.KUBUS_BACKEND_URL, 'https://api.kubus.site');
  assert.equal(defines.BACKEND_BASE_URL, undefined);
});

test('development deployment explicitly opts into the existing shared API', () => {
  const source = workflow('deploy-development.yml');
  assert.match(source, /require_staging_backend:\s*false\b/);
  const { result, defines } = runDevelopmentBuild({
    KUBUS_REQUIRE_STAGING_BACKEND: 'false',
  });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(defines.KUBUS_BACKEND_URL, 'https://api.kubus.site');
  assert.equal(defines.BACKEND_BASE_URL, undefined);
});

for (const [flag, enabled] of [[undefined, false], ['false', false], ['true', true], ['TRUE', true]]) {
  test(`Support tickets build flag ${flag ?? 'unset'} fails closed`, () => {
    const { result, defines } = runDevelopmentBuild(flag === undefined ? {} : { KUBUS_SUPPORT_TICKETS_ENABLED: flag });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(defines.SUPPORT_TICKETS_ENABLED, enabled);
  });
}

test('an invalid Support tickets flag fails the build', () => {
  const { result } = runDevelopmentBuild({ KUBUS_SUPPORT_TICKETS_ENABLED: 'maybe' });
  assert.equal(result.status, 1);
});

function runPublicConfig(overrides = {}, { web = false } = {}) {
  const root = mkdtempSync(join(tmpdir(), 'kubus-profile-build-'));
  mkdirSync(join(root, 'scripts'));
  mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
  if (web) {
    mkdirSync(join(root, 'web'));
    copyFileSync(new URL('../web/index.html', import.meta.url), join(root, 'web', 'index.html'));
  }
  copyFileSync(
    new URL('./prepare_public_build_config.mjs', import.meta.url),
    join(root, 'scripts', 'prepare_public_build_config.mjs'),
  );
  const env = {
    KUBUS_BUILD_PROFILE: 'web',
    KUBUS_WEB3_ENABLED: 'true',
    KUBUS_BACKEND_URL: 'https://api.example.test',
    KUBUS_GOOGLE_CLIENT_ID: 'public-client',
    KUBUS_GOOGLE_WEB_CLIENT_ID: 'public-web-client',
    KUBUS_GOOGLE_IOS_CLIENT_ID: 'public-ios.apps.googleusercontent.com',
  };
  for (const [name, value] of Object.entries(overrides)) {
    if (value === undefined) delete env[name];
    else env[name] = value;
  }
  const result = spawnSync(
    process.execPath,
    [join(root, 'scripts', 'prepare_public_build_config.mjs'), ...(web ? ['--web'] : [])],
    { env, encoding: 'utf8' },
  );
  const definesPath = join(root, '.dart_tool', 'public-build-defines.json');
  const defines = result.status === 0
    ? JSON.parse(readFileSync(definesPath, 'utf8'))
    : undefined;
  return { root, result, defines };
}

function signedIosProfile(workflowText, action, root) {
  const selector = workflowText.match(/^[ ]{8}id: profile\r?\n[\s\S]*?^[ ]{8}run: \|\r?\n((?:^[ ]{10}[^\r\n]*\r?\n)+)/m)?.[1];
  assert.ok(selector, 'signed iOS has an executable profile selector');
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const output = join(root, 'github-output').replaceAll('\\', '/');
  const jobEnv = join(root, 'github-env').replaceAll('\\', '/');
  const result = spawnSync(bash, ['--noprofile', '--norc', '-c', selector.replaceAll('\r\n', '\n')], {
    env: { ...process.env, IOS_ASC_ACTION: action, GITHUB_OUTPUT: output, GITHUB_ENV: jobEnv },
    encoding: 'utf8',
  });
  assert.equal(result.status, 0, result.error?.message || result.stderr);
  const profile = readFileSync(output, 'utf8').trim().match(/^profile=(\w+)$/)?.[1];
  assert.ok(profile);
  assert.equal(readFileSync(jobEnv, 'utf8').trim(), `KUBUS_BUILD_PROFILE=${profile}`);
  return profile;
}

// The last number counts the steps that are always a store build (the Google Play AAB).
for (const [file, count, storeCount] of [['web-artifact.yml', 1, 0], ['mobile-release.yml', 4, 1], ['ios-unsigned-build.yml', 1, 0]]) {
  test(`${file} supplies a profile at each configuration step`, () => {
    const text = workflow(file);
    const steps = text.split(/^      - /m)
      .filter((step) => /run: node scripts\/prepare_public_build_config\.mjs(?: --web)?\s*$/.test(step.trimEnd()));
    assert.equal(steps.length, count);
    const alwaysStore = steps.filter((step) => /^          KUBUS_WEB3_ENABLED: 'false'$/m.test(step));
    assert.equal(alwaysStore.length, storeCount);
    for (const step of steps) {
      const selection = step.match(/^          KUBUS_BUILD_PROFILE: (.+)$/m)?.[1].trim();
      const signed = selection === '${{ steps.profile.outputs.profile }}';
      for (const action of signed ? ['', 'validate', 'upload'] : ['']) {
        const fixture = mkdtempSync(join(tmpdir(), 'kubus-profile-selection-'));
        try {
          const profile = signed ? signedIosProfile(text, action, fixture) : selection;
          const store = action !== '' || alwaysStore.includes(step);
          const { root, result, defines } = runPublicConfig({
            KUBUS_BUILD_PROFILE: profile,
            KUBUS_WEB3_ENABLED: store ? 'false' : 'true',
            KUBUS_WALLETCONNECT_PROJECT_ID: store ? undefined : 'synthetic-regular-profile',
          }, { web: step.includes('prepare_public_build_config.mjs --web') });
          try {
            assert.equal(result.status, 0, result.stderr);
            assert.equal(profile, store ? 'store' : 'web');
            assert.equal(defines.KUBUS_WEB3_ENABLED, !store);
            assert.equal(defines.KUBUS_WALLETCONNECT_PROJECT_ID, store ? undefined : 'synthetic-regular-profile');
          } finally {
            rmSync(root, { recursive: true, force: true });
          }
        } finally {
          rmSync(fixture, { recursive: true, force: true });
        }
      }
    }
  });
}

test('public build profile is required', () => {
  const { root, result } = runPublicConfig({ KUBUS_BUILD_PROFILE: undefined });
  try {
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_BUILD_PROFILE.*store.*web/i);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('public build profile accepts only store or web', () => {
  const { root, result } = runPublicConfig({ KUBUS_BUILD_PROFILE: 'mobile' });
  try {
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_BUILD_PROFILE.*store.*web/i);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

for (const value of [undefined, '', 'true', '1', 'False', ' false ', 'no']) {
  test(`store profile requires exact KUBUS_WEB3_ENABLED=false (${String(value)})`, () => {
    const { root, result } = runPublicConfig({
      KUBUS_BUILD_PROFILE: 'store',
      KUBUS_WEB3_ENABLED: value,
    });
    try {
      assert.equal(result.status, 1);
      assert.match(result.stderr, /KUBUS_WEB3_ENABLED.*exactly false/i);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
}

test('store profile writes false and omits the WalletConnect project id', () => {
  const { root, result, defines } = runPublicConfig({
    KUBUS_BUILD_PROFILE: 'store',
    KUBUS_WEB3_ENABLED: 'false',
    KUBUS_WALLETCONNECT_PROJECT_ID: undefined,
  });
  try {
    assert.equal(result.status, 0, result.stderr);
    assert.equal(defines.KUBUS_WEB3_ENABLED, false);
    assert.equal(Object.hasOwn(defines, 'KUBUS_WALLETCONNECT_PROJECT_ID'), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('store profile rejects a supplied WalletConnect project id', () => {
  const { root, result } = runPublicConfig({
    KUBUS_BUILD_PROFILE: 'store',
    KUBUS_WEB3_ENABLED: 'false',
    KUBUS_WALLETCONNECT_PROJECT_ID: 'configured-project',
  });
  try {
    assert.equal(result.status, 1);
    assert.match(result.stderr, /KUBUS_WALLETCONNECT_PROJECT_ID.*store/i);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('web profile explicitly keeps web3 enabled and its WalletConnect project id', () => {
  const { root, result, defines } = runPublicConfig({
    KUBUS_BUILD_PROFILE: 'web',
    KUBUS_WEB3_ENABLED: 'true',
    KUBUS_WALLETCONNECT_PROJECT_ID: 'configured-project',
  });
  try {
    assert.equal(result.status, 0, result.stderr);
    assert.equal(defines.KUBUS_WEB3_ENABLED, true);
    assert.equal(defines.KUBUS_WALLETCONNECT_PROJECT_ID, 'configured-project');
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
