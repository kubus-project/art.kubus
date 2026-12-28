import 'dart:async';
import 'dart:developer' as dev;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../features/map/map_layers_manager.dart';
import '../../../models/art_marker.dart';
import '../../../models/map_marker_overview.dart';
import '../../../providers/artwork_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../providers/themeprovider.dart';
import '../../../services/settings_service.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/artwork_media_resolver.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/map_marker_icon_ids.dart';
import '../../../utils/map_performance_debug.dart';
import '../../../utils/maplibre_style_utils.dart';
import '../../../widgets/art_marker_cube.dart';
import '../../../widgets/map_marker_style_config.dart';
import '../../../widgets/map/marker_model.dart';
import '../../../widgets/map/marker_selection_detail.dart';
import '../shared/map_screen_shared_helpers.dart';
import '../../../widgets/map/kubus_map_marker_features.dart';
import '../../../widgets/map/kubus_map_marker_geojson_builder.dart';
import '../../../widgets/map/kubus_map_marker_rendering.dart';
import '../controller/kubus_map_controller.dart';
import '../shared/map_cluster_transition.dart';
import '../shared/gang_presence.dart';
import '../shared/map_marker_collision_config.dart';
import '../shared/map_marker_lod.dart';
import 'kubus_cover_perf_probe.dart';
import 'kubus_cover_work_gate.dart';
import 'kubus_marker_cover_loader.dart';

/// What the marker sync engine needs from its hosting map screen `State`.
///
/// Both `MapScreen` and `DesktopMapScreen` implement this; the engine owns
/// the (previously duplicated) marker sync orchestration. Behavioral
/// divergences between the two screens are deliberate host choices —
/// notably [sortClustersBySizeDesc] (mobile `true`, desktop `false`).
abstract class KubusMapMarkerSyncHost {
  ml.MapLibreMapController? get mapController;
  bool get styleInitialized;

  /// Whether the hosting `State` is still mounted.
  bool get hostMounted;

  /// Context used to resolve theme/scheme/roles at sync time.
  BuildContext get hostContext;

  Set<String> get managedSourceIds;
  MapLayersManager? get layersManager;
  String get markerSourceId;
  KubusMapController get kubusMapController;
  Set<String> get registeredMapImages;

  /// Camera zoom the sync pipeline builds level of detail for (screens track
  /// this in different fields: `_lastZoom` on mobile, `_cameraZoom` on
  /// desktop).
  double get syncZoom;

  /// Zoom marker grouping is evaluated at: [syncZoom] with the shared regroup
  /// gate's hysteresis applied, so grouping does not flip back and forth while
  /// the camera jitters around a boundary (see `KubusMarkerRegroupGate`).
  double get clusterTopologyZoom;

  /// The low-zoom overview to draw instead of detailed markers, or null when
  /// detailed markers are showing. See `KubusMapOverviewController`.
  MapMarkerOverview? get markerOverview;

  double get clusterMaxZoom;
  bool get sortClustersBySizeDesc;

  /// Label used in debug logging / perf timelines ('MapScreen', ...).
  String get debugLabel;

  int clusterGridLevelForZoom(double zoom);
  double markerPixelRatio();
  Color resolveArtMarkerBaseColor(
    ArtMarker marker,
    ThemeProvider themeProvider,
  );

  /// Called after each successful GeoJSON source write (debug counters).
  void onMarkerSourceWrite();

  /// A cover image finished loading and was registered: the marker source
  /// should be rebuilt so the cover appears.
  void requestMarkerResync();

  /// Called after the 2D marker sync completes (3D cube sync, pending
  /// marker refresh, ...). May be a no-op.
  Future<void> afterMarkerSync(ThemeProvider themeProvider);
}

