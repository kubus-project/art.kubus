#!/usr/bin/env node

import { readFileSync, statSync } from 'node:fs';
import { inflateRawSync } from 'node:zlib';
import {
  FORBIDDEN_STORE_ARTIFACT_PATTERNS,
  LIBRARY_NAMES_HOLDING_A_FORBIDDEN_WORD,
} from './store_profile_contract.mjs';

const MAX_ARCHIVE_BYTES = 300 * 1024 * 1024;
const MAX_ENTRY_BYTES = 64 * 1024 * 1024;
const MAX_TOTAL_UNCOMPRESSED_BYTES = 512 * 1024 * 1024;
const MAX_ARCHIVE_ENTRIES = 50_000;
const MAX_TOTAL_ENTRIES = 100_000;
const MAX_NESTED_ARCHIVES = 512;
const MAX_TOTAL_SCANNED_BYTES = 1024 * 1024 * 1024;

function crc32(bytes) {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) {
      crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function requireRange(bytes, offset, length, label) {
  if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(length) ||
      offset < 0 || length < 0 || offset + length > bytes.length) {
    throw new Error(`${label}: archive entry is truncated or has an invalid offset.`);
  }
}

function findEndRecord(bytes) {
  const floor = Math.max(0, bytes.length - 65_557);
  for (let offset = bytes.length - 22; offset >= floor; offset -= 1) {
    if (bytes.readUInt32LE(offset) === 0x06054b50) {
      const commentLength = bytes.readUInt16LE(offset + 20);
      if (offset + 22 + commentLength === bytes.length) return offset;
    }
  }
  throw new Error('Input is not a complete ZIP archive (end record not found).');
}

function zipEntries(bytes) {
  if (bytes.length > MAX_ARCHIVE_BYTES) throw new Error('ZIP archive exceeds the scanner size limit.');
  const end = findEndRecord(bytes);
  const diskNumber = bytes.readUInt16LE(end + 4);
  const directoryDisk = bytes.readUInt16LE(end + 6);
  const entriesOnDisk = bytes.readUInt16LE(end + 8);
  const entryCount = bytes.readUInt16LE(end + 10);
  const directorySize = bytes.readUInt32LE(end + 12);
  const directoryOffset = bytes.readUInt32LE(end + 16);
  if (diskNumber !== 0 || directoryDisk !== 0 || entriesOnDisk !== entryCount) {
    throw new Error('Multi-disk ZIP archives are unsupported.');
  }
  if (entryCount === 0xffff || directorySize === 0xffffffff || directoryOffset === 0xffffffff) {
    throw new Error('ZIP64 archives are unsupported; refusing to scan incompletely.');
  }
  if (entryCount > MAX_ARCHIVE_ENTRIES) throw new Error('ZIP entry count exceeds the scanner limit.');
  requireRange(bytes, directoryOffset, directorySize, 'Central directory');
  if (directoryOffset + directorySize > end) {
    throw new Error('Central directory overlaps the ZIP end record.');
  }

  const names = new Set();
  const entries = [];
  let cursor = directoryOffset;
  let totalUncompressed = 0;
  const decoder = new TextDecoder('utf-8', { fatal: true });
  for (let index = 0; index < entryCount; index += 1) {
    requireRange(bytes, cursor, 46, 'Central directory');
    if (bytes.readUInt32LE(cursor) !== 0x02014b50) {
      throw new Error(`Central directory entry ${index + 1} has an invalid signature.`);
    }
    const flags = bytes.readUInt16LE(cursor + 8);
    const method = bytes.readUInt16LE(cursor + 10);
    const expectedCrc = bytes.readUInt32LE(cursor + 16);
    const compressedSize = bytes.readUInt32LE(cursor + 20);
    const uncompressedSize = bytes.readUInt32LE(cursor + 24);
    const nameLength = bytes.readUInt16LE(cursor + 28);
    const extraLength = bytes.readUInt16LE(cursor + 30);
    const commentLength = bytes.readUInt16LE(cursor + 32);
    const diskStart = bytes.readUInt16LE(cursor + 34);
    const localOffset = bytes.readUInt32LE(cursor + 42);
    const recordLength = 46 + nameLength + extraLength + commentLength;
    requireRange(bytes, cursor, recordLength, 'Central directory');
    if (diskStart !== 0) throw new Error('A ZIP entry starts on another disk.');
    if (flags & 0x0001) throw new Error('Encrypted ZIP entries cannot be scanned; refusing to continue.');
    if (![0, 8].includes(method)) throw new Error(`Unsupported ZIP compression method ${method}.`);
    if (compressedSize === 0xffffffff || uncompressedSize === 0xffffffff || localOffset === 0xffffffff) {
      throw new Error('ZIP64 entry encountered; refusing to scan incompletely.');
    }
    const nameBytes = bytes.subarray(cursor + 46, cursor + 46 + nameLength);
    const name = flags & 0x0800 ? decoder.decode(nameBytes) : nameBytes.toString('latin1');
    if (!name || names.has(name)) throw new Error(`ZIP contains an empty or duplicate entry name: ${name || '<empty>'}.`);
    names.add(name);
    if (uncompressedSize > MAX_ENTRY_BYTES) throw new Error(`ZIP entry exceeds the scanner size limit: ${name}.`);
    totalUncompressed += uncompressedSize;
    if (totalUncompressed > MAX_TOTAL_UNCOMPRESSED_BYTES) {
      throw new Error('ZIP expanded size exceeds the scanner size limit.');
    }

    requireRange(bytes, localOffset, 30, `Local header for ${name}`);
    if (bytes.readUInt32LE(localOffset) !== 0x04034b50) {
      throw new Error(`Local header signature is invalid for ${name}.`);
    }
    const localNameLength = bytes.readUInt16LE(localOffset + 26);
    const localExtraLength = bytes.readUInt16LE(localOffset + 28);
    requireRange(bytes, localOffset + 30, localNameLength + localExtraLength, `Local header for ${name}`);
    const localNameBytes = bytes.subarray(localOffset + 30, localOffset + 30 + localNameLength);
    const localName = flags & 0x0800 ? decoder.decode(localNameBytes) : localNameBytes.toString('latin1');
    if (localName !== name) throw new Error(`Central and local ZIP names differ for ${name}.`);
    const dataOffset = localOffset + 30 + localNameLength + localExtraLength;
    requireRange(bytes, dataOffset, compressedSize, `Compressed body for ${name}`);
    if (dataOffset + compressedSize > directoryOffset) {
      throw new Error(`Compressed body overlaps the central directory for ${name}.`);
    }
    entries.push({
      name,
      flags,
      method,
      expectedCrc,
      compressedSize,
      uncompressedSize,
      dataOffset,
    });
    cursor += recordLength;
  }
  if (cursor !== directoryOffset + directorySize) {
    throw new Error('Central directory size does not match its entries.');
  }
  return entries;
}

