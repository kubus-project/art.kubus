import assert from 'node:assert/strict';
import {
  mkdtempSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import test from 'node:test';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const script = resolve(dirname(fileURLToPath(import.meta.url)), 'scan_store_artifact.mjs');

function crc32(bytes) {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function zip(entries) {
  const localRecords = [];
  const centralRecords = [];
  let localOffset = 0;
  for (const [name, rawData] of entries) {
    const nameBytes = Buffer.from(name, 'utf8');
    const data = Buffer.isBuffer(rawData) ? rawData : Buffer.from(rawData, 'utf8');
    const checksum = crc32(data);
    const local = Buffer.alloc(30 + nameBytes.length + data.length);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4);
    local.writeUInt16LE(0x0800, 6);
    local.writeUInt16LE(0, 8);
    local.writeUInt32LE(checksum, 14);
    local.writeUInt32LE(data.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(nameBytes.length, 26);
    local.writeUInt16LE(0, 28);
    nameBytes.copy(local, 30);
    data.copy(local, 30 + nameBytes.length);
    localRecords.push(local);

    const central = Buffer.alloc(46 + nameBytes.length);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(20, 4);
    central.writeUInt16LE(20, 6);
    central.writeUInt16LE(0x0800, 8);
    central.writeUInt16LE(0, 10);
    central.writeUInt32LE(checksum, 16);
    central.writeUInt32LE(data.length, 20);
    central.writeUInt32LE(data.length, 24);
    central.writeUInt16LE(nameBytes.length, 28);
    central.writeUInt16LE(0, 30);
    central.writeUInt16LE(0, 32);
    central.writeUInt16LE(0, 34);
    central.writeUInt32LE(0, 38);
    central.writeUInt32LE(localOffset, 42);
    nameBytes.copy(central, 46);
    centralRecords.push(central);
    localOffset += local.length;
  }

  const centralDirectory = Buffer.concat(centralRecords);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(entries.length, 8);
  end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(centralDirectory.length, 12);
  end.writeUInt32LE(localOffset, 16);
  return Buffer.concat([...localRecords, centralDirectory, end]);
}

function length8(value) {
  if (value < 0x80) return Buffer.from([value]);
  return Buffer.from([0x80 | (value >> 8), value & 0xff]);
}

function androidStringPool(strings) {
  const encoded = strings.map((value) => {
    const text = Buffer.from(value, 'utf8');
    return Buffer.concat([length8(value.length), length8(text.length), text, Buffer.from([0])]);
  });
  const headerSize = 28;
  const stringsStart = headerSize + strings.length * 4;
  const stringBytes = Buffer.concat(encoded);
  const chunk = Buffer.alloc(stringsStart + stringBytes.length);
  chunk.writeUInt16LE(0x0001, 0);
  chunk.writeUInt16LE(headerSize, 2);
  chunk.writeUInt32LE(chunk.length, 4);
  chunk.writeUInt32LE(strings.length, 8);
  chunk.writeUInt32LE(0, 12);
  chunk.writeUInt32LE(0x00000100, 16);
  chunk.writeUInt32LE(stringsStart, 20);
  chunk.writeUInt32LE(0, 24);
  let relative = 0;
  encoded.forEach((value, index) => {
    chunk.writeUInt32LE(relative, headerSize + index * 4);
    relative += value.length;
  });
  stringBytes.copy(chunk, stringsStart);
  return chunk;
}

function androidStartTag(strings, attributes) {
  const elementIndex = strings.indexOf('data');
  const chunk = Buffer.alloc(36 + attributes.length * 20);
  chunk.writeUInt16LE(0x0102, 0);
  chunk.writeUInt16LE(16, 2);
  chunk.writeUInt32LE(chunk.length, 4);
  chunk.writeUInt32LE(1, 8);
  chunk.writeUInt32LE(0xffffffff, 12);
  chunk.writeUInt32LE(0xffffffff, 16);
  chunk.writeUInt32LE(elementIndex, 20);
  chunk.writeUInt16LE(20, 24);
  chunk.writeUInt16LE(20, 26);
  chunk.writeUInt16LE(attributes.length, 28);
  let offset = 36;
  for (const [name, value] of attributes) {
    chunk.writeUInt32LE(0xffffffff, offset);
    chunk.writeUInt32LE(strings.indexOf(name), offset + 4);
    chunk.writeUInt32LE(strings.indexOf(value), offset + 8);
    chunk.writeUInt16LE(8, offset + 12);
    chunk[offset + 14] = 0;
    chunk[offset + 15] = 0x03;
    chunk.writeUInt32LE(strings.indexOf(value), offset + 16);
    offset += 20;
  }
  return chunk;
}

function binaryManifest({ forbiddenPackage = null, walletCallback = false } = {}) {
  const strings = ['manifest', 'data', 'scheme', 'host'];
  if (forbiddenPackage) strings.push(forbiddenPackage);
  if (walletCallback) strings.push('artkubus', 'walletconnect');
  const pool = androidStringPool(strings);
  const chunks = [pool];
  if (walletCallback) {
    chunks.push(androidStartTag(strings, [['scheme', 'artkubus'], ['host', 'walletconnect']]));
  }
  const content = Buffer.concat(chunks);
  const root = Buffer.alloc(8 + content.length);
  root.writeUInt16LE(0x0003, 0);
  root.writeUInt16LE(8, 2);
  root.writeUInt32LE(root.length, 4);
  content.copy(root, 8);
  return root;
}

function encodePlistAscii(text) {
  const data = Buffer.from(text, 'ascii');
  if (data.length < 15) return Buffer.concat([Buffer.from([0x50 | data.length]), data]);
  return Buffer.concat([Buffer.from([0x5f, 0x10, data.length]), data]);
}

function binaryInfoPlistQueryScheme(scheme) {
  const objects = [
    Buffer.from([0xd1, 0x01, 0x02]), // root dictionary: key ref 1, value ref 2
    encodePlistAscii('LSApplicationQueriesSchemes'),
    Buffer.from([0xa1, 0x03]), // one item array: ref 3
    encodePlistAscii(scheme),
  ];
  const objectBytes = Buffer.concat(objects);
  const offsets = [];
  let position = 8;
  for (const object of objects) {
    offsets.push(position);
    position += object.length;
  }
  const offsetTableOffset = position;
  const offsetTable = Buffer.from(offsets);
  const trailer = Buffer.alloc(32);
  trailer[6] = 1;
  trailer[7] = 1;
  trailer.writeBigUInt64BE(BigInt(objects.length), 8);
  trailer.writeBigUInt64BE(0n, 16);
  trailer.writeBigUInt64BE(BigInt(offsetTableOffset), 24);
  return Buffer.concat([Buffer.from('bplist00'), objectBytes, offsetTable, trailer]);
}

const androidManifest = '<?xml version="1.0"?><manifest package="com.art.kubus"><application/></manifest>';
const cleanPlist = '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleName</key><string>art.kubus</string></dict></plist>';

function apk(entries = []) {
  const files = new Map([
    ['AndroidManifest.xml', androidManifest],
    ['classes.dex', Buffer.from('DEX\n035\0 androidx.lifecycle.ViewModelStoreOwner java.lang.ref.PhantomReference')],
    ['lib/arm64-v8a/libapp.so', Buffer.from([0x7f, 0x45, 0x4c, 0x46])],
    ['assets/flutter_assets/AssetManifest.bin', Buffer.from('flutter assets', 'utf8')],
  ]);
  for (const [name, data] of entries) files.set(name, data);
  return zip([...files]);
}

function aab(entries = []) {
  const files = new Map([
    ['base/manifest/AndroidManifest.xml', Buffer.from([0x0a, ...Buffer.from('safe app bundle manifest')])],
    ['base/dex/classes.dex', Buffer.from('DEX\n035\0 safe code')],
    ['base/lib/arm64-v8a/libapp.so', Buffer.from([0x7f, 0x45, 0x4c, 0x46])],
    ['base/assets/flutter_assets/AssetManifest.bin', Buffer.from('flutter assets', 'utf8')],
  ]);
  for (const [name, data] of entries) files.set(name, data);
  return zip([...files]);
}

function ipa(entries = []) {
  const files = new Map([
    ['Payload/Runner.app/Info.plist', cleanPlist],
    ['Payload/Runner.app/Runner', Buffer.concat([Buffer.from([0xcf, 0xfa, 0xed, 0xfe]), Buffer.from('safe executable')])],
    ['Payload/Runner.app/Frameworks/Flutter.framework/Flutter', Buffer.from([0xcf, 0xfa, 0xed, 0xfe])],
    ['Payload/Runner.app/Frameworks/App.framework/flutter_assets/AssetManifest.bin', Buffer.from('flutter assets', 'utf8')],
  ]);
  for (const [name, data] of entries) files.set(name, data);
  return zip([...files]);
}

function scan(bytes, extension = 'apk') {
  const directory = mkdtempSync(join(tmpdir(), 'kubus-store-scan-'));
  try {
    const artifact = join(directory, `test.${extension}`);
    writeFileSync(artifact, bytes);
    const result = spawnSync(process.execPath, [script, artifact], { encoding: 'utf8' });
    let report;
    try { report = JSON.parse(result.stdout); } catch { assert.fail(`Scanner did not emit JSON: ${result.stdout}\n${result.stderr}`); }
    return { ...result, report };
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

test('clean Android APK passes and excludes the measured false positives', () => {
  const result = scan(apk());
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.report.hits, []);
  assert.match(result.stderr, /STORE SCAN PASS: 0 forbidden hit/);
});

test('clean unsigned iOS IPA passes', () => {
  const result = scan(ipa(), 'ipa');
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.report.hits, []);
});

test('DEX scan finds Dart package identifiers and leaves ViewModelStoreOwner and PhantomReference clean', () => {
  const result = scan(apk([['classes2.dex', Buffer.from('package:solana/src/rpc.dart')]]));
  assert.equal(result.status, 1);
  assert.ok(result.report.hits.some((hit) => hit.kind === 'android_dex' && hit.pattern === 'package:solana/'));
  const clean = scan(apk());
  assert.equal(clean.report.hits.length, 0);
});

test('binary Android manifest string pool and callback attributes are decoded', () => {
  const result = scan(apk([
    ['AndroidManifest.xml', binaryManifest({ forbiddenPackage: 'com/reown/appkit', walletCallback: true })],
  ]));
  assert.equal(result.status, 1);
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'com/reown' && hit.kind === 'android_manifest_string_pool'));
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'artkubus://walletconnect' && hit.kind === 'android_manifest_scheme_host'));
});

