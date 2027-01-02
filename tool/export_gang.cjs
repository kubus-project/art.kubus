const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');

// assets/gang holds the finished drawings; run this only to export them again.
// Usage: node tool/export_gang.cjs <path to cast.cjs, the drawing source>
if (!process.argv[2]) {
  console.error('usage: node tool/export_gang.cjs <path to cast.cjs>');
  process.exit(1);
}
const source = path.resolve(process.argv[2]);
// cast.cjs imports the read-only shared/kit.js, shared/pad.js and shared/nera.js.
const { make, C } = require(source);
const output = path.resolve(__dirname, '..', 'assets', 'gang');

const crcTable = Uint32Array.from({ length: 256 }, (_, value) => {
  let crc = value;
  for (let bit = 0; bit < 8; bit += 1) {
    crc = (crc & 1) ? (0xedb88320 ^ (crc >>> 1)) : (crc >>> 1);
  }
  return crc >>> 0;
});

function crc32(data) {
  let crc = 0xffffffff;
  for (const byte of data) crc = crcTable[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const name = Buffer.from(type, 'ascii');
  const body = Buffer.concat([name, data]);
  const result = Buffer.alloc(body.length + 8);
  result.writeUInt32BE(data.length, 0);
  body.copy(result, 4);
  result.writeUInt32BE(crc32(body), body.length + 4);
  return result;
}

function rgba(hex) {
  if (hex === null) return [0, 0, 0, 0];
  if (!/^#[0-9a-f]{6}$/i.test(hex)) throw new Error(`Unexpected sprite colour: ${hex}`);
  return [
    Number.parseInt(hex.slice(1, 3), 16),
    Number.parseInt(hex.slice(3, 5), 16),
    Number.parseInt(hex.slice(5, 7), 16),
    255,
  ];
}

function png(sprite, scale) {
  const width = sprite.w * scale;
  const height = sprite.h * scale;
  const stride = width * 4;
  const pixels = Buffer.alloc(height * (stride + 1));
  for (let y = 0; y < height; y += 1) {
    const row = y * (stride + 1);
    pixels[row] = 0;
    const sourceY = Math.floor(y / scale);
    for (let x = 0; x < width; x += 1) {
      const sourceX = Math.floor(x / scale);
      const color = rgba(sprite.c[sourceY * sprite.w + sourceX]);
      const at = row + 1 + x * 4;
      pixels[at] = color[0];
      pixels[at + 1] = color[1];
      pixels[at + 2] = color[2];
      pixels[at + 3] = color[3];
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 6;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', header),
    chunk('IDAT', zlib.deflateSync(pixels, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// The approved study's half-closed eyes (delight-3 src/sprites.cjs): one heavy
// upper lid across each eye of the sitting cats.
function lid(sprite, eye) {
  const ink = '#11181b';
  const at = (x, y) => sprite.c[y * sprite.w + x];
  const first = sprite.c.indexOf(eye);
  if (first < 0) throw new Error(`No eye ${eye} in the drawing`);
  const top = Math.floor(first / sprite.w);
  const colors = sprite.c.slice();
  for (let x = 0; x < sprite.w; x += 1) {
    let hit = false;
    for (let y = top; y < top + 3; y += 1) {
      hit = hit || [x, x - 1, x + 1].some((column) => at(column, y) === eye);
    }
    if (hit) colors[top * sprite.w + x] = ink;
  }
  return { ...sprite, c: colors };
}

// The slow blink: the same sitting drawing, its eyes closed to one lid line.
function blink(sprite) {
  const eye = '#c3d84a';
  const lid = '#474d63';
  const cells = [...sprite.c];
  const lit = cells.flatMap((c, i) => (c === eye ? [i] : []));
  const rows = lit.map((i) => Math.floor(i / sprite.w));
  const columns = lit.map((i) => i % sprite.w);
  const top = Math.min(...rows) - 1;
  const bottom = Math.max(...rows);
  const middle = (Math.min(...columns) + Math.max(...columns)) / 2;
  for (const side of [-1, 1]) {
    const own = columns.filter((x) => (x - middle) * side > 0);
    for (let y = top; y <= bottom + 1; y += 1) {
      for (let x = Math.min(...own); x <= Math.max(...own); x += 1) {
        cells[y * sprite.w + x] = y === bottom ? lid : '#232633';
      }
    }
  }
  return { ...sprite, w: sprite.w, h: sprite.h, c: cells };
}

const sit = make.kiwi('sit', false);
const poses = {
  // Billy misses the back left leg, Rolli the back right one. Never mirrored.
  // Their feet cells (ax, ay) are in gang_presence.dart.
  'billy-sit': lid(make.billy('sit'), C.billy.eye),
  'rolli-sit': lid(make.rolli('sit'), C.rolli.eye),
  'kiwi-sit': sit,
  'kiwi-blink': blink(sit),
};

for (const [name, sprite] of Object.entries(poses)) {
  if (!Number.isInteger(sprite.w) || !Number.isInteger(sprite.h) ||
      sprite.c.length !== sprite.w * sprite.h) {
    throw new Error(`Invalid sprite returned for ${name}`);
  }
  for (const scale of [1, 2, 3]) {
    const directory = scale === 1 ? output : path.join(output, `${scale}.0x`);
    fs.mkdirSync(directory, { recursive: true });
    const file = path.join(directory, `${name}.png`);
    fs.writeFileSync(file, png(sprite, scale));
    process.stdout.write(`${file}: ${sprite.w * scale}x${sprite.h * scale}\n`);
  }
}
