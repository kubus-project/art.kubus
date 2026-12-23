// The rules of "walk around it": limits, wall detection, glide, rubber, arrival,
// zoom and the arc that shows where the visitor stands. No DOM and no three.js,
// so a Node test imports it (test/spatial_viewer_walk_logic.test.js).
// Angles are degrees; positive yaw is the viewer's right of the work, positive
// pitch is above it.

export const YAW_LIMIT = 35;
export const PITCH_UP = 16;
export const PITCH_DOWN = 10;
export const OVERSHOOT = 6;
export const SPRING_MS = 420;
export const ARRIVAL_MS = 1400;
export const RESET_MS = 600;
export const TAP_MS = 320;
export const ARRIVAL_YAW = 3;
export const CLOSEST = 0.45;
export const FARTHEST = 1.25;

const GLIDE_TAU = 120;
const GLIDE_MS = 500;
const YAW_PER_PX = 0.2;
const PITCH_PER_PX = 0.15;
const KEY_STEP = 5;
const STEP_MS = 200;
const ARC_HALF_ANGLE = 30;

const clamp = (v, min, max) => Math.min(max, Math.max(min, v));
const rad = (deg) => (deg * Math.PI) / 180;
const deg = (r) => (r * 180) / Math.PI;
const easeInOut = (t) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2);
const easeOut = (t) => 1 - (1 - t) ** 3;
const lerp = (a, b, t) => a + (b - a) * t;

function percentile(sorted, p) {
  const at = (sorted.length - 1) * p;
  const low = Math.floor(at);
  const high = Math.ceil(at);
  return lerp(sorted[low], sorted[high], at - low);
}

/**
 * The box that holds the 5th to 95th percentile of the splat centres (after
 * placement) and whether the scan is a wall: depth less than half the width.
 * `points` is an array of [x, y, z].
 */
export function analyseScan(points) {
  if (!points.length) {
    const unit = { w: 1, h: 1, d: 1 };
    return { wall: false, center: [0, 0, 0], size: unit, frame: unit };
  }
  const sorted = [0, 1, 2].map((axis) => Float64Array.from(points, (p) => p[axis]).sort());
  const bounds = (cut) => sorted.map((values) => [percentile(values, cut), percentile(values, 1 - cut)]);
  const extent = ([x, y, z]) => ({ w: x[1] - x[0], h: y[1] - y[0], d: z[1] - z[0] });
  const core = bounds(0.05);
  const size = extent(core);
  const center = core.map(([a, b]) => (a + b) / 2);
  // `size` decides what kind of scan it is; `frame` is what must stay in view,
  // measured from the look-at point so neither side is cut off.
  const outer = extent(bounds(0.01).map(([low, high], axis) => {
    const reach = Math.max(center[axis] - low, high - center[axis]);
    return [center[axis] - reach, center[axis] + reach];
  }));
  return { wall: size.d < size.w / 2, center, size, frame: outer };
}

export function walkLimits(wall) {
  return {
    yawMin: wall ? -YAW_LIMIT : -Infinity,
    yawMax: wall ? YAW_LIMIT : Infinity,
    pitchMin: -PITCH_DOWN,
    pitchMax: PITCH_UP,
  };
}

/** Opening distance that keeps the whole box in a stage of `aspect` (w / h). */
export function fitDistance(size, vfovDeg, aspect, margin = 1.08) {
  const tan = Math.tan(rad(vfovDeg) / 2);
  return Math.max(size.h / 2 / tan, size.w / 2 / (tan * Math.max(aspect, 0.01))) * margin + size.d / 2;
}

/**
 * The opening view of a stage `width` x `height` whose right `inset` px hold the
 * controls. The work stays centred when it clears them there anyway; otherwise
 * it is fitted into the width left of them and drawn `shift` px to the left.
 */