test('XML Android manifest callback scheme and host are detected together', () => {
  const manifest = '<manifest><application><data android:host="walletconnect" android:scheme="artkubus"/></application></manifest>';
  const result = scan(apk([['AndroidManifest.xml', manifest]]));
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'artkubus://walletconnect'));
});

const blockedManifestNames = [
  'io.metamask',
  'app.phantom',
  'com.solflare.mobile',
  'android.permission.READ_MEDIA_IMAGES',
  'android.permission.READ_MEDIA_VIDEO',
  'android.permission.READ_MEDIA_AUDIO',
  'android.permission.RECORD_AUDIO',
  'android.permission.WRITE_EXTERNAL_STORAGE',
];

test('a store manifest naming a wallet app or forbidden plugin permission fails', () => {
  for (const name of blockedManifestNames) {
    for (const [form, manifest] of [
      ['xml', `<manifest><queries><package android:name="${name}"/></queries></manifest>`],
      ['binary', binaryManifest({ forbiddenPackage: name })],
    ]) {
      const result = scan(apk([['AndroidManifest.xml', manifest]]));
      assert.equal(result.status, 1, `${form} manifest with ${name}: ${result.stderr}`);
      assert.ok(result.report.hits.some((hit) => hit.pattern === name), `${form} ${name}`);
    }
    const bundle = scan(aab([['base/manifest/AndroidManifest.xml',
      Buffer.from([0x0a, ...Buffer.from(`safe ${name} manifest`)])]]), 'aab');
    assert.ok(bundle.report.hits.some((hit) => hit.pattern === name), `aab ${name}`);
  }
});

