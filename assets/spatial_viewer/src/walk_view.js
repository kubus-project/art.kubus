// "Walk around it": the camera of a visitor in front of a work, the arc that
// says where they stand, and their gestures. The rules are in walk_logic.mjs;
// this file connects them to the page. It never arms a frame itself: the viewer
// owns the one render loop and asks `frame(now)` whether to draw.
import {
  analyseScan,
  arcGeometry,
  arcPoint,
  createWalk,
  openingFit,
  placeWord,
  yawFromArc,
} from "./walk_logic.mjs";

const STRIP = 64;
const SAMPLES = 20000;
const SVG = "http://www.w3.org/2000/svg";

export function createWalkView({ THREE, canvas, camera, post, wake }) {
  let walk;
  let scan;
  let options = {};
  let draw = true;
  let strip;
  let line;
  let square;
  let voice;
  let geometry;
  let lastSize = "";
  let moved = false;
  let keyboard = false; // the last movement came from keys
  const pointers = new Map();
  let gesture = null; // {kind: 'drag' | 'pinch' | 'arc', ...}
  let lastTap = null;
  const now = () => performance.now();

  const redraw = () => {
    draw = true;
    wake();
  };

  function element(tag, attributes) {
    const node = document.createElementNS(SVG, tag);
    for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
    return node;
  }

  function build() {
    if (strip) return;
    canvas.style.height = `calc(100% - ${STRIP}px)`;
    // At rest no frame is armed, so a rotated or resized stage has to ask for one.
    if (typeof ResizeObserver === "function") new ResizeObserver(redraw).observe(canvas);
    strip = element("svg", { width: "100%", height: String(STRIP), "aria-hidden": "true" });
    strip.style.cssText = "display:block;touch-action:none;cursor:pointer;overflow:visible";
    canvas.insertAdjacentElement("afterend", strip);
    voice = document.createElement("div");
    voice.setAttribute("aria-live", "polite");
    voice.style.cssText = "position:fixed;left:0;top:0;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)";
    document.body.appendChild(voice);
    strip.addEventListener("pointerdown", (event) => {
      if (!walk) return;
      event.preventDefault();
      strip.setPointerCapture(event.pointerId);
      gesture = { kind: "arc", id: event.pointerId };
      onArc(event);
    });
    strip.addEventListener("pointermove", (event) => {
      if (gesture?.kind === "arc" && gesture.id === event.pointerId) onArc(event);
    });
    for (const name of ["pointerup", "pointercancel"]) {
      strip.addEventListener(name, () => {
        if (gesture?.kind === "arc") gesture = null;
      });
    }
  }

  function userMoved() {
    if (moved) return;
    moved = true;
    post("moved");
  }

  function onArc(event) {
    const box = strip.getBoundingClientRect();
    walk.standAt(yawFromArc(geometry, event.clientX - box.left, event.clientY - box.top));
    userMoved();
    redraw();
  }

  function paintArc() {
    const width = strip.clientWidth || canvas.clientWidth;
    if (!geometry || geometry.width !== width || geometry.wall !== walk.wall) {
      geometry = { ...arcGeometry(walk.wall, width), width };
      strip.textContent = "";
      const stroke = { fill: "none", "stroke-width": "1.5" };
      if (walk.wall) {
        const points = [];
        for (let i = -35; i <= 35; i += 1) {
          const p = arcPoint(geometry, i);
          points.push(`${p.x.toFixed(1)},${p.y.toFixed(1)}`);
        }
        line = element("polyline", { ...stroke, points: points.join(" ") });
      } else {
        line = element("ellipse", { ...stroke, cx: geometry.cx, cy: geometry.cy, rx: geometry.halfWidth, ry: geometry.radius });
      }
      square = element("rect", { width: "13", height: "13" });
      strip.append(line, square);
    }
    line.setAttribute("stroke", options.ink);
    line.setAttribute("stroke-width", keyboard ? "3" : "1.5");
    square.setAttribute("fill", options.ink);
    const at = arcPoint(geometry, walk.view().yaw);
    square.setAttribute("x", String(at.x - 6.5));
    square.setAttribute("y", String(at.y - 6.5));
  }

  function place() {
    const { yaw, pitch, distance, pan } = walk.view();
    const y = (yaw * Math.PI) / 180;
    const p = (pitch * Math.PI) / 180;
    const target = [scan.center[0] + pan[0], scan.center[1] + pan[1], scan.center[2]];
    camera.position.set(
      target[0] + Math.sin(y) * Math.cos(p) * distance,
      target[1] + Math.sin(p) * distance,
      target[2] + Math.cos(y) * Math.cos(p) * distance,
    );
    camera.lookAt(target[0], target[1], target[2]);
  }

  /** The point of the work under a screen position, relative to its centre. */
  function pointAt(clientX, clientY) {
    const box = canvas.getBoundingClientRect();
    const ray = new THREE.Raycaster();
    ray.setFromCamera(
      new THREE.Vector2(((clientX - box.left) / box.width) * 2 - 1, -((clientY - box.top) / box.height) * 2 + 1),
      camera,
    );
    const hit = ray.ray.intersectPlane(
      new THREE.Plane(new THREE.Vector3(0, 0, 1), -scan.center[2]),
      new THREE.Vector3(),
    );
    return hit ? [hit.x - scan.center[0], hit.y - scan.center[1], 0] : [0, 0, 0];
  }

  /** The opening distance for the stage as it is, clear of the controls. */
  function fit() {
    const width = Math.max(1, canvas.clientWidth);
    const height = Math.max(1, canvas.clientHeight);
    const { distance, shift } = openingFit(scan.frame, camera.fov, width, height, options.sideInset);
    if (shift) camera.setViewOffset?.(width, height, shift, 0, width, height);
    else camera.clearViewOffset?.();
    return distance;
  }

  const spread = () => {
    const [a, b] = [...pointers.values()];
    return Math.hypot(a.x - b.x, a.y - b.y);
  };

  return {
    get active() {
      return Boolean(walk);
    },
    moving: () => Boolean(walk) && (walk.moving() || draw),
    redraw,
    configure(next) {
      options = { ...options, ...next };
      document.documentElement.style.background = options.ground;
      document.body.style.background = options.ground;
      canvas.style.background = "transparent";
      build();
      // The scan stands on the page's ground with no frame around it; keyboard
      // focus is shown on the arc instead.
      canvas.style.outline = "none";
      redraw();
    },
    options: () => options,
    /** The host's colours, words or motion setting changed. */
    theme({ ground, ink, labels, reducedMotion, label, sideInset }) {
      if (!strip) return;
      const next = { ground, ink };
      if (Number.isFinite(sideInset) && sideInset !== options.sideInset) {
        next.sideInset = sideInset;
        lastSize = ""; // fit again
      }
      if (labels) next.labels = labels;
      if (typeof reducedMotion === "boolean") {
        next.reducedMotion = reducedMotion;
        walk?.setReducedMotion(reducedMotion);
      }
      if (typeof label === "string" && label.length > 0 && label.length <= 200) {
        canvas.setAttribute("aria-label", label);
      }
      this.configure(next);
    },
    /** A mesh has loaded: read the scan and stand in front of it. */
    open(mesh, { keepView }) {
      if (keepView && walk) {
        redraw();
        return;
      }
      mesh.updateMatrixWorld(true);
      const stride = Math.max(1, Math.floor((mesh.numSplats || mesh.packedSplats?.numSplats || SAMPLES) / SAMPLES));
      const points = [];
      const v = new THREE.Vector3();
      mesh.forEachSplat((index, center, _scales, _quaternion, opacity) => {
        if (index % stride !== 0 || opacity < 0.1) return;
        v.copy(center).applyMatrix4(mesh.matrixWorld);
        points.push([v.x, v.y, v.z]);
      });
      scan = analyseScan(points);
      walk = createWalk({
        wall: scan.wall,
        size: scan.size,
        homeDistance: fit(),
        reducedMotion: options.reducedMotion === true,
      });
      camera.near = Math.max(0.01, walk.home() / 200);
      camera.far = walk.home() * 200;
      geometry = undefined;
      lastSize = `${canvas.clientWidth}x${canvas.clientHeight}`;
      camera.updateProjectionMatrix();
      redraw();
    },
    arrive() {
      walk?.arrive(now());
      redraw();
    },
    /** True when a frame must be drawn now; also places the camera. */
    frame(time) {
      const size = `${canvas.clientWidth}x${canvas.clientHeight}`;
      if (size !== lastSize) {
        lastSize = size;
        walk.setHomeDistance(fit());
        geometry = undefined;
        draw = true;
      }
      const changed = walk.tick(time);
      if (!changed && !draw) return false;
      draw = false;
      place();
      paintArc();
      return true;
    },
    pointerDown(event) {
      keyboard = false;
      pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
      if (pointers.size === 2) {
        walk.release(now());
        gesture = { kind: "pinch", spread: spread() };
      } else if (pointers.size === 1) {
        gesture = { kind: "drag", x: event.clientX, y: event.clientY, travel: 0 };
        walk.dragStart(now());
      }
    },
    pointerMove(event) {
      if (!pointers.has(event.pointerId)) return;
      pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
      if (gesture?.kind === "pinch" && pointers.size === 2) {
        const next = spread();
        if (next > 0 && gesture.spread > 0) walk.zoom(gesture.spread / next, now(), { animate: false });
        gesture.spread = next;
        userMoved();
      } else if (gesture?.kind === "drag") {
        const dx = event.clientX - gesture.x;
        const dy = event.clientY - gesture.y;
        gesture.x = event.clientX;
        gesture.y = event.clientY;
        gesture.travel += Math.abs(dx) + Math.abs(dy);
        walk.drag(dx, dy, now());
        if (gesture.travel > 6) userMoved();
      }
      redraw();
    },
    pointerUp(event) {
      if (!pointers.delete(event.pointerId)) return;
      if (pointers.size > 0) return;
      if (gesture?.kind === "drag") {
        walk.release(now());
        if (gesture.travel <= 6) {
          const tap = { x: event.clientX, y: event.clientY, at: now() };
          if (lastTap && tap.at - lastTap.at < 320 && Math.hypot(tap.x - lastTap.x, tap.y - lastTap.y) < 30) {
            walk.tapTowards(pointAt(tap.x, tap.y), tap.at);
            userMoved();
            lastTap = null;
          } else lastTap = tap;
        }
      }
      gesture = null;
      redraw();
    },
    wheel(deltaY) {
      walk.zoom(Math.exp(deltaY * 0.001), now(), { animate: false });
      userMoved();
      redraw();
    },
    zoom(factor) {
      walk?.zoom(factor, now());
      userMoved();
      redraw();
    },
    reset() {
      walk?.reset(now());
      redraw();
    },
    key(name) {
      if (!walk?.key(name, now())) return false;
      keyboard = true;
      userMoved();
      const word = options.labels?.[placeWord(walk.target().yaw)];
      if (word && voice.textContent !== word) voice.textContent = word;
      redraw();
      return true;
    },
    debug: () => (walk ? { ...walk.view(), wall: walk.wall, home: walk.home(), size: scan.size, moving: walk.moving() } : null),
    said: () => voice?.textContent ?? "",
  };
}
