'use strict';
// Reference artwork for review. Geometry and palette are independent of scale.
const { createHash } = require('node:crypto');

const themes = {
  light: {
    paper: '#f4f5f2', ink: '#11181b', stop: '#92278f',
    faces: ['#c9cec7', '#465357', '#11181b'],
    accents: ['#1f5fd0', '#00897b', '#b07800', '#338748', '#da4f3d', '#673ab7'],
  },
  dark: {
    paper: '#11181b', ink: '#eaece7', stop: '#c77dd0',
    faces: ['#eaece7', '#a3afb3', '#58676d'],
    accents: ['#3f83ff', '#4ecdc4', '#ffb300', '#70c58b', '#ff6b6b', '#b39ddb'],
  },
};

// Same byte order and draw sequence as the selected sketches.
function stream(kind, seed) {
  const digest = createHash('sha256').update(kind + ':' + seed, 'utf8').digest();
  let bit = 0;
  return count => {
    let n = 0;
    while (count--) {
      n = (n << 1) | ((digest[bit >> 3] >> (bit % 8)) & 1);
      bit++;
    }
    return n;
  };
}

function person(seed) {
  const take = stream('person', seed);
  const hue = take(3) % 6;
  const rows = Array.from({ length: 5 }, () => [0, 0, 0, 0, 0]);
  const marked = [];
  for (let y = 0; y < 5; y++) {
    for (let x = 0; x < 3; x++) {
      if (!take(x === 2 ? 2 : 1)) continue;
      if (!take(3)) marked.push([x, y]);
      rows[y][x] = rows[y][4 - x] = 1;
    }
  }
  for (const [y, x] of [[4,0],[0,0],[2,1],[4,1],[0,1],[3,0],[1,0],[1,1],[3,1],[2,0]]) {
    if (rows.flat().filter(Boolean).length >= 10) break;
    rows[y][x] = rows[y][4 - x] = 1;
  }
  // One accent position on the left half, including the mirror axis.
  const available = rows.flatMap((row, y) => [0, 1, 2].filter(x => row[x]).map(x => [x, y]));
  const pool = marked.length ? marked : available;
  const [x, y] = pool[take(16) % pool.length];
  rows[y][x] = rows[y][4 - x] = 2;
  return { hue, rows };
}

function personSvg({ hue, rows }, theme) {
  const squares = [];
  for (let y = 0; y < 5; y++) {
    for (let x = 0; x < 5; x++) {
      if (!rows[y][x]) continue;
      const fill = rows[y][x] === 2 ? theme.accents[hue] : theme.ink;
      squares.push(`<rect x="${7 + 6*x}" y="${7 + 6*y}" width="5" height="5" fill="${fill}"/>`);
    }
  }
  return squares.join('') + `<rect x="37" y="37" width="3" height="3" fill="${theme.stop}"/>`;
}

// Integer lattice before projection. Each face covers two triangles.
// A triangle's centroid identifies its exact footprint, even behind another tower.
const ring = [[0,-2], [1,-1], [1,1], [0,2], [-1,1], [-1,-1]];
const face = [0, 2, 2, 1, 1, 0]; // roof, right, right, left, left, roof
function place(seed) {
  const take = stream('place', seed);
  const hue = take(3) % 6;
  const heights = Array.from({ length: 3 }, () =>
    Array.from({ length: 3 }, () => [0,1,1,2,2,3,1,2][take(3)]));
  heights[1][1] = Math.max(2, heights[1][1]);
  if (heights.flat().reduce((a, b) => a + b) < 7) heights[2][0] = heights[0][2] = 2;
  const preferred = Array.from({ length: 2 }, () => (take(2) % 3) + 3 * (take(2) % 3));

  const visible = new Map();
  for (let y = 0; y < 3; y++) {
    for (let x = 0; x < 3; x++) {
      for (let z = 0; z < heights[y][x]; z++) {
        const u = x - y, v = x + y - 2*z;
        const vertices = ring.map(([a,b]) => [u + a, v + b]);
        for (let i = 0; i < 6; i++) {
          const a = vertices[i], b = vertices[(i + 1) % 6];
          const key = [u + a[0] + b[0], v + a[1] + b[1]].join(',');
          visible.set(key, {
            points: [[u, v], a, b], side: face[i],
            roofCube: z === heights[y][x] - 1 ? y * 3 + x : -1,
          });
        }
      }
    }
  }
  const triangles = [...visible.values()];
  // A full roof and a full wall must survive, even when a nearer tower hides a corner.
  const choices = heights.flat().map((_, i) => i).filter(i => {
    const faces = [0, 0, 0];
    for (const t of triangles) if (t.roofCube === i) faces[t.side]++;
    return faces[0] === 2 && (faces[1] === 2 || faces[2] === 2);
  });
  const marked = preferred.find(i => choices.includes(i)) ?? choices[take(16) % choices.length];
  return { hue, heights, marked, triangles };
}

function shade(hex, ratio) {
  return '#' + hex.slice(1).match(/../g).map(s =>
    Math.round(parseInt(s, 16) * ratio).toString(16).padStart(2, '0')).join('');
}

function placeSvg({ hue, marked, triangles }, theme) {
  const accent = theme.accents[hue];
  const ratios = theme === themes.light ? [1, .72, .50] : [1, .80, .64];
  const colours = [...theme.faces, ...ratios.map(r => shade(accent, r))];
  const points = triangles.flatMap(t => t.points);
  const xs = points.map(p => p[0]), ys = points.map(p => p[1]);
  const x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
  const edge = Math.min(29 / ((x1-x0) * Math.sqrt(3) / 2), 29 / ((y1-y0) / 2), 7.48);
  const project = ([x,y]) => [
    +(22 + (x-(x0+x1)/2) * edge * Math.sqrt(3)/2).toFixed(4),
    +(22 + (y-(y0+y1)/2) * edge / 2).toFixed(4),
  ];
  // Paint connected triangles of each shade together. Back the silhouette in the
  // middle tone so antialiasing between planes cannot expose the paper.
  const paths = ['', '', '', '', '', ''];
  for (const t of triangles) {
    const index = t.side + (t.roofCube === marked ? 3 : 0);
    paths[index] += 'M' + t.points.map(project).join('L') + 'Z';
  }
  const paint = (fill, d) => d ? `<path fill="${fill}" d="${d}"/>` : '';
  return paint(theme.faces[1], paths.join('')) +
    paths.map((d,i) => i === 1 ? '' : paint(colours[i], d)).join('');
}

function avatarSvg(kind, seed, mode, size = 44) {
  if (!['person', 'place'].includes(kind) || !['light', 'dark'].includes(mode) ||
      typeof seed !== 'string' || !seed || !Number.isSafeInteger(size) || size <= 0) {
    throw new TypeError('Expected a profile kind, stable seed, theme and positive size.');
  }
  const theme = themes[mode];
  const drawing = kind === 'person' ? personSvg(person(seed), theme) : placeSvg(place(seed), theme);
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 44 44">` +
    `<rect width="44" height="44" fill="${theme.paper}"/>` + drawing + '</svg>\n';
}

module.exports = { avatarSvg, person, place, themes };