function readEntry(archive, entry) {
  const compressed = archive.subarray(entry.dataOffset, entry.dataOffset + entry.compressedSize);
  let data;
  try {
    data = entry.method === 0
      ? Buffer.from(compressed)
      : inflateRawSync(compressed, { maxOutputLength: MAX_ENTRY_BYTES });
  } catch (error) {
    throw new Error(`Cannot decompress ${entry.name}: ${error.message}`);
  }
  if (data.length !== entry.uncompressedSize) {
    throw new Error(`Uncompressed size mismatch for ${entry.name}.`);
  }
  if (crc32(data) !== entry.expectedCrc) throw new Error(`CRC mismatch for ${entry.name}.`);
  return data;
}

function findPatternHits(text, entry, kind, baseOffset, offsetForIndex, hits, { namesOnly = false } = {}) {
  const lowered = text.toLowerCase();
  for (const candidate of FORBIDDEN_STORE_ARTIFACT_PATTERNS) {
    if (candidate.kind === 'plist_query_scheme' || candidate.kind === 'android_manifest_scheme_host') continue;
    if (candidate.nameOnly && !namesOnly) continue;
    if (candidate.kind === 'android_manifest_literal' && !kind.startsWith('android_manifest')) continue;
    if (candidate.kind === 'regex') {
      const expression = new RegExp(candidate.pattern, 'ig');
      for (const match of text.matchAll(expression)) {
        const index = match.index ?? 0;
        hits.push(makeHit(candidate.pattern, entry, kind, baseOffset + offsetForIndex(index), text, index, match[0].length));
      }
      continue;
    }
    const needle = candidate.pattern.toLowerCase();
    let from = 0;
    while (true) {
      const index = lowered.indexOf(needle, from);
      if (index < 0) break;
      hits.push(makeHit(candidate.pattern, entry, kind, baseOffset + offsetForIndex(index), text, index, needle.length));
      from = index + 1;
    }
  }
}

function makeHit(pattern, entry, kind, offset, text, index, length) {
  const start = Math.max(0, index - 32);
  const end = Math.min(text.length, index + length + 48);
  const context = text.slice(start, end).replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]/g, '.');
  return { pattern, entry, kind, offset, context };
}

function utf8Offset(text, index) {
  return Buffer.byteLength(text.slice(0, index), 'utf8');
}

