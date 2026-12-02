/*
 * kubus-squares.js: the kubus family's logo squares, drawn from the cell data and bursting under the pointer.
 * ES module. No dependencies, no build step.
 *
 * API
 *   await load(url?)        Fetch kubus-squares-data.json once (default: next to this file). mount() needs it;
 *                           attach() does not. A failed fetch can be retried.
 *   mount(el, options?)     Draw a word, icon or wordmark into el (its children are replaced) and attach the burst.
 *   attach(el, options?)    Attach the burst to squares already in el: server-rendered markup, or markup drawn earlier.
 *   handle.el, handle.svg   The element and its <svg>.
 *   handle.gather(opts?)    The loading state: the squares come together into the mark. Returns a Promise that
 *                           resolves when they are in place. opts.duration: milliseconds (default 800).
 *   handle.redraw()         Draw again (mount only). A cell given as a custom property is re-read on resize by itself.
 *   handle.destroy()        mount: remove the listeners, stop the frame loop, and clear what mount() drew.
 *                           attach: stop the burst and remove its listeners; the host attributes, member colour and
 *                           aria-current that attach() set stay on the element, so it keeps its look.
 *
 * The module owns its host's attributes: data-kubus-squares (set while the module drives the host), data-solid,
 * data-burst (set while a pointer or focus drives the burst), aria-current and the inline --member. The CSS selects
 * these attributes, not the class, so a framework that rewrites the class attribute (Vue's :class) does not switch
 * the word off. The class kubus-squares is set too, as an optional hook for the site's own styles.
 *
 *   render(data, options?)  The markup mount() draws, as a string, in square units. No DOM and no window: Node can
 *                           import it for the server-rendered pages and the prerender. data is the parsed data file.
 *
 * Square titles (rulings 70 to 79, replaced in part by 88 to 90). Pure: no DOM, so Node can run them in a build.
 * The classes and the seed rules are in kubus-squares.css; the seed is written by kubus-squares-seed.js.
 *   ORIENTATIONS                 ['down', 'up', 'flat'].
 *   SLOT_ORIENTATIONS            The orientations each slot allows: a, b, c (all three), x, y (down and up), and the fixed
 *                                slots down, up, flat (ruling 88).
 *   allowedOrientation(lines, o) The limits (ruling 89): flat is one word of 12 characters or fewer with its stop; up is
 *                                one line of two words or fewer and 16 characters or fewer with its stop; down has none.
 *   titleSlots(titles, options?) The slot of every square title of one site (ruling 88). titles is an ordered array of
 *                                { id, lines, pin? } in route order, then position on the page. options.fits(title, o) is
 *                                the site's own ink-fit test for up and flat. Returns { [id]: slot }.
 *   titleGeometry(lines, o, lineEm)  The box and the rooms of a title in one orientation, in em of the square font
 *                                (ruling 78). lineEm(text) is the advance width of one line in em, kerning included.
 *                                Returns { box, pt, pl, width }.
 *   titleStyle(lines, slot, lineEm)  The custom properties a wrap needs for its slot (ruling 88): --sq-box-down,
 *                                --sq-box-up and --sq-box-flat for the orientations the slot allows, --sq-pt when up is
 *                                allowed and --sq-pl when flat is. The wrap's height is the tallest of them.
 *   fnv1a(text)                  The 32-bit FNV-1a hash of the UTF-8 bytes. Not used by the slots; the build's fixture pins it.
 *
 * The header on scroll (ruling 91). The behaviour is in the module; the CSS is in kubus-squares.css.
 *   attachHeader(el, options?)   The header slides out upward after the visitor scrolls down past one header height and 24 px,
 *                                and back as soon as they scroll up 8 px. Returns { hidden, destroy() }. See the function.
 *
 * mount options
 *   kind     'word' (default), 'icon' or 'wordmark'
 *   key      the member whose square is coloured: 'kubus' (default), 'art', 'node' or 'app'
 *   cell     width of one square in CSS px, or the name of a custom property such as '--cell' (default 2.25)
 *   grid     draw the lattice lines (default: true for wordmarks)
 *   current  the site you are on: the member square is coloured and aria-current="page" is set
 *   solid    the member square is coloured all the time (footer wordmark, header mark)
 *   label    visually hidden text for screen readers (default 'kubus', or 'key.kubus')
 *   burst    attach the pointer and focus burst (default true)
 *   reach    how far the squares move at full strength, in squares (their own width), at rest (default 0.9)
 * attach options: key, current, solid, burst, reach. They set the same classes and member colour; they do not draw.
 *
 * Markup that attach() reads: an <svg viewBox> whose <path data-role="ink|dot|kubus"> children are the squares.
 * Each d is "M x y L x y L x y L x y Z" with the corners top-left, top-right, bottom-right, bottom-left. A path with
 * no data-role is the lattice and does not move.
 *
 * The burst. Every square leaves along its own outward direction (away from the word's middle), along the lattice's
 * own directions, and overshoots a little, as the logo's squares come apart. While a pointer or a finger is over the
 * word, the pointer sets how far each square goes: full strength at the point, falling with distance, and still about
 * 35% of full strength at the far end of the word (TUNE.floor). The burst follows the pointer as it moves, and when the pointer
 * leaves, every square comes home. A tap bursts from the tap point and comes home after a short hold. Keyboard focus
 * (:focus-visible) bursts every square at full strength. The motion setting does not change it. Nothing runs while the
 * word is idle: the frame loop starts on a pointer or focus change and stops as soon as every square is at rest.
 *
 * Touch: the word sets touch-action: pan-y. A vertical swipe that starts on a word scrolls the page (the browser sends
 * pointercancel, and the burst comes home); a horizontal drag bursts the word from the finger; a tap bursts and holds.
 */

