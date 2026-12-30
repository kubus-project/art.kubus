// Match the art site's publicMapStyle. One image per name in the current
// style keeps MapLibre responsible for projection, rank and collisions.
const sizes = new Map([
  ['place_city', 1],
  ['place_city_major', 1.12], ['place_capital', 1.2],
]);
const paper = {
  light: { ground: '#f4f5f2', ink: '#38484b' },
  dark: { ground: '#11181b', ink: '#d4dddc' },
};
const font = '18px "kubus squares", "Sofia Sans", sans-serif';
const slope = Math.tan(Math.PI / 6);
const limit = 84;
// Cities only. In a single Central European viewport the provider can supply
// hundreds of *village* names, most outside the visible map.
const trimAfterBytes = 8 * 1024 * 1024;
// Longer than the pause between load and the app's opening flight.
const settleMs = 300;
const patienceMs = 5000;
// A name reaches this far, in pixels, from its city: its own width at the
// largest size and the offset. One beyond the edge can still show, or make room
// for others, so short names get a fair strip as well.
const reachOf = width => Math.max(160, width * 1.2 + 80);
let face;
const browser = {
  createCanvas: () => document.createElement('canvas'),
  loadFace: () => {
    // Flutter's canvas renderer does not register its fonts for DOM canvases.
    face ??= new FontFace('kubus squares',
      'url("/assets/assets/fonts/family/kubus-squares.ttf")').load()
      .then(loaded => document.fonts.add(loaded))
      .catch(error => { face = undefined; throw error; });
    return face;
  },
};

function draw(canvas, ctx, name, theme) {
  const ratio = 2, inset = 4;
  ctx.font = font;
  const width = Math.ceil(ctx.measureText(name).width);
  canvas.width = (width + inset * 2) * ratio;
  canvas.height = Math.ceil(22 + width * slope + inset * 2) * ratio;
  ctx.scale(ratio, ratio);
  ctx.transform(1, slope, 0, 1, inset, inset + 16);
  ctx.font = font;
  ctx.lineWidth = 2;
  ctx.lineJoin = 'round';
  ctx.strokeStyle = paper[theme].ground;
  ctx.strokeText(name, 0, 0);
  ctx.fillStyle = paper[theme].ink;
  ctx.fillText(name, 0, 0);
  return ctx.getImageData(0, 0, canvas.width, canvas.height);
}