function scanRawBytes(bytes, entry, kind, hits, baseOffset = 0) {
  const search = (pattern, width) => {
    const needle = [...pattern].map((character) => character.charCodeAt(0));
    const shifts = new Uint16Array(256);
    shifts.fill(needle.length);
    for (let index = 0; index < needle.length - 1; index += 1) {
      shifts[asciiLowerByte(needle[index])] = needle.length - index - 1;
    }
    const finalByte = (offset) => asciiLowerByte(bytes[offset + (needle.length - 1) * width]);
    const matchesAt = (offset) => {
      for (let index = needle.length - 1; index >= 0; index -= 1) {
        const byteOffset = offset + index * width;
        if (asciiLowerByte(bytes[byteOffset]) !== asciiLowerByte(needle[index])) {
          return false;
        }
        if (width === 2 && bytes[byteOffset + 1] !== 0) return false;
      }
      return true;
    };
    const makeContext = (offset) => {
      const start = Math.max(0, offset - 64);
      const alignedStart = width === 2 ? start - (start % 2) : start;
      const end = Math.min(bytes.length, offset + needle.length * width + 96);
      const alignedEnd = width === 2 ? end - (end % 2) : end;
      const context = bytes.subarray(alignedStart, alignedEnd)
        .toString(width === 2 ? 'utf16le' : 'latin1')
        .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]/g, '.');
      return {
        pattern,
        entry,
        kind,
        offset: baseOffset + offset,
        context,
      };
    };

    const parities = width === 2 ? [0, 1] : [0];
    for (const parity of parities) {
      let offset = parity;
      while (offset + needle.length * width <= bytes.length) {
        if (matchesAt(offset)) {
          if (width === 2 || !isLibraryName(bytes, offset, pattern)) hits.push(makeContext(offset));
          offset += width === 2 ? 2 : 1;
          continue;
        }
        const last = finalByte(offset);
        const shift = shifts[last] || needle.length;
        offset += width === 2 ? shift * 2 : shift;
      }
    }
  };

  for (const candidate of FORBIDDEN_STORE_ARTIFACT_PATTERNS) {
    if (candidate.kind === 'plist_query_scheme' ||
        candidate.kind === 'android_manifest_scheme_host' ||
        candidate.kind === 'android_manifest_literal' ||
        candidate.nameOnly) {
      continue;
    }
    if (candidate.kind === 'regex') {
      throw new Error('Raw-byte scanner cannot evaluate a non-name regex pattern.');
    }
    search(candidate.pattern, 1);
    search(candidate.pattern, 2);
  }
}

function isLibraryName(bytes, offset, pattern) {
  const wordCharacter = (byte) => byte !== undefined && /[A-Za-z0-9_$]/.test(String.fromCharCode(byte));
  return LIBRARY_NAMES_HOLDING_A_FORBIDDEN_WORD.some((known) => {
    if (known.pattern !== pattern) return false;
    const start = offset - known.name.toLowerCase().indexOf(pattern);
    const end = start + known.name.length;
    if (start < 0 || bytes.toString('latin1', start, end) !== known.name) return false;
    return !wordCharacter(bytes[start - 1]) &&
      (known.name.endsWith('/') || !wordCharacter(bytes[end]));
  });
}

function asciiLowerByte(byte) {
  return byte >= 0x41 && byte <= 0x5a ? byte + 0x20 : byte;
}

function containsBytesLiteral(bytes, literal) {
  const needle = [...literal].map((character) => character.charCodeAt(0));
  const matchesAt = (offset, width) => needle.every((character, index) => {
    const byteOffset = offset + index * width;
    return asciiLowerByte(bytes[byteOffset]) === asciiLowerByte(character) &&
      (width !== 2 || bytes[byteOffset + 1] === 0);
  });
  for (let offset = 0; offset + needle.length <= bytes.length; offset += 1) {
    if (matchesAt(offset, 1)) return true;
  }
  for (let parity = 0; parity < 2; parity += 1) {
    for (let offset = parity; offset + needle.length * 2 <= bytes.length; offset += 2) {
      if (matchesAt(offset, 2)) return true;
    }
  }
  return false;
}

function decodeLength8(bytes, offset) {
  const first = bytes[offset];
  if (first === undefined) throw new Error('Android string pool has a truncated UTF-8 length.');
  if ((first & 0x80) === 0) return { value: first, next: offset + 1 };
  if (bytes[offset + 1] === undefined) throw new Error('Android string pool has a truncated UTF-8 length.');
  return { value: ((first & 0x7f) << 8) | bytes[offset + 1], next: offset + 2 };
}

function decodeLength16(bytes, offset) {
  requireRange(bytes, offset, 2, 'Android UTF-16 string pool');
  const first = bytes.readUInt16LE(offset);
  if ((first & 0x8000) === 0) return { value: first, next: offset + 2 };
  requireRange(bytes, offset + 2, 2, 'Android UTF-16 string pool');
  return { value: ((first & 0x7fff) << 16) | bytes.readUInt16LE(offset + 2), next: offset + 4 };
}