test('the same names outside a manifest are not manifest hits', () => {
  const result = scan(apk([['assets/flutter_assets/assets/notes.json', blockedManifestNames.filter((name) => !/metamask|solflare/.test(name)).join(' ')]]));
  assert.equal(result.status, 0, JSON.stringify(result.report.hits));
});

test('Android native library names are scanned', () => {
  const result = scan(apk([['lib/arm64-v8a/libwalletconnect_crypto.so', Buffer.from([0x7f, 0x45, 0x4c, 0x46])]]));
  assert.ok(result.report.hits.some((hit) => hit.kind === 'android_native_library_name' && hit.pattern === 'walletconnect_'));
});

test('native library scan catches wallet identifiers, not ordinary wallet wording', () => {
  const result = scan(apk([
    ['lib/arm64-v8a/libapp.so', Buffer.concat([
      Buffer.from([0x7f, 0x45, 0x4c, 0x46]),
      Buffer.from('KUBUS_WALLETCONNECT_PROJECT_ID reown_appkit wallet balance', 'ascii'),
    ])],
  ]));
  assert.equal(result.status, 1);
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'walletconnect_'));
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'reown_'));
  assert.ok(result.report.hits.every((hit) => hit.pattern !== 'wallet'));

  const ordinary = scan(apk([
    ['lib/arm64-v8a/libapp.so', Buffer.from('wallet balance', 'ascii')],
  ]));
  assert.equal(ordinary.status, 0, ordinary.stderr);
  assert.deepEqual(ordinary.report.hits, []);
});