const DEFAULT_CELL = 2.25;
const DEFAULT_REACH = 0.9;   // squares moved at full strength, in squares
const MEMBERS = ['kubus', 'art', 'node', 'app'];
const TABLE = { word: 'words', icon: 'icons', wordmark: 'wordmarks' };

const TUNE = {
  sigma: 2.2,        // falloff radius around the pointer, in squares
  floor: 0.35,       // the far end of the word still moves this share of full strength (never zero)
  omega: 17,         // spring frequency, rad/s
  zeta: 0.42,        // damping ratio below 1: squares overshoot a little, which keeps the burst alive
  hold: 0.42,        // seconds a tap keeps its burst before the squares come home
  scatter: 3,        // loading: how far (in squares) a square starts from its place
  gather: 0.8,       // loading: seconds for one square to come together
  gatherDelay: 0.35, // loading: the latest start, in seconds, among the squares
  edge: 8,           // px around the word that still counts as touching it (the touch target)
};

let store = null;
let loading = null;
const live = new WeakMap();

const frac = (v) => v - Math.floor(v);
const fmt = (n) => String(Math.round(n * 10000) / 10000);

/** Fetch the cell data once. Resolves to the data. */
export function load(url) {
  if (store) return Promise.resolve(store);
  if (!loading) {
    const src = url || new URL('./kubus-squares-data.json', import.meta.url);
    loading = fetch(src)
      .then((r) => {
        if (!r.ok) throw new Error(`kubus-squares: ${r.status} for ${src}`);
        return r.json();
      })
      .then((json) => (store = json))
      .catch((e) => {
        loading = null;   // a failed fetch is not cached: the next load() tries again
        throw e;
      });
  }
  return loading;
}

/** Draw a word, icon or wordmark into el and attach the burst. Call load() first. */
export function mount(el, options = {}) {
  if (!(el instanceof Element)) throw new TypeError('kubus-squares: mount() needs an element');
  if (!store) throw new Error('kubus-squares: await load() before mount()');
  const o = { kind: 'word', key: 'kubus', cell: DEFAULT_CELL, burst: true, ...options };
  if (!TABLE[o.kind]) throw new Error(`kubus-squares: unknown kind "${o.kind}"`);
  if (!MEMBERS.includes(o.key)) throw new Error(`kubus-squares: unknown member "${o.key}"`);
  release(el);
  const s = { el, o, mounted: true, cell: 0, svg: null, burst: null, ro: null };
  s.burst = makeBurst(el, o.burst !== false, o.reach ?? DEFAULT_REACH);
  paint(s);
  if (typeof o.cell === 'string' && typeof ResizeObserver !== 'undefined') {
    // The cell is a custom property that a media query can change. The element's own size only follows the svg
    // painted with the old cell, so the viewport is watched too: a viewport change repaints when the cell differs.
    s.ro = new ResizeObserver(() => {
      if (Math.abs(resolveCell(el, o.cell) - s.cell) > 1e-3) paint(s);
    });
    s.ro.observe(el);
    s.ro.observe(document.documentElement);
  }
  live.set(el, s);
  return handleFor(s);
}

/** Attach the burst to squares already in el (server-rendered or drawn earlier). Needs no data. */
export function attach(el, options = {}) {
  if (!(el instanceof Element)) throw new TypeError('kubus-squares: attach() needs an element');
  const o = { burst: true, reach: DEFAULT_REACH, ...options };
  release(el);
  const s = { el, o, mounted: false, cell: 0, svg: el.querySelector('svg'), burst: null, ro: null };
  setHost(el, true);
  if (o.key) el.style.setProperty('--member', `var(--k-member-${o.key})`);
  if (o.solid !== undefined) el.toggleAttribute('data-solid', !!o.solid);
  if (o.current) el.setAttribute('aria-current', 'page');
  s.burst = makeBurst(el, o.burst !== false, o.reach ?? DEFAULT_REACH);
  s.burst.bind(s.svg);
  live.set(el, s);
  return handleFor(s);
}

/* ---- drawing ---- */

function resolveCell(el, cell) {
  if (typeof cell === 'number') return cell;
  if (typeof cell === 'string' && el.isConnected) {
    const v = parseFloat(getComputedStyle(el).getPropertyValue(cell));
    if (Number.isFinite(v) && v > 0) return v;
  }
  return DEFAULT_CELL;
}

/**
 * The markup of a word, icon or wordmark, as a string (what mount() draws, without the label). Pure: no DOM and no
 * window, so Node can import it for the server-rendered pages and the prerender.
 *   data     the parsed kubus-squares-data.json
 *   cell     the name of a custom property ('--cell', '--mark-cell', '--wordmark-cell' or '--loader-cell'): the svg is
 *            sized by calc(var(--cell) * W), so the site's own properties size it at every width; or a number of CSS px
 * The drawing is in square units: one unit is one square's width, and a row is 1.1547 units (the unit ratio of the
 * data). The viewBox is in those units, so attach() reads the output unchanged.
 */