function decodeAndroidStringPool(bytes, chunkOffset, chunkSize) {
  requireRange(bytes, chunkOffset, chunkSize, 'Android string pool');
  if (bytes.readUInt16LE(chunkOffset) !== 0x0001) throw new Error('Invalid Android string pool chunk.');
  const headerSize = bytes.readUInt16LE(chunkOffset + 2);
  if (headerSize < 28) throw new Error('Android string pool header is too short.');
  const stringCount = bytes.readUInt32LE(chunkOffset + 8);
  const flags = bytes.readUInt32LE(chunkOffset + 16);
  const stringsStart = bytes.readUInt32LE(chunkOffset + 20);
  const utf8 = (flags & 0x00000100) !== 0;
  const offsetsStart = chunkOffset + headerSize;
  requireRange(bytes, offsetsStart, stringCount * 4, 'Android string offsets');
  if (stringsStart >= chunkSize) throw new Error('Android string data starts outside its chunk.');
  const spans = [];
  for (let index = 0; index < stringCount; index += 1) {
    const relativeOffset = bytes.readUInt32LE(offsetsStart + index * 4);
    let cursor = chunkOffset + stringsStart + relativeOffset;
    requireRange(bytes, cursor, 1, 'Android string data');
    let text;
    let textOffset;
    let byteOffsetForChar;
    if (utf8) {
      const utf16Length = decodeLength8(bytes, cursor);
      const byteLength = decodeLength8(bytes, utf16Length.next);
      textOffset = byteLength.next;
      requireRange(bytes, textOffset, byteLength.value + 1, 'Android UTF-8 string');
      const encoded = bytes.subarray(textOffset, textOffset + byteLength.value);
      text = new TextDecoder('utf-8', { fatal: true }).decode(encoded);
      byteOffsetForChar = (charIndex) => Buffer.byteLength(text.slice(0, charIndex), 'utf8');
    } else {
      const length = decodeLength16(bytes, cursor);
      textOffset = length.next;
      requireRange(bytes, textOffset, length.value * 2 + 2, 'Android UTF-16 string');
      const encoded = Buffer.from(bytes.subarray(textOffset, textOffset + length.value * 2));
      encoded.swap16();
      text = encoded.toString('utf16le');
      byteOffsetForChar = (charIndex) => charIndex * 2;
    }
    spans.push({ text, offset: textOffset, byteOffsetForChar });
  }
  return spans;
}

function parseAndroidBinaryXml(bytes) {
  if (bytes.length < 8 || bytes.readUInt16LE(0) !== 0x0003) {
    throw new Error('AndroidManifest.xml is not valid binary XML.');
  }
  const rootSize = bytes.readUInt32LE(4);
  if (rootSize !== bytes.length) throw new Error('Android binary XML root size does not match its entry.');
  const spans = [];
  const startTags = [];
  let cursor = bytes.readUInt16LE(2);
  while (cursor < bytes.length) {
    requireRange(bytes, cursor, 8, 'Android XML chunk');
    const type = bytes.readUInt16LE(cursor);
    const headerSize = bytes.readUInt16LE(cursor + 2);
    const size = bytes.readUInt32LE(cursor + 4);
    if (headerSize < 8 || size < headerSize) throw new Error('Android XML chunk has an invalid size.');
    requireRange(bytes, cursor, size, 'Android XML chunk');
    if (type === 0x0001) {
      const decoded = decodeAndroidStringPool(bytes, cursor, size);
      spans.push(...decoded);
    } else if (type === 0x0102) {
      if (size < 36 || spans.length === 0) throw new Error('Android start tag appears before its string pool.');
      const nameIndex = bytes.readUInt32LE(cursor + 20);
      const elementName = spans[nameIndex]?.text;
      const attributeStart = bytes.readUInt16LE(cursor + 24);
      const attributeSize = bytes.readUInt16LE(cursor + 26);
      const attributeCount = bytes.readUInt16LE(cursor + 28);
      if (attributeSize < 20) throw new Error('Android start tag attribute is too short.');
      const firstAttribute = cursor + 16 + attributeStart;
      requireRange(bytes, firstAttribute, attributeCount * attributeSize, 'Android start tag attributes');
      const attributes = new Map();
      for (let attributeIndex = 0; attributeIndex < attributeCount; attributeIndex += 1) {
        const at = firstAttribute + attributeIndex * attributeSize;
        const attributeNameIndex = bytes.readUInt32LE(at + 4);
        const rawValueIndex = bytes.readUInt32LE(at + 8);
        const valueType = bytes[at + 15];
        const typedValueIndex = bytes.readUInt32LE(at + 16);
        const attributeName = spans[attributeNameIndex]?.text;
        const valueSpan = rawValueIndex !== 0xffffffff
          ? spans[rawValueIndex]
          : valueType === 0x03 ? spans[typedValueIndex] : undefined;
        if (attributeName && valueSpan) attributes.set(attributeName, valueSpan);
      }
      startTags.push({ elementName, attributes });
    }
    cursor += size;
  }
  if (cursor !== bytes.length || spans.length === 0) throw new Error('Android binary XML is incomplete.');
  return { spans, startTags };
}