export function attachPlaceLabels(map, platform = browser) {
  let epoch = 0, prefix = '', theme, canvas, ctx;
  const cost = new Map();
  let bytes = 0, timer, waitingSince = 0, opened = false;
  // Every tile asks for all of its cities, a whole continent at world zoom,
  // while a phone shows fewer than twenty names. Each picture is copied into
  // every tile that asked for it, and drawing them all took Safari several
  // hundred megabytes at opening. So asking only schedules a look at the
  // cities on screen once the camera rests.
  const missing = ({ id }) => { if (id.startsWith('kubus-place:')) schedule(); };
  const schedule = () => {
    waitingSince ||= Date.now();
    clearTimeout(timer);
    // Tiles that keep arriving may put it off, but not past the deadline.
    const left = waitingSince + patienceMs - Date.now();
    timer = setTimeout(settle, Math.max(0, Math.min(settleMs, left)));
  };
  const open = () => { opened = true; waitingSince = 0; schedule(); };
  const sourceReady = event => {
    if (event.sourceId !== 'openmaptiles' || !event.isSourceLoaded) return;
    // MapLibre never reports 'load' while something repaints the style in every
    // frame, as the pulse of the visitor's dot does. Then the first complete
    // view opens the names; waiting for 'load' alone they stayed away for good.
    if (opened) schedule(); else open();
  };
  const onScreen = () => {
    const { clientWidth: width, clientHeight: height } = map.getContainer();
    const zoom = map.getZoom(), middle = map.getCenter().lng, found = new Map();
    ctx.font = font;
    const named = id => {
      const layer = map.getLayer(id);
      return !!layer && zoom >= (layer.minzoom ?? 0) && zoom < (layer.maxzoom ?? 24);
    };
    const capitals = named('place_capital'), major = named('place_city_major'), minor = named('place_city');
    if (!capitals && !major && !minor) return [];
    for (const { properties, geometry } of map.querySourceFeatures('openmaptiles', {
      sourceLayer: 'place', filter: ['==', 'class', 'city'],
    })) {
      const capital = properties.capital === 2, rank = properties.rank ?? 99;
      // The filters of those three layers in the bundled styles.
      const shown = (capital && capitals) || (!capital && rank <= 6 && major) || (rank >= 7 && minor);
      if (geometry?.type !== 'Point' || !shown) continue;
      // Tiles give one longitude for every copy of the world. Take the copy
      // nearest the middle, or names across the date line stay away.
      const [at, lat] = geometry.coordinates;
      const lng = at + 360 * Math.round((middle - at) / 360);
      if (map.transform?.isLocationOccluded?.({ lng, lat })) continue;
      // The same name as the text field of those layers.
      const name = properties.name_en ?? properties.name;
      if (!name?.trim() || [...name].length > limit) continue;
      const { x, y } = map.project([lng, lat]), reach = reachOf(ctx.measureText(name).width);
      if (x < -reach || x > width + reach || y < -reach || y > height + reach) continue;
      const id = prefix + name;
      found.set(id, Math.min(found.get(id) ?? 99, capital ? 0 : rank));
    }
    const most = Math.min(240, Math.max(120, Math.round(width * height / 6000)));
    return [...found].sort((a, b) => a[1] - b[1]).slice(0, most).map(([id]) => id);
  };
  const release = keep => {
    for (const [id, size] of cost) {
      if (keep(id)) continue;
      if (map.hasImage(id)) map.removeImage(id);
      cost.delete(id);
      bytes -= size;
    }
  };
  const settle = () => {
    // The app flies to its opening view right after load, however long that
    // takes; the view before it is never seen at rest. open() returns here.
    if (!opened || !prefix || !map.getSource('openmaptiles')) return;
    // A camera that follows a walk hardly ever rests, so names may not wait for
    // it forever.
    if (map.isMoving() && Date.now() - waitingSince < patienceMs) {
      schedule();
      return;
    }
    waitingSince = 0;
    const wanted = onScreen();
    for (const id of wanted) {
      if (map.hasImage(id)) continue;
      const image = draw(canvas, ctx, id.slice(prefix.length).trim(), theme);
      map.addImage(id, image, { pixelRatio: 2 });
      const size = image.width * image.height * 4;
      bytes += size - (cost.get(id) ?? 0);
      cost.set(id, size);
    }
    if (bytes < trimAfterBytes) return;
    const active = new Set(wanted);
    release(id => active.has(id));
  };
  const load = async () => {
    const current = ++epoch;
    prefix = '';
    clearTimeout(timer);
    waitingSince = 0;
    // Keep the original text throughout a blocked, delayed or failed font load.
    try {
      await platform.loadFace();
      if (current !== epoch) return;
      canvas ??= platform.createCanvas();
      ctx ??= canvas.getContext('2d', { willReadFrequently: true });
    } catch { return; }
    if (!ctx) return;
    const layers = map.getStyle()?.layers ?? [];
    const ground = layers.find(layer => layer.type === 'background')?.paint?.['background-color'];
    const rgb = typeof ground === 'string' && /^#[a-f\d]{6}$/i.test(ground) && ground.match(/[a-f\d]{2}/gi);
    if (!rgb) return;
    theme = rgb.reduce((sum, component) => sum + parseInt(component, 16), 0) < 384 ? 'dark' : 'light';
    prefix = 'kubus-place:' + theme + ':';
    // A changed style keeps added pictures. Release the other theme's.
    release(id => id.startsWith(prefix) && map.hasImage(id));
    for (const layer of layers) {
      const field = layer.layout?.['text-field'];
      if (!sizes.has(layer.id) || layer.type !== 'symbol' || layer['source-layer'] !== 'place' ||
          !field || layer.layout['icon-image']) continue;
      const name = ['coalesce', field, ''];
      const fits = ['<=', ['length', name], limit];
      const size = sizes.get(layer.id);
      map.setLayoutProperty(layer.id, 'icon-size',
        ['interpolate', ['linear'], ['zoom'], 4, size * .72, 8, size]);
      // The city centre often has a stack of records directly on its point.
      map.setLayoutProperty(layer.id, 'icon-anchor', 'left');
      // On the globe sit beside the count. At street scale clear the entire
      // cluster above it, without a sudden change on a zoom boundary.
      map.setLayoutProperty(layer.id, 'icon-offset',
        ['interpolate', ['linear'], ['zoom'], 7, ['literal', [18, -6]], 10, ['literal', [-30, -56]]]);
      map.setLayoutProperty(layer.id, 'icon-padding', 5);
      map.setLayoutProperty(layer.id, 'icon-image', ['case', fits, ['concat', prefix, name], '']);
      map.setLayoutProperty(layer.id, 'text-field', ['case', fits, '', field]);
    }
    schedule();
  };
  map.on('styleimagemissing', missing);
  map.on('style.load', load);
  map.once('load', open);
  map.on('moveend', schedule);
  // While the camera moves, a new size comes without a moveend.
  map.on('resize', schedule);
  map.on('sourcedata', sourceReady);
  map.once('remove', () => {
    ++epoch;
    clearTimeout(timer);
    map.off('moveend', schedule);
    map.off('resize', schedule);
    map.off('sourcedata', sourceReady);
    map.off('style.load', load);
    map.off('load', open);
    map.off('styleimagemissing', missing);
  });
}
