// Rules of the "walk around it" camera, as pure functions.
// Run with: node --test test/spatial_viewer_walk_logic.test.js
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const load = () => import(pathToFileURL(path.resolve(__dirname, '..', 'assets', 'spatial_viewer', 'src', 'walk_logic.mjs')).href);

const near = (a, b, eps = 1e-6) => assert.ok(Math.abs(a - b) <= eps, `${a} !~ ${b}`);
const run = (walk, from, to, step = 16) => {
  for (let t = from; t <= to; t += step) walk.tick(t);
};
const box = (w, h, d) => {
  const points = [];
  for (let i = 0; i <= 100; i += 1) points.push([(i / 100 - 0.5) * w, ((i * 37) % 101 / 100 - 0.5) * h, ((i * 53) % 101 / 100 - 0.5) * d]);
  return points;
};

test('a wall is a scan whose depth is less than half its width, ignoring stray splats', async () => {
  const { analyseScan } = await load();
  const wall = analyseScan(box(4, 3, 1));
  assert.equal(wall.wall, true);
  near(wall.size.w, 3.6, 0.05);
  // Ten far strays (under 5 %) must not turn a wall into a solid.
  const strays = [...box(4, 3, 1), ...Array.from({ length: 4 }, () => [0, 0, 500])];
  assert.equal(analyseScan(strays).wall, true);
  assert.equal(analyseScan(box(2, 2, 2)).wall, false);
  assert.equal(analyseScan([]).wall, false);
});

test('a wall is limited to 35 degrees sideways, 16 up and 10 down; a solid has no sideways limit', async () => {
  const { walkLimits } = await load();
  assert.deepEqual(walkLimits(true), { yawMin: -35, yawMax: 35, pitchMin: -10, pitchMax: 16 });
  const free = walkLimits(false);
  assert.equal(free.yawMin, -Infinity);
  assert.equal(free.yawMax, Infinity);
  assert.equal(free.pitchMax, 16);
});

test('the opening distance keeps the whole work in a tall and in a wide stage', async () => {
  const { fitDistance } = await load();
  const size = { w: 4, h: 3, d: 0.5 };
  for (const aspect of [0.6, 1.6]) {
    const distance = fitDistance(size, 55, aspect);
    const halfH = (distance - size.d / 2) * Math.tan((55 * Math.PI) / 360);
    assert.ok(halfH >= size.h / 2 && halfH * aspect >= size.w / 2, `${aspect}: ${distance}`);
  }
});

test('past a limit the movement gets heavier and never goes more than 6 degrees over', async () => {
  const { rubber } = await load();
  assert.equal(rubber(20, -35, 35), 20);
  const a = rubber(38, -35, 35);
  const b = rubber(41, -35, 35);
  assert.ok(a > 35 && a < 38);
  assert.ok(b - a < a - 35, 'heavier the further it goes');
  assert.ok(rubber(10000, -35, 35) <= 41);
  assert.ok(rubber(-10000, -35, 35) >= -41);
});

test('the spring returns in 420 ms with one soft overshoot inside the limit', async () => {
  const { springOffset } = await load();
  near(springOffset(6, 0), 6);
  near(springOffset(6, 420), 0);
  near(springOffset(6, 900), 0);
  const samples = Array.from({ length: 43 }, (_, i) => springOffset(6, i * 10));
  const min = Math.min(...samples);
  assert.ok(min < 0 && min > -1.2, `one soft overshoot, got ${min}`);
  let signChanges = 0;
  for (let i = 1; i < samples.length - 1; i += 1) if (Math.sign(samples[i]) !== Math.sign(samples[i - 1]) && samples[i] !== 0) signChanges += 1;
  assert.equal(signChanges, 1);
});

test('release glides out for about half a second and then draws nothing more', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4 });
  walk.dragStart(0);
  for (let i = 1; i <= 6; i += 1) walk.drag(-2, 0, i * 16);
  const released = walk.view().yaw;
  walk.release(100);
  run(walk, 100, 200);
  assert.ok(walk.view().yaw > released, 'still gliding');
  run(walk, 216, 800);
  assert.equal(walk.tick(816), false, 'at rest: nothing to draw');
  assert.equal(walk.moving(), false);
});

test('a drag past the limit returns to the limit after release', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4 });
  walk.dragStart(0);
  walk.drag(-200, 0, 16);
  assert.ok(walk.view().yaw > 35 && walk.view().yaw <= 41);
  walk.release(17);
  run(walk, 17, 600);
  near(walk.view().yaw, 35);
  assert.equal(walk.moving(), false);
});

test('reduced motion stops where released and is simply clamped', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4, reducedMotion: true });
  walk.dragStart(0);
  walk.drag(-200, 0, 16);
  near(walk.view().yaw, 35);
  walk.release(17);
  near(walk.view().yaw, 35);
  assert.equal(walk.moving(), false);
  walk.arrive(100);
  near(walk.view().yaw, 0);
  near(walk.view().distance, 4);
  assert.equal(walk.moving(), false);
});

