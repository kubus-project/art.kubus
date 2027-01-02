import './web_start.test.mjs';
import './flutter_quality_split.test.mjs';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { classifyPaths } from './classify_changed_paths.mjs';
import {
  DRAFT_CHECK_CONTEXT,
  REQUIRED_CHECK_CONTEXT,
  assertDraftTierStillValid,
  checkContextForTier,
  fetchLiveDraft,
  resolveTier,
} from './pr_validation_tier.mjs';
import { describeSkippedJobs, validateJobResults } from './validate_job_results.mjs';
import { validatePrSource } from './validate_pr_source.mjs';
import {
  MAX_ATTEMPTS as GRADLE_RETRY_MAX_ATTEMPTS,
  RETRY_DELAYS_MS as GRADLE_RETRY_DELAYS_MS,
  runWithBoundedRetry,
  shouldRetryDownloadFailure,
} from './gradle_transient_retry.mjs';

const repositoryRoot = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const workflow = (name) => readFileSync(resolve(repositoryRoot, '.github/workflows', name), 'utf8');
function filesUnder(directory) {
  return readdirSync(resolve(repositoryRoot, directory), { withFileTypes: true })
    .flatMap((entry) => {
      const path = join(directory, entry.name);
      return entry.isDirectory() ? filesUnder(path) : [path];
    });
}

test('store owner profiles use the account-filtered posts path', () => {
  const methods = readFileSync(resolve(repositoryRoot,
    'lib/screens/community/profile_screen_methods.dart'), 'utf8');
  assert.match(methods, /CommunityService\.loadAccountPosts\(accountId\)/,
    'the shared owner binding keeps the account author filter');
  const owner = readFileSync(resolve(repositoryRoot,
    'lib/screens/community/owner_profile_base.dart'), 'utf8');
  assert.match(owner, /ownerData\.bind\(profileProvider\)/);
  assert.match(owner, /ownerData\.loadUserPosts\(context\)/);
  for (const file of ['lib/screens/community/profile_screen.dart',
    'lib/screens/desktop/community/desktop_profile_screen.dart']) {
    const source = readFileSync(resolve(repositoryRoot, file), 'utf8');
    assert.match(source, /\bOwnerProfileBase\b/, file);
    assert.doesNotMatch(source, /loadUserPosts|loadAccountPosts/, file);
  }
});