test('native library scan catches specific wallet copy and network labels', () => {
  const result = scan(apk([
    ['lib/arm64-v8a/libapp.so', Buffer.concat([
      Buffer.from([0x7f, 0x45, 0x4c, 0x46]),
      Buffer.from(
        'WalletConnect MetaMask Solflare Phantom, Solflare Solana wallet recovery phrase Mainnet Devnet Testnet',
        'ascii',
      ),
    ])],
  ]));
  assert.equal(result.status, 1);
  const patterns = new Set(result.report.hits.map((hit) => hit.pattern));
  for (const pattern of [
    'walletconnect',
    'metamask',
    'solflare',
    'phantom, solflare',
    'solana wallet',
    'recovery phrase',
    'mainnet',
    'devnet',
    'testnet',
  ]) {
    assert.ok(patterns.has(pattern), `expected a hit for ${pattern}`);
  }
});

test('the exact names of Android libraries pass, and the word beside them does not', () => {
  const names = [
    ['classes.dex', 'NodeMetaAndNextMask\0\x0cNodeMetaMask\0\x0eNodeVisitedBit'],
    ['classes5.dex', 'domain-config\0\x13domainNetworkPolicy\0\x04done'],
    ['org/apache/tika/mime/tika-mimetypes.xml',
      '<tika:link>http://www.adobe.com/devnet/pdf/pdf_reference_archive.html</tika:link>'],
  ];
  const clean = scan(apk(names.map(([name, text]) => [name, Buffer.from(text, 'latin1')])));
  assert.equal(clean.status, 0, clean.stderr);
  assert.deepEqual(clean.report.hits, []);

  for (const [name, text, pattern] of [
    ['classes.dex', 'NodeMetaMask\0MetaMask', 'metamask'],
    ['classes.dex', 'nodemetamask', 'metamask'],
    ['classes.dex', 'NodeMetaMaskConnector', 'metamask'],
    ['classes5.dex', 'domainNetworkPolicy\0mainnet', 'mainnet'],
    ['classes5.dex', 'subdomainNetworkPolicy', 'mainnet'],
    ['org/apache/tika/mime/tika-mimetypes.xml', 'http://www.adobe.com/devnet/ https://api.devnet.example/', 'devnet'],
  ]) {
    const result = scan(apk([[name, Buffer.from(text, 'latin1')]]));
    assert.equal(result.status, 1, text);
    assert.deepEqual(result.report.hits.map((hit) => hit.pattern), [pattern], text);
  }
});

test('native library payload scans forbidden literals as ASCII and UTF-16LE', () => {
  for (const [label, payload] of [
    ['ASCII', Buffer.from('package:solana/src/rpc.dart', 'ascii')],
    ['UTF-16LE', Buffer.from('package:solana/src/rpc.dart', 'utf16le')],
  ]) {
    const result = scan(apk([
      ['lib/arm64-v8a/libapp.so', Buffer.concat([Buffer.from([0x7f, 0x45, 0x4c, 0x46]), payload])],
    ]));
    assert.equal(result.status, 1, `${label} payload should be rejected`);
    assert.ok(result.report.hits.some((hit) =>
      hit.kind === 'android_native_library' && hit.pattern === 'package:solana/'));
  }
});

test('Android App Bundle scans module entries and reports native-library bytes', () => {
  const result = scan(aab([
    ['base/dex/classes.dex', Buffer.from('DEX\n035\0 package:bip39/words')],
  ]), 'aab');
  assert.equal(result.status, 1, result.stderr);
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'package:bip39/'));
  assert.ok(result.report.scanned.androidNativeLibraries.entries > 0);
  assert.ok(result.report.scanned.androidNativeLibraries.bytes > 0);
  assert.match(result.report.notes.join(' '), /protobuf.*raw bytes/i);
});

test('clean synthetic Android App Bundle with base module paths passes required scanner categories', () => {
  const result = scan(aab(), 'aab');
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.report.hits, []);
  assert.equal(result.report.entryCount, 4);
  assert.equal(result.report.scanned.androidManifest.entries, 1);
  assert.equal(result.report.scanned.dex.entries, 1);
  assert.equal(result.report.scanned.androidNativeLibraries.entries, 1);
  assert.equal(result.report.scanned.flutterAssets.entries, 1);
  assert.match(result.stderr, /STORE SCAN PASS: 0 forbidden hit\(s\) across 4 ZIP entries/);
});

