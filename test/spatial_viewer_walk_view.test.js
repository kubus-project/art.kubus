// The walk view on a stand-in page: what it does without a browser.
// Run with: node --test test/spatial_viewer_walk_view.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const load = (file) => import(pathToFileURL(path.resolve(__dirname, '..', 'assets', 'spatial_viewer', 'src', file)).href);

const element = () => ({
  style: {}, attributes: {}, clientWidth: 390, clientHeight: 496, textContent: '',
  setAttribute(name, value) { this.attributes[name] = String(value); },
  addEventListener() {}, insertAdjacentElement() {}, append() {}, appendChild() {},
});

function page() {
  const resized = [];
  globalThis.document = {
    documentElement: element(), body: element(),
    createElement: element, createElementNS: element,
  };
  globalThis.ResizeObserver = class {
    constructor(callback) { this.callback = callback; }
    observe(target) { resized.push(() => this.callback([{ target }])); }
    disconnect() {}
  };
  return resized;
}

test('a resized canvas asks for a frame even at rest', async () => {
  const resized = page();
  const { createWalkView } = await load('walk_view.js');
  let woken = 0;
  const view = createWalkView({ THREE: {}, canvas: element(), camera: {}, post: () => {}, wake: () => { woken += 1; } });
  view.configure({ ground: '#fff', ink: '#000' });
  assert.equal(resized.length, 1, 'the canvas is observed once');
  view.configure({ ground: '#000', ink: '#fff' });
  assert.equal(resized.length, 1);
  const before = woken;
  resized[0]();
  assert.ok(woken > before, 'the resize wakes the render loop');
});

test('the canvas label and the spoken words follow a new language', async () => {
  page();
  const { createWalkView } = await load('walk_view.js');
  const canvas = element();
  const view = createWalkView({ THREE: {}, canvas, camera: {}, post: () => {}, wake: () => {} });
  view.configure({ ground: '#fff', ink: '#000', labels: { left: 'Left', front: 'Front', right: 'Right' } });
  view.theme({ ground: '#fff', ink: '#000', labels: { left: 'Levo', front: 'Spredaj', right: 'Desno' }, label: 'Sprehod', reducedMotion: true });
  assert.equal(canvas.attributes['aria-label'], 'Sprehod');
  assert.deepEqual(view.options().labels, { left: 'Levo', front: 'Spredaj', right: 'Desno' });
  assert.equal(view.options().reducedMotion, true);
});

test('reduced motion can be switched on a walk that is already open', async () => {
  const { createWalk } = await load('walk_logic.mjs');
  const walk = createWalk({ wall: true, homeDistance: 3 });
  walk.setReducedMotion(true);
  walk.zoom(0.8, 0);
  assert.equal(walk.moving(), false, 'the change is at once');
});

// Where the corners of the box land, in px from the left of a stage.
function across(size, vfov, width, height, { distance, shift }, yaw) {
  const tan = Math.tan((vfov * Math.PI) / 360);
  const sin = Math.sin((yaw * Math.PI) / 180);
  const cos = Math.cos((yaw * Math.PI) / 180);
  const out = [];
  for (const x of [-size.w / 2, size.w / 2]) {
    for (const z of [-size.d / 2, size.d / 2]) {
      const depth = distance - (x * sin + z * cos);
      out.push(width / 2 + ((x * cos - z * sin) / depth / tan) * (height / 2) - shift);
    }
  }
  return [Math.min(...out), Math.max(...out)];
}

test('the opening view stays left of the control column', async () => {
  const { openingFit, ARRIVAL_YAW } = await load('walk_logic.mjs');
  const column = 64; // 48 px squares, 16 px from the right edge
  const scans = [{ w: 2, h: 1, d: 0.3 }, { w: 1, h: 1.6, d: 1 }, { w: 3, h: 0.8, d: 0.4 }];
  // Canvas sizes: 390 and 320 upright, the sideways sizes, a small empty picture.
  for (const [width, height] of [[358, 440], [288, 330], [240, 290], [812, 300], [808, 270]]) {
    for (const size of scans) {
      const view = openingFit(size, 50, width, height, 72);
      for (const yaw of [0, ARRIVAL_YAW]) {
        const [left, right] = across(size, 50, width, height, view, yaw);
        assert.ok(left >= 0, `cut on the left at ${width}x${height}: ${left}`);
        assert.ok(right <= width - column, `under the controls at ${width}x${height}: ${right}`);
      }
    }
  }
});

test('a work that clears the controls stays centred', async () => {
  const { openingFit, fitDistance } = await load('walk_logic.mjs');
  const size = { w: 1, h: 1.6, d: 0.2 };
  assert.deepEqual(openingFit(size, 50, 812, 300, 72), { distance: fitDistance(size, 50, 812 / 300), shift: 0 });
  assert.equal(openingFit({ w: 3, h: 1, d: 0 }, 50, 500, 700, 0).shift, 0, 'no controls, no shift');
});