export function openingFit(size, vfovDeg, width, height, inset = 0) {
  const base = fitDistance(size, vfovDeg, width / height);
  if (!(inset > 0) || width <= inset * 2) return { distance: base, shift: 0 };
  const tan = Math.tan(rad(vfovDeg) / 2);
  // The distance at which every corner, also as seen on arrival, is inside.
  const need = (free) => {
    const tanX = (tan * free) / height;
    let distance = base;
    for (const yaw of [-ARRIVAL_YAW, 0, ARRIVAL_YAW]) {
      const sin = Math.sin(rad(yaw));
      const cos = Math.cos(rad(yaw));
      for (const x of [-size.w / 2, size.w / 2]) {
        for (const z of [-size.d / 2, size.d / 2]) {
          distance = Math.max(distance, x * sin + z * cos + Math.abs(x * cos - z * sin) / tanX);
        }
      }
    }
    return distance;
  };
  if (need(width - inset * 2) <= base * 1.0001) return { distance: base, shift: 0 };
  return { distance: need(width - inset), shift: inset / 2 };
}

/** Heavier past a limit, never more than OVERSHOOT degrees over. */
export function rubber(value, min, max) {
  const soft = (over) => OVERSHOOT * (1 - 1 / ((over * 0.5) / OVERSHOOT + 1));
  if (value > max) return max + soft(value - max);
  if (value < min) return min - soft(min - value);
  return value;
}

/** What is left of an overshoot `t` ms into the return: one soft swing past. */
export function springOffset(over, t) {
  if (t >= SPRING_MS) return 0;
  const x = Math.max(0, t) / SPRING_MS;
  const c = 1.70158;
  const back = 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2;
  return over * (1 - back);
}

export function arrivalPose(t) {
  const at = clamp(t, 0, ARRIVAL_MS);
  const part = (from, to) => easeInOut(clamp((at - from) / (to - from), 0, 1));
  return {
    distanceScale: lerp(0.94, 1, part(0, 400)),
    yaw: at <= 1000 ? 8 * part(400, 1000) : lerp(8, ARRIVAL_YAW, part(1000, ARRIVAL_MS)),
  };
}

/** How far the look-at point may leave the centre at this distance. */
export function clampPan(pan, distance, home, size) {
  const room = clamp((1 - distance / home) * 1.6, 0, 1);
  const x = (size.w / 2) * room;
  const y = (size.h / 2) * room;
  return [clamp(pan[0], -x, x), clamp(pan[1], -y, y), 0];
}

const wrap = (yaw) => ((((yaw + 180) % 360) + 360) % 360) - 180;

export function placeWord(yaw) {
  const angle = wrap(yaw);
  if (angle > 5) return "right";
  if (angle < -5) return "left";
  return "front";
}

/**
 * The camera of one visit. Input methods change it; `tick(now)` advances what is
 * animating and says whether a frame must be drawn. At rest it answers false.
 */