export function render(data, options = {}) {
  const o = { kind: 'word', key: 'kubus', cell: DEFAULT_CELL, ...options };
  if (!TABLE[o.kind]) throw new Error(`kubus-squares: unknown kind "${o.kind}"`);
  if (!MEMBERS.includes(o.key)) throw new Error(`kubus-squares: unknown member "${o.key}"`);
  if (typeof o.cell === 'string' && !o.cell.startsWith('--')) {
    throw new Error(`kubus-squares: cell "${o.cell}" is not a custom property`);
  }
  const cells = data[TABLE[o.kind]][o.key];
  const grid = o.grid ?? o.kind === 'wordmark';
  const { w, shear, h } = data.unit;
  const sh = shear / w;     // a column sits this far lower than the one before (0.5774 squares)
  const hh = h / w;         // a row is this tall (1.1547 squares)
  let cols = 0;
  let rows = 0;
  for (const cl of cells) {
    cols = Math.max(cols, cl[0] + 1);
    rows = Math.max(rows, cl[1] + 1);
  }
  const W = cols;
  const H = cols * sh + rows * hh;
  const size = typeof o.cell === 'number'
    ? `width:${fmt(W * o.cell)}px;height:${fmt(H * o.cell)}px`
    : `width:calc(var(${o.cell}) * ${fmt(W)});height:calc(var(${o.cell}) * ${fmt(H)})`;
  let out = `<svg class="kubus-squares__svg" viewBox="0 0 ${fmt(W)} ${fmt(H)}" style="${size}" aria-hidden="true">`;
  if (grid) {
    let d = '';
    for (let c = -1; c <= cols + 1; c++) d += `M${fmt(c)} ${fmt(c * sh - hh)}V${fmt(c * sh + (rows + 1) * hh)}`;
    for (let r = -1; r <= rows + 1; r++) d += `M${fmt(-1)} ${fmt(-sh + r * hh)}L${fmt(cols + 1)} ${fmt((cols + 1) * sh + r * hh)}`;
    for (let c = -1; c <= cols; c++) {
      for (let r = -1; r <= rows; r++) d += `M${fmt(c)} ${fmt(c * sh + (r + 1) * hh)}L${fmt(c + 1)} ${fmt((c + 1) * sh + r * hh)}`;
    }
    out += `<path class="kubus-squares__lattice" d="${d}"/>`;
  }
  for (const [c, r, role, letter] of cells) {
    const x = c;
    const y = c * sh + r * hh;
    out += `<path data-role="${role}" data-letter="${letter}" d="M${fmt(x)} ${fmt(y)}L${fmt(x + 1)} ${fmt(y + sh)}L${fmt(x + 1)} ${fmt(y + sh + hh)}L${fmt(x)} ${fmt(y + hh)}Z"/>`;
  }
  return out + '</svg>';
}

// The host's state: the attribute data-kubus-squares (which the CSS selects), and the class as an optional hook.
function setHost(el, on) {
  el.toggleAttribute('data-kubus-squares', on);
  el.classList.toggle('kubus-squares', on);
}

function paint(s) {
  const { el, o } = s;
  s.cell = resolveCell(el, o.cell);
  const label = document.createElement('span');
  label.className = 'kubus-squares__label';
  label.textContent = o.label ?? (o.key === 'kubus' ? 'kubus' : `${o.key}.kubus`);
  setHost(el, true);
  el.toggleAttribute('data-solid', !!o.solid);
  el.style.setProperty('--member', `var(--k-member-${o.key})`);
  if (o.current) el.setAttribute('aria-current', 'page');
  el.replaceChildren(label);
  el.insertAdjacentHTML('beforeend', render(store, { kind: o.kind, key: o.key, cell: o.cell, grid: o.grid }));
  s.svg = el.querySelector(':scope > svg.kubus-squares__svg');
  s.burst.bind(s.svg);
}

/* ---- the burst ---- */