function scanAndroidManifest(bytes, entry, hits) {
  if (bytes.readUInt16LE(0) === 0x0003) {
    const parsed = parseAndroidBinaryXml(bytes);
    for (const span of parsed.spans) {
      findPatternHits(span.text, entry, 'android_manifest_string_pool', span.offset, span.byteOffsetForChar, hits);
    }
    for (const tag of parsed.startTags) {
      if (tag.elementName !== 'data') continue;
      const scheme = tag.attributes.get('scheme');
      const host = tag.attributes.get('host');
      if (scheme?.text.toLowerCase() === 'artkubus' && host?.text.toLowerCase() === 'walletconnect') {
        hits.push(makeHit('artkubus://walletconnect', entry, 'android_manifest_scheme_host', host.offset, host.text, 0, host.text.length));
      }
    }
    return;
  }
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  findPatternHits(text, entry, 'android_manifest_xml', 0, (index) => utf8Offset(text, index), hits);
  const dataTag = /<data\b(?=[^>]*\bandroid:scheme\s*=\s*['"]artkubus['"])(?=[^>]*\bandroid:host\s*=\s*['"]walletconnect['"])[^>]*>/gi;
  for (const match of text.matchAll(dataTag)) {
    const index = match.index ?? 0;
    const hostOffset = match[0].toLowerCase().indexOf('walletconnect');
    hits.push(makeHit('artkubus://walletconnect', entry, 'android_manifest_scheme_host',
      utf8Offset(text, index + hostOffset), text, index + hostOffset, 'walletconnect'.length));
  }
}

function readBigEndianInteger(bytes, offset, width, label) {
  if (width < 1 || width > 8) throw new Error(`${label} has an unsupported integer width.`);
  requireRange(bytes, offset, width, label);
  let value = 0n;
  for (let index = 0; index < width; index += 1) value = (value << 8n) | BigInt(bytes[offset + index]);
  if (value > BigInt(Number.MAX_SAFE_INTEGER)) throw new Error(`${label} exceeds the safe integer range.`);
  return Number(value);
}

function decodePlistLength(bytes, marker, cursor, trailerStart) {
  const shortLength = marker & 0x0f;
  if (shortLength !== 0x0f) return { length: shortLength, contentOffset: cursor };
  requireRange(bytes, cursor, 1, 'Binary plist extended length');
  const integerMarker = bytes[cursor];
  if ((integerMarker >> 4) !== 0x01) throw new Error('Binary plist extended length is not an integer.');
  const width = 2 ** (integerMarker & 0x0f);
  if (width > 8) throw new Error('Binary plist extended length is too wide.');
  const length = readBigEndianInteger(bytes, cursor + 1, width, 'Binary plist extended length');
  if (cursor + 1 + width > trailerStart) throw new Error('Binary plist extended length overlaps its trailer.');
  return { length, contentOffset: cursor + 1 + width };
}

function decodeBinaryPlist(bytes) {
  if (bytes.length < 40 || bytes.subarray(0, 8).toString('ascii') !== 'bplist00') {
    throw new Error('Info.plist has an invalid binary plist header.');
  }
  const trailerOffset = bytes.length - 32;
  const offsetSize = bytes[trailerOffset + 6];
  const refSize = bytes[trailerOffset + 7];
  const objectCount = readBigEndianInteger(bytes, trailerOffset + 8, 8, 'Binary plist object count');
  const topObject = readBigEndianInteger(bytes, trailerOffset + 16, 8, 'Binary plist root object');
  const offsetTableOffset = readBigEndianInteger(bytes, trailerOffset + 24, 8, 'Binary plist offset table');
  if (!objectCount || objectCount > 1_000_000 || topObject >= objectCount) {
    throw new Error('Binary plist has an invalid object table.');
  }
  if (offsetSize < 1 || offsetSize > 8 || refSize < 1 || refSize > 8) {
    throw new Error('Binary plist has an unsupported table width.');
  }
  requireRange(bytes, offsetTableOffset, objectCount * offsetSize, 'Binary plist offset table');
  if (offsetTableOffset + objectCount * offsetSize > trailerOffset) throw new Error('Binary plist offset table overlaps its trailer.');
  const offsets = Array.from({ length: objectCount }, (_, index) =>
    readBigEndianInteger(bytes, offsetTableOffset + index * offsetSize, offsetSize, 'Binary plist object offset'));
  const active = new Set();
  const memo = new Map();

  function decode(index) {
    if (memo.has(index)) return memo.get(index);
    if (active.has(index)) throw new Error('Binary plist contains a cyclic object reference.');
    const objectOffset = offsets[index];
    if (objectOffset < 8 || objectOffset >= offsetTableOffset) throw new Error('Binary plist object points outside the object table.');
    requireRange(bytes, objectOffset, 1, 'Binary plist object');
    const marker = bytes[objectOffset];
    const type = marker >> 4;
    const low = marker & 0x0f;
    active.add(index);
    let node;
    if (type === 0x05 || type === 0x06 || type === 0x07 || type === 0x04 || type === 0x0a || type === 0x0c || type === 0x0d) {
      const sized = decodePlistLength(bytes, marker, objectOffset + 1, offsetTableOffset);
      const count = sized.length;
      if (type === 0x05 || type === 0x06 || type === 0x07) {
        const byteLength = type === 0x06 ? count * 2 : count;
        requireRange(bytes, sized.contentOffset, byteLength, 'Binary plist string');
        if (sized.contentOffset + byteLength > offsetTableOffset) throw new Error('Binary plist string overlaps its offset table.');
        let text;
        let byteOffsetForChar;
        if (type === 0x05) {
          text = bytes.subarray(sized.contentOffset, sized.contentOffset + byteLength).toString('ascii');
          byteOffsetForChar = (characterIndex) => characterIndex;
        } else if (type === 0x06) {
          const encoded = Buffer.from(bytes.subarray(sized.contentOffset, sized.contentOffset + byteLength));
          encoded.swap16();
          text = encoded.toString('utf16le');
          byteOffsetForChar = (characterIndex) => characterIndex * 2;
        } else {
          text = new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(sized.contentOffset, sized.contentOffset + byteLength));
          byteOffsetForChar = (characterIndex) => Buffer.byteLength(text.slice(0, characterIndex), 'utf8');
        }
        node = { type: 'string', text, offset: sized.contentOffset, byteOffsetForChar };
      } else if (type === 0x04) {
        const byteLength = count;
        requireRange(bytes, sized.contentOffset, byteLength, 'Binary plist data');
        node = { type: 'data' };
      } else {
        const refCount = type === 0x0d ? count * 2 : count;
        requireRange(bytes, sized.contentOffset, refCount * refSize, 'Binary plist references');
        const refs = Array.from({ length: refCount }, (_, refIndex) =>
          readBigEndianInteger(bytes, sized.contentOffset + refIndex * refSize, refSize, 'Binary plist reference'));
        node = type === 0x0d ? { type: 'dict', entries: [] } : { type: 'array', values: [] };
        memo.set(index, node);
        if (type === 0x0d) {
          for (let pair = 0; pair < count; pair += 1) {
            node.entries.push({ key: decode(refs[pair]), value: decode(refs[count + pair]) });
          }
        } else {
          node.values.push(...refs.map(decode));
        }
      }
    } else if (type === 0x01 || type === 0x02 || type === 0x03 || type === 0x08) {
      node = { type: 'number' };
    } else if (type === 0x00) {
      node = { type: 'simple' };
    } else {
      throw new Error(`Binary plist object type ${type.toString(16)} is unsupported.`);
    }
    active.delete(index);
    memo.set(index, node);
    return node;
  }

  const root = decode(topObject);
  return { root, strings: [...memo.values()].filter((node) => node.type === 'string') };
}

function querySchemeNodes(node) {
  if (node?.type !== 'dict') return [];
  for (const { key, value } of node.entries) {
    if (key?.type === 'string' && key.text === 'LSApplicationQueriesSchemes' && value?.type === 'array') {
      return value.values.filter((item) => item?.type === 'string');
    }
  }
  return [];
}

function addQuerySchemeHit(value, entry, hits) {
  const match = FORBIDDEN_STORE_ARTIFACT_PATTERNS.find((pattern) =>
    pattern.kind === 'plist_query_scheme' && pattern.value === value.text.toLowerCase());
  if (!match) return;
  hits.push(makeHit(match.pattern, entry, 'ios_info_plist_query_scheme', value.offset,
    value.text, 0, value.text.length));
}

function scanPlist(bytes, entry, hits) {
  if (bytes.subarray(0, 8).toString('ascii') === 'bplist00') {
    const parsed = decodeBinaryPlist(bytes);
    for (const span of parsed.strings) {
      findPatternHits(span.text, entry, 'ios_info_plist_binary', span.offset, span.byteOffsetForChar, hits);
    }
    for (const value of querySchemeNodes(parsed.root)) addQuerySchemeHit(value, entry, hits);
    return;
  }
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  if (!/<\?xml|<plist\b/.test(text)) throw new Error(`${entry} is neither XML nor binary Info.plist.`);
  findPatternHits(text, entry, 'ios_info_plist_xml', 0, (index) => utf8Offset(text, index), hits);
  const key = /<key>\s*LSApplicationQueriesSchemes\s*<\/key>\s*<array\b[^>]*>([\s\S]*?)<\/array>/gi;
  for (const block of text.matchAll(key)) {
    const blockStart = (block.index ?? 0) + block[0].indexOf(block[1]);
    for (const item of block[1].matchAll(/<string>([\s\S]*?)<\/string>/gi)) {
      const value = { text: item[1].trim(), offset: utf8Offset(text, blockStart + (item.index ?? 0) + item[0].indexOf(item[1])) };
      addQuerySchemeHit(value, entry, hits);
    }
  }
}

function isMachO(bytes) {
  if (bytes.length < 4) return false;
  const magic = bytes.readUInt32BE(0);
  return [0xfeedface, 0xcefaedfe, 0xfeedfacf, 0xcffaedfe, 0xcafebabe, 0xbebafeca,
    0xcafebabf, 0xbfbafeca].includes(magic);
}

function emptyScanCounts() {
  return Object.fromEntries([
    'archiveEntries', 'dex', 'androidManifest', 'androidNativeLibraries',
    'iosInfoPlists', 'iosMachO', 'iosFrameworkNames', 'flutterAssets',
    'nestedArchives',
  ].map((category) => [category, { entries: 0, bytes: 0 }]));
}

function recordScan(scanned, category, byteCount) {
  scanned[category].entries += 1;
  scanned[category].bytes += byteCount;
}

function mergeScanCounts(target, source) {
  for (const [category, counts] of Object.entries(source)) {
    target[category].entries += counts.entries;
    target[category].bytes += counts.bytes;
  }
}

function scanArchive(archiveBytes, artifactPath, {
  state = { entryCount: 0, scannedBytes: 0, nestedArchives: 0 },
  depth = 0,
  allowPartial = false,
} = {}) {
  if (depth > 1) throw new Error('Nested archive depth exceeds one level.');
  if (archiveBytes.length > MAX_ARCHIVE_BYTES) throw new Error('ZIP archive exceeds the scanner size limit.');
  const suffix = artifactPath.toLowerCase().split('.').at(-1);
  if (!['apk', 'ipa', 'aab', 'apks', 'jar', 'aar'].includes(suffix)) {
    throw new Error('Usage: node scripts/scan_store_artifact.mjs <apk-or-ipa-or-aab-or-apks>');
  }
  const entries = zipEntries(archiveBytes);
  state.entryCount += entries.length;
  if (state.entryCount > MAX_TOTAL_ENTRIES) throw new Error('Total ZIP entry count exceeds the scanner limit.');
  const hits = [];
  const notes = [];
  const scanned = emptyScanCounts();
  let nestedApkCount = 0;
  let nestedEntryCount = 0;

  for (const entry of entries) {
    const name = entry.name;
    const lowerName = name.toLowerCase();
    if (entry.uncompressedSize > MAX_ENTRY_BYTES) {
      throw new Error(`ZIP entry exceeds the scanner size limit: ${name}.`);
    }
    state.scannedBytes += entry.uncompressedSize;
    if (state.scannedBytes > MAX_TOTAL_SCANNED_BYTES) {
      throw new Error('Total expanded bytes exceed the scanner limit.');
    }
    const data = entry.uncompressedSize === 0 && name.endsWith('/')
      ? Buffer.alloc(0)
      : readEntry(archiveBytes, entry);
    recordScan(scanned, 'archiveEntries', data.length);

    const isDex = /(^|\/)classes(?:\d+)?\.dex$/i.test(name);
    const isManifest = /(^|\/)AndroidManifest\.xml$/i.test(name);
    const isPlist = /(^|\/)Info\.plist$/i.test(name);
    const isNativeLibrary = /(^|\/)lib\/[^/]+\/[^/]+\.so$/i.test(name);
    const isFlutterAsset = /(^|\/)flutter_assets\//i.test(name);
    const isFrameworkName = /\.framework(?:\/|$)/i.test(name);
    const isMachOEntry = /(^|\/)payload\//i.test(lowerName) && isMachO(data);
    const isApksChild = suffix === 'apks' && /(?:^|\/)[^/]+\.apk$/i.test(name);
    const isAssetArchive = depth === 0 && /(^|\/)assets\//i.test(name) &&
      /\.(?:jar|aar)$/i.test(name);

    if (isApksChild || isAssetArchive) {
      if (depth !== 0) throw new Error(`Nested archive depth exceeds one level at ${name}.`);
      state.nestedArchives += 1;
      if (state.nestedArchives > MAX_NESTED_ARCHIVES) {
        throw new Error('Nested archive count exceeds the scanner limit.');
      }
      if (isApksChild) nestedApkCount += 1;
      recordScan(scanned, 'nestedArchives', data.length);
      const childPath = `${artifactPath}!${name}`;
      const child = scanArchive(data, childPath, {
        state,
        depth: 1,
        allowPartial: true,
      });
      nestedEntryCount += child.entryCount;
      mergeScanCounts(scanned, child.scanned);
      hits.push(...child.hits);
      notes.push(...child.notes);
      continue;
    }

    if (isDex) {
      recordScan(scanned, 'dex', data.length);
      scanRawBytes(data, name, 'android_dex', hits);
    }
    if (isManifest) {
      recordScan(scanned, 'androidManifest', data.length);
      if (suffix === 'aab') {
        scanRawBytes(data, name, 'android_aab_protobuf_manifest', hits);
        notes.push('AAB protobuf AndroidManifest.xml was scanned as raw bytes; its protobuf schema was not decoded.');
        if (containsBytesLiteral(data, 'artkubus') && containsBytesLiteral(data, 'walletconnect')) {
          const pair = 'AAB protobuf manifest contains both artkubus and walletconnect strings';
          hits.push(makeHit('artkubus://walletconnect', name, 'android_manifest_scheme_host', 0,
            pair, 0, pair.length));
        }
        for (const { pattern } of FORBIDDEN_STORE_ARTIFACT_PATTERNS
          .filter((candidate) => candidate.kind === 'android_manifest_literal')) {
          if (containsBytesLiteral(data, pattern.toLowerCase())) {
            hits.push(makeHit(pattern, name, 'android_aab_protobuf_manifest', 0,
              pattern, 0, pattern.length));
          }
        }
      } else {
        scanAndroidManifest(data, name, hits);
      }
    }
    if (isNativeLibrary) {
      recordScan(scanned, 'androidNativeLibraries', data.length);
      findPatternHits(name, name, 'android_native_library_name', 0,
        (index) => index, hits, { namesOnly: true });
      scanRawBytes(data, name, 'android_native_library', hits);
    }
    if (isPlist) {
      recordScan(scanned, 'iosInfoPlists', data.length);
      scanPlist(data, name, hits);
    }
    if (isFrameworkName) {
      recordScan(scanned, 'iosFrameworkNames', Buffer.byteLength(name));
      findPatternHits(name, name, 'ios_framework_name', 0,
        (index) => index, hits, { namesOnly: true });
    }
    if (isFlutterAsset) {
      recordScan(scanned, 'flutterAssets', data.length);
      findPatternHits(name, name, 'flutter_asset_name', 0,
        (index) => index, hits, { namesOnly: true });
      scanRawBytes(data, name, 'flutter_asset', hits);
    }
    if (isMachOEntry) {
      recordScan(scanned, 'iosMachO', data.length);
      findPatternHits(name, name, 'ios_macho_name', 0,
        (index) => index, hits, { namesOnly: true });
      scanRawBytes(data, name, 'ios_macho', hits);
    }

    if (!isDex && !isManifest && !isNativeLibrary && !isPlist &&
        !isFrameworkName && !isFlutterAsset && !isMachOEntry) {
      scanRawBytes(data, name, 'archive_entry', hits);
    }
  }

  if (!allowPartial) {
    const requireCategories = (labels) => {
      for (const [label, counts] of labels) {
        if (counts.entries === 0) throw new Error(`${suffix.toUpperCase()} is missing ${label}; refusing to report a partial scan.`);
      }
    };
    if (suffix === 'apk') {
      requireCategories([
        ['merged Android manifest', scanned.androidManifest], ['DEX files', scanned.dex],
        ['native libraries', scanned.androidNativeLibraries], ['Flutter assets', scanned.flutterAssets],
      ]);
    } else if (suffix === 'ipa') {
      requireCategories([
        ['Info.plist', scanned.iosInfoPlists], ['Mach-O binaries', scanned.iosMachO],
        ['Flutter assets', scanned.flutterAssets],
      ]);
    } else if (suffix === 'aab') {
      requireCategories([
        ['module AndroidManifest.xml', scanned.androidManifest], ['module DEX files', scanned.dex],
        ['module native libraries', scanned.androidNativeLibraries], ['module Flutter assets', scanned.flutterAssets],
      ]);
    } else if (suffix === 'apks' && nestedApkCount === 0) {
      throw new Error('APKS set contains no nested APK; refusing to report a partial scan.');
    } else if (suffix === 'apks' && nestedEntryCount === 0) {
      throw new Error('APKS set contains no readable entries; refusing to report a partial scan.');
    }
  }
  return {
    artifact: artifactPath,
    entryCount: entries.length + nestedEntryCount,
    scanned,
    hits,
    notes,
  };
}

function main() {
  const artifactPath = process.argv[2];
  if (!artifactPath || process.argv.length !== 3) {
    throw new Error('Usage: node scripts/scan_store_artifact.mjs <apk-or-ipa-or-aab-or-apks>');
  }
  const size = statSync(artifactPath).size;
  if (size > MAX_ARCHIVE_BYTES) throw new Error('Artifact exceeds the scanner size limit.');
  const bytes = readFileSync(artifactPath);
  const report = scanArchive(bytes, artifactPath);
  process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
  const hitCount = report.hits.length;
  process.stderr.write(`STORE SCAN ${hitCount === 0 ? 'PASS' : 'FAIL'}: ${hitCount} forbidden hit(s) across ${report.entryCount} ZIP entries.\n`);
  if (hitCount > 0) process.exitCode = 1;
}

try {
  main();
} catch (error) {
  const artifact = process.argv[2] ?? null;
  process.stdout.write(`${JSON.stringify({ artifact, error: error.message, hits: [] }, null, 2)}\n`);
  process.stderr.write(`STORE SCAN FAIL: ${error.message}\n`);
  process.exitCode = 2;
}
