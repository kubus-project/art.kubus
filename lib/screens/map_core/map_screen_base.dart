import 'dart:async';
import 'dart:math' as math;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import '../../config/config.dart';
import '../../widgets/map_marker_style_config.dart';
import '../../core/app_route_observer.dart';
import '../../core/public_entry_navigation.dart';
import '../../features/map/controller/kubus_map_controller.dart';
import '../../features/map/controller/kubus_map_marker_creation_coordinator.dart';
import '../../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../../features/map/controller/map_overview_controller.dart';
import '../../features/map/controller/map_target_coordinator.dart';
import '../../features/map/controller/map_view_preferences_controller.dart';
import '../../features/map/engine/kubus_map_marker_sync_engine.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../features/map/map_layers_manager.dart';
import '../../features/map/map_view_mode_prefs.dart';
import '../../features/map/navigation/walking_navigation_map_coordinator.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../features/map/nearby/nearby_art_controller.dart';
import '../../features/map/nearby/nearby_results.dart';
import '../../features/map/nearby/public_programme_flag_tracker.dart';
import '../../features/map/nearby/public_programme_flags.dart';
import '../../features/map/nearby/public_programme_viewport_loader.dart';
import '../../features/map/session/kubus_map_session_memory.dart';
import '../../features/map/shared/gang_venue.dart';
import '../../features/map/shared/map_initial_viewport.dart';
import '../../features/map/shared/map_marker_read.dart';
import '../../features/map/shared/map_marker_regroup_gate.dart';
import '../../features/map/shared/map_recenter_controller.dart';
import '../../features/map/shared/map_screen_constants.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/shared/map_target_marker_read_state.dart';
import '../../features/map/telemetry/map_engagement_tracker.dart';
import '../../features/map/tutorial/map_tutorial_coordinator.dart';
import 'map_pending_selection_restore.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/map_marker_overview.dart';
import '../../models/pending_action_intent.dart';
import '../../models/public_venue_projection.dart';
import '../../models/task.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/themeprovider.dart';
import '../../providers/walking_navigation_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/guest_session_service.dart';
import '../../services/map_marker_service.dart';
import '../../services/public_fallback_service.dart';
import '../../services/telemetry/telemetry_service.dart';
import '../../services/walking_location_service.dart';
import '../../services/walking_navigation_diagnostics.dart';
import '../../utils/app_animations.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/debouncer.dart';
import '../../utils/geo_bounds.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/map_destination_actions.dart';
import '../../utils/map_perf_tracker.dart';
import '../../widgets/map/gang_tip_overlay.dart';
import '../../widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import '../../widgets/search/kubus_search_controller.dart';
import 'map_camera_controller.dart';
import 'map_data_coordinator.dart';
import 'map_marker_interaction_controller.dart';
import 'map_marker_render_coordinator.dart';
import 'map_ui_state_coordinator.dart';
import 'marker_visual_sync_coordinator.dart';

/// What both map screens are opened with.
abstract class MapScreenWidget extends StatefulWidget {
  final LatLng? initialCenter;
  final double? initialZoom;
  final bool autoFollow;
  final WalkingNavigationIntent? walkingNavigationIntent;
  final WalkingLocationApi? walkingLocationApi;

  const MapScreenWidget({
    super.key,
    this.initialCenter,
    this.initialZoom,
    this.autoFollow = true,
    this.walkingNavigationIntent,
    this.walkingLocationApi,
  });
}

