import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

import '../../../features/map/map_view_mode_prefs.dart';
import '../../../providers/tile_providers.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/maplibre_style_utils.dart';
import '../../art_map_view.dart';

/// The small map of a creator: one pin, moved by a tap.
class CreatorPlaceMap extends StatefulWidget {
  const CreatorPlaceMap({
    super.key,
    required this.point,
    required this.onPick,
  });

  /// Where the pin stands; null while no place is known.
  final LatLng? point;
  final ValueChanged<LatLng> onPick;

  @override
  State<CreatorPlaceMap> createState() => _CreatorPlaceMapState();
}

class _CreatorPlaceMapState extends State<CreatorPlaceMap> {
  static const _sourceId = 'creator_place_source';
  static const _layerId = 'creator_place_layer';

  ml.MapLibreMapController? _controller;
  bool _styleReady = false;
  bool _initialising = false;

  @override
  void didUpdateWidget(CreatorPlaceMap old) {
    super.didUpdateWidget(old);
    if (old.point != widget.point) {
      unawaited(_sync());
      unawaited(_moveCamera());
    }
  }

  Map<String, dynamic> _collection() {
    final point = widget.point;
    return <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        if (point != null)
          <String, dynamic>{
            'type': 'Feature',
            'id': 'place',
            'properties': const <String, dynamic>{'id': 'place'},
            'geometry': <String, dynamic>{
              'type': 'Point',
              'coordinates': <double>[point.longitude, point.latitude],
            },
          },
      ],
    };
  }

  Future<void> _styleLoaded(ColorScheme scheme) async {
    final controller = _controller;
    if (controller == null || _initialising) return;
    _initialising = true;
    _styleReady = false;
    try {
      // A theme change reloads the style; old layers may or may not survive.
      try {
        await controller.removeLayer(_layerId);
      } catch (_) {
        // A theme reload may have already removed the layer.
      }
      try {
        await controller.removeSource(_sourceId);
      } catch (_) {
        // A theme reload may have already removed the source.
      }
      await controller.addGeoJsonSource(_sourceId, _collection(),
          promoteId: 'id');
      await controller.addCircleLayer(
        _sourceId,
        _layerId,
        ml.CircleLayerProperties(
          circleRadius: 7,
          circleColor: MapLibreStyleUtils.hexRgb(scheme.primary),
          circleOpacity: 1.0,
          circleStrokeWidth: 2,
          circleStrokeColor: MapLibreStyleUtils.hexRgb(scheme.surface),
        ),
      );
      if (mounted) _styleReady = true;
    } finally {
      _initialising = false;
    }
  }

  Future<void> _sync() async {
    final controller = _controller;
    if (controller == null || !_styleReady) return;
    await controller.setGeoJsonSource(_sourceId, _collection());
  }

  Future<void> _moveCamera() async {
    final controller = _controller;
    final point = widget.point;
    if (controller == null || !_styleReady || point == null) return;
    await controller.animateCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: ml.LatLng(point.latitude, point.longitude),
          zoom: 15,
          tilt:
              controller.cameraPosition?.tilt ?? MapViewModePrefs.initialPitch,
          bearing: controller.cameraPosition?.bearing ??
              MapViewModePrefs.initialBearing,
        ),
      ),
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final tiles = context.read<TileProviders?>();
    return SizedBox(
      height: 233,
      child: tiles == null
          ? ColoredBox(color: KubusFamilyColors.of(context).panel)
          : ArtMapView(
              initialCenter: widget.point ?? LatLng(0, 0),
              initialZoom: widget.point == null ? 3 : 15,
              minZoom: 3,
              maxZoom: 24,
              isDarkMode: isDarkMode,
              styleAsset: tiles.mapStyleAsset(isDarkMode: isDarkMode),
              onMapCreated: (controller) {
                _controller = controller;
                _styleReady = false;
              },
              onStyleLoaded: () => unawaited(
                _styleLoaded(theme.colorScheme).then((_) => _sync()),
              ),
              onMapClick: (_, point) => widget.onPick(point),
              rotateGesturesEnabled: false,
              compassEnabled: false,
            ),
    );
  }
}