export function createWalk({ wall, homeDistance, size = { w: 1, h: 1, d: 0 }, reducedMotion = false }) {
  const limits = walkLimits(wall);
  let home = homeDistance;
  const homeYaw = () => (reducedMotion ? 0 : ARRIVAL_YAW);
  const state = { yaw: 0, pitch: 0, distance: home, pan: [0, 0, 0] };
  let dragging = false;
  let raw = { yaw: 0, pitch: 0 };
  let velocity = { yaw: 0, pitch: 0, at: 0 };
  let motion = null; // {kind: 'glide' | 'spring' | 'tween' | 'arrival', ...}
  let dirty = true;

  const clampDistance = (d) => clamp(d, home * CLOSEST, home * FARTHEST);
  const settle = () => {
    state.yaw = clamp(state.yaw, limits.yawMin, limits.yawMax);
    state.pitch = clamp(state.pitch, limits.pitchMin, limits.pitchMax);
    state.pan = clampPan(state.pan, state.distance, home, size);
  };
  const shown = () => ({
    yaw: reducedMotion ? clamp(raw.yaw, limits.yawMin, limits.yawMax) : rubber(raw.yaw, limits.yawMin, limits.yawMax),
    pitch: reducedMotion
      ? clamp(raw.pitch, limits.pitchMin, limits.pitchMax)
      : rubber(raw.pitch, limits.pitchMin, limits.pitchMax),
  });
  const over = () => ({
    yaw: state.yaw - clamp(state.yaw, limits.yawMin, limits.yawMax),
    pitch: state.pitch - clamp(state.pitch, limits.pitchMin, limits.pitchMax),
  });
  const springBack = (now) => {
    const o = over();
    if (Math.abs(o.yaw) < 1e-6 && Math.abs(o.pitch) < 1e-6) return false;
    motion = { kind: "spring", start: now, from: o, edge: { yaw: state.yaw - o.yaw, pitch: state.pitch - o.pitch } };
    return true;
  };

  const tween = (target, now, duration) => {
    const to = { yaw: state.yaw, pitch: state.pitch, distance: state.distance, pan: state.pan, ...target };
    to.distance = clampDistance(to.distance);
    to.pan = clampPan(to.pan, to.distance, home, size);
    dirty = true;
    if (reducedMotion || duration <= 0) {
      Object.assign(state, to);
      motion = null;
      return;
    }
    motion = { kind: "tween", start: now, duration, from: { ...state, pan: [...state.pan] }, to };
  };

  const nearestYaw = (yaw) => (wall ? yaw : state.yaw + wrap(yaw - state.yaw));

  const api = {
    wall,
    limits,
    view: () => ({ ...state, pan: [...state.pan] }),
    home: () => home,
    moving: () => dragging || motion !== null,
    /** The visitor's setting changed under an open walk. */
    setReducedMotion(value) {
      reducedMotion = value === true;
      if (!reducedMotion) return;
      motion = null;
      settle();
      dirty = true;
    },
    /** Where the camera is heading (the end of a running step), for announcing. */
    target: () => (motion?.kind === "tween" ? { ...motion.to } : { ...state }),
    /** The stage changed size: keep the same relative closeness. */
    setHomeDistance(next) {
      const scale = next / home;
      home = next;
      state.distance = clampDistance(state.distance * scale);
      settle();
      dirty = true;
    },
    arrive(now) {
      dirty = true;
      if (reducedMotion) {
        Object.assign(state, { yaw: 0, pitch: 0, distance: home, pan: [0, 0, 0] });
        motion = null;
        return;
      }
      Object.assign(state, { yaw: 0, pitch: 0, distance: home * 0.94, pan: [0, 0, 0] });
      motion = { kind: "arrival", start: now };
    },
    dragStart(now) {
      motion = null;
      dragging = true;
      raw = { yaw: state.yaw, pitch: state.pitch };
      velocity = { yaw: 0, pitch: 0, at: now };
    },
    /** Pointer movement in px: the visitor drags the world, so they walk the other way. */
    drag(dx, dy, now) {
      if (!dragging) return;
      const dYaw = -dx * YAW_PER_PX;
      const dPitch = dy * PITCH_PER_PX;
      raw = { yaw: raw.yaw + dYaw, pitch: raw.pitch + dPitch };
      const dt = Math.max(8, now - velocity.at);
      velocity = {
        yaw: velocity.yaw * 0.4 + (dYaw / dt) * 0.6,
        pitch: velocity.pitch * 0.4 + (dPitch / dt) * 0.6,
        at: now,
      };
      Object.assign(state, shown());
      dirty = true;
    },
    /** The arc's square was dragged: stand exactly there. */
    standAt(yaw) {
      motion = null;
      state.yaw = clamp(nearestYaw(yaw), limits.yawMin, limits.yawMax);
      dirty = true;
    },
    release(now) {
      if (!dragging) return;
      dragging = false;
      if (reducedMotion) {
        settle();
        return;
      }
      if (springBack(now)) return;
      const still = now - velocity.at > 80;
      if (still || (Math.abs(velocity.yaw) < 0.005 && Math.abs(velocity.pitch) < 0.005)) return;
      motion = { kind: "glide", start: now, last: now, velocity: { yaw: velocity.yaw, pitch: velocity.pitch } };
    },
    /** `factor` below 1 goes closer. */
    zoom(factor, now, { animate = true } = {}) {
      const target = motion?.kind === "tween" ? motion.to.distance : state.distance;
      tween({ distance: target * factor }, now, animate ? STEP_MS : 0);
    },
    tapTowards(point, now) {
      if (state.distance <= home * CLOSEST * 1.02) {
        tween({ distance: home, pan: [0, 0, 0] }, now, TAP_MS);
        return;
      }
      tween({ distance: state.distance * 0.55, pan: [point[0], point[1], 0] }, now, TAP_MS);
    },
    reset(now) {
      tween({ yaw: nearestYaw(homeYaw()), pitch: 0, distance: home, pan: [0, 0, 0] }, now, RESET_MS);
    },
    /** True when the key is one the walk uses. */
    key(name, now) {
      const base = motion?.kind === "tween" ? motion.to : state;
      const step = (yaw, pitch) =>
        tween(
          {
            yaw: clamp(base.yaw + yaw, limits.yawMin, limits.yawMax),
            pitch: clamp(base.pitch + pitch, limits.pitchMin, limits.pitchMax),
          },
          now,
          STEP_MS,
        );
      if (name === "ArrowLeft") step(-KEY_STEP, 0);
      else if (name === "ArrowRight") step(KEY_STEP, 0);
      else if (name === "ArrowUp") step(0, KEY_STEP);
      else if (name === "ArrowDown") step(0, -KEY_STEP);
      else if (name === "+" || name === "=") api.zoom(0.85, now);
      else if (name === "-") api.zoom(1 / 0.85, now);
      else if (name === "Home") api.reset(now);
      else return false;
      return true;
    },
    tick(now) {
      if (!motion) {
        const draw = dirty;
        dirty = false;
        return draw;
      }
      dirty = false;
      const t = now - motion.start;
      if (motion.kind === "arrival") {
        const pose = arrivalPose(t);
        state.yaw = pose.yaw;
        state.distance = home * pose.distanceScale;
        if (t >= ARRIVAL_MS) motion = null;
      } else if (motion.kind === "tween") {
        const x = clamp(t / motion.duration, 0, 1);
        const e = motion.duration === RESET_MS ? easeInOut(x) : easeOut(x);
        const { from, to } = motion;
        state.yaw = lerp(from.yaw, to.yaw, e);
        state.pitch = lerp(from.pitch, to.pitch, e);
        state.distance = lerp(from.distance, to.distance, e);
        state.pan = from.pan.map((v, i) => lerp(v, to.pan[i], e));
        if (x >= 1) motion = null;
      } else if (motion.kind === "spring") {
        state.yaw = motion.edge.yaw + springOffset(motion.from.yaw, t);
        state.pitch = motion.edge.pitch + springOffset(motion.from.pitch, t);
        if (t >= SPRING_MS) motion = null;
      } else {
        const dt = Math.max(0, now - motion.last);
        motion.last = now;
        const decay = Math.exp(-dt / GLIDE_TAU);
        const travel = GLIDE_TAU * (1 - decay);
        raw = { yaw: state.yaw + motion.velocity.yaw * travel, pitch: state.pitch + motion.velocity.pitch * travel };
        motion.velocity.yaw *= decay;
        motion.velocity.pitch *= decay;
        Object.assign(state, shown());
        // Running into a limit ends the glide in the spring.
        if (!springBack(now) && t >= GLIDE_MS) motion = null;
      }
      return true;
    },
  };
  return api;
}