function makeBurst(host, active, reach) {
  let svg = null;
  let n = 0;
  let unit = 1;
  let W = 1;
  let H = 1;
  let els = [];
  let cand = new Float64Array(0);      // the six unit vectors of the grid's directions, flat [x, y, x, y, ...]
  let cx = new Float64Array(0);        // centre of each square, in the svg's user units
  let cy = new Float64Array(0);
  let x = new Float64Array(0);         // displayed offset of each square
  let y = new Float64Array(0);
  let vx = new Float64Array(0);
  let vy = new Float64Array(0);
  let tx = new Float64Array(0);        // target offset of each square
  let ty = new Float64Array(0);
  let kf = new Float64Array(0);        // per-square stiffness factor: squares do not all arrive together
  let theta = new Float64Array(0);     // direction for a square at the word's middle
  let outward = new Float64Array(0);   // unit vector from the word's middle to each square, flat [x, y, ...]
  let dirOut = new Float64Array(0);    // each square's lattice direction along its outward vector, flat [x, y, ...]
  let wrote = new Uint8Array(0);

  let pointer = null;                  // [clientX, clientY] while a mouse, pen or finger drives the burst
  let hovering = false;                // a mouse or pen is over the word
  let releaseAt = 0;                   // a tap keeps its burst until this time
  let focusOn = false;
  let dirty = false;
  let raf = 0;
  let last = 0;
  let gathering = null;

  const now = () => performance.now() / 1000;

  function stop() {
    if (raf) cancelAnimationFrame(raf);
    raf = 0;
    last = 0;
  }

  function kick() {
    if (!raf && svg && host.isConnected) raf = requestAnimationFrame(frame);
  }

  // The host carries data-burst while a pointer or focus drives the burst, so the member square takes its colour
  // the same way for a mouse, a finger and the keyboard.
  function syncState() {
    host.toggleAttribute('data-burst', !!pointer || focusOn);
  }

  function setPointer(c) {
    pointer = c;
    syncState();
    dirty = true;
    kick();
  }

  // The pointer in the svg's user units, computed from its client position each time: a repaint at a new cell size
  // (a resize) keeps the burst on the pointer.
  function userPoint(c) {
    if (!svg) return null;
    const m = svg.getScreenCTM();
    if (!m) return null;
    const p = new DOMPoint(c[0], c[1]).matrixTransform(m.inverse());
    return [p.x, p.y];
  }

  function writeSquare(i) {
    const el = els[i];
    if (x[i] === 0 && y[i] === 0) {
      if (wrote[i]) {
        el.style.transform = '';
        wrote[i] = 0;
      }
    } else {
      el.style.transform = `translate(${x[i].toFixed(3)}px, ${y[i].toFixed(3)}px)`;
      wrote[i] = 1;
    }
  }

  function bind(next) {
    stop();
    if (gathering) {
      const g = gathering;
      gathering = null;
      g.resolve();
    }
    svg = next;
    syncState();
    dirty = false;
    els = svg ? Array.from(svg.querySelectorAll('path[data-role]')) : [];
    n = els.length;
    x = new Float64Array(n); y = new Float64Array(n);
    vx = new Float64Array(n); vy = new Float64Array(n);
    tx = new Float64Array(n); ty = new Float64Array(n);
    kf = new Float64Array(n); theta = new Float64Array(n);
    wrote = new Uint8Array(n);
    cx = new Float64Array(n); cy = new Float64Array(n);
    cand = new Float64Array(0);
    if (!svg || n === 0) return;

    const corners = els.map((p) => {
      const v = (p.getAttribute('d') || '').match(/-?\d*\.?\d+(?:e[-+]?\d+)?/gi).map(Number);
      return v;
    });
    for (let i = 0; i < n; i++) {
      const v = corners[i];
      cx[i] = (v[0] + v[2] + v[4] + v[6]) / 4;
      cy[i] = (v[1] + v[3] + v[5] + v[7]) / 4;
      theta[i] = 2 * Math.PI * frac(Math.sin((i + 1) * 78.233) * 43758.5453);
      kf[i] = 0.88 + 0.24 * frac(Math.sin((i + 1) * 12.9898) * 43758.5453);
    }
    // The lattice from the first square: e1 along a row of cells, e2 down a column.
    // The logo's grid has exactly three line directions (30, 90 and 150 degrees): along a row (e1), down a column (e2),
    // and the third slant (e1 - e2). A square leaves along one of their six signed directions, and nothing else.
    const p0 = corners[0];
    const e1x = p0[2] - p0[0];
    const e1y = p0[3] - p0[1];
    const e2x = p0[6] - p0[0];
    const e2y = p0[7] - p0[1];
    unit = Math.abs(e1x) || Math.hypot(e1x, e1y);
    const e3x = e1x - e2x;
    const e3y = e1y - e2y;
    const list = [];
    for (const [ux, uy] of [[e1x, e1y], [e2x, e2y], [e3x, e3y]]) {
      const len = Math.hypot(ux, uy);
      list.push(ux / len, uy / len, -ux / len, -uy / len);
    }
    cand = Float64Array.from(list);
    const vb = svg.viewBox && svg.viewBox.baseVal;
    W = vb && vb.width ? vb.width : 1;
    H = vb && vb.height ? vb.height : 1;
    outward = new Float64Array(2 * n);
    for (let i = 0; i < n; i++) {
      const ox = cx[i] - W / 2;
      const oy = cy[i] - H / 2;
      const d = Math.hypot(ox, oy);
      if (d < 1e-6) {
        outward[2 * i] = Math.cos(theta[i]);
        outward[2 * i + 1] = Math.sin(theta[i]);
      } else {
        outward[2 * i] = ox / d;
        outward[2 * i + 1] = oy / d;
      }
    }
    // Every square leaves along the lattice direction nearest its own outward vector.
    dirOut = new Float64Array(2 * n);
    for (let i = 0; i < n; i++) {
      const [bx, by] = snapDir(outward[2 * i], outward[2 * i + 1]);
      dirOut[2 * i] = bx;
      dirOut[2 * i + 1] = by;
    }
    // A pointer or focus active before a repaint (a resize) carries on with the new drawing.
    if (pointer || focusOn || releaseAt) {
      dirty = true;
      kick();
    }
  }

  function clientOf(e) {
    return [e.clientX, e.clientY];
  }

  function inside(e) {
    const r = host.getBoundingClientRect();
    const pad = TUNE.edge;
    return e.clientX >= r.left - pad && e.clientX <= r.right + pad && e.clientY >= r.top - pad && e.clientY <= r.bottom + pad;
  }

  // The lattice direction nearest to the unit vector (ux, uy): always exactly one of the lattice's own directions.
  function snapDir(ux, uy) {
    let best = -2;
    let bx = 1;
    let by = 0;
    for (let j = 0; j < cand.length; j += 2) {
      const dot = ux * cand[j] + uy * cand[j + 1];
      if (dot > best) {
        best = dot;
        bx = cand[j];
        by = cand[j + 1];
      }
    }
    return [bx, by];
  }

  // The pointer sets how far each square goes; the square's own outward direction sets where it goes. Full strength at
  // the pointer, falling with distance to TUNE.floor of full strength at the far end of the word, never zero. The
  // target is continuous in the pointer position, and the springs smooth the motion as it moves.
  function aim(px, py) {
    const sigma = TUNE.sigma * unit;
    const s2 = 2 * sigma * sigma;
    const amp = reach * unit;
    for (let i = 0; i < n; i++) {
      const ox = cx[i] - px;
      const oy = cy[i] - py;
      const m = amp * (TUNE.floor + (1 - TUNE.floor) * Math.exp(-(ox * ox + oy * oy) / s2));
      tx[i] = dirOut[2 * i] * m;
      ty[i] = dirOut[2 * i + 1] * m;
    }
  }

  // Keyboard focus has no point: every square bursts at full strength along its own outward direction.
  function aimAll() {
    const amp = reach * unit;
    for (let i = 0; i < n; i++) {
      tx[i] = dirOut[2 * i] * amp;
      ty[i] = dirOut[2 * i + 1] * amp;
    }
  }

  function retarget() {
    const p = pointer ? userPoint(pointer) : null;
    if (p) aim(p[0], p[1]);
    else if (focusOn) aimAll();
    else {
      tx.fill(0);
      ty.fill(0);
    }
  }

  // One spring step for every square. Returns true while any square is still moving.
  function integrate(dt) {
    const steps = Math.max(1, Math.ceil(dt * 120));
    const h = dt / steps;
    let busy = false;
    for (let i = 0; i < n; i++) {
      const k = TUNE.omega * TUNE.omega * kf[i];
      const c = 2 * TUNE.zeta * Math.sqrt(k);
      let X = x[i];
      let Y = y[i];
      let VX = vx[i];
      let VY = vy[i];
      for (let s = 0; s < steps; s++) {
        VX += (k * (tx[i] - X) - c * VX) * h;
        X += VX * h;
        VY += (k * (ty[i] - Y) - c * VY) * h;
        Y += VY * h;
      }
      // at rest once within 0.01 px (invisible at any screen density) and nearly still: then exactly on the target
      if (Math.abs(tx[i] - X) + Math.abs(ty[i] - Y) < 0.01 && Math.abs(VX) + Math.abs(VY) < 0.05) {
        X = tx[i];
        Y = ty[i];
        VX = 0;
        VY = 0;
      } else {
        busy = true;
      }
      x[i] = X;
      y[i] = Y;
      vx[i] = VX;
      vy[i] = VY;
      writeSquare(i);
    }
    return busy;
  }

  // Loading: each square starts out in a lattice direction from the middle, invisible, and comes to its place.
  function drawGather(i, X, Y, e) {
    const el = els[i];
    el.style.transform = X === 0 && Y === 0 ? '' : `translate(${X.toFixed(3)}px, ${Y.toFixed(3)}px)`;
    el.style.opacity = e >= 1 ? '' : e.toFixed(3);
  }

  function gatherStep(time) {
    const g = gathering;
    if (g.t0 === null) g.t0 = time;
    const elapsed = time - g.t0;
    let busy = false;
    for (let i = 0; i < n; i++) {
      const q = Math.min(1, Math.max(0, (elapsed - g.dl[i]) / g.dur));
      const e = 1 - Math.pow(1 - q, 3);
      drawGather(i, g.sx[i] * (1 - e), g.sy[i] * (1 - e), e);
      if (q < 1) busy = true;
    }
    if (!busy) {
      gathering = null;
      for (let i = 0; i < n; i++) {
        x[i] = 0;
        y[i] = 0;
        vx[i] = 0;
        vy[i] = 0;
        writeSquare(i);
        els[i].style.opacity = '';
      }
      dirty = true;
      g.resolve();
    }
  }

  function frame(t) {
    raf = 0;
    if (!svg || !host.isConnected) {
      last = 0;
      return;
    }
    const time = t / 1000;
    const dt = last ? Math.min(1 / 30, Math.max(0, time - last)) : 1 / 60;
    last = time;
    if (gathering) {
      gatherStep(time);
      if (gathering) {
        raf = requestAnimationFrame(frame);
        return;
      }
    }
    if (releaseAt && time >= releaseAt) {
      releaseAt = 0;
      pointer = null;
      syncState();
      dirty = true;
    }
    if (dirty) {
      dirty = false;
      retarget();
    }
    const busy = integrate(dt);
    if (busy || releaseAt) raf = requestAnimationFrame(frame);
    else last = 0;
  }

  // Pointer and focus handlers. Each one only changes the state and wakes the loop.
  function onEnter(e) {
    if (e.pointerType === 'touch') return;
    hovering = true;
    host.addEventListener('pointermove', onMove);
    setPointer(clientOf(e));
  }

  function onMove(e) {
    setPointer(inside(e) ? clientOf(e) : null);
  }

  function onLeave(e) {
    if (e.pointerType === 'touch') return;   // a finger leaves through pointerup, which sets the tap hold
    hovering = false;
    host.removeEventListener('pointermove', onMove);
    setPointer(null);
  }

  function onDown(e) {
    releaseAt = 0;
    host.addEventListener('pointermove', onMove);
    setPointer(clientOf(e));
  }

  function onUp(e) {
    if (e.pointerType === 'mouse' || hovering) return;
    host.removeEventListener('pointermove', onMove);
    releaseAt = now() + TUNE.hold;
    kick();
  }

  function onCancel() {
    releaseAt = 0;
    if (!hovering) host.removeEventListener('pointermove', onMove);
    setPointer(null);
  }

  function onFocusIn() {
    let visible = true;
    try {
      visible = host.matches(':focus-visible');
    } catch (_) {
      visible = true;
    }
    if (!visible) return;
    focusOn = true;
    syncState();
    dirty = true;
    kick();
  }

  function onFocusOut() {
    if (!focusOn) return;
    focusOn = false;
    syncState();
    dirty = true;
    kick();
  }

  if (active) {
    host.addEventListener('pointerenter', onEnter);
    host.addEventListener('pointerleave', onLeave);
    host.addEventListener('pointerdown', onDown);
    host.addEventListener('pointerup', onUp);
    host.addEventListener('pointercancel', onCancel);
    host.addEventListener('focusin', onFocusIn);
    host.addEventListener('focusout', onFocusOut);
  }

  function gather(opts = {}) {
    if (!svg || n === 0) return Promise.resolve();
    let resolveFn = () => {};
    const done = new Promise((r) => {
      resolveFn = r;
    });
    if (gathering) {
      const prev = gathering;
      gathering = null;
      prev.resolve();
    }
    const dur = opts.duration != null ? opts.duration / 1000 : TUNE.gather;   // opts.duration in ms
    const sx = new Float64Array(n);
    const sy = new Float64Array(n);
    const dl = new Float64Array(n);
    for (let i = 0; i < n; i++) {
      sx[i] = dirOut[2 * i] * TUNE.scatter * unit;
      sy[i] = dirOut[2 * i + 1] * TUNE.scatter * unit;
      dl[i] = TUNE.gatherDelay * frac(Math.sin((i + 7) * 39.346) * 43758.5453);
    }
    gathering = { t0: null, dur, sx, sy, dl, resolve: resolveFn };
    for (let i = 0; i < n; i++) drawGather(i, sx[i], sy[i], 0);
    kick();
    return done;
  }

  function destroy() {
    if (active) {
      host.removeEventListener('pointerenter', onEnter);
      host.removeEventListener('pointerleave', onLeave);
      host.removeEventListener('pointerdown', onDown);
      host.removeEventListener('pointerup', onUp);
      host.removeEventListener('pointercancel', onCancel);
      host.removeEventListener('focusin', onFocusIn);
      host.removeEventListener('focusout', onFocusOut);
      host.removeEventListener('pointermove', onMove);
    }
    stop();
    if (gathering) {
      const g = gathering;
      gathering = null;
      g.resolve();
    }
    for (let i = 0; i < n; i++) {
      els[i].style.transform = '';
      els[i].style.opacity = '';
    }
    svg = null;
    n = 0;
    pointer = null;
    focusOn = false;
    host.removeAttribute('data-burst');
  }

  return { bind, gather, destroy };
}

