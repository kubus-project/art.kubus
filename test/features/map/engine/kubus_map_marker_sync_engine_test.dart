import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/features/map/controller/kubus_map_controller.dart';
import 'package:art_kubus/features/map/engine/kubus_map_marker_sync_engine.dart';
import 'package:art_kubus/features/map/engine/kubus_marker_cover_loader.dart';
import 'package:art_kubus/features/map/map_layers_manager.dart';
import 'package:art_kubus/features/map/shared/gang_presence.dart';
import 'package:art_kubus/features/map/nearby/public_programme_flags.dart';
import 'package:art_kubus/features/map/shared/map_marker_lod.dart';
import 'package:art_kubus/features/map/shared/map_screen_constants.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/map_marker_overview.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/map_marker_icon_ids.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
import 'package:art_kubus/widgets/map_marker_style_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

const _layerIds = MapLayersIds(
  markerSourceId: 'kubus_markers',
  markerLayerId: 'kubus_marker_layer',
  markerHitboxLayerId: 'kubus_marker_hitbox_layer',
  markerHitboxImageId: 'kubus_hitbox_square_transparent',
  markerDotLayerId: 'kubus_marker_dot_layer',
  markerPulseLayerId: 'kubus_marker_pulse_layer',
  cubeLayerId: 'kubus_marker_cubes_layer',
  cubeIconLayerId: 'kubus_marker_cubes_icon_layer',
  locationSourceId: 'kubus_user_location',
  locationLayerId: 'kubus_user_location_layer',
);

const _controllerIds = KubusMapControllerIds(layers: _layerIds);

ArtMarker _marker({
  Map<String, dynamic>? metadata,
  String id = 'marker-1',
  String? category,
  ArtMarkerType type = ArtMarkerType.artwork,
  LatLng position = const LatLng(46.056946, 14.505751),
  bool flagged = false,
}) =>
    ArtMarker(
      id: id,
      name: id,
      description: 'Test marker',
      position: position,
      type: type,
      category: category ?? '',
      artworkId: 'artwork-$id',
      metadata: metadata,
      programmeFlags:
          flagged ? const ProgrammeFlags(events: 1) : ProgrammeFlags.none,
      createdAt: DateTime.utc(2026, 10, 13),
      createdBy: 'wallet-1',
    );

List<KubusRenderedMarker> _rendered({
  Map<String, dynamic>? metadata,
  String id = 'marker-1',
  String? category,
  ArtMarkerType type = ArtMarkerType.artwork,
  LatLng position = const LatLng(46.056946, 14.505751),
  bool flagged = false,
}) {
  final marker = _marker(
    metadata: metadata,
    id: id,
    category: category,
    type: type,
    position: position,
    flagged: flagged,
  );
  return <KubusRenderedMarker>[
    KubusRenderedMarker(
      marker: marker,
      position: marker.position,
      entryScale: 1,
      entryOpacity: 1,
      entrySerial: 0,
      sameCoordinateKey: '46.056946,14.505751',
      isSpiderfied: false,
    ),
  ];
}

Set<String> _streetImageIds(ArtMarker marker) {
  final typeName = MarkerModel.forMarker(marker).key;
  return <String>{
    MapMarkerIconIds.markerBase(
      typeName: typeName,
      tierName: marker.signalTier.name,
      isDark: false,
      promoted: marker.isPromoted,
      flagKey: marker.programmeFlags.key,
      streetSize: true,
    ),
    MapMarkerIconIds.markerSelected(
      typeName: typeName,
      tierName: marker.signalTier.name,
      isDark: false,
      promoted: marker.isPromoted,
      flagKey: marker.programmeFlags.key,
      streetSize: true,
    ),
  };
}

class _FakeMapController implements ml.MapLibreMapController {
  _FakeMapController({this.holdImage});

  final bool Function(String imageId)? holdImage;
  final Completer<String> imageEntered = Completer<String>();
  final Completer<void> releaseImage = Completer<void>();
  final Completer<void> imageReturned = Completer<void>();
  final List<String> addedImageIds = <String>[];

