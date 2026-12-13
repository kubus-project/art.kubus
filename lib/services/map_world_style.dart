import '../features/map/shared/map_spatial_framing.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/maplibre_style_utils.dart';

/// Style-only world zoom. The existing vector water polygons cut the coast
/// out of the land fill. All coordinates move with MapLibre's own projection.
void applyMapWorldStyle(Map<String, dynamic> style, {required bool dark}) {
  final layers = style['layers'];
  final sources = style['sources'];
  if (layers is! List || sources is! Map) return;
  final water = layers
      .whereType<Map>()
      .where((l) => l['id'] == 'water' && l['type'] == 'fill');
  if (water.isEmpty) return;
  final colors = dark ? KubusFamilyColors.dark : KubusFamilyColors.light;
  final paper = MapLibreStyleUtils.hexRgb(colors.ground);
  const limit = MapSpatialFraming.regionMinZoom;
  final grid = <List<List<int>>>[
    for (int lng = -180; lng < 180; lng += 30)
      [
        for (int lat = -85; lat <= 85; lat += 5) [lng, lat]
      ],
    for (int lat = -60; lat <= 60; lat += 30)
      [
        for (int lng = -180; lng <= 180; lng += 5) [lng, lat]
      ],
  ];
  sources['world-grid'] = {
    'type': 'geojson',
    'data': {
      'type': 'Feature',
      'properties': <String, Object>{},
      'geometry': {'type': 'MultiLineString', 'coordinates': grid}
    }
  };
  final ocean = {
    ...water.first,
    'id': 'world-ocean',
    'maxzoom': limit,
    'paint': {'fill-color': paper}
  };
  for (final layer in layers.whereType<Map>()) {
    if (layer['type'] == 'background') continue;
    if (((layer['minzoom'] as num?) ?? 0) < limit) layer['minzoom'] = limit;
  }
  layers.addAll([
    {
      'id': 'world-land',
      'type': 'background',
      'maxzoom': limit,
      'paint': {'background-color': MapLibreStyleUtils.hexRgb(colors.offset)}
    },
    ocean,
    {
      'id': 'world-grid',
      'type': 'line',
      'source': 'world-grid',
      'maxzoom': limit,
      'paint': {
        'line-width': 1,
        'line-color': MapLibreStyleUtils.hexRgb(colors.secondary),
        'line-opacity': .36
      }
    }
  ]);
  style['sky'] = {
    'sky-color': paper,
    'horizon-color': paper,
    'fog-color': paper,
    'sky-horizon-blend': 0,
    'horizon-fog-blend': 0,
    'atmosphere-blend': 0
  };
}