/* ---- handles ---- */

function handleFor(s) {
  return {
    el: s.el,
    get svg() {
      return s.svg;
    },
    gather: (opts) => s.burst.gather(opts),
    redraw: () => {
      if (s.mounted && live.get(s.el) === s) paint(s);
    },
    destroy: () => destroyState(s),
  };
}

function release(el) {
  const s = live.get(el);
  if (s) destroyState(s);
}

function destroyState(s) {
  // A state that is no longer the element's live one was torn down when a later mount() or attach() replaced it,
  // so there is nothing left to undo, and it must not touch the newer drawing.
  if (live.get(s.el) !== s) return;
  live.delete(s.el);
  if (s.ro) s.ro.disconnect();
  s.burst.destroy();
  if (s.mounted) {
    const el = s.el;
    el.replaceChildren();
    setHost(el, false);
    el.removeAttribute('data-solid');
    el.style.removeProperty('--member');
    if (s.o.current) el.removeAttribute('aria-current');
  }
}
/* ---- square titles: slots, limits and room (rulings 70 to 79, 88 to 90) ---- */

export const ORIENTATIONS = ['down', 'up', 'flat'];

/**
 * The slots of a square title (ruling 88). A slot is the set of orientations a title may take. The visit's seed, on
 * <html data-kubus-seed>, picks one of them in kubus-squares.css:
 *   a, b, c          all three. With seed s, slots a, b, c (numbered 0, 1, 2) take orientation (slot + s) mod 3 of
 *                    down, up, flat. So each seed shows all three orientations, and titles in a rotation differ.
 *   x, y             down and up only (ruling 89). With seed s, x takes s mod 2 and y takes (s + 1) mod 2 of down, up.
 *   down, up, flat   fixed: a pinned title (ruling 89 pins a title to down by name).
 */