test('chat auth binding reads wallet identity only when Web3 is enabled', () => {
  const source = readFileSync(resolve(repositoryRoot, 'lib/providers/chat_provider_lifecycle_helpers.dart'), 'utf8');
  const bind = source.slice(source.indexOf('void _chatProviderBindAuthContext('));
  assert.match(bind, /if \(AppConfig\.web3Enabled\) \{\s+final profileWallet/);
});

test('named auth routes and sign-in handoff keep wallet-free capability scopes in store builds', () => {
  const main = readFileSync(resolve(repositoryRoot, 'lib/main.dart'), 'utf8');
  const signInRoute = main.slice(main.indexOf("'/sign-in': (context)"), main.indexOf("'/register': (context)"));
  const onboardingRoute = main.slice(main.indexOf("'/onboarding': (context)"), main.indexOf("'/secure-account': (context)"));
  const signIn = readFileSync(resolve(repositoryRoot, 'lib/screens/auth/sign_in_screen.dart'), 'utf8');
  const postAuth = signIn.slice(signIn.indexOf('Widget _buildPostAuthLoading()'), signIn.indexOf('Widget _buildAuthForm('));
  assert.match(signInRoute, /requirements:\s+savedRequirements \?\? ProtectedActionRequirements\.accountOnly/);
  assert.match(onboardingRoute, /requirements: requirements,/);
  assert.match(postAuth, /requirements: widget\.requirements,/);
});

function extractStoreBuildArgs(content, platform, defineFile) {
  const command = platform === 'android' ? 'flutter build apk' : 'flutter build ipa';
  const commandIndex = content.indexOf(`${command} "${'${build_args[@]}'}"`);
  assert.ok(commandIndex >= 0, `${platform} Flutter build command exists`);
  const argsStart = content.lastIndexOf('build_args=(', commandIndex);
  const argsEnd = content.indexOf(')', argsStart);
  assert.ok(argsStart >= 0 && argsEnd > argsStart, `${platform} build_args array exists`);
  const block = content.slice(argsStart + 'build_args=('.length, argsEnd);
  const args = block.split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => line.startsWith('"') && line.endsWith('"') ? line.slice(1, -1) : line)
    .map((argument) => argument
      .replace(/\$\{\{\s*steps\.metadata\.outputs\.version\s*\}\}/g, '0.8.8')
      .replace(/\$\{\{\s*steps\.metadata\.outputs\.build_number\s*\}\}/g, '263390001')
      .replace('.dart_tool/public-build-defines.json', defineFile));
  const validationCommand = content.slice(argsStart, commandIndex);
  assert.match(validationCommand, /node scripts\/assert_store_build_define\.mjs "\$\{build_args\[@\]\}"/);
  assert.ok(content.slice(commandIndex).startsWith(`${command} "\${build_args[@]}"`));
  return args;
}
// Evaluates the `required` job's name expression in pr-validation.yml for a given tier output, as
// the Actions runner does: `${{ needs.changes.outputs.tier == 'draft' && 'A' || 'B' }}`. The
// accepted shape is deliberately narrow so a rewrite of the expression has to update this contract.
function requiredJobContext(tier) {
  const content = workflow('pr-validation.yml');
  const job = content.slice(content.indexOf('\n  required:'));
  const match = job.match(/\n    name: \$\{\{ needs\.changes\.outputs\.tier == '([^']+)' && '([^']+)' \|\| '([^']+)' \}\}/);
  assert.ok(match, 'required job name must be the draft/required context expression');
  const [, draftTier, draftName, requiredName] = match;
  assert.equal(draftTier, 'draft');
  assert.equal(draftName, DRAFT_CHECK_CONTEXT);
  assert.equal(requiredName, REQUIRED_CHECK_CONTEXT);
  return tier === draftTier ? draftName : requiredName;
}
const deployAction = () => readFileSync(resolve(repositoryRoot, '.github/actions/deploy-web-artifact/action.yml'), 'utf8');

test('web tools precede capability probes, bootstrap and live access on the pinned host', () => {
  const action = deployAction();
  let last = -1;
  for (const token of ['package_web_tools.sh', 'id: upload_tools', 'Verify remote physical deployment capabilities',
    'sh "$installer" install-tools', 'probe="$RELEASE_ROOT/', 'Upload approved bootstrap helper', 'id: incoming', 'id: promote']) {
    const index = action.indexOf(token);
    assert.ok(index > last, token);
    last = index;
  }
  const upload = action.split('id: upload_tools')[1].split('    - name:')[0];
  assert.match(upload, /appleboy\/scp-action@[a-f0-9]{40}/);
  assert.match(upload, /fingerprint: .*inputs.sftp_host_fingerprint/);
  assert.match(upload, /\/tools\/\.upload-.*inputs.source_sha.*github.run_id.*github.run_attempt/);
  assert.doesNotMatch(upload, /overwrite: true/);
  assert.match(action, /WEB_HELPER_SHA256.*installer.*sha256sum -c -/);
  for (const name of ['Verify remote physical', 'Bootstrap atomic', 'Prepare versioned incoming', 'Finalize successful']) {
    const step = action.split('    - name: ' + name)[1].split('    - name:')[0];
    assert.ok(step.includes('. "$RELEASE_ROOT/tools/$SOURCE_SHA/atomic_web_release.sh"'), name);
  }
  assert.match(action, /web_tools_only=1\s+\. "[^"]+"\s+if ! cmp -s/);
  assert.match(action, /Amazon regions.*us-east-1.*us-west-2.*Rerun the failed job.*Azure/);
});

test('successful web release retains its host-side rollback command outside httpdocs', () => {
  const action = deployAction();
  assert.match(action, /\$RELEASE_ROOT\/host-scripts\/\$SOURCE_SHA\.sh/);
  assert.match(action, /chmod 700 "\$RELEASE_ROOT\/host-scripts\/\$SOURCE_SHA\.sh"/);
  assert.match(action, /cmp -s .*host-scripts[\s\S]*INCOMING_DIR\/verified[\s\S]*Warning: kept rollback helper[\s\S]*exit 1/);
  const heartbeat = readFileSync(resolve(repositoryRoot, 'scripts/deploy/with_web_heartbeat.sh'), 'utf8');
  assert.match(heartbeat, /incoming-\$SOURCE_SHA-\$DEPLOY_ATTEMPT\/atomic_web_release\.sh heartbeat/);
  assert.ok(action.indexOf('host-scripts/$SOURCE_SHA.sh') < action.lastIndexOf('rm -rf "$INCOMING_DIR"'));
});

test('pre-switch cleanup runs even after cancellation, from trusted code independent of upload', () => {
  const action = deployAction();
  const step = action.split('id: discard_upload')[1]?.split('    - name:')[0];
  assert.ok(step);
  assert.match(step, /always\(\).*steps\.incoming\.outcome/);
  assert.match(step, /continue-on-error: true/);
  assert.match(step, /script_path: scripts\/deploy\/atomic_web_release.sh/);
  assert.match(step, /fingerprint: .*inputs.sftp_host_fingerprint/);
  assert.ok(step.includes('CLEANUP_ATTEMPT: ${{ github.run_id }}-${{ github.run_attempt }}'));
  assert.match(action, /steps.discard_upload.outcome == 'failure'.*\n.*\n.*::warning::/);
  assert.equal(action.match(/atomic_web_release\.sh" prepare "\$\{\{ github.run_id/g)?.length, 2);
});

test('heartbeat SSH is proved before the last head check and closed even on cancellation', () => {
  const action = deployAction();
  const setup = action.indexOf('open_smoke_ssh_egress.sh --agent-only');
  assert.ok(setup > 0 && setup < action.indexOf('id: switch_current'));
  const agent = action.split('id: heartbeat_agent')[1].split('    - name:')[0];
  assert.match(agent, /SMOKE_EGRESS_STATE_DIR: .*runner.temp.*\/web-heartbeat/);
  assert.ok(agent.includes('SFTP_HOST_FINGERPRINT: ${{ inputs.sftp_host_fingerprint }}'));
  const opener = readFileSync(resolve(repositoryRoot, 'scripts/deploy/open_smoke_ssh_egress.sh'), 'utf8');
  const proof = opener.split('== --agent-only')[1].split('fi\n')[0];
  assert.match(proof, /ssh -n[\s\S]*StrictHostKeyChecking=yes[\s\S]*UserKnownHostsFile=.*known_hosts[\s\S]* true/);
  const runner = readFileSync(resolve(repositoryRoot, 'scripts/deploy/with_web_heartbeat.sh'), 'utf8');
  assert.doesNotMatch(runner, /open_smoke_ssh_egress/);
  assert.match(runner, /RUNNER_TEMP\/web-heartbeat/);
  const cleanup = action.split('id: production_smoke')[1].split('    - name:').find(step => step.includes('/web-heartbeat'));
  assert.match(cleanup, /always\(\)[\s\S]*close_smoke_ssh_egress\.sh/);
});

test('post-promotion egress cleans up failed attempts and fails closed after three tries', () => {
  const step = deployAction().split('Open verified SSH smoke egress')[1].split('    - name:')[0];
  const script = step.replaceAll('\r\n', '\n').split('run: |\n')[1];
  assert.ok(script);
  const stub = `
    sleep() { :; }
    bash() {
      case "$1" in
        */open_smoke_ssh_egress.sh) printf open; [[ $attempt == "$SUCCESS_ON" ]] ;;
        */close_smoke_ssh_egress.sh) printf close ;;
        *) exit 99 ;;
      esac
    }
  `;
  const bash = process.env.BASH_BIN || (process.platform === 'win32' ? 'C:/Program Files/Git/bin/bash.exe' : 'bash');
  for (const [success, status, calls] of [[2, 0, 'opencloseopen'], [4, 1, 'opencloseopencloseopenclose']]) {
    const result = spawnSync(bash, ['--noprofile', '--norc', '-e', '-c', stub + script], {
      env: { ...process.env, SUCCESS_ON: String(success) }, encoding: 'utf8',
    });
    assert.equal(result.status, status, result.stderr);
    assert.equal(result.stdout, calls);
  }
});

test('the promoting job renews its own lease throughout smoke and live verification', () => {
  const action = deployAction();
  for (const [id, scripts] of [
    ['development_smoke', 'smoke_development_web.sh'],
    ['production_smoke', 'smoke_production_web.sh scripts/deploy/verify_live_web.sh'],
  ]) {
    const step = action.split('id: ' + id)[1].split('    - name:')[0];
    assert.ok(step.includes('with_web_heartbeat.sh scripts/deploy/' + scripts));
    assert.doesNotMatch(step, /SFTP_PRIVATE_KEY/);
    assert.ok(step.includes('${{ github.run_id }}-${{ github.run_attempt }}'));
  }
});

test('smoke limits shell, takeover and SEO reads including response bodies', () => {
  const source = file => readFileSync(resolve(repositoryRoot, 'scripts', file), 'utf8');
  for (const file of ['deploy/smoke_production_web.sh', 'deploy/smoke_development_web.sh']) {
    const calls = source(file).split('\n').filter(line => /\bcurl /.test(line) && !line.trim().startsWith('#'));
    assert.ok(calls.length > 0 && calls.every(line => /--max-time [1-9]/.test(line)), file);
  }
  assert.match(source('deploy/verify_live_web.sh'), /curl .*--max-time [1-9]/);
  for (const file of ['qa/public_flutter_takeover_smoke.mjs', 'qa/production_seo_contract.mjs']) {
    const client = source(file);
    assert.ok(client.includes('AbortSignal.timeout('), file);
    assert.ok(client.includes('timeout: TIMEOUT_MS'), file);
  }
});

test('Netcup artifact serves raw WebAssembly without precompressed rewrite companions', () => {
  const artifactWorkflow = workflow('web-artifact.yml');
  const htaccess = readFileSync(resolve(repositoryRoot, 'web/.htaccess'), 'utf8');
  assert.match(artifactWorkflow, /Netcup-compatible WebAssembly/);
  assert.match(artifactWorkflow, /-name '\*\.wasm\.br'/);
  assert.match(artifactWorkflow, /-name '\*\.wasm\.gz'/);
  assert.doesNotMatch(artifactWorkflow, /brotli -f|gzip -n -kf/);
  assert.doesNotMatch(htaccess, /Content-Encoding br|Content-Encoding gzip|REQUEST_FILENAME\.br|REQUEST_FILENAME\.gz/);
});

test('documentation-only changes avoid platform compilation', () => {
  const result = classifyPaths(['docs/README.md', 'CONTRIBUTING.md']);
  assert.equal(result.docs, true);
  assert.equal(result.android, false);
  assert.equal(result.ios, false);
  assert.equal(result.web, false);
  assert.equal(result.full, false);
});

test('agent instructions select documentation and governance checks', () => {
  const result = classifyPaths(['lib/screens/AGENTS.md']);
  assert.equal(result.agents, true);
  assert.equal(result.docs, true);
  assert.equal(result.ci, true);
  assert.equal(result.full, false);
});

test('shared Flutter inputs select web and both mobile platforms', () => {
  const result = classifyPaths(['lib/main.dart']);
  assert.equal(result.frontend, true);
  assert.equal(result.web, true);
  assert.equal(result.android, true);
  assert.equal(result.ios, true);
});

test('platform-only and web-only changes stay isolated', () => {
  assert.equal(classifyPaths(['android/app/build.gradle']).ios, false);
  assert.equal(classifyPaths(['ios/Runner/Info.plist']).android, false);
  const web = classifyPaths(['web/index.html']);
  assert.equal(web.web, true);
  assert.equal(web.android, false);
  assert.equal(web.ios, false);
});

test('workflow and unknown paths fail safe to full validation', () => {
  assert.equal(classifyPaths(['.github/workflows/pr-validation.yml']).full, true);
  assert.equal(classifyPaths(['unexpected-root-file.bin']).full, true);
});

test('deployment changes select web and deployment contracts', () => {
  const result = classifyPaths(['scripts/deploy/atomic_web_release.sh']);
  assert.equal(result.deployment, true);
  assert.equal(result.web, true);
});

test('integration PRs accept topic branches but not protected branches', () => {
  assert.equal(validatePrSource({ eventName: 'pull_request', baseRef: 'dev', headRef: 'fix/a', headRepository: 'fork/repo', repository: 'kubus-project/art.kubus' }).tier, 'integration');
  assert.throws(() => validatePrSource({ eventName: 'pull_request', baseRef: 'dev', headRef: 'master', headRepository: 'kubus-project/art.kubus', repository: 'kubus-project/art.kubus' }));
});

test('master provenance permits same-repository dev and hotfix only', () => {
  const common = { eventName: 'pull_request', baseRef: 'master', headRepository: 'kubus-project/art.kubus', repository: 'kubus-project/art.kubus' };
  assert.equal(validatePrSource({ ...common, headRef: 'dev' }).tier, 'release');
  assert.equal(validatePrSource({ ...common, headRef: 'hotfix/urgent-fix' }).tier, 'hotfix');
  assert.throws(() => validatePrSource({ ...common, headRef: 'feature/nope' }));
  assert.throws(() => validatePrSource({ ...common, headRef: 'dev', headRepository: 'fork/art.kubus' }));
});

test('aggregate accepts success/skipped and rejects failure, cancellation, or missing jobs', () => {
  const full = { tier: 'full' };
  validateJobResults({ a: { result: 'success' }, b: { result: 'skipped' } }, ['a', 'b'], full);
  assert.throws(() => validateJobResults({ a: { result: 'failure' } }, ['a'], full));
  assert.throws(() => validateJobResults({ a: { result: 'cancelled' } }, ['a'], full));
  assert.throws(() => validateJobResults({}, ['a'], full));
});

test('PR validation is deployment-secret-free and has a stable aggregate', () => {
  const content = workflow('pr-validation.yml');
  assert.match(content, /branches:\s*\[dev, master\]/);
  assert.equal(requiredJobContext('full'), 'PR validation required');
  assert.doesNotMatch(content, /pull_request_target|workflow_run/);
  assert.doesNotMatch(content, /SFTP_|HTTP_BASIC_|SIGNING_|APPLE_/);
});

test('PR validation installs php-curl with the gateway runtime: the origin fetch needs curl_init', () => {
  // web/seo-proxy.php answers 503 for every public path without curl, so the gateway tests need the extension.
  const content = workflow('pr-validation.yml');
  assert.match(content, /apt-get install -y --no-install-recommends php-cli php-curl /);
  const gatewayStep = content.slice(content.indexOf('- name: Run the PHP gateway tests'));
  assert.match(gatewayStep, /node --test test\/seo_proxy_gateway\.test\.js/);
});

test('PR validation runs the deployment contracts with host tools and with the BusyBox a release ships', () => {
  const guardrails = jobBlock(workflow('pr-validation.yml'), 'guardrails');
  const steps = guardrails.split('\n      - ').filter((step) => /verify:ci|verify:deploy/.test(step));
  assert.equal(steps.length, 2);
  for (const step of steps) {
    assert.match(step, /if: \$\{\{ needs\.changes\.outputs\.full == 'true' \|\| needs\.changes\.outputs\.deployment == 'true' \}\}/);
  }
  assert.match(steps[0], /run: npm run verify:ci/);
  assert.match(steps[1], /package_web_tools\.sh\n\s+KUBUS_TEST_BUSYBOX="\$PWD\/web-tools\/busybox" npm run verify:deploy/);
});

test('PR validation runs store-profile tests with Web3 disabled', () => {
  const content = workflow('pr-validation.yml');
  const start = content.indexOf('\n  flutter_contracts:');
  const end = content.indexOf('\n  flutter_motion:', start);
  assert.ok(start >= 0 && end > start, 'Flutter contracts job exists');
  const flutter = content.slice(start, end);
  const stepStart = flutter.indexOf('- name: Store-profile tests in disabled profile');
  assert.ok(stepStart >= 0, 'store-profile test step exists in flutter_contracts');
  const nextStep = flutter.indexOf('\n      - ', stepStart);
  const step = flutter.slice(stepStart, nextStep < 0 ? undefined : nextStep);
  assert.match(
    step,
    /run:\s*(?:\|\s*)?flutter test --dart-define=KUBUS_WEB3_ENABLED=false test\/store_profile(?:\s|$)/,
    'store-profile step must run the suite with KUBUS_WEB3_ENABLED=false',
  );
});

test('PR validation type-checks lib against the store stand-ins before the Android build', () => {
  const content = workflow('pr-validation.yml');
  const android = content.slice(content.indexOf('\n  android:'), content.indexOf('\n  ios:'));
  const start = android.indexOf('- name: Type-check the store profile');
  const build = android.indexOf('- run: flutter build apk --release');
  assert.ok(start >= 0 && start < build, 'the store type check runs before the standard Android build');
  const step = android.slice(start, android.indexOf('\n      - ', start));
  const order = [
    'cp pubspec.store.yaml pubspec.yaml',
    'cp pubspec.store.lock pubspec.lock',
    'flutter pub get --enforce-lockfile',
    'flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings lib',
    'git checkout -- pubspec.yaml pubspec.lock',
  ].map((command) => step.indexOf(command));
  assert.ok(order.every((at, index) => at >= 0 && (index === 0 || at > order[index - 1])), `store type check order: ${order}`);
  assert.ok(step.lastIndexOf('flutter pub get --enforce-lockfile') > order[4], 'the standard packages are restored');
});

test('store-profile verifier runs only when store-related paths or a full run change', () => {
  for (const path of [
    'pubspec.store.yaml',
    'pubspec.store.lock',
    'native/store_profile/ios/Runner/Info.plist',
    'scripts/scan_store_artifact.mjs',
    'scripts/assert_store_build_define.test.mjs',
    'test/store_profile/store_surface_gating_test.dart',
  ]) {
    assert.equal(classifyPaths([path]).store, true, `${path} selects store verification`);
    assert.equal(classifyPaths([path]).ios, true, `${path} selects the iOS store compile`);
    assert.equal(classifyPaths([path]).android, true, `${path} selects the store type check`);
    assert.equal(classifyPaths([path]).full, false, `${path} does not promote unrelated surfaces to full`);
  }
  const content = workflow('pr-validation.yml');
  const start = content.indexOf('- name: Check the store package and native profile');
  assert.ok(start >= 0, 'store verifier step exists in guardrails');
  const end = content.indexOf('\n      - ', start);
  const step = content.slice(start, end < 0 ? undefined : end);
  assert.match(step, /needs\.changes\.outputs\.full == 'true' \|\| needs\.changes\.outputs\.store == 'true'/);
  for (const command of [
    'node scripts/prepare_store_pubspec.mjs --check',
    'node scripts/assert_store_lock.mjs pubspec.store.lock',
    'node scripts/prepare_store_native.mjs --check',
    'scripts/prepare_store_native.test.mjs',
    'scripts/assert_store_build_define.test.mjs',
    'scripts/scan_store_artifact.test.mjs',
    'scripts/store_profile_scripts.test.mjs',
    'scripts/ci/android_16kb_alignment.test.mjs',
  ]) assert.ok(step.includes(command), `${command} is run by the store verifier`);
  assert.doesNotMatch(step, /flutter build|gradle|xcodebuild/i, 'store PR verification does not add a platform build');
});

test('manual store workflow builds checked artifacts without store credentials or publication', () => {
  const content = workflow('store-test-build.yml');
  assert.match(content, /^on:\s*\n\s+workflow_dispatch:/m, 'workflow is manual only');
  assert.match(content, /permissions:\s*\n\s+contents: read/);
  assert.doesNotMatch(content, /\bsecrets\./, 'workflow does not consume repository secrets');
  assert.doesNotMatch(content, /^\s+KUBUS_WALLETCONNECT_PROJECT_ID\s*:/m, 'store jobs never receive the WalletConnect project ID');
  assert.match(content, /disposable key generated and deleted inside the job/);
  assert.match(content, /store upload key is never used/);
  assert.doesNotMatch(content, /create-release|upload-url|softprops\/action-gh-release|gh release create/i);
  for (const [name, next, buildNeedle] of [
    ['android', 'ios', 'flutter build apk "${build_args[@]}"'],
    ['ios', undefined, 'flutter build ipa "${build_args[@]}"'],
  ]) {
    const start = content.indexOf(`\n  ${name}:`);
    const end = next ? content.indexOf(`\n  ${next}:`, start) : undefined;
    assert.ok(start >= 0 && (end === undefined || end > start), `${name} job exists`);
    const job = content.slice(start, end);
    assert.match(job, /KUBUS_BUILD_PROFILE: store/);
    assert.match(job, /KUBUS_WEB3_ENABLED: 'false'/);
    const guard = job.indexOf('node scripts/assert_store_build_define.mjs');
    const build = job.indexOf(buildNeedle);
    assert.ok(guard >= 0 && build > guard, `${name} checks the define before building`);
    assert.match(job, /build_args=\(/, `${name} creates one final argument list`);
    assert.match(job, /node scripts\/assert_store_build_define\.mjs "\$\{build_args\[@\]\}"/);
    for (const command of [
      'node scripts/prepare_store_pubspec.mjs --check',
      'cp pubspec.store.yaml pubspec.yaml',
      'cp pubspec.store.lock pubspec.lock',
      'flutter pub get --enforce-lockfile',
      'node scripts/assert_store_lock.mjs pubspec.store.lock',
      'node scripts/prepare_store_native.mjs --apply',
      'node scripts/prepare_store_native.mjs --check',
      'node scripts/scan_store_artifact.mjs',
      '--dart-define=KUBUS_WEB3_ENABLED=false',
    ]) assert.ok(job.includes(command), `${name} runs ${command}`);
    assert.match(job, /actions\/upload-artifact@[0-9a-f]{40}/);
    assert.match(job, /name: store-(?:android|ios)-\$\{\{ needs\.source\.outputs\.sha \}\}/);
  }
  const android = content.slice(content.indexOf('\n  android:'), content.indexOf('\n  ios:'));
  assert.match(android, /keytool -genkeypair/);
  assert.match(android, /ANDROID_KEYSTORE_PASSWORD=/);
  assert.match(android, /Record packaged native library 16 KB alignment/);
  assert.match(android, /node scripts\/scan_store_artifact\.mjs build\/app\/outputs\/flutter-apk\/app-release\.apk > release\/android\/app-release\.scan-report\.json/);
  assert.match(android, /release\/android\/app-release\.scan-report\.json/);
  assert.match(android, /app-release\.apk\.sha256/);
  assert.match(android, /SCAN_OUTCOME/);
  assert.match(android, /rm -f "\$RUNNER_TEMP\/kubus-store-test\.p12"/);
  const ios = content.slice(content.indexOf('\n  ios:'));
  assert.match(ios, /report="\$\{ipa%\.ipa\}\.scan-report\.json"/);
  assert.match(ios, /node scripts\/scan_store_artifact\.mjs "\$ipa" > "\$report"/);
  assert.match(ios, /path: release\/ios-unsigned/);
  assert.match(content, /EVENT_REF.*github\.ref/);
  assert.match(content, /refs\/heads\/integration\/\*/);
  assert.match(content, /source_ref must be a v\* tag, dev or master/);
  assert.doesNotMatch(content, /GRADLE_USER_HOME/);
});

test('store test jobs build one source commit and both packaged APK and AAB enforce 16 KB LOAD alignment', () => {
  const content = workflow('store-test-build.yml');
  const source = jobBlock(content, 'source');
  assert.match(source, /outputs:[\s\S]*sha:\s*\$\{\{ steps\.source\.outputs\.sha \}\}/);
  for (const name of ['android', 'ios']) {
    const job = jobBlock(content, name);
    assert.match(job, /needs: source/);
    assert.match(job, /ref: \$\{\{ needs\.source\.outputs\.sha \}\}/);
    assert.doesNotMatch(job, /git rev-parse --verify "refs\/remotes\/origin\/\$ref\^\{commit\}"/);
    assert.match(job, /name: store-(?:android|ios)-\$\{\{ needs\.source\.outputs\.sha \}\}/);
  }
  const android = jobBlock(content, 'android');
  assert.match(android, /node scripts\/ci\/assert_android_16kb_alignment\.mjs "\$apk"/);
  assert.doesNotMatch(android, /report only; no release gate/i);

  const mobile = jobBlock(workflow('mobile-release.yml'), 'android-store');
  assert.match(mobile, /node scripts\/ci\/assert_android_16kb_alignment\.mjs "\$aab"/);
  const order = ['node scripts/scan_store_artifact.mjs', "grep -Fqx 'jar verified.'", 'assert_android_16kb_alignment', 'cp "$aab"']
    .map((command) => mobile.indexOf(command));
  assert.ok(order.every((at, index) => at >= 0 && (index === 0 || at > order[index - 1])),
    `the AAB is scanned, verified and measured before it is packaged: ${order}`);
});

test('the community multi-media rollback input requires a never-deployed commit', () => {
  for (const file of ['release-production.yml', 'web-artifact.yml']) {
    assert.match(workflow(file), /false only for a .*commit that has never been\s+deployed[\s\S]*hotfix\/\*/i, file);
  }
  assert.match(readFileSync(resolve(repositoryRoot, 'docs/release-0.8.2.md'), 'utf8'),
    /cancel the push-triggered run for the merge SHA before its preparation step starts[\s\S]*no successful development run has deployed that SHA and that `kubus-web-revision\.txt` does not name it[\s\S]*dispatch `deploy-development\.yml` with `community_multi_media_enabled=false`/i);
  assert.match(workflow('deploy-development.yml'), /false only for a .*commit that has never been\s+deployed[\s\S]*hotfix\/\*/i);
  const developmentInput = workflow('deploy-development.yml').split('      bootstrap_web_root:')[0];
  assert.match(developmentInput,
    /Cancel the push-triggered run for this SHA before its preparation\s+step starts\.[\s\S]*Check that this SHA has never been deployed and that\s+`kubus-web-revision\.txt` does not name it\.[\s\S]*Then dispatch with\s+`community_multi_media_enabled=false`\./i);
});

test('old-tag rebuild documentation matches Android selection, both targets, and both iOS profiles', () => {
  const workflowText = workflow('mobile-release.yml');
  assert.match(workflowText, /options: \[android, ios, both\]/);
  const signedIos = jobBlock(workflowText, 'ios');
  assert.match(signedIos, /if: \$\{\{ needs\.source\.outputs\.ios_mode == 'signed' \}\}/);
  const ascStepStart = signedIos.indexOf('- name: Validate or upload with App Store Connect');
  assert.ok(ascStepStart >= 0, 'the signed iOS job has its own App Store Connect step');
  const ascStep = signedIos.slice(ascStepStart);
  assert.match(ascStep, /if: \$\{\{ vars\.IOS_ASC_ACTION == 'validate' \|\| vars\.IOS_ASC_ACTION == 'upload' \}\}/);
  assert.match(ascStep, /if \[ "\$IOS_ASC_ACTION" = upload \]; then[\s\S]*xcrun altool --upload-app/);
  const docs = readFileSync(resolve(repositoryRoot, 'docs/engineering/branching-and-deployment.md'), 'utf8');
  assert.match(docs, /Before 0\.8\.10, the store AAB job fails only when Android is selected; an iOS-only run skips that job\./);
  assert.match(docs, /With `targets=android`, the workflow produces an APK and does not run iOS\./);
  assert.match(docs, /With `targets=ios`, the workflow runs iOS and does not produce an APK or AAB\./);
  assert.match(docs, /With `targets=both`, the workflow requests the APK, the store AAB and an iOS IPA\./);
  assert.match(docs, /A source without store scripts can build the standard iOS profile, but its store iOS profile fails\./);
  assert.match(docs, /The selected iOS profile is signed when `IOS_RELEASE_ENABLED=true`; otherwise its IPA is unsigned\./);
  assert.match(docs, /A stable numeric tag push selects publication automatically after successful jobs\./);
  assert.match(docs, /A hyphenated candidate tag push is an unpublished prerelease: it creates no GitHub Release and produces workflow artifacts\./);
  assert.match(docs, /A manual run from `master` publishes only with `publish_github_release=true` and `targets=both`; with `publish_github_release=false`, it creates no GitHub Release and produces workflow artifacts\./);
  assert.match(docs, /An enabled signed iOS job still uploads to App Store Connect for TestFlight processing when `IOS_ASC_ACTION=upload`, regardless of GitHub Release publication; for an artifacts-only signed build, leave `IOS_ASC_ACTION` unset\./);
  assert.match(docs, /When publication is requested, an existing release or draft for that tag refuses the run before building\./);
  assert.match(docs, /To rebuild `v0\.8\.3` from `master`, choose `targets=both` and `publish_github_release=false`/);
  const gates = readFileSync(resolve(repositoryRoot, 'docs/DEPLOYMENT_GATES.md'), 'utf8');
  assert.match(gates, /The iOS job runs only for `targets=ios` or `targets=both`/);
  assert.match(gates, /A store-profile iOS build requires the store scripts in the tagged source/);
  assert.match(gates, /A stable tag push selects publication automatically; a hyphenated candidate tag push is an unpublished prerelease: it creates no GitHub Release and produces workflow artifacts\./);
  assert.match(gates, /A manual run publishes only with `publish_github_release=true` and `targets=both`; with `publish_github_release=false`, it creates no GitHub Release and produces workflow artifacts\./);
  assert.match(gates, /An enabled signed iOS job still uploads to App Store Connect for TestFlight processing when `IOS_ASC_ACTION=upload`, regardless of GitHub Release publication; for an artifacts-only signed build, leave `IOS_ASC_ACTION` unset\./);
  assert.match(gates, /When publication is requested, an existing release or draft for that tag refuses the run before building\./);
});

test('an interrupted manual rollback no-op tells the operator to check the live revision', () => {
  const recovery = readFileSync(resolve(repositoryRoot, 'scripts/deploy/atomic_web_release.sh'), 'utf8');
  const docs = readFileSync(resolve(repositoryRoot, 'docs/engineering/branching-and-deployment.md'), 'utf8');
  assert.match(recovery, /No interrupted switch found, nothing was moved\. Live revision:/);
  assert.match(recovery, /No switch matched this manual attempt; a pending record remains\./);
  assert.match(docs, /read `kubus-web-revision\.txt`[\s\S]*run rollback again/i);
});

test('store config writer output passes the exact Android and iOS workflow guard arguments', () => {
  const root = mkdtempSync(join(tmpdir(), 'kubus-store-build-define-e2e-'));
  try {
    mkdirSync(join(root, 'scripts'), { recursive: true });
    mkdirSync(join(root, 'ios', 'Flutter'), { recursive: true });
    copyFileSync(new URL('../prepare_public_build_config.mjs', import.meta.url),
      join(root, 'scripts/prepare_public_build_config.mjs'));
    copyFileSync(new URL('../assert_store_build_define.mjs', import.meta.url),
      join(root, 'scripts/assert_store_build_define.mjs'));

    const env = {
      ...process.env,
      KUBUS_BUILD_PROFILE: 'store',
      KUBUS_WEB3_ENABLED: 'false',
      KUBUS_BACKEND_URL: 'https://api.example.test',
      KUBUS_GOOGLE_CLIENT_ID: 'fake-public-client',
      KUBUS_GOOGLE_WEB_CLIENT_ID: 'fake-public-web-client',
      KUBUS_GOOGLE_IOS_CLIENT_ID: 'fake-ios.apps.googleusercontent.com',
    };
    for (const name of [
      'KUBUS_WALLETCONNECT_PROJECT_ID',
      'KUBUS_APP_VERSION',
      'KUBUS_BUILD_NUMBER',
      'KUBUS_REQUIRE_STAGING_BACKEND',
      'KUBUS_DEVELOPMENT_BACKEND_URL',
    ]) delete env[name];

    const prepare = spawnSync(process.execPath,
      [join(root, 'scripts/prepare_public_build_config.mjs')],
      { cwd: root, env, encoding: 'utf8' });
    assert.equal(prepare.status, 0, prepare.stderr);
    const configPath = join(root, '.dart_tool/public-build-defines.json');
    const definitions = JSON.parse(readFileSync(configPath, 'utf8'));
    assert.equal(definitions.KUBUS_WEB3_ENABLED, false);

    const contents = workflow('store-test-build.yml');
    for (const platform of ['android', 'ios']) {
      const args = extractStoreBuildArgs(contents, platform, configPath);
      const checked = spawnSync(process.execPath,
        [join(root, 'scripts/assert_store_build_define.mjs'), ...args],
        { cwd: root, env, encoding: 'utf8' });
      assert.equal(checked.status, 0,
        `${platform} workflow arguments were rejected: ${checked.stderr}`);
    }
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('PR validation keeps the PRODUCT motion acceptance gate', () => {
  const content = workflow('pr-validation.yml');
  assert.match(content, /product_motion_gallery_main\.dart/);
  assert.match(content, /scripts\/qa\/product_motion_acceptance\.mjs/);
  assert.match(content, /browser: \[chromium, firefox\]/);
  assert.match(content, /QA_BROWSER: \$\{\{ matrix\.browser \}\}/);
  assert.match(content, /for reduced in 0 1/);
});

test('branch deployments have isolated sources, environments, and concurrency', () => {
  const development = workflow('deploy-development.yml');
  const production = workflow('release-production.yml');
  assert.match(development, /\bpush:\s*branches:\s*\[dev\]/);
  assert.match(development, /\bworkflow_dispatch:/);
  assert.match(development, /test "\$SOURCE_REF" = refs\/heads\/dev/);
  assert.doesNotMatch(development, /\bpull_request:|\bpull_request_target:/);
  assert.match(development, /group:\s*\$\{\{ inputs\.community_smoke_only && 'smoke-community-development' \|\| 'deploy-development' \}\}/);
  assert.match(development, /environment_name:\s*development-web/);
  assert.doesNotMatch(development, /production-web|branches:\s*\n\s*- master/);
  assert.doesNotMatch(development, /secrets:\s*inherit/);
  assert.doesNotMatch(production, /\bpush:/);
  assert.match(production, /test "\$SOURCE_REF" = refs\/heads\/master/);
  assert.match(production, /group:\s*deploy-production/);
  assert.match(production, /environment_name:\s*production-web/);
  assert.doesNotMatch(production, /development-web|branches:\s*\n\s*- dev/);
  assert.doesNotMatch(production, /secrets:\s*inherit/);
});

test('the protected Community browser smoke runs separately after promotion or by itself', () => {
  const development = workflow('deploy-development.yml');
  const smoke = development.split('\n  community-smoke:\n')[1];
  assert.match(development, /source:\n[^\n]*\n\s*if:\s*\$\{\{ !inputs\.community_smoke_only \}\}/);
  assert.match(development, /build:[\s\S]*?needs: source[\s\S]*?deploy:[\s\S]*?needs: \[source, build\]/);
  assert.match(smoke, /needs: deploy\s+if: >-\s+\$\{\{ !cancelled\(\) && github\.ref == 'refs\/heads\/dev' &&/);
  assert.match(smoke, /github\.event_name == 'workflow_dispatch' && inputs\.community_smoke_only/);
  assert.match(smoke, /needs\.deploy\.result == 'success' && needs\.deploy\.outputs\.promoted_sha != ''/);
  assert.match(smoke, /environment:\s+name: development-web\s+deployment: false/);
  assert.match(smoke, /QA_EXPECTED_DEPLOYED_SHA: \$\{\{ inputs\.community_smoke_only && inputs\.expected_deployed_sha \|\| needs\.deploy\.outputs\.promoted_sha \}\}/);
  assert.match(smoke, /QA_EXPECTED_MAIN_SHA256: \$\{\{ needs\.deploy\.outputs\.main_sha256 \}\}/);
  assert.match(smoke, /QA_EXPECTED_BOOTSTRAP_SHA256: \$\{\{ needs\.deploy\.outputs\.bootstrap_sha256 \}\}/);
  assert.match(smoke, /community_development_smoke\.mjs/);
  assert.doesNotMatch(smoke, /secrets\.SFTP_|deploy-web-artifact|storageState|trace\.zip|\/etc\/hosts/);
  assert.match(deployAction(), /Finalize successful promotion[\s\S]*?id: promoted_dev\s*if:\s*\$\{\{ steps\.source_current\.outputs\.stale == 'false' && inputs\.logical_environment == 'development' \}\}/);
});

test('privileged deployment preserves SHA, stale-head, host, smoke, and rollback gates', () => {
  const content = deployAction();
  assert.match(content, /using:\s*composite/);
  for (const input of ['sftp_server', 'sftp_username', 'sftp_private_key', 'sftp_host_fingerprint']) {
    assert.match(content, new RegExp(`${input}:\\s*\\{ required: true \\}`));
  }
  assert.match(content, /inputs\.bootstrap_web_root == 'true'/);
  for (const caller of [workflow('deploy-development.yml'), workflow('release-production.yml')]) {
    assert.match(caller, /uses:\s*\.\/\.github\/actions\/deploy-web-artifact/);
    assert.match(caller, /sftp_server:\s*\$\{\{ secrets\.SFTP_SERVER \}\}/);
    assert.match(caller, /sftp_private_key:\s*\$\{\{ secrets\.SFTP_PRIVATE_KEY \}\}/);
  }
  for (const required of [
    '/branches/$SOURCE_BRANCH',
    'SFTP_HOST_FINGERPRINT',
    'EXPECTED_DEPLOYMENT_HOST',
    'smoke_development_web.sh',
    'smoke_production_web.sh',
    'SOURCE_SHA',
  ]) {
    assert.ok(content.includes(required), `missing deployment gate: ${required}`);
  }
  assert.match(content, /development:development-web:dev\|production:production-web:master/);
  assert.match(content, /atomic_web_release\.sh" prepare/);
  assert.match(content, /atomic_web_release\.sh" promote/);
  assert.match(content, /atomic_web_release\.sh" rollback/);
  assert.match(
    content,
    /Apply and verify host-local development protection[\s\S]*?atomic_web_release\.sh" prepare[\s\S]*?Promote prepared physical release with guarded rollback[\s\S]*?atomic_web_release\.sh" promote/,
  );
  assert.match(content, /Verify production release is free of staging protection/);
  assert.doesNotMatch(content, /DEV_HTPASSWD_FILE|\/home\//);
  assert.match(content, /::add-mask::\$HTTP_BASIC_USERNAME/);
  assert.match(content, /::add-mask::\$HTTP_BASIC_PASSWORD/);
});

test('composite deploy action is context-safe and fed environment config by its callers', () => {
  const action = deployAction();

  // A composite action cannot resolve the `vars` or `secrets` contexts at
  // runtime; referencing them makes the action fail to load. Every environment
  // value must arrive as an explicit input forwarded by the environment-bound
  // caller. This is the exact defect that broke staging and production deploys.
  assert.doesNotMatch(action, /\$\{\{\s*vars\./, 'composite action must not read the vars context');
  assert.doesNotMatch(action, /\$\{\{\s*secrets\./, 'composite action must not read the secrets context');

  // Environment variables previously read via `vars.*` are now required inputs.
  for (const input of [
    'environment_variable_name',
    'sftp_port',
    'web_server_dir',
    'web_releases_dir',
    'web_smoke_url',
    'expected_deployment_host',
  ]) {
    assert.match(action, new RegExp(`${input}:\\s*\\{ required: true \\}`), `missing required input: ${input}`);
  }

  // Both environment-bound callers forward the environment variables and secrets.
  for (const name of ['deploy-development.yml', 'release-production.yml']) {
    const caller = workflow(name);
    assert.match(caller, /environment_variable_name:\s*\$\{\{ vars\.ENVIRONMENT_NAME \}\}/);
    assert.match(caller, /sftp_port:\s*\$\{\{ vars\.SFTP_PORT \}\}/);
    assert.match(caller, /web_server_dir:\s*\$\{\{ vars\.WEB_SERVER_DIR \}\}/);
    assert.match(caller, /web_releases_dir:\s*\$\{\{ vars\.WEB_RELEASES_DIR \}\}/);
    assert.match(caller, /web_smoke_url:\s*\$\{\{ vars\.WEB_SMOKE_URL \}\}/);
    assert.match(caller, /expected_deployment_host:\s*\$\{\{ vars\.EXPECTED_DEPLOYMENT_HOST \}\}/);
    assert.match(caller, /sftp_server:\s*\$\{\{ secrets\.SFTP_SERVER \}\}/);
    assert.match(caller, /sftp_host_fingerprint:\s*\$\{\{ secrets\.SFTP_HOST_FINGERPRINT \}\}/);
  }

  // Production additionally forwards the public-takeover smoke configuration.
  const production = workflow('release-production.yml');
  for (const input of [
    'expect_public_flutter_takeover',
    'public_takeover_url',
    'public_takeover_missing_url',
  ]) {
    assert.match(production, new RegExp(`${input}:\\s*\\$\\{\\{ vars\\.`), `production caller must forward ${input}`);
  }

  // The obsolete reusable deployment workflow must stay deleted.
  assert.throws(
    () => workflow('web-deploy-reusable.yml'),
    'the reusable deployment workflow must not be reintroduced',
  );
});

test('Netcup callers do not forward the historical Domenca WAF bypass secret', () => {
  const action = deployAction();
  const production = workflow('release-production.yml');
  const development = workflow('deploy-development.yml');

  // The composite action declares the optional token input and never resolves a
  // secret context itself.
  assert.match(action, /smoke_bypass_token:\s*\{ required: false \}/);
  assert.match(action, /SMOKE_BYPASS_TOKEN:\s*\$\{\{ inputs\.smoke_bypass_token \}\}/);

  // The production smoke step receives the token as an environment variable.
  assert.match(
    action,
    /id: production_smoke[\s\S]*?SMOKE_BYPASS_TOKEN:\s*\$\{\{ inputs\.smoke_bypass_token \}\}[\s\S]*?smoke_production_web\.sh/,
  );

  // The legacy token remains optional inside the action for a future measured
  // Netcup filter, but no caller forwards the Domenca Environment secret.
  for (const caller of [production, development]) {
    assert.match(caller, /smoke_bypass_token:\s*''/);
    assert.doesNotMatch(caller, /secrets\.SMOKE_BYPASS_TOKEN/);
  }

  // The token is never exposed as a plain repository variable or echoed.
  assert.doesNotMatch(action, /vars\.SMOKE_BYPASS_TOKEN/);
  assert.doesNotMatch(action, /echo[^\n]*SMOKE_BYPASS_TOKEN/);
});

test('optional SSH smoke egress remains verified but is disabled on Netcup callers', () => {
  const action = deployAction();

  // Declared optional input, defaulting off.
  assert.match(action, /use_ssh_smoke_egress:\s*\{ required: false, default: false \}/);

  // Opening is gated on the flag and a live (non-stale) deploy, and runs the
  // verified opener; teardown always runs when the flag is on.
  assert.match(
    action,
    /Open verified SSH smoke egress[\s\S]*?inputs\.use_ssh_smoke_egress == 'true'[\s\S]*?open_smoke_ssh_egress\.sh/,
  );
  assert.match(
    action,
    /Close SSH smoke egress[\s\S]*?always\(\)[\s\S]*?inputs\.use_ssh_smoke_egress == 'true'[\s\S]*?close_smoke_ssh_egress\.sh/,
  );
  // The tunnel opens before the smoke steps run.
  assert.ok(
    action.indexOf('open_smoke_ssh_egress.sh') < action.indexOf('smoke_production_web.sh'),
    'the egress tunnel must open before the production smoke',
  );

  // Both Netcup callers disable the old optional remote DNS path.
  for (const name of ['deploy-development.yml', 'release-production.yml']) {
    assert.match(workflow(name), /use_ssh_smoke_egress:\s*false/);
    assert.doesNotMatch(workflow(name), /vars\.USE_SSH_SMOKE_EGRESS/);
  }
});

test('all third-party actions are pinned to immutable commit SHAs', () => {
  for (const name of [
    'pr-validation.yml',
    'deploy-development.yml',
    'release-production.yml',
    'mobile-release.yml',
    'ios-unsigned-build.yml',
    'scheduled-quality.yml',
    'pages.yml',
    'web-artifact.yml',
    '../actions/deploy-web-artifact/action.yml',
  ]) {
    const content = name.startsWith('../') ? deployAction() : workflow(name);
    for (const match of content.matchAll(/^\s*uses:\s*(\S+)/gm)) {
      const reference = match[1];
      if (reference.startsWith('./')) continue;
      assert.match(reference, /@[0-9a-f]{40}$/, `${name} has a mutable action reference: ${reference}`);
    }
  }
});

test('mobile and scheduled work remain outside normal branch deployment', () => {
  const mobile = workflow('mobile-release.yml');
  const scheduled = workflow('scheduled-quality.yml');
  assert.match(mobile, /tags:\s*\[['"]v\*['"]\]/);
  assert.match(mobile, /android-release/);
  assert.match(mobile, /ios-release/);
  assert.doesNotMatch(mobile, /pull_request:/);
  assert.match(scheduled, /cron:\s*['"][^'"]+['"]/);
  assert.doesNotMatch(scheduled, /SFTP_|HTTP_BASIC_/);
});

test('the weekly browser and Windows checks can start', () => {
  const artifact = workflow('web-artifact.yml');
  const scheduled = workflow('scheduled-quality.yml');
  // The browser list is comma separated and the cache action refuses commas.
  for (const [key] of artifact.matchAll(/^\s*key:.*$/gm)) {
    assert.doesNotMatch(key, /inputs\.browser_set/);
  }
  assert.match(artifact, /browsers=\$\{BROWSER_SET\/\/,\/-\}/);
  assert.ok(scheduled.indexOf('choco install unzip') > 0 &&
    scheduled.indexOf('choco install unzip') < scheduled.indexOf('subosito/flutter-action'));
  // A job stopped at its time limit is cancelled: its pictures are kept too.
  assert.match(jobBlock(scheduled, 'flutter_platform_matrix'),
    /if: failure\(\) \|\| cancelled\(\)\n\s*uses: actions\/upload-artifact/);
});

test('server checks run only in the server repository', () => {
  for (const file of [
    ...filesUnder('.github/workflows'),
    ...filesUnder('.github/actions'),
  ]) {
    const source = readFileSync(resolve(repositoryRoot, file), 'utf8');
    assert.doesNotMatch(source, /BACKEND_SUBMODULE_SSH_KEY/, file);
    assert.doesNotMatch(source, /checkout_backend_submodules/, file);
    assert.doesNotMatch(source, /working-directory:\s*backend\b/, file);
    assert.doesNotMatch(source, /verify:account-node-contract/, file);
    assert.doesNotMatch(source, /submodules:\s*['"]?(?:true|recursive)\b/i, file);
  }
});

test('the unsigned iOS build is manual, secret-free and never publishes', () => {
  const unsigned = workflow('ios-unsigned-build.yml');
  const triggers = unsigned.slice(unsigned.indexOf('\non:'), unsigned.indexOf('\npermissions:'));
  assert.match(triggers, /workflow_dispatch:/);
  assert.doesNotMatch(triggers, /\bpush:|pull_request|workflow_run|schedule:/);
  assert.match(unsigned, /permissions:\s*\n\s*contents: read/);
  assert.doesNotMatch(unsigned, /contents: write|secrets\.|environment:|release-action|gh release/);
  assert.match(unsigned, /flutter build ipa --release --no-codesign/);
  assert.match(unsigned, /embedded\.mobileprovision/);
  // Master builds releases, dev and master; an integration/* branch builds only itself. Nothing else dispatches.
  assert.match(unsigned, /\[ "\$EVENT_REF" = refs\/heads\/master \] \|\| fail/);
  assert.match(unsigned, /\[\[ "\$EVENT_REF" == refs\/heads\/integration\/\* \]\]/);
  assert.match(unsigned, /\[ "\$ref" = "\$\{EVENT_REF#refs\/heads\/\}" \] \|\| fail/);
  assert.ok(unsigned.indexOf('refs/heads/integration/*') < unsigned.indexOf('[ "$EVENT_REF" = refs/heads/master ] || fail'));
  // The package is checked structurally before it is offered for sideloading.
  assert.match(unsigned, /_CodeSignature/);
  assert.match(unsigned, /lipo -archs/);
  assert.match(unsigned, /unresolved build variables/);
  assert.match(unsigned, /unexpectedly declares entitlements/);
  assert.match(unsigned, /"channel":"sideloaded-testing"/);
  // Only release tags or the two integration branches are built.
  assert.match(unsigned, /\^v\[0-9A-Za-z\._-\]\+\$/);
  assert.match(unsigned, /\[ "\$ref" = dev \] \|\| \[ "\$ref" = master \]/);
});

test('a release candidate tag is signed for testing and never published as a release', () => {
  const source = jobBlock(workflow('mobile-release.yml'), 'source');
  const match = /case "\$tag" in v\*-\*\) publish=false; prerelease=true ;; esac/.exec(source);
  assert.ok(match, 'every suffix tag is marked as a candidate');
  const manualBranch = source.indexOf('# Manual runs rebuild');
  const endOfBranches = source.indexOf('\n          fi\n', manualBranch);
  assert.ok(manualBranch >= 0 && endOfBranches > manualBranch && match.index > endOfBranches,
    'the candidate rule runs after both push and manual inputs are selected');
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const policy = `tag="$1"; publish="$2"; prerelease="$3"; ${match[0]}; printf '%s %s' "$publish" "$prerelease"`;
  const apply = (tag, publish = 'true', prerelease = 'false') => {
    const run = spawnSync(bash, ['--noprofile', '--norc', '-c', policy, 'candidate-policy', tag, publish, prerelease],
      { encoding: 'utf8' });
    assert.equal(run.error, undefined);
    assert.equal(run.status, 0, run.stderr);
    return run.stdout.trim();
  };
  for (const tag of ['v0.8.10-rc.1', 'v0.8.10-rc1', 'v0.8.10-beta.1', 'v0.8.10-alpha', 'v0.8.10-test']) {
    assert.equal(apply(tag), 'false true', tag);
    assert.equal(apply(tag, 'true', 'false'), 'false true', `manual ${tag}`);
  }
  assert.equal(apply('v0.8.10'), 'true false');
  assert.equal(apply('v0.8.10.1'), 'true false');
  // The signing environments, the master-ancestry gate and the publish condition are unchanged.
  assert.match(source, /is not contained by master/);
  assert.match(jobBlock(workflow('mobile-release.yml'), 'android'), /environment: android-release/);
  assert.match(jobBlock(workflow('mobile-release.yml'), 'publish'), /needs\.source\.outputs\.publish == 'true'/);
});

function jobBlock(content, name) {
  const start = content.indexOf(`\n  ${name}:\n`);
  assert.ok(start >= 0, `job ${name} is missing`);
  const rest = content.slice(start + 1);
  const next = rest.slice(1).search(/\n  [a-z][a-z-]*:\n/);
  return next < 0 ? rest : rest.slice(0, next + 1);
}

test('every release tag builds Android and iOS, and iOS is never skipped', () => {
  const mobile = workflow('mobile-release.yml');
  const source = jobBlock(mobile, 'source');
  // A tag push always builds both platforms; the repository variable only
  // chooses between a signed and an explicitly unsigned IPA.
  assert.match(source, /ios_mode=unsigned; \[ "\$IOS_RELEASE_ENABLED" = true \] && ios_mode=signed/);
  assert.match(source, /build_android=true; build_ios=true/);
  assert.doesNotMatch(source, /build_ios=false; \[ "\$IOS_RELEASE_ENABLED"/);
  assert.match(jobBlock(mobile, 'android-store'), /needs: source/);
  assert.match(jobBlock(mobile, 'ios'), /if: \$\{\{ needs\.source\.outputs\.ios_mode == 'signed' \}\}/);
  assert.match(jobBlock(mobile, 'ios-unsigned'), /if: \$\{\{ needs\.source\.outputs\.ios_mode == 'unsigned' \}\}/);
  // Publishing from a partial manual run is refused before anything builds.
  assert.match(source, /targets=both, so a published release never lacks a platform/);
});

test('release APK stays web-profile and a separate store job builds and scans the AAB before packaging', () => {
  const mobile = workflow('mobile-release.yml');
  const android = jobBlock(mobile, 'android');
  const androidStore = jobBlock(mobile, 'android-store');

  assert.match(android, /environment: android-release/);
  assert.match(android, /KUBUS_BUILD_PROFILE: web/);
  assert.match(android, /flutter build apk --release/);
  assert.doesNotMatch(android, /flutter build appbundle/);
  assert.match(android, /art\.kubus-\$\{\{ needs\.source\.outputs\.tag \}\}-\$\{\{ needs\.source\.outputs\.sha \}\}\.apk/);

  assert.match(androidStore, /needs: source/);
  assert.match(androidStore, /if: \$\{\{ needs\.source\.outputs\.build_android == 'true' \}\}/);
  assert.match(androidStore, /environment: android-release/);
  assert.match(androidStore, /actions\/checkout@[0-9a-f]{40}[\s\S]*?ref: \$\{\{ needs\.source\.outputs\.sha \}\}/);
  const signingSecrets = [...androidStore.matchAll(/secrets\.([A-Z0-9_]+)/g)].map((match) => match[1]).sort();
  assert.deepEqual(signingSecrets, [
    'ANDROID_KEYSTORE_BASE64',
    'ANDROID_KEY_ALIAS',
    'ANDROID_KEYSTORE_PASSWORD',
    'ANDROID_KEY_PASSWORD',
  ].sort(), 'store AAB uses the existing Android signing secrets only');
  assert.match(androidStore, /KUBUS_BUILD_PROFILE: store/);
  assert.match(androidStore, /KUBUS_WEB3_ENABLED: 'false'/);
  assert.match(androidStore, /KUBUS_WALLETCONNECT_PROJECT_ID: ''/);
  assert.doesNotMatch(androidStore, /vars\.KUBUS_WALLETCONNECT_PROJECT_ID/);

  const packageAt = androidStore.indexOf('cp "$aab" "release/android-store/art.kubus-');
  const orderedGuards = [
    'node scripts/prepare_store_pubspec.mjs --check',
    'cp pubspec.store.yaml pubspec.yaml',
    'cp pubspec.store.lock pubspec.lock',
    'flutter pub get --enforce-lockfile',
    'node scripts/assert_store_lock.mjs pubspec.lock',
    'node scripts/prepare_store_native.mjs --apply',
    'node scripts/prepare_store_native.mjs --check',
    'node scripts/assert_store_build_define.mjs "${build_args[@]}"',
    'flutter build appbundle "${build_args[@]}"',
    'node scripts/scan_store_artifact.mjs "$aab"',
  ].map((command) => {
    const index = androidStore.indexOf(command);
    assert.ok(index >= 0, `store AAB job runs ${command}`);
    return index;
  });
  assert.ok(packageAt >= 0, 'store AAB is packaged with a store-specific name');
  assert.match(androidStore, /art\.kubus-\$\{\{ needs\.source\.outputs\.tag \}\}-\$\{\{ needs\.source\.outputs\.sha \}\}-store\.aab/);
  assert.deepEqual(orderedGuards, [...orderedGuards].sort((a, b) => a - b), 'store profile, lock, native, define, build and scan gates are ordered');
  assert.ok(orderedGuards.at(-1) < packageAt, 'AAB scan finishes before the store package is copied');
  assert.match(androidStore, /name: android-store-release-\$\{\{ needs\.source\.outputs\.sha \}\}/);
});

test('signed iOS uses the verified store artifact for App Store Connect', () => {
  const ios = jobBlock(workflow('mobile-release.yml'), 'ios');
  assert.match(ios, /validate\|upload\) profile=store ;;[\s\S]*\*\) profile=web ;;/);
  assert.match(ios, /run: flutter pub get\s+if: \$\{\{ steps\.profile\.outputs\.profile == 'web' \}\}/);
  for (const command of [
    'cp pubspec.store.yaml pubspec.yaml',
    'cp pubspec.store.lock pubspec.lock',
    'flutter pub get --enforce-lockfile',
    'cmp -s pubspec.store.lock pubspec.lock',
    'node scripts/assert_store_lock.mjs pubspec.lock',
    'node scripts/prepare_store_native.mjs --apply',
    'node scripts/prepare_store_native.mjs --check',
    'KUBUS_WEB3_ENABLED=false node scripts/assert_store_build_define.mjs "${build_args[@]}"',
    'node scripts/scan_store_artifact.mjs "$ipa"',
  ]) {
    assert.ok(ios.includes(command), command);
    assert.ok(ios.indexOf(command) < ios.indexOf('xcrun altool --validate-app'), command);
  }
  assert.match(ios, /KUBUS_WALLETCONNECT_PROJECT_ID: \$\{\{ steps\.profile\.outputs\.profile == 'web' && vars\.KUBUS_WALLETCONNECT_PROJECT_ID \|\| '' \}\}/);
  assert.match(ios, /build_args\+=\(--dart-define=KUBUS_WEB3_ENABLED=false\)/);
  const asc = ios.slice(ios.indexOf('- name: Validate or upload with App Store Connect'));
  assert.match(asc, /\[ "\$KUBUS_BUILD_PROFILE" = store \] \|\|/);
  assert.match(asc, /shasum -a 256 -c SHA256SUMS[\s\S]*xcrun altool --validate-app/);
  assert.match(asc, /build_profile !== "store"[\s\S]*xcrun altool --validate-app/);
});

test('the unsigned release IPA job holds no secrets and no signing environment', () => {
  const job = jobBlock(workflow('mobile-release.yml'), 'ios-unsigned');
  assert.doesNotMatch(job, /secrets\.|environment:|contents: write|release-action|gh release/);
  assert.match(job, /flutter build ipa --release --no-codesign/);
  assert.match(job, /embedded\.mobileprovision/);
  assert.match(job, /"signed":false/);
  assert.match(job, /-unsigned"/);
  assert.match(job, /name: ios-release-\$\{\{ needs\.source\.outputs\.sha \}\}/);
});

test('publishing requires both platforms and verifies the manifest before and after', () => {
  const publish = jobBlock(workflow('mobile-release.yml'), 'publish');
  assert.match(publish, /needs: \[source, android, android-store, ios, ios-unsigned\]/);
  assert.match(publish, /needs\.source\.outputs\.build_android == 'true'/);
  assert.match(publish, /needs\.source\.outputs\.build_ios == 'true'/);
  assert.match(publish, /needs\.android\.result == 'success'/);
  assert.match(publish, /needs\.android-store\.result == 'success'/);
  assert.match(publish, /needs\.ios\.result == 'success' \|\| needs\.ios-unsigned\.result == 'success'/);
  // A skipped platform job must never be accepted as success.
  assert.doesNotMatch(publish, /result == 'skipped'/);
  assert.ok(publish.indexOf('release_manifest.mjs build') < publish.indexOf('release-action'));
  assert.ok(publish.indexOf('release-action') < publish.indexOf('Verify the published release'));
  assert.match(publish, /gh release download/);
  assert.match(publish, /release_manifest\.mjs verify --dir published/);
});

test('a GitHub Release stays a draft until every asset is uploaded and verified', () => {
  const publish = jobBlock(workflow('mobile-release.yml'), 'publish');
  const at = (needle) => {
    const index = publish.indexOf(needle);
    assert.ok(index >= 0, `publish job lacks: ${needle}`);
    return index;
  };
  // The action creates only a draft and any upload error fails the run.
  const action = publish.slice(at('ncipollo/release-action'), at('Verify the uploaded draft'));
  assert.match(action, /draft: true/);
  assert.match(action, /artifactErrorsFailBuild: true/);
  assert.match(action, /allowUpdates: false/);
  assert.match(action, /replacesArtifacts: false/);
  // immutableCreate would publish inside the action, before verification.
  assert.doesNotMatch(publish, /immutableCreate: true|skipIfReleaseExists: true|omitDraftDuringUpdate: true/);
  // A retry can neither reuse nor overwrite an existing release or draft.
  assert.ok(at('Refuse to reuse an existing release') < at('ncipollo/release-action'));
  assert.match(publish.slice(at('Refuse to reuse an existing release'), at('ncipollo/release-action')), /exit 1/);
  // Order: assemble and verify files, upload draft, verify draft, publish, verify public.
  const order = ['release_manifest.mjs verify --dir dist', 'ncipollo/release-action', 'Verify the uploaded draft', 'draft=false', 'Verify the published release'].map(at);
  assert.deepEqual(order, [...order].sort((a, b) => a - b));
  // The draft's own bytes are checked, not just its file names.
  assert.match(publish.slice(at('Verify the uploaded draft'), at('draft=false')), /sha256sum -c SHA256SUMS[\s\S]*release_manifest\.mjs verify --dir draft-check/);
  // Success is reported only by the final verification step.
  const verify = publish.slice(at('Verify the published release'), at('Withdraw an unverified release'));
  assert.match(verify, /echo 'verified=true'/);
  assert.ok(verify.indexOf("verified=true") > verify.indexOf('release_manifest.mjs verify'));
  assert.doesNotMatch(publish.slice(0, at('Verify the published release')), /### Release .* published/);
  // A failure leaves nothing public: drafts are deleted, public releases returned to draft.
  const withdraw = publish.slice(at('Withdraw an unverified release'));
  assert.match(withdraw, /steps\.precheck\.outcome == 'success'/);
  assert.match(withdraw, /steps\.verify\.outputs\.verified != 'true'/);
  assert.match(withdraw, /-X DELETE/);
  assert.match(withdraw, /-F draft=true/);
  assert.match(withdraw, /exit 1\s*$/);
  // Publication never triggers a web deployment.
  assert.doesNotMatch(workflow('mobile-release.yml'), /release-production|deploy-web-artifact|workflow_run/);
});

// ---- Tiered PR validation (draft tier vs full tier) -------------------------

test('tier: draft PRs into dev get the draft tier, decided by the live PR state', () => {
  const draft = resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft: true, liveDraft: true });
  assert.equal(draft.tier, 'draft');
  assert.equal(draft.platformBuilds, false);
  assert.match(draft.scope, /draft tier: platform builds not run/);
  const ready = resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft: false, liveDraft: false });
  assert.equal(ready.tier, 'full');
  assert.equal(ready.platformBuilds, true);
});

test('tier: a stale draft payload on a PR that is now ready runs the full tier', () => {
  const result = resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft: true, liveDraft: false });
  assert.equal(result.tier, 'full');
});

test('tier: a ready payload on a PR that has since gone back to draft runs the draft tier', () => {
  const result = resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft: false, liveDraft: true });
  assert.equal(result.tier, 'draft');
});

test('tier: an unreadable live state fails closed to the full tier, whatever the payload says', () => {
  for (const payloadDraft of [true, false, undefined]) {
    for (const liveDraft of [null, undefined, 'maybe']) {
      assert.equal(resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft, liveDraft }).tier, 'full');
    }
  }
});

test('tier: master PRs and manual runs are always full, draft or not', () => {
  for (const draft of [true, false]) {
    assert.equal(resolveTier({ eventName: 'pull_request', baseRef: 'master', payloadDraft: draft, liveDraft: draft }).tier, 'full');
  }
  assert.equal(resolveTier({ eventName: 'workflow_dispatch', baseRef: '', payloadDraft: undefined, liveDraft: undefined }).tier, 'full');
});

test('tier: any base other than dev fails closed to the full tier, even a draft with a readable state', () => {
  for (const baseRef of ['release/0.8.4', 'feature/x', '', undefined]) {
    const result = resolveTier({ eventName: 'pull_request', baseRef, payloadDraft: true, liveDraft: true });
    assert.equal(result.tier, 'full', `base ${baseRef} must run full`);
  }
  assert.equal(resolveTier({ eventName: 'pull_request', baseRef: 'dev', payloadDraft: true, liveDraft: true }).tier, 'draft');
});

test('tier: the aggregator refuses a draft-tier result for any base other than dev', () => {
  assert.throws(() => assertDraftTierStillValid({ tier: 'draft', baseRef: 'release/0.8.4', liveDraft: true }), /only validate a PR into dev/);
  assert.throws(() => assertDraftTierStillValid({ tier: 'draft', baseRef: undefined, liveDraft: true }), /only validate a PR into dev/);
});

test('aggregate: a missing tier is an error, never treated as full', () => {
  const needs = { flutter_quality: { result: 'success' } };
  assert.throws(() => validateJobResults(needs, ['flutter_quality'], {}), /Unknown validation tier: missing/);
  const script = resolve(dirname(fileURLToPath(import.meta.url)), 'validate_job_results.mjs');
  const run = spawnSync(process.execPath, [script], {
    env: { ...process.env, NEEDS_JSON: JSON.stringify(needs), EXPECTED_JOBS: 'flutter_quality', TIER: '', GITHUB_STEP_SUMMARY: '', GITHUB_OUTPUT: '' },
    encoding: 'utf8',
  });
  assert.notEqual(run.status, 0);
  assert.match(run.stderr, /Unknown validation tier: missing/);
});

test('tier: the aggregator refuses a draft-tier result unless the PR is still confirmed draft into dev', () => {
  assertDraftTierStillValid({ tier: 'draft', baseRef: 'dev', liveDraft: true });
  assertDraftTierStillValid({ tier: 'full', baseRef: 'master', liveDraft: false });
  assert.throws(() => assertDraftTierStillValid({ tier: 'draft', baseRef: 'dev', liveDraft: false }), /ready for review/);
  assert.throws(() => assertDraftTierStillValid({ tier: 'draft', baseRef: 'dev', liveDraft: null }), /could not be confirmed/);
  assert.throws(() => assertDraftTierStillValid({ tier: 'draft', baseRef: 'master', liveDraft: true }), /only validate a PR into dev/);
  assert.throws(() => assertDraftTierStillValid({ tier: 'bogus', baseRef: 'dev', liveDraft: true }), /Unknown validation tier/);
});

test('tier: live draft state is read from the PR API and any failure is reported as unknown', async () => {
  const calls = [];
  const ok = (draft) => async (url, init) => {
    calls.push({ url, init });
    return { ok: true, json: async () => ({ draft }) };
  };
  const args = { repository: 'kubus-project/art.kubus', number: '7', token: 't' };
  assert.equal(await fetchLiveDraft({ ...args, fetchImpl: ok(true) }), true);
  assert.equal(await fetchLiveDraft({ ...args, fetchImpl: ok(false) }), false);
  assert.match(calls[0].url, /\/repos\/kubus-project\/art\.kubus\/pulls\/7$/);
  assert.equal(calls[0].init.headers.Authorization, 'Bearer t');
  assert.equal(await fetchLiveDraft({ ...args, fetchImpl: async () => ({ ok: false, status: 403 }) }), null);
  assert.equal(await fetchLiveDraft({ ...args, fetchImpl: async () => { throw new Error('network'); } }), null);
  assert.equal(await fetchLiveDraft({ ...args, fetchImpl: ok('yes') }), null);
  assert.equal(await fetchLiveDraft({ ...args, token: '', fetchImpl: ok(true) }), null);
});

test('aggregate: draft tier accepts skipped platform jobs but never lets them vouch for a full run', () => {
  const needs = {
    changes: { result: 'success' },
    flutter_quality: { result: 'success' },
    web_artifact: { result: 'skipped' },
    android: { result: 'skipped' },
    ios: { result: 'skipped' },
  };
  const expected = Object.keys(needs);
  validateJobResults(needs, expected, { tier: 'draft' });
  // The same skipped platform jobs are not acceptable when a full run must have executed everything.
  assert.throws(() => validateJobResults(needs, expected, { tier: 'full', fullRun: true }), /android: skipped/);
  // A path-filtered full-tier run on dev may still skip jobs the classifier did not select.
  validateJobResults(needs, expected, { tier: 'full', fullRun: false });
  // Draft tier must not hide a failure.
  assert.throws(() => validateJobResults({ ...needs, flutter_quality: { result: 'failure' } }, expected, { tier: 'draft' }));
  assert.throws(() => validateJobResults(needs, expected, { tier: 'bogus' }), /Unknown validation tier/);
});

test('aggregate: skipped platform jobs are reported as not run by tier in a draft run', () => {
  const needs = {
    flutter_quality: { result: 'success' },
    web_artifact: { result: 'skipped' },
    android: { result: 'skipped' },
    ios: { result: 'skipped' },
    web_routing: { result: 'success' },
  };
  const expected = Object.keys(needs);
  assert.deepEqual(describeSkippedJobs(needs, expected, 'draft'), [
    '- `web_artifact`: not run by tier (draft tier: platform builds and browser smoke not run)',
    '- `android`: not run by tier (draft tier: platform builds and browser smoke not run)',
    '- `ios`: not run by tier (draft tier: platform builds and browser smoke not run)',
  ]);
  // The same skips in a full run are path-classification skips, never reported as tier skips.
  const fullLines = describeSkippedJobs(needs, expected, 'full');
  assert.equal(fullLines.length, 3);
  assert.ok(fullLines.every((line) => line.endsWith('skipped by path classification')));
});

test('PR validation workflow wires the tiers without weakening the required check', () => {
  const content = workflow('pr-validation.yml');
  assert.match(content, /types:\s*\[opened, synchronize, reopened, ready_for_review\]/);
  assert.equal(requiredJobContext('full'), 'PR validation required');
  assert.match(content, /node scripts\/ci\/pr_validation_tier\.mjs/);
  // Concurrency still cancels superseded runs of the same PR.
  assert.match(content, /group:\s*pr-validation-\$\{\{ github\.event\.pull_request\.number \|\| github\.ref_name \}\}\s+cancel-in-progress:\s*true/);
  const job = (name, next) => content.slice(content.indexOf(`\n  ${name}:`), next ? content.indexOf(`\n  ${next}:`) : undefined);
  for (const [name, next] of [['web_artifact', 'backend_contract'], ['android', 'ios'], ['ios', 'web_routing']]) {
    assert.match(job(name, next), /needs\.changes\.outputs\.tier == 'full'/, `${name} must be gated on the full tier`);
  }
  // The cheap real signals stay in the draft tier.
  for (const [name, next] of [['guardrails', 'documentation'], ['documentation', 'flutter_static'], ['backend_contract', 'android'], ['web_routing', 'required']]) {
    assert.doesNotMatch(job(name, next), /outputs\.tier/, `${name} must run in the draft tier`);
  }
  // The Flutter check is split into parts; all but the motion acceptance run in the draft tier.
  for (const [name, next] of [['flutter_static', 'flutter_tests'], ['flutter_tests', 'flutter_contracts'], ['flutter_contracts', 'flutter_motion']]) {
    const part = job(name, next);
    assert.doesNotMatch(part.slice(0, part.indexOf('steps:')), /outputs\.tier/, `${name} must run in the draft tier`);
  }
  const motion = job('flutter_motion', 'flutter_quality');
  assert.match(motion.slice(0, motion.indexOf('steps:')), /needs\.changes\.outputs\.tier == 'full'/, 'motion acceptance must be full-tier only');
  const flutter = job('flutter_static', 'map_browser_regression');
  assert.match(flutter, /flutter analyze --fatal-infos --fatal-warnings/);
  assert.match(flutter, /flutter test --coverage "\$\{files\[@\]\}"; else flutter test "\$\{files\[@\]\}"; fi/);
  // These tests skip without the switch, so a step in every tier has to run them with it.
  assert.match(flutter, /- name: Consented analytics contracts with analytics enabled\n(?:\s*#.*\n)*\s*run: flutter test --dart-define=ANALYTICS_APP_ENABLED=true test\/services\/attribution_actor_transition_test\.dart test\/services\/consented_attribution_contract_test\.dart/);
  for (const step of ['Community feature flag contracts in both configurations']) {
    const at = flutter.indexOf(`- name: ${step}`);
    assert.ok(at > 0, `${step} step exists`);
    assert.match(flutter.slice(at, at + 220), /if:\s*\$\{\{ needs\.changes\.outputs\.tier == 'full' \}\}/, `${step} must be full-tier only`);
  }
  assert.doesNotMatch(flutter, /map_screen_web_smoke_test/, 'the Chrome widget test must not share the 60-minute flutter_quality budget');
  // The browser widget test is its own full-tier job with its own budget, and the aggregate requires it.
  const mapBrowser = job('map_browser_regression', 'web_artifact');
  assert.match(mapBrowser.slice(0, mapBrowser.indexOf('steps:')), /needs\.changes\.outputs\.tier == 'full'/, 'map_browser_regression must be full-tier only');
  assert.match(mapBrowser, /timeout-minutes:\s*45/);
  assert.match(mapBrowser, /playwright install --with-deps chromium/);
  assert.match(mapBrowser, /CHROME_EXECUTABLE=.*chromium\.executablePath\(\)/);
  assert.match(mapBrowser, /flutter test --platform chrome --reporter expanded --concurrency=1 test\/map\/map_screen_web_smoke_test\.dart/);
  assert.doesNotMatch(mapBrowser, /--ignore-timeouts/, 'a suite-load failure must fail in minutes, not wait for the job limit');
  const controlAt = mapBrowser.indexOf('- name: Browser harness positive control');
  const mapStepAt = mapBrowser.indexOf('- name: Mounted map fallback revocation in Chrome');
  assert.ok(controlAt > 0 && controlAt < mapStepAt, 'the browser harness positive control runs before the map test');
  assert.match(mapBrowser.slice(controlAt, mapStepAt), /test\/web\/basic_browser_smoke_test\.dart[\s\S]*All tests passed/);
  assert.match(mapBrowser.slice(controlAt, mapStepAt), /test\/widgets\/map\/glass\/kubus_map_platform_backdrop_mount_browser_test\.dart/);
  // Browser-only account tests are skipped by the VM suite, so CI names each one and requires its own pass.
  const accountAt = mapBrowser.indexOf('- name: Sign-in and wallet connection in Chrome');
  assert.ok(accountAt > mapStepAt, 'the account browser tests run after the map test');
  const accountStep = mapBrowser.slice(accountAt, mapBrowser.indexOf('- name: Spatial viewer page smoke in Chromium'));
  assert.match(accountStep, /timeout-minutes:\s*10/);
  for (const file of ['test/web/sign_in_web_google_auth_browser_test.dart', 'test/web/connectwallet_browser_wallet_ui_test.dart', 'test/web/browser_session_logout_intent_store_browser_test.dart']) {
    assert.ok(accountStep.includes(file), `${file} runs in Chrome`);
    assert.ok(existsSync(resolve(repositoryRoot, file)), `${file} exists`);
  }
  assert.match(accountStep, /flutter test --platform chrome --reporter expanded --concurrency=1 "\$file"[\s\S]*grep -q "All tests passed"/);
  // The canonical public-entry resize cases need a real browser because they
  // change the live viewport and exercise the route observer during hand-off.
  const resizeAt = mapBrowser.indexOf('- name: Canonical public entry resize in Chrome');
  const spatialAt = mapBrowser.indexOf('- name: Spatial viewer page smoke in Chromium');
  assert.ok(resizeAt > accountAt && spatialAt > resizeAt, 'the public-entry resize browser test has its own step');
  const resizeStep = mapBrowser.slice(resizeAt, spatialAt);
  assert.match(resizeStep, /timeout-minutes:\s*20/);
  assert.match(resizeStep, /flutter test --platform chrome --reporter expanded --concurrency=1 test\/screens\/desktop\/canonical_public_entry_resize_test\.dart/);
  assert.match(resizeStep, /grep -q "All tests passed" public-entry-resize\.log/);
  assert.ok(existsSync(resolve(repositoryRoot, 'test/screens/desktop/canonical_public_entry_resize_test.dart')));
  // The spatial viewer's browser proof and asset contract are wired into CI, not manual-only.
  assert.match(mapBrowser, /node scripts\/qa\/spatial_viewer_smoke\.mjs/);
  assert.match(mapBrowser, /flutter build web --release -t tool\/qa\/spatial_viewer_web_harness_main\.dart --output build\/spatial-harness/);
  assert.match(mapBrowser, /node scripts\/qa\/spatial_viewer_flutter_smoke\.mjs/);
  assert.match(content, /node --test [^\n]*test\/spatial_viewer_asset_contract\.test\.js/, 'the spatial viewer asset contract test runs in the guardrails job');
  assert.match(content.slice(content.indexOf('\n  required:')), /^\s+- map_browser_regression$/m, 'the required aggregate must need map_browser_regression');
  assert.match(content, /EXPECTED_JOBS:[^\n]*map_browser_regression/);
  const required = content.slice(content.indexOf('\n  required:'));
  assert.match(required, /pull-requests:\s*read/);
  assert.match(required, /TIER:\s*\$\{\{ needs\.changes\.outputs\.tier \}\}/);
  assert.match(required, /FULL_RUN:\s*\$\{\{ needs\.changes\.outputs\.full \}\}/);
  assert.match(required, /tier: \$\{\{ steps\.aggregate\.outputs\.tier \}\}/);
});

// ---- Draft results can never satisfy the required check ---------------------

// The check context a run reports under, given the PR situation: the tier is resolved exactly as
// the `changes` job does, then mapped through the workflow's own `required` job name expression.
const contextFor = (situation) => requiredJobContext(resolveTier(situation).tier);
const dev = { eventName: 'pull_request', baseRef: 'dev' };

test('context: a draft PR into dev reports under the non-required draft context', () => {
  const context = contextFor({ ...dev, payloadDraft: true, liveDraft: true });
  assert.equal(context, DRAFT_CHECK_CONTEXT);
  assert.notEqual(context, REQUIRED_CHECK_CONTEXT);
  assert.equal(context, checkContextForTier('draft'));
});

test('context: draft to ready on the same SHA moves the result to the required context', () => {
  // First run: opened as a draft. The result lands on the draft context only, so the required
  // context has no result at all for this SHA and cannot be satisfied by it.
  assert.equal(contextFor({ ...dev, payloadDraft: true, liveDraft: true }), DRAFT_CHECK_CONTEXT);
  // ready_for_review on the same head: the payload and the live state both say ready.
  assert.equal(contextFor({ ...dev, payloadDraft: false, liveDraft: false }), REQUIRED_CHECK_CONTEXT);
  // A stale draft payload that races the transition still resolves from the live state.
  assert.equal(contextFor({ ...dev, payloadDraft: true, liveDraft: false }), REQUIRED_CHECK_CONTEXT);
});

test('context: ready PRs into dev and every PR into master report under the required context', () => {
  assert.equal(contextFor({ ...dev, payloadDraft: false, liveDraft: false }), REQUIRED_CHECK_CONTEXT);
  for (const draft of [true, false]) {
    assert.equal(contextFor({ eventName: 'pull_request', baseRef: 'master', payloadDraft: draft, liveDraft: draft }), REQUIRED_CHECK_CONTEXT);
  }
  assert.equal(contextFor({ eventName: 'workflow_dispatch', baseRef: '' }), REQUIRED_CHECK_CONTEXT);
});

test('context: a missing or unreadable tier fails closed onto the required context', () => {
  for (const liveDraft of [null, undefined, 'maybe']) {
    assert.equal(contextFor({ ...dev, payloadDraft: true, liveDraft }), REQUIRED_CHECK_CONTEXT);
  }
  // The tier output itself missing (the `changes` job failed or was skipped) is not 'draft'.
  for (const tier of ['', undefined, null, 'bogus', 'Draft']) {
    assert.equal(requiredJobContext(tier), REQUIRED_CHECK_CONTEXT);
    assert.equal(checkContextForTier(tier), REQUIRED_CHECK_CONTEXT);
  }
  // ...and the aggregator then rejects it rather than reporting success there.
  assert.throws(() => validateJobResults({ changes: { result: 'success' } }, ['changes'], { tier: '' }), /Unknown validation tier: missing/);
  assert.throws(() => validateJobResults({ changes: { result: 'success' } }, ['changes'], { tier: undefined }), /Unknown validation tier: missing/);
});

test('context: failed, cancelled and missing jobs are never accepted in either tier', () => {
  for (const tier of ['draft', 'full']) {
    for (const fullRun of [false, true]) {
      for (const result of ['failure', 'cancelled', undefined]) {
        const needs = { guardrails: { result: 'success' }, flutter_quality: { result } };
        assert.throws(
          () => validateJobResults(needs, ['guardrails', 'flutter_quality'], { tier, fullRun }),
          /Required job results were not acceptable: flutter_quality/,
          `${tier}/${fullRun}/${result}`,
        );
      }
    }
  }
  assert.throws(() => validateJobResults({ guardrails: { result: 'success' } }, ['guardrails', 'flutter_quality'], { tier: 'full' }), /flutter_quality: missing/);
});

test('context: the aggregator step fails the job for a missing tier or a cancelled dependency', () => {
  const script = resolve(dirname(fileURLToPath(import.meta.url)), 'validate_job_results.mjs');
  const run = (needs, tier) => spawnSync(process.execPath, [script], {
    env: { ...process.env, NEEDS_JSON: JSON.stringify(needs), EXPECTED_JOBS: 'guardrails', TIER: tier, FULL_RUN: 'false', GITHUB_STEP_SUMMARY: '', GITHUB_OUTPUT: '' },
    encoding: 'utf8',
  });
  assert.equal(run({ guardrails: { result: 'success' } }, 'full').status, 0);
  assert.notEqual(run({ guardrails: { result: 'success' } }, '').status, 0);
  assert.notEqual(run({ guardrails: { result: 'cancelled' } }, 'full').status, 0);
  assert.notEqual(run({ guardrails: { result: 'failure' } }, 'draft').status, 0);
});

test('context: the workflow reserves the required name for non-draft tiers and nothing else uses it', () => {
  const content = workflow('pr-validation.yml');
  assert.equal(requiredJobContext('draft'), DRAFT_CHECK_CONTEXT);
  assert.notEqual(DRAFT_CHECK_CONTEXT, REQUIRED_CHECK_CONTEXT);
  assert.ok(!DRAFT_CHECK_CONTEXT.startsWith(REQUIRED_CHECK_CONTEXT), 'a prefix match must not let the draft context pass for the required one');
  // No other job may be named like the required context, or a draft run could still publish it.
  const names = [...content.matchAll(/\n    name: (.+)/g)].map((m) => m[1]);
  assert.equal(names.filter((name) => name.includes(REQUIRED_CHECK_CONTEXT)).length, 1, 'exactly one job may carry the required name');
  // The aggregate must run even when its dependencies fail, so the context always resolves.
  const required = content.slice(content.indexOf('\n  required:'));
  assert.match(required, /if:\s*\$\{\{ always\(\) \}\}/);
});

// ---- Browser-test module names ----------------------------------------------

// flutter_tools 3.44.2 flutter_web_platform.dart:391 (_handleStaticArtifact) answers any URL containing
// `host.dart.js` with the harness bundle, so a compiled `*host.dart` library never loads and the browser
// suite stalls at "loading" (see the W6-A bisect). Keep every lib/ and test/ file off that suffix.
test('browser test modules never end in host.dart (flutter_tools serves host.dart.js from the harness)', () => {
  const offenders = [];
  const walk = (directory) => {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      const path = resolve(directory, entry.name);
      if (entry.isDirectory()) walk(path);
      else if (/host\.dart$/.test(entry.name)) offenders.push(path.slice(repositoryRoot.length + 1));
    }
  };
  walk(resolve(repositoryRoot, 'lib'));
  walk(resolve(repositoryRoot, 'test'));
  assert.deepEqual(offenders, [], 'rename these to *mount.dart or similar; a *host.dart module never loads in a browser test');
});

// ---- Android dependency retry contract --------------------------------------

test('Android Gradle retry recognizes the three incident downloads and rejects real build failures', () => {
  const incidentSamples = [
    {
      log: 'ci-489-fail.log',
      output: "> Could not GET 'https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-stdlib/2.0.21/kotlin-stdlib-2.0.21.pom'. Received status code 429 from server: Too Many Requests",
    },
    {
      log: 'ci-489-fail-2.log',
      output: "> Could not GET 'https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugins-bom/2.2.20/kotlin-gradle-plugins-bom-2.2.20.pom'. Received status code 429 from server: Too Many Requests",
    },
    {
      log: 'android-145549252312.log',
      output: "> Could not GET 'https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugin-api/2.0.21/kotlin-gradle-plugin-api-2.0.21.pom'. Received status code 429 from server: Too Many Requests",
    },
  ];
  for (const sample of incidentSamples) {
    assert.equal(shouldRetryDownloadFailure(sample.output), true, `${sample.log} should retry its 429 download`);
  }
  for (const status of [429, 502, 503, 504]) {
    const output = `Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code ${status} from server`;
    assert.equal(shouldRetryDownloadFailure(output), true, `HTTP ${status} download failures are transient`);
  }

  const compileError = [
    '> Task :app:compileReleaseKotlin FAILED',
    'e: file:///workspace/android/app/src/main/kotlin/App.kt:12:5 Unresolved reference: missingSymbol',
  ].join('\n');
  const nonTransientFailures = [
    compileError,
    `${compileError}\nCould not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code 429`,
    "Could not GET 'https://repo.maven.apache.org/maven2/example/missing/1.0/missing-1.0.pom'. Received status code 404",
    'Could not verify checksum: checksum mismatch for artifact example-1.0.jar',
    '> There were failing tests. See the report at: build/reports/tests/test/index.html',
    'Could not resolve example:dependency:1.0 because the artifact was not found',
    'Could not resolve plugin: invalid plugin version',
    'Unrelated request failed with status code 429',
    'Timeout waiting for a task lock',
    'Could not resolve foo:bar:1.0\nconnect timeout=429 HTTP 503 test',
    'Downloading dependencies\nstatus code 429 in http test',
    'Failed to download resource; test HTTP 503 handler timed out',
    'Downloading https://services.gradle.org/x.zip\nTimeout waiting to lock build',
  ];
  for (const output of nonTransientFailures) {
    assert.equal(shouldRetryDownloadFailure(output), false, output);
  }
  assert.equal(shouldRetryDownloadFailure("Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Connection reset by peer"), true);
  assert.equal(shouldRetryDownloadFailure("Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Read timed out"), true);
});

test('Android Gradle retry has four total attempts and 30/60/120 second waits', async () => {
  assert.equal(GRADLE_RETRY_MAX_ATTEMPTS, 4);
  assert.deepEqual(GRADLE_RETRY_DELAYS_MS, [30_000, 60_000, 120_000]);

  let attempts = 0;
  const waits = [];
  const result = await runWithBoundedRetry(async () => {
    attempts += 1;
    return {
      exitCode: 1,
      output: "Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code 503 from server: Service Unavailable",
    };
  }, { sleep: async (delay) => waits.push(delay) });

  assert.deepEqual(result, { exitCode: 1, attempts: 4 });
  assert.equal(attempts, 4);
  assert.deepEqual(waits, [30_000, 60_000, 120_000]);

  attempts = 0;
  const compileResult = await runWithBoundedRetry(async () => {
    attempts += 1;
    return { exitCode: 1, output: 'Compilation failed: unresolved reference to missingSymbol' };
  }, { sleep: async () => assert.fail('compile failures must not wait or retry') });
  assert.deepEqual(compileResult, { exitCode: 1, attempts: 1 });
  assert.equal(attempts, 1);
});

test('Android workflow keeps bounded download retry before the ordinary test and release build steps', () => {
  const content = workflow('pr-validation.yml');
  const android = content.slice(content.indexOf('\n  android:'));
  const retryStart = android.indexOf('      - name: Retry transient Gradle dependency resolution');
  const testsStart = android.indexOf('      - name: AR plugin JVM unit tests');
  const apkStart = android.indexOf('      - run: flutter build apk --release');
  assert.ok(retryStart >= 0, 'Android job must keep the retry preflight step');
  assert.ok(testsStart > retryStart, 'retry preflight must precede the unit-test Gradle call');
  assert.ok(apkStart > testsStart, 'APK build must remain after the unit-test step');

  const retryStep = android.slice(retryStart, testsStart);
  assert.match(retryStep, /working-directory: android/);
  assert.match(retryStep, /node \.\.\/scripts\/ci\/gradle_transient_retry\.mjs -- \.\/gradlew --init-script \.\.\/scripts\/ci\/resolve_android_preflight\.gradle help :app:resolveCiReleaseAndTestDependencies --console=plain/);
  assert.doesNotMatch(retryStep, /:app:dependencies|:kubus_ar_android:dependencies/);

  const contractSource = readFileSync(resolve(repositoryRoot, 'scripts/ci/gradle_transient_retry.mjs'), 'utf8');
  assert.match(contractSource, /export const MAX_ATTEMPTS = 4/);
  assert.match(contractSource, /RETRY_DELAYS_MS = Object\.freeze\(\[30_000, 60_000, 120_000\]\)/);
  assert.match(contractSource, /attempt === MAX_ATTEMPTS \|\| !shouldRetryDownloadFailure\(result\.output\)/);
  assert.doesNotMatch(contractSource, /process\.env|Object\.entries\(process\.env\)/);
  const initScript = readFileSync(resolve(repositoryRoot, 'scripts/ci/resolve_android_preflight.gradle'), 'utf8');
  assert.match(initScript, /resolveCiReleaseAndTestDependencies/);
  assert.match(initScript, /\['releaseRuntimeClasspath', 'releaseCompileClasspath'\]/);
  // AGP names the unit-test classpaths after the variant, not after the test task.
  assert.match(initScript, /\['debugUnitTestRuntimeClasspath', 'debugUnitTestCompileClasspath'\]/);
  assert.doesNotMatch(initScript, /testDebugUnitTest(Runtime|Compile)Classpath/);
  // The hook must run after the variants exist, and only an included build may be skipped.
  const initCode = initScript.split('\n').filter((line) => !line.trim().startsWith('//')).join('\n');
  assert.match(initCode, /gradle\.projectsEvaluated\s*\{/);
  assert.match(initCode, /evaluatedGradle\.parent != null/);
  // A strict view of repository artifacts is resolved at execution time; nothing is skipped silently.
  assert.match(initCode, /artifactView\.lenient = false/);
  assert.match(initCode, /ModuleComponentIdentifier/);
  assert.match(initCode, /view\.artifacts\.artifactFiles\.files/);
  assert.match(initCode, /could not find \$\{target\.path\}:\$\{name\}/);
  assert.match(initCode, /resolved no files for \$\{target\.path\}:\$\{name\}/);
  assert.doesNotMatch(initCode, /skipping missing configuration|skipping optional project/);
  assert.doesNotMatch(android.slice(testsStart, apkStart), /gradle_transient_retry\.mjs/);
  assert.doesNotMatch(android.slice(apkStart), /gradle_transient_retry\.mjs/);
  assert.doesNotMatch(android.slice(0, retryStart), /GRADLE_USER_HOME:/);
});

test('a release tag must name the app version it builds', () => {
  const source = jobBlock(workflow('mobile-release.yml'), 'source').replaceAll('\r\n', '\n');
  const script = source.match(/- name: Check that the tag names the version it builds\n[\s\S]*?^ {8}run: \|\n((?:^ {10}[^\n]*\n)+)/m)?.[1];
  assert.ok(script);
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const accepts = (tag) => {
    const run = spawnSync(bash, ['--noprofile', '--norc', '-c', script], {
      env: { ...process.env, RELEASE_TAG: tag, APP_VERSION: '0.8.10' },
      encoding: 'utf8',
    });
    assert.equal(run.error, undefined);
    return run.status === 0;
  };
  for (const tag of ['v0.8.10', 'v0.8.10.1', 'v0.8.10.12', 'v0.8.10-rc.1', 'v0.8.10-alpha']) assert.ok(accepts(tag), tag);
  for (const tag of ['v0.8.1', 'v0.8.9', 'v0.8.100', 'v0.8.10rc', 'v0.8.10.', 'v0.8.10-',
    'v0.8.10.1beta', 'v0.8.10.1.test', 'v0.8.10.1.2']) assert.ok(!accepts(tag), tag);
});

test('push and manual tag selection reach output and the exact version check', () => {
  const source = jobBlock(workflow('mobile-release.yml'), 'source').replaceAll('\r\n', '\n');
  const selectionStart = source.indexOf('if [ "$EVENT_NAME" = push ]; then');
  const selectionEnd = source.indexOf('\n          [ "$build_ios" = true ] || ios_mode=none', selectionStart);
  assert.ok(selectionStart >= 0 && selectionEnd > selectionStart);
  const selection = source.slice(selectionStart, selectionEnd).replace(/^ {10}/gm, '');
  const outputLine = source.match(/^\s*printf 'sha=%s.*ios_mode=%s.*$/m)?.[0].trim();
  assert.ok(outputLine, 'the source step writes its selected values to GITHUB_OUTPUT');
  const versionSource = source.match(/- name: Check that the tag names the version it builds\n[\s\S]*?^ {8}run: \|\n((?:^ {10}[^\n]*\n)+)/m)?.[1];
  assert.ok(versionSource, 'the exact version check is present');
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const root = mkdtempSync(join(tmpdir(), 'kubus-mobile-tag-selection-'));
  try {
    const run = (event, tag) => {
      const output = join(root, `${event}-${tag.replace(/[^a-z0-9]/gi, '_')}.txt`);
      const env = {
        ...process.env,
        EVENT_NAME: event,
        EVENT_REF: 'refs/heads/master',
        PUSH_TAG: tag,
        MANUAL_TAG: tag,
        MANUAL_TARGETS: 'both',
        MANUAL_PUBLISH: 'true',
        MANUAL_PRERELEASE: 'false',
        IOS_RELEASE_ENABLED: 'false',
        GITHUB_OUTPUT: output,
      };
      const sourceScript = `set -euo pipefail\nfail() { echo "::error::$1"; exit 1; }\nios_mode=unsigned\n${selection}\n[ "$build_ios" = true ] || ios_mode=none\nsha=0123456789abcdef\n${outputLine}\n`;
      const selected = spawnSync(bash, ['--noprofile', '--norc', '-c', sourceScript], { env, encoding: 'utf8' });
      assert.equal(selected.error, undefined);
      assert.equal(selected.status, 0, selected.stderr);
      const values = Object.fromEntries(readFileSync(output, 'utf8').trim().split('\n').map((line) => line.split('=')));
      const checked = spawnSync(bash, ['--noprofile', '--norc', '-c', versionSource.replace(/^ {10}/gm, '')], {
        env: { ...env, RELEASE_TAG: values.tag, APP_VERSION: '0.8.10' },
        encoding: 'utf8',
      });
      assert.equal(checked.error, undefined);
      return { values, accepted: checked.status === 0 };
    };

    for (const event of ['push', 'workflow_dispatch']) {
      for (const tag of ['v0.8.10', 'v0.8.10.1']) {
        const selected = run(event, tag);
        assert.equal(selected.values.publish, 'true', `${event} ${tag}`);
        assert.equal(selected.values.prerelease, 'false', `${event} ${tag}`);
        assert.equal(selected.accepted, true, `${event} ${tag}`);
      }
      for (const tag of ['v0.8.10-rc.1', 'v0.8.10.1-rc.1']) {
        const candidate = run(event, tag);
        assert.equal(candidate.values.publish, 'false', `${event} ${tag} is not published`);
        assert.equal(candidate.values.prerelease, 'true', `${event} ${tag} is marked prerelease`);
        assert.equal(candidate.accepted, true, `${event} ${tag} names this version`);
      }
      for (const tag of ['v0.8.10.1beta', 'v0.8.10.1.test', 'v0.8.10.1.2']) {
        const malformed = run(event, tag);
        assert.equal(malformed.values.publish, 'true', `${event} selection is checked before publication`);
        assert.equal(malformed.accepted, false, `${event} rejects ${tag}`);
      }
    }
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('an existing mobile release blocks publication but allows the same tag as workflow artifacts', () => {
  const source = jobBlock(workflow('mobile-release.yml'), 'source');
  const start = source.indexOf('if [ "$publish" = true ] && gh release view');
  const end = source.indexOf('\n          fi', start);
  assert.ok(start >= 0 && end > start, 'the existing-release publication guard is present');
  const guard = source.slice(start, end + '\n          fi'.length).replace(/^ {10}/gm, '');
  const gitBash = join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe');
  const bash = process.env.BASH_BIN || (process.platform === 'win32' && existsSync(gitBash) ? gitBash : 'bash');
  const run = (publish) => spawnSync(bash, ['--noprofile', '--norc', '-c', [
    'set -euo pipefail',
    'fail() { echo "::error::$1"; exit 1; }',
    'tag=v0.8.3',
    'GITHUB_REPOSITORY=kubus/test',
    'gh() { [ "$1" = release ] && [ "$2" = view ] && [ "$3" = "$tag" ] && [ "$4" = --repo ] && [ "$5" = "$GITHUB_REPOSITORY" ]; }',
    `publish=${publish}`,
    guard,
  ].join('\n')], { encoding: 'utf8' });

  const publish = run('true');
  assert.equal(publish.error, undefined);
  assert.equal(publish.status, 1, publish.stdout + publish.stderr);
  assert.match(publish.stdout, /publish_github_release=false/);
  assert.match(publish.stdout, /skips GitHub publication/i);
  assert.match(publish.stdout, /IOS_ASC_ACTION.*unset/i);
  assert.doesNotMatch(publish.stdout, /to get workflow artifacts only/i);
  const artifactsOnly = run('false');
  assert.equal(artifactsOnly.error, undefined);
  assert.equal(artifactsOnly.status, 0, artifactsOnly.stdout + artifactsOnly.stderr);
});

test('production browsers verify the same sealed artifact in parallel before protected promotion', () => {
  const artifact = workflow('web-artifact.yml');
  const gate = jobBlock(artifact, 'browsers');
  assert.match(gate, /needs: build/);
  assert.match(gate, /inputs\.deployment_environment == 'production'.*chromium.*firefox.*webkit/);
  assert.match(gate, /actions\/download-artifact@[\s\S]*needs\.build\.outputs\.artifact_name[\s\S]*sha256sum -c SHA256SUMS/);
  assert.match(gate, /QA_BROWSERS:.*matrix\.browser/);
  assert.match(gate, /actions\/cache@/);
  assert.match(gate, /document_title_browser_qa\.mjs/);
  assert.match(workflow('release-production.yml'), /needs: \[source, build\][\s\S]*name: production-web/);
  assert.match(artifact, /browser_set:[\s\S]*?default: chromium/);
  const title = readFileSync(resolve(repositoryRoot, 'scripts/qa/document_title_browser_qa.mjs'), 'utf8');
  assert.match(title, /chromium, firefox, webkit/);
  assert.doesNotMatch(title, /firefox : chromium/);
  for (const file of ['web_runtime_smoke', 'document_title_browser_qa']) {
    assert.match(readFileSync(resolve(repositoryRoot, 'scripts/qa/' + file + '.mjs'), 'utf8'), /await waitForUsableFrame\(page\)/);
  }
});

test('both head checks reject superseded runs, interrupted promotions recover and success has live hashes', () => {
  const action = deployAction();
  assert.match(action, /source_current[\s\S]*check_web_head\.sh[\s\S]*prepare_production[\s\S]*check_web_head\.sh[\s\S]*id: promote/);
  const check = readFileSync(resolve(repositoryRoot, 'scripts/deploy/check_web_head.sh'), 'utf8');
  assert.match(check, /Superseded[\s\S]*GITHUB_STEP_SUMMARY[\s\S]*exit 1/);
  assert.match(action, /finalize[\s\S]*failure\(\) \|\| cancelled\(\)[\s\S]*atomic_web_release\.sh" recover/);
  assert.match(action, /verify_live_web\.sh[\s\S]*finalize[\s\S]*GITHUB_STEP_SUMMARY/);
  assert.match(action, /EXPECT_PUBLIC_FLUTTER_TAKEOVER: ['"]true['"]/);
});

test('only finalized production checks public delivery and a mismatch cannot cause rollback', () => {
  const action = deployAction();
  assert.match(action, /verify_live_web\.sh[\s\S]*id: finalize[\s\S]*steps\.finalize\.outcome == 'success'[\s\S]*sudo sed .*kubus-origin.*\/etc\/hosts[\s\S]*verify_live_web\.sh public/);
  assert.match(action.split('id: rollback')[1].split('uses:')[0], /steps\.finalize\.outcome != 'success'/);
  assert.match(action, /always\(\).*production_smoke\.outcome[\s\S]*production-receipt\.md/);
  assert.doesNotMatch(action, /^\s+cmp (?!-s)/m);
});

test('production installs and launches both takeover browsers before promotion only', () => {
  const [before, after] = deployAction().split('id: promote');
  const smoke = readFileSync(resolve(repositoryRoot, 'scripts/deploy/smoke_production_web.sh'), 'utf8');
  assert.match(before, /npm ci[\s\S]*playwright install --with-deps chromium firefox[\s\S]*chromium, firefox[\s\S]*await .*\.launch\([\s\S]*await .*\.close\(/);
  assert.doesNotMatch(after + smoke, /playwright install|npm .*?\bci\b/);
  assert.match(smoke, /run qa:public-takeover/);
});

test('production allows the full sequential takeover, SEO and deployment budgets', () => {
  const smoke = readFileSync(resolve(repositoryRoot, 'scripts/deploy/smoke_production_web.sh'), 'utf8');
  const minutes = Number(smoke.match(/(\d+)m node scripts\/qa\/production_seo_contract/)[1]);
  assert.ok(minutes * 60 > 24 * 25);
  const job = Number(workflow('release-production.yml').split('\n  deploy:')[1].match(/timeout-minutes: (\d+)/)[1]);
  const takeover = Number(smoke.match(/(\d+)m npm .*qa:public-takeover/)[1]);
  assert.ok(takeover * 60 >= 6 * 60 + 12 * 30 + 12 * 30 + 4 * 30 + 4 * 90 + 2 * 180 + 120);
  assert.ok(job >= 17 + 4 + 80 + 7 + 6 * 4 + 6 + takeover + minutes + 4 * 4 + 3 + 15);
});