  @override
  Future<void> addImage(String imageId, Uint8List bytes,
      [bool sdf = false]) async {
    addedImageIds.add(imageId);
    if (holdImage?.call(imageId) == true) {
      if (!imageEntered.isCompleted) imageEntered.complete(imageId);
      await releaseImage.future;
      if (!imageReturned.isCompleted) imageReturned.complete();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLayersManager implements MapLayersManager {
  final List<Map<String, dynamic>> markerCollections = <Map<String, dynamic>>[];

  final List<Map<String, dynamic>> gangCollections = <Map<String, dynamic>>[];

  @override
  Future<bool> syncGangPresence({
    required int styleEpoch,
    required Map<String, dynamic> featureCollection,
    required Map<String, Uint8List> images,
    required ml.SymbolLayerProperties properties,
  }) async {
    gangCollections.add(featureCollection);
    return true;
  }

  @override
  Future<bool> upsertMarkerData(Map<String, dynamic> collection) async {
    markerCollections.add(collection);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMapState implements KubusMapController {
  _FakeMapState({
    required this.registeredMapImages,
    required this.manager,
  }) : rendered = _rendered();

  @override
  final Set<String> registeredMapImages;
  final _FakeLayersManager manager;
  final List<KubusRenderedMarker> rendered;
  MapMarkerOverview? overview;
  Set<String>? measuredViewportMarkerIds;
  Map<String, List<String>> renderedCrowdStackMemberIds =
      <String, List<String>>{};
  int epoch = 7;
  bool moving = false;

  @override
  KubusMapControllerIds get ids => _controllerIds;
  @override
  KubusMapCameraState get camera => const KubusMapCameraState(
        center: LatLng(46.056946, 14.505751),
        zoom: 13,
        bearing: 0,
        pitch: 0,
      );
  @override
  KubusMapTapConfig get tapConfig => const KubusMapTapConfig();
  @override
  MapLayersManager? get layersManager => manager;
  @override
  double Function()? get viewPixelRatio => null;
  @override
  int get styleEpoch => epoch;
  @override
  bool get cameraIsMoving => moving;
  @override
  bool get hasExpandedSameLocation => false;
  @override
  String? get selectedMarkerId => overview == null ? selected : 'marker-1';
  String? selected;
  @override
  Set<String> get visibleMarkerIds =>
      rendered.map((item) => item.marker.id).toSet();
  @override
  Set<String>? get streetImageVisibleMarkerIds => measuredViewportMarkerIds;
  @override
  void setRenderedCrowdStackMemberIds(Map<String, List<String>> memberIds) {
    renderedCrowdStackMemberIds = <String, List<String>>{
      for (final entry in memberIds.entries)
        entry.key: List<String>.of(entry.value),
    };
  }

  @override
  List<KubusRenderedMarker> buildRenderedMarkers() => rendered;
  @override
  bool isMarkerTypeVisible(ArtMarkerType type) => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHost implements KubusMapMarkerSyncHost {
  _FakeHost({
    required ml.MapLibreMapController? mapController,
    required this.mapState,
  })  : _mapController = mapController,
        registeredMapImages = mapState.registeredMapImages;

  ml.MapLibreMapController? _mapController;
  final _FakeMapState mapState;
  @override
  final Set<String> registeredMapImages;
  BuildContext? context;
  MapMarkerOverview? overview;
  int sourceWrites = 0;
  int afterSyncs = 0;
  int resyncRequests = 0;
  bool mounted = true;
  double zoom = 13;

  @override
  MapLayersManager? get layersManager => mapState.manager;
  @override
  ml.MapLibreMapController? get mapController => _mapController;
  @override
  bool get styleInitialized => mounted;
  @override
  bool get hostMounted => mounted;
  @override
  BuildContext get hostContext => context!;
  @override
  Set<String> get managedSourceIds => const <String>{'kubus_markers'};
  @override
  String get markerSourceId => 'kubus_markers';
  @override
  KubusMapController get kubusMapController => mapState;
  @override
  double get syncZoom => zoom;
  @override
  double get clusterTopologyZoom => groupingZoom ?? zoom;

  /// The grouping zoom while it lags the camera.
  double? groupingZoom;
  @override
  MapMarkerOverview? get markerOverview => overview;
  @override
  double get clusterMaxZoom => 14;
  @override
  bool get sortClustersBySizeDesc => true;
  @override
  String get debugLabel => 'EngineTest';
  @override
  int clusterGridLevelForZoom(double zoom) => 8;
  @override
  double markerPixelRatio() => 1;
  @override
  Color resolveArtMarkerBaseColor(ArtMarker marker, ThemeProvider provider) =>
      Colors.blue;
  @override
  void onMarkerSourceWrite() => sourceWrites += 1;
  @override
  void requestMarkerResync() => resyncRequests += 1;

  @override
  Future<void> afterMarkerSync(ThemeProvider provider) async {
    afterSyncs += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BlockingFeatureEngine extends KubusMapMarkerSyncEngine {
  _BlockingFeatureEngine(super.host);

  final Completer<void> featureEntered = Completer<void>();
  final Completer<void> releaseFeature = Completer<void>();
  int _featureCalls = 0;

  @override
  Future<void> preregisterIcons({
    required List<ArtMarker> markers,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    required bool useClustering,
    bool useCrowding = false,
    required double zoom,
    double? drawnZoom,
    Set<String> streetImageMarkerIds = const <String>{},
    Set<String> pinnedMarkerIds = const <String>{},
    ml.MapLibreMapController? controller,
    bool Function()? shouldAbort,
  }) async {}

  @override
  Future<Map<String, dynamic>> markerFeatureFor({
    required ArtMarker marker,
    required KubusRenderedMarker? renderMarker,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    required double zoom,
    KubusMarkerCoverIcons? cover,
    ml.MapLibreMapController? controller,
    bool Function()? shouldAbort,
  }) async {
    _featureCalls += 1;
    if (!featureEntered.isCompleted) featureEntered.complete();
    if (_featureCalls == 1) await releaseFeature.future;
    return <String, dynamic>{
      'type': 'Feature',
      'id': marker.id,
      'geometry': <String, dynamic>{
        'type': 'Point',
        'coordinates': <double>[
          marker.position.longitude,
          marker.position.latitude,
        ],
      },
      'properties': <String, dynamic>{
        'id': marker.id,
        'markerId': marker.id,
        'clusterMemberIds': <String>[marker.id],
      },
    };
  }
}

void _addCanonicalIcons(Set<String> images) {
  final modelKeys = <String>{
    MarkerModel.forMarker(_marker()).key,
    MarkerModel.forMarker(_marker(
      category: 'painting',
      metadata: const <String, dynamic>{
        'markerVariant': 'artwork-painting-1',
      },
    )).key,
  };
  for (final isDark in <bool>[false, true]) {
    images
      ..add(MapMarkerIconIds.cluster(
          categorySignature: 'artwork', label: '3', isDark: isDark))
      ..add(MapMarkerIconIds.cluster(
          categorySignature: 'world_artwork', label: '3', isDark: isDark));
    for (final modelKey in modelKeys) {
      images
        ..add(
          MapMarkerIconIds.markerBase(
            typeName: modelKey,
            tierName: 'subtle',
            isDark: isDark,
          ),
        )
        ..add(
          MapMarkerIconIds.markerSelected(
            typeName: modelKey,
            tierName: 'subtle',
            isDark: isDark,
          ),
        );
    }
  }
}

Future<ui.Image> _coverImage() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 8, 8),
    ui.Paint()..color = const ui.Color(0xFF336699),
  );
  return recorder.endRecording().toImage(8, 8);
}

Widget _testApp(ThemeProvider theme, ValueChanged<BuildContext> onBuild) =>
    ChangeNotifierProvider<ArtworkProvider>(
      create: (_) => ArtworkProvider(),
      child: MaterialApp(
        theme: theme.lightTheme,
        home: Builder(
          builder: (context) {
            onBuild(context);
            return const SizedBox.expand();
          },
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'the gang is reported only on the venue it is drawn on, and not at all '
      'when switched off', (tester) async {
    addTearDown(() => SettingsService.showAnimals.value = true);
    final today = DateTime.now();
    // A venue whose share of today is Billy alone.
    final venueId = <String>[for (var i = 0; i < 400; i++) 'venue-$i']
        .firstWhere((id) => gangShareSlotForVenue(id, today) < 7);
    final manager = _FakeLayersManager();
    final state = _FakeMapState(
      registeredMapImages: <String>{},
      manager: manager,
    );
    state.rendered
      ..clear()
      ..addAll(_rendered(
        id: 'venue-marker',
        type: ArtMarkerType.institution,
        metadata: <String, dynamic>{
          'subjectId': venueId,
          'subjectType': 'institution',
          'subjectCategory': 'museum',
        },
      ));
    final host = _FakeHost(
      mapController: _FakeMapController(),
      mapState: state,
    )..zoom = 18;
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(_testApp(theme, (value) => host.context = value));
    // Built inside runAsync: the engine's completers belong to the real zone,
    // where the image decoding of the animal runs.
    late final _BlockingFeatureEngine engine;
    await tester.runAsync(() async {
      engine = _BlockingFeatureEngine(host)..releaseFeature.complete();
      await engine.syncMarkers(themeProvider: theme);
    });
    addTearDown(engine.dispose);
    final shown = engine.gangPresence.value;
    expect(shown?.markerId, 'venue-marker');
    expect(shown?.venueId, venueId);
    expect(shown?.animals, const <GangAnimal>[GangAnimal.billy]);
    expect(manager.gangCollections.last['features'], hasLength(1));

    SettingsService.showAnimals.value = false;
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    expect(engine.gangPresence.value, isNull);
    expect(manager.gangCollections.last['features'], isEmpty);
  });

  testWidgets('markers on each other are counted right above the city groups',
      (tester) async {
    final state = _FakeMapState(
      registeredMapImages: <String>{},
      manager: _FakeLayersManager(),
    );
    state.rendered
      ..clear()
      ..addAll(<KubusRenderedMarker>[
        for (final (id, latitude) in [
          ('mural-a', 46.056946),
          ('mural-b', 46.057000),
          ('offscreen', 46.090000),
        ])
          _rendered(id: id, position: LatLng(latitude, 14.505751)).single,
      ]);
    final host = _FakeHost(mapController: _FakeMapController(), mapState: state)
      ..zoom = MapScreenConstants.clusterMaxZoom + .1;
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    final engine = KubusMapMarkerSyncEngine(host);
    addTearDown(engine.dispose);

    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    expect(state.renderedCrowdStackMemberIds, <String, List<String>>{
      'cluster:crowd:mural-a|mural-b': <String>['mural-a', 'mural-b'],
    });
  });

  testWidgets(
      'street image slots wait for measured viewport and include selection',
      (tester) async {
    final visible = _rendered(
      id: 'mural-a',
      position: const LatLng(46.056946, 14.505751),
    ).single;
    final nearby = _rendered(
      id: 'mural-b',
      position: const LatLng(46.057000, 14.505751),
    ).single;
    final selected = _rendered(
      id: 'building',
      type: ArtMarkerType.institution,
      position: const LatLng(46.057100, 14.505751),
      flagged: true,
    ).single;
    final offscreen = _rendered(
      id: 'offscreen',
      type: ArtMarkerType.event,
      position: const LatLng(46.060000, 14.505751),
    ).single;
    final registeredImages = <String>{};
    final state = _FakeMapState(
      registeredMapImages: registeredImages,
      manager: _FakeLayersManager(),
    );
    state.rendered
      ..clear()
      ..addAll(<KubusRenderedMarker>[visible, nearby, selected, offscreen]);
    final host = _FakeHost(mapController: _FakeMapController(), mapState: state)
      ..zoom = 18;
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    final engine = KubusMapMarkerSyncEngine(host);
    addTearDown(engine.dispose);

    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    expect(registeredImages.where((id) => id.contains('_street')), isEmpty,
        reason: 'initial animation visibility is not a measured viewport');

    state
      ..measuredViewportMarkerIds = <String>{'mural-a'}
      ..selected = 'building';
    // Zooming out, grouping still holds 17 while the small pictures are back.
    host
      ..zoom = 16.9
      ..groupingZoom = 17;
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    expect(engine.streetImagesRegistered, 0,
        reason: 'no large drawing is registered while small ones are shown');
    host
      ..zoom = 18
      ..groupingZoom = null;
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));

    expect(
      registeredImages.where((id) => id.contains('_street')).toSet(),
      <String>{
        ..._streetImageIds(visible.marker),
        ..._streetImageIds(selected.marker),
      },
      reason: 'only visible and selected model pairs take street-image slots',
    );
    expect(
      state.renderedCrowdStackMemberIds,
      <String, List<String>>{
        'cluster:crowd:mural-a|mural-b': <String>['mural-a', 'mural-b'],
      },
      reason:
          'the tap controller receives the current crowd stack by feature id',
    );

    int pairPixelBytes(ArtMarker marker) =>
        ArtMarkerCubeIconRenderer.modelPngPixelBytes(
          modelKey: MarkerModel.forMarker(marker).image(
            selected: false,
            zoom: MapMarkerStyleConfig.streetImageMinZoom,
          ),
          marker: marker,
          pixelRatio: 1,
        ) +
        ArtMarkerCubeIconRenderer.modelPngPixelBytes(
          modelKey: MarkerModel.forMarker(marker).image(
            selected: true,
            zoom: MapMarkerStyleConfig.streetImageMinZoom,
          ),
          marker: marker,
          pixelRatio: 1,
        );
    final registeredPixelBytes =
        pairPixelBytes(visible.marker) + pairPixelBytes(selected.marker);
    expect(engine.streetImagesRegistered, 4);
    expect(engine.streetImagePixelBytesRegistered, registeredPixelBytes);
    expect(
      engine.registeredImagePixelBytes,
      lessThanOrEqualTo(KubusMarkerLod.maxRegisteredStreetAndCoverPixelBytes),
    );

    state.epoch += 1;
    registeredImages.clear();
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    expect(
      engine.streetImagePixelBytesRegistered,
      registeredPixelBytes,
      reason: 'a style reload starts the append-only budget at zero again',
    );
  });

  testWidgets(
      'continuous zoom warms covers before display without registering them',
      (tester) async {
    final images = <String>{};
    _addCanonicalIcons(images);
    final controller = _FakeMapController();
    final state = _FakeMapState(
        registeredMapImages: images, manager: _FakeLayersManager())
      ..moving = true
      ..rendered.clear()
      ..rendered.addAll(_rendered(metadata: const {
        'imageUrl': 'https://images.example.test/approach.png',
      }));
    final host = _FakeHost(mapController: controller, mapState: state)
      ..zoom = 13.5;
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    final image = await tester.runAsync(_coverImage);
    var fetchCalls = 0;
    final fetchFinished = Completer<void>();
    final loader = KubusMarkerCoverLoader(fetch: (url, width) async {
      fetchCalls++;
      fetchFinished.complete();
      return image;
    });
    final engine = (await tester.runAsync(
      () async => KubusMapMarkerSyncEngine(host, coverLoader: loader),
    ))!;
    addTearDown(engine.dispose);
    final sync =
        tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    await sync;
    await tester.runAsync(() => fetchFinished.future.timeout(
          const Duration(seconds: 10),
        ));
    expect(MarkerModel.forMarker(state.rendered.single.marker).hasPhotoPlane,
        isTrue);
    // The real host responds to this request by syncing the source again.
    host.requestMarkerResync();
    expect(fetchCalls, 1, reason: 'the moving approach must not skip prefetch');
    expect(controller.addedImageIds.where(MapMarkerIconIds.isCover), isEmpty,
        reason: 'prefetch only decodes; it must not rasterise cover icons');
    expect(host.sourceWrites, greaterThan(0),
        reason: 'canonical geometry is not delayed');
  });

  testWidgets('cover reveal preserves identity, entry and canonical fallback',
      (tester) async {
    final images = <String>{};
    _addCanonicalIcons(images);
    final state = _FakeMapState(
        registeredMapImages: images, manager: _FakeLayersManager());
    final host =
        _FakeHost(mapController: _FakeMapController(), mapState: state);
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    var now = 1000;
    final engine = KubusMapMarkerSyncEngine(host, nowMs: () => now);
    addTearDown(engine.dispose);
    Future<Map<String, dynamic>> feature({bool covered = true}) =>
        engine.markerFeatureFor(
          marker: state.rendered.single.marker,
          renderMarker: state.rendered.single,
          themeProvider: theme,
          scheme: Theme.of(host.hostContext).colorScheme,
          roles: KubusColorRoles.of(host.hostContext),
          isDark: false,
          zoom: 16,
          cover: covered
              ? const KubusMarkerCoverIcons(
                  base: 'cover', selected: 'cover-selected')
              : null,
        );
    final canonical = await feature(covered: false);
    for (final elapsed in <int>[0, 110, 220, 440]) {
      now = 1000 + elapsed;
      final revealed = await feature();
      expect(revealed['id'], canonical['id']);
      expect(revealed['geometry'], canonical['geometry']);
      final properties = revealed['properties'] as Map;
      final original = canonical['properties'] as Map;
      expect(properties['icon'], original['icon']);
      expect(properties['iconSelected'], original['iconSelected']);
      expect(properties['entryOpacity'], 1);
      expect(properties['entryScale'], 1);
      expect(properties['coverReveal'], (elapsed / 220).clamp(0, 1));
      expect(properties['coverIconSelected'], 'cover-selected');
    }
    final fallback = await feature(covered: false);
    expect((fallback['properties'] as Map)['icon'],
        (canonical['properties'] as Map)['icon']);
    expect((fallback['properties'] as Map).containsKey('coverReveal'), isFalse);
  });

  testWidgets('disposal invalidates pending marker work while host is mounted',
      (tester) async {
    final images = <String>{};
    _addCanonicalIcons(images);
    final manager = _FakeLayersManager();
    final state = _FakeMapState(registeredMapImages: images, manager: manager);
    final host =
        _FakeHost(mapController: _FakeMapController(), mapState: state);
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    final engine = _BlockingFeatureEngine(host);
    final pending = engine.syncMarkers(themeProvider: theme);
    await tester.runAsync(() =>
        engine.featureEntered.future.timeout(const Duration(seconds: 10)));
    engine.dispose();
    engine.releaseFeature.complete();
    await pending;
    expect(manager.markerCollections, isEmpty);
    expect(host.sourceWrites, 0);
    expect(host.afterSyncs, 0);
    await engine.syncMarkers(themeProvider: theme);
    expect(manager.markerCollections, isEmpty);
  });

  testWidgets(
    'detailed and overview feature work aborts after a style/controller swap',
    (tester) async {
      final images = <String>{};
      _addCanonicalIcons(images);
      final firstController = _FakeMapController();
      final manager = _FakeLayersManager();
      final state = _FakeMapState(
        registeredMapImages: images,
        manager: manager,
      );
      final host = _FakeHost(mapController: firstController, mapState: state);
      await tester.pumpWidget(_testApp(ThemeProvider(), (context) {
        host.context = context;
      }));
      final theme = ThemeProvider();

      for (final useOverview in <bool>[false, true]) {
        for (final (invalidateEpoch, replaceController) in <(bool, bool)>[
          (true, false),
          (false, true)
        ]) {
          host.overview = useOverview
              ? const MapMarkerOverview(
                  zoom: 4,
                  level: 3,
                  total: 1,
                  nodes: <MapMarkerOverviewNode>[
                    MapMarkerOverviewNode(
                      id: 'ov3:0:0',
                      position: LatLng(46.05, 14.5),
                      count: 3,
                      dominantType: 'artwork',
                    ),
                  ],
                )
              : null;
          state.overview = host.overview;
          _addCanonicalIcons(images);
          host.sourceWrites = 0;
          host.afterSyncs = 0;
          final controller = _FakeMapController();
          host._mapController = controller;
          final engine = _BlockingFeatureEngine(host);
          late Future<void> sync;
          await tester.runAsync(() async {
            sync = engine.syncMarkers(themeProvider: theme);
            await Future<void>.delayed(Duration.zero);
          });
          await tester.runAsync(
            () => engine.featureEntered.future
                .timeout(const Duration(seconds: 10)),
          );

          if (invalidateEpoch) state.epoch += 1;
          if (replaceController) host._mapController = _FakeMapController();
          images.clear(); // Mirrors style initialization clearing its registry.
          engine.releaseFeature.complete();
          await sync;

          final scenario = 'overview=$useOverview, epoch=$invalidateEpoch, '
              'controller=$replaceController';
          expect(host.sourceWrites, 0, reason: scenario);
          expect(manager.markerCollections, isEmpty, reason: scenario);
          expect(host.afterSyncs, 0, reason: scenario);
          engine.dispose();
        }
      }

      host._mapController = _FakeMapController();
      _addCanonicalIcons(images);
      final healthyEngine = _BlockingFeatureEngine(host)
        ..releaseFeature.complete();
      await healthyEngine.syncMarkers(themeProvider: theme);
      expect(healthyEngine.featureEntered.isCompleted, isTrue);
      expect(manager.markerCollections, hasLength(1));
      healthyEngine.dispose();
    },
  );

  testWidgets('a registered cover stays visible when its marker is selected',
      (tester) async {
    const url = 'https://images.example.test/cover.png';
    final images = <String>{};
    _addCanonicalIcons(images);
    final manager = _FakeLayersManager();
    final state = _FakeMapState(registeredMapImages: images, manager: manager)
      ..selected = 'marker-1'
      ..rendered.clear()
      ..rendered.addAll(_rendered(category: 'painting', metadata: const {
        'imageUrl': url,
        'markerVariant': 'artwork-painting-1',
      }));
    final marker = state.rendered.single.marker;
    for (final dark in [true, false]) {
      images.add(MapMarkerIconIds.markerCover(
          markerId: '${marker.id}_${MarkerModel.forMarker(marker).key}',
          coverHash: url.hashCode,
          isDark: dark,
          selected: false,
          flagKey: marker.programmeFlags.key));
    }
    final host = _FakeHost(mapController: _FakeMapController(), mapState: state)
      ..zoom = 15;
    final theme = ThemeProvider();
    await tester.pumpWidget(_testApp(theme, (context) {
      host.context = context;
    }));
    final engine = KubusMapMarkerSyncEngine(host,
        coverLoader: KubusMarkerCoverLoader(fetch: (_, __) async => null));
    await engine.syncMarkers(themeProvider: theme);
    final props = (manager.markerCollections.last['features'] as List)
        .single['properties'] as Map;
    engine.dispose();
    expect(props['coverIcon'], isNotNull);
    expect(props['coverIconSelected'], props['coverIcon']);
  });

  testWidgets('cover image completion cannot poison a replacement style', (
    tester,
  ) async {
    final images = <String>{};
    _addCanonicalIcons(images);
    // The native PNG readback completes on the real event loop. Keep both
    // ends of the paused addImage call in that same zone.
    final controller = (await tester.runAsync(
        () async => _FakeMapController(holdImage: MapMarkerIconIds.isCover)))!;
    final manager = _FakeLayersManager();
    final state = _FakeMapState(
      registeredMapImages: images,
      manager: manager,
    )
      ..rendered.clear()
      ..rendered.addAll(
        _rendered(
          category: 'painting',
          metadata: const <String, dynamic>{
            'imageUrl': 'https://images.example.test/cover.png',
            'markerVariant': 'artwork-painting-1',
          },
        ),
      );
    final host = _FakeHost(mapController: controller, mapState: state);
    host.zoom = 15;
    await tester.pumpWidget(_testApp(ThemeProvider(), (context) {
      host.context = context;
    }));
    final image = await tester.runAsync(_coverImage);
    var fetchCalls = 0;
    final fetchFinished = Completer<void>();
    final loader = KubusMarkerCoverLoader(
      fetch: (url, width) async {
        fetchCalls += 1;
        fetchFinished.complete();
        return image;
      },
    );
    final engine = (await tester.runAsync(
      () async => KubusMapMarkerSyncEngine(host, coverLoader: loader),
    ))!;
    await tester
        .runAsync(() => engine.syncMarkers(themeProvider: ThemeProvider()));
    await tester.runAsync(() => fetchFinished.future.timeout(
          const Duration(seconds: 10),
        ));
    expect(fetchCalls, 1,
        reason: 'the visible close marker must request its cover');
    final coverId = await tester.runAsync(
      () => controller.imageEntered.future.timeout(const Duration(seconds: 10)),
    );

    state.epoch += 1;
    host._mapController = _FakeMapController();
    images.clear();
    await tester.runAsync(() async {
      controller.releaseImage.complete();
      await controller.imageReturned.future
          .timeout(const Duration(seconds: 10));
    });
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 30));

    expect(coverId, startsWith('mc_'));
    expect(images, isEmpty);
    expect(engine.coverImagesRegistered, 0);
    expect(engine.coverImagePixelBytesRegistered, 0);
    expect(engine.streetImagePixelBytesRegistered, 0);
    expect(engine.registeredImagePixelBytes, 0);
    engine.dispose();
  });

  testWidgets('a later same-style sync supersedes an older feature build', (
    tester,
  ) async {
    final manager = _FakeLayersManager();
    final state = _FakeMapState(
      registeredMapImages: <String>{},
      manager: manager,
    );
    final host =
        _FakeHost(mapController: _FakeMapController(), mapState: state);
    await tester.pumpWidget(_testApp(ThemeProvider(), (context) {
      host.context = context;
    }));

    final engine = _BlockingFeatureEngine(host);
    final olderSync = engine.syncMarkers(themeProvider: ThemeProvider());
    await tester.runAsync(
      () => engine.featureEntered.future.timeout(const Duration(seconds: 10)),
    );

    state.rendered
      ..clear()
      ..addAll(_rendered(id: 'marker-b'));
    final newerSync = engine.syncMarkers(themeProvider: ThemeProvider());
    await newerSync;
    expect(
      (manager.markerCollections.last['features']! as List)
          .cast<Map<String, dynamic>>()
          .single['properties']['markerId'],
      'marker-b',
    );

    engine.releaseFeature.complete();
    await olderSync;
    expect(manager.markerCollections, hasLength(1));
    expect(
      (manager.markerCollections.last['features']! as List)
          .cast<Map<String, dynamic>>()
          .single['properties']['markerId'],
      'marker-b',
      reason: 'the old same-epoch feature build must not overwrite newer data',
    );
    engine.dispose();
  });

  testWidgets(
      'a change of programme flags alone re-renders the marker with the '
      'flagged icon', (tester) async {
    final manager = _FakeLayersManager();
    final controller = _FakeMapController();
    final state = _FakeMapState(
      registeredMapImages: <String>{},
      manager: manager,
    );
    final host = _FakeHost(mapController: controller, mapState: state)
      ..zoom = 16;
    final theme = ThemeProvider();
    await tester
        .pumpWidget(_testApp(theme, (context) => host.context = context));
    final engine = KubusMapMarkerSyncEngine(host);
    addTearDown(engine.dispose);

    final plain = ArtMarker(
      id: 'institution-1',
      name: 'Institution',
      description: '',
      position: const LatLng(46.056946, 14.505751),
      type: ArtMarkerType.institution,
      createdAt: DateTime.utc(2026, 10, 13),
      createdBy: 'wallet-1',
    );
    KubusRenderedMarker rendered(ArtMarker marker) => KubusRenderedMarker(
          marker: marker,
          position: marker.position,
          entryScale: 1,
          entryOpacity: 1,
          entrySerial: 0,
          sameCoordinateKey: '46.056946,14.505751',
          isSpiderfied: false,
        );
    Map<String, dynamic> lastFeature() =>
        (manager.markerCollections.last['features']! as List)
            .cast<Map<String, dynamic>>()
            .single['properties'] as Map<String, dynamic>;

    state.rendered
      ..clear()
      ..add(rendered(plain));
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    final before = Map<String, dynamic>.of(lastFeature());
    expect(before['icon'].toString(), isNot(contains('_fl')));

    // Only the flag state differs; id, position and every other field match.
    final flagged = ProgrammeFlagDecorator().apply(
      <ArtMarker>[plain],
      <String, ProgrammeFlags>{
        'institution-1': const ProgrammeFlags(exhibitions: 1, events: 1),
      },
    ).single;
    state.rendered
      ..clear()
      ..add(rendered(flagged));
    await tester.runAsync(() => engine.syncMarkers(themeProvider: theme));
    final after = lastFeature();

    expect(manager.markerCollections, hasLength(2),
        reason: 'the flag change is written to the source');
    expect(after['markerId'], before['markerId']);
    expect(after['icon'], isNot(before['icon']));
    expect(after['icon'].toString(), contains('_flxe'));
    expect(after['iconSelected'].toString(), contains('_flxe'));
    expect(controller.addedImageIds, contains(after['icon']));
    expect(controller.addedImageIds, contains(after['iconSelected']));
    expect(host.registeredMapImages, contains(after['icon']));
  });
}