export const SLOT_ORIENTATIONS = Object.freeze({
  a: ['down', 'up', 'flat'],
  b: ['down', 'up', 'flat'],
  c: ['down', 'up', 'flat'],
  x: ['down', 'up'],
  y: ['down', 'up'],
  down: ['down'],
  up: ['up'],
  flat: ['flat'],
});

const T30 = Math.tan(Math.PI / 6);     // 0.57735
const C30 = Math.cos(Math.PI / 6);     // 0.86603
const PLAIN_BOX = 1.08;                // a line with no accented capital: 9 rows of 0.12 em (contract 4.3)
const ACCENT_BOX = 1.32;               // a line with an accented capital: 11 rows
const ROW_GAP = 0.12;                  // one empty row between lines: the pitch is 1.20 em (1.44 with accents)
const ACCENTED = new Set('ČŠŽĆĐÄÖÜÀÈÉÌÒÙ');
const MAX_FLAT_CHARS = 12;             // ruling 89: flat is one word of at most 12 characters with its stop
const MAX_UP_CHARS = 16;               // ruling 89: up is one line of at most two words and 16 characters with its stop
const MAX_UP_WORDS = 2;

/** FNV-1a, 32 bit, over the UTF-8 bytes of text. Not used by the slots; the build's fixture pins it. */
export function fnv1a(text) {
  const bytes = new TextEncoder().encode(String(text));
  let h = 0x811c9dc5;
  for (const b of bytes) h = Math.imul(h ^ b, 0x01000193) >>> 0;
  return h >>> 0;
}

