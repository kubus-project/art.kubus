// Every packaged Android native library must have a readable ELF header. The 16 KB page rule applies only to
// arm64-v8a and x86_64: every LOAD segment in those libraries must be aligned to at least 0x4000.
import { spawnSync } from 'node:child_process';

const PAGE_ALIGNMENT = 0x4000n;
// APK libraries live under lib/<abi>/ and AAB libraries under <module>/lib/<abi>/.
const LIBRARY = /^(?:[^/]+\/)?lib\/[^/]+\/[^/]+\.so$/;
const PAGE_ABIS = new Set(['arm64-v8a', 'x86_64']);

function unzip(args) {
  const result = spawnSync('unzip', args, { maxBuffer: 512 * 1024 * 1024 });
  if (result.error) throw new Error(`unzip could not run: ${result.error.message}`);
  if (result.status !== 0) throw new Error(`unzip failed: ${String(result.stderr).trim()}`);
  return result.stdout;
}

function readElfHeader(library) {
  if (library.length < 16 || library.toString('latin1', 0, 4) !== '\x7fELF') throw new Error('not an ELF library');
  const elfClass = library[4];
  const dataEncoding = library[5];
  if (elfClass !== 1 && elfClass !== 2) throw new Error('unsupported ELF class');
  if (dataEncoding !== 1 && dataEncoding !== 2) throw new Error('unsupported ELF byte order');
  if (library[6] !== 1) throw new Error('unsupported ELF header version');

  const littleEndian = dataEncoding === 1;
  const readUInt16 = littleEndian ? Buffer.prototype.readUInt16LE : Buffer.prototype.readUInt16BE;
  const readUInt32 = littleEndian ? Buffer.prototype.readUInt32LE : Buffer.prototype.readUInt32BE;
  const readUInt64 = littleEndian ? Buffer.prototype.readBigUInt64LE : Buffer.prototype.readBigUInt64BE;
  const headerSizeOffset = elfClass === 2 ? 0x34 : 0x28;
  const programOffsetOffset = elfClass === 2 ? 0x20 : 0x1c;
  const programEntrySizeOffset = elfClass === 2 ? 0x36 : 0x2a;
  const programCountOffset = elfClass === 2 ? 0x38 : 0x2c;
  const minimumHeaderSize = elfClass === 2 ? 64 : 52;
  if (library.length < minimumHeaderSize) throw new Error('truncated ELF header');
  const headerSize = readUInt16.call(library, headerSizeOffset);
  if (headerSize < minimumHeaderSize || headerSize > library.length) throw new Error('invalid ELF header size');
  const programOffsetValue = elfClass === 2
    ? readUInt64.call(library, programOffsetOffset)
    : BigInt(readUInt32.call(library, programOffsetOffset));
  if (programOffsetValue > BigInt(Number.MAX_SAFE_INTEGER)) throw new Error('invalid ELF program header offset');
  const programOffset = Number(programOffsetValue);
  const programEntrySize = readUInt16.call(library, programEntrySizeOffset);
  const programCount = readUInt16.call(library, programCountOffset);
  if (programCount > 0) {
    const minimumProgramEntrySize = elfClass === 2 ? 56 : 32;
    if (programEntrySize < minimumProgramEntrySize) throw new Error('invalid ELF program header size');
    const programTableEnd = programOffset + programEntrySize * programCount;
    if (!Number.isSafeInteger(programTableEnd) || programTableEnd > library.length) {
      throw new Error('truncated ELF program headers');
    }
  }

  return {
    elfClass,
    littleEndian,
    readUInt32,
    readUInt64,
    programOffset,
    programEntrySize,
    programCount,
  };
}

function loadAlignments(library, header) {
  if (header.elfClass !== 2) throw new Error('expected a 64-bit ELF library');
  if (header.programCount === 0) throw new Error('no LOAD segment');

  const alignments = [];
  for (let index = 0; index < header.programCount; index += 1) {
    const offset = header.programOffset + index * header.programEntrySize;
    if (header.readUInt32.call(library, offset) === 1) {
      alignments.push(header.readUInt64.call(library, offset + 0x30));
    }
  }
  if (alignments.length === 0) throw new Error('no LOAD segment');
  return alignments;
}

function checkArchive(archive) {
  const libraries = unzip(['-Z1', archive]).toString().split(/\r?\n/).filter((name) => LIBRARY.test(name)).sort();
  if (libraries.length === 0) throw new Error('No native ELF libraries found, so nothing was checked.');
  let failures = 0;
  let unreadable = 0;
  let pageFailures = 0;
  let pageLibraries = 0;
  for (const name of libraries) {
    const abi = name.split('/').at(-2);
    const needsPageCheck = PAGE_ABIS.has(abi);
    if (needsPageCheck) pageLibraries += 1;
    let detail;
    let ok = false;
    try {
      const library = unzip(['-p', archive, name]);
      const header = readElfHeader(library);
      if (!PAGE_ABIS.has(abi)) {
        ok = true;
        detail = `ELF${header.elfClass * 32} header readable`;
      } else {
        const alignments = loadAlignments(library, header);
        ok = alignments.every((alignment) => alignment >= PAGE_ALIGNMENT);
        detail = `LOAD ${alignments.map((alignment) => `0x${alignment.toString(16)}`).join(' ')}`;
        if (!ok) pageFailures += 1;
      }
    } catch (error) {
      detail = error.message;
      unreadable += 1;
      if (needsPageCheck) pageFailures += 1;
    }
    if (!ok) failures += 1;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}: ${detail}`);
  }
  console.log(`${unreadable} of ${libraries.length} native libraries have unreadable ELF headers.`);
  console.log(`${pageFailures} of ${pageLibraries} arm64-v8a and x86_64 libraries fail the 16 KB page rule (at least 0x4000).`);
  if (pageLibraries === 0) throw new Error('No arm64-v8a or x86_64 library found, so nothing was checked.');
  return failures === 0;
}

try {
  if (process.argv.length !== 3) throw new Error('Usage: node scripts/ci/assert_android_16kb_alignment.mjs <APK-or-AAB>');
  if (!checkArchive(process.argv[2])) process.exitCode = 1;
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