test('arrival starts 6 percent closer, steps 8 degrees aside and settles at 3 in 1400 ms', async () => {
  const { arrivalPose, ARRIVAL_MS } = await load();
  assert.equal(ARRIVAL_MS, 1400);
  near(arrivalPose(0).distanceScale, 0.94);
  near(arrivalPose(0).yaw, 0);
  near(arrivalPose(400).distanceScale, 1);
  near(arrivalPose(1000).yaw, 8);
  near(arrivalPose(1400).yaw, 3);
  near(arrivalPose(1400).distanceScale, 1);
});

test('a touch during arrival ends it where it is, and "start again" returns in 600 ms', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4 });
  walk.arrive(0);
  run(walk, 0, 1500);
  near(walk.view().yaw, 3);
  walk.zoom(0.7, 1600);
  run(walk, 1600, 2200);
  walk.dragStart(2300);
  walk.drag(30, 10, 2316);
  walk.release(2500);
  run(walk, 2500, 3200);
  walk.reset(3300);
  run(walk, 3300, 3850);
  assert.equal(walk.moving(), true);
  run(walk, 3866, 3950);
  near(walk.view().yaw, 3);
  near(walk.view().pitch, 0);
  near(walk.view().distance, 4);
  assert.equal(walk.moving(), false);
});

test('closest is 45 percent of the opening distance and the work never leaves the frame', async () => {
  const { createWalk, clampPan } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4, reducedMotion: true });
  for (let i = 0; i < 20; i += 1) walk.zoom(0.5, i);
  near(walk.view().distance, 1.8);
  for (let i = 0; i < 20; i += 1) walk.zoom(2, i);
  near(walk.view().distance, 5);
  const size = { w: 4, h: 3, d: 0.5 };
  const far = clampPan([9, 9, 0], 4, 4, size);
  near(far[0], 0);
  near(far[1], 0);
  const close = clampPan([9, -9, 0], 1.8, 4, size);
  assert.ok(close[0] > 0 && close[0] <= size.w / 2);
  assert.ok(close[1] < 0 && close[1] >= -size.h / 2);
});

test('double tap goes towards the spot in 320 ms; a second one at the closest returns', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4, size: { w: 4, h: 3, d: 0.5 } });
  walk.tapTowards([1, 0.5, 0], 0);
  run(walk, 0, 320);
  assert.ok(walk.view().distance < 4);
  assert.ok(walk.view().pan[0] > 0);
  assert.equal(walk.tick(340), false);
  walk.tapTowards([1, 0.5, 0], 400);
  run(walk, 400, 800);
  walk.tapTowards([1, 0.5, 0], 900);
  run(walk, 900, 1300);
  near(walk.view().distance, 4);
  near(walk.view().pan[0], 0);
});

test('arrow keys walk, plus and minus move, Home starts again, and the place has a name', async () => {
  const { createWalk, placeWord } = await load();
  const walk = createWalk({ wall: true, homeDistance: 4, reducedMotion: true });
  assert.equal(walk.key('ArrowRight', 0), true);
  assert.ok(walk.view().yaw > 0, 'right arrow walks to the right');
  walk.key('ArrowLeft', 1);
  walk.key('ArrowLeft', 2);
  assert.ok(walk.view().yaw < 0);
  walk.key('ArrowUp', 3);
  assert.ok(walk.view().pitch > 0);
  walk.key('+', 4);
  assert.ok(walk.view().distance < 4);
  walk.key('Home', 5);
  near(walk.view().distance, 4);
  near(walk.view().yaw, 0);
  assert.equal(walk.key('x', 6), false);
  assert.equal(placeWord(-12), 'left');
  assert.equal(placeWord(2), 'front');
  assert.equal(placeWord(12), 'right');
  assert.equal(placeWord(370), 'right');
});

test('the arc: the square follows the walk, the ends are the limits, a solid gets a full ellipse', async () => {
  const { arcGeometry, arcPoint, yawFromArc } = await load();
  const g = arcGeometry(true, 300);
  const left = arcPoint(g, -35);
  const mid = arcPoint(g, 0);
  const right = arcPoint(g, 35);
  near(left.x, g.cx - g.halfWidth);
  near(right.x, g.cx + g.halfWidth);
  assert.ok(mid.y > left.y && mid.y > right.y, 'the ends bend towards the work');
  near(yawFromArc(g, left.x, left.y), -35);
  near(yawFromArc(g, mid.x, mid.y), 0);
  near(yawFromArc(g, -1000, 0), -35);
  const e = arcGeometry(false, 300);
  const front = arcPoint(e, 0);
  const back = arcPoint(e, 180);
  near(front.x, back.x, 1e-6);
  assert.ok(front.y > back.y);
  near(yawFromArc(e, arcPoint(e, 90).x, arcPoint(e, 90).y), 90, 1e-6);
});

test('a scan without sideways limits keeps turning and never springs', async () => {
  const { createWalk } = await load();
  const walk = createWalk({ wall: false, homeDistance: 4, reducedMotion: true });
  walk.dragStart(0);
  walk.drag(-1000, 0, 16);
  assert.ok(walk.view().yaw >= 200);
});

test('the opening view frames almost the whole scan (1st to 99th percentile), not only the core', async () => {
  const { analyseScan } = await load();
  const scan = analyseScan(box(4, 3, 1));
  near(scan.frame.w, 3.92, 0.05);
  near(scan.frame.h, 2.94, 0.05);
  assert.ok(scan.frame.w > scan.size.w && scan.frame.h > scan.size.h);
});