/**
 * Ruling 89, the limits. down is always allowed. flat: one line of one word of 12 characters or fewer. up: one line
 * of two words or fewer and 16 characters or fewer. The characters count the stop the title draws: a line that does not
 * end in a full stop is counted with the one square of its stop. Pass the lines as they are set.
 */
export function allowedOrientation(lines, orientation) {
  if (!ORIENTATIONS.includes(orientation)) {
    throw new Error(`kubus-squares: unknown orientation "${orientation}"`);
  }
  if (orientation === 'down') return true;
  if (!Array.isArray(lines) || lines.length !== 1) return false;
  const text = String(lines[0]).trim();
  if (text === '') return false;
  const words = text.split(/\s+/).length;
  const chars = Array.from(text).length + (text.endsWith('.') ? 0 : 1);
  if (orientation === 'flat') return words === 1 && chars <= MAX_FLAT_CHARS;
  return words <= MAX_UP_WORDS && chars <= MAX_UP_CHARS;
}

/**
 * Ruling 78: the box of one title in one orientation, in em of the square font. lineEm(text) gives the advance width
 * of one line in em, kerning included. The arithmetic is that of tools/build_title_orientations.py, geometry().
 *   box    the wrap's height for this orientation (up includes its top room)
 *   pt     the top room, for up (the mirror rises to the right); 0 for the others
 *   pl     the left room, for flat (the floor's lower corner); 0 for the others
 *   width  the rendered width of the box
 */
export function titleGeometry(lines, orientation, lineEm) {
  if (!ORIENTATIONS.includes(orientation)) throw new Error(`kubus-squares: unknown orientation "${orientation}"`);
  if (!Array.isArray(lines) || lines.length === 0) throw new Error('kubus-squares: titleGeometry needs at least one line');
  if (typeof lineEm !== 'function') throw new TypeError('kubus-squares: titleGeometry needs lineEm(text)');
  const boxes = [];
  let top = 0;
  for (const text of lines) {
    const accented = Array.from(String(text)).some((c) => ACCENTED.has(c));
    const bottom = top + (accented ? ACCENT_BOX : PLAIN_BOX);
    boxes.push({ top, bottom, width: lineEm(String(text)) });
    top = bottom + ROW_GAP;
  }
  const wmax = Math.max(...boxes.map((b) => b.width));
  const extent = (fn) => {
    let x0 = Infinity;
    let x1 = -Infinity;
    let y0 = Infinity;
    let y1 = -Infinity;
    for (const b of boxes) {
      for (const [x, y] of [[0, b.top], [b.width, b.top], [0, b.bottom], [b.width, b.bottom]]) {
        const [X, Y] = fn(x, y);
        x0 = Math.min(x0, X);
        x1 = Math.max(x1, X);
        y0 = Math.min(y0, Y);
        y1 = Math.max(y1, Y);
      }
    }
    return { x0, x1, y0, y1 };
  };
  const down = extent((x, y) => [x, y + T30 * x]);
  const up = extent((x, y) => [x, y - T30 * x]);
  const flat = extent((x, y) => [x - C30 * y, T30 * x + 0.5 * y]);
  const pt = -Math.min(0, up.y0);
  const pl = -Math.min(0, flat.x0);
  const rendered = {
    down: { w: wmax, h: down.y1 },
    up: { w: wmax, h: up.y1 + pt },
    flat: { w: flat.x1 - flat.x0, h: flat.y1 - flat.y0 },
  };
  return {
    box: rendered[orientation].h,
    pt: orientation === 'up' ? pt : 0,
    pl: orientation === 'flat' ? pl : 0,
    width: rendered[orientation].w,
  };
}

/**
 * Ruling 88: the slot of every square title of one site. Limits first (ruling 89, and options.fits for the site's own
 * ink test). A title that may take up and flat gets a slot of a, b, c in rotation down the list (the list is route order,
 * then position on the page, so neighbours differ). A title that may take up but not flat gets x or y in rotation. Any
 * other title is down. A pinned title (pin: 'down', 'up' or 'flat') keeps that orientation if its slot allows it, else
 * down, and does not move the rotation. Returns { [id]: slot }, in the order given.
 */
