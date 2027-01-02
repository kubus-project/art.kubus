import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math' as math;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../features/map/shared/map_screen_constants.dart';
import 'map_data_coordinator.dart';
import '../../features/map/nearby/nearby_art_controller.dart';
import '../../features/map/controller/map_target_coordinator.dart';
import '../../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../../providers/events_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../config/config.dart';
import '../../features/map/controller/map_overview_controller.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../features/map/shared/map_marker_collision_config.dart';
import '../../features/map/shared/map_marker_filtering.dart';
import '../../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../../features/map/shared/map_marker_read.dart';
import '../../features/map/shared/map_marker_selection_resolver.dart';
import '../../features/map/shared/map_recenter_feedback.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/themeprovider.dart';
import '../../services/public_fallback_service.dart';
import '../../utils/art_marker_list_diff.dart';
import '../../utils/geo_bounds.dart';
import '../../utils/map_marker_helper.dart';
import '../../utils/map_performance_debug.dart';
import '../../utils/map_viewport_utils.dart';
import '../../widgets/map/map_world_chrome.dart';
import '../../widgets/map/nearby/kubus_nearby_art_panel_states.dart';
import '../../widgets/map_marker_style_config.dart';
import 'map_ui_state_coordinator.dart';
import 'map_screen_base.dart';

/// Whether a marker from the socket belongs to what the map has read.
enum MarkerSocketScope { inScope, outOfScope, unknown }

