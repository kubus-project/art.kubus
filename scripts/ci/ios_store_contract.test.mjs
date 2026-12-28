// What the iPhone build declares must match what it can do. Sources checked
// 22 December 2026: developer.apple.com/news/upcoming-requirements (minimum
// deployment target iOS 13 from 9 September 2026) and the privacy manifest and
// required-reason API documentation.
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const read = (path) => readFileSync(resolve(root, path), 'utf8').replaceAll('\r\n', '\n');

const plists = ['ios/Runner/Info.plist', 'native/store_profile/ios/Runner/Info.plist'];
const project = () => read('ios/Runner.xcodeproj/project.pbxproj');

// Purpose strings the linked code can ask for, or that Apple's upload check
// looks for because a plugin references the API.
const purposeKeys = [
  'NSAppleMusicUsageDescription',
  'NSCameraUsageDescription',
  'NSFaceIDUsageDescription',
  'NSLocalNetworkUsageDescription',
  'NSLocationAlwaysAndWhenInUseUsageDescription',
  'NSLocationWhenInUseUsageDescription',
  'NSMicrophoneUsageDescription',
  'NSPhotoLibraryAddUsageDescription',
  'NSPhotoLibraryUsageDescription',
];

test('every purpose string the build can need is declared, and nothing broader', () => {
  for (const path of plists) {
    const plist = read(path);
    for (const key of purposeKeys) {
      assert.match(plist, new RegExp(`<key>${key}</key>\\s*<string>[^<]{20,}</string>`), `${path}: ${key}`);
    }
    assert.doesNotMatch(plist, /NSLocationAlwaysUsageDescription|NSUserTrackingUsageDescription|NSMotionUsageDescription/, path);
    assert.doesNotMatch(plist, /UIBackgroundModes|NSAllowsArbitraryLoads/, path);
  }
});

test('purpose strings are localised in English and Slovene and shipped', () => {
  const keys = (locale) => [...read(`ios/Runner/${locale}.lproj/InfoPlist.strings`)
    .matchAll(/^"(\w+)"\s*=\s*"[^"]+";$/gm)].map((match) => match[1]).sort();
  // English keeps the Face ID sentence from Info.plist, which differs between
  // the store and the regular profile.
  assert.deepEqual(keys('en'), purposeKeys.filter((key) => key !== 'NSFaceIDUsageDescription'));
  assert.deepEqual(keys('sl'), purposeKeys);
  const xcode = project();
  assert.match(xcode, /InfoPlist\.strings in Resources \*\/,/);
  assert.match(xcode, /path = en\.lproj\/InfoPlist\.strings;/);
  assert.match(xcode, /path = sl\.lproj\/InfoPlist\.strings;/);
  assert.match(xcode, /knownRegions = \(\n\s*en,\n\s*sl,\n\s*Base,/);
});

test('the app targets an iOS version that App Store Connect accepts', () => {
  const targets = [...project().matchAll(/IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+);/g)];
  assert.equal(targets.length, 3);
  for (const [, version] of targets) assert.ok(Number(version) >= 13, version);
});

test('the privacy manifest is bundled, denies tracking and names what is collected', () => {
  const path = 'ios/Runner/PrivacyInfo.xcprivacy';
  assert.ok(existsSync(resolve(root, path)), `${path} is missing`);
  assert.match(project(), /PrivacyInfo\.xcprivacy in Resources \*\/,/);
  const manifest = read(path);
  assert.match(manifest, /<key>NSPrivacyTracking<\/key>\s*<false\/>/);
  assert.match(manifest, /<key>NSPrivacyTrackingDomains<\/key>\s*<array\/>/);
  assert.match(manifest, /NSPrivacyAccessedAPICategoryFileTimestamp<\/string>[\s\S]*?<string>C617\.1<\/string>/);
  const collected = [...manifest.matchAll(/NSPrivacyCollectedDataType(?!Linked|Tracking|Purpose)<\/key>\s*<string>NSPrivacyCollectedDataType(\w+)<\/string>/g)]
    .map((match) => match[1]).sort();
  assert.deepEqual(collected, [
    'CrashData', 'CustomerSupport', 'DeviceID', 'EmailAddress', 'EmailsOrTextMessages', 'Name',
    'OtherDiagnosticData', 'OtherUserContent', 'PhotosorVideos', 'PreciseLocation', 'ProductInteraction', 'UserID',
  ]);
  assert.equal([...manifest.matchAll(/NSPrivacyCollectedDataTypeTracking<\/key>\s*<false\/>/g)].length,
    collected.length);
});

test('pull requests compile the store profile for iOS too', () => {
  const workflow = read('.github/workflows/pr-validation.yml');
  const job = workflow.slice(workflow.indexOf('\n  ios:\n'), workflow.indexOf('\n  web_routing:\n'));
  assert.match(job, /profile: \[standard, store\]/);
  for (const command of [
    'cp pubspec.store.yaml pubspec.yaml',
    'cp pubspec.store.lock pubspec.lock',
    'flutter pub get --enforce-lockfile',
    'node scripts/assert_store_lock.mjs pubspec.store.lock',
    'node scripts/prepare_store_native.mjs --apply',
    'flutter build ios --release --no-codesign -v $WEB3_DEFINE',
    "matrix.profile == 'store' && '--dart-define=KUBUS_WEB3_ENABLED=false'",
  ]) {
    assert.ok(job.includes(command), command);
  }
});