export function titleSlots(titles, options = {}) {
  if (!Array.isArray(titles)) throw new TypeError('kubus-squares: titleSlots needs an array of titles');
  const fits = typeof options.fits === 'function' ? options.fits : () => true;
  const out = {};
  let three = 0;
  let two = 0;
  for (const t of titles) {
    if (!t || typeof t.id !== 'string' || !t.id) throw new TypeError('kubus-squares: every title needs an id');
    if (!Array.isArray(t.lines) || t.lines.length === 0) throw new TypeError(`kubus-squares: title "${t.id}" needs lines`);
    if (Object.prototype.hasOwnProperty.call(out, t.id)) throw new Error(`kubus-squares: duplicate title id "${t.id}"`);
    if (t.pin !== undefined) {
      if (!ORIENTATIONS.includes(t.pin)) throw new Error(`kubus-squares: title "${t.id}" pins an unknown orientation`);
      out[t.id] = t.pin === 'down' || (allowedOrientation(t.lines, t.pin) && fits(t, t.pin)) ? t.pin : 'down';
      continue;
    }
    const up = allowedOrientation(t.lines, 'up') && fits(t, 'up');
    const flat = allowedOrientation(t.lines, 'flat') && fits(t, 'flat');
    if (up && flat) out[t.id] = ['a', 'b', 'c'][three++ % 3];
    else if (up) out[t.id] = ['x', 'y'][two++ % 2];
    else out[t.id] = 'down';
  }
  return out;
}

/**
 * Ruling 88: the custom properties a wrap needs for its slot, as numbers in em of the square font. Only the
 * orientations the slot allows are set, so the wrap's height (the tallest of --sq-box-down, --sq-box-up and
 * --sq-box-flat) is the box of its own allowed orientations, the same on every seed. Set them inline on the wrap, with
 * the size --sq in px.
 */
export function titleStyle(lines, slot, lineEm) {
  if (!Object.prototype.hasOwnProperty.call(SLOT_ORIENTATIONS, slot)) {
    throw new Error(`kubus-squares: unknown slot "${slot}"`);
  }
  const style = {};
  for (const o of SLOT_ORIENTATIONS[slot]) {
    const g = titleGeometry(lines, o, lineEm);
    style[`--sq-box-${o}`] = g.box;
    if (o === 'up') style['--sq-pt'] = g.pt;
    if (o === 'flat') style['--sq-pl'] = g.pl;
  }
  return style;
}

/* ---- the header on scroll (ruling 91) ----
   attachHeader() is the whole behaviour. The header slides out upward once the visitor has scrolled down past one header
   height and 24 px, and slides back as soon as they scroll up 8 px. The state is the data-hidden attribute on the header,
   which kubus-squares.css draws (transform only: 280 ms out, 220 ms in, one ease-out). The header never hides:
     - while focus is inside it (and focus entering it shows it),
     - while the index is open (options.isOpen() returns true, or the header has data-open),
     - while a square mark in it is hovered or pressed (options.keep overrides the selector),
     - at the top of the page.
   The page never moves: the header is fixed. One passive scroll listener; the work runs in an animation frame. Without
   this script the header stays visible. The motion setting does not change it (the owner's standing decision). */

const HEADER_SLACK = 24;   // px past one header height before the header may hide
const HEADER_RETURN = 8;   // px scrolled up that bring it back

/**
 * Attach the header-on-scroll behaviour to a header element (the element that carries data-kubus-header).
 * options: isOpen() -> boolean (the index is open); keep: a CSS selector that keeps the header shown while it is hovered
 * or pressed (default: the square marks in the header). Returns { get hidden(), destroy() }.
 */
export function attachHeader(header, options = {}) {
  if (!header || typeof header.setAttribute !== 'function') {
    throw new TypeError('kubus-squares: attachHeader needs the header element');
  }
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    throw new Error('kubus-squares: attachHeader needs a browser');
  }
  const isOpen = typeof options.isOpen === 'function' ? options.isOpen : () => false;
  const keep = typeof options.keep === 'string' ? options.keep : '[data-kubus-squares]:hover, [data-kubus-squares]:active';
  const scrollY = () => Math.max(0, window.scrollY || document.documentElement.scrollTop || 0);
  const keepShown = () =>
    isOpen() ||
    header.hasAttribute('data-open') ||
    header.contains(document.activeElement) ||
    header.querySelector(keep) !== null;
  let hidden = false;
  let live = true;
  let frame = 0;
  let lastY = scrollY();
  let upRun = 0;

  const paint = () => {
    if (hidden) header.setAttribute('data-hidden', '');
    else header.removeAttribute('data-hidden');
  };
  const update = () => {
    frame = 0;
    if (!live) return;
    const y = scrollY();
    const dy = y - lastY;
    lastY = y;
    if (y <= 0) {
      hidden = false;
      upRun = 0;
    } else if (dy > 0) {
      upRun = 0;
      if (y > header.offsetHeight + HEADER_SLACK) hidden = true;
    } else if (dy < 0) {
      upRun -= dy;
      if (upRun >= HEADER_RETURN) hidden = false;
    }
    if (keepShown()) hidden = false;
    paint();
  };
  const schedule = () => {
    if (frame === 0 && live) frame = requestAnimationFrame(update);
  };
  const onFocusIn = () => {
    hidden = false;
    paint();
  };

  window.addEventListener('scroll', schedule, { passive: true });
  header.addEventListener('focusin', onFocusIn);
  paint();
  return {
    get hidden() {
      return hidden;
    },
    destroy() {
      live = false;
      window.removeEventListener('scroll', schedule);
      header.removeEventListener('focusin', onFocusIn);
      if (frame) cancelAnimationFrame(frame);
      frame = 0;
      header.removeAttribute('data-hidden');
    },
  };
}