/// What the phone map and the desktop map do alike: their state, and the
/// members each screen gives in its own way.
mixin MapScreenBase<T extends MapScreenWidget>
    on State<T>, RouteAware
    implements KubusMapMarkerSyncHost {
  late final MapPerfTracker perf = MapPerfTracker(debugLabel);

  // Location and map state
  LatLng? userLocation;

  double? userLocationAccuracyMeters;
  int? userLocationTimestampMs;
  late final WalkingLocationApi walkingLocationApi;
  @override
  ml.MapLibreMapController? mapController;
  ml.MapLibreMapController? deactivateDetachedMapController;
  @override
  MapLayersManager? layersManager;
  @override
  late final KubusMapController kubusMapController;
  late final MapMarkerInteractionController markerInteractionController;

  late final MapEngagementTracker mapEngagement = MapEngagementTracker(
    onEngaged: (kind) => unawaited(
      TelemetryService().trackMapEngaged(kind: kind).catchError((_) {}),
    ),
  );

  late final MapCameraController mapCameraController;
  late final MarkerVisualSyncCoordinator markerVisualSyncCoordinator;
  late final NearbyArtController nearbyArtController;
  List<PublicVenueProjection> _programmeVenues = const [];
  bool programmeReadHasSettled = false;
  bool programmeReadInFlight = false;
  int? settledNearbyCount;
  bool _nearbyCountSnapshotScheduled = false;

  // What each venue's programme looks like on its institution marker (see
  // public_programme_flags.dart). Applied to the loaded markers only inside
  // the visible-marker computation; the loaded marker list itself is not
  // touched, so a viewport refresh can never lose or duplicate a flag.
  Map<String, ProgrammeFlags> programmeFlags = const <String, ProgrammeFlags>{};

  final ProgrammeFlagDecorator programmeFlagDecorator =
      ProgrammeFlagDecorator();

  // Recomputes the flags from the loaded venues as the clock passes the start
  // or end of a programme, and decides what a failed read does to them.
  late final ProgrammeFlagsTracker programmeFlagsTracker;

  late final PublicProgrammeViewportLoader programmeViewportLoader;
  late final MapMarkerLinkedSubjectCoordinator linkedSubjectCoordinator;
  late final MapUiStateCoordinator mapUiStateCoordinator;
  late final MapMarkerRenderCoordinator renderCoordinator;
  final KubusMapBackdropHostController mapBackdropHostController =
      KubusMapBackdropHostController();
  bool autoFollow = true;

  double? deviceHeading; // Compass direction

  Timer? headingExpiryTimer;
  StreamSubscription<CompassEvent>? compassSubscription;
  double lastBearing = MapViewModePrefs.initialBearing;
  double lastPitch = MapViewModePrefs.initialPitch;
  DateTime lastCameraUpdateTime = DateTime.now();
  @override
  bool styleInitialized = false;
  bool styleInitializationInProgress = false;
  WalkingNavigationIntent? walkingIntent;
  WalkingNavigationProvider? walkingNavigationProvider;
  WalkingNavigationSessionLease? walkingNavigationLease;
  WalkingNavigationMapCoordinator? walkingNavigationMapCoordinator;
  int styleEpoch = 0;
  @override
  final Set<String> registeredMapImages = <String>{};
  final Set<String> managedLayerIds = <String>{};
  @override
  final Set<String> managedSourceIds = <String>{};

  // Animation
  late AnimationController animationController;

  final MapMarkerService mapMarkerService = MapMarkerService();
  late final KubusMapMarkerCreationCoordinator markerCreationCoordinator =
      KubusMapMarkerCreationCoordinator(mapMarkerService: mapMarkerService);
  List<ArtMarker> artMarkers = [];
  final PageController markerStackPageController = PageController();
  late final ValueNotifier<Offset?> selectedMarkerAnchorNotifier;
  final Debouncer radiusChangeDebouncer = Debouncer();
  late final MapTargetCoordinator mapTargetCoordinator;

  late final KubusMapOverviewController overviewController =
      KubusMapOverviewController(
    fetch: (bounds, zoom) =>
        mapMarkerService.loadMarkerOverview(bounds: bounds, zoom: zoom),
  );

  String? directTargetMarkerId;
  Object? publicMarkerUrlClaim;
  String? publicMarkerUrlClaimId;
  String? publicMarkerUrlLanguage;
  bool isAppForeground = true;
  bool isRouteVisible = true;

  /// Off while a 3D stage holds the large canvas (a tablet's browser).
  bool mapViewMounted = true;

  PageRoute<dynamic>? subscribedRoute;
  PendingActionProvider? pendingActionProvider;
  PendingActionIntent? refusedMapEntryIntent;
  String? refusedMapEntryAccountKey;
  int lastHandledPendingActionRevision = 0;
  bool openMapEntryResumeInFlight = false;
  int markerOpenRequestId = 0;
  bool pendingMarkerRefresh = false;
  bool pendingMarkerRefreshForce = false;
  late final MapDataCoordinator mapDataCoordinator;
  late final MapViewPreferencesController mapViewPreferencesController;

  // Map search (shared controller + UI)
  late final KubusSearchController mapSearchController;

  KubusMapFilterState filterState = KubusMapFilterState.defaults();

  Map<ArtMarkerType, bool> get markerLayerVisibility => <ArtMarkerType, bool>{
        for (final type in ArtMarkerType.values)
          type: filterState.visibleContentLayers.contains(type),
      };

  bool isometricViewEnabled = MapViewModePrefs.enabled;

  double get effectiveRadiusKm => filterState.nearMeRadiusKm;

  final ValueNotifier<GangTipOverlayCardLayout?> gangTipCardLayout =
      ValueNotifier<GangTipOverlayCardLayout?>(null);
  bool _pendingSafeSetState = false;
  int debugMarkerTapCount = 0;
  late final KubusMapMarkerSyncEngine markerSyncEngine =
      KubusMapMarkerSyncEngine(this);

  @override
  String get markerSourceId => MapScreenConstants.markerSourceId;

  @override
  bool get hostMounted => mounted;

  @override
  BuildContext get hostContext => context;

  @override
  double get syncZoom => cameraZoom;

  @override
  double get clusterTopologyZoom => regroupGate.topologyZoomFor(cameraZoom);

  @override
  MapMarkerOverview? get markerOverview =>
      PublicFallbackService().isIpfsFallbackMode
          ? null
          : overviewController.drawableOverview;

  /// The overview can express the content-layer toggles but not filters that
  /// depend on per-artwork state, so those fall back to detailed markers.
  bool get overviewAllowedByFilters =>
      filterState.discoveryStatus == KubusMapDiscoveryStatus.all &&
      !filterState.arOnly &&
      !filterState.favoritesOnly &&
      mapSearchController.state.query.trim().isEmpty;

  @override
  double get clusterMaxZoom => MapScreenConstants.clusterMaxZoom;

  @override
  Color resolveArtMarkerBaseColor(
    ArtMarker marker,
    ThemeProvider themeProvider,
  ) =>
      resolveArtMarkerColor(marker, themeProvider);

  @override
  void onMarkerSourceWrite() => debugMarkerSourceWriteCount += 1;

  @override
  void requestMarkerResync() => requestMarkerVisualSync(force: true);

  @override
  Future<void> afterMarkerSync(ThemeProvider themeProvider) async {}

  int debugMarkerSourceWriteCount = 0;
  int webResizeRecoveryToken = 0;
  late AnimationController ambientMarkerController;
  final GlobalKey mapViewKey = GlobalKey();
  bool? lastAppliedMapThemeDark;
  int? _lastAppliedMapAccentArgb;
  bool _themeResyncScheduled = false;
  final KubusMarkerRegroupGate regroupGate = KubusMarkerRegroupGate();

  // Camera helpers
  late LatLng cameraCenter;

  LatLng? lastMarkerFetchCenter;
  DateTime? lastMarkerFetchTime;
  GeoBounds? loadedViewportBounds;
  int? loadedViewportZoomBucket;
  bool initialLocaleViewportApplied = false;
  bool openingLocationPending = true;
  KubusMapSessionMemory? sessionMemory;
  final MapPendingSelectionRestore pendingRestoreSelection =
      MapPendingSelectionRestore();
  bool _initialLocaleResolved = false;
  LatLng? pendingTargetMarkerLoad;
  int? pendingTargetMarkerLoadRequest;
  Completer<void>? pendingTargetMarkerLoadCompleter;
  final MapTargetMarkerReadState targetMarkerReadState =
      MapTargetMarkerReadState();

  bool isLoadingMarkers = false; // Tracks the latest marker request

  bool filterRequestFailed = false;

  /// Where the last read around the person failed, for what is still asked.
  LatLng? nearReadFailedAt;

  bool filterLoading = false;
  bool hasReadMarkers = false;

  /// The world view was drawn since the last read of a place: the records held
  /// describe an earlier view and are not listed.
  bool viewListStale = false;

  /// Whether what the list holds was read around the visitor, not for a view.
  bool listReadNear = false;

  /// Whether the read in flight is one around the person, not of a view.
  bool readingNear = false;

  /// What the Nearby surfaces may say. A notifier, so a read redraws only them.
  final ValueNotifier<MapMarkerRead> markerRead =
      ValueNotifier<MapMarkerRead>(MapMarkerRead.reading);

  final MapMarkerReadGate markerReadGate = MapMarkerReadGate();

  /// Why the latest location request brought no position; null while one the
  /// visitor asked for runs, and after a position.
  WalkingLocationAccessStatus? locationFailure;

  bool checkingServer = false;
  int markerRequestId = 0;
  bool lastObservedIpfsFallbackMode = false;

  /// What both maps let go of first when they close.
  void disposeMapBase() {
    markerRead.dispose();
    programmeViewportLoader.dispose();
    programmeFlagsTracker.dispose();
    PublicEntryNavigation.instance.release(publicMarkerUrlClaim);
    PublicEntryNavigation.instance.releaseBackStep(panelStep);
    publicMarkerUrlClaim = null;
    publicMarkerUrlClaimId = null;
    recenter.dispose();
    userLocationAnimator.dispose();
    headingExpiryTimer?.cancel();
    if (walkingIntent != null) {
      walkingNavigationProvider?.stopOwned(walkingNavigationLease);
    }
    markerSyncEngine.dispose();
  }

  void releaseWalking() {
    final navigation = walkingNavigationProvider;
    if (navigation != null && navigation.stopOwned(walkingNavigationLease)) {
      // Removing the binding also removes its scheduled idle update. Clear
      // the line now while this controller still owns the map.
      walkingNavigationMapCoordinator?.resumeFollow();
      unawaited(walkingNavigationMapCoordinator?.sync(navigation));
    }
    walkingNavigationLease = null;
    walkingNavigationProvider = null;
    walkingIntent = null;
    isometricViewEnabled =
        mapViewPreferencesController.value.isometricViewEnabled;
  }

  /// Reads the programme of the venues in view and keeps their flags current.
  void buildProgrammeReads({required bool Function() nearbyOpen}) {
    programmeFlagsTracker = ProgrammeFlagsTracker(
      includeEvents: () => AppConfig.isFeatureEnabled('events'),
      includeExhibitions: () => AppConfig.isFeatureEnabled('exhibitions'),
      onChanged: applyProgrammeFlags,
      // The failed reads have run out and the flags are gone: read again
      // without waiting for the camera to move.
      onExpired: scheduleProgrammeVenueLoad,
      now: () => debugProgrammeClockForTest?.call() ?? DateTime.now(),
    );
    programmeViewportLoader = PublicProgrammeViewportLoader(
      fetch: (bounds, read) =>
          (debugProgrammeFetchForTest ?? fetchProgrammeVenues)(bounds, read),
      onLoading: () {
        programmeReadInFlight = true;
        if (nearbyOpen()) safeSetState(() {});
      },
      onLoaded: (venues) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        setProgrammeVenues(venues);
        programmeFlagsTracker.update(venues);
        refreshNearbyCountSnapshotIfSettled();
        if (nearbyOpen()) safeSetState(() {});
      },
      onFailure: (error) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        AppConfig.debugPrint(
          'Map: nearby programme read failed: $error',
        );
        programmeFlagsTracker.recordFailure();
        // The works and places that were read are counted all the same.
        refreshNearbyCountSnapshotIfSettled();
        if (nearbyOpen()) safeSetState(() {});
      },
    );
  }

  /// The marker renderer and the two animations that drive it.
  void buildMarkerRendering({
    required String screenName,
    required bool Function() isCameraMoving,
    required TickerProvider vsync,
  }) {
    renderCoordinator = MapMarkerRenderCoordinator(
      screenName: screenName,
      isMounted: () => mounted,
      isStyleInitialized: () => styleInitialized,
      isStyleInitInProgress: () => styleInitializationInProgress,
      isCameraMoving: isCameraMoving,
      getLastPitch: () => lastPitch,
      getKubusMapController: () => kubusMapController,
      getMapController: () => mapController,
      getLayersManager: () => layersManager,
      getLocationAccentColor: () => context.read<ThemeProvider>().accentColor,
      getSelectionController: () => animationController,
      getAmbientController: () => ambientMarkerController,
      getManagedLayerIds: () => managedLayerIds,
      isPollingEnabled: () => pollingEnabled,
    );
    animationController = AnimationController(
      duration: MapMarkerStyleConfig.selectionPopDuration,
      vsync: vsync,
    )..addListener(renderCoordinator.handleAnimationTick);
    ambientMarkerController = AnimationController(
      duration: MapMarkerStyleConfig.badgeBobPeriod,
      vsync: vsync,
    )..addListener(renderCoordinator.handleAnimationTick);
  }

  void safeSetState(VoidCallback fn) {
    if (!mounted) return;

    // Guard against setState being invoked synchronously during build.
    // (Avoids needing any build()-time bookkeeping.)
    final phase = SchedulerBinding.instance.schedulerPhase;
    final bool shouldDefer = phase == SchedulerPhase.persistentCallbacks;
    if (shouldDefer) {
      if (_pendingSafeSetState) return;
      _pendingSafeSetState = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pendingSafeSetState = false;
        if (!mounted) return;
        if (countsSafeSetStates) {
          perf.recordSetState('safeSetState(postFrame)');
        }
        setState(fn);
      });
      return;
    }
    if (countsSafeSetStates) {
      perf.recordSetState('safeSetState');
    }
    setState(fn);
  }

  Future<void> applyInitialLocaleViewportIfNeeded() async {
    if (openingLocationPending ||
        initialLocaleViewportApplied ||
        !MapInitialViewport.shouldApplyLocaleFallback(
          hasExplicitTarget:
              widget.initialCenter != null || widget.initialZoom != null,
          hasWalkingIntent: walkingIntent != null,
          autoFollowHasLiveLocation: autoFollow && userLocation != null,
        )) {
      return;
    }
    initialLocaleViewportApplied = true;
    final viewport = MapInitialViewport.forLocale(
      Localizations.localeOf(context),
    );
    perf.logEvent('initialViewportResolved');
    await kubusMapController.fitBounds(
      viewport.fitBounds.southWest,
      viewport.fitBounds.northEast,
    );
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);

    final center = widget.initialCenter;
    final cameraChanged = oldWidget.initialCenter != center ||
        oldWidget.initialZoom != widget.initialZoom;
    if (!cameraChanged || center == null) return;

    // Browser Back/Forward can update a map URL while this screen is still
    // mounted. Route the new camera through the shared map camera controller;
    // never let location follow or marker-target selection take ownership.
    yieldFollowToDeliberateCamera();
    autoFollow = false;
    kubusMapController.setAutoFollow(false);
    cameraCenter = center;
    cameraZoom = widget.initialZoom ?? cameraZoom;
    initialLocaleViewportApplied = true;
    unawaited(
      mapCameraController.animateTo(
        center,
        zoom: cameraZoom,
        duration: Duration.zero,
      ),
    );
  }

  bool searchRestrictsMarkers = false;
  Object? panelStep;
  bool _panelWasOpen = false;

  void tellOpenPanel() {
    final open = panelIsOpen;
    KubusMapSurfaceTransitionHelpers.panelVisibility(
      open,
      _panelWasOpen,
      () => resumeMapTutorialWhenFree(reason: 'surface-closed'),
      (value) {
        _panelWasOpen = value;
        PublicEntryNavigation.instance.visibilityChanged();
      },
    );
  }

  void resolveInitialLocaleViewport() {
    if (_initialLocaleResolved) return;
    _initialLocaleResolved = true;

    final viewport = MapInitialViewport.forLocale(
      Localizations.localeOf(context),
    );
    cameraCenter = widget.initialCenter ?? viewport.initialCenter;
    cameraZoom = widget.initialZoom ?? viewport.initialZoom;

    // A layout swap (rotation, resized window) recreates this screen. Open
    // where the previous map was instead of at the locale opening, unless this
    // entry carries an explicit target.
    final memory = Provider.of<KubusMapSessionMemory?>(context, listen: false);
    sessionMemory = memory;
    final saved = memory?.camera;
    if (saved != null &&
        memory!.canRestore(
          hasExplicitCenterOrZoom:
              widget.initialCenter != null || widget.initialZoom != null,
          hasWalkingIntent: walkingIntent != null,
        )) {
      cameraCenter = saved.center;
      cameraZoom = saved.zoom;
      kubusMapController.setAutoFollow(false);
      autoFollow = false;
      initialLocaleViewportApplied = true;
      filterState = memory.filters;
      kubusMapController.setMarkerTypeVisibility(markerLayerVisibility);
      pendingRestoreSelection.remember(memory.selectedMarker);
      final query = memory.query;
      if (query.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) mapSearchController.commitSelection(query);
        });
      }
    }
  }

  /// The shell handed this map a place somebody asked for: that place is what
  /// they came to see, so the first tour waits for the next time.
  bool askedForPlace = false;

  Future<void> trackGuestMapEntry() async {
    try {
      // Public discovery signal for all visitors (once per session); the
      // guest-only event stays scoped to cold ?mode=guest entries.
      await TelemetryService().trackMapOpened();
      if (await GuestSessionService.isGuestActive()) {
        await TelemetryService().trackGuestMapLoaded();
      }
    } catch (_) {
      // Analytics must never affect the map.
    }
  }

  bool get pollingEnabled => isAppForeground && mapTabShown && isRouteVisible;

  /// Leaving passes through several steps (inactive, hidden, paused) and a
  /// stream counts its pauses: paused once, it runs again at the first resume.
  void pauseStream(StreamSubscription<dynamic>? stream, String name) {
    if (stream == null || stream.isPaused) return;
    stream.pause();
    perf.subscriptionStopped(name);
  }

  void resumeStream(StreamSubscription<dynamic>? stream, String name) {
    if (stream == null || !stream.isPaused) return;
    stream.resume();
    perf.subscriptionStarted(name);
  }

  /// A stream opened while the page is hidden waits like the others.
  void streamOpened(StreamSubscription<dynamic>? stream, String name) {
    perf.subscriptionStarted(name);
    if (!pollingEnabled) pauseStream(stream, name);
  }

  void clearPendingRestoreSelection() =>
      _forgetPendingRestore(pendingRestoreSelection.clear());

  void updatePendingRestoreSelection(String? markerId) => _forgetPendingRestore(
        pendingRestoreSelection.selectionChanged(markerId),
      );

  void deletePendingRestoreSelection(String markerId) =>
      _forgetPendingRestore(pendingRestoreSelection.delete(markerId));

  void _forgetPendingRestore(ArtMarker? marker) {
    if (marker != null && sessionMemory?.selectedMarker?.id == marker.id) {
      sessionMemory?.rememberSelection(null);
    }
  }

  bool get screenLeft => !isRouteVisible || !shellShowsScreen;

  void unsubscribeRouteObserver({required String source}) {
    final route = subscribedRoute;
    if (route == null) return;
    subscribedRoute = null;
    try {
      appRouteObserver.unsubscribe(this);
    } catch (error, stack) {
      if (kDebugMode) {
        debugPrint(
          '$debugLabel: route observer unsubscribe failed ($source): $error',
        );
        debugPrintStack(stackTrace: stack);
      }
    }
  }

  void scheduleWebMapResizeRecovery({required String reason}) {
    if (!kIsWeb) return;
    safeSetState(() => webResizeRecoveryToken += 1);
    perf.logEvent(
      'webResizeRecovery',
      extra: <String, Object?>{'reason': reason},
    );
  }

  @override
  void didPushNext() {
    KubusMapRouteAwareHelpers.didPushNext(setRouteVisible: setRouteVisible);
  }

  @override
  void didPop() {
    setRouteVisible(false);
  }

  @override
  void didPopNext() {
    KubusMapRouteAwareHelpers.didPopNext(setRouteVisible: setRouteVisible);
    unawaited(resumeSettledPendingAction());
    unawaited(resumeOpenMapEntry());
  }

  /// Repaints the marker overlay after a save/like toggle so the action icon
  /// and label reflect the new engagement state immediately.
  void handleOverlayEngagementChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Color resolveArtMarkerColor(ArtMarker marker, ThemeProvider themeProvider) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    // Delegate to centralized marker color utility
    return AppColorUtils.markerSubjectColor(
      markerType: marker.displayType.name,
      metadata: marker.displayType == marker.type ? marker.metadata : null,
      scheme: scheme,
      roles: roles,
    );
  }

  double desiredPitch() {
    if (!isometricViewEnabled) return 0.0;
    return MapViewModePrefs.initialPitch;
  }

  /// A deliberate camera move (a map link, a search result) outranks
  /// follow-me. While following, every compass heading update re-aims the
  /// camera at its current centre and zoom, and on a device with a heading
  /// stream that cancels the move before it gets anywhere: a cold map link
  /// selected the right marker but stayed at world scale.
  void yieldFollowToDeliberateCamera() {
    recenter.supersede();
    if (!autoFollow) return;
    kubusMapController.setAutoFollow(false);
    safeSetState(() => autoFollow = false);
  }

  @override
  double markerPixelRatio() {
    if (kIsWeb) return 1.0;
    final dpr = WidgetsBinding
            .instance.platformDispatcher.implicitView?.devicePixelRatio ??
        1.0;
    return dpr.clamp(1.0, 2.5);
  }

  /// The map settled. The viewport's programme is read whether or not the
  /// nearby panel is open: it also decides the flags on the institution
  /// markers.
  bool wasWorld = false;

  /// The programme flags changed (a read, the clock, or a failure): redraw the
  /// institution markers. Replaces the previous flags wholesale: a venue that
  /// left the read, or lost its programme, loses its flags.
  void applyProgrammeFlags(Map<String, ProgrammeFlags> flags) {
    if (!mounted) return;
    programmeFlags = flags;
    applyVisibleMarkers();
    unawaited(
      syncMapMarkersSafe(themeProvider: context.read<ThemeProvider>()),
    );
  }

  @visibleForTesting
  void debugApplyProgrammeVenuesForTest(List<PublicVenueProjection> venues) =>
      programmeFlagsTracker.update(venues);

  @visibleForTesting
  void debugRecordProgrammeFailureForTest() =>
      programmeFlagsTracker.recordFailure();

  @visibleForTesting
  Map<String, String> get debugMarkerFlagKeysForTest => <String, String>{
        for (final rendered in kubusMapController.buildRenderedMarkers())
          rendered.marker.id: rendered.marker.programmeFlags.key,
      };

  Future<List<PublicVenueProjection>> fetchProgrammeVenues(
    GeoBounds bounds,
    ProgrammeReadControl read,
  ) =>
      BackendApiService().getPublicVenueProjectionsInBounds(
        bounds,
        isSuperseded: () => read.isSuperseded,
        onTruncated: read.markTruncated,
      );

  /// Holds the venues of the last read. Only the nearby panel shows them, so
  /// the screen is rebuilt for them only while that panel is up; a panel that
  /// opens later reads what is held.
  void setProgrammeVenues(List<PublicVenueProjection> venues) {
    if (_programmeVenues.isEmpty && venues.isEmpty) return;
    if (nearbyListShown) {
      _programmeVenuesRebuilds += 1;
      safeSetState(() => _programmeVenues = venues);
    } else {
      _programmeVenues = venues;
    }
  }

  void scheduleNearbyCountSnapshot() {
    if (_nearbyCountSnapshotScheduled) return;
    _nearbyCountSnapshotScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearbyCountSnapshotScheduled = false;
      refreshNearbyCountSnapshotIfSettled();
    });
  }

  void refreshNearbyCountSnapshotIfSettled() {
    if (!mounted ||
        !programmeReadHasSettled ||
        programmeReadInFlight ||
        isLoadingMarkers ||
        !hasReadMarkers ||
        viewListStale ||
        overviewController.isActive) {
      return;
    }
    final provider = context.read<ArtworkProvider>();
    if (!provider.hasLoadedArtworks && !provider.artworksReadFailed) {
      // Nobody else may be reading the list: a sign-out forgets it.
      unawaited(provider.loadArtworks());
      return;
    }
    final allArtworks = provider.artworks;
    final base = nearbyBasePosition;
    final visible = nearbyResults(
      artworks: nearArtworks(filteredNearbyArtworks(allArtworks)),
      allArtworks: allArtworks,
      markers: nearMarkers,
      programmeVenues: nearVenues,
      filterState: filterState,
      searchQuery: mapSearchController.state.query,
      basePosition: base,
    );
    if (settledNearbyCount == visible.count) return;
    settledNearbyCount = visible.count;
    safeSetState(() {});
  }

  int _programmeVenuesRebuilds = 0;

  /// How often a programme read rebuilt the screen. For tests.
  @visibleForTesting
  int get debugProgrammeVenuesRebuildsForTest => _programmeVenuesRebuilds;

  /// A venue read to use in place of the backend's, for tests.
  @protected
  Future<List<PublicVenueProjection>> Function(
    GeoBounds bounds,
    ProgrammeReadControl read,
  )? debugProgrammeFetchForTest;

  /// The clock the programme flags read, in place of the real one, for tests.
  @protected
  DateTime Function()? debugProgrammeClockForTest;

  /// A viewport to report in place of the platform map's, for tests.
  @protected
  GeoBounds? debugVisibleBoundsForTest;

  @visibleForTesting
  void debugHandleCameraIdleForTest() => handleCameraIdle();

  @visibleForTesting
  void debugHandleLifecycleForTest(AppLifecycleState state) =>
      didChangeAppLifecycleState(state);

  @visibleForTesting
  List<PublicVenueProjection> get debugProgrammeVenuesForTest =>
      _programmeVenues;

  /// Back in the foreground: apply what the clock did meanwhile, and when the
  /// last read is older than the tracker's interval read again, as the area it
  /// covered may have a programme it did not have.
  void refreshProgrammeAfterResume() {
    programmeFlagsTracker.refresh();
    if (!programmeFlagsTracker.isStale) return;
    programmeViewportLoader.invalidate();
    scheduleProgrammeVenueLoad();
  }

  /// The map is hidden (another tab or route on top, or the app in the
  /// background): the programme read waits and the flags stand still. Nothing
  /// is scheduled, sent, retried or redrawn until the map is visible again.
  void suspendProgramme() {
    programmeViewportLoader.suspend();
    programmeReadInFlight = false;
    programmeFlagsTracker.suspend();
  }

  /// The map is visible again: the flags are recomputed from the venues held
  /// and the viewport is read once.
  void resumeProgramme() {
    if (!programmeViewportLoader.resume()) return;
    programmeFlagsTracker.resume();
    scheduleProgrammeVenueLoad();
  }

  Future<void> loadProgrammeVenuesForViewport() async {
    if (!pollingEnabled) {
      suspendProgramme();
      return;
    }
    final bounds = await kubusMapController.visibleBounds(
      override: debugVisibleBoundsForTest,
    );
    if (!mounted || bounds == null) return;
    await programmeViewportLoader.load(bounds);
  }

  /// Camera idles come in bursts (a fling, a zoom, a recentre), so the
  /// programme read waits for the camera to have been still for a moment.
  /// Programmatic moves are not skipped: a search, a deep link or the first
  /// recentre lands somewhere new and its institutions need their flags.
  void scheduleProgrammeVenueLoad() {
    if (!pollingEnabled) {
      suspendProgramme();
      return;
    }
    programmeViewportLoader.scheduleLoad(() async {
      if (!mounted) return null;
      return kubusMapController.visibleBounds(
        override: debugVisibleBoundsForTest,
      );
    });
  }

  @override
  int clusterGridLevelForZoom(double zoom) =>
      MapScreenConstants.clusterGridLevelForZoom(zoom);

  void queueMarkerVisualRefreshForZoom(double zoom) {
    final change = regroupGate.update(
      zoom: zoom,
      clusterMaxZoom: MapScreenConstants.clusterMaxZoom,
      gridLevelForZoom: clusterGridLevelForZoom,
    );
    if (change == KubusMarkerRegroup.none) return;
    // The grouping changed: ease the new marker/cluster arrangement in with a
    // soft scale/opacity pop instead of snapping between layouts. A level of
    // detail boundary only rewrites the artwork, so it does not regroup.
    if (change == KubusMarkerRegroup.topology) {
      kubusMapController.animateMarkerRegroup();
    }
    requestMarkerVisualSync();
  }

  void requestMarkerVisualSync({bool force = false}) {
    markerVisualSyncCoordinator.request(force: force);
  }

  Future<void> syncMapMarkersSafe({required ThemeProvider themeProvider}) =>
      markerSyncEngine.syncMarkersSafe(themeProvider: themeProvider);

  Future<void> applyThemeToMapStyle({
    required ThemeProvider themeProvider,
  }) async {
    final controller = mapController;
    if (controller == null) return;
    if (!styleInitialized) return;

    final scheme = Theme.of(context).colorScheme;
    try {
      await layersManager?.safeSetLayerProperties(
        MapScreenConstants.locationLayerId,
        ml.CircleLayerProperties(
          circleRadius: 6,
          circleColor: KubusMapMarkerHelpers.hexRgb(themeProvider.accentColor),
          circleOpacity: 1.0,
          circleStrokeWidth: 2,
          circleStrokeColor: KubusMapMarkerHelpers.hexRgb(scheme.surface),
        ),
      );
    } catch (_) {
      // Best-effort: style swaps or platform limitations can reject updates.
    }

    await layersManager?.safeSetLayerProperties(
      kubusMapController.ids.layers.locationAccuracyLayerId,
      kubusLocationAccuracyProperties(color: themeProvider.accentColor),
    );
    await layersManager?.refreshLocationAccent(themeProvider.accentColor);
    if (!mounted) return;
    renderCoordinator.requestStyleUpdate(force: true);
  }

  void maybeScheduleThemeResync(ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    final last = lastAppliedMapThemeDark;
    final accentArgb = themeProvider.accentColor.toARGB32();
    if (last == isDark && _lastAppliedMapAccentArgb == accentArgb) return;
    _lastAppliedMapAccentArgb = accentArgb;
    lastAppliedMapThemeDark = isDark;
    if (!styleInitialized) return;
    if (_themeResyncScheduled) return;
    _themeResyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _themeResyncScheduled = false;
      if (!mounted) return;
      unawaited(applyThemeToMapStyle(themeProvider: themeProvider));
      unawaited(syncMapMarkersSafe(themeProvider: themeProvider));
    });
  }

  late final KubusUserLocationAnimator userLocationAnimator =
      KubusUserLocationAnimator(write: _writeUserLocation);

  Future<void> syncUserLocation() async {
    if (!mounted || !styleInitialized) return;
    final media = MediaQuery.maybeOf(context);
    await userLocationAnimator.update(
      userLocation,
      styleEpoch: kubusMapController.styleEpoch,
      headingDegrees: hasLiveLocationFix &&
              userLocationTimestampMs != null &&
              DateTime.now().millisecondsSinceEpoch - userLocationTimestampMs! <
                  30000
          ? deviceHeading
          : null,
      reduceMotion: media?.disableAnimations == true ||
          media?.accessibleNavigation == true,
    );
  }

  Future<void> _writeUserLocation(LatLng? position, int epoch) async {
    if (!mounted || kubusMapController.styleEpoch != epoch) return;
    await KubusMapSourceSyncHelpers.syncPointSource(
      controller: mapController,
      styleInitialized: styleInitialized,
      managedSourceIds: managedSourceIds,
      sourceId: MapScreenConstants.locationSourceId,
      featureId: 'me',
      position: position,
      accuracyMeters: hasLiveLocationFix ? userLocationAccuracyMeters : null,
      headingDegrees:
          hasLiveLocationFix ? userLocationAnimator.headingDegrees : null,
    );
  }

  WalkingNavigationMapCoordinator get walkingCoordinator =>
      walkingNavigationMapCoordinator ??= WalkingNavigationMapCoordinator(
        layersManager: () => layersManager,
        isStyleReady: () => styleInitialized,
        shouldFollow: () => autoFollow,
        followCamera: (position) => moveMapTo(
          position,
          math.max(cameraZoom, 18),
          heading: deviceHeading,
        ),
        fitRouteBounds: fitWalkingRouteBounds,
      );

  void resumeWalkingNavigation(WalkingNavigationProvider navigation) {
    final position = navigation.currentPosition;
    if (position == null) return;
    walkingCoordinator.resumeFollow();
    setState(() {
      autoFollow = true;
      isometricViewEnabled = true;
    });
    kubusMapController.setAutoFollow(true);
    unawaited(applyIsometricCamera(enabled: true));
    unawaited(moveMapTo(position, math.max(cameraZoom, 18)));
    WalkingNavigationDiagnostics.record('navigation_resumed');
  }

  Future<void> openExternalWalking(
    WalkingNavigationProvider navigation,
  ) async {
    final intent = navigation.intent;
    if (intent == null) return;
    await MapDestination.fromWalkingIntent(intent).openWalkingExternally();
  }

  void viewWalkingDestination(WalkingNavigationProvider navigation) {
    final destination = navigation.intent?.destination;
    if (destination == null) return;
    clearPendingRestoreSelection();
    kubusMapController.dismissSelection();
    unawaited(moveMapTo(destination, math.max(cameraZoom, 17)));
  }

  Future<void> syncMapMarkers({required ThemeProvider themeProvider}) =>
      markerSyncEngine.syncMarkers(themeProvider: themeProvider);

  final MapVenueFacts venueFacts = MapVenueFacts();

  void onVenueLoaded() {
    if (mounted) setState(() {});
  }

  String? venueFactTextForMarker(ArtMarker marker) =>
      venueFacts.factText(context, marker, onLoaded: onVenueLoaded);

  /// Re-measures the Discovery Path card's platform backdrop region across its
  /// open/close size animation so the web DOM blur tracks the card instead of
  /// lagging behind. No-op off web (native uses a real BackdropFilter that
  /// follows the size automatically).
  void scheduleDiscoveryBackdropSync() {
    if (!kIsWeb) return;
    final medium = context.animationTheme.medium;
    void resync() {
      if (!mounted) return;
      setState(() {});
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => resync());
    Future.delayed(medium ~/ 2, resync);
    Future.delayed(medium + const Duration(milliseconds: 32), resync);
  }

  Widget buildTaskProgressRow(TaskProgress progress) {
    return KubusMapTaskProgressRow.build(context: context, progress: progress);
  }

  /// Called when a moved view is asked for again. For tests.
  @protected
  VoidCallback? debugOnAskedAgainForTest;

  List<PublicVenueProjection> get nearVenues => viewListStale
      ? const <PublicVenueProjection>[]
      : targetMarkerReadState.venuesForNearby(_programmeVenues);

  // Each screen gives these its own way; the map mixins give the rest.
  bool get hasLiveLocationFix;
  LatLng get nearbyBasePosition;
  List<Artwork> filteredNearbyArtworks(List<Artwork> artworks);
  double get cameraZoom;
  set cameraZoom(double value);
  void askForLocation();
  bool get countsSafeSetStates;
  bool get panelIsOpen;
  String get tutorialOwnerRoute;
  String get tutorialReasonPrefix;
  String get tutorialHiddenReason;
  bool get somethingIsOpen;
  bool get mapTabShown;
  bool get shellShowsScreen;
  void setRouteVisible(bool isVisible);
  Future<void> reloadAfterFilter();
  List<MapTutorialStepBinding> buildMapTutorialStepBindings(
    AppLocalizations l10n,
  );
  void didChangeAppLifecycleState(AppLifecycleState state);
  bool get skipsViewReadOffline;
  bool get dropsMeasuredReadOffline;
  void commitLoadedMarkers(
    List<ArtMarker> merged, {
    required bool markersChanged,
    required bool viewChanged,
    required bool releasedHandoff,
    required ThemeProvider themeProvider,
  });
  void handleMarkerDeleted(String markerId);
  void handleMarkerTap(
    ArtMarker marker, {
    List<ArtMarker> stackedMarkers = const [],
  });
  Future<void> startMarkerCreationFlow({
    LatLng? position,
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  });
  Future<void> applyIsometricCamera({
    required bool enabled,
  });
  void handleCameraIdle();
  bool get nearbyListShown;
  MapRecenterController get recenter;
  Future<void> moveMapTo(LatLng target, double zoom, {double? heading});
  Future<void> fitWalkingRouteBounds(WalkingRouteBounds bounds);
  String get claimSourceScreen;
  bool get claimLeftWithRoute;
  bool isCurrentMarkerOpenRequest(ArtMarker marker, int? requestId);
  void noteMarkerOpen();
  Future<void> openEventFromMarker(
    ArtMarker marker,
    KubusEvent? event, {
    required int requestId,
  });
  Future<void> presentExhibitionFromMarker(
    NavigatorState navigator,
    ArtMarker marker,
    String exhibitionId,
    Exhibition fetched,
  );
  Future<void> openMarkerDetail(
    ArtMarker marker,
    Artwork? artwork, {
    required int requestId,
  });
  Future<void> openMarkerWithArrival(
    ArtMarker marker,
    FutureOr<void> Function() openDestination,
  );
  Future<void> openMarkerInfoDetail(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
    int? requestId,
  });
  String markerQueryFiltersKey();
  Iterable<String> get extraVisibleMarkerIds;
  Future<void> reloadAfterServerReturns();
  void resumeMapTutorialWhenFree({required String reason});
  Future<void> resumeOpenMapEntry({bool retry = false});
  Future<void> resumeSettledPendingAction();
  void restorePendingSelection();
  void applyVisibleMarkers({
    Set<String> removedCrowdPagerMemberIds = const <String>{},
  });
  List<ArtMarker> get nearMarkers;
  List<Artwork> nearArtworks(List<Artwork> filtered);
}
