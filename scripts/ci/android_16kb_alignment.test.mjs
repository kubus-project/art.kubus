import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { chmodSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { crc32 } from 'node:zlib';

const script = fileURLToPath(new URL('./assert_android_16kb_alignment.mjs', import.meta.url));
const directory = mkdtempSync(join(tmpdir(), 'kubus-16kb-'));
after(() => rmSync(directory, { recursive: true, force: true }));

// A 64-bit ELF file with one NOTE segment and one LOAD segment per alignment.
function elf(...alignments) {
  const segments = [[4, 4], ...alignments.map((alignment) => [1, alignment])];
  const bytes = Buffer.alloc(64 + segments.length * 56);
  bytes.write('\x7fELF\x02\x01\x01', 'latin1');
  bytes.writeBigUInt64LE(64n, 0x20);
  bytes.writeUInt16LE(64, 0x34);
  bytes.writeUInt16LE(56, 0x36);
  bytes.writeUInt16LE(segments.length, 0x38);
  segments.forEach(([type, alignment], index) => {
    bytes.writeUInt32LE(type, 64 + index * 56);
    bytes.writeBigUInt64LE(BigInt(alignment), 64 + index * 56 + 0x30);
  });
  return bytes;
}

// A 32-bit ARM ELF with LOAD segments aligned to 4 KB. It is readable but does not need 16 KB pages.
function elf32(...alignments) {
  const bytes = Buffer.alloc(52 + alignments.length * 32);
  bytes.write('\x7fELF\x01\x01\x01', 'latin1');
  bytes.writeUInt32LE(52, 0x1c);
  bytes.writeUInt16LE(52, 0x28);
  bytes.writeUInt16LE(32, 0x2a);
  bytes.writeUInt16LE(alignments.length, 0x2c);
  alignments.forEach((alignment, index) => {
    const header = 52 + index * 32;
    bytes.writeUInt32LE(1, header);
    bytes.writeUInt32LE(alignment, header + 0x1c);
  });
  return bytes;
}

// An uncompressed ZIP archive, enough for unzip.
function writeArchive(archive, files) {
  const locals = [];
  const central = [];
  let offset = 0;
  for (const [path, data] of Object.entries(files)) {
    const fields = Buffer.alloc(26);
    fields.writeUInt16LE(20, 0);
    fields.writeUInt32LE(crc32(data), 10);
    fields.writeUInt32LE(data.length, 14);
    fields.writeUInt32LE(data.length, 18);
    fields.writeUInt16LE(path.length, 22);
    const tail = Buffer.alloc(14);
    tail.writeUInt32LE(offset, 10);
    locals.push(Buffer.from('PK\x03\x04', 'latin1'), fields, Buffer.from(path), data);
    central.push(Buffer.from('PK\x01\x02\x14\x00', 'latin1'), fields, tail, Buffer.from(path));
    offset += 30 + path.length + data.length;
  }
  const directorySize = Buffer.concat(central).length;
  const end = Buffer.alloc(18);
  end.writeUInt16LE(central.length / 4, 4);
  end.writeUInt16LE(central.length / 4, 6);
  end.writeUInt32LE(directorySize, 8);
  end.writeUInt32LE(offset, 12);
  writeFileSync(archive, Buffer.concat([...locals, ...central, Buffer.from('PK\x05\x06', 'latin1'), end]));
  return archive;
}

function check(name, files) {
  const archive = writeArchive(join(directory, name), files);
  return spawnSync(process.execPath, [script, archive], { encoding: 'utf8' });
}

for (const [kind, root] of [['apk', 'lib'], ['aab', 'base/lib']]) {
  test(`an ${kind.toUpperCase()} passes when every 64-bit library is aligned; 32-bit libraries do not count`, () => {
    const result = check(`good.${kind}`, {
      [`${root}/arm64-v8a/libgood.so`]: elf(0x4000, 0x10000),
      [`${root}/x86_64/libgood.so`]: elf(0x4000),
      [`${root}/armeabi-v7a/libold.so`]: elf32(0x1000),
    });
    assert.equal(result.status, 0, result.stdout + result.stderr);
    assert.match(result.stdout, /0 of 2 arm64-v8a and x86_64 libraries fail/);
  });

  test(`an ${kind.toUpperCase()} rejects truncated ARMv7 program headers while accepting the restored 4 KB table`, () => {
    const truncated = check(`truncated-armv7.${kind}`, {
      [`${root}/arm64-v8a/libgood.so`]: elf(0x4000),
      [`${root}/x86_64/libgood.so`]: elf(0x4000),
      [`${root}/armeabi-v7a/libarmv7.so`]: elf32(0x1000).subarray(0, 52),
    });
    assert.equal(truncated.status, 1, truncated.stdout + truncated.stderr);
    assert.match(truncated.stdout, /FAIL .*lib\/armeabi-v7a\/libarmv7\.so: truncated ELF program headers/);
    assert.match(truncated.stdout, /ok   .*lib\/arm64-v8a\/libgood\.so/);
    assert.match(truncated.stdout, /ok   .*lib\/x86_64\/libgood\.so/);
    assert.doesNotMatch(truncated.stdout, /FAIL .*lib\/(?:arm64-v8a|x86_64)\//);

    const restored = check(`restored-armv7.${kind}`, {
      [`${root}/arm64-v8a/libgood.so`]: elf(0x4000),
      [`${root}/x86_64/libgood.so`]: elf(0x4000),
      [`${root}/armeabi-v7a/libarmv7.so`]: elf32(0x1000),
    });
    assert.equal(restored.status, 0, restored.stdout + restored.stderr);
    assert.match(restored.stdout, /ELF32 header readable/);
    assert.match(restored.stdout, /0 of 2 arm64-v8a and x86_64 libraries fail/);
  });

  test(`an ${kind.toUpperCase()} is refused with every failing library named`, () => {
    const result = check(`bad.${kind}`, {
      [`${root}/arm64-v8a/libbad.so`]: elf(0x4000, 0x1000),
      [`${root}/arm64-v8a/libgood.so`]: elf(0x4000),
      [`${root}/x86_64/libbad.so`]: elf(0x1000),
      [`${root}/x86_64/libbroken.so`]: Buffer.from('not a library'),
      [`${root}/x86_64/libempty.so`]: elf(),
    });
    assert.equal(result.status, 1, result.stdout + result.stderr);
    for (const line of [
      `FAIL ${root}/arm64-v8a/libbad.so: LOAD 0x4000 0x1000`,
      `ok   ${root}/arm64-v8a/libgood.so: LOAD 0x4000`,
      `FAIL ${root}/x86_64/libbad.so: LOAD 0x1000`,
      `FAIL ${root}/x86_64/libbroken.so: not an ELF library`,
      `FAIL ${root}/x86_64/libempty.so: no LOAD segment`,
      '4 of 5 arm64-v8a and x86_64 libraries fail',
    ]) assert.ok(result.stdout.includes(line), `${line}\n${result.stdout}`);
  });
}

test('a package without a 64-bit library, and a file that is no archive, are refused', () => {
  const result = check('none.apk', { 'lib/armeabi-v7a/libold.so': elf(0x4000) });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /nothing was checked/);
  const text = join(directory, 'text.apk');
  writeFileSync(text, 'no archive');
  assert.equal(spawnSync(process.execPath, [script, text]).status, 1);
});

test('the store workflow step rejects an unreadable 32-bit ELF and a failed zipalign check independently', () => {
  const workflow = readFileSync(new URL('../../.github/workflows/store-test-build.yml', import.meta.url), 'utf8');
  const step = workflow.match(/- name: Record packaged native library 16 KB alignment\n[\s\S]*?^        run: \|\n((?:^          [^\n]*\n)+)/m)?.[1];
  assert.ok(step, 'the real alignment workflow step is present');
  const bash = process.env.BASH_BIN || 'bash';
  const shellPath = (value) => {
    if (process.platform !== 'win32') return value;
    const converted = spawnSync(bash, ['--noprofile', '--norc', '-c', 'cygpath -u "$1"', '--', value], { encoding: 'utf8' });
    assert.equal(converted.status, 0, converted.stderr);
    return converted.stdout.trim();
  };
  const runStep = (name, armLibrary, zipalignStatus = '0') => {
    const root = join(directory, name);
    const apk = join(root, 'build/app/outputs/flutter-apk/app-release.apk');
    mkdirSync(join(root, 'scripts/ci'), { recursive: true });
    mkdirSync(join(root, 'android/build-tools/36.0.0'), { recursive: true });
    mkdirSync(join(root, 'build/app/outputs/flutter-apk'), { recursive: true });
    copyFileSync(script, join(root, 'scripts/ci/assert_android_16kb_alignment.mjs'));
    writeArchive(apk, {
      'lib/arm64-v8a/libgood.so': elf(0x4000),
      'lib/x86_64/libgood.so': elf(0x4000),
      'lib/armeabi-v7a/libarmv7.so': armLibrary,
    });
    const zipalign = join(root, 'android/build-tools/36.0.0/zipalign');
    writeFileSync(zipalign, '#!/bin/sh\nexit "${ZIPALIGN_STATUS:-0}"\n');
    chmodSync(zipalign, 0o755);
    const summary = join(root, 'summary.md');
    const shell = step.replace(/^          /gm, '').replaceAll('${{ needs.source.outputs.sha }}', '0123456789abcdef');
    const result = spawnSync(bash, ['--noprofile', '--norc', '-c', shell], {
      cwd: root,
      env: {
        ...process.env,
        ANDROID_HOME: shellPath(join(root, 'android')),
        GITHUB_STEP_SUMMARY: shellPath(summary),
        ZIPALIGN_STATUS: zipalignStatus,
      },
      encoding: 'utf8',
    });
    let report = '';
    try { report = readFileSync(join(root, 'release/android/app-release.16kb-alignment.txt'), 'utf8'); } catch (_) {}
    return { result, report };
  };

  const readableArmv7 = runStep('workflow-valid-armv7', elf32(0x1000));
  assert.equal(readableArmv7.result.status, 0, readableArmv7.report + readableArmv7.result.stdout + readableArmv7.result.stderr);
  assert.match(readableArmv7.report, /lib\/armeabi-v7a\/libarmv7\.so: ELF32 header readable/);

  const truncatedArmv7 = runStep('workflow-truncated-armv7', elf32(0x1000).subarray(0, 52));
  assert.equal(truncatedArmv7.result.status, 1,
    truncatedArmv7.report + truncatedArmv7.result.stdout + truncatedArmv7.result.stderr);
  assert.match(truncatedArmv7.report, /FAIL lib\/armeabi-v7a\/libarmv7\.so: truncated ELF program headers/);
  assert.doesNotMatch(truncatedArmv7.report, /FAIL lib\/(?:arm64-v8a|x86_64)\//);

  const unreadableArmv7 = runStep('workflow-unreadable-armv7', Buffer.from('32-bit'));
  assert.equal(unreadableArmv7.result.status, 1, unreadableArmv7.report + unreadableArmv7.result.stdout + unreadableArmv7.result.stderr);
  assert.match(unreadableArmv7.report, /FAIL lib\/armeabi-v7a\/libarmv7\.so/);

  const failedZipalign = runStep('workflow-zipalign-failure', elf32(0x1000), '1');
  assert.equal(failedZipalign.result.status, 1, failedZipalign.report + failedZipalign.result.stdout + failedZipalign.result.stderr);
  assert.match(failedZipalign.report, /zipalign -c -P 16 4 failed/);
});