/**
 * Where the arc (a wall) or the ellipse (a scan seen from all sides) lies in a
 * strip `width` px wide. The arc bends towards the work above it.
 */
export function arcGeometry(wall, width) {
  const halfWidth = Math.max(60, Math.min(120, (width - 96) / 2));
  if (!wall) return { wall, cx: width / 2, cy: 34, halfWidth, radius: 14 };
  return { wall, cx: width / 2, cy: 48, halfWidth, radius: halfWidth / Math.sin(rad(ARC_HALF_ANGLE)) };
}

export function arcPoint(g, yaw) {
  if (!g.wall) return { x: g.cx + g.halfWidth * Math.sin(rad(yaw)), y: g.cy + g.radius * Math.cos(rad(yaw)) };
  const a = rad((clamp(yaw, -YAW_LIMIT - OVERSHOOT, YAW_LIMIT + OVERSHOOT) / YAW_LIMIT) * ARC_HALF_ANGLE);
  return { x: g.cx + g.radius * Math.sin(a), y: g.cy - g.radius * (1 - Math.cos(a)) };
}

export function yawFromArc(g, x, y) {
  if (!g.wall) return deg(Math.atan2((x - g.cx) / g.halfWidth, (y - g.cy) / g.radius));
  const a = deg(Math.asin(clamp((x - g.cx) / g.radius, -1, 1)));
  return clamp((a / ARC_HALF_ANGLE) * YAW_LIMIT, -YAW_LIMIT, YAW_LIMIT);
}
