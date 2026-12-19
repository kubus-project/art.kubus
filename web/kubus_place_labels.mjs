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
  let bytes = 0, moved = false;
  const afterMove = () => { moved = true; };
  // The atmosphere and marker animation can keep a map from reaching idle.
  const sourceReady = event => {
    if (moved && event.sourceId === 'openmaptiles' && event.isSourceLoaded && !map.isMoving()) trim();
  };
  const trim = () => {
    if (!moved || !prefix) return;
    moved = false;
    if (bytes < trimAfterBytes || !map.getSource('openmaptiles')) return;
    // Keep every city in loaded tiles, even if a collision temporarily hides
    // it. Never churn images while the camera is in motion or on every idle.
    const active = new Set();
    for (const { properties } of map.querySourceFeatures('openmaptiles', {
      sourceLayer: 'place', filter: ['==', 'class', 'city'],
    })) {
      active.add(prefix + properties.name);
      active.add(prefix + properties.name_en);
    }
    for (const [id, size] of cost) {
      if (active.has(id)) continue;
      if (map.hasImage(id)) map.removeImage(id);
      cost.delete(id);
      bytes -= size;
    }
  };
  const missing = ({ id }) => {
    if (!prefix || !id.startsWith(prefix) || map.hasImage(id)) return;
    const name = id.slice(prefix.length).trim();
    if (!name || [...name].length > limit) return;
    const image = draw(canvas, ctx, name, theme);
    map.addImage(id, image, { pixelRatio: 2 });
    const size = image.width * image.height * 4;
    bytes += size - (cost.get(id) ?? 0);
    cost.set(id, size);
  };
  const load = async () => {
    const current = ++epoch;
    prefix = '';
    cost.clear();
    bytes = 0;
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
  };
  map.on('styleimagemissing', missing);
  map.on('style.load', load);
  map.on('moveend', afterMove);
  map.on('sourcedata', sourceReady);
  map.on('idle', trim);
  map.once('remove', () => {
    ++epoch;
    map.off('moveend', afterMove);
    map.off('sourcedata', sourceReady);
    map.off('idle', trim);
    map.off('style.load', load);
    map.off('styleimagemissing', missing);
  });
}