/// Shared marker sync orchestration for the mobile and desktop map screens.
///
/// Ported behavior-preserving from the duplicated `_syncMapMarkers*` /
/// `_preregisterMarkerIcons` / `_markerFeatureFor` / `_clusterFeatureFor`
/// method families (see docs/superpowers/specs/2026-07-11-map-marker-engine-design.md).
class KubusMapMarkerSyncEngine {
  KubusMapMarkerSyncEngine(this.host,
      {KubusMarkerCoverLoader? coverLoader, int Function()? nowMs})
      : _coverLoader = coverLoader ?? KubusMarkerCoverLoader(),
        _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch) {
    SettingsService.showAnimals.addListener(_onGangPreferenceChanged);
  }
  final int Function() _nowMs;

  final KubusMapMarkerSyncHost host;

  double get _iconPixelRatio => kIsWeb
      ? host.kubusMapController.symbolRasterPixelRatio
      : host.markerPixelRatio();
  final restingModel = ValueNotifier<RestingModel?>(null);
  RestingModel? _lastStructure;

  void pauseDetails() {
    if (!_disposed) restingModel.value = null;
  }

  void resumeDetails() {
    if (!_disposed &&
        host.styleInitialized &&
        host.markerOverview == null &&
        host.kubusMapController.selectedMarkerId == null &&
        _topologyStyleEpoch == host.kubusMapController.styleEpoch) {
      restingModel.value = _lastStructure;
    }
  }

  Future<Offset?> projectStructure(RestingModel model) async {
    final map = host.mapController;
    final owner = host.kubusMapController;
    final epoch = owner.styleEpoch;
    bool current() =>
        !_disposed &&
        host.hostMounted &&
        host.styleInitialized &&
        host.markerOverview == null &&
        identical(host.mapController, map) &&
        epoch == owner.styleEpoch &&
        _topologyStyleEpoch == epoch &&
        model == restingModel.value &&
        !owner.cameraIsMoving &&
        owner.selectedMarkerId == null;
    if (map == null || !current()) return null;
    try {
      final p = await map.toScreenLocation(ml.LatLng(model.lat, model.lng));
      if (!current()) return null;
      return KubusMapController.overlayPoint(
          Offset(p.x.toDouble(), p.y.toDouble()),
          platform: defaultTargetPlatform,
          web: kIsWeb,
          devicePixelRatio: owner.viewPixelRatio?.call() ?? 1);
    } catch (_) {
      // The style or platform view can be replaced during projection.
      return null;
    }
  }

  final KubusMarkerCoverLoader _coverLoader;
  late final KubusCoverWorkGate _coverGate = KubusCoverWorkGate(
    isPaced: () => host.kubusMapController.cameraIsMoving,
  );

  /// How far below the cluster threshold individual-marker artwork is warmed
  /// (see [syncMarkers]): one zoom level, i.e. the city-scale approach.
  static const double markerIconWarmBand = 1.0;

  /// The icon warm-up in flight, if any (see [syncMarkers]). Icon
  /// pre-registration checks the registered set only before each asynchronous
  /// render, so two overlapping runs would rasterise and add the same icons.
  Future<void>? _iconWarmup;

  // Direct sync calls can overlap while sharing a controller and style epoch.
  // The source pipeline is latest-request-wins; long-lived icon/cover asset
  // work remains guarded only by controller/style freshness below.
  int _sourceSyncGeneration = 0;
  bool _disposed = false;
  int _topologyStyleEpoch = -1;

  // MapLibre has no image removal, so both append-only image pools share one
  // style-epoch budget. A replacement budget object keeps stale completions
  // from charging the newly loaded style.
  KubusMarkerImageRegistrationBudget _registrationBudget =
      KubusMarkerImageRegistrationBudget();
  final Map<String, int> _coverRevealStarted = {};

  /// The markers the latest plan wants a cover for. A cover that finishes
  /// loading after the camera has moved on is dropped, never drawn offscreen.
  Set<String> _wantedCoverIds = const <String>{};
  int _coverEpoch = -1;
  final Set<String> _pendingCoverKeys = <String>{};
  final KubusCoverUrlCache _coverUrls = KubusCoverUrlCache();

  /// Cover images registered in the current style epoch (debug / evidence).
  int get coverImagesRegistered => _registrationBudget.coverImageCount;
  int get coverImagePixelBytesRegistered =>
      _registrationBudget.coverPixelBytesRegistered;
  int get streetImagesRegistered => _registrationBudget.streetImageCount;
  int get streetImagePixelBytesRegistered =>
      _registrationBudget.streetPixelBytesRegistered;
  int get registeredImagePixelBytes =>
      _registrationBudget.totalPixelBytesRegistered;

  void dispose() {
    _disposed = true;
    SettingsService.showAnimals.removeListener(_onGangPreferenceChanged);
    restingModel.dispose();
    gangPresence.dispose();
    _sourceSyncGeneration += 1;
    _topologyFrameTimer?.cancel();
    _clusterTransition.reset();
    _coverGate.dispose();
    _coverLoader.dispose();
    _coverUrls.dispose();
  }

  void _onGangPreferenceChanged() {
    if (_disposed) return;
    host.requestMarkerResync();
  }

  late final _clusterTransition = KubusClusterTopologyTransition(
    durationMs: MapMarkerCollisionConfig.entryRegroupDurationMs,
    nowMs: _nowMs,
  );
  Timer? _topologyFrameTimer;

  Future<void> syncMarkersSafe({required ThemeProvider themeProvider}) async {
    try {
      await syncMarkers(themeProvider: themeProvider);
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('${host.debugLabel}: syncMarkers failed: $e');
      }
    }
  }

  Future<void> syncMarkers({required ThemeProvider themeProvider}) async {
    if (_disposed) return;
    final controller = host.mapController;
    if (controller == null) return;
    final mapController = host.kubusMapController;
    if (!host.styleInitialized) return;
    if (!host.managedSourceIds.contains(host.markerSourceId)) return;
    if (!host.hostMounted) return;
    final styleEpoch = mapController.styleEpoch;
    if (_topologyStyleEpoch != styleEpoch) {
      pauseDetails();
      _lastStructure = null;
      _topologyStyleEpoch = styleEpoch;
      _clusterTransition.reset();
      _topologyFrameTimer?.cancel();
      _topologyFrameTimer = null;
    }
    final sourceGeneration = ++_sourceSyncGeneration;
    bool isFresh() =>
        !_disposed &&
        host.hostMounted &&
        host.styleInitialized &&
        identical(host.mapController, controller) &&
        identical(host.kubusMapController, mapController) &&
        mapController.styleEpoch == styleEpoch;
    bool isCurrentSource() =>
        isFresh() && sourceGeneration == _sourceSyncGeneration;

    final dev.TimelineTask? timeline = MapPerformanceDebug.isEnabled
        ? (dev.TimelineTask()..start('${host.debugLabel}.syncMapMarkers'))
        : null;

    try {
      final scheme = Theme.of(host.hostContext).colorScheme;
      final roles = KubusColorRoles.of(host.hostContext);
      final media = MediaQuery.maybeOf(host.hostContext);
      final reduceMotion = media?.disableAnimations == true ||
          media?.accessibleNavigation == true;
      final isDark = themeProvider.isDarkMode;

      final zoom = host.syncZoom;
      final topologyZoom = host.clusterTopologyZoom;
      final useClustering = topologyZoom < host.clusterMaxZoom &&
          !host.kubusMapController.hasExpandedSameLocation;
      final useCrowding =
          topologyZoom >= MapMarkerCollisionConfig.crowdingStackMinZoom &&
              !host.kubusMapController.hasExpandedSameLocation;
      final renderedMarkers = host.kubusMapController.buildRenderedMarkers();
      final visibleMarkers = renderedMarkers
          .map((m) => modelRecord(m.marker))
          .toList(growable: false);
      final renderById = <String, KubusRenderedMarker>{
        for (final marker in renderedMarkers) marker.marker.id: marker,
      };
      final geoMarkers = [
        for (var i = 0; i < renderedMarkers.length; i++)
          visibleMarkers[i].copyWith(position: renderedMarkers[i].position),
      ];

      // Far zoom keeps singles as diamonds and groups as count stacks.
      // Mid and close zoom use the canonical individual marker.
      // Close: a bounded set of markers carry their artwork cover inside the
      // canonical geometry. The selected marker is pinned out of clusters at
      // every level so it can never be absorbed into a count badge.
      final needsArtwork = KubusMarkerLod.needsMarkerArtwork(zoom);
      final selectedId = host.kubusMapController.selectedMarkerId;
      final measuredViewportMarkerIds =
          mapController.streetImageVisibleMarkerIds;
      final streetImageMarkerIds = <String>{
        if (measuredViewportMarkerIds != null) ...measuredViewportMarkerIds,
        if (measuredViewportMarkerIds != null && selectedId != null) selectedId,
      };
      final pinned = <String>{
        if (selectedId != null && selectedId.isNotEmpty) selectedId,
      };
      if (_coverEpoch != styleEpoch) {
        _coverEpoch = styleEpoch;
        _registrationBudget = KubusMarkerImageRegistrationBudget();
        _coverRevealStarted.clear();
        _pendingCoverKeys.clear();
      }

      // World and region zoom draw the server's exact aggregate nodes, not a
      // nearest-first slice of detailed markers, and do not cluster them again:
      // they already are the regional groups.
      // The overview is drawn for as long as the host holds one. That is the
      // live overview, and also the one kept while detailed markers load after
      // the camera crossed the exit zoom: switching on the zoom alone emptied
      // the source for the length of the fetch.
      final overview = host.markerOverview;
      if (overview != null) {
        _lastStructure = null;
        pauseDetails();
        await _syncGangPresence(
          mapController: controller,
          renderedMarkers: renderedMarkers,
          zoom: zoom,
          styleEpoch: styleEpoch,
          coverMarkerIds: const <String>{},
          isFresh: isFresh,
          forceEmpty: true,
        );
        if (!isCurrentSource()) return;
        await _syncOverview(
          overview: overview,
          themeProvider: themeProvider,
          scheme: scheme,
          roles: roles,
          isDark: isDark,
          zoom: zoom,
          pinned: pinned,
          renderedMarkers: renderedMarkers,
          reduceMotion: reduceMotion,
          controller: controller,
          shouldAbort: () => !isFresh(),
          isCurrentSource: isCurrentSource,
        );
        return;
      }

      final coverPlan = _planCovers(
        zoom: zoom,
        rendered: renderedMarkers,
        selectedId: selectedId,
        isDark: isDark,
        scheme: scheme,
        roles: roles,
        themeProvider: themeProvider,
        styleEpoch: styleEpoch,
        controller: controller,
        shouldAbort: () => !isFresh(),
      );

      // A warm-up still rendering these icons finishes first, so the same icon
      // is never rasterised twice.
      final warmup = _iconWarmup;
      if (warmup != null) await warmup;
      if (!isCurrentSource()) return;

      // Pre-register all needed icons in parallel to avoid waterfall.
      await preregisterIcons(
        markers: needsArtwork
            ? visibleMarkers
            : visibleMarkers
                .where((marker) => pinned.contains(marker.id))
                .toList(growable: false),
        themeProvider: themeProvider,
        scheme: scheme,
        roles: roles,
        isDark: isDark,
        useClustering: needsArtwork && useClustering,
        useCrowding: needsArtwork && useCrowding,
        zoom: topologyZoom,
        drawnZoom: zoom,
        streetImageMarkerIds: streetImageMarkerIds,
        pinnedMarkerIds: pinned,
        controller: controller,
        shouldAbort: () => !isFresh(),
      );
      if (!isCurrentSource()) return;

      if (!needsArtwork) {
        for (final type in geoMarkers.map((m) => m.displayType).toSet()) {
          await _ensureDiamond(type, isDark, controller, () => !isFresh());
          if (!isCurrentSource()) return;
        }
      }
      RestingModel? structure;
      var nearest = double.infinity;
      final features = await kubusBuildMarkerFeatureList(
        markers: geoMarkers,
        useClustering: useClustering,
        useCrowding: useCrowding,
        zoom: topologyZoom,
        clusterGridLevelForZoom: host.clusterGridLevelForZoom,
        sortClustersBySizeDesc: host.sortClustersBySizeDesc,
        shouldAbort: () => !isFresh(),
        pinnedMarkerIds: pinned,
        buildMarkerFeature: (marker) {
          if (!pinned.contains(marker.id) &&
              (renderById[marker.id]?.entryOpacity ?? 0) <= 0 &&
              !mapController.visibleMarkerIds.contains(marker.id)) {
            return Future.value(<String, dynamic>{});
          }
          if (!needsArtwork && !pinned.contains(marker.id)) {
            return Future<Map<String, dynamic>>.value(
              kubusFarMarkerFeature(
                marker: marker,
                colorHex: MapLibreStyleUtils.hexRgb(
                  host.resolveArtMarkerBaseColor(marker, themeProvider),
                ),
                blankIconId: _diamondId(marker.displayType, isDark),
                entryScale: renderById[marker.id]?.entryScale ?? 1.0,
                entryOpacity: renderById[marker.id]?.entryOpacity ?? 1.0,
                spiderfied: renderById[marker.id]?.isSpiderfied ?? false,
                coordinateKey: renderById[marker.id]?.sameCoordinateKey,
                entrySerial: renderById[marker.id]?.entrySerial ?? 0,
              ),
            );
          }
          // Choose only an actual single model, never a hidden or grouped
          // point. Use the same enriched marker and spider position as the pin.
          if (!reduceMotion &&
              needsArtwork &&
              selectedId == null &&
              mapController.visibleMarkerIds.contains(marker.id)) {
            final key = MarkerModel.forMarker(marker).key;
            if (key == 'event-1' ||
                key.contains('-installation-') ||
                key.contains('-sculpture-')) {
              final center = mapController.camera.center;
              final dx = marker.position.longitude - center.longitude;
              final dy = marker.position.latitude - center.latitude;
              final distance = dx * dx + dy * dy;
              if (distance < nearest) {
                nearest = distance;
                structure = (
                  id: marker.id,
                  model: key,
                  lat: marker.position.latitude,
                  lng: marker.position.longitude
                );
              }
            }
          }
          return markerFeatureFor(
            marker: marker,
            renderMarker: renderById[marker.id],
            themeProvider: themeProvider,
            scheme: scheme,
            roles: roles,
            isDark: isDark,
            zoom: zoom,
            cover: coverPlan[marker.id],
            controller: controller,
            shouldAbort: () => !isFresh(),
          );
        },
        buildClusterFeature: (cluster) {
          // Group using the complete data first, so panning cannot move a
          // cluster's centroid/count. Omit only wholly invisible source nodes.
          if (kubusClusterEntryValues(cluster, renderById).opacity <= 0 &&
              !cluster.markers.any((marker) =>
                  mapController.visibleMarkerIds.contains(marker.id))) {
            return Future.value(<String, dynamic>{});
          }
          return clusterFeatureFor(
            cluster: cluster,
            scheme: scheme,
            roles: roles,
            isDark: isDark,
            renderById: renderById,
            controller: controller,
            shouldAbort: () => !isFresh(),
          );
        },
      );
      if (!isCurrentSource()) return;
      final crowdPrefix = '${mapController.tapConfig.clusterIdPrefix}crowd:';
      final crowdMemberIdsByFeatureId = <String, List<String>>{};
      for (final feature in features) {
        final properties = feature['properties'];
        if (properties is! Map) continue;
        final featureId = (feature['id'] ?? properties['id'])?.toString();
        if (featureId == null || !featureId.startsWith(crowdPrefix)) continue;
        final rawMemberIds = properties['clusterMemberIds'];
        if (rawMemberIds is! List) continue;
        crowdMemberIdsByFeatureId[featureId] = <String>[
          for (final rawId in rawMemberIds) rawId.toString(),
        ];
      }
      mapController.setRenderedCrowdStackMemberIds(crowdMemberIdsByFeatureId);

      await _publishVisualFrame(features,
          reduceMotion: reduceMotion, isCurrentSource: isCurrentSource);

      if (!isCurrentSource()) return;
      await _syncGangPresence(
        mapController: controller,
        renderedMarkers: renderedMarkers,
        zoom: zoom,
        styleEpoch: styleEpoch,
        coverMarkerIds: coverPlan.keys.toSet(),
        isFresh: isFresh,
      );
      if (!isCurrentSource()) return;
      _lastStructure = structure;
      if (structure == null || mapController.cameraIsMoving) {
        pauseDetails();
      } else {
        resumeDetails();
      }
      await host.afterMarkerSync(themeProvider);
      if (!isCurrentSource()) return;

      // Close to the street threshold the next zoom-in dissolves the clusters
      // into individual markers. Their artwork (one icon per category, tier
      // and theme, plus the same-coordinate stacks) is rasterised now, while
      // the camera rests, so the crossing itself only rewrites the source:
      // rasterising it there was the longest task of the whole transition.
      // One warm-up at a time, for the style it was started in.
      if (needsArtwork &&
          useClustering &&
          _iconWarmup == null &&
          topologyZoom >= host.clusterMaxZoom - markerIconWarmBand &&
          !host.kubusMapController.cameraIsMoving &&
          host.kubusMapController.styleEpoch == styleEpoch) {
        late final Future<void> run;
        run = preregisterIcons(
          markers: visibleMarkers,
          themeProvider: themeProvider,
          scheme: scheme,
          roles: roles,
          isDark: isDark,
          useClustering: false,
          zoom: topologyZoom,
          pinnedMarkerIds: pinned,
          controller: controller,
          shouldAbort: () => !isFresh(),
        ).catchError((Object _) {}).whenComplete(() {
          if (identical(_iconWarmup, run)) _iconWarmup = null;
        });
        _iconWarmup = run;
      }

      // Marker artwork depends on the zoom this pass was built for. If the
      // camera moved across a level-of-detail boundary meanwhile, the source
      // now holds the wrong artwork, so rebuild once for the current zoom.
      final settledZoom = host.syncZoom;
      if (KubusMarkerLod.needsMarkerArtwork(settledZoom) != needsArtwork ||
          KubusMarkerLod.coverStageForZoom(settledZoom) !=
              KubusMarkerLod.coverStageForZoom(zoom)) {
        host.requestMarkerResync();
      }
    } finally {
      timeline?.finish();
    }
  }

  /// The animals on the map right now, or null. Set only after the layer has
  /// taken them, so the tip and the drawing cannot disagree.
  final ValueNotifier<GangPresence?> gangPresence =
      ValueNotifier<GangPresence?>(null);
  int _gangStyleEpoch = -1;
  bool _gangDrawn = false;

  Future<void> _syncGangPresence({
    required ml.MapLibreMapController mapController,
    required List<KubusRenderedMarker> renderedMarkers,
    required double zoom,
    required int styleEpoch,
    required Set<String> coverMarkerIds,
    required bool Function() isFresh,
    bool forceEmpty = false,
  }) async {
    final layers = host.layersManager;
    if (layers == null || !isFresh()) return;
    if (_gangStyleEpoch != styleEpoch) {
      // A new style holds neither the layer nor its images.
      _gangStyleEpoch = styleEpoch;
      _gangDrawn = false;
      gangPresence.value = null;
    }

    final plan = forceEmpty || !SettingsService.showAnimals.value
        ? null
        : await _planGang(
            mapController: mapController,
            renderedMarkers: renderedMarkers,
            zoom: zoom,
            coverMarkerIds: coverMarkerIds,
          );
    if (!isFresh()) return;

    if (plan != null) {
      final images = <String, Uint8List>{};
      try {
        for (final animal in plan.presence.animals) {
          final (width, height) = gangSpriteDeviceSize(plan.cell);
          final id = '${gangSpriteImageId(animal)}_${width}x$height';
          images[id] = await _loadGangSprite(animal, width, height);
          if (!isFresh()) return;
        }
      } catch (error) {
        if (kDebugMode) {
          AppConfig.debugPrint(
              'Could not load gang sprite: ${error.runtimeType}');
        }
        images.clear();
      }
      if (images.isNotEmpty) {
        final drawn = await layers.syncGangPresence(
          styleEpoch: styleEpoch,
          featureCollection: plan.featureCollection,
          images: images,
          properties: MapLayersManager.gangSymbolProperties(),
        );
        if (!isFresh()) return;
        _gangDrawn = drawn;
        gangPresence.value = drawn ? plan.presence : null;
        return;
      }
    }

    gangPresence.value = null;
    if (!_gangDrawn) return;
    _gangDrawn = false;
    await layers.syncGangPresence(
      styleEpoch: styleEpoch,
      featureCollection: <String, dynamic>{
        'type': 'FeatureCollection',
        'features': <Map<String, dynamic>>[],
      },
      images: const <String, Uint8List>{},
      properties: MapLayersManager.gangSymbolProperties(),
    );
  }

  /// One venue: the selected one, else the eligible one nearest the middle of
  /// the view.
  Future<_GangPlan?> _planGang({
    required ml.MapLibreMapController mapController,
    required List<KubusRenderedMarker> renderedMarkers,
    required double zoom,
    required Set<String> coverMarkerIds,
  }) async {
    final owner = host.kubusMapController;
    final pitchScale = owner.camera.pitch > 0.01
        ? MapMarkerStyleConfig.pitchedSymbolScale
        : 1.0;
    final markerWidth = MapMarkerStyleConfig.symbolSquareWidthPx(
      zoom,
      institution: true,
      pitched: pitchScale != 1.0,
    );
    if (markerWidth <= 60) return null;

    InstitutionProvider? institutions;
    try {
      institutions = host.hostContext.read<InstitutionProvider>();
    } on ProviderNotFoundException {
      // The marker alone names the venue and its kind.
    }

    final selectedId = owner.selectedMarkerId;
    final visibleIds = owner.visibleMarkerIds;
    final stacked = <String, int>{};
    for (final rendered in renderedMarkers) {
      stacked.update(rendered.sameCoordinateKey, (count) => count + 1,
          ifAbsent: () => 1);
    }
    final candidates = <_GangVenueCandidate>[];
    for (final rendered in renderedMarkers) {
      final marker = rendered.marker;
      final venueId = marker.subjectId?.trim() ?? '';
      if (marker.type != ArtMarkerType.institution ||
          venueId.isEmpty ||
          rendered.entryOpacity <= 0 ||
          (!rendered.isSpiderfied &&
              stacked[rendered.sameCoordinateKey]! > 1) ||
          (!visibleIds.contains(marker.id) && marker.id != selectedId) ||
          // A marker showing its photograph never has an animal beside it.
          coverMarkerIds.contains(marker.id)) {
        continue;
      }
      final institution = institutions?.getInstitutionById(venueId);
      final kind = institution?.institutionKind?.name ??
          (marker.metadata?['institutionKind'] ?? marker.subjectCategory ?? '')
              .toString();
      final name = institution?.name ?? marker.name;
      final model = MarkerModel.forMarker(marker).key;
      if (!gangVenueKindMayCarry(kind) ||
          gangExcludedVenueReasons.containsKey(venueId) ||
          gangVenueNameIsGrave(name) ||
          gangVenueNameIsGrave(marker.name) ||
          gangStepOffsetsForModel(model) == null) {
        continue;
      }
      candidates.add(_GangVenueCandidate(
        rendered: rendered,
        venueId: venueId,
        name: name,
        kind: kind,
        modelKey: model,
      ));
    }
    if (candidates.isEmpty) return null;

    final media = MediaQuery.maybeOf(host.hostContext);
    final devicePixelRatio =
        owner.viewPixelRatio?.call() ?? media?.devicePixelRatio ?? 1;
    final reduceMotion = media?.disableAnimations ?? false;
    final viewport = media?.size ?? Size.zero;

    _GangVenueCandidate? chosen;
    for (final candidate in candidates) {
      if (candidate.rendered.marker.id == selectedId) chosen = candidate;
    }
    chosen ??= candidates.length == 1
        ? candidates.single
        : await _nearestGangVenue(
            candidates,
            mapController,
            center: Offset(viewport.width / 2, viewport.height / 2),
            devicePixelRatio: devicePixelRatio,
          );
    if (chosen == null) return null;

    final animals = gangAnimalsForVenue(
      venueId: chosen.venueId,
      venueName: chosen.name,
      localDay: DateTime.now(),
      recordedKind: chosen.kind,
      markerModelKey: chosen.modelKey,
      showGang: SettingsService.showAnimals.value,
      reduceMotion: reduceMotion,
    );
    if (animals.isEmpty) return null;
    final featureCollection = gangPresenceFeatureCollection(
      venueId: chosen.venueId,
      longitude: chosen.rendered.position.longitude,
      latitude: chosen.rendered.position.latitude,
      markerModelKey: chosen.modelKey,
      animals: animals,
      pitchScale: pitchScale,
      markerWidthPx: markerWidth,
      devicePixelRatio: devicePixelRatio,
    );
    if ((featureCollection['features'] as List).isEmpty) return null;
    return _GangPlan(
      presence: GangPresence(
        markerId: chosen.rendered.marker.id,
        venueId: chosen.venueId,
        animals: animals,
        modelKey: chosen.modelKey,
      ),
      featureCollection: featureCollection,
      cell: gangCellDevicePx(markerWidth, devicePixelRatio),
    );
  }

  final Map<String, Future<Uint8List>> _gangSprites =
      <String, Future<Uint8List>>{};

  /// The one-pixel-per-cell drawing redrawn at its size on this screen without
  /// filtering, so MapLibre has nothing left to smooth.
  Future<Uint8List> _loadGangSprite(GangAnimal animal, int width, int height) =>
      _gangSprites.putIfAbsent('${animal.name}:$width', () async {
        final data = await rootBundle.load(gangSpriteAssetPath(animal));
        final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        final ui.Image source;
        try {
          source = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(
          source,
          Rect.fromLTWH(
              0, 0, source.width.toDouble(), source.height.toDouble()),
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          Paint()
            ..filterQuality = width < source.width
                ? FilterQuality.medium
                : FilterQuality.none,
        );
        final picture = recorder.endRecording();
        final scaled = await picture.toImage(width, height);
        final png = await scaled.toByteData(format: ui.ImageByteFormat.png);
        picture.dispose();
        source.dispose();
        scaled.dispose();
        return png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      });

  Future<_GangVenueCandidate?> _nearestGangVenue(
    List<_GangVenueCandidate> candidates,
    ml.MapLibreMapController mapController, {
    required Offset center,
    required double devicePixelRatio,
  }) async {
    var closestDistance = double.infinity;
    _GangVenueCandidate? closest;
    for (final candidate in candidates) {
      try {
        final point = await mapController.toScreenLocation(ml.LatLng(
          candidate.rendered.position.latitude,
          candidate.rendered.position.longitude,
        ));
        if (!host.hostMounted || !host.styleInitialized) return null;
        final distance = (KubusMapController.overlayPoint(
                    Offset(point.x.toDouble(), point.y.toDouble()),
                    platform: defaultTargetPlatform,
                    web: kIsWeb,
                    devicePixelRatio: devicePixelRatio) -
                center)
            .distanceSquared;
        if (distance < closestDistance) {
          closestDistance = distance;
          closest = candidate;
        }
      } catch (_) {
        // A style transition invalidates screen projection; the next sync owns it.
        return null;
      }
    }
    return closest;
  }

  /// Draws a count stack per overview node, plus the selected marker
  /// pinned out of every node so it is never swallowed into an aggregate.
  Future<void> _syncOverview({
    required MapMarkerOverview overview,
    required ThemeProvider themeProvider,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    required double zoom,
    required Set<String> pinned,
    required List<KubusRenderedMarker> renderedMarkers,
    required bool reduceMotion,
    required ml.MapLibreMapController controller,
    required bool Function() shouldAbort,
    required bool Function() isCurrentSource,
  }) async {
    final blankIconId = host.kubusMapController.ids.layers.markerHitboxImageId;
    // The map's content-layer toggles apply to the overview through each node's
    // type breakdown: a node shows only the markers of the visible types, and
    // disappears when none remain.
    bool typeIsVisible(String type) => host.kubusMapController
        .isMarkerTypeVisible(ArtMarker.parseMarkerType(type, null));
    final nodes = <MapMarkerOverviewNode>[
      for (final node in overview.nodes)
        if (node.restrictedTo(typeIsVisible) case final visible?) visible,
    ];
    final features = <Map<String, dynamic>>[];
    // Aggregates keep their stacks through the overview/detail handoff.
    for (final node in nodes) {
      final counts = <ArtMarkerType, int>{};
      final types = node.types.isEmpty
          ? <String, int>{node.dominantType: node.count}
          : node.types;
      for (final entry in types.entries) {
        final type = ArtMarker.parseMarkerType(entry.key, null);
        counts.update(type, (count) => count + entry.value,
            ifAbsent: () => entry.value);
      }
      final categories = counts.entries.toList()
        ..sort((a, b) {
          final count = b.value.compareTo(a.value);
          return count != 0 ? count : a.key.index.compareTo(b.key.index);
        });
      final breakdown = <KubusClusterCategory>[
        for (final entry in categories)
          KubusClusterCategory(type: entry.key, count: entry.value),
      ];
      final iconId = node.count == 1
          ? await _ensureDiamond(
              ArtMarker.parseMarkerType(node.dominantType, null),
              isDark,
              controller,
              shouldAbort)
          : MapMarkerIconIds.cluster(
              categorySignature:
                  'world_${kubusClusterCategorySignature(breakdown)}',
              label: '${node.count}',
              isDark: isDark,
            );
      if (shouldAbort()) return;
      if (!host.registeredMapImages.contains(iconId)) {
        final badges = <ClusterCategoryBadge>[
          for (final entry in categories.take(kKubusClusterMaxBadgeCategories))
            ClusterCategoryBadge(
              shape: ArtMapMarkerShape.forType(entry.key),
              color: AppColorUtils.markerSubjectColor(
                  markerType: entry.key.name, scheme: scheme, roles: roles),
              count: entry.value,
              icon: KubusMapMarkerHelpers.resolveArtMarkerIcon(entry.key),
            ),
        ];
        final bytes = await ArtMarkerCubeIconRenderer.renderClusterPng(
          overview: true,
          count: node.count,
          baseColor: badges.first.color,
          categories: badges,
          scheme: scheme,
          isDark: isDark,
          pixelRatio: _iconPixelRatio,
        );
        if (shouldAbort() || !isCurrentSource()) return;
        await controller.addImage(iconId, bytes);
        if (shouldAbort() || !isCurrentSource()) return;
        host.registeredMapImages.add(iconId);
      }
      features.add(kubusOverviewNodeFeature(
        node: node,
        blankIconId: blankIconId,
        artworkIconId: iconId,
        colorHex: MapLibreStyleUtils.hexRgb(
          AppColorUtils.markerSubjectColor(
            markerType: node.dominantType,
            scheme: scheme,
            roles: roles,
          ),
        ),
      ));
    }

    final pinnedRendered = renderedMarkers
        .where((rendered) => pinned.contains(rendered.marker.id))
        .toList(growable: false);
    if (pinnedRendered.isNotEmpty) {
      await preregisterIcons(
        markers: <ArtMarker>[for (final item in pinnedRendered) item.marker],
        themeProvider: themeProvider,
        scheme: scheme,
        roles: roles,
        isDark: isDark,
        useClustering: false,
        zoom: zoom,
        pinnedMarkerIds: pinned,
        controller: controller,
        shouldAbort: shouldAbort,
      );
      if (shouldAbort() || !isCurrentSource()) return;
      for (final rendered in pinnedRendered) {
        final feature = await markerFeatureFor(
          marker: rendered.marker.copyWith(position: rendered.position),
          renderMarker: rendered,
          themeProvider: themeProvider,
          scheme: scheme,
          roles: roles,
          isDark: isDark,
          zoom: zoom,
          controller: controller,
          shouldAbort: shouldAbort,
        );
        if (shouldAbort() || !isCurrentSource()) return;
        if (feature.isNotEmpty) features.add(feature);
      }
    }
    if (shouldAbort() || !isCurrentSource()) return;

    await _publishVisualFrame(features,
        reduceMotion: reduceMotion, isCurrentSource: isCurrentSource);
    if (shouldAbort() || !isCurrentSource()) return;
    await host.afterMarkerSync(themeProvider);
    if (shouldAbort() || !isCurrentSource()) return;

    // The overview may have been dropped (detailed markers arrived) while this
    // pass ran: rebuild once for what is current.
    if (!shouldAbort() && host.markerOverview == null) {
      host.requestMarkerResync();
    }
  }

  /// Reuses a canonical feature plan for animation frames. Camera/data/selection
  /// requests replace the plan; ticks never re-cluster, re-resolve covers or
  /// rasterise/register icons. Geometry still uses the supported source API.
  Future<void> _publishVisualFrame(List<Map<String, dynamic>> canonical,
      {required bool reduceMotion,
      required bool Function() isCurrentSource}) async {
    if (!isCurrentSource()) return;
    _topologyFrameTimer?.cancel();
    _topologyFrameTimer = null;
    final features = <Map<String, dynamic>>[
      for (final feature in canonical)
        {
          ...feature,
          'geometry': Map<String, dynamic>.from(feature['geometry'] as Map),
          'properties': Map<String, dynamic>.from(feature['properties'] as Map),
        },
    ];
    var coverActive = false;
    for (final feature in features) {
      final properties = feature['properties'] as Map;
      final icon = properties['coverIcon'];
      if (icon is! String) continue;
      final started = _coverRevealStarted.putIfAbsent(icon, _nowMs);
      final progress = reduceMotion
          ? 1.0
          : ((_nowMs() - started) / 220).clamp(0.0, 1.0).toDouble();
      properties['coverReveal'] = progress;
      coverActive = coverActive || progress < 1;
    }
    final topologyActive =
        _clusterTransition.apply(features, reduceMotion: reduceMotion);
    final manager = host.kubusMapController.layersManager;
    if (manager == null || !isCurrentSource()) return;
    final didWrite = await manager.upsertMarkerData({
      'type': 'FeatureCollection',
      'features': features,
    });
    if (!isCurrentSource()) return;
    if (didWrite) host.onMarkerSourceWrite();
    if (topologyActive || coverActive) {
      _topologyFrameTimer = Timer(const Duration(milliseconds: 32), () {
        _topologyFrameTimer = null;
        unawaited(_publishVisualFrame(canonical,
                reduceMotion: reduceMotion, isCurrentSource: isCurrentSource)
            .catchError((Object error) {
          if (kDebugMode) {
            AppConfig.debugPrint(
                '${host.debugLabel}: transition paint failed: $error');
          }
        }));
      });
    }
  }

  /// Pre-registers marker icons in batched parallel to avoid waterfall.
  /// This renders icons concurrently (up to a batch limit) before the main
  /// feature loop, so [markerFeatureFor] finds them already cached.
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
  }) async {
    final activeController = controller ?? host.mapController;
    if (activeController == null) return;
    final abort = shouldAbort ?? () => !host.hostMounted;
    if (abort()) return;
    final budget = _registrationBudget;

    await kubusPreregisterMarkerIcons(
      pinnedMarkerIds: pinnedMarkerIds,
      controller: activeController,
      registeredMapImages: host.registeredMapImages,
      markers: markers,
      isDark: isDark,
      useClustering: useClustering,
      useCrowding: useCrowding,
      zoom: zoom,
      drawnZoom: drawnZoom,
      streetImageMarkerIds: streetImageMarkerIds,
      registrationBudget: budget,
      clusterGridLevelForZoom: host.clusterGridLevelForZoom,
      sortClustersBySizeDesc: host.sortClustersBySizeDesc,
      scheme: scheme,
      roles: roles,
      pixelRatio: _iconPixelRatio,
      resolveMarkerIcon: KubusMapMarkerHelpers.resolveArtMarkerIcon,
      resolveMarkerBaseColor: (marker) =>
          host.resolveArtMarkerBaseColor(marker, themeProvider),
      shouldAbort: abort,
    );
  }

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
    final activeController = controller ?? host.mapController;
    if (activeController == null) return const <String, dynamic>{};
    final abort = shouldAbort ?? () => !host.hostMounted;
    if (abort()) return const <String, dynamic>{};
    final media = MediaQuery.maybeOf(host.hostContext);
    final reduceMotion =
        media?.disableAnimations == true || media?.accessibleNavigation == true;

    final feature = await kubusMarkerFeatureFor(
      controller: activeController,
      registeredMapImages: host.registeredMapImages,
      marker: marker,
      zoom: zoom,
      isDark: isDark,
      scheme: scheme,
      roles: roles,
      pixelRatio: _iconPixelRatio,
      shouldAbort: abort,
      resolveMarkerIcon: KubusMapMarkerHelpers.resolveArtMarkerIcon,
      resolveMarkerBaseColor: (m) =>
          host.resolveArtMarkerBaseColor(m, themeProvider),
      entryScale: renderMarker?.entryScale ?? 1.0,
      entryOpacity: renderMarker?.entryOpacity ?? 1.0,
      spiderfied: renderMarker?.isSpiderfied ?? false,
      coordinateKey: renderMarker?.sameCoordinateKey,
      entrySerial: renderMarker?.entrySerial ?? 0,
    );
    if (abort()) return const <String, dynamic>{};
    final properties = feature['properties'];
    if (cover != null && properties is Map<String, dynamic>) {
      // Fade a colocated cover over the canonical badge without restarting
      // entry, replacing its identity or changing its size/anchor/hitbox.
      properties['coverIcon'] = cover.base;
      properties['coverIconSelected'] = cover.selected ?? cover.base;
      final started = _coverRevealStarted.putIfAbsent(cover.base, _nowMs);
      properties['coverReveal'] = reduceMotion
          ? 1.0
          : ((_nowMs() - started) / 220).clamp(0.0, 1.0).toDouble();
    }
    return feature;
  }

  Future<Map<String, dynamic>> clusterFeatureFor({
    required KubusClusterBucket cluster,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required bool isDark,
    Map<String, KubusRenderedMarker>? renderById,
    ml.MapLibreMapController? controller,
    bool Function()? shouldAbort,
  }) async {
    final activeController = controller ?? host.mapController;
    if (activeController == null) return const <String, dynamic>{};
    final abort = shouldAbort ?? () => !host.hostMounted;
    if (abort()) return const <String, dynamic>{};

    final entry = kubusClusterEntryValues(cluster, renderById);
    final feature = await kubusClusterFeatureFor(
      controller: activeController,
      registeredMapImages: host.registeredMapImages,
      cluster: cluster,
      isDark: isDark,
      scheme: scheme,
      roles: roles,
      pixelRatio: _iconPixelRatio,
      shouldAbort: abort,
      resolveMarkerIcon: KubusMapMarkerHelpers.resolveArtMarkerIcon,
      entryScale: entry.scale,
      entryOpacity: entry.opacity,
    );
    if (abort()) return const <String, dynamic>{};
    return feature;
  }

  // -------------------------------------------------------------------------
  // Close-level artwork covers
  // -------------------------------------------------------------------------

  /// Physical width the cover is requested at and decoded to. The badge face
  /// is 44 logical px, so this is the face at the device pixel ratio plus a
  /// modest oversample (see [KubusMarkerLod.coverFetchWidthPx]); the resolver
  /// clamps the download near it (with long-edge headroom, see
  /// [_coverDownloadWidthPx]), never archival media, and the decode targets the
  /// short side instead of upscaling.
  double _coverRequestPixelRatio(double zoom) =>
      MapMarkerStyleConfig.coverFetchRasterPixelRatio(
        host.markerPixelRatio(),
        zoom,
      );

  int _coverFetchWidthPx(double zoom) =>
      KubusMarkerLod.coverFetchWidthPx(_coverRequestPixelRatio(zoom));

  /// Long-edge width the cover URL is clamped to. Wider than the decode target
  /// so a landscape source keeps its short side (see
  /// [KubusMarkerLod.coverDownloadWidthPx]).
  int _coverDownloadWidthPx(double zoom) =>
      KubusMarkerLod.coverDownloadWidthPx(_coverRequestPixelRatio(zoom));

  double _coverRasterPixelRatio() => kIsWeb
      ? MapMarkerStyleConfig.coverRasterPixelRatio(_iconPixelRatio)
      : MapMarkerStyleConfig.coverRasterPixelRatio(host.markerPixelRatio());

  int _coverImagePixelBytes(ArtMarker marker, double zoom) {
    final model = MarkerModel.forMarker(marker);
    return ArtMarkerCubeIconRenderer.modelPngPixelBytes(
      modelKey: model.image(selected: false, cover: true, zoom: zoom),
      marker: marker,
      pixelRatio: _coverRasterPixelRatio(),
    );
  }

  /// The overlay and the atlas must resolve the same linked artwork medium.
  ArtMarker modelRecord(ArtMarker marker) {
    final id = marker.artworkId;
    if (id == null || id.isEmpty) return marker;
    final work = Provider.of<ArtworkProvider?>(host.hostContext, listen: false)
        ?.getArtworkById(id);
    return work == null
        ? marker
        : MarkerModel.withWorkFields(marker, work.category, work.tags);
  }

  static String _diamondId(ArtMarkerType type, bool dark) =>
      'diamond_${type.name}_${dark ? "dark" : "light"}';

  Future<String> _ensureDiamond(ArtMarkerType type, bool dark,
      ml.MapLibreMapController controller, bool Function() shouldAbort) async {
    final id = _diamondId(type, dark);
    if (!host.registeredMapImages.contains(id)) {
      final bytes = await ArtMarkerCubeIconRenderer.renderModelPng(
          modelKey: '${type.name}-far',
          isDark: dark,
          pixelRatio: _iconPixelRatio);
      if (shouldAbort()) return id;
      await controller.addImage(id, bytes);
      if (!shouldAbort()) host.registeredMapImages.add(id);
    }
    return id;
  }

  String? _coverUrlFor(ArtMarker marker, {required int downloadWidth}) {
    if (!MarkerModel.forMarker(marker).hasPhotoPlane) return null;
    final width = downloadWidth;
    final artworkId = marker.artworkId;
    final artwork = artworkId == null || artworkId.isEmpty
        ? null
        : Provider.of<ArtworkProvider>(
            host.hostContext,
            listen: false,
          ).getArtworkById(artworkId);
    // The cached answer is only valid for the data it was resolved from.
    // Artwork hydration is asynchronous (a marker can be planned before its
    // artwork has arrived) and refreshed records carry new data, so the entry
    // is keyed by what the resolver reads, not by marker id alone. A marker
    // without a cover is remembered too, but only until that data changes.
    final signature = '${artwork?.id}|${artwork?.imageUrl}|'
        '${identityHashCode(artwork?.metadata)}|'
        '${identityHashCode(marker.metadata)}|$width';
    return _coverUrls.lookup(
      markerId: marker.id,
      signature: signature,
      resolve: () => ArtworkMediaResolver.resolveCover(
        artwork: artwork,
        metadata: marker.metadata,
        maxWidth: width,
      ),
    );
  }

  /// Plans a cover for every eligible individual marker in view (the selected
  /// one first) and returns the cover icon ids that are *already registered*
  /// for them.
  ///
  /// There is no cap on how many in-view markers get a cover: the number of
  /// concurrent downloads, decoded pixels, the decoded-image cache and the
  /// work done per idle are what stay bounded. Covers that still need loading
  /// are queued in the background (selected, promoted, then the rest spread
  /// across the viewport) and the host is asked to resync as each one lands,
  /// so a slow image never delays the canonical marker. Nothing here can remove a marker: no cover, a failed
  /// cover, an exhausted image pool or an unmounted host all leave the
  /// canonical badge in place.
  Map<String, KubusMarkerCoverIcons> _planCovers({
    required double zoom,
    required List<KubusRenderedMarker> rendered,
    required String? selectedId,
    required bool isDark,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required ThemeProvider themeProvider,
    required int styleEpoch,
    required ml.MapLibreMapController controller,
    required bool Function() shouldAbort,
  }) {
    final targetWidth = _coverFetchWidthPx(zoom);
    final downloadWidth = _coverDownloadWidthPx(zoom);
    final registrationBudget = _registrationBudget;
    if (!KubusMarkerLod.allowsSelectedCover(zoom)) {
      // No cover is wanted at this zoom: drop the demand, anything still
      // queued and the pins, so abandoned close-view work cannot keep running
      // (or keep the decoded cache enlarged) after the visitor zoomed out.
      _wantedCoverIds = const <String>{};
      _coverLoader.cancelPendingExcept(
        const <String>[],
        targetPx: targetWidth,
      );
      _coverLoader.setPinned(const <String>[], targetPx: targetWidth);
      return const <String, KubusMarkerCoverIcons>{};
    }
    final visible = host.kubusMapController.visibleMarkerIds;
    final countAt = <String, int>{};
    for (final item in rendered) {
      countAt.update(item.sameCoordinateKey, (v) => v + 1, ifAbsent: () => 1);
    }
    final candidates = <ArtMarker>[
      for (final item in rendered)
        if ((visible.contains(item.marker.id) ||
                item.marker.id == selectedId) &&
            // A same-coordinate stack is one cluster feature, not a marker.
            ((countAt[item.sameCoordinateKey] ?? 1) == 1 || item.isSpiderfied))
          modelRecord(item.marker),
    ];
    final failed = <String>{};
    for (final marker in candidates) {
      final url = _coverUrlFor(marker, downloadWidth: downloadWidth);
      if (url != null && _coverLoader.hasFailed(url)) failed.add(marker.id);
    }
    bool hasCover(ArtMarker marker) =>
        _coverUrlFor(marker, downloadWidth: downloadWidth) != null;
    // Below the display zoom only the selected marker (pinned out of
    // clustering) may show its cover; nearby covers are at most prefetched.
    final chosen = KubusMarkerLod.planCoverIds(
      candidates: candidates,
      selectedId: selectedId,
      zoom: zoom,
      hasCover: hasCover,
      failedIds: failed,
    );
    final warmUrls = _prefetchCovers(
      zoom: zoom,
      candidates: candidates,
      selectedId: selectedId,
      hasCover: hasCover,
      failed: failed,
      targetWidth: targetWidth,
      downloadWidth: downloadWidth,
    );

    final plan = <String, KubusMarkerCoverIcons>{};
    final byId = <String, ArtMarker>{
      for (final marker in candidates) marker.id: marker,
    };
    _wantedCoverIds = chosen.toSet();
    // A viewport change cancels queued loads for covers no longer wanted, so
    // the new view's covers are never queued behind the old one's.
    // The warm-up set of the prefetch stage is wanted too: at zoom 11.5-12.5
    // the display plan holds only the selection, and pruning to it would drop
    // the very prefetches that were just queued.
    _coverLoader.cancelPendingExcept([
      for (final id in chosen)
        if (byId[id] != null)
          if (_coverUrlFor(byId[id]!, downloadWidth: downloadWidth)
              case final url?)
            url,
      ...warmUrls,
    ], targetPx: targetWidth);
    // Covers in the active viewport that are not drawn into the map yet keep
    // their decoded image until they are; everything else (offscreen, old
    // zoom, stale size) stays evictable. Registered covers need no decoded
    // copy any more.
    _coverLoader.setPinned([
      for (final id in chosen)
        if (byId[id] != null &&
            !host.registeredMapImages.contains(
              MapMarkerIconIds.markerCover(
                markerId: '${id}_${MarkerModel.forMarker(byId[id]!).key}',
                coverHash:
                    (_coverUrlFor(byId[id]!, downloadWidth: downloadWidth) ??
                            '')
                        .hashCode,
                isDark: isDark,
                selected: false,
                flagKey: byId[id]!.programmeFlags.key,
              ),
            ))
          if (_coverUrlFor(byId[id]!, downloadWidth: downloadWidth)
              case final url?)
            url,
    ], targetPx: targetWidth);
    for (final id in chosen) {
      final marker = byId[id];
      final url = marker == null
          ? null
          : _coverUrlFor(marker, downloadWidth: downloadWidth);
      if (marker == null || url == null) continue;
      final hash = url.hashCode;
      final base = MapMarkerIconIds.markerCover(
        markerId: '${id}_${MarkerModel.forMarker(byId[id]!).key}',
        coverHash: hash,
        isDark: isDark,
        selected: false,
        flagKey: marker.programmeFlags.key,
      );
      // Selection changes priority and draw order only. Requiring a second
      // texture here briefly replaced the photo with the generic model.
      if (host.registeredMapImages.contains(base)) {
        plan[id] = KubusMarkerCoverIcons(base: base);
        continue;
      }
      // A spent image pool cannot take another cover: planning it again would
      // only fetch, render and discard it on every idle.
      if (!registrationBudget.canReserveCover(
        _coverImagePixelBytes(marker, zoom),
      )) {
        continue;
      }
      _prepareCover(
        marker: marker,
        url: url,
        isDark: isDark,
        scheme: scheme,
        roles: roles,
        themeProvider: themeProvider,
        styleEpoch: styleEpoch,
        controller: controller,
        shouldAbort: shouldAbort,
        zoom: zoom,
        targetWidth: targetWidth,
        registrationBudget: registrationBudget,
      );
    }
    return plan;
  }

  /// Warms (downloads + decodes, never rasterises) the first
  /// [KubusMarkerLod.coverPrefetchLimit] covers the display stage will show, so
  /// they are ready when the visitor zooms in. Bounded by that limit, the
  /// loader's concurrency and cache. This also runs during the approach:
  /// continuous zoom must not skip the entire prefetch band. It never
  /// rasterises or registers an image, and stale queued demand is cancelled.
  ///
  /// Returns the cover URLs the warm-up set wants (queued or already cached),
  /// so the caller can keep them when it prunes queued loads.
  List<String> _prefetchCovers({
    required double zoom,
    required List<ArtMarker> candidates,
    required String? selectedId,
    required bool Function(ArtMarker marker) hasCover,
    required Set<String> failed,
    required int targetWidth,
    required int downloadWidth,
  }) {
    if (!KubusMarkerLod.allowsCoverPrefetch(zoom)) return const <String>[];
    if (KubusMarkerLod.allowsCovers(zoom)) return const <String>[];
    final ids = KubusMarkerLod.selectCoverMarkerIds(
      candidates: candidates,
      selectedId: selectedId,
      hasCover: hasCover,
      failedIds: failed,
      limit: KubusMarkerLod.coverPrefetchLimit,
    );
    final byId = <String, ArtMarker>{
      for (final marker in candidates) marker.id: marker,
    };
    final width = targetWidth;
    // The current viewport replaces the warm-up set: prefetches planned for an
    // earlier view that have not started yet must not delay this one.
    _coverLoader.cancelPendingPrefetches();
    final warm = <String>[];
    for (final id in ids) {
      final marker = byId[id];
      final url = marker == null
          ? null
          : _coverUrlFor(marker, downloadWidth: downloadWidth);
      if (url == null) continue;
      warm.add(url);
      if (_coverLoader.cached(url, targetPx: width) != null) continue;
      unawaited(
        _coverLoader
            .load(url, targetPx: width, prefetch: true)
            .then((image) => image?.dispose()),
      );
    }
    return warm;
  }

  void _prepareCover({
    required ArtMarker marker,
    required String url,
    required bool isDark,
    required ColorScheme scheme,
    required KubusColorRoles roles,
    required ThemeProvider themeProvider,
    required int styleEpoch,
    required ml.MapLibreMapController controller,
    required bool Function() shouldAbort,
    required double zoom,
    required int targetWidth,
    required KubusMarkerImageRegistrationBudget registrationBudget,
  }) {
    final key = '$styleEpoch|${marker.id}|${url.hashCode}|$isDark';
    if (!_pendingCoverKeys.add(key)) return;
    final pixelRatio = _coverRasterPixelRatio();
    unawaited(() async {
      ui.Image? image;
      try {
        image = await _coverLoader.load(url, targetPx: targetWidth);
        if (shouldAbort()) return;
        if (image != null && !_wantedCoverIds.contains(marker.id)) {
          // The camera moved on while this loaded: not drawn offscreen.
          return;
        }
        if (image == null) {
          // A failed cover leaves the canonical marker; resync so the failed
          // marker frees its budget slot for the next candidate.
          if (host.hostMounted) {
            _coverGate.scheduleResync(host.requestMarkerResync);
          }
          return;
        }
        if (shouldAbort()) return;
        final model = MarkerModel.forMarker(marker);
        final hash = url.hashCode;

        // Whether an image was actually added: a resync is only worth its cost
        // when the source can now show something new.
        Future<bool> register() async {
          final id = MapMarkerIconIds.markerCover(
            markerId: '${marker.id}_${model.key}',
            coverHash: hash,
            isDark: isDark,
            selected: false,
            flagKey: marker.programmeFlags.key,
          );
          if (host.registeredMapImages.contains(id)) return false;
          if (shouldAbort()) return false;
          final modelKey =
              model.image(selected: false, cover: true, zoom: zoom);
          final pixelBytes = ArtMarkerCubeIconRenderer.modelPngPixelBytes(
            modelKey: modelKey,
            marker: marker,
            pixelRatio: pixelRatio,
          );
          if (!registrationBudget.tryReserveCover(pixelBytes)) {
            return false;
          }
          var registeredPixelBytes = 0;
          try {
            final renderWatch = Stopwatch()..start();
            final bytes = await ArtMarkerCubeIconRenderer.renderModelPng(
              modelKey: modelKey,
              marker: marker,
              cover: image!,
              scheme: scheme,
              roles: roles,
              isDark: isDark,
              pixelRatio: pixelRatio,
            );
            recordKubusCoverPhase(
              KubusCoverPhase.renderPng,
              renderWatch.elapsed,
            );
            if (shouldAbort()) return false;
            final addWatch = Stopwatch()..start();
            await controller.addImage(id, bytes);
            recordKubusCoverPhase(KubusCoverPhase.addImage, addWatch.elapsed);
            if (shouldAbort()) return false;
            host.registeredMapImages.add(id);
            registeredPixelBytes = pixelBytes;
            return true;
          } finally {
            registrationBudget.completeCover(
              reservedPixelBytes: pixelBytes,
              registeredPixelBytes:
                  registeredPixelBytes == 0 ? null : registeredPixelBytes,
            );
            if (registeredPixelBytes != 0) {
              recordKubusCoverGauge(
                'registeredImages',
                registrationBudget.coverImageCount.toDouble(),
              );
            }
          }
        }

        // One cover at a time, with a breather that widens while the camera
        // moves (see KubusCoverWorkGate.motionSpacing): the readback behind
        // each icon never lands on consecutive frames, yet covers keep
        // arriving during a pan or zoom instead of all at once when it stops.
        // A skipped cover is re-planned at the next sync or camera idle.
        final rendered = await _coverGate.runSerial<bool>(
          register,
          // Demand is checked again here, not only after decoding: the job may
          // have waited behind other rasterisations while the camera moved on,
          // and an abandoned cover must not spend the append-only image pool.
          shouldRun: () =>
              !shouldAbort() && _wantedCoverIds.contains(marker.id),
        );
        if (rendered == true && !shouldAbort()) {
          _coverGate.scheduleResync(host.requestMarkerResync);
        }
      } catch (e) {
        if (kDebugMode) {
          AppConfig.debugPrint(
            '${host.debugLabel}: cover registration failed (${marker.id}): $e',
          );
        }
      } finally {
        image?.dispose();
        _pendingCoverKeys.remove(key);
      }
    }());
  }
}

class _GangVenueCandidate {
  const _GangVenueCandidate({
    required this.rendered,
    required this.venueId,
    required this.name,
    required this.kind,
    required this.modelKey,
  });

  final KubusRenderedMarker rendered;
  final String venueId;
  final String name;
  final String kind;
  final String modelKey;
}

class _GangPlan {
  const _GangPlan({
    required this.presence,
    required this.featureCollection,
    required this.cell,
  });

  final GangPresence presence;
  final Map<String, dynamic> featureCollection;
  final double cell;
}

/// Icon ids of a marker whose artwork cover is registered with the map.
@immutable
class KubusMarkerCoverIcons {
  const KubusMarkerCoverIcons({required this.base, this.selected});

  final String base;

  /// Present only for the selected marker (the glow variant).
  final String? selected;
}