test('nested APKs and archives under Flutter assets are scanned one level deep', () => {
  const nestedApk = scan(
    zip([['splits/base.apk', apk([['classes3.dex', Buffer.from('package:bs58/src/encoder.dart')]])]]),
    'apks',
  );
  assert.equal(nestedApk.status, 1, nestedApk.stderr);
  assert.ok(nestedApk.report.hits.some((hit) => hit.pattern === 'package:bs58/'));

  const nestedJar = zip([['org/walletconnect/Client.class', Buffer.from('com.walletconnect/relay')]]);
  const nestedAar = zip([['AndroidManifest.xml', Buffer.from('safe aar com.walletconnect metadata')]]);
  const archives = scan(apk([
    ['assets/flutter_assets/wallet-helper.jar', nestedJar],
    ['assets/flutter_assets/wallet-helper.aar', nestedAar],
  ]));
  assert.equal(archives.status, 1, archives.stderr);
  assert.ok(archives.report.hits.some((hit) => hit.pattern === 'com.walletconnect'));
  assert.ok(archives.report.scanned.nestedArchives.entries >= 2);
});

test('XML Info.plist contents and wallet query schemes are scanned', () => {
  const plist = '<?xml version="1.0"?><plist><dict><key>CFBundleURLSchemes</key><array><string>phantom://</string></array><key>LSApplicationQueriesSchemes</key><array><string>solflare</string></array></dict></plist>';
  const result = scan(ipa([['Payload/Runner.app/Info.plist', plist]]), 'ipa');
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'phantom://'));
  assert.ok(result.report.hits.some((hit) => hit.pattern === 'LSApplicationQueriesSchemes:solflare'));
});

test('binary Info.plist query schemes are decoded', () => {
  const result = scan(ipa([['Payload/Runner.app/Info.plist', binaryInfoPlistQueryScheme('phantom')]]), 'ipa');
  assert.ok(result.report.hits.some((hit) => hit.kind === 'ios_info_plist_query_scheme' && hit.pattern === 'LSApplicationQueriesSchemes:phantom'));
});

test('Mach-O string contents and framework names are scanned', () => {
  const result = scan(ipa([
    ['Payload/Runner.app/Runner', Buffer.concat([Buffer.from([0xcf, 0xfa, 0xed, 0xfe]), Buffer.from('com.coinbase.wallet')])],
    ['Payload/Runner.app/Frameworks/WalletConnectSign.framework/WalletConnectSign', Buffer.from([0xcf, 0xfa, 0xed, 0xfe])],
  ]), 'ipa');
  assert.ok(result.report.hits.some((hit) => hit.kind === 'ios_macho' && hit.pattern === 'com.coinbase'));
  assert.ok(result.report.hits.some((hit) => hit.kind === 'ios_framework_name'));
});

test('Flutter assets are scanned', () => {
  const result = scan(apk([['assets/flutter_assets/assets/qr.json', 'package:qr_flutter/src/qr.dart']]));
  assert.ok(result.report.hits.some((hit) => hit.kind === 'flutter_asset' && hit.pattern === 'package:qr_flutter/'));
});

test('a corrupt archive or entry fails closed', () => {
  assert.equal(scan(Buffer.from('not a zip archive')).status, 2);
  const corrupted = apk();
  const copy = Buffer.from(corrupted);
  const dexOffset = copy.indexOf(Buffer.from('DEX\n035\0'));
  assert.ok(dexOffset > 0);
  copy[dexOffset] ^= 0x01;
  const result = scan(copy);
  assert.equal(result.status, 2);
  assert.match(result.report.error, /CRC mismatch/);

  const truncated = Buffer.from(apk());
  let cursor = truncated.indexOf(Buffer.from([0x50, 0x4b, 0x01, 0x02]));
  const dexName = Buffer.from('classes.dex');
  let foundDex = false;
  while (cursor >= 0 && cursor < truncated.length) {
    const nameLength = truncated.readUInt16LE(cursor + 28);
    const extraLength = truncated.readUInt16LE(cursor + 30);
    const commentLength = truncated.readUInt16LE(cursor + 32);
    const name = truncated.subarray(cursor + 46, cursor + 46 + nameLength);
    if (name.equals(dexName)) {
      truncated.writeUInt32LE(truncated.readUInt32LE(cursor + 20) + truncated.length, cursor + 20);
      foundDex = true;
      break;
    }
    cursor += 46 + nameLength + extraLength + commentLength;
  }
  assert.ok(foundDex);
  const incompleteEntry = scan(truncated);
  assert.equal(incompleteEntry.status, 2);
  assert.match(incompleteEntry.report.error, /truncated|invalid offset/i);
});