/// Reading and showing markers, on either map.
mixin MapScreenReads<T extends MapScreenWidget> on State<T>, MapScreenBase<T> {
  /// What Filters may count: nothing while the view's records are not those
  /// read last (nothing read yet, the world view, no location).
  int? get saidResultCount =>
      !hasReadMarkers || viewListStale || overviewController.isActive
          ? null
          : _computeVisibleMarkers().length;

  MapLocationProblem? get locationProblem {
    final status = locationFailure;
    if (status == null) return null;
    final said = MapRecenterFeedback.describe(
      AppLocalizations.of(context)!,
      status: status,
      api: walkingLocationApi,
      onRetry: () => askForLocation(),
    );
    return MapLocationProblem(
      message:
          MapRecenterFeedback.blockedInBrowser(status) ? said.message : null,
      actionLabel: said.label,
      action: said.action,
      lookAround: () => handleFilterStateChanged(
          filterState.withScope(KubusMapScope.currentViewport)),
    );
  }

  /// Retry in the Near list. An unreachable server is checked first, as often
  /// as recovery needs; once it is back the mode listener reads the places.
  Future<void> retryNearby() async {
    final fallback = PublicFallbackService();
    if (!fallback.isIpfsFallbackMode) {
      return loadMarkersForCurrentView(force: true);
    }
    checkingServer = true;
    publishMarkerRead();
    await fallback.checkRecovery();
    checkingServer = false;
    publishMarkerRead();
  }

  void publishMarkerRead() {
    void publish() {
      if (!mounted) return;
      final noLocation = filterState.scope == KubusMapScope.nearMe &&
          userLocation == null &&
          locationFailure != null;
      if (overviewController.isActive || noLocation) {
        viewListStale = true;
        // The number of the city left behind says nothing about the next one.
        settledNearbyCount = null;
      }
      final hasRead =
          hasReadMarkers && (!viewListStale || overviewController.isActive);
      // No read is made while the server is away: whatever still waits for
      // one has failed, unless the server is being checked right now.
      final offline = PublicFallbackService().isIpfsFallbackMode;
      markerRead.value = resolveMapMarkerRead(
        loading: isLoadingMarkers,
        pending: checkingServer || (markerReadGate.isWaiting && !offline),
        readingNear: readingNear,
        scope: filterState.scope,
        failed: filterRequestFailed ||
            (offline && (markerReadGate.isWaiting || !hasRead)),
        hasRead: hasRead,
        overview: overviewController.isActive,
        noLocation: noLocation,
      );
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => publish());
    } else {
      publish();
    }
  }

  /// The coordinators that read, order and fill in what a map shows.
  void buildDataCoordinators({
    required bool Function() mapReady,
    required Distance distance,
  }) {
    mapDataCoordinator = MapDataCoordinator(
      pollingEnabled: () => pollingEnabled,
      mapReady: mapReady,
      scope: () => filterState.scope,
      cameraCenter: () => cameraCenter,
      cameraZoom: () => cameraZoom,
      hasMarkers: () => artMarkers.isNotEmpty,
      lastFetchCenter: () => lastMarkerFetchCenter,
      lastFetchTime: () => lastMarkerFetchTime,
      loadedViewportBounds: () => loadedViewportBounds,
      loadedViewportZoomBucket: () => loadedViewportZoomBucket,
      distance: distance,
      nearReadInFlight: () => isLoadingMarkers && readingNear,
      nearReadFailedAt: () => nearReadFailedAt,
      refreshInterval: MapScreenConstants.markerRefreshInterval,
      refreshDistanceMeters: MapScreenConstants.markerRefreshDistanceMeters,
      getVisibleBounds: () => kubusMapController.visibleBounds(
        override: debugVisibleBoundsForTest,
      ),
      overviewNeedsRefresh: (visible) => overviewController.needsRefresh(
        visible: visible,
        zoom: cameraZoom,
        allowed: overviewAllowedByFilters,
      ),
      refreshNearMe: ({required center}) =>
          loadMarkers(center: center, force: false),
      refreshViewport: (
              {required center, required bounds, required zoomBucket}) =>
          loadMarkers(
        center: center,
        bounds: bounds,
        force: false,
        zoomBucket: zoomBucket,
      ),
      queuePendingRefresh: queuePendingMarkerRefresh,
    );

    nearbyArtController = NearbyArtController(
      map: KubusNearbyArtMapDelegate(kubusMapController),
      distance: distance,
      onMissingProgrammeMarker: (venue, item) async {
        await mapTargetCoordinator.submit(MapTargetIntent(
          exactMarkerId: venue.markerId,
          subjectId: item.id,
          subjectType: item.type,
          preferredPosition: LatLng(venue.latitude, venue.longitude),
          preferredLabel: item.title,
        ));
      },
    );

    linkedSubjectCoordinator = MapMarkerLinkedSubjectCoordinator(
      cachedEvent: (id) => context.read<EventsProvider>().eventById(id),
      cachedExhibition: (id) =>
          context.read<ExhibitionsProvider>().exhibitionById(id),
      isEventDetailHydrated: (id) =>
          context.read<EventsProvider>().isEventDetailHydrated(id),
      isExhibitionDetailHydrated: (id) =>
          context.read<ExhibitionsProvider>().isExhibitionDetailHydrated(id),
      fetchEvent: (id) => context.read<EventsProvider>().fetchEvent(id),
      fetchExhibition: (id) =>
          context.read<ExhibitionsProvider>().fetchExhibition(id),
      selectedMarkerId: () => kubusMapController.selectedMarkerId,
      onSubjectHydrated: () {
        if (!mounted) return;
        setState(() {});
      },
    );
  }

  /// Takes a marker that arrived over the socket into the shown list.
  void applySocketMarker(
    ArtMarker marker,
    MarkerSocketScope Function(ArtMarker marker) scopeOf,
  ) {
    try {
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (!marker.hasValidPosition) return;
      final existingIndex = artMarkers.indexWhere((m) => m.id == marker.id);
      final scope = scopeOf(marker);
      if (scope == MarkerSocketScope.outOfScope && existingIndex < 0) {
        if (kubusMapController.hasPaintedMarker(marker.id)) syncPaintMargin();
        return;
      }
      if (existingIndex >= 0 &&
          scope != MarkerSocketScope.outOfScope &&
          markersHaveEquivalentVisibleState(
            artMarkers[existingIndex],
            marker,
          )) {
        return;
      }

      var changed = false;
      setState(() {
        final working = List<ArtMarker>.from(artMarkers, growable: true);
        if (scope == MarkerSocketScope.outOfScope) {
          if (existingIndex >= 0) {
            working.removeAt(existingIndex);
            changed = true;
          }
        } else if (existingIndex >= 0) {
          working[existingIndex] = marker;
          changed = true;
        } else if (scope == MarkerSocketScope.inScope) {
          working.add(marker);
          changed = true;
        }
        if (changed) {
          artMarkers = working;
        }
      });
      if (!changed) return;
      applyVisibleMarkers();
      unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
      AppConfig.debugPrint('Map: added marker from socket ${marker.id}');
    } catch (e) {
      AppConfig.debugPrint('Map: failed to handle socket marker: $e');
    }
  }

  void queuePendingMarkerRefresh({bool force = false}) {
    pendingMarkerRefresh = true;
    if (force) {
      pendingMarkerRefreshForce = true;
    }
  }

  void flushPendingMarkerRefresh() {
    if (!pendingMarkerRefresh || !pollingEnabled) return;
    final shouldForce = pendingMarkerRefreshForce;
    pendingMarkerRefresh = false;
    pendingMarkerRefreshForce = false;
    unawaited(loadMarkersForCurrentView(force: shouldForce));
  }

  /// Explicit target resolution must query around [position], never around the
  /// current camera viewport. This keeps deep links and search selections
  /// reliable when their marker is outside the loaded viewport snapshot.
  Future<void> loadMarkersAroundTarget(LatLng position) async {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!pollingEnabled) return;
    final targetReadRequest = targetMarkerReadState.beginTargetRead();
    if (isLoadingMarkers) {
      pendingTargetMarkerLoad = position;
      pendingTargetMarkerLoadRequest = targetReadRequest;
      return (pendingTargetMarkerLoadCompleter ??= Completer<void>()).future;
    }

    await _loadMarkersAroundTargetNow(position, targetReadRequest);
  }

  @visibleForTesting
  Future<void> debugLoadMarkersAroundTargetForTest(LatLng position) =>
      loadMarkersAroundTarget(position);

  Future<void> _loadMarkersAroundTargetNow(
    LatLng position,
    int targetReadRequest,
  ) async {
    if (!targetMarkerReadState.isLatestTargetRead(targetReadRequest)) return;
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!pollingEnabled || isLoadingMarkers) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();
    final alreadyNearbyArtworkIds = <String>{
      for (final artwork
          in nearArtworks(filteredNearbyArtworks(artworkProvider.artworks)))
        artwork.id,
    };
    final requestId = ++markerRequestId;
    isLoadingMarkers = true;
    readingNear = false;
    publishMarkerRead();

    // Null while the read says nothing: superseded, or the fallback took over.
    bool? read;
    var refused = false;
    final asked = filterState;
    try {
      perf.recordFetch('markers:target-radius');
      final result = await MapMarkerHelper.loadAndHydrateMarkers(
        artworkProvider: artworkProvider,
        mapMarkerService: mapMarkerService,
        center: position,
        radiusKm: math.max(effectiveRadiusKm, 5),
        forceRefresh: true,
        filtersKey: markerQueryFiltersKey(),
        onFailure: () => refused = true,
      );
      if (!mounted) return;
      if (requestId != markerRequestId ||
          !targetMarkerReadState.isLatestTargetRead(targetReadRequest)) {
        final provenanceChanged =
            targetMarkerReadState.recordSupersededTargetArtworks(
          result.markers,
          alreadyNearbyArtworkIds: alreadyNearbyArtworkIds,
        );
        if (provenanceChanged) setState(() {});
        return;
      }
      if (PublicFallbackService().isIpfsFallbackMode) return;

      read = !refused;
      mergeDirectTargetMarkers(
        result.markers,
        alreadyNearbyArtworkIds: alreadyNearbyArtworkIds,
      );
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    } catch (error) {
      if (!targetMarkerReadState.isLatestTargetRead(targetReadRequest)) return;
      read = false;
      AppConfig.debugPrint('$debugLabel: error loading target markers: $error');
    } finally {
      if (requestId == markerRequestId) {
        isLoadingMarkers = false;
        // It speaks for the view only: a target says nothing about what is
        // near the person, so "Near me" keeps what its own read said.
        if (mounted &&
            targetMarkerReadState.isLatestTargetRead(targetReadRequest) &&
            read != null &&
            asked.scope == KubusMapScope.currentViewport &&
            isMapReadStillAsked(asked, filterState)) {
          filterRequestFailed = !read;
          hasReadMarkers = hasReadMarkers || read;
        }
        publishMarkerRead();
      }
      _flushPendingTargetMarkerLoad();
      if (pendingMarkerRefresh && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) flushPendingMarkerRefresh();
        });
      }
    }
  }

  void _flushPendingTargetMarkerLoad() {
    if (isLoadingMarkers || !pollingEnabled) return;
    final position = pendingTargetMarkerLoad;
    final request = pendingTargetMarkerLoadRequest;
    final completer = pendingTargetMarkerLoadCompleter;
    if (position == null || request == null || completer == null) return;

    pendingTargetMarkerLoad = null;
    pendingTargetMarkerLoadRequest = null;
    pendingTargetMarkerLoadCompleter = null;
    unawaited(
      _loadMarkersAroundTargetNow(position, request).whenComplete(() {
        if (!completer.isCompleted) completer.complete();
      }),
    );
  }

  void handleFilterStateChanged(KubusMapFilterState next) {
    sessionMemory?.rememberFilters(next);
    final previous = filterState;
    final requiresDataReload = previous.scope != next.scope ||
        (next.scope == KubusMapScope.nearMe &&
            previous.nearMeRadiusKm != next.nearMeRadiusKm);
    final layersChanged = !setEquals(
      previous.visibleContentLayers,
      next.visibleContentLayers,
    );
    if (requiresDataReload) {
      markerReadGate.waitFor(next);
      publishMarkerRead();
    }
    if (previous.scope != next.scope) {
      loadedViewportBounds = null;
      loadedViewportZoomBucket = null;
    }
    setState(() {
      filterState = next;
      if (requiresDataReload) {
        filterRequestFailed = false;
        nearReadFailedAt = null;
      }
    });
    // "Near me" before a position: the records held are of a view, not near
    // anybody, and the first fix has to read however recent the last one is.
    final awaitsFix =
        next.scope == KubusMapScope.nearMe && userLocation == null;
    if (awaitsFix) viewListStale = true;
    publishMarkerRead();
    if (layersChanged) {
      kubusMapController.setMarkerTypeVisibility(markerLayerVisibility);
      renderCoordinator.requestStyleUpdate(force: true);
    }
    applyVisibleMarkers();
    requestMarkerVisualSync(force: true);
    // "Near me" lists records, never the world's counted groups.
    if (next.scope == KubusMapScope.nearMe) {
      final drawn =
          overviewController.isActive || overviewController.hasHandoff;
      // Also drops a world read still in flight, so that it cannot turn the
      // groups on afterwards.
      overviewController.deactivate();
      if (drawn) {
        unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
      }
    }
    if (next.scope == KubusMapScope.nearMe && userLocation == null) {
      askForLocation();
    }
    if (awaitsFix) {
      // The fix reads. A delayed read beside it would be a second one.
      radiusChangeDebouncer.cancel();
    } else if (requiresDataReload) {
      radiusChangeDebouncer(
        const Duration(
          milliseconds: MapMarkerCollisionConfig.nearbyRadiusDebounceMs,
        ),
        () {
          if (mounted) unawaited(reloadAfterFilter());
        },
      );
    }
  }

  Future<void> loadMarkersForCurrentView({bool force = false}) async {
    if (skipsViewReadOffline && PublicFallbackService().isIpfsFallbackMode) {
      return;
    }
    if (!pollingEnabled) {
      queuePendingMarkerRefresh(force: force);
      return;
    }
    final useBoundsQuery = filterState.scope == KubusMapScope.currentViewport;
    if (useBoundsQuery && !styleInitialized) return;
    if (!useBoundsQuery && userLocation == null) return;
    final center = useBoundsQuery ? cameraCenter : userLocation!;
    GeoBounds? bounds;
    int? zoomBucket;
    if (useBoundsQuery) {
      zoomBucket = MapViewportUtils.zoomBucket(cameraZoom);
      final visible = await kubusMapController.visibleBounds(
        override: debugVisibleBoundsForTest,
      );
      if (skipsViewReadOffline && PublicFallbackService().isIpfsFallbackMode) {
        return;
      }
      if (visible == null) return;
      bounds = MapViewportUtils.expandBounds(
        visible,
        MapViewportUtils.paddingFractionForZoomBucket(zoomBucket),
      );
    }

    await loadMarkers(
      center: center,
      bounds: bounds,
      force: force,
      zoomBucket: zoomBucket,
    );
  }

  void mergeDirectTargetMarkers(
    List<ArtMarker> markers, {
    Set<String>? alreadyNearbyArtworkIds,
  }) {
    if (!mounted || markers.isEmpty) return;
    final artworkProvider = context.read<ArtworkProvider>();
    final nearbyArtworkIds = alreadyNearbyArtworkIds ??
        <String>{
          for (final artwork
              in nearArtworks(filteredNearbyArtworks(artworkProvider.artworks)))
            artwork.id,
        };
    final provenanceChanged = targetMarkerReadState.recordTargetMarkers(
      markers,
      alreadyNearby: nearMarkers,
      alreadyNearbyArtworkIds: nearbyArtworkIds,
    );
    final merged = ArtMarkerListDiff.upsertById(
      current: artMarkers,
      updates: markers,
    );
    if (_markersEquivalent(artMarkers, merged)) {
      if (provenanceChanged) setState(() {});
      return;
    }
    setState(() => artMarkers = merged);
    applyVisibleMarkers();
    mapTargetCoordinator.notifyMarkersChanged();
  }

  Future<void> loadMarkers({
    LatLng? center,
    GeoBounds? bounds,
    bool force = false,
    int? zoomBucket,
  }) async {
    if (PublicFallbackService().isIpfsFallbackMode) {
      publishMarkerRead();
      return;
    }
    if (!pollingEnabled) {
      queuePendingMarkerRefresh(force: force);
      return;
    }

    if (isLoadingMarkers) {
      queuePendingMarkerRefresh(force: force);
      return;
    }

    final requestedFilters = filterState;
    final useBoundsQuery = filterState.scope == KubusMapScope.currentViewport;
    // A read that brings bounds is a read of the view, begun before "Near
    // me" was chosen: it would be asked around the wrong place.
    if (!useBoundsQuery && (bounds != null || userLocation == null)) return;
    final queryCenter =
        center ?? (useBoundsQuery ? cameraCenter : userLocation!);
    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();

    int? bucket = zoomBucket;
    if (useBoundsQuery && bucket == null) {
      bucket = MapViewportUtils.zoomBucket(cameraZoom);
    }

    GeoBounds? queryBounds = bounds;
    GeoBounds? visibleBoundsForOverview;
    if (useBoundsQuery && queryBounds == null) {
      final visible = await kubusMapController.visibleBounds(
        override: debugVisibleBoundsForTest,
      );
      if (dropsMeasuredReadOffline &&
          PublicFallbackService().isIpfsFallbackMode) {
        return;
      }
      if (visible == null) return;
      // Something else was asked for while the map was measuring.
      if (!isMapReadStillAsked(requestedFilters, filterState)) return;
      visibleBoundsForOverview = visible;
      final effectiveBucket = bucket ?? MapViewportUtils.zoomBucket(cameraZoom);
      queryBounds = MapViewportUtils.expandBounds(
        visible,
        MapViewportUtils.paddingFractionForZoomBucket(effectiveBucket),
      );
      bucket = effectiveBucket;
    }

    if (useBoundsQuery && bucket != null) {
      // A load requested for an earlier camera (a flight is under way) must not
      // fetch with that camera's density: never below the current zoom's bucket.
      // A target load that asks for a higher one keeps it.
      bucket = math.max(bucket, MapViewportUtils.zoomBucket(cameraZoom));
    }

    final readTicket = markerReadGate.begin(
      requestedFilters,
      viewportBounds: useBoundsQuery ? queryBounds : null,
      zoomBucket: useBoundsQuery ? bucket : null,
    );

    // The overview serves the far buckets only (zoom below 8); a load for a
    // closer bucket, such as one around a deep-link target, is a detailed load.
    if (useBoundsQuery &&
        queryBounds != null &&
        bucket != null &&
        bucket <= 7) {
      // World and region zoom draw exact aggregate nodes from the server instead
      // of a nearest-first slice of detailed markers (see
      // KubusMapOverviewController); close zoom, an unsupported filter or an
      // unavailable overview all use the detailed fetch below.
      final overviewWasActive = overviewController.isActive;
      final overviewOutcome = await overviewController.refresh(
        visible: visibleBoundsForOverview ?? queryBounds,
        queryBounds: queryBounds,
        zoom: cameraZoom,
        // The coordinator already decided a refetch is needed when it hands us
        // its padded bounds; only a bounds-less call checks coverage.
        force: force || visibleBoundsForOverview == null,
        allowed: overviewAllowedByFilters,
      );
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      final currentBounds = await kubusMapController.visibleBounds(
        override: debugVisibleBoundsForTest,
      );
      final currentBucket = MapViewportUtils.zoomBucket(cameraZoom);
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      switch (overviewOutcome) {
        case KubusMapOverviewRefresh.applied:
          if (isMapWorld(cameraZoom)) {
            safeSetState(() {});
          }
          if (filterRequestFailed) {
            safeSetState(() => filterRequestFailed = false);
          }
          if (markerReadGate.complete(
            readTicket,
            filterState,
            currentViewportBounds: currentBounds,
            currentZoomBucket: currentBucket,
          )) {
            hasReadMarkers = true;
          } else if (markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
          publishMarkerRead();
          unawaited(syncMapMarkers(themeProvider: themeProvider));
          loadedViewportBounds = queryBounds;
          loadedViewportZoomBucket = bucket;
          return;
        case KubusMapOverviewRefresh.unchanged:
          if (markerReadGate.complete(
            readTicket,
            filterState,
            currentViewportBounds: currentBounds,
            currentZoomBucket: currentBucket,
          )) {
            hasReadMarkers = true;
          } else if (markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
          publishMarkerRead();
          return;
        case KubusMapOverviewRefresh.superseded:
          return;
        case KubusMapOverviewRefresh.detailed:
        case KubusMapOverviewRefresh.unavailable:
          // Leaving the overview: redraw from the detailed markers already held
          // even if the fetch below brings nothing new.
          if (overviewWasActive) {
            unawaited(syncMapMarkers(themeProvider: themeProvider));
          }
      }
    } else if (useBoundsQuery && overviewController.isActive) {
      // Zoomed in to detailed markers: the overview is done, redraw from them.
      overviewController.deactivate(keepForHandoff: overviewAllowedByFilters);
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    }

    // A hand-off bridges a zoom crossing only. If a filter the overview cannot
    // express switched on meanwhile, the held dots are no longer valid, and a
    // failing detailed fetch below must not leave them on screen.
    if (!overviewAllowedByFilters && overviewController.hasHandoff) {
      overviewController.deactivate();
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    }

    final requestId = ++markerRequestId;
    isLoadingMarkers = true;
    readingNear = !useBoundsQuery;
    var failed = false;
    GeoBounds? currentViewportBounds;
    int? currentZoomBucket;
    var checkedCurrentViewport = !useBoundsQuery;
    filterLoading = true;
    publishMarkerRead();
    if (mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.filters) {
      safeSetState(() {});
    }
    final dev.TimelineTask? timeline = MapPerformanceDebug.isEnabled
        ? (dev.TimelineTask()..start('$debugLabel.loadMarkers'))
        : null;

    try {
      final int? viewportLimit = bucket == null
          ? null
          : MapViewportUtils.markerLimitForZoomBucket(bucket);

      perf.recordFetch(
        (useBoundsQuery && queryBounds != null)
            ? 'markers:bounds'
            : 'markers:radius',
      );
      final result = (useBoundsQuery && queryBounds != null)
          ? await MapMarkerHelper.loadAndHydrateMarkersInBounds(
              artworkProvider: artworkProvider,
              mapMarkerService: mapMarkerService,
              center: queryCenter,
              bounds: queryBounds,
              limit: viewportLimit,
              forceRefresh: force,
              zoomBucket: bucket,
              filtersKey: markerQueryFiltersKey(),
              onFailure: () => failed = true,
            )
          : await MapMarkerHelper.loadAndHydrateMarkers(
              artworkProvider: artworkProvider,
              mapMarkerService: mapMarkerService,
              center: queryCenter,
              radiusKm: effectiveRadiusKm,
              limit: useBoundsQuery ? viewportLimit : null,
              forceRefresh: force,
              zoomBucket: bucket,
              filtersKey: markerQueryFiltersKey(),
              onFailure: () => failed = true,
            );

      if (!mounted || requestId != markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (useBoundsQuery) {
        currentViewportBounds = await kubusMapController.visibleBounds(
          override: debugVisibleBoundsForTest,
        );
        currentZoomBucket = MapViewportUtils.zoomBucket(cameraZoom);
        checkedCurrentViewport = true;
      }
      if (!mounted || requestId != markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;

      // A failed read answers with whatever was read last, perhaps of another
      // place: it may add to what is on the map, never take from it.
      final merged = failed
          ? ArtMarkerListDiff.upsertById(
              current: result.markers,
              updates: artMarkers,
            )
          : useBoundsQuery
              ? ArtMarkerListDiff.upsertById(
                  current: result.markers,
                  updates: markersPreservedAcrossViewportRefresh(
                    artMarkers,
                    fetched: result.markers,
                    selectedMarkerId: kubusMapController.selectedMarkerId,
                    directTargetMarkerId: directTargetMarkerId,
                  ),
                )
              : ArtMarkerListDiff.mergeById(
                  current: artMarkers,
                  next: result.markers,
                );

      final previousBounds = loadedViewportBounds;
      final previousBucket = loadedViewportZoomBucket;
      loadedViewportBounds = useBoundsQuery ? queryBounds : null;
      loadedViewportZoomBucket = useBoundsQuery ? bucket : null;
      final marginChanged = previousBucket != loadedViewportZoomBucket ||
          previousBounds != loadedViewportBounds;
      final markersChanged = !_markersEquivalent(artMarkers, merged);
      final wasStale = viewListStale;
      if (useBoundsQuery &&
          !markerReadGate.isNewestFor(
            readTicket,
            filterState,
            currentViewportBounds: currentViewportBounds,
            currentZoomBucket: currentZoomBucket,
          )) {
        // The view moved on while this read ran: its records may stand on the
        // map, but they are not what this view lists or counts.
        viewListStale = true;
      } else if (failed &&
          !(useBoundsQuery
              ? previousBounds != null &&
                  MapViewportUtils.containsBounds(
                      previousBounds, currentViewportBounds ?? queryBounds!)
              : listReadNear)) {
        // Nothing was read for this view: what stands on the map was read for
        // another one and is not listed as being here.
        viewListStale = true;
      } else if (!failed &&
          isMapReadStillAsked(requestedFilters, filterState)) {
        viewListStale = false;
        listReadNear = !useBoundsQuery;
      }
      final targetMarkersPromoted = !failed &&
              !viewListStale &&
              isMapReadStillAsked(requestedFilters, filterState)
          ? targetMarkerReadState.confirmViewRead(result.markers)
          : false;
      // The overview dots stay on screen until these detailed markers are in.
      // They replace dots that were already visible, so they ease in softly
      // instead of fading up from nothing.
      final overviewHandoff = overviewController.hasHandoff;
      if (overviewHandoff) {
        kubusMapController.beginOverviewHandoffEntrances(<String>[
          for (final m in merged)
            if (m.hasValidPosition) m.id,
        ]);
      }

      commitLoadedMarkers(
        merged,
        markersChanged: markersChanged,
        viewChanged:
            marginChanged || wasStale != viewListStale || targetMarkersPromoted,
        releasedHandoff: overviewHandoff && overviewController.releaseHandoff(),
        themeProvider: themeProvider,
      );
      restorePendingSelection();

      lastMarkerFetchCenter = result.center;
      lastMarkerFetchTime = result.fetchedAt;
      if (useBoundsQuery && queryBounds != null && bucket != null) {
        if (!failed && viewportLimit != null) {
          final signature = markerQueryFiltersKey();
          unawaited(MapMarkerHelper.warmAfterSettling(
            bounds: queryBounds,
            zoomBucket: bucket,
            markerCount: result.markers.length,
            limit: viewportLimit,
            filtersKey: signature,
            onReady: syncPaintMargin,
            service: mapMarkerService,
            stillCurrent: () =>
                mounted &&
                requestId == markerRequestId &&
                pollingEnabled &&
                !kubusMapController.cameraIsMoving &&
                filterState == requestedFilters &&
                signature == markerQueryFiltersKey() &&
                MapViewportUtils.zoomBucket(cameraZoom) == bucket,
          ));
        }
      }
    } catch (e) {
      failed = true;
      AppConfig.debugPrint('$debugLabel: error loading markers: $e');
    } finally {
      timeline?.finish();
      if (requestId == markerRequestId) {
        isLoadingMarkers = false;
        filterLoading = false;
        if (mounted && isMapReadStillAsked(requestedFilters, filterState)) {
          if (!checkedCurrentViewport && useBoundsQuery) {
            currentViewportBounds = await kubusMapController.visibleBounds(
              override: debugVisibleBoundsForTest,
            );
            currentZoomBucket = MapViewportUtils.zoomBucket(cameraZoom);
            checkedCurrentViewport = true;
          }
          if (mounted &&
              requestId == markerRequestId &&
              markerReadGate.complete(
                readTicket,
                filterState,
                currentViewportBounds: currentViewportBounds,
                currentZoomBucket: currentZoomBucket,
              )) {
            filterRequestFailed = failed;
            nearReadFailedAt = failed && !useBoundsQuery ? queryCenter : null;
            hasReadMarkers = hasReadMarkers || !failed;
          } else if (mounted &&
              requestId == markerRequestId &&
              markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
        }
        if (requestId == markerRequestId) {
          publishMarkerRead();
          refreshNearbyCountSnapshotIfSettled();
        }
        if (mounted &&
            requestId == markerRequestId &&
            mapUiStateCoordinator.value.contextSurface ==
                MapContextSurface.filters) {
          safeSetState(() {});
        }
      }
      _flushPendingTargetMarkerLoad();
      // Schedule flush for next frame to avoid tight retry loop on repeated errors.
      if (pendingMarkerRefresh && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) flushPendingMarkerRefresh();
        });
      }
    }
  }

  bool markersHaveEquivalentVisibleState(ArtMarker current, ArtMarker next) {
    try {
      return jsonEncode(current.toMap()) == jsonEncode(next.toMap());
    } catch (_) {
      return false;
    }
  }

  /// The newest answer was for a view the map has left. The camera may already
  /// stand still, so nothing else would ask for the view now shown.
  void _askAgainForMovedView() {
    debugOnAskedAgainForTest?.call();
    queueMarkerRefresh(fromGesture: false);
  }

  void queueMarkerRefresh({required bool fromGesture}) {
    mapDataCoordinator.queueMarkerRefresh(fromGesture: fromGesture);
  }

  /// What of [marker] stands above its point as it is drawn now.
  MapMarkerExtent markerExtent(ArtMarker marker) {
    final flags = marker.programmeFlags;
    return MapMarkerExtent.forMarker(
      scale: MapMarkerStyleConfig.symbolScale(cameraZoom,
          institution: marker.type == ArtMarkerType.institution,
          pitched: renderCoordinator.cubeLayerVisible),
      flagged: flags.hasExhibition || flags.hasEvent,
    );
  }

  @visibleForTesting
  void debugSelectCrowdPagerForTest(List<ArtMarker> markers) {
    if (markers.isEmpty) return;
    kubusMapController.selectMarker(
      markers.first,
      stackedMarkers: markers,
      preserveStackOnMarkerRefresh: true,
    );
  }

  /// Shows the state a marker read leaves behind. For tests.
  @visibleForTesting
  void debugSetMarkerReadForTest({bool loading = false, bool failed = false}) =>
      setState(() {
        isLoadingMarkers = loading;
        filterLoading = loading;
        filterRequestFailed = failed;
        hasReadMarkers = !loading && !failed;
        // No map view in a test asks for the programme.
        programmeReadHasSettled |= hasReadMarkers;
        publishMarkerRead();
        scheduleNearbyCountSnapshot();
      });

  @visibleForTesting
  bool get debugFilterRequestFailedForTest => filterRequestFailed;

  @visibleForTesting
  bool get debugHasReadMarkersForTest => hasReadMarkers;

  @visibleForTesting
  List<String> get debugLoadedMarkerIdsForTest =>
      [for (final marker in artMarkers) marker.id];

  /// Applies the active quick filter / search / radius to the raw loaded marker
  /// set and pushes the resulting visible markers into the shared controller.
  ///
  /// The controller drives both the rendered marker icons and clustering, so
  /// filtering here is what actually changes the visible map (and therefore the
  /// clusters built from the filtered set).
  void syncPaintMargin() {
    if (!mounted || !pollingEnabled) return;
    if (kubusMapController.updatePaintMargin(
      _computeVisibleMarkers(forPaint: true),
      crowdPagerCandidates: _computeVisibleMarkers(forCrowdPager: true),
    )) {
      unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
    }
  }

  @override
  void applyVisibleMarkers({
    Set<String> removedCrowdPagerMemberIds = const <String>{},
  }) {
    kubusMapController.setMarkers(
      _computeVisibleMarkers(forPaint: true),
      crowdPagerCandidates: _computeVisibleMarkers(forCrowdPager: true),
      removedCrowdPagerMemberIds: removedCrowdPagerMemberIds,
    );
    refreshNearbyCountSnapshotIfSettled();
  }

  List<ArtMarker> _computeVisibleMarkers({
    bool forPaint = false,
    bool forCrowdPager = false,
  }) {
    if (PublicFallbackService().isIpfsFallbackMode) {
      return const <ArtMarker>[];
    }
    final artworkProvider = context.read<ArtworkProvider>();
    Artwork? artworkFor(ArtMarker marker) {
      final id = marker.artworkId;
      if (id == null || id.isEmpty) return null;
      return artworkProvider.getArtworkById(id);
    }

    final selectedId = kubusMapController.selectedMarkerId;
    // Pin the selection and any temporary search-navigation markers so an
    // active quick filter can never hide the marker the user just asked for.
    final pinnedIds = forCrowdPager
        ? <String>{}
        : <String>{
            if (selectedId != null) selectedId,
            if (directTargetMarkerId != null) directTargetMarkerId!,
            ...extraVisibleMarkerIds,
          };
    final pagerCandidatesById = <String, ArtMarker>{
      for (final marker in kubusMapController.selectedCrowdPagerRecords)
        marker.id: marker,
      for (final marker in artMarkers) marker.id: marker,
    };
    final bucket = loadedViewportZoomBucket;
    final visible = filterVisibleMapMarkers(
      markers: forPaint
          ? mapMarkerService.forViewportPaint(
              artMarkers,
              selected: kubusMapController.selectedMarkerData,
              bounds: filterState.scope == KubusMapScope.currentViewport
                  ? loadedViewportBounds
                  : null,
              zoomBucket: bucket,
              limit: bucket == null
                  ? null
                  : MapViewportUtils.markerLimitForZoomBucket(bucket),
              filtersKey: markerQueryFiltersKey(),
            )
          : forCrowdPager
              ? pagerCandidatesById.values.toList(growable: false)
              : artMarkers,
      context: KubusMapFilterContext(
        state: filterState,
        query: mapSearchController.state.query,
        basePosition: userLocation,
      ),
      isDiscovered: (marker) => artworkFor(marker)?.isDiscovered ?? false,
      isFavorite: (marker) {
        final artwork = artworkFor(marker);
        if (artwork == null) return false;
        return artwork.isFavoriteByCurrentUser || artwork.isFavorite;
      },
      isArCapable: (marker) =>
          defaultMarkerIsArCapable(marker) ||
          (artworkFor(marker)?.arEnabled ?? false),
      alwaysIncludeMarkerIds:
          forCrowdPager || pinnedIds.isEmpty ? null : pinnedIds,
    );
    // Flags are applied after the filters: a programme marker is left out only
    // when the institution marker that carries its flag is itself drawn.
    return programmeFlagDecorator.apply(
      visible,
      programmeFlags,
      institutionProgrammeIds: programmeFlagsTracker.institutionProgrammeIds,
      keepIds: forCrowdPager ? const <String>{} : pinnedIds,
    );
  }

  void handlePublicFallbackModeChanged() {
    final isIpfsFallback = PublicFallbackService().isIpfsFallbackMode;
    if (lastObservedIpfsFallbackMode == isIpfsFallback) return;
    lastObservedIpfsFallbackMode = isIpfsFallback;
    if (!mounted) return;

    if (isIpfsFallback) {
      markerRequestId += 1;
      isLoadingMarkers = false;
      filterLoading = false;
      filterRequestFailed = false;
      nearReadFailedAt = null;
      hasReadMarkers = false;
      publishMarkerRead();
      pendingMarkerRefresh = false;
      pendingMarkerRefreshForce = false;
      lastMarkerFetchCenter = null;
      lastMarkerFetchTime = null;
      loadedViewportBounds = null;
      loadedViewportZoomBucket = null;
      clearPendingRestoreSelection();
      overviewController.deactivate();
      artMarkers = const <ArtMarker>[];
      kubusMapController.dismissSelection();
      kubusMapController.setMarkers(const <ArtMarker>[]);
      safeSetState(() {});
      applyVisibleMarkers();
      unawaited(
        syncMapMarkersSafe(themeProvider: context.read<ThemeProvider>()),
      );
      return;
    }

    unawaited(reloadAfterServerReturns());
  }

  /// A read of a view, as the camera asks for it; the test map has no style.
  @visibleForTesting
  Future<void> debugReadViewForTest(GeoBounds bounds, LatLng centre) {
    debugVisibleBoundsForTest = bounds;
    // No map view in a test asks for the programme.
    programmeReadHasSettled = true;
    return loadMarkers(
        center: centre, bounds: bounds, force: true, zoomBucket: 13);
  }

  /// A read around the visitor standing at [here]. For tests.
  @visibleForTesting
  Future<void> debugReadNearForTest(LatLng here) {
    userLocation = here;
    return loadMarkers(center: here, force: true);
  }

  /// A read that has to ask the map for its bounds first. For tests.
  @visibleForTesting
  Future<void> debugReadCurrentViewForTest() => loadMarkers(force: true);

  @visibleForTesting
  List<String> get debugNearMarkerIdsForTest =>
      [for (final marker in nearMarkers) marker.id];

  @visibleForTesting
  void debugSetFilterStateForTest(KubusMapFilterState next) {
    safeSetState(() => filterState = next);
    applyVisibleMarkers();
  }

  @visibleForTesting
  void debugSetLoadedMarkersForTest(List<ArtMarker> markers) {
    viewListStale = false;
    safeSetState(() => artMarkers = List<ArtMarker>.of(markers));
    hasReadMarkers = true;
    // No map view in a test asks for the programme.
    programmeReadHasSettled = true;
    publishMarkerRead();
    applyVisibleMarkers();
  }

  @visibleForTesting
  Future<void> debugLoadOverviewForTest({
    required GeoBounds bounds,
    required double zoom,
    bool keepForHandoff = false,
  }) async {
    final outcome = await overviewController.refresh(
      visible: bounds,
      queryBounds: bounds,
      zoom: zoom,
      force: true,
      allowed: true,
    );
    if (keepForHandoff &&
        (outcome == KubusMapOverviewRefresh.applied ||
            outcome == KubusMapOverviewRefresh.unchanged)) {
      overviewController.deactivate(keepForHandoff: true);
    }
    publishMarkerRead();
    safeSetState(() {});
  }

  @visibleForTesting
  List<String> get debugMarkerSourceInputIdsForTest => kubusMapController
      .buildRenderedMarkers()
      .map((rendered) => rendered.marker.id)
      .toList(growable: false);

  @visibleForTesting
  bool get debugHasDrawableOverviewForTest => markerOverview != null;

  /// What Near and the card may list: the records of the view read last.
  @override
  List<ArtMarker> get nearMarkers => viewListStale
      ? const <ArtMarker>[]
      : targetMarkerReadState.markersForNearby(artMarkers);

  /// No marker in the view means no work in it: the shared filter alone would
  /// keep every loaded work.
  @override
  List<Artwork> nearArtworks(List<Artwork> filtered) => nearMarkers.isEmpty
      ? const <Artwork>[]
      : targetMarkerReadState.artworksForNearby(filtered);

  bool _markersEquivalent(List<ArtMarker> current, List<ArtMarker> next) {
    return KubusMapMarkerHelpers.markersEquivalent(current, next);
  }
}
