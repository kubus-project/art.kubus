import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:provider/provider.dart';
import '../features/map/shared/map_screen_shared_helpers.dart';
import '../features/map/shared/map_marker_read.dart';
import '../features/map/shared/marker_signer_ready.dart';
import '../features/map/shared/map_marker_overlay_acknowledgement.dart';
import '../features/map/shared/map_artwork_filtering.dart';
import '../features/map/shared/map_marker_filtering.dart';
import '../features/map/shared/map_spatial_framing.dart';
import '../features/map/filters/map_filter_state.dart';
import '../features/map/shared/map_marker_overlay_actions.dart';
import '../features/map/shared/map_marker_chrome_occlusion_plan.dart';
import '../features/map/shared/map_marker_overlay_presentation.dart';
import '../features/map/shared/gang_presence.dart';
import '../features/map/shared/map_marker_selection_resolver.dart';
import '../features/map/shared/map_overlay_sizing.dart';
import '../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../features/map/shared/marker_overlay_card_metrics.dart';
import '../features/map/shared/map_passive_chrome_visibility.dart';
import '../features/map/shared/map_recenter_controller.dart';
import '../features/map/shared/map_recenter_feedback.dart';
import '../widgets/map/map_result_rows.dart';
import '../widgets/map/map_holiday_snow.dart';
import '../widgets/common/kubus_arrival.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../providers/artwork_provider.dart';
import '../providers/task_provider.dart';
import '../providers/wallet_provider.dart';
import '../providers/pending_action_provider.dart';
import '../providers/themeprovider.dart';
import '../providers/map_deep_link_provider.dart';
import '../providers/walking_navigation_provider.dart';
import '../providers/public_entity_takeover_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/main_tab_provider.dart';
import '../providers/exhibitions_provider.dart';
import '../providers/events_provider.dart';
import '../providers/marker_management_provider.dart';
import '../providers/attendance_provider.dart';
import '../models/artwork.dart';
import '../models/pending_action_intent.dart';
import '../models/map_marker_subject.dart';
import '../services/account_identity.dart';
import '../services/large_canvas_hold.dart';
import '../services/ar_integration_service.dart';
import '../services/map_data_controller.dart';
import '../services/public_fallback_service.dart';
import '../services/share/share_types.dart';
import '../widgets/public_entity_takeover_ready.dart';
import '../services/push_notification_service.dart';
import '../services/map_attribution_helper.dart';
import '../services/walking_location_service.dart';
import '../services/walking_navigation_diagnostics.dart';
import '../core/app_route_observer.dart';
import '../core/public_entry_navigation.dart';
import '../core/startup_trace.dart';
import '../models/art_marker.dart';
import '../models/event.dart';
import '../models/exhibition.dart';
import '../widgets/map_marker_style_config.dart';
import '../utils/app_animations.dart';
import '../utils/artwork_navigation.dart';
import '../utils/design_tokens.dart';
import '../utils/creator_shell_navigation.dart';

import '../utils/keyboard_activation_tracker.dart';
import '../utils/kubus_map_tokens.dart';
import '../utils/map_marker_subject_loader.dart';
import '../utils/map_viewport_utils.dart';
import '../utils/map_performance_debug.dart';
import '../utils/map_coordinate_rules.dart';
import '../utils/institution_navigation.dart';
import '../utils/user_profile_navigation.dart';
import '../widgets/map_marker_dialog.dart';
import '../providers/tile_providers.dart';
import '../widgets/art_map_view.dart';
import '../services/backend_api_service.dart';
import '../services/contextual_auth_gate.dart';
import '../services/map_style_service.dart';
import '../services/settings_service.dart';
import '../config/config.dart';
import '../features/map/controller/map_view_preferences_controller.dart';
import '../features/map/map_view_mode_prefs.dart';
import '../features/map/shared/map_screen_constants.dart';
import '../features/map/shared/map_initial_viewport.dart';
import '../features/map/navigation/map_shell_request.dart';
import '../features/map/navigation/walking_navigation_models.dart';
import '../features/map/map_layers_manager.dart';
import '../features/map/map_overlay_stack.dart';
import '../widgets/map/marker_selection_detail.dart';
import '../widgets/map/gang_tip_overlay.dart';
import '../features/map/controller/kubus_map_controller.dart';
import '../features/map/controller/kubus_map_marker_creation_coordinator.dart';
import '../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../features/map/controller/map_target_coordinator.dart';
import '../features/map/shared/map_marker_lod.dart';
import '../features/map/nearby/nearby_art_controller.dart';
import '../features/map/nearby/nearby_results.dart';
import '../features/map/nearby/public_programme_flag_tracker.dart';
import '../features/map/nearby/public_programme_viewport_loader.dart';
import '../features/map/tutorial/map_tutorial_coordinator.dart';
import 'events/event_detail_screen.dart';
import 'events/exhibition_detail_screen.dart';
import '../widgets/glass_components.dart';
import '../widgets/kubus_snackbar.dart';
import '../widgets/map_overlay_blocker.dart';
import '../widgets/map/navigation/kubus_walking_navigation_panel.dart';
import '../widgets/map/navigation/kubus_walking_navigation_binding.dart';
import '../widgets/map/map_desktop_chrome.dart' show MapDesktopCredit;
import '../widgets/map/discovery/kubus_discovery_path_card.dart';
import '../widgets/map/map_family_chrome.dart';
import '../widgets/map/map_world_chrome.dart';
import '../widgets/navigation/kubus_family_header.dart';
import '../widgets/navigation/kubus_island.dart';
import '../utils/media_url_resolver.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/search/kubus_search_config.dart';
import '../widgets/search/kubus_search_controller.dart';
import '../widgets/search/kubus_search_result.dart';
import '../widgets/map/nearby/kubus_nearby_art_panel.dart';
import '../widgets/tutorial/interactive_tutorial_overlay.dart';
import '../widgets/tutorial/tutorial_overlay_scope.dart';
import '../widgets/map/filters/kubus_map_constraint_strip.dart';
import '../widgets/map/filters/kubus_map_filter_content.dart';
import '../widgets/map/controls/kubus_map_primary_controls.dart';

import '../widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import '../widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import '../widgets/map/kubus_map_glass_surface.dart';
import '../widgets/common/kubus_offset_block.dart';
import '../widgets/map/navigation/map_route_sheet.dart';
import '../widgets/common/kubus_marker_overlay_card.dart';

import '../widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart'
    as overlay_wrapper;
import 'map/marker_info_detail_screen.dart';
import 'map_core/map_marker_interaction_controller.dart';
import 'map_core/map_camera_controller.dart';
import 'map_core/marker_visual_sync_coordinator.dart';
import 'map_core/map_data_coordinator.dart';
import 'map_core/map_ui_state_coordinator.dart';
import 'map_core/map_marker_render_coordinator.dart';
import '../widgets/map/kubus_activation_prompt_card.dart';
import '../utils/kubus_distance_format.dart';
import 'map_core/map_screen_base.dart';
import 'map_core/map_screen_reads.dart';
import 'map_core/map_screen_targets.dart';
import 'map_core/map_screen_tutorial.dart';

enum _MarkerSocketScope { inScope, outOfScope, unknown }

class MapScreen extends MapScreenWidget {
  const MapScreen({
    super.key,
    super.initialCenter,
    super.initialZoom,
    super.autoFollow,
    super.initialMarkerId,
    super.initialArtworkId,
    super.initialSubjectId,
    super.initialSubjectType,
    super.initialTargetLabel,
    super.walkingNavigationIntent,
    super.walkingLocationApi,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with
        WidgetsBindingObserver,
        TickerProviderStateMixin,
        RouteAware,
        MapShellReceiver<MapScreen>,
        MapScreenBase<MapScreen>,
        MapScreenReads<MapScreen>,
        MapScreenTargets<MapScreen>,
        MapScreenTutorial<MapScreen> {
  @override
  bool hasLiveLocationFix = false;
  late final Future<void> _legacyLocationPreferencesCleanup;
  @visibleForTesting
  LatLng? get debugCurrentPositionForTest => userLocation;
  @visibleForTesting
  double? get debugDirectionForTest => deviceHeading;
  @visibleForTesting
  void debugUpdateDirectionForTest(double? heading) =>
      _updateDirection(heading);
  @visibleForTesting
  Future<WalkingLocationAccessResult?> debugGetLocationForTest({
    bool promptForPermission = false,
  }) =>
      _getLocation(promptForPermission: promptForPermission);
  Timer? _timer;
  int _lastHeadingUpdateMs = 0;
  StreamSubscription<WalkingLocationFix>? _mobileLocationSubscription;
  StreamSubscription<WalkingLocationFix>? _webPositionSubscription;
  bool _cameraIsMoving = false;
  bool _walkingLocationPromptScheduled = false;
  double _lastWebAttributionBottomPx = -1;

  AppLifecycleState? _lastLifecycleState;
  AnimationController? _locationIndicatorController;

  // AR Integration
  final ARIntegrationService _arIntegrationService = ARIntegrationService();
  final PushNotificationService _pushNotificationService =
      PushNotificationService();
  final Set<String> _notifiedMarkers =
      {}; // Track which markers we've notified about
  MapDeepLinkProvider? _mapDeepLinkProvider;
  MapDeepLinkClaim? _mapDeepLinkClaim;
  MainTabProvider? _tabProvider;
  Timer? _proximityCheckTimer;
  bool _proximityChecksEnabled = false;
  StreamSubscription<ArtMarker>? _markerSocketSubscription;
  StreamSubscription<String>? _markerDeletedSubscription;
  bool _isMapTabVisible = true;
  final FocusNode _mapSearchFocusNode = FocusNode(
    debugLabel: 'mobile_map_search',
  );
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  /// Stable identity for the Nearby Art sheet inside the map [Stack].
  ///
  /// The map stack mounts and unmounts sibling chrome (primary controls, the
  /// activation prompt, the gesture blocker) as the context surface changes.
  /// Those siblings sit both *before* and *after* the sheet, so a surface
  /// transition stops Flutter's leading and trailing child scans on either
  /// side of it and the sheet lands in the unkeyed middle, where children are
  /// deactivated and re-inflated instead of updated.
  ///
  /// Re-inflating the sheet re-runs `initState`, which attaches
  /// [_sheetController] to a second scroll controller while the outgoing state
  /// is still attached. The outgoing state's `dispose` then runs at
  /// `BuildOwner.finalizeTree` and detaches the controller outright, leaving a
  /// mounted sheet holding a detached controller. The next rebuild that reaches
  /// the sheet calls `DraggableScrollableSheet._replaceExtent`, whose
  /// `widget.controller?._onExtentReplaced(...)` dereferences
  /// `_attachedController!` and throws "Null check operator used on a null
  /// value" (Flutter 3.44.2 draggable_scrollable_sheet.dart:220).
  ///
  /// Keying the sheet keeps its element across those transitions, so the
  /// controller stays attached to exactly one sheet for its whole lifetime.
  static const Key _nearbySheetKey = ValueKey<String>('map.nearbyArtSheet');
  final ValueNotifier<double> _nearbySheetExtentNotifier =
      ValueNotifier<double>(_nearbySheetDefaultMin);
  double _nearbySheetMinExtent = _nearbySheetDefaultMin;

  /// How tall the lowered sheet stands, once its bar has been measured.
  double? _nearbySheetMinHeight;
  List<double> _nearbySheetSnapSizes = const <double>[
    _nearbySheetDefaultMin,
    0.24,
    KubusNearbyArtSheetExtentBounds.maxExtent,
  ];
  bool _nearbyGeometryMeasurementScheduled = false;
  Size? _pendingNearbyViewportSize;
  double _pendingNearbyReservedBottom = 0;
  double? _nearbyExpandedHeaderHeight;
  double? _nearbyFirstRowHeight;
  String? _lastNearbyGeometrySignature;
  bool _isSheetInteracting = false;
  // Prevent intermediate extent notifications from reopening Nearby while a
  // dominant surface is deliberately collapsing the sheet.
  bool _suppressNearbySurfaceSync = false;
  // Extent the Nearby sheet had when a marker card forced it closed. The card
  // is bottom-anchored so the sheet genuinely has to yield, but dismissing the
  // card must return the user to the list where they left it instead of a
  // collapsed peek they have to re-expand and re-scroll.
  double? _nearbySheetExtentBeforeMarker;
  // Only block map gestures in the sheet area when the sheet is expanded.
  // The default collapsed extent should not disable map interactions.
  bool _isSheetBlocking = false;

  static const double _nearbySheetDefaultMin =
      KubusNearbyArtSheetExtentBounds.baselineMinExtent;
  static const double _nearbySheetMax =
      KubusNearbyArtSheetExtentBounds.maxExtent;
  double get _nearbySheetBlockingOnThreshold => _nearbySheetMinExtent + 0.02;
  double get _nearbySheetBlockingOffThreshold => _nearbySheetMinExtent + 0.008;
  double get _nearbySheetMiddleExtent => _nearbySheetSnapSizes.length > 1
      ? _nearbySheetSnapSizes[1]
      : _nearbySheetMinExtent;

  @override
  LatLng get nearbyBasePosition => userLocation ?? cameraCenter;

  @override
  List<Artwork> filteredNearbyArtworks(List<Artwork> artworks) =>
      _filterArtworks(artworks, basePosition: userLocation);
  final GlobalKey _tutorialFilterButtonKey = GlobalKey();
  final GlobalKey _tutorialNearbyTitleKey = GlobalKey();
  final GlobalKey _nearbySheetHeaderKey = GlobalKey();
  final GlobalKey _nearbyExpandedHeaderKey = GlobalKey();
  final GlobalKey _nearbyFirstRowKey = GlobalKey();
  final GlobalKey _tutorialCenterButtonKey = GlobalKey();
  final GlobalKey _tutorialAddMarkerButtonKey = GlobalKey();

  // Discovery and Progress
  final GlobalKey _searchSurfaceKey = GlobalKey();
  final GlobalKey _searchExtraContentKey = GlobalKey();
  final GlobalKey _discoveryCardKey = GlobalKey();
  final GlobalKey _primaryControlsKey = GlobalKey();
  Timer? _noticeTimer;
  (ArtMarker, int)? _notice;
  final GlobalKey _nearbyPeekKey = GlobalKey();
  final ValueNotifier<MapMarkerChromeOcclusionPlan>
      _markerChromeOcclusionNotifier =
      ValueNotifier<MapMarkerChromeOcclusionPlan>(
    MapMarkerChromeOcclusionPlan.visible(revision: 0),
  );
  int? _scheduledChromeMeasurementRevision;
  Rect? _latestMarkerCardRect;
  @override
  bool get sortClustersBySizeDesc => true;
  @override
  String get debugLabel => 'MapScreen';
  int _debugSheetExtentEventCount = 0;
  DateTime _debugSheetExtentWindowStart = DateTime.now();
  @override
  late double cameraZoom;

  final Distance _distanceCalculator = const Distance();

  @override
  void askForLocation() => unawaited(_getLocation(promptForPermission: true));

  /// NOTE: Do not cache a BuildContext-backed loader as a field/getter.
  /// Timer/async callbacks can outlive this State, and reading providers via a
  /// deactivated context triggers "Looking up a deactivated widget's ancestor".
  MarkerSubjectLoader _createSubjectLoader() => MarkerSubjectLoader(context);

  @override
  bool get countsSafeSetStates => true;

  Future<void> _handleMapStyleLoaded(ThemeProvider themeProvider) async {
    final scheme = Theme.of(context).colorScheme;
    final layersManager = this.layersManager;
    if (layersManager == null) {
      return;
    }

    await KubusMapStyleInitHelpers.handleStyleLoaded(
      controller: mapController,
      mounted: mounted,
      styleInitializationInProgress:
          kubusMapController.styleInitializationInProgress,
      setStyleInitializationInProgress: (value) =>
          styleInitializationInProgress = value,
      setStyleInitialized: (value) => styleInitialized = value,
      setStyleEpoch: (value) => styleEpoch = value,
      setLastAppliedMapThemeDark: (value) => lastAppliedMapThemeDark = value,
      kubusMapController: kubusMapController,
      scheme: scheme,
      isDarkMode: themeProvider.isDarkMode,
      themeSpec: MapLayersThemeSpec(
        locationFill: themeProvider.accentColor,
        locationStroke: Colors.white,
        isometricPedestalTop: scheme.surfaceContainerHighest,
        isometricPedestalLeft: scheme.surfaceContainerHigh,
        isometricPedestalRight: scheme.surfaceContainer,
        isometricPedestalStroke: scheme.outlineVariant,
      ),
      debugLabel: 'MapScreen',
      onStyleReady: () async {
        if (!mounted) return;
        await applyThemeToMapStyle(themeProvider: themeProvider);
        if (isometricViewEnabled != MapViewModePrefs.enabled) {
          await applyIsometricCamera(enabled: isometricViewEnabled);
        }
        await syncUserLocation();
        if (walkingIntent != null && mounted) {
          await walkingCoordinator.sync(
            context.read<WalkingNavigationProvider>(),
          );
        }
        await syncMapMarkers(themeProvider: themeProvider);
        await renderCoordinator.updateRenderMode();
        // Start the ambient dot-pulse / floating-badge bob ticker.
        renderCoordinator.updateAmbientTicker();
        await applyInitialLocaleViewportIfNeeded();
        await loadMarkersForCurrentView(force: true);
        unawaited(resumeOpenMapEntry());
      },
    );
    if (mounted) {
      mapTargetCoordinator.setStyleReady(styleInitialized);
    }
  }

  @override
  void receiveMapRequest(MapShellRequest request) {
    final walking = request.walking;
    if (walking != null &&
        !AppConfig.isFeatureEnabled('mapWalkingNavigation')) {
      return;
    }
    askedForPlace = askedForPlace ||
        walking != null ||
        request.target.hasIdentity ||
        request.target.preferredPosition != null;
    mapTargetCoordinator.cancel();
    yieldFollowToDeliberateCamera();
    initialLocaleViewportApplied = true;
    _mapSearchFocusNode.unfocus();
    _dismissMapContext();
    if (walkingIntent != null) _releaseWalking();
    final target = request.target;
    setState(() {
      walkingIntent = walking;
      autoFollow = request.autoFollow;
      if (walking != null) isometricViewEnabled = true;
    });
    kubusMapController.setAutoFollow(autoFollow);
    if (walking == null && target.hasIdentity) {
      unawaited(mapTargetCoordinator.submit(target));
      return;
    }
    final center = walking?.destination ?? target.preferredPosition;
    if (center != null) {
      cameraCenter = center;
      cameraZoom = target.minZoom;
      unawaited(_animateMapTo(center, zoom: target.minZoom));
    }
    if (walking != null) {
      _walkingLocationPromptScheduled = true;
      _beginWalking(walking);
    }
  }

  void _beginWalking(WalkingNavigationIntent intent) {
    final provider = context.read<WalkingNavigationProvider>();
    walkingNavigationProvider = provider;
    walkingNavigationLease ??= provider.start(intent);
    final lease = walkingNavigationLease;
    if (lease == null) {
      walkingNavigationProvider = null;
      setState(() => walkingIntent = null);
      return;
    }
    unawaited(() async {
      final status = await _promptForLocationThenCenter(
        reason: 'walking_navigation',
      );
      if (!mounted || !identical(lease, walkingNavigationLease)) return;
      _reportWalkingLocationStartupOutcome(status);
    }());
  }

  void _releaseWalking() {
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

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(handleMapIdentityChanged);
    mapViewMounted = !LargeCanvasHold.held;
    LargeCanvasHold.holders.addListener(_handleLargeCanvasHold);
    _legacyLocationPreferencesCleanup = _clearLegacyLocationPreferences();
    walkingIntent = widget.walkingNavigationIntent;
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
        if (mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          safeSetState(() {});
        }
      },
      onLoaded: (venues) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        setProgrammeVenues(venues);
        programmeFlagsTracker.update(venues);
        refreshNearbyCountSnapshotIfSettled();
        if (mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          safeSetState(() {});
        }
      },
      onFailure: (error) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        AppConfig.debugPrint(
          'MapScreen: nearby programme read failed: $error',
        );
        programmeFlagsTracker.recordFailure();
        // The works and places that were read are counted all the same.
        refreshNearbyCountSnapshotIfSettled();
        if (mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          safeSetState(() {});
        }
      },
    );
    final fallbackService = PublicFallbackService();
    lastObservedIpfsFallbackMode = fallbackService.isIpfsFallbackMode;
    fallbackService.addListener(handlePublicFallbackModeChanged);
    KeyboardActivationTracker.install();
    cameraCenter =
        widget.initialCenter ?? MapInitialViewport.europe.initialCenter;
    cameraZoom = widget.initialZoom ?? MapInitialViewport.europe.initialZoom;
    walkingLocationApi =
        widget.walkingLocationApi ?? GeolocatorWalkingLocationService.shared;
    StartupTrace.mark('map screen init');
    MapAttributionHelper.setMobileMapEnabled(true);
    autoFollow = widget.autoFollow;
    if (walkingIntent != null &&
        AppConfig.isFeatureEnabled('mapWalkingNavigation')) {
      isometricViewEnabled = true;
    }

    // Guest-first funnel: record that a guest reached the map (campaign
    // attribution is attached automatically by the telemetry layer).
    unawaited(trackGuestMapEntry());

    // Shared dominant-surface and selection state for the mobile composition.
    mapUiStateCoordinator = MapUiStateCoordinator();
    mapUiStateCoordinator.state.addListener(tellOpenPanel);
    mapViewPreferencesController = MapViewPreferencesController(
      ownerActive: () => mounted,
      walking: () => walkingIntent != null,
      repaint: (enabled) => safeSetState(() => isometricViewEnabled = enabled),
      applyCamera: (enabled) => applyIsometricCamera(enabled: enabled),
    );
    mapViewPreferencesController.addListener(_handleMapViewPreferencesChanged);
    mapTutorialCoordinator = MapTutorialCoordinator(
      seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
    );
    mapTutorialCoordinator.addListener(_handleMapTutorialStateChanged);

    mapSearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        limit: 8,
        showOverlayOnFocus: true,
      ),
    );
    mapSearchController.addListener(_handleMapSearchControllerChanged);

    markerVisualSyncCoordinator = MarkerVisualSyncCoordinator(
      throttleMs: MapScreenConstants.markerVisualSyncThrottleMs,
      isReady: () => mounted && styleInitialized && mapController != null,
      sync: () async {
        if (!mounted) return;
        final themeProvider = context.read<ThemeProvider>();
        await syncMapMarkersSafe(themeProvider: themeProvider);
      },
    );

    kubusMapController = KubusMapController(
      viewPixelRatio: () => View.of(context).devicePixelRatio,
      viewportHeight: () =>
          KubusMapLifecycleHelpers.viewportSize(mapViewKey)?.height,
      measureViewport: () => KubusMapLifecycleHelpers.viewportSize(mapViewKey),
      ids: const KubusMapControllerIds(
        layers: MapScreenConstants.mobileLayerIds,
      ),
      debugTracing: kDebugMode && MapPerformanceDebug.isEnabled,
      tapConfig: KubusMapTapConfig(
        clusterTapZoomDelta: 1.5,
        clusterGridLevelForZoom: MapScreenConstants.clusterGridLevelForZoom,
      ),
      distance: _distanceCalculator,
      dismissSelectionOnUserGesture: false,
      clusterTopologyZoomFor: regroupGate.topologyZoomFor,
      managedLayerIdsOut: managedLayerIds,
      managedSourceIdsOut: managedSourceIds,
      registeredMapImagesOut: registeredMapImages,
      onAutoFollowChanged: (value) {
        if (!mounted) return;
        // Follow-off is a manual pan or zoom, a selection or a deliberate
        // navigation. Each one outranks a pending center request.
        if (!value) recenter.supersede();
        safeSetState(() => autoFollow = value);
      },
      onSelectionChanged: (state) {
        if (!mounted) return;
        sessionMemory?.rememberSelection(state.selectedMarker);

        // Marker taps must not interrupt the isolated create-marker context.
        // Keep the MapLibre/controller selection in sync with the coordinator's
        // rejected selection instead of allowing a hidden marker selection to
        // surface after the dialog closes.
        if (mapUiStateCoordinator.value.contextSurface ==
                MapContextSurface.createMarker &&
            state.selectedMarker != null) {
          kubusMapController.dismissSelection();
          return;
        }

        final prevSelection = mapUiStateCoordinator.value.markerSelection;
        final prevToken = prevSelection.selectionToken;
        final prevId = prevSelection.selectedMarkerId;
        final tokenChanged = state.selectionToken != prevToken;
        final idChanged = state.selectedMarkerId != prevId;
        final prevStack = prevSelection.stackedMarkers;
        final nextStack = state.stackedMarkers;
        final stackChanged = prevStack.length != nextStack.length ||
            (() {
              final minLen = math.min(prevStack.length, nextStack.length);
              for (var i = 0; i < minLen; i++) {
                if (prevStack[i].id != nextStack[i].id) return true;
              }
              return false;
            })();
        final stackIndexChanged = state.stackIndex != prevSelection.stackIndex;

        final marker = state.selectedMarker;
        syncPublicMarkerUrlClaim(state.selectedMarkerId);
        if (tokenChanged || marker == null) {
          _resetMarkerOverlayComposition();
        }
        if (marker != null && (tokenChanged || idChanged)) {
          _reportNearness(marker);
          maybeRecordPresenceVisitForMarker(marker);
        }

        mapUiStateCoordinator.setMarkerSelection(
          selectionToken: state.selectionToken,
          selectedMarkerId: state.selectedMarkerId,
          selectedMarker: state.selectedMarker,
          stackedMarkers: state.stackedMarkers,
          stackIndex: state.stackIndex,
          selectedAt: state.selectedAt,
        );

        if (marker != null &&
            mapUiStateCoordinator.value.contextSurface ==
                MapContextSurface.markerPreview) {
          // Capture before collapsing; once collapsed the guard is false, so
          // repeat notifications for the same card cannot overwrite it.
          if (_nearbySheetExtentNotifier.value >
              _nearbySheetBlockingOnThreshold) {
            _nearbySheetExtentBeforeMarker = _nearbySheetExtentNotifier.value;
          }
          unawaited(_collapseNearbySheetForSurfaceTransition());
        }

        if (marker != null) {
          linkedSubjectCoordinator.selectionChanged(marker);
          if (tokenChanged) {
            renderCoordinator.requestStyleUpdate(force: true);
            unawaited(_playMarkerSelectionFeedback());
            _syncMarkerStackPager(state.selectionToken);
            if (!marker.isExhibitionMarker) {
              _ensureLinkedArtworkLoaded(marker);
            }
          } else if (idChanged) {
            // Paged within a stacked selection.
            renderCoordinator.requestStyleUpdate(force: true);
            if (!marker.isExhibitionMarker) {
              _ensureLinkedArtworkLoaded(marker);
            }
          } else if (stackChanged || stackIndexChanged) {
            // Marker payload refresh can update stack order/size without a new
            // selection token. Keep pager + UI in sync to avoid snap-back.
            renderCoordinator.requestStyleUpdate(force: true);
            _syncMarkerStackPager(state.selectionToken);
          } else {
            // Selection is unchanged; marker instances may have refreshed.
            renderCoordinator.requestStyleUpdate(force: true);
          }
        } else {
          // Selection dismissed.
          _syncMarkerStackPager(state.selectionToken);
          renderCoordinator.requestStyleUpdate(force: true);
          unawaited(_restoreNearbySheetAfterMarkerDismissal());
        }
        mapTargetCoordinator.selectionChanged(
          state.selectedMarkerId,
          selectionToken: state.selectionToken,
        );
      },
      onUserMarkerInteraction: mapEngagement.markerOpened,
      onBackgroundTap: () {
        _dismissMapContext();
      },
      onRequestMarkerLayerStyleUpdate: () {
        renderCoordinator.requestStyleUpdate(force: true);
      },
      onRequestMarkerDataSync: () {
        requestMarkerVisualSync();
      },
      onMarkerOverlayAcknowledged: (markerId, selectionToken) {
        mapTargetCoordinator.acknowledgeOverlay(
          markerId,
          selectionToken: selectionToken,
        );
      },
    );

    mapTargetCoordinator = MapTargetCoordinator(
      loadedMarkers: () => artMarkers,
      fetchMarkerById: MapDataController().getArtMarkerForDirectTarget,
      fetchMarkersByArtwork: MapDataController().getArtMarkersForDirectTarget,
      loadMarkersAround: loadMarkersAroundTarget,
      mergeMarkers: mergeDirectTargetMarkers,
      moveCamera: (position, zoom) {
        yieldFollowToDeliberateCamera();
        return _animateMapTo(position, zoom: zoom);
      },
      awaitCameraArrival: kubusMapController.awaitCameraArrival,
      selectMarker: _showArtMarkerDialog,
      setPinnedMarker: (markerId) {
        if (directTargetMarkerId == markerId) return;
        directTargetMarkerId = markerId;
        if (mounted) applyVisibleMarkers();
      },
      showFallback: showMapTargetFallback,
      onTerminal: _handleMapTargetTerminal,
      onTargetSubmitted: targetMarkerReadState.supersedeOutstandingTargetRead,
    );

    final initialTarget = MapTargetIntent(
      exactMarkerId: widget.initialMarkerId,
      artworkId: widget.initialArtworkId,
      subjectId: widget.initialSubjectId,
      subjectType: widget.initialSubjectType,
      preferredPosition: widget.initialCenter,
      preferredLabel: widget.initialTargetLabel,
      minZoom: widget.initialZoom ?? 16,
    );
    if (widget.walkingNavigationIntent == null && initialTarget.hasIdentity) {
      unawaited(mapTargetCoordinator.submit(initialTarget));
    }

    mapCameraController = MapCameraController(
      mapController: kubusMapController,
      isReady: () => mounted && mapController != null,
    );

    mapDataCoordinator = MapDataCoordinator(
      pollingEnabled: () => pollingEnabled,
      mapReady: () => mounted && mapController != null && styleInitialized,
      scope: () => filterState.scope,
      cameraCenter: () => cameraCenter,
      cameraZoom: () => cameraZoom,
      hasMarkers: () => artMarkers.isNotEmpty,
      lastFetchCenter: () => lastMarkerFetchCenter,
      lastFetchTime: () => lastMarkerFetchTime,
      loadedViewportBounds: () => loadedViewportBounds,
      loadedViewportZoomBucket: () => loadedViewportZoomBucket,
      distance: _distanceCalculator,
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
      refreshNearMe: ({required center}) async {
        await loadMarkers(center: center, force: false);
      },
      refreshViewport: (
          {required center, required bounds, required zoomBucket}) async {
        await loadMarkers(
          center: center,
          bounds: bounds,
          force: false,
          zoomBucket: zoomBucket,
        );
      },
      queuePendingRefresh: ({bool force = false}) {
        queuePendingMarkerRefresh(force: force);
      },
    );

    markerInteractionController = MapMarkerInteractionController(
      mapController: kubusMapController,
      isWeb: kIsWeb,
    );
    selectedMarkerAnchorNotifier = kubusMapController.selectedMarkerAnchor;
    kubusMapController.setMarkerTypeVisibility(markerLayerVisibility);
    kubusMapController.setMarkers(artMarkers);
    kubusMapController.setAutoFollow(autoFollow);

    nearbyArtController = NearbyArtController(
      map: KubusNearbyArtMapDelegate(kubusMapController),
      distance: _distanceCalculator,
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

    renderCoordinator = MapMarkerRenderCoordinator(
      screenName: 'MapScreen',
      markerLayerId: MapScreenConstants.markerLayerId,
      pulseLayerId: MapScreenConstants.markerPulseLayerId,
      cubeLayerId: MapScreenConstants.cubeLayerId,
      cubeIconLayerId: MapScreenConstants.cubeIconLayerId,
      isMounted: () => mounted,
      isStyleInitialized: () => styleInitialized,
      isStyleInitInProgress: () => styleInitializationInProgress,
      isCameraMoving: () => _cameraIsMoving,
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
      vsync: this,
    );
    animationController.addListener(renderCoordinator.handleAnimationTick);
    _locationIndicatorController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    ambientMarkerController = AnimationController(
      duration: MapMarkerStyleConfig.badgeBobPeriod,
      vsync: this,
    )..addListener(renderCoordinator.handleAnimationTick);
    perf.controllerCreated('selection_pop');
    perf.controllerCreated('location_indicator');
    perf.controllerCreated('marker_ambient');
    perf.logEvent('initState');

    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    final isWidgetTest = bindingName.contains('TestWidgetsFlutterBinding') ||
        bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    if (isWidgetTest) return;

    // Load persisted permission/service request flags, then initialize map
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Track this screen visit for quick actions
      if (mounted) {
        Provider.of<NavigationProvider>(
          context,
          listen: false,
        ).trackScreenVisit('map');
      }

      if (!mounted) return;

      await mapViewPreferencesController.restore();
      if (!mounted) return;

      _initializeMap();

      if (!mounted) return;
      if (widget.initialCenter != null && !initialLocaleViewportApplied) {
        autoFollow = widget.autoFollow;
        kubusMapController.setAutoFollow(autoFollow);
        cameraCenter = widget.initialCenter!;
        cameraZoom = widget.initialZoom ?? cameraZoom;
      }

      // Initialize providers and calculate progress after build completes
      if (!mounted) return;
      final artworkProvider = context.read<ArtworkProvider>();
      // One work opened by its address is not the list the count needs.
      if (!artworkProvider.hasLoadedArtworks) {
        perf.recordFetch('artworks:load');
        artworkProvider.loadArtworks();
      }
      // The account's own progress is loaded at start-up and at sign-in.
      final taskProvider = context.read<TaskProvider>();
      if (taskProvider.taskProgress.isEmpty) taskProvider.initializeProgress();

      scheduleMapTutorialStartIfEligible(reason: 'initial-layout');
    });
  }

  void _handleMapSearchControllerChanged() {
    if (!mounted) return;
    sessionMemory?.rememberQuery(mapSearchController.state.query);
    final searchState = mapSearchController.state;
    final trimmedQuery = searchState.query.trim();
    final searchVisible = searchState.isOverlayVisible &&
        (searchState.isFetching ||
            searchState.results.isNotEmpty ||
            trimmedQuery.length >= mapSearchController.config.minChars);
    final activeSurface = mapUiStateCoordinator.value.contextSurface;
    if (searchVisible) {
      if (activeSurface != MapContextSurface.searchResults &&
          activeSurface != MapContextSurface.createMarker) {
        if (activeSurface == MapContextSurface.nearby) {
          _closeTemporarySurface(MapContextSurface.nearby);
        }
        mapUiStateCoordinator.openSurface(
          MapContextSurface.searchResults,
          intent: MapSurfaceTransitionIntent.suspendCurrent,
        );
        unawaited(_collapseNearbySheetForSurfaceTransition());
      }
    } else if (activeSurface == MapContextSurface.searchResults) {
      if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
        mapUiStateCoordinator.closeSurface(MapContextSurface.searchResults);
      }
    }

    // Keep legacy behaviors that rely on widget rebuilds (e.g. filtering the
    // nearby panel list by query) without reintroducing screen-local search
    // state.
    safeSetState(() {});
    // Compose the search query with the active quick filter on the actual map
    // markers + clusters, not just the nearby list.
    applyVisibleMarkers();
    requestMarkerVisualSync(force: true);
    // The far-zoom overview cannot express a text query (see
    // _overviewAllowedByFilters). Crossing between an empty and a non-empty
    // query must reload so the overview is dropped, or restored, instead of
    // leaving every bubble on a map the search says it has restricted.
    final searchRestrictsMarkers =
        mapSearchController.state.query.trim().isNotEmpty;
    if (searchRestrictsMarkers != this.searchRestrictsMarkers) {
      this.searchRestrictsMarkers = searchRestrictsMarkers;
      unawaited(loadMarkersForCurrentView(force: true));
    }
    if (!somethingIsOpen) {
      resumeMapTutorialWhenFree(reason: 'search-closed');
    }
  }

  void _handleMapTutorialStateChanged() {
    final tutorial = mapTutorialCoordinator.state;
    mapUiStateCoordinator.setTutorial(
      show: tutorial.show,
      index: tutorial.index,
    );
  }

  void _dismissSearchResults() {
    mapSearchController.dismissOverlay();
  }

  void _openTemporarySurface(
    MapContextSurface surface, {
    bool collapseNearby = true,
  }) {
    if (surface != MapContextSurface.nearby &&
        mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
      _closeTemporarySurface(MapContextSurface.nearby);
    }
    if (surface != MapContextSurface.searchResults &&
        mapSearchController.state.isOverlayVisible) {
      mapSearchController.dismissOverlay();
    }
    mapUiStateCoordinator.openSurface(
      surface,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (collapseNearby && surface != MapContextSurface.nearby) {
      unawaited(_collapseNearbySheetForSurfaceTransition());
    }
  }

  void _closeTemporarySurface(MapContextSurface surface) {
    if (mapUiStateCoordinator.value.contextSurface != surface) return;
    if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
      mapUiStateCoordinator.closeSurface(surface);
    }
  }

  void _dismissMapContext() {
    if (mapSearchController.state.isOverlayVisible) {
      mapSearchController.dismissOverlay();
    }
    // Tapping the map background asks for a clean map, so forget the remembered
    // Nearby extent rather than springing the sheet back open.
    _nearbySheetExtentBeforeMarker = null;
    mapUiStateCoordinator.dismissToMap(
      nextSelectionToken: kubusMapController.selectionState.selectionToken,
    );
    kubusMapController.dismissSelection();
    unawaited(_collapseNearbySheetForSurfaceTransition());
  }

  /// Whether a panel without an address of its own stands open over the map.
  /// A selected marker has one, so it is not such a step.
  @override
  bool get panelIsOpen =>
      _isMapTabVisible &&
      switch (mapUiStateCoordinator.value.contextSurface) {
        MapContextSurface.searchResults ||
        MapContextSurface.filters ||
        MapContextSurface.nearby ||
        MapContextSurface.discovery =>
          true,
        _ => false,
      };

  void _claimPanelStep() {
    panelStep ??= PublicEntryNavigation.instance.claimBackStep(
      ModalRoute.of(context),
      () => mounted && panelIsOpen,
      takesBack: () =>
          mounted &&
          _isMapTabVisible &&
          mapUiStateCoordinator.value.contextSurface != MapContextSurface.none,
    );
  }

  bool _handleMapContextBack() {
    FocusManager.instance.primaryFocus?.unfocus();
    switch (mapUiStateCoordinator.value.contextSurface) {
      case MapContextSurface.none:
        return false;
      case MapContextSurface.searchResults:
        mapSearchController.dismissOverlay();
      case MapContextSurface.filters:
        _closeTemporarySurface(MapContextSurface.filters);
      case MapContextSurface.nearby:
        _closeTemporarySurface(MapContextSurface.nearby);
        unawaited(_collapseNearbySheetForSurfaceTransition());
      case MapContextSurface.markerPreview:
        // Back undoes the marker tap, which is exactly what dismissing the
        // card does — including handing control back to the suspended surface.
        _dismissSelectedMarker();
      case MapContextSurface.markerDetails:
        mapUiStateCoordinator.backFromMarkerDetails();
      case MapContextSurface.discovery:
        _closeTemporarySurface(MapContextSurface.discovery);
      case MapContextSurface.createMarker:
        // Mobile creation is hosted by a dialog route, which owns Back.
        return false;
    }
    return true;
  }

  /// Re-opens the Nearby sheet at the extent a marker card took it away from.
  ///
  /// No-op unless a marker card actually collapsed an expanded sheet. Extent
  /// notifications from the animation drive the usual sync, so the `nearby`
  /// surface re-opens through [_handleSheetExtentNotification] on the way up.
  Future<void> _restoreNearbySheetAfterMarkerDismissal() async {
    final target = _nearbySheetExtentBeforeMarker;
    _nearbySheetExtentBeforeMarker = null;
    if (target == null || !mounted || !_sheetController.isAttached) return;
    if (mapUiStateCoordinator.value.contextSurface != MapContextSurface.none) {
      return;
    }
    if (mapUiStateCoordinator.value.suspendedSurface ==
        MapContextSurface.nearby) {
      // The sheet animation re-opens `nearby` as the dominant surface via the
      // extent notification; leaving the stale restore point behind would make
      // collapsing the sheet again a no-op.
      mapUiStateCoordinator.clearSuspendedSurface();
    }
    try {
      await _moveNearbySheet(target);
    } catch (_) {
      // The sheet can detach during route changes; its next mount starts at the
      // compact extent, so no recovery mutation is needed.
    }
  }

  Future<void> _moveNearbySheet(double target) async {
    if (!mounted || !_sheetController.isAttached) return;
    final motion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).panelEnter;
    Future<void> move(double extent) async {
      if (motion.duration == Duration.zero) {
        _sheetController.jumpTo(extent);
      } else {
        await _sheetController.animateTo(extent,
            duration: motion.duration, curve: motion.curve);
      }
    }

    final toMiddle = target == _nearbySheetMiddleExtent;
    final extent =
        target.clamp(_nearbySheetMinExtent, _nearbySheetMax).toDouble();
    await move(extent);
    if (!toMiddle) return;
    // Its real height is known only once the sheet has risen: a taller title
    // would leave the first row cut.
    if (motion.duration == Duration.zero) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final middle = _nearbySheetMiddleExtent;
    if (mounted &&
        _sheetController.isAttached &&
        middle > extent + 0.0001 &&
        (_sheetController.size - extent).abs() <= 0.012) {
      await move(middle);
    }
  }

  Future<void> _collapseNearbySheetForSurfaceTransition() async {
    if (_suppressNearbySurfaceSync ||
        _nearbySheetExtentNotifier.value <= _nearbySheetBlockingOffThreshold) {
      return;
    }
    _suppressNearbySurfaceSync = true;
    try {
      await _moveNearbySheet(_nearbySheetMinExtent);
      _setSheetBlocking(false, _nearbySheetMinExtent);
    } catch (_) {
      // The sheet can detach during route changes; its next mount starts at
      // the compact extent, so no recovery mutation is needed.
    } finally {
      _suppressNearbySurfaceSync = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      final pendingActions = context.read<PendingActionProvider>();
      if (!identical(pendingActionProvider, pendingActions)) {
        pendingActionProvider = pendingActions;
        lastHandledPendingActionRevision = pendingActions.settledRevision;
      }
    } catch (_) {
      // Standalone map routes can be mounted without the pending-action owner.
    }
    resolveInitialLocaleViewport();
    _claimPanelStep();
    final initial = walkingIntent;
    if (initial != null && !_walkingLocationPromptScheduled) {
      _walkingLocationPromptScheduled = true;
      // Starting a lease notifies listeners. A shell request can replace this
      // initial destination before the first frame finishes.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !identical(initial, walkingIntent) ||
            walkingNavigationLease != null) {
          return;
        }
        _beginWalking(initial);
      });
    }
    final media = MediaQuery.of(context);
    kubusMapController.setReduceMotion(
      media.disableAnimations || media.accessibleNavigation,
    );
    renderCoordinator.updateAmbientTicker();

    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) {
      if (subscribedRoute != route) {
        if (subscribedRoute != null) {
          unsubscribeRouteObserver(source: 'didChangeDependencies');
        }
        subscribedRoute = route;
        appRouteObserver.subscribe(this, route);
      }
      setRouteVisible(route.isCurrent);
    }

    final tabProvider = Provider.of<MainTabProvider>(context);
    if (_tabProvider != tabProvider) {
      _tabProvider?.removeListener(_handleTabProviderChanged);
      _tabProvider = tabProvider;
      _tabProvider?.addListener(_handleTabProviderChanged);
      _handleTabProviderChanged();
    }

    final overlayController = TutorialOverlayScope.maybeOf(context);
    if (tutorialOverlayController != overlayController) {
      debugMapTutorialBindingLog('scope changed; unbinding previous driver');
      deactivateRootTutorialOwner(reason: 'mobile-map-scope-changed');
      tutorialOverlayController = overlayController;
    }
    syncRootTutorialBinding();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(resumeOpenMapEntry());
    });

    final provider = Provider.of<MapDeepLinkProvider>(context);
    if (_mapDeepLinkProvider != provider) {
      _mapDeepLinkProvider?.removeListener(_handleMapDeepLinkProviderChanged);
      _mapDeepLinkProvider = provider;
      _mapDeepLinkProvider?.addListener(_handleMapDeepLinkProviderChanged);

      // If an intent was queued before the map mounted, handle it now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _handleMapDeepLinkProviderChanged();
      });
    }
    syncPublicMarkerUrlClaim(kubusMapController.selectedMarkerId);
  }

  @override
  String get tutorialOwnerRoute => 'mobile-map';

  @override
  String get tutorialReasonPrefix => 'mobile-map';

  @override
  String get tutorialHiddenReason => 'mobile-map-inactive';

  /// Somebody who has already opened a panel, a card or a search is not
  /// interrupted: the first tour waits until the map is free.
  @override
  bool get somethingIsOpen =>
      mapUiStateCoordinator.value.contextSurface != MapContextSurface.none ||
      mapSearchController.state.isOverlayVisible ||
      (_isSheetBlocking &&
          _nearbySheetExtentNotifier.value > _nearbySheetBlockingOnThreshold);

  @override
  bool get mapTabShown => _isMapTabVisible;

  @override
  bool get shellShowsScreen => true;

  void _handleTabProviderChanged() {
    final isVisible = (_tabProvider?.currentIndex ?? 0) == 0;
    _setMapTabVisible(isVisible);
  }

  void _setMapTabVisible(bool isVisible) {
    if (_isMapTabVisible == isVisible) return;
    if (!isVisible) {
      deactivateRootTutorialOwner(reason: 'mobile-map-tab-hidden');
    }
    _isMapTabVisible = isVisible;
    PublicEntryNavigation.instance.visibilityChanged();
    _handleActiveStateChanged();
    syncRootTutorialBinding();
    if (isVisible) {
      scheduleWebMapResizeRecovery(reason: 'tabVisible');
    }
  }

  @override
  void setRouteVisible(bool isVisible) {
    if (isRouteVisible == isVisible) return;
    if (!isVisible) {
      forgetRefusedMapEntry();
      deactivateRootTutorialOwner(reason: 'mobile-map-route-hidden');
    }
    isRouteVisible = isVisible;
    PublicEntryNavigation.instance.visibilityChanged();
    _handleActiveStateChanged();
    syncRootTutorialBinding();
    if (isVisible) {
      scheduleWebMapResizeRecovery(reason: 'routeVisible');
    }
  }

  void _handleActiveStateChanged() {
    if (pollingEnabled) {
      _setMapViewMounted(!LargeCanvasHold.held);
      _resumePolling();
      resumeProgramme();
    } else {
      _pausePolling();
      suspendProgramme();
      // Web: avoid tearing down/recreating the platform view during brief
      // tab/route visibility transitions. Frequent remove/create cycles can
      // trigger avoidable WebGL context loss bursts in Firefox.
      if (!kIsWeb) {
        _setMapViewMounted(false);
      }
    }
  }

  /// A 3D stage on a phone's browser takes the large canvas, and gives it
  /// back. A holder may say so while a frame is building, so the answer waits.
  void _handleLargeCanvasHold() {
    scheduleMicrotask(() {
      if (mounted) _setMapViewMounted(!LargeCanvasHold.held);
    });
  }

  void _setMapViewMounted(bool mounted) {
    if (mapViewMounted == mounted) return;
    if (!mounted) {
      _detachMapControllerForInactivity();
    }
    MapAttributionHelper.setMobileMapEnabled(mounted);
    safeSetState(() => mapViewMounted = mounted);
  }

  void _detachMapControllerForInactivity() {
    final detachedController = KubusMapLifecycleHelpers.detachMapController(
      controller: mapController,
      kubusMapController: kubusMapController,
      setMapController: (controller) => mapController = controller,
      setLayersManager: (manager) => layersManager = manager,
    );
    if (detachedController == null) return;
    // A "show on map" asked while the view is away waits for the next one.
    mapTargetCoordinator.setMapControllerReady(false);
    styleInitialized = false;
    styleInitializationInProgress = false;
    styleEpoch = kubusMapController.styleEpoch;
    perf.logEvent('mapDetached');
  }

  void _pausePolling() {
    userLocationAnimator.pause();
    headingExpiryTimer?.cancel();
    deviceHeading = null;
    _timer?.cancel();
    perf.timerStopped('location_timer');
    _proximityCheckTimer?.cancel();
    perf.timerStopped('proximity_timer');
    // Search UI is local-only; no background polling required.
    mapDataCoordinator.cancelPending();
    radiusChangeDebouncer.cancel();

    renderCoordinator.updateAmbientTicker();
    final mobileSub = _mobileLocationSubscription;
    if (mobileSub != null) {
      try {
        mobileSub.pause();
      } catch (_) {
        // The location stream may already be cancelled while the route leaves.
      }
      perf.subscriptionStopped('mobile_location_stream');
    }
    final webSub = _webPositionSubscription;
    if (webSub != null) {
      try {
        webSub.pause();
      } catch (_) {
        // The location stream may already be cancelled while the route leaves.
      }
      perf.subscriptionStopped('web_location_stream');
    }
    final compassSub = compassSubscription;
    if (compassSub != null) {
      try {
        compassSub.pause();
      } catch (_) {
        // The compass stream may already be cancelled while the route leaves.
      }
      perf.subscriptionStopped('compass');
    }
    final markerCreatedSub = _markerSocketSubscription;
    if (markerCreatedSub != null) {
      try {
        markerCreatedSub.pause();
      } catch (_) {
        // The socket may already be cancelled while the route leaves.
      }
      perf.subscriptionStopped('marker_socket_created');
    }
    final markerDeletedSub = _markerDeletedSubscription;
    if (markerDeletedSub != null) {
      try {
        markerDeletedSub.pause();
      } catch (_) {
        // The socket may already be cancelled while the route leaves.
      }
      perf.subscriptionStopped('marker_socket_deleted');
    }
  }

  void _resumePolling() {
    if (styleInitialized) unawaited(syncUserLocation());
    final mobileSub = _mobileLocationSubscription;
    if (mobileSub != null) {
      try {
        mobileSub.resume();
      } catch (_) {
        // The location stream may already be cancelled while the route resumes.
      }
      perf.subscriptionStarted('mobile_location_stream');
    }
    final webSub = _webPositionSubscription;
    if (webSub != null) {
      try {
        webSub.resume();
      } catch (_) {
        // The location stream may already be cancelled while the route resumes.
      }
      perf.subscriptionStarted('web_location_stream');
    }
    final compassSub = compassSubscription;
    if (compassSub != null) {
      try {
        compassSub.resume();
      } catch (_) {
        // The compass stream may already be cancelled while the route resumes.
      }
      perf.subscriptionStarted('compass');
    }
    final markerCreatedSub = _markerSocketSubscription;
    if (markerCreatedSub != null) {
      try {
        markerCreatedSub.resume();
      } catch (_) {
        // The socket may already be cancelled while the route resumes.
      }
      perf.subscriptionStarted('marker_socket_created');
    }
    final markerDeletedSub = _markerDeletedSubscription;
    if (markerDeletedSub != null) {
      try {
        markerDeletedSub.resume();
      } catch (_) {
        // The socket may already be cancelled while the route resumes.
      }
      perf.subscriptionStarted('marker_socket_deleted');
    }

    _startLocationTimer();

    if (_proximityChecksEnabled &&
        (_proximityCheckTimer == null ||
            !(_proximityCheckTimer?.isActive ?? false))) {
      _proximityCheckTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _checkProximityNotifications(),
      );
      perf.timerStarted('proximity_timer');
    }

    renderCoordinator.updateAmbientTicker();
    flushPendingMarkerRefresh();
  }

  void _handleMapViewPreferencesChanged() {
    if (!mounted) return;
    final next = mapViewPreferencesController.value;
    if (isometricViewEnabled == next.isometricViewEnabled) {
      return;
    }
    safeSetState(() {
      isometricViewEnabled =
          walkingIntent != null ? true : next.isometricViewEnabled;
    });
  }

  @override
  Future<void> reloadAfterFilter() =>
      loadMarkersForCurrentView(force: true).then((_) {
        if (!mounted) return;
        applyVisibleMarkers();
        requestMarkerVisualSync(force: true);
      });

  @override
  List<MapTutorialStepBinding> buildMapTutorialStepBindings(
    AppLocalizations l10n,
  ) {
    final bindings = <MapTutorialStepBinding>[
      MapTutorialStepBinding(
        id: 'map',
        isAnchorAvailable: () => tutorialMapKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: tutorialMapKey,
          title: l10n.mapTutorialStepMapTitle,
          body: l10n.mapTutorialStepMapBody,
          advanceOnTargetTap: false,
        ),
      ),
      MapTutorialStepBinding(
        id: 'markers',
        isAnchorAvailable: () => tutorialMapKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: tutorialMapKey,
          title: l10n.mapTutorialStepMarkersTitle,
          body: l10n.mapTutorialStepMarkersBody,
          advanceOnTargetTap: false,
        ),
      ),
      MapTutorialStepBinding(
        id: 'create_marker',
        isAnchorAvailable: () =>
            _tutorialAddMarkerButtonKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialAddMarkerButtonKey,
          title: l10n.mapTutorialStepCreateMarkerTitle,
          body: l10n.mapTutorialStepCreateMarkerBody,
          advanceOnTargetTap: false,
          onTargetTap: () => unawaited(_handleCurrentLocationTap()),
        ),
      ),
      MapTutorialStepBinding(
        id: 'nearby',
        isAnchorAvailable: () => _tutorialNearbyTitleKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialNearbyTitleKey,
          title: l10n.mapTutorialStepNearbyTitle,
          body: l10n.mapTutorialStepNearbyBody,
          advanceOnTargetTap: false,
          onTargetTap: () {
            // Expand the sheet a bit so users see the list.
            _openTemporarySurface(
              MapContextSurface.nearby,
              collapseNearby: false,
            );
            unawaited(_moveNearbySheet(_nearbySheetMiddleExtent));
          },
        ),
      ),
      MapTutorialStepBinding(
        id: 'filters',
        isAnchorAvailable: () =>
            _tutorialFilterButtonKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialFilterButtonKey,
          title: l10n.mapTutorialStepFiltersTitle,
          body: l10n.mapTutorialStepFiltersBody,
          advanceOnTargetTap: false,
          onTargetTap: () {
            if (!mounted) return;
            _openTemporarySurface(MapContextSurface.filters);
          },
        ),
      ),
      MapTutorialStepBinding(
        id: 'recenter',
        isAnchorAvailable: () =>
            _tutorialCenterButtonKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialCenterButtonKey,
          title: l10n.mapTutorialStepRecenterTitle,
          body: l10n.mapTutorialStepRecenterBody,
          advanceOnTargetTap: false,
          onTargetTap: () => unawaited(_handleCenterOnMeTap()),
        ),
      ),
      if (KubusFamilyPull.handleKeyOf(context) case final handle?)
        MapTutorialStepBinding(
          id: 'family',
          isAnchorAvailable: () => handle.currentContext != null,
          step: TutorialStepDefinition(
            targetKey: handle,
            title: l10n.familyTitle,
            body: l10n.mapTutorialStepFamilyBody,
            advanceOnTargetTap: false,
          ),
        ),
    ];

    return bindings;
  }

  @override
  void deactivate() {
    deactivateRootTutorialOwner(reason: 'mobile-map-deactivate');
    // Detach the controller early (deactivate runs top-down, before children
    // dispose). This removes feature tap/hover listeners before the MapLibre
    // plugin disposes the controller, preventing "used after being disposed".
    deactivateDetachedMapController =
        KubusMapLifecycleHelpers.detachMapController(
      controller: mapController,
      kubusMapController: kubusMapController,
      setMapController: (controller) => mapController = controller,
      setLayersManager: (manager) => layersManager = manager,
    );
    super.deactivate();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(handleMapIdentityChanged);
    forgetRefusedMapEntry();
    markerRead.dispose();
    _noticeTimer?.cancel();
    programmeViewportLoader.dispose();
    programmeFlagsTracker.dispose();
    PublicFallbackService().removeListener(handlePublicFallbackModeChanged);
    PublicEntryNavigation.instance.release(publicMarkerUrlClaim);
    PublicEntryNavigation.instance.releaseBackStep(panelStep);
    publicMarkerUrlClaim = null;
    publicMarkerUrlClaimId = null;
    recenter.dispose();
    userLocationAnimator.dispose();
    headingExpiryTimer?.cancel();
    _mapSearchFocusNode.dispose();
    if (walkingIntent != null) {
      walkingNavigationProvider?.stopOwned(walkingNavigationLease);
    }
    markerSyncEngine.dispose();
    unsubscribeRouteObserver(source: 'dispose');
    MapAttributionHelper.setMobileMapEnabled(false);
    final mapDeepLinkProvider = _mapDeepLinkProvider;
    mapDeepLinkProvider?.removeListener(_handleMapDeepLinkProviderChanged);
    final mapDeepLinkClaim = _mapDeepLinkClaim;
    if (mapDeepLinkClaim != null) {
      mapDeepLinkProvider?.release(mapDeepLinkClaim.token);
    }
    _mapDeepLinkClaim = null;
    _mapDeepLinkProvider = null;
    _tabProvider?.removeListener(_handleTabProviderChanged);
    _tabProvider = null;
    mapViewPreferencesController.removeListener(
      _handleMapViewPreferencesChanged,
    );
    mapViewPreferencesController.dispose();
    deactivateRootTutorialOwner(reason: 'mobile-map-dispose');
    tutorialOverlayController = null;
    mapTutorialCoordinator.removeListener(_handleMapTutorialStateChanged);
    mapTutorialCoordinator.dispose();
    mapCameraController.dispose();
    markerVisualSyncCoordinator.dispose();
    mapDataCoordinator.dispose();
    mapUiStateCoordinator.state.removeListener(tellOpenPanel);
    mapUiStateCoordinator.dispose();
    mapTargetCoordinator.dispose();
    linkedSubjectCoordinator.dispose();
    kubusMapController.dispose();
    deactivateDetachedMapController = null;
    mapController = null;
    layersManager = null;
    styleInitialized = false;
    registeredMapImages.clear();
    managedLayerIds.clear();
    managedSourceIds.clear();
    _timer?.cancel();
    perf.timerStopped('location_timer');
    mapSearchController.dispose();
    final compassSubscription = this.compassSubscription;
    this.compassSubscription = null;
    if (compassSubscription != null) {
      perf.subscriptionStopped('compass');
      unawaited(
        compassSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final mobileLocationSubscription = _mobileLocationSubscription;
    _mobileLocationSubscription = null;
    if (mobileLocationSubscription != null) {
      perf.subscriptionStopped('mobile_location_stream');
      unawaited(
        mobileLocationSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final webPositionSubscription = _webPositionSubscription;
    _webPositionSubscription = null;
    if (webPositionSubscription != null) {
      perf.subscriptionStopped('web_location_stream');
      unawaited(
        webPositionSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    _proximityCheckTimer?.cancel();
    perf.timerStopped('proximity_timer');
    _arIntegrationService.dispose();
    final markerSocketSubscription = _markerSocketSubscription;
    _markerSocketSubscription = null;
    if (markerSocketSubscription != null) {
      perf.subscriptionStopped('marker_socket_created');
      unawaited(
        markerSocketSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final markerDeletedSubscription = _markerDeletedSubscription;
    _markerDeletedSubscription = null;
    if (markerDeletedSubscription != null) {
      perf.subscriptionStopped('marker_socket_deleted');
      unawaited(
        markerDeletedSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    radiusChangeDebouncer.dispose();
    animationController.dispose();
    perf.controllerDisposed('selection_pop');
    ambientMarkerController.dispose();
    perf.controllerDisposed('marker_ambient');
    _locationIndicatorController?.dispose();
    perf.controllerDisposed('location_indicator');
    markerStackPageController.dispose();
    _sheetController.dispose();
    walkingNavigationMapCoordinator?.dispose();
    _nearbySheetExtentNotifier.dispose();
    _markerChromeOcclusionNotifier.dispose();
    gangTipCardLayout.dispose();
    mapBackdropHostController.dispose();
    LargeCanvasHold.holders.removeListener(_handleLargeCanvasHold);
    WidgetsBinding.instance.removeObserver(this);
    perf.logSummary(
      'dispose',
      extra: <String, Object?>{
        'markerTaps': debugMarkerTapCount,
        'markerSourceWrites': debugMarkerSourceWriteCount,
        'styleEpoch': styleEpoch,
      },
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lastLifecycleState = state;
    // Only `resumed` is foreground: on the web a hidden browser tab reports
    // `hidden`, which must stop the polling as `paused` and `inactive` do.
    isAppForeground = state == AppLifecycleState.resumed;
    _handleActiveStateChanged();
    // Timers do not run while the app is suspended: what the clock did to the
    // programme flags in the meantime is applied now.
    if (state == AppLifecycleState.resumed) refreshProgrammeAfterResume();
    super.didChangeAppLifecycleState(state);
  }

  void _initializeMap() {
    // Do not block first entry with OS permission dialogs. We'll still resolve
    // location immediately when already granted, and only prompt on explicit
    // user action (e.g. tapping the location controls).
    unawaited(_getLocation(promptForPermission: false).whenComplete(() async {
      openingLocationPending = false;
      if (mounted && styleInitialized && autoFollow) {
        await applyInitialLocaleViewportIfNeeded();
      }
    }));
    _startLocationTimer();

    final supportsCompass = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (supportsCompass) {
      try {
        final compassStream = FlutterCompass.events;
        if (compassStream != null) {
          compassSubscription?.cancel();
          perf.subscriptionStopped('compass');
          compassSubscription = compassStream.listen((CompassEvent event) {
            if (mounted) {
              _updateDirection(
                KubusMapSourceSyncHelpers.reliableHeading(
                  event.heading,
                  event.accuracy,
                ),
              );
            }
          });
          perf.subscriptionStarted('compass');
        }
      } catch (e) {
        AppConfig.debugPrint('MapScreen: compass unavailable: $e');
      }
    }

    WidgetsBinding.instance.addObserver(this);

    // _getLocation starts the stream after a successful permission check.
    // Starting it here too can prompt and race the initial camera move.
    // Socket listeners for real-time marker sync (all platforms).
    _initializeMarkerSocketListeners();

    if (!kIsWeb && AppConfig.isFeatureEnabled('ar')) {
      // Initialize AR integration (mobile-only).
      _initializeARIntegration();
    }
  }

  /// Sets up socket listeners for real-time marker updates.
  /// Called unconditionally from _initializeMap() for all users.
  void _initializeMarkerSocketListeners() {
    // Avoid duplicate subscriptions if called multiple times.
    if (_markerSocketSubscription == null) {
      _markerSocketSubscription = mapMarkerService.onMarkerCreated.listen(
        _handleMarkerCreated,
      );
      perf.subscriptionStarted('marker_socket_created');
    }
    if (_markerDeletedSubscription == null) {
      _markerDeletedSubscription = mapMarkerService.onMarkerDeleted.listen(
        handleMarkerDeleted,
      );
      perf.subscriptionStarted('marker_socket_deleted');
    }
  }

  Future<void> _initializeARIntegration() async {
    try {
      await _arIntegrationService.initialize();
      await _pushNotificationService.initialize();

      // Start proximity checking timer (every 10 seconds)
      _proximityCheckTimer?.cancel();
      perf.timerStopped('proximity_timer');
      _proximityCheckTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _checkProximityNotifications(),
      );
      perf.timerStarted('proximity_timer');
      _proximityChecksEnabled = true;
    } catch (e) {
      _proximityChecksEnabled = false;
      AppConfig.debugPrint(
        'MapScreen: failed to initialize AR integration: $e',
      );
    }
  }

  @override
  bool get skipsViewReadOffline => false;

  void _handleMapDeepLinkProviderChanged() {
    final provider = _mapDeepLinkProvider;
    if (provider == null) return;
    final claim = provider.claimPending();
    if (claim == null || claim.token == _mapDeepLinkClaim?.token) return;
    askedForPlace = true;
    _mapDeepLinkClaim = claim;
    unawaited(mapTargetCoordinator.submit(claim.intent));
  }

  void _handleMapTargetTerminal(
    MapTargetIntent intent,
    MapTargetResult result,
  ) {
    _markCanonicalMarkerTakeoverReady(intent, result);
    final provider = _mapDeepLinkProvider;
    final claim = _mapDeepLinkClaim;
    if (provider == null || claim == null || !identical(claim.intent, intent)) {
      return;
    }
    _mapDeepLinkClaim = null;
    provider.removeListener(_handleMapDeepLinkProviderChanged);
    provider.acknowledge(claim.token);
    provider.addListener(_handleMapDeepLinkProviderChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _handleMapDeepLinkProviderChanged();
    });
  }

  void _markCanonicalMarkerTakeoverReady(
    MapTargetIntent intent,
    MapTargetResult result,
  ) {
    final markerId = intent.exactMarkerId?.trim() ?? '';
    if (markerId.isEmpty) return;
    switch (mapTargetEntryEffectFor(result)) {
      case MapTargetEntryEffect.unresolved:
        // The requested marker never resolved, so it can never claim the
        // address: stop it pinning a phantom marker URL over the plain map.
        PublicEntryNavigation.instance.entryUnresolved(
          ShareEntityType.marker,
          markerId,
        );
        // The unresolved marker has a definitive answer: the overlay gives way to the app's map (contract 7.5).
        signalMarkerTakeoverOutcome(markerId, PublicEntityOutcome.notFound);
      case MapTargetEntryEffect.markFailed:
        // The lookup failed without an answer: the marker may exist, so the
        // entity keeps its address (no entryUnresolved, no URL rewrite).
        signalMarkerTakeoverOutcome(markerId, PublicEntityOutcome.failed);
      case MapTargetEntryEffect.markReady:
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          try {
            unawaited(
              context.read<PublicEntityTakeoverProvider>().markEntityReady(
                    ShareEntityType.marker,
                    markerId,
                  ),
            );
          } catch (_) {
            // A missing takeover owner leaves the entity pending.
          }
        });
        // An idle app schedules no frame, and a post-frame callback does not ask
        // for one: without this the readiness (and with it the public takeover)
        // would wait for the next unrelated frame.
        WidgetsBinding.instance.ensureVisualUpdate();
      case MapTargetEntryEffect.none:
        break;
    }
  }

  @override
  bool get dropsMeasuredReadOffline => true;

  @override
  void commitLoadedMarkers(
    List<ArtMarker> merged, {
    required bool markersChanged,
    required bool viewChanged,
    required bool releasedHandoff,
    required ThemeProvider themeProvider,
  }) {
    final String? selectedIdBeforeSetState =
        kubusMapController.selectedMarkerId;
    final ArtMarker? selectedMarkerBeforeSetState =
        kubusMapController.selectedMarkerData;
    ArtMarker? resolvedSelected;
    if (selectedIdBeforeSetState != null &&
        selectedIdBeforeSetState.isNotEmpty) {
      for (final marker in merged) {
        if (marker.id == selectedIdBeforeSetState) {
          resolvedSelected = marker;
          break;
        }
      }
    }

    // Keep marker list + controller in sync. Selection/stack/anchor refresh is
    // owned by KubusMapController.
    final selectionNeedsRefresh = resolvedSelected != null &&
        selectedIdBeforeSetState == resolvedSelected.id &&
        !identical(selectedMarkerBeforeSetState, resolvedSelected);

    if (markersChanged || selectionNeedsRefresh || viewChanged) {
      setState(() {
        artMarkers = merged;
      });
      applyVisibleMarkers();
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    } else if (releasedHandoff) {
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    }
  }

  void _handleMarkerCreated(ArtMarker marker) {
    try {
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (!marker.hasValidPosition) return;
      final existingIndex = artMarkers.indexWhere((m) => m.id == marker.id);
      final scope = _resolveMarkerScope(marker);
      if (scope == _MarkerSocketScope.outOfScope && existingIndex < 0) {
        if (kubusMapController.hasPaintedMarker(marker.id)) syncPaintMargin();
        return;
      }
      if (existingIndex >= 0 &&
          scope != _MarkerSocketScope.outOfScope &&
          markersHaveEquivalentVisibleState(
            artMarkers[existingIndex],
            marker,
          )) {
        return;
      }

      var changed = false;
      setState(() {
        final working = List<ArtMarker>.from(artMarkers, growable: true);
        if (scope == _MarkerSocketScope.outOfScope) {
          if (existingIndex >= 0) {
            working.removeAt(existingIndex);
            changed = true;
          }
        } else if (existingIndex >= 0) {
          working[existingIndex] = marker;
          changed = true;
        } else if (scope == _MarkerSocketScope.inScope) {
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
      AppConfig.debugPrint('MapScreen: added marker from socket ${marker.id}');
    } catch (e) {
      AppConfig.debugPrint('MapScreen: failed to handle socket marker: $e');
    }
  }

  _MarkerSocketScope _resolveMarkerScope(ArtMarker marker) {
    if (filterState.scope == KubusMapScope.currentViewport) {
      final bounds = loadedViewportBounds;
      if (bounds == null) {
        return _MarkerSocketScope.unknown;
      }
      return MapViewportUtils.containsPoint(bounds, marker.position)
          ? _MarkerSocketScope.inScope
          : _MarkerSocketScope.outOfScope;
    }

    if (userLocation == null) return _MarkerSocketScope.unknown;

    final distanceKm = _distanceCalculator.as(
      LengthUnit.Kilometer,
      userLocation!,
      marker.position,
    );
    return distanceKm <= mapMarkerService.lastQueryRadiusKm + 1
        ? _MarkerSocketScope.inScope
        : _MarkerSocketScope.outOfScope;
  }

  @override
  void handleMarkerDeleted(String markerId) {
    try {
      if (artMarkers.indexWhere((m) => m.id == markerId) < 0) {
        applyVisibleMarkers(
          removedCrowdPagerMemberIds: <String>{markerId},
        );
        if (kubusMapController.hasPaintedMarker(markerId)) syncPaintMargin();
        return;
      }
      setState(() {
        artMarkers.removeWhere((m) => m.id == markerId);
      });
      applyVisibleMarkers(
        removedCrowdPagerMemberIds: <String>{markerId},
      );
      unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
    } catch (_) {
      // A deletion event can arrive after this State detaches.
    }
  }

  Future<void> _maybeRefreshMarkers(LatLng center, {bool force = false}) async {
    mapDataCoordinator.refreshNearMeForLocation(center, force: force);
  }

  /// Tells the visit how far the person stands from [marker]. The work's page
  /// offers "Confirm visit" only while this is recent.
  void _reportNearness(ArtMarker marker) {
    final position = userLocation;
    if (position == null) return;
    context.read<AttendanceProvider?>()?.updateProximity(
          markerId: marker.id,
          lat: position.latitude,
          lng: position.longitude,
          distanceMeters: _distanceCalculator.as(
            LengthUnit.Meter,
            position,
            marker.position,
          ),
          activationRadiusMeters: marker.activationRadius,
          requiresProximity: marker.requiresProximity,
          accuracyMeters: userLocationAccuracyMeters,
          timestampMs: userLocationTimestampMs,
          markerPosition: marker.position,
        );
  }

  @visibleForTesting
  void debugCheckProximityForTest() => _checkProximityNotifications();

  void _checkProximityNotifications() {
    if (userLocation == null) return;

    final currentLatLng = userLocation!;

    for (final marker in artMarkers) {
      // Before the notice check: a notice is shown once, nearness stays true.
      _reportNearness(marker);

      // Check if already notified
      if (_notifiedMarkers.contains(marker.id)) continue;

      // Calculate distance
      final distance = _distanceCalculator.as(
        LengthUnit.Meter,
        currentLatLng,
        marker.position,
      );

      // Notify if within activation radius (proximity-gated markers only).
      final radius =
          marker.activationRadius > 0 ? marker.activationRadius : 50.0;
      if (marker.requiresProximity && distance <= radius) {
        _showProximityNotification(marker, distance);
        _notifiedMarkers.add(marker.id);
      }
    }

    // Clean up notifications for markers we've moved away from (>2x radius).
    _notifiedMarkers.removeWhere((markerId) {
      final index = artMarkers.indexWhere((m) => m.id == markerId);
      if (index < 0) return true;
      final marker = artMarkers[index];

      final distance = _distanceCalculator.as(
        LengthUnit.Meter,
        currentLatLng,
        marker.position,
      );

      final radius =
          marker.activationRadius > 0 ? marker.activationRadius : 50.0;
      final resetDistance = math.max(100.0, radius * 2);
      return distance > resetDistance; // Reset notification if moved far away
    });
  }

  Future<void> _openMarkerRadiusDialog() async {
    double tempRadius = filterState.nearMeRadiusKm;
    final l10n = AppLocalizations.of(context)!;
    final result = await showKubusDialog<double>(
      context: context,
      builder: (context) {
        return KubusAlertDialog(
          title: Text(l10n.mapNearbyRadiusTitle),
          content: StatefulBuilder(
            builder: (context, setStateDialog) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n
                      .commonDistanceKm(formatRadiusNumber(l10n, tempRadius))),
                  Slider(
                    min: 1,
                    max: 200,
                    divisions: 199,
                    value: tempRadius,
                    onChanged: (v) => setStateDialog(() => tempRadius = v),
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(tempRadius),
              child: Text(l10n.commonApply),
            ),
          ],
        );
      },
    );

    if (result != null) {
      handleFilterStateChanged(
        filterState.withScope(KubusMapScope.nearMe).withNearMeRadiusKm(result),
      );
    }
  }

  void _showProximityNotification(ArtMarker marker, double distance) {
    if (!mounted) return;

    // On web the push channel requires a service worker; skip if unsupported to avoid console spam.
    if (!kIsWeb) {
      _pushNotificationService
          .showARProximityNotification(marker: marker, distance: distance)
          .catchError((e) {
        AppConfig.debugPrint(
          'MapScreen: showARProximityNotification failed: $e',
        );
      });
    }

    _noticeTimer?.cancel();
    setState(() => _notice = (marker, distance.round()));
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  @override
  void handleMarkerTap(
    ArtMarker marker, {
    List<ArtMarker> stackedMarkers = const [],
  }) {
    markerInteractionController.handleMarkerTap(
      marker,
      stackedMarkers: stackedMarkers,
      beforeSelect: () {
        // Keep debug instrumentation local to the screen.
        if (kDebugMode) {
          debugMarkerTapCount += 1;
          if (debugMarkerTapCount % 30 == 0) {
            AppConfig.debugPrint(
              'MapScreen: marker taps=$debugMarkerTapCount',
            );
          }
        }
      },
    );
  }

  void _setSheetInteracting(bool value) {
    if (_isSheetInteracting == value) return;
    safeSetState(() => _isSheetInteracting = value);
  }

  void _handleSheetExtentNotification(double extent) {
    if (kDebugMode && MapPerformanceDebug.isEnabled) {
      _debugSheetExtentEventCount += 1;
      final now = DateTime.now();
      final elapsedMs =
          now.difference(_debugSheetExtentWindowStart).inMilliseconds;
      if (elapsedMs >= 1000) {
        AppConfig.debugPrint(
          'MapScreen: nearby sheet extent events/s=$_debugSheetExtentEventCount',
        );
        _debugSheetExtentEventCount = 0;
        _debugSheetExtentWindowStart = now;
      }
    }

    final clampedExtent = extent.clamp(_nearbySheetMinExtent, _nearbySheetMax);
    final blocking = _isSheetBlocking
        ? clampedExtent > _nearbySheetBlockingOffThreshold
        : clampedExtent > _nearbySheetBlockingOnThreshold;
    _setSheetBlocking(blocking, clampedExtent);

    if (_suppressNearbySurfaceSync) return;
    final activeSurface = mapUiStateCoordinator.value.contextSurface;
    if (blocking &&
        activeSurface != MapContextSurface.nearby &&
        activeSurface != MapContextSurface.createMarker) {
      if (mapSearchController.state.isOverlayVisible) {
        mapSearchController.dismissOverlay();
      }
      mapUiStateCoordinator.openSurface(
        MapContextSurface.nearby,
        intent: MapSurfaceTransitionIntent.suspendCurrent,
      );
      unawaited(loadProgrammeVenuesForViewport());
    } else if (!blocking && activeSurface == MapContextSurface.nearby) {
      _closeTemporarySurface(MapContextSurface.nearby);
    }
    if (!blocking && !somethingIsOpen) {
      resumeMapTutorialWhenFree(reason: 'nearby-sheet-lowered');
    }
  }

  void _setSheetBlocking(bool value, double extent) {
    final normalizedExtent = extent.clamp(
      _nearbySheetMinExtent,
      _nearbySheetMax,
    );
    final previousExtent = _nearbySheetExtentNotifier.value;
    if ((previousExtent - normalizedExtent).abs() > 0.0001) {
      _nearbySheetExtentNotifier.value = normalizedExtent;
      _syncWebAttributionBottomForSheet(normalizedExtent);
    }

    if (_isSheetBlocking == value) return;
    safeSetState(() => _isSheetBlocking = value);
  }

  void _syncWebAttributionBottomForSheet(double sheetExtent) {
    if (!kIsWeb || !mapViewMounted || !mounted) return;
    final media = MediaQuery.maybeOf(context);
    if (media == null) return;
    final viewportHeight = media.size.height;
    if (!viewportHeight.isFinite || viewportHeight <= 1) return;

    final safeBottom = MapOverlaySizing.bottomSafeInset(media);
    final sheetHeight = viewportHeight * sheetExtent;
    final bottomMargin = math
        .max(sheetHeight + 12.0, safeBottom + 12.0)
        .clamp(12.0, math.max(12.0, viewportHeight - 12.0))
        .toDouble();
    if ((_lastWebAttributionBottomPx - bottomMargin).abs() <= 1.0) return;

    _lastWebAttributionBottomPx = bottomMargin;
    MapAttributionHelper.setMobileMapAttributionBottomPx(bottomMargin);
  }

  void _dismissSelectedMarker() {
    // Closing the marker card hands control back to whatever the marker tap
    // suspended (filters, discovery, search results), matching desktop —
    // otherwise that surface is stranded: it never reopens, and the stale
    // restore point later fires on an unrelated transition, popping the panel
    // open when the user collapses the Nearby sheet.
    //
    // Nearby itself is the exception: its surface follows the sheet extent, so
    // restoring it here while the sheet is still collapsed would be undone by
    // the next extent notification. The sheet animation re-opens it instead
    // (see [_restoreNearbySheetAfterMarkerDismissal]) — but only when an
    // extent was recorded, so without one we still restore it generically.
    final suspended = mapUiStateCoordinator.value.suspendedSurface;
    final nearbyReopensWithSheet = suspended == MapContextSurface.nearby &&
        _nearbySheetExtentBeforeMarker != null;
    kubusMapController.dismissSelection();
    if (suspended != null && !nearbyReopensWithSheet) {
      mapUiStateCoordinator.restoreSuspendedSurface();
    }
  }

  void _syncMarkerStackPager(int selectionToken) {
    // Ensure the PageView shows the first marker in the stack when a new marker
    // is selected (or when the overlay is dismissed).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (selectionToken != kubusMapController.selectionState.selectionToken) {
        return;
      }
      if (!markerStackPageController.hasClients) return;
      final targetPage = (kubusMapController.selectedMarkerData == null)
          ? 0
          : kubusMapController.selectedMarkerStackIndex;
      try {
        markerStackPageController.jumpToPage(targetPage);
      } catch (_) {
        // Best-effort; controller may not be attached during transitions.
      }
    });
  }

  void _handleMarkerStackPageChanged(int index) {
    if (!mounted) return;
    if (index == kubusMapController.selectedMarkerStackIndex) return;
    if (index < 0 || index >= kubusMapController.selectedMarkerStack.length) {
      return;
    }

    // Keep shared controller selection state in sync without bumping the
    // selection token.
    kubusMapController.setSelectedStackIndex(index);
  }

  void _nextStackedMarker() {
    final stack = kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final next =
        (kubusMapController.selectedMarkerStackIndex + 1) % stack.length;
    if (markerStackPageController.hasClients) {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      unawaited(
        markerStackPageController.animateToPage(
          next,
          duration: motion.duration,
          curve: motion.curve,
        ),
      );
      return;
    }
    _handleMarkerStackPageChanged(next);
  }

  void _previousStackedMarker() {
    final stack = kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final prev =
        (kubusMapController.selectedMarkerStackIndex - 1 + stack.length) %
            stack.length;
    if (markerStackPageController.hasClients) {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      unawaited(
        markerStackPageController.animateToPage(
          prev,
          duration: motion.duration,
          curve: motion.curve,
        ),
      );
      return;
    }
    _handleMarkerStackPageChanged(prev);
  }

  Future<void> _playMarkerSelectionFeedback() async {
    if (AppConfig.enableHapticFeedback && !kIsWeb) {
      try {
        await HapticFeedback.selectionClick();
      } catch (_) {
        // Native haptics can fail without changing marker selection.
      }
    }
  }

  Future<void> _ensureLinkedArtworkLoaded(ArtMarker marker) async {
    if (marker.isExhibitionMarker) return;
    final artworkId = marker.artworkId;
    if (artworkId == null || artworkId.isEmpty) return;

    final artworkProvider = context.read<ArtworkProvider>();
    if (artworkProvider.getArtworkById(artworkId) != null) return;

    try {
      await artworkProvider.fetchArtworkIfNeeded(artworkId);
      if (!mounted) return;
      // Trigger overlay rebuild if the same marker is still active.
      if (kubusMapController.selectedMarkerId == marker.id) {
        setState(() {});
      }
    } catch (e) {
      AppConfig.debugPrint(
        'MapScreen: failed to load linked artwork $artworkId for marker ${marker.id}: $e',
      );
    }
  }

  void _showArtMarkerDialog(ArtMarker marker) {
    // For compatibility with legacy calls: center and show inline overlay
    handleMarkerTap(marker);
  }

  // Isometric overlay removed - grid is now integrated in tile provider

  Future<void> _handleCurrentLocationTap() async {
    await startMarkerCreationFlow(
      position: userLocation ?? cameraCenter,
    );
  }

  MarkerSubjectData _snapshotMarkerSubjectData() {
    if (!mounted) {
      return const MarkerSubjectData(
        artworks: [],
        exhibitions: [],
        institutions: [],
        events: [],
        delegates: [],
      );
    }
    return _createSubjectLoader().snapshot();
  }

  Future<MarkerSubjectData?> _refreshMarkerSubjectData({bool force = false}) {
    if (!mounted) return Future<MarkerSubjectData?>.value(null);
    return _createSubjectLoader().refresh(force: force);
  }

  @override
  Future<void> startMarkerCreationFlow({
    LatLng? position,
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  }) async {
    if (!AppConfig.markerWritesEnabled) return;
    final accountStillCurrent = kubusAccountHeld(context);
    final l10n = AppLocalizations.of(context)!;
    final pendingPosition = position ?? userLocation;
    final validPendingPosition =
        pendingPosition != null && isValidMapCoordinate(pendingPosition)
            ? pendingPosition
            : null;
    final returnArguments = validPendingPosition == null
        ? const <String, String>{}
        : <String, String>{
            'lat': formatMapCoordinate(validPendingPosition.latitude),
            'lng': formatMapCoordinate(validPendingPosition.longitude),
          };
    final pendingTargetId = validPendingPosition == null
        ? 'new-marker'
        : 'new-marker-${returnArguments['lat']}-${returnArguments['lng']}';
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.markerWriter,
      context,
      actionLabel: l10n.mapAddMapMarkerTooltip.toLowerCase(),
      returnRoute: '/map',
      actionType: PendingActionType.addMarker,
      targetType: PendingActionTargetType.marker,
      targetId: pendingTargetId,
      targetLabel: l10n.mapAddMapMarkerTooltip,
      sourceScreen: 'map_add_marker',
      returnArguments: returnArguments,
    );
    if (!authenticated || !mounted || !accountStillCurrent()) return;

    LatLng? targetPosition = position;
    if (targetPosition == null && userLocation == null) {
      await _promptForLocationThenCenter(reason: 'marker_creation');
      if (!mounted || !accountStillCurrent()) return;
      if (userLocation == null) return;
    }
    targetPosition ??= userLocation;
    if (targetPosition == null) return;
    final place = targetPosition;

    final refreshed = await _refreshMarkerSubjectData(force: true);
    if (!mounted || !accountStillCurrent()) return;
    final subjectData = refreshed ?? _snapshotMarkerSubjectData();
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && !isRouteVisible) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted || !accountStillCurrent() || !isRouteVisible) {
          unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
              Future<void>.value());
        } else {
          rememberRefusedMapEntry(resumedIntent);
        }
      }
      return;
    }
    if (!mounted || !accountStillCurrent()) {
      if (resumedIntent != null) {
        unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    if (resumedIntent != null &&
        (takeResumedIntent == null || !await takeResumedIntent())) {
      return;
    }
    if (!mounted) return;

    final allowedSubjectTypes = <MarkerSubjectType>{
      MarkerSubjectType.misc,
      if (AppConfig.isFeatureEnabled('streetArtMarkers'))
        MarkerSubjectType.streetArt,
      if (subjectData.artworks.isNotEmpty) MarkerSubjectType.artwork,
      if (subjectData.exhibitions.isNotEmpty) MarkerSubjectType.exhibition,
      if (subjectData.institutions.isNotEmpty) MarkerSubjectType.institution,
      if (subjectData.events.isNotEmpty) MarkerSubjectType.event,
      if (subjectData.delegates.isNotEmpty) MarkerSubjectType.group,
    };

    final initialSubjectType =
        allowedSubjectTypes.contains(MarkerSubjectType.artwork)
            ? MarkerSubjectType.artwork
            : allowedSubjectTypes.contains(MarkerSubjectType.streetArt)
                ? MarkerSubjectType.streetArt
                : allowedSubjectTypes.contains(MarkerSubjectType.exhibition)
                    ? MarkerSubjectType.exhibition
                    : allowedSubjectTypes.contains(MarkerSubjectType.event)
                        ? MarkerSubjectType.event
                        : allowedSubjectTypes
                                .contains(MarkerSubjectType.institution)
                            ? MarkerSubjectType.institution
                            : MarkerSubjectType.misc;

    ArtMarker? nearbyRecord;
    var nearestDistance = double.infinity;
    for (final marker in artMarkers) {
      final title = marker.name.trim();
      if (title.isEmpty) continue;
      final distance = _distanceCalculator.as(
        LengthUnit.Meter,
        targetPosition,
        marker.position,
      );
      if (distance <= 30 && distance < nearestDistance) {
        nearbyRecord = marker;
        nearestDistance = distance;
      }
    }

    if (!mapUiStateCoordinator.beginCreateMarker()) return;
    kubusMapController.dismissSelection();
    unawaited(_collapseNearbySheetForSurfaceTransition());
    try {
      var openNearbyRecord = false, linkFailed = false;
      final result = await MapMarkerDialog.show(
        context: context,
        subjectData: subjectData,
        onRefreshSubjects: ({bool force = false}) =>
            _refreshMarkerSubjectData(force: force),
        initialPosition: targetPosition,
        allowManualPosition: true,
        mapCenter: cameraCenter,
        initialSubjectType: initialSubjectType,
        allowedSubjectTypes: allowedSubjectTypes,
        blockedArtworkIds: artMarkers
            .where((marker) => (marker.artworkId ?? '').trim().isNotEmpty)
            .map((marker) => marker.artworkId!.trim())
            .toSet(),
        nearbyRecordTitle: nearbyRecord?.name.trim(),
        onOpenNearbyRecord:
            nearbyRecord == null ? null : () => openNearbyRecord = true,
        beforeSubmit: (notices) => ensureMarkerSignerReady(
          context,
          isAccountCurrent: accountStillCurrent,
          messenger: notices,
        ),
        persist: (form, notices) => _createMarkerAtPosition(
          place,
          form,
          isAccountCurrent: accountStillCurrent,
          notices: notices,
          onExhibitionLinkFailed: () => linkFailed = true,
        ),
      );
      if (!mounted || !accountStillCurrent()) return;
      if (openNearbyRecord && nearbyRecord != null) {
        mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
        _showArtMarkerDialog(nearbyRecord);
        return;
      }
      if (result == null) return;

      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(linkFailed
              ? l10n.markerEditorLinkSyncFailedWarning
              : l10n.mapMarkerCreatedToast),
        ),
        tone:
            linkFailed ? KubusSnackBarTone.warning : KubusSnackBarTone.success,
        overMap: true,
      );
      await loadMarkers(force: true);
    } finally {
      // MapMarkerDialog.show is account-bound and completes only after its
      // route has closed. Keep creation dominant through the write result.
      if (mounted) {
        mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
      }
    }
  }

  Future<bool?> _createMarkerAtPosition(
    LatLng position,
    MapMarkerFormResult form, {
    required bool Function() isAccountCurrent,
    required ScaffoldMessengerState notices,
    required VoidCallback onExhibitionLinkFailed,
  }) async {
    if (!mounted || !isAccountCurrent()) return null;

    final l10n = AppLocalizations.of(context)!;
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final artworkProvider = context.read<ArtworkProvider>();
    final markerManagementProvider = context.read<MarkerManagementProvider>();
    final walletAddress = context.read<WalletProvider>().currentWalletAddress;
    final tileProviders = Provider.of<TileProviders?>(context, listen: false);
    final outcome = await markerCreationCoordinator.createMarker(
      position: position,
      currentZoom: cameraZoom,
      form: form,
      walletAddress: walletAddress,
      messages: KubusMapMarkerCreationMessages.fromLocalizations(l10n),
      ingestMarker: markerManagementProvider.ingestMarker,
      upsertArtwork: artworkProvider.addOrUpdateArtwork,
      linkExhibitionMarkers: exhibitionsProvider.linkExhibitionMarkers,
      linkExhibitionArtworks: exhibitionsProvider.linkExhibitionArtworks,
      snapToVisibleGrid: tileProviders?.snapToVisibleGrid,
      isAccountCurrent: isAccountCurrent,
    );
    if (!isAccountCurrent()) return null;
    final marker = outcome.marker;
    if (marker == null) {
      final error = outcome.error;
      if (notices.mounted) {
        notices.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapMarkerCreateFailedToast)),
          tone: KubusSnackBarTone.error,
          overMap: true,
        );
      }
      AppConfig.debugPrint(
        'MapScreen: marker creation failed${error == null ? '' : ': $error'}',
      );
      return false;
    }

    if (!mounted || !isAccountCurrent()) return null;
    if (outcome.exhibitionLinkFailed) onExhibitionLinkFailed();
    setState(() {
      artMarkers.add(marker);
    });
    applyVisibleMarkers();
    return true;
  }

  /// Returns the bounded outcome of the location request.
  ///
  /// Navigation startup must react to the awaited result rather than to a
  /// shared boolean, so a still-starting stream is never raced against an
  /// immediate `locationUnavailable` transition, and a precise permission or
  /// service failure is never downgraded to a generic one.
  // The main map survives End and destination changes. A delayed permission
  // or GPS response belongs to the lease that requested it, even if the
  // provider instance is reused for the next destination.
  bool _ownsLocationRequest(WalkingNavigationSessionLease? lease) =>
      mounted && identical(lease, walkingNavigationLease);

  Future<void> _clearLegacyLocationPreferences() async {
    // This runs on every phone-map start. If storage or either removal fails,
    // the map continues and the next start retries both legacy keys.
    late final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      AppConfig.debugPrint(
        'MapScreen: failed to load preferences for legacy location cleanup',
      );
      return;
    }

    void logRemovalFailure() => AppConfig.debugPrint(
          'MapScreen: failed to remove a legacy location preference',
        );

    for (final key in const <String>['last_known_lat', 'last_known_lng']) {
      try {
        final removed = await prefs.remove(key);
        if (!removed) logRemovalFailure();
      } catch (_) {
        logRemovalFailure();
      }
    }
  }

  Future<WalkingLocationAccessResult?> _getLocation({
    bool fromTimer = false,
    bool promptForPermission = true,
    bool moveCamera = true,
  }) async {
    // Only an explicit request may move the camera while a deliberate move
    // owns it; passive refreshes yield to it. Ownership is read when the
    // result is applied, after the awaits below: a passive acquisition that
    // began before a "center on me" tap must not carry a stale grant into the
    // recenter's ownership window.
    bool cameraAllowed() =>
        moveCamera && (promptForPermission || recenter.allowsPassiveCamera);
    final navigation = walkingNavigationProvider;
    final lease = walkingNavigationLease;
    await _legacyLocationPreferencesCleanup;
    if (!_ownsLocationRequest(lease)) return null;
    if (promptForPermission && navigation?.isVisible == true) {
      hasLiveLocationFix = false;
      navigation!.beginLocationRequest(lease: lease);
    }
    if (promptForPermission && mounted) {
      locationFailure = null;
      publishMarkerRead();
    }
    final result = await walkingLocationApi.acquireLiveFix(
      requestPermission: promptForPermission,
    );
    if (!_ownsLocationRequest(lease)) return null;

    final fix = result.fix;
    if (!result.isAvailable || fix == null) {
      if (promptForPermission && navigation?.isVisible == true) {
        navigation!.reportLocationAccess(
          result.status,
          lease: lease,
        );
      }
      if (mounted) {
        locationFailure = result.status;
        publishMarkerRead();
      }
      return result;
    }

    if (!_ownsLocationRequest(lease)) return null;
    _updateCurrentPosition(
      fix.position,
      shouldCenter: promptForPermission && !fromTimer,
      accuracyMeters: fix.accuracyMeters,
      timestampMs: fix.timestamp.millisecondsSinceEpoch,
      isLiveFix: true,
      allowCamera: cameraAllowed(),
    );
    WalkingNavigationDiagnostics.record('live_fix_acquired');
    if (kIsWeb) {
      if (_webPositionSubscription == null) _startWebLocationStream();
    } else if (_mobileLocationSubscription == null) {
      _subscribeToMobileLocationStream();
    }
    if (!fromTimer || artMarkers.isEmpty) {
      await _maybeRefreshMarkers(fix.position, force: false);
    }
    return result;
  }

  void _startLocationTimer() {
    _timer?.cancel();
    perf.timerStopped('location_timer');
    // Only start when app is in foreground
    if (_lastLifecycleState != null &&
        _lastLifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!pollingEnabled) return;
    if (_isLocationStreamActive) return;
    _timer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _getLocation(fromTimer: true, promptForPermission: false);
    });
    perf.timerStarted('location_timer');
  }

  bool get _isLocationStreamActive {
    if (kIsWeb) {
      return _webPositionSubscription != null &&
          !(_webPositionSubscription?.isPaused ?? false);
    }
    return _mobileLocationSubscription != null &&
        !(_mobileLocationSubscription?.isPaused ?? false);
  }

  void _subscribeToMobileLocationStream() {
    if (kIsWeb || _mobileLocationSubscription != null) return;
    try {
      _mobileLocationSubscription = walkingLocationApi.liveFixes().listen(
        (fix) {
          _updateCurrentPosition(
            fix.position,
            accuracyMeters: fix.accuracyMeters,
            timestampMs: fix.timestamp.millisecondsSinceEpoch,
            isLiveFix: true,
            allowCamera: recenter.allowsPassiveCamera,
          );
        },
        onError: (Object error, StackTrace st) {
          AppConfig.debugPrint(
            'MapScreen: mobile location stream error: $error',
          );
          hasLiveLocationFix = false;
          walkingNavigationProvider?.reportLocationUnavailable(
            lease: walkingNavigationLease,
          );
          final failedSubscription = _mobileLocationSubscription;
          _mobileLocationSubscription = null;
          try {
            if (failedSubscription != null) {
              perf.subscriptionStopped('mobile_location_stream');
              unawaited(
                failedSubscription.cancel().catchError((_) {
                  /* ignore */
                }),
              );
            }
          } catch (_) {
            // The failed location subscription may already be cancelled.
          }
          _startLocationTimer();
        },
      );
      perf.subscriptionStarted('mobile_location_stream');
      _timer?.cancel();
      _timer = null;
      perf.timerStopped('location_timer');
    } catch (e) {
      AppConfig.debugPrint(
        'MapScreen: failed to subscribe to mobile location stream: $e',
      );
    }
  }

  void _startWebLocationStream() {
    if (!kIsWeb) {
      return;
    }
    _webPositionSubscription?.cancel();
    perf.subscriptionStopped('web_location_stream');
    try {
      final stream = walkingLocationApi.liveFixes();
      _webPositionSubscription = stream.listen(
        (fix) {
          _updateCurrentPosition(
            fix.position,
            accuracyMeters: fix.accuracyMeters,
            timestampMs: fix.timestamp.millisecondsSinceEpoch,
            isLiveFix: true,
            allowCamera: recenter.allowsPassiveCamera,
          );
        },
        onError: (Object error, StackTrace stack) {
          AppConfig.debugPrint('MapScreen: web location stream error: $error');
          hasLiveLocationFix = false;
          walkingNavigationProvider?.reportLocationUnavailable(
            lease: walkingNavigationLease,
          );
          final failedSubscription = _webPositionSubscription;
          _webPositionSubscription = null;
          if (failedSubscription != null) {
            perf.subscriptionStopped('web_location_stream');
            unawaited(
              failedSubscription.cancel().catchError((_) {
                /* ignore */
              }),
            );
          }
          _startLocationTimer();
        },
      );
      perf.subscriptionStarted('web_location_stream');
      _timer?.cancel();
      _timer = null;
      perf.timerStopped('location_timer');
    } catch (e) {
      AppConfig.debugPrint(
        'MapScreen: unable to start web location stream: $e',
      );
      _webPositionSubscription = null;
      _startLocationTimer();
    }
  }

  Future<void> _animateMapTo(
    LatLng center, {
    double? zoom,
    double? rotation,
    Offset offset = Offset.zero,
    Duration? duration,
  }) async {
    final double targetZoom = zoom ?? cameraZoom;
    final double targetRotation = rotation ?? lastBearing;
    final double targetPitch = desiredPitch();

    // MapScreen currently uses vertical-only composition offsets.
    assert(
      offset.dx.abs() < 0.5,
      'MapScreen: horizontal camera composition is not supported',
    );
    final compositionYOffsetPx = -offset.dy;

    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    await mapCameraController.animateTo(
      center,
      zoom: targetZoom,
      rotation: targetRotation,
      tilt: targetPitch,
      duration: duration ?? cameraMotion.duration,
      compositionYOffsetPx: compositionYOffsetPx,
      queueIfNotReady: true,
    );
  }

  void _resetMarkerOverlayComposition() {
    kubusMapController.resetMarkerOverlayComposition();
    _scheduledChromeMeasurementRevision = null;
    _latestMarkerCardRect = null;
    gangTipCardLayout.value = null;
    final visible = MapMarkerChromeOcclusionPlan.visible(revision: 0);
    if (_markerChromeOcclusionNotifier.value != visible) {
      _markerChromeOcclusionNotifier.value = visible;
    }
  }

  void _handleMarkerOverlayLayoutResolved(
    MapMarkerSelectionState selection,
    overlay_wrapper.KubusMarkerOverlayResolvedLayout resolvedLayout,
  ) {
    if (!mounted) return;
    final marker = selection.selectedMarker;
    final currentSelection = kubusMapController.selectionState;
    if (marker == null ||
        selection.selectionToken != currentSelection.selectionToken ||
        marker.id != currentSelection.selectedMarkerId) {
      return;
    }

    final anchor = resolvedLayout.layout.anchor;
    final viewportSize =
        kubusMapController.viewportSize() ?? resolvedLayout.viewportSize;
    final cardSize = Size(
      resolvedLayout.layout.cardWidth,
      resolvedLayout.layout.cardHeight,
    );
    if (anchor == null ||
        !anchor.dx.isFinite ||
        !anchor.dy.isFinite ||
        !viewportSize.width.isFinite ||
        !viewportSize.height.isFinite ||
        viewportSize.isEmpty ||
        !cardSize.width.isFinite ||
        !cardSize.height.isFinite ||
        cardSize.isEmpty) {
      return;
    }

    final cardRect = Rect.fromLTWH(
      resolvedLayout.cardLeft,
      resolvedLayout.cardTop,
      cardSize.width,
      cardSize.height,
    );
    final viewportRect = Offset.zero & viewportSize;
    final anchorLayout = resolvedLayout.anchorLayout;
    if (!cardRect.left.isFinite ||
        !cardRect.top.isFinite ||
        !cardRect.right.isFinite ||
        !cardRect.bottom.isFinite ||
        !viewportRect.overlaps(cardRect)) {
      return;
    }
    final usesFamilyGeometry = resolvedLayout.anchorPreference !=
        MapMarkerOverlayAnchorPreference.above;
    final paintedCardRect = usesFamilyGeometry
        ? Rect.fromLTRB(
            cardRect.left,
            cardRect.top - MarkerOverlayCardMetrics.coverLift,
            cardRect.right,
            cardRect.bottom,
          )
        : cardRect;
    final cardIsFullyVisible =
        kubusCardIsFullyVisible(paintedCardRect, viewportRect);
    final finalLayoutIsValid =
        (anchorLayout?.separatedFromMarker ?? false) && cardIsFullyVisible;

    final signature = <Object>[
      selection.selectionToken,
      viewportSize.width.round(),
      viewportSize.height.round(),
      (cardSize.width / 8).round(),
      // Ignore minor late image/text reflow, but treat meaningful height and
      // orientation changes as a new one-shot composition revision.
      (cardSize.height / 24).round(),
      resolvedLayout.mediaQuery.orientation.name,
      resolvedLayout.anchorPreference.name,
    ].join(':');
    _publishMarkerChromeOcclusion(paintedCardRect);
    // Chrome that the card has put away leaves its room to the tip.
    final hidden = _markerChromeOcclusionNotifier.value;
    final peek = _rectInMapViewport(_nearbyPeekKey);
    gangTipCardLayout.value = GangTipOverlayCardLayout(
      selectionToken: selection.selectionToken,
      // The card's lifted cover is part of the card.
      rect: paintedCardRect,
      blockedRects: <Rect?>[
        if (!hidden.searchOccluded) _rectInMapViewport(_searchSurfaceKey),
        if (!hidden.discoveryOccluded) _rectInMapViewport(_discoveryCardKey),
        if (!hidden.controlsOccluded) _rectInMapViewport(_primaryControlsKey),
        // Without Nearby the credits stand under its row, on the right.
        if (peek != null && hidden.nearbyOccluded)
          Rect.fromLTRB(peek.center.dx, peek.bottom, peek.right,
              peek.bottom + _creditsRoom(context))
        else
          peek,
      ].nonNulls.toList(growable: false),
    );
    final media = resolvedLayout.mediaQuery;
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: media,
    ).overlayReposition;
    kubusMapController.handleMarkerOverlayComposition(
      KubusMarkerOverlayCompositionRequest(
        selectionToken: selection.selectionToken,
        marker: marker,
        layoutSignature: signature,
        viewportSize: viewportSize,
        markerAnchor: anchor,
        cardSize: cardSize,
        safeInsets: EdgeInsets.fromLTRB(
          media.padding.left,
          MapOverlaySizing.topSafeInset(media),
          media.padding.right,
          MapOverlaySizing.bottomSafeInset(media),
        ),
        markerOffset: resolvedLayout.markerOffset,
        topChromePx: resolvedLayout.topPadding,
        bottomChromePx: resolvedLayout.bottomPadding,
        finalLayoutIsValid: finalLayoutIsValid,
        cardIsFullyVisible: cardIsFullyVisible,
        cameraReserved: _isWalkingFocusedMode || autoFollow,
        cameraDuration: cameraMotion.duration,
        anchorPreference: resolvedLayout.anchorPreference,
        markerRoomPx: _markerRoomFor(marker),
      ),
    );
  }

  void _publishMarkerChromeOcclusion(Rect cardRect) {
    _latestMarkerCardRect = cardRect;
    _resolveMarkerChromeOcclusion(cardRect);

    final revision = kubusMapController.markerOverlayLayoutRevision;
    if (_scheduledChromeMeasurementRevision == revision) return;
    _scheduledChromeMeasurementRevision = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != kubusMapController.markerOverlayLayoutRevision ||
          kubusMapController.selectedMarkerId == null) {
        return;
      }
      final latestCardRect = _latestMarkerCardRect;
      if (latestCardRect != null) {
        _resolveMarkerChromeOcclusion(latestCardRect);
      }
    });
  }

  void _resolveMarkerChromeOcclusion(Rect cardRect) {
    final searchRect = _rectInMapViewport(_searchSurfaceKey);
    final discoveryRect = _rectInMapViewport(_discoveryCardKey);
    final controlsRect = _rectInMapViewport(_primaryControlsKey);
    final nearbyRect = _rectInMapViewport(_nearbyPeekKey);
    final flags =
        kubusMapController.selectionState.selectedMarker?.programmeFlags;
    final next = MapMarkerChromeOcclusionPlan.resolve(
      revision: kubusMapController.markerOverlayLayoutRevision,
      cardRect: cardRect,
      markerAnchor: selectedMarkerAnchorNotifier.value,
      flagged: flags != null && (flags.hasEvent || flags.hasExhibition),
      searchRect: searchRect,
      discoveryRect: discoveryRect,
      controlsRect: controlsRect,
      nearbyRect: nearbyRect,
      collisionMargin: KubusSpacing.xs,
    );
    if (_markerChromeOcclusionNotifier.value != next) {
      _markerChromeOcclusionNotifier.value = next;
    }
  }

  Rect? _rectInMapViewport(GlobalKey key) {
    final chromeRenderObject = key.currentContext?.findRenderObject();
    final mapRenderObject = mapViewKey.currentContext?.findRenderObject();
    if (chromeRenderObject is! RenderBox ||
        mapRenderObject is! RenderBox ||
        !chromeRenderObject.hasSize ||
        !mapRenderObject.hasSize ||
        chromeRenderObject.size.isEmpty) {
      return null;
    }
    final chromeOrigin = chromeRenderObject.localToGlobal(Offset.zero);
    final mapOrigin = mapRenderObject.localToGlobal(Offset.zero);
    return (chromeOrigin - mapOrigin) & chromeRenderObject.size;
  }

  Future<WalkingLocationAccessStatus?> _promptForLocationThenCenter({
    required String reason,
  }) async {
    if (!mounted) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context)!;

    final bool previousAutoFollow = autoFollow;
    final lease = walkingNavigationLease;

    if (!autoFollow) {
      setState(() {
        autoFollow = true;
      });
      kubusMapController.setAutoFollow(true);
    }

    final status = (await _getLocation(promptForPermission: true))?.status;
    if (!_ownsLocationRequest(lease)) return null;

    final isWalkingRequest = reason.startsWith('walking_navigation');
    if (userLocation == null || (isWalkingRequest && !hasLiveLocationFix)) {
      if (autoFollow != previousAutoFollow) {
        setState(() {
          autoFollow = previousAutoFollow;
        });
      }
      if (!isWalkingRequest) {
        messenger?.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapLocationUnavailableToast)),
          tone: KubusSnackBarTone.warning,
          overMap: true,
        );
      }
      if (kDebugMode) {
        AppConfig.debugPrint(
          'MapScreen: location unavailable after user request (reason=$reason)',
        );
      }
      return status;
    }

    // Best-effort: center immediately so UI doesn't feel "stuck" while waiting
    // for a periodic timer/stream tick. Walking navigation instead waits for
    // the route overview, which frames the whole route rather than the walker.
    if (!isWalkingRequest) {
      unawaited(
        _animateMapTo(
          userLocation!,
          zoom: math.max(cameraZoom, 16),
          rotation: autoFollow ? deviceHeading : null,
        ),
      );
    }
    return status;
  }

  /// The "center on me" control. Every tap recenters and engages follow; it
  /// never switches follow off. Follow-off is a manual pan or zoom.
  Future<void> _handleCenterOnMeTap() async {
    if (!mounted) return;
    await recenter.recenterOnUser(
      knownPosition: hasLiveLocationFix ? userLocation : null,
      knownAccuracyMeters: userLocationAccuracyMeters,
      knownTimestampMs: userLocationTimestampMs,
    );
  }

  void _updateCurrentPosition(
    LatLng position, {
    bool shouldCenter = false,
    double? accuracyMeters,
    int? timestampMs,
    bool isLiveFix = false,
    bool allowCamera = true,
  }) {
    if (!mounted) return;
    // The walking route overview owns the camera until the user resumes
    // following; otherwise the next fix instantly re-centres at close zoom and
    // pushes the freshly fitted route back out of the viewport.
    final bool routeOverviewOwnsCamera =
        walkingNavigationMapCoordinator?.isRouteOverviewActive ?? false;
    final targetZoom = MapInitialViewport.followZoom(
      following: autoFollow,
      deliberate: shouldCenter,
      zoom: cameraZoom,
    );

    setState(() {
      userLocation = position;
      userLocationAccuracyMeters = accuracyMeters;
      userLocationTimestampMs = timestampMs;
      if (isLiveFix) hasLiveLocationFix = true;
    });
    locationFailure = null;
    publishMarkerRead();
    unawaited(syncUserLocation());
    if (isLiveFix) {
      final selected = kubusMapController.selectedMarkerData;
      if (selected != null) _reportNearness(selected);
      // Records of another view are replaced now, however near it was read.
      mapDataCoordinator.refreshNearMeForLocation(position,
          force: viewListStale);
    }
    final walkingNavigation = walkingNavigationProvider;
    if (isLiveFix && walkingNavigation != null && walkingNavigation.isVisible) {
      unawaited(
        walkingNavigation.updatePosition(
          position,
          accuracyMeters: accuracyMeters,
          lease: walkingNavigationLease,
        ),
      );
    }

    if (allowCamera && !routeOverviewOwnsCamera && targetZoom != null) {
      final double? rotation = autoFollow ? deviceHeading : null;
      unawaited(_animateMapTo(position, zoom: targetZoom, rotation: rotation));
    }
  }

  void _updateDirection(double? heading) {
    if (!mounted) return;
    headingExpiryTimer?.cancel();
    if (heading != null) {
      headingExpiryTimer = Timer(
        const Duration(seconds: 10),
        () => _updateDirection(null),
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      final delta = deviceHeading == null
          ? 360.0
          : ((heading - deviceHeading! + 540) % 360 - 180).abs();
      if (now - _lastHeadingUpdateMs < 100 || delta < 3) return;
      _lastHeadingUpdateMs = now;
    } else if (deviceHeading == null) {
      return;
    }
    deviceHeading = heading;
    unawaited(syncUserLocation());
    if (mounted && heading != null) {
      setState(() {
        deviceHeading = heading;
      });
      // Animate to navigation icon when moving
      _locationIndicatorController?.forward();

      // A heading update re-aims a follow camera, but never restarts a
      // deliberate move that owns the camera (see MapRecenterController).
      final navigationMap = walkingNavigationMapCoordinator;
      final canFollow = autoFollow && recenter.allowsPassiveCamera;
      final routeAwaitingOverview = walkingIntent != null &&
          (walkingNavigationProvider?.hasActiveRoute ?? false);
      if (navigationMap == null) {
        if (canFollow && !routeAwaitingOverview) {
          unawaited(
            _animateMapTo(
              userLocation ?? cameraCenter,
              zoom: cameraZoom,
              rotation: heading,
            ),
          );
        }
      } else {
        navigationMap.applyHeadingToCamera(
          heading,
          passiveCameraAllowed: canFollow,
          rotateCamera: (rotation) => unawaited(
            _animateMapTo(
              userLocation ?? cameraCenter,
              zoom: cameraZoom,
              rotation: rotation,
            ),
          ),
        );
      }
    } else if (mounted && heading == null) {
      setState(() => deviceHeading = null);
      // Animate back to dot when stationary
      _locationIndicatorController?.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    perf.recordBuild();
    assert(renderCoordinator.assertMarkerModeInvariant());
    assert(renderCoordinator.assertRenderModeInvariant());
    final theme = Theme.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    maybeScheduleThemeResync(themeProvider);
    final artworkProvider = Provider.of<ArtworkProvider>(context);
    final taskProvider = Provider.of<TaskProvider>(context);

    final artworks = artworkProvider.artworks;
    if (artworkProvider.hasLoadedArtworks ||
        artworkProvider.artworksReadFailed) {
      scheduleNearbyCountSnapshot();
    }
    final filteredArtworks = _filterArtworks(
      artworks,
      basePosition: userLocation,
    );
    final nearArtworks = this.nearArtworks(filteredArtworks);
    final discoveryProgress = nearArtworks.isEmpty
        ? null
        : nearArtworks.where((artwork) => artwork.isDiscovered).length /
            nearArtworks.length;
    final l10n = AppLocalizations.of(context)!;
    final tutorialBindings = buildMapTutorialStepBindings(l10n);
    scheduleMapTutorialConfigure(reason: 'build', bindings: tutorialBindings);
    scheduleMapTutorialStartIfEligible(reason: 'build');
    final stack = ValueListenableBuilder<MapUiStateSnapshot>(
      valueListenable: mapUiStateCoordinator.state,
      builder: (context, ui, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final media = MediaQuery.of(context);
            final sheetExtent = _nearbySheetExtentNotifier.value;
            final reservedBottom = _isWalkingFocusedMode
                ? media.viewPadding.bottom
                : KubusIslandMetrics.contentClearance(context);
            final usableHeight = math.max(
              0.0,
              constraints.maxHeight - reservedBottom,
            );
            _scheduleNearbySheetGeometryMeasurement(
              viewportSize: Size(constraints.maxWidth, constraints.maxHeight),
              reservedBottom: reservedBottom,
            );
            final sheetHeight = usableHeight * sheetExtent;
            final safeBottom = MapOverlaySizing.bottomSafeInset(media);
            final double attributionBottomMargin = math
                .max(sheetHeight + 12.0, safeBottom + 12.0)
                .clamp(12.0, math.max(12.0, constraints.maxHeight - 12.0))
                .toDouble();
            _syncWebAttributionBottomForSheet(sheetExtent);
            // Use the strict real-blur policy so the platform backdrop host is
            // mounted on compact/mobile web too (allowCompactWeb disables the
            // host below 700px, which left mobile-web overlays flat).
            final backdropDecision = resolveKubusMapBlurDecision(
              context,
              policy: KubusMapBlurPolicy.forceRealBlur,
              overMapPlatformView: true,
            );
            // Mount the region-sync host for BOTH platform-backed strategies:
            // the web DOM/CSS host and the native iOS Liquid Glass host share
            // the same region tracking + sync widget.
            final platformBackdropHostEnabled = backdropDecision.enabled &&
                (backdropDecision.strategy ==
                        KubusMapBackdropStrategy.platformViewBackdropHost ||
                    backdropDecision.strategy ==
                        KubusMapBackdropStrategy.nativeBackdropHost);
            final nearbyStands = switch (ui.contextSurface) {
              MapContextSurface.none ||
              MapContextSurface.nearby ||
              MapContextSurface.markerPreview =>
                true,
              _ => false,
            };
            final toolsBeside =
                !_isWalkingFocusedMode && MapNearbyPeek.besideTools(context);
            final tools = _buildPrimaryControls(
              ui,
              viewportHeight: constraints.maxHeight,
              reservedBottom: reservedBottom,
              beside: toolsBeside,
            );
            return PopScope(
              // The tabs share one route: a hidden map must not hold its Back.
              canPop: ui.contextSurface == MapContextSurface.none ||
                  !TickerMode.valuesOf(context).enabled,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && _isMapTabVisible) _handleMapContextBack();
              },
              child: KubusMapBackdropScope(
                controller: mapBackdropHostController,
                child: Stack(
                  children: [
                    KeyedSubtree(
                      key: tutorialMapKey,
                      child: IgnorePointer(
                        ignoring: _isSheetInteracting,
                        child: mapViewMounted
                            ? _buildMap(
                                themeProvider,
                              )
                            : const SizedBox.expand(
                                child: ColoredBox(color: Colors.transparent),
                              ),
                      ),
                    ),
                    if (kIsWeb) const Positioned.fill(child: MapHolidaySnow()),
                    if (mapViewMounted &&
                        ui.contextSurface == MapContextSurface.none)
                      Positioned.fill(
                          child: RestingMarkerDetail(
                        target: markerSyncEngine.restingModel,
                        project: markerSyncEngine.projectStructure,
                        scale: () => MapMarkerStyleConfig.symbolScale(
                            cameraZoom,
                            pitched: renderCoordinator.cubeLayerVisible),
                      )),
                    if (platformBackdropHostEnabled)
                      KubusMapPlatformBackdropHost(
                        controller: mapBackdropHostController,
                        enabled: true,
                      ),
                    if (_isSheetBlocking || _isSheetInteracting)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ValueListenableBuilder<double>(
                          valueListenable: _nearbySheetExtentNotifier,
                          builder: (context, extent, _) {
                            final blockerHeight =
                                constraints.maxHeight * extent;
                            return SizedBox(
                              height: blockerHeight,
                              child: const AbsorbPointer(
                                absorbing: true,
                                child: SizedBox.expand(),
                              ),
                            );
                          },
                        ),
                      ),
                    // One layout at every zoom: the globe has the same
                    // controls, search row and Nearby as the city.
                    if (nearbyStands && !toolsBeside) tools,
                    // Walking navigation is a focused, full-bleed mode: the
                    // browse chrome (search, Discovery Path, Nearby Art) is
                    // suppressed so only the map, the route, the instruction
                    // panel, and the exit affordance remain.
                    if (!_isWalkingFocusedMode && nearbyStands)
                      _buildBottomSheet(
                        theme,
                        filteredArtworks,
                        discoveryProgress,
                        reservedBottom: reservedBottom,
                      ),
                    // The sheet takes every press of its strip: beside it the
                    // tools come after it.
                    if (nearbyStands && toolsBeside) tools,
                    if (!_isWalkingFocusedMode)
                      _buildTopOverlays(theme, taskProvider),
                    // Engagement prompt. Only in the plain browse state, and
                    // seated above the Nearby peek, the nav bar and the map credit
                    // (which is one control height tall), so it never covers map
                    // chrome or credit.
                    if (!_isWalkingFocusedMode &&
                        ui.contextSurface == MapContextSurface.none &&
                        !isMapWorld(cameraZoom))
                      Positioned(
                        left: 0,
                        // Stops short of the control rail (its inset, its 48px
                        // width and a gap) so the prompt never covers a button.
                        right: KubusSpacing.md -
                            KubusSpacing.xxs +
                            KubusMapMetrics.mobileControlSize +
                            KubusSpacing.md,
                        bottom: attributionBottomMargin +
                            KubusLayout.mainBottomNavBarHeight +
                            KubusHeaderMetrics.actionHitArea +
                            KubusSpacing.md,
                        // Blocked like the other chrome over the platform view:
                        // a tap or drag on the prompt must not reach the map.
                        child: MapOverlayBlocker(
                          child: const KubusActivationPromptCard(),
                        ),
                      ),
                    // Under the card, so that the card keeps its touches.
                    if (!_isWalkingFocusedMode)
                      Positioned(
                          left: 21,
                          right: MapNearbyPeek.endInset(context),
                          bottom: KubusIslandMetrics.top(context),
                          height: _creditsRoom(context),
                          child: _buildCreditsWithoutNearby(
                              nearbyStands: nearbyStands)),
                    if (ui.contextSurface == MapContextSurface.markerPreview)
                      _buildMarkerOverlay(themeProvider, ui.markerSelection),
                    // Walking navigation owns foreground camera/UI priority.
                    if (walkingIntent != null) _buildWalkingNavigationOverlay(),
                    if (_isWalkingFocusedMode) _buildWalkingExitButton(),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      // On web the map is implemented via MapLibre GL JS (a platform view).
      // Avoid painting a full-screen opaque background behind it so it remains
      // visible regardless of composition order.
      body: kIsWeb
          ? stack
          : ColoredBox(
              color: ArtMapView.loadingGround(
                  isDarkMode: Theme.of(context).brightness == Brightness.dark),
              child: stack),
    );
  }

  Widget _buildMap(
    ThemeProvider themeProvider,
  ) {
    final isDark = themeProvider.isDarkMode;
    final tileProviders = Provider.of<TileProviders?>(context, listen: false);
    final styleAsset = tileProviders?.mapStyleAsset(isDarkMode: isDark) ??
        MapStyleService.primaryStyleRef(isDarkMode: isDark);
    // Keep map gestures enabled during normal operation. We block drag-through
    // from the Nearby Art sheet using an AbsorbPointer overlay over the sheet
    // area, rather than disabling map gestures globally.
    final disableGesturesForOverlays = _isSheetInteracting;

    return KeyedSubtree(
      key: mapViewKey,
      child: ArtMapView(
        initialCenter:
            (autoFollow && userLocation != null) ? userLocation! : cameraCenter,
        initialZoom: cameraZoom,
        // A view that is made again (after a 3D stage) opens as it was left.
        initialTilt: lastPitch,
        initialBearing: lastBearing,
        minZoom: 3.0,
        maxZoom: MapSpatialFraming.maxZoom,
        zoomLimits: kubusMapController.zoomLimits,
        isDarkMode: isDark,
        styleAsset: styleAsset,
        rotateGesturesEnabled: !disableGesturesForOverlays,
        scrollGesturesEnabled: !disableGesturesForOverlays,
        zoomGesturesEnabled: !disableGesturesForOverlays,
        tiltGesturesEnabled: !disableGesturesForOverlays,
        compassEnabled: false,
        hasOwnCredits: true,
        webResizeRecoveryToken: webResizeRecoveryToken,
        onCameraMove: _handleCameraMove,
        onCameraIdle: handleCameraIdle,
        onMapClick: (dynamic point, _) {
          unawaited(_handleMapTap(point));
        },
        onMapLongClick: (_, point) {
          unawaited(startMarkerCreationFlow(position: point));
        },
        onMapCreated: (controller) {
          KubusMapLifecycleHelpers.handleMapCreated(
            controller: controller,
            kubusMapController: kubusMapController,
            setMapController: (value) => mapController = value,
            setLayersManager: (manager) => layersManager = manager,
          );
          mapCameraController.flushQueuedIfReady();
          walkingNavigationMapCoordinator?.resetForMapController();

          // Mirror controller state into legacy screen guards while migration is incremental.
          styleInitialized = kubusMapController.styleInitialized;
          styleInitializationInProgress =
              kubusMapController.styleInitializationInProgress;
          styleEpoch = kubusMapController.styleEpoch;
          mapTargetCoordinator.setMapControllerReady(true);
          mapTargetCoordinator.setStyleReady(false);
          AppConfig.debugPrint(
            'MapScreen: map created (dark=$isDark, style="$styleAsset")',
          );
          perf.logEvent(
            'mapCreated',
            extra: <String, Object?>{'dark': isDark},
          );
        },
        onStyleReloading: () {
          styleInitialized = false;
          kubusMapController.markStyleReloading();
        },
        onStyleLoaded: () {
          AppConfig.debugPrint('MapScreen: onStyleLoadedCallback');
          perf.logEvent('styleLoadedCallback');
          unawaited(
            _handleMapStyleLoaded(themeProvider).catchError((e) {
              if (kDebugMode) {
                debugPrint('MapScreen: style loaded error: $e');
              }
            }),
          );
        },
      ),
    );
  }

  @override
  Future<void> applyIsometricCamera({
    required bool enabled,
  }) async {
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    await mapCameraController.applyIsometricCamera(
      enabled: enabled,
      center: cameraCenter,
      zoom: cameraZoom,
      bearing: lastBearing,
      duration: cameraMotion.duration,
      queueIfNotReady: false,
    );

    lastPitch = enabled ? MapViewModePrefs.initialPitch : 0.0;
    if (enabled && lastBearing.abs() < 1.0) {
      lastBearing = MapViewModePrefs.initialBearing;
    } else if (!enabled) {
      lastBearing = 0.0;
    }

    if (!mounted) return;
    unawaited(renderCoordinator.updateRenderMode());
  }

  void _handleCameraMove(ml.CameraPosition position) {
    if (!mounted || mapController == null) return;
    markerSyncEngine.pauseDetails();
    kubusMapController.handleCameraMove(position);
    _cameraIsMoving = kubusMapController.cameraIsMoving;
    if (!kubusMapController.programmaticCameraMove) {
      mapEngagement.cameraGesture(
        latitude: position.target.latitude,
        longitude: position.target.longitude,
        zoom: position.zoom,
      );
    }

    final now = DateTime.now();
    if (now.difference(lastCameraUpdateTime) <
        MapScreenConstants.cameraUpdateThrottle) {
      return;
    }
    lastCameraUpdateTime = now;

    final nextCenter = LatLng(
      position.target.latitude,
      position.target.longitude,
    );
    final nextZoom = position.zoom;
    final nextBearing = position.bearing;
    final nextPitch = position.tilt;

    final bool zoomChanged = (nextZoom - cameraZoom).abs() > 0.001;
    // Bearing changes are tracked by the shared controller.

    // Camera moves are high-frequency; avoid rebuilding the entire screen on
    // every frame. Store camera state locally and only notify tiny, isolated
    // widgets via ValueNotifiers when needed.
    cameraCenter = nextCenter;
    cameraZoom = nextZoom;
    lastBearing = nextBearing;
    lastPitch = nextPitch;
    // Bearing + overlay anchor are handled by the shared controller.

    if (styleInitialized && zoomChanged) {
      queueMarkerVisualRefreshForZoom(nextZoom);
    }
  }

  @override
  void handleCameraIdle() {
    if (!mounted) return;
    // The settled viewport's programme is read whether or not the nearby panel
    // is open: it also decides the flags on the institution markers. This
    // comes first because it needs no platform view: it measures the viewport
    // itself once its wait is over.
    scheduleProgrammeVenueLoad();
    if (mapController == null) return;
    final wasProgrammatic = kubusMapController.programmaticCameraMove;
    if (wasProgrammatic) mapEngagement.resetBaseline();
    // The move handler throttles `_lastZoom`, so the final frame of a fast move
    // (or a jump) can be skipped. Marker artwork depends on the zoom the camera
    // actually settled at, so take it from the controller, which tracks every
    // frame, before anything below decides what to draw.
    final settled = kubusMapController.camera.zoom;
    if (isMapWorld(settled) || wasWorld) {
      safeSetState(() => wasWorld = isMapWorld(settled));
    }
    if (kubusMapController.hasCameraFrame &&
        settled.isFinite &&
        (settled - cameraZoom).abs() > 0.001) {
      cameraZoom = settled;
    }
    if (kubusMapController.hasCameraFrame) {
      sessionMemory?.rememberCamera(
        kubusMapController.camera.center,
        kubusMapController.camera.zoom,
      );
    }
    kubusMapController.handleCameraIdle(fromProgrammaticMove: wasProgrammatic);
    markerSyncEngine.resumeDetails();
    _cameraIsMoving = kubusMapController.cameraIsMoving;

    queueMarkerRefresh(fromGesture: !wasProgrammatic);
    if (styleInitialized) {
      queueMarkerVisualRefreshForZoom(cameraZoom);
      // Close-level covers are chosen from what the settled viewport holds,
      // so a pan that ends at cover scale re-plans
      // (and prefetches) them once.
      if (KubusMarkerLod.plansCoversAt(
        cameraZoom,
        hasSelection: kubusMapController.selectedMarkerId != null,
      )) {
        requestMarkerVisualSync();
      }
      unawaited(renderCoordinator.updateRenderMode());
    }

    // Nearby list filtering may depend on camera center when precise user
    // location is unavailable. When the nearby quick filter is anchored to the
    // camera (no GPS fix), re-apply it so the visible markers track the
    // viewport instead of a stale center.
    if (filterState.scope == KubusMapScope.nearMe && userLocation == null) {
      applyVisibleMarkers();
      requestMarkerVisualSync();
    }
    safeSetState(() {});
  }

  @override
  bool get nearbyListShown =>
      mapUiStateCoordinator.value.contextSurface == MapContextSurface.nearby;

  /// Opens the nearby panel as a user would. For tests.
  @visibleForTesting
  void debugOpenNearbyPanelForTest() {
    mapUiStateCoordinator.openSurface(
      MapContextSurface.nearby,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
  }

  @visibleForTesting
  void debugCloseNearbyPanelForTest() =>
      _closeTemporarySurface(MapContextSurface.nearby);

  @visibleForTesting
  String? get debugSelectedMarkerIdForTest =>
      kubusMapController.selectedMarkerId;

  @visibleForTesting
  bool get debugTutorialShownForTest =>
      mapUiStateCoordinator.value.tutorial.show;

  Future<void> _handleMapTap(Object? point) async {
    await markerInteractionController.handleMapClick(point);
  }

  /// "Center on me" intent. Explicit taps, passive acquisitions and camera
  /// ownership are arbitrated here, see [MapRecenterController].
  @override
  late final MapRecenterController recenter = MapRecenterController(
    acquire: ({required bool requestPermission}) async =>
        await _getLocation(
          promptForPermission: requestPermission,
          moveCamera: false,
        ) ??
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.liveLocationUnavailable,
        ),
    isFollowing: () => autoFollow,
    setFollowing: (value) {
      kubusMapController.setAutoFollow(value);
      safeSetState(() => autoFollow = value);
    },
    moveCamera: (target) => unawaited(
      _animateMapTo(
        target,
        zoom: math.max(cameraZoom, 16),
        rotation: autoFollow ? deviceHeading : null,
      ),
    ),
    cameraDuration: () => KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand.duration,
    reportUnavailable: (status) {
      if (!mounted) return;
      MapRecenterFeedback.showUnavailable(
        context,
        status: status,
        api: walkingLocationApi,
        onRetry: () => unawaited(_handleCenterOnMeTap()),
      );
    },
    onLocatingChanged: (locating) {
      if (!mounted) return;
      if (locating) {
        MapRecenterFeedback.showLocating(context);
      } else {
        MapRecenterFeedback.hideLocating(context);
      }
    },
    beforeCenter: _dismissMapContext,
  );

  /// Always-available exit from focused walking mode.
  ///
  /// The instruction panel hides itself once the session is idle, so the exit
  /// cannot live inside it: without this the user could be left on a chrome-less
  /// map with no way back.
  Widget _buildWalkingExitButton() {
    return Positioned(
        left: 21,
        width: _walkingPanelWidth(MediaQuery.sizeOf(context)),
        top: MediaQuery.paddingOf(context).top + 24,
        child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .29),
            child: SingleChildScrollView(
                clipBehavior: Clip.none,
                child: MapRouteHeader(
                    destination: walkingIntent!.destinationLabel,
                    close: _exitWalkingNavigationScreen))));
  }

  void _exitWalkingNavigationScreen() {
    final navigation = walkingNavigationProvider;
    if (navigation != null) _endWalkingNavigation(navigation);
  }

  Widget _buildWalkingNavigationOverlay() {
    return KubusWalkingNavigationBinding(
      coordinator: walkingCoordinator,
      builder: (context, navigation) {
        if (!navigation.isVisible) return const SizedBox.shrink();
        final size = MediaQuery.sizeOf(context);
        // Under the destination (see [_buildWalkingExitButton]).
        final bottom = _walkingPanelBottom(size);
        final onItsSide = size.width > size.height;
        final header = 24 +
            math.min(
                size.height * .29,
                onItsSide
                    ? math.max(72.0, MediaQuery.textScalerOf(context).scale(72))
                    : double.infinity) +
            13;
        // North and "centre on me" end 216 under the safe edge. Upright the
        // panel begins under them, on its side it stands beside them.
        final free = onItsSide ? header : math.max(header, 224.0);
        return Positioned(
          left: 21,
          width: _walkingPanelWidth(size),
          // At least 72 of the panel under the 56 of the credits' row.
          top: math.max(
              0,
              math.min(MediaQuery.paddingOf(context).top + free,
                  size.height - bottom - 128)),
          bottom: bottom,
          child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Nearby and its row are gone while walking; the map and the way
                // still come from somebody.
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: MapDesktopCredit(
                      open: () =>
                          unawaited(showKubusMapAttributionDialog(context))),
                ),
                const SizedBox(height: 8),
                Flexible(
                    child: ConstrainedBox(
                  // A route leaves the map to be walked by; without one the panel
                  // is the whole message and takes what it needs.
                  constraints: BoxConstraints(
                      maxHeight: math.min(
                          navigation.hasActiveRoute ? 240.0 : double.infinity,
                          size.height * .48)),
                  child: KubusWalkingNavigationPanel(
                    navigation: navigation,
                    onEnd: () => _endWalkingNavigation(navigation),
                    onResume: () => resumeWalkingNavigation(navigation),
                    onRetry: () =>
                        unawaited(_retryWalkingNavigation(navigation)),
                    onAllowLocation: () =>
                        unawaited(_requestWalkingLocation(navigation)),
                    onOpenAppSettings: () =>
                        unawaited(_openWalkingAppSettings(navigation)),
                    onOpenLocationSettings: () =>
                        unawaited(_openWalkingLocationSettings(navigation)),
                    onUseExternalMaps: () =>
                        unawaited(openExternalWalking(navigation)),
                    onViewDestination: () => viewWalkingDestination(navigation),
                  ),
                )),
              ]),
        );
      },
    );
  }

  /// Both standalone and shell-owned walks hide the browse controls.
  bool get _isWalkingFocusedMode => walkingIntent != null;

  @override
  Future<void> moveMapTo(LatLng target, double zoom, {double? heading}) =>
      _animateMapTo(target, zoom: zoom, rotation: heading);

  /// The whole way at once, in what the destination, the panel, the menu and
  /// the map's buttons leave of the map.
  @override
  Future<void> fitWalkingRouteBounds(WalkingRouteBounds bounds) async {
    if (!mounted) return;
    final size =
        kubusMapController.viewportSize() ?? MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context).top;
    final right = size.width - 90; // the map's own buttons
    await mapCameraController.showBox(
      bounds.southWest,
      bounds.northEast,
      viewport: size,
      isometric: isometricViewEnabled,
      // 34 over the way for the marker that stands at its end.
      free: size.width > size.height
          ? Rect.fromLTRB(21 + _walkingPanelWidth(size) + 34, safe + 24 + 34,
              right, size.height - KubusIslandMetrics.slot(context) - 21)
          : Rect.fromLTRB(
              34,
              safe + 24 + 72 + 13 + 34,
              right,
              size.height -
                  _walkingPanelBottom(size) -
                  math.min(240, size.height * .48) -
                  56),
    );
  }

  /// On a phone on its side the panel stands beside the way, upright under it.
  /// It ends 34 before the middle, where the walker stands.
  static double _walkingPanelWidth(Size size) => size.width > size.height
      ? math.min(366, size.width / 2 - 21 - 34)
      : size.width - 42;

  /// Above the menu on every screen, closer to it where height is short.
  double _walkingPanelBottom(Size size) => size.height >= 700
      ? KubusIslandMetrics.contentClearance(context)
      : KubusIslandMetrics.slot(context);

  void _endWalkingNavigation(WalkingNavigationProvider navigation) {
    if (!identical(navigation, walkingNavigationProvider)) return;
    _releaseWalking();
    yieldFollowToDeliberateCamera();
    kubusMapController.dismissSelection();
    if (widget.walkingNavigationIntent != null && Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }
    setState(() {});
    unawaited(applyIsometricCamera(enabled: isometricViewEnabled));
  }

  Future<void> _requestWalkingLocation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = walkingNavigationLease;
    if (lease == null) return;
    await navigation.retry(lease: lease);
    if (!_ownsLocationRequest(lease)) return;
    await _promptForLocationThenCenter(reason: 'walking_navigation_allow');
  }

  Future<void> _openWalkingAppSettings(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = walkingNavigationLease;
    await walkingLocationApi.openAppSettings();
    if (lease == null || !_ownsLocationRequest(lease)) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _openWalkingLocationSettings(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = walkingNavigationLease;
    await walkingLocationApi.openLocationSettings();
    if (lease == null || !_ownsLocationRequest(lease)) return;
    await _requestWalkingLocation(navigation);
  }

  /// Applies the awaited location-startup outcome to the walking session.
  ///
  /// A typed permission/service/timeout failure was already reported by
  /// [_getLocation] with its precise recovery action, so it must not be
  /// overwritten with a generic `locationUnavailable`. A null status means the
  /// screen was disposed mid-request and the session is no longer ours.
  void _reportWalkingLocationStartupOutcome(
    WalkingLocationAccessStatus? status,
  ) {
    if (status == null) return;
    if (status != WalkingLocationAccessStatus.available) return;
    if (hasLiveLocationFix) return;
    walkingNavigationProvider?.reportLocationUnavailable(
      lease: walkingNavigationLease,
    );
  }

  Future<void> _retryWalkingNavigation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = walkingNavigationLease;
    if (lease == null) return;
    final needsLocation = navigation.needsLiveLocation;
    await navigation.retry(lease: lease);
    if (!needsLocation || !_ownsLocationRequest(lease)) return;
    final status = await _promptForLocationThenCenter(
      reason: 'walking_navigation_retry',
    );
    if (!_ownsLocationRequest(lease)) return;
    // `_applyLocation` hands the recovered fix to updatePosition, which owns
    // the first route request. Do not retry again after a fast first answer.
    if (status != WalkingLocationAccessStatus.available ||
        !hasLiveLocationFix) {
      _reportWalkingLocationStartupOutcome(status);
    }
  }

  Widget _buildSelectedGangTip(ArtMarker marker, int selectionToken) =>
      venueFacts.tip(
        presence: markerSyncEngine.gangPresence,
        marker: marker,
        selectionToken: selectionToken,
        onLoaded: onVenueLoaded,
        buildingHeight: _buildingWidthPx,
        anchor: selectedMarkerAnchorNotifier,
        cardLayout: gangTipCardLayout,
        topClearance: MapOverlaySizing.topSafeInset(MediaQuery.of(context)) +
            _searchFieldFootPx,
      );

  /// The search field's foot under the safe area, its offset block and a gap.
  static const double _searchFieldFootPx = 72 + 8 + 8;

  double _buildingWidthPx() => MapMarkerStyleConfig.symbolSquareWidthPx(
        cameraZoom,
        institution: true,
        pitched: renderCoordinator.cubeLayerVisible,
      );

  /// A building at street size stands lower than a work's cube, so that its
  /// animal's tip fits between the roof and the search field.
  double? _markerRoomFor(ArtMarker marker) {
    final width = _buildingWidthPx();
    if (marker.type != ArtMarkerType.institution ||
        !SettingsService.showAnimals.value ||
        width <= gangFadeStartWidthPx) {
      return null;
    }
    // The camera may rest a hair higher than asked.
    return _searchFieldFootPx +
        gangTipRoomPx +
        width * gangBuildingDrawnHeight +
        4;
  }

  Widget _buildMarkerOverlay(
    ThemeProvider themeProvider,
    MapMarkerSelectionState selection,
  ) {
    final marker = selection.selectedMarker;
    final animationKey = marker == null
        ? const ValueKey<String>('marker_overlay_empty')
        : ValueKey<String>(
            'marker_overlay:selection:${selection.selectionToken}',
          );
    final media = MediaQuery.of(context);
    final mapMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: media,
    );
    final sizing = MapOverlaySizing.resolveMarkerOverlayCardLayout(
      constraints: BoxConstraints(
        maxWidth: media.size.width,
        maxHeight: media.size.height,
      ),
      media: media,
      isDesktop: false,
      topChromePx: MapOverlaySizing.defaultVerticalPadding,
    );
    return KubusMapMarkerOverlayShell.build(
      isVisible: marker != null,
      anchorListenable: selectedMarkerAnchorNotifier,
      contentKey: animationKey,
      onDismiss: _dismissSelectedMarker,
      underlay: marker == null
          ? null
          : Stack(
              fit: StackFit.expand,
              children: [
                if (mapMotion.markerSelect.allowsSpatialTransform)
                  MarkerSelectionDetail(
                    marker: markerSyncEngine.modelRecord(marker),
                    pitched: () => renderCoordinator.cubeLayerVisible,
                    anchor: selectedMarkerAnchorNotifier,
                    color: resolveArtMarkerColor(marker, themeProvider),
                    zoom: () => cameraZoom,
                  ),
                _buildSelectedGangTip(marker, selection.selectionToken),
              ],
            ),
      // Do not block map gestures with a full-screen backdrop; it feels like
      // the map "freezes" on marker tap. The card itself uses MapOverlayBlocker.
      blockMapGestures: false,
      dismissOnBackdropTap: false,
      placementStrategy:
          overlay_wrapper.KubusMarkerOverlayPlacementStrategy.anchored,
      anchorPreference: MapMarkerOverlayAnchorPreference.phone,
      markerExtent: marker == null ? null : () => markerExtent(marker),
      widthResolver: (constraints, mediaQuery) {
        return MapOverlaySizing.resolveMarkerOverlayCardLayout(
          constraints: constraints,
          media: mediaQuery,
          isDesktop: false,
          topChromePx: MapOverlaySizing.defaultVerticalPadding,
        ).width;
      },
      maxHeightResolver: (constraints, mediaQuery) {
        final layout = MapOverlaySizing.resolveMarkerOverlayCardLayout(
          constraints: constraints,
          media: mediaQuery,
          isDesktop: false,
          topChromePx: MapOverlaySizing.defaultVerticalPadding,
        );
        final topReservation =
            MapOverlaySizing.topSafeInset(mediaQuery) + layout.topPadding;
        final bottomReservation = MapOverlaySizing.bottomSafeInset(mediaQuery);
        // Let the planner move tall cards below the exact lower-third guide
        // when necessary, while guaranteeing the card can still remain above
        // its marker inside the usable viewport.
        final fitHeight = math.max(
          1.0,
          constraints.maxHeight -
              topReservation -
              bottomReservation -
              layout.markerOffset -
              18.0,
        );
        return math.min(layout.maxHeight, fitHeight);
      },
      heightResolver: (constraints, mediaQuery, maxCardHeight) {
        final selectedMarker = selection.selectedMarker;
        if (selectedMarker == null) {
          return MapOverlaySizing.resolveFixedCardHeight(
            maxCardHeight: maxCardHeight,
          );
        }
        final selectedArtwork = selectedMarker.isExhibitionMarker
            ? null
            : context.read<ArtworkProvider>().getArtworkById(
                  selectedMarker.artworkId ?? '',
                );
        final linkedEvent = KubusMarkerOverlayHelpers.resolveLinkedEvent(
          marker: selectedMarker,
          events: context.read<EventsProvider>().events,
        );
        final linkedSubjects = linkedSubjectCoordinator.resolveCached(
          selectedMarker,
        );
        final resolvedEvent = linkedSubjects.event ?? linkedEvent;
        final resolvedExhibition = linkedSubjects.exhibition;
        final cardWidth = MapOverlaySizing.resolveMarkerOverlayCardLayout(
          constraints: constraints,
          media: mediaQuery,
          isDesktop: false,
          topChromePx: MapOverlaySizing.defaultVerticalPadding,
        ).width;
        return KubusMarkerOverlayHelpers.estimateCardHeight(
          marker: selectedMarker,
          artwork: selectedArtwork,
          event: resolvedEvent,
          exhibition: resolvedExhibition,
          maxCardHeight: maxCardHeight,
          cardWidth: cardWidth,
          textScale: mediaQuery.textScaler.scale(100) / 100,
          locale: AppLocalizations.of(context)!.localeName,
          distanceText: KubusMarkerOverlayHelpers.resolveDistanceText(
            l10n: AppLocalizations.of(context)!,
            userLocation: userLocation,
            marker: selectedMarker,
            distance: _distanceCalculator,
          ),
          venueFactText: venueFactTextForMarker(selectedMarker),
          canPresentExhibition:
              KubusMarkerOverlayHelpers.canPresentExhibitionForMarker(
            marker: selectedMarker,
            artwork: selectedArtwork,
            event: resolvedEvent,
            exhibition: resolvedExhibition,
          ),
          hasSecondaryActions: markerOverlayHasSecondaryActions(
            marker: selectedMarker,
            artwork: selectedArtwork,
            event: resolvedEvent,
            exhibition: resolvedExhibition,
            canPresentExhibition:
                KubusMarkerOverlayHelpers.canPresentExhibitionForMarker(
              marker: selectedMarker,
              artwork: selectedArtwork,
              event: resolvedEvent,
              exhibition: resolvedExhibition,
            ),
            canClaimStreetArt: KubusMarkerOverlayHelpers.canOpenStreetArtClaims(
              selectedMarker,
            ),
          ),
          stackCount: selection.stackedMarkers.isEmpty
              ? 1
              : selection.stackedMarkers.length,
        );
      },
      fallbackAnchorResolver: (constraints) {
        final safeTop = MapOverlaySizing.topSafeInset(media);
        final safeBottom = MapOverlaySizing.bottomSafeInset(media);
        final usableHeight = math.max(
          1.0,
          constraints.maxHeight - safeTop - safeBottom,
        );
        return Offset(constraints.maxWidth / 2, safeTop + usableHeight * 2 / 3);
      },
      markerOffset: sizing.markerOffset,
      horizontalPadding: sizing.horizontalPadding,
      topPadding: sizing.topPadding,
      bottomPadding: KubusIslandMetrics.contentClearance(context),
      animation: overlay_wrapper.KubusMarkerOverlayAnimationConfig.fromMotion(
        mapMotion.overlayReposition,
      ),
      transitionMotion: mapMotion.overlayEnter,
      onLayoutResolved: (resolvedLayout) {
        _handleMarkerOverlayLayoutResolved(selection, resolvedLayout);
      },
      cardBuilder: (context, layout) {
        return _buildAnchoredMarkerOverlay(themeProvider, selection, layout);
      },
    );
  }

  Widget _buildAnchoredMarkerOverlay(
    ThemeProvider themeProvider,
    MapMarkerSelectionState selection,
    overlay_wrapper.KubusMarkerOverlayLayoutState layout,
  ) {
    final marker = selection.selectedMarker;
    if (marker == null) return const SizedBox.shrink();

    final stack = selection.stackedMarkers.isNotEmpty
        ? selection.stackedMarkers
        : <ArtMarker>[marker];
    final int stackIndex = selection.stackIndex.clamp(
      0,
      math.max(0, stack.length - 1),
    );

    void goToStackIndex(int index) {
      if (index < 0 || index >= stack.length) return;
      _handleMarkerStackPageChanged(index);
    }

    KubusMarkerOverlayCard buildCardForMarker(
      ArtMarker pageMarker, {
      required double maxCardHeight,
    }) {
      final pageArtwork = pageMarker.isExhibitionMarker
          ? null
          : context.read<ArtworkProvider>().getArtworkById(
                pageMarker.artworkId ?? '',
              );

      final pagePrimaryExhibition = pageMarker.resolvedExhibitionSummary;
      final linkedSubjects = linkedSubjectCoordinator.resolveCached(
        pageMarker,
      );
      final pageEvent = linkedSubjects.event ??
          KubusMarkerOverlayHelpers.resolveLinkedEvent(
            marker: pageMarker,
            events: context.read<EventsProvider>().events,
          );
      final pageExhibition = linkedSubjects.exhibition;
      final canPresentExhibition =
          KubusMarkerOverlayHelpers.canPresentExhibitionForMarker(
        marker: pageMarker,
        artwork: pageArtwork,
        event: pageEvent,
        exhibition: pageExhibition,
      );

      final pageDistanceText = KubusMarkerOverlayHelpers.resolveDistanceText(
        l10n: AppLocalizations.of(context)!,
        userLocation: userLocation,
        marker: pageMarker,
        distance: _distanceCalculator,
      );

      final pageBaseColor = resolveArtMarkerColor(pageMarker, themeProvider);
      final overlayActions = buildMarkerOverlayActions(
        context: context,
        marker: pageMarker,
        artwork: pageArtwork,
        event: pageEvent,
        exhibition: pageExhibition,
        canPresentExhibition: canPresentExhibition,
        baseColor: pageBaseColor,
        sourceScreen: 'map_marker',
        onClaimTap: KubusMarkerOverlayHelpers.canOpenStreetArtClaims(pageMarker)
            ? () {
                unawaited(openStreetArtClaimsDialog(pageMarker));
              }
            : null,
        onEngagementChanged: handleOverlayEngagementChanged,
      );

      void openDetails() {
        unawaited(
          handleMarkerPrimaryAction(
            pageMarker,
            artwork: pageArtwork,
            exhibition: pagePrimaryExhibition,
            hydratedExhibition: pageExhibition,
            event: pageEvent,
          ),
        );
      }

      return KubusMarkerOverlayHelpers.buildOverlayCard(
        context: context,
        marker: pageMarker,
        artwork: pageArtwork,
        event: pageEvent,
        exhibition: pageExhibition,
        baseColor: pageBaseColor,
        canPresentExhibition: canPresentExhibition,
        distanceText: pageDistanceText,
        venueFactText: venueFactTextForMarker(pageMarker),
        onClose: _dismissSelectedMarker,
        onOpenDetails: openDetails,
        nearbyCount: nearbyOthersCount(
          selected: pageMarker,
          artworks: nearArtworks(_filterArtworks(
              context.read<ArtworkProvider>().artworks,
              basePosition: userLocation)),
          allArtworks: context.read<ArtworkProvider>().artworks,
          markers: nearMarkers,
          programmeVenues: nearVenues,
          filterState: filterState,
          searchQuery: mapSearchController.state.query,
          basePosition: userLocation ?? cameraCenter,
        ),
        onNearby: () {
          mapUiStateCoordinator.clearSuspendedSurface();
          _nearbySheetExtentBeforeMarker = _nearbySheetMiddleExtent;
          _dismissSelectedMarker();
        },
        fallbackFocusNode: _mapSearchFocusNode,
        // The mobile map has no root Escape handler; the card closes itself.
        escapeCloses: true,
        actions: overlayActions,
        stackCount: stack.length,
        stackIndex: stackIndex,
        onNextStacked: stack.length > 1 ? _nextStackedMarker : null,
        onPreviousStacked: stack.length > 1 ? _previousStackedMarker : null,
        onSelectStackIndex: stack.length > 1 ? (i) => goToStackIndex(i) : null,
        onHorizontalDragEnd: stack.length > 1
            ? (details) {
                final velocityX = details.primaryVelocity ??
                    details.velocity.pixelsPerSecond.dx;
                if (!velocityX.isFinite || velocityX.abs() < 120) return;
                if (velocityX < 0) {
                  _nextStackedMarker();
                } else {
                  _previousStackedMarker();
                }
              }
            : null,
        maxCardHeight: maxCardHeight,
      );
    }

    final visibleMarker = stack[stackIndex];

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: layout.maxCardHeight),
      child: RepaintBoundary(
        child: buildCardForMarker(
          visibleMarker,
          maxCardHeight: layout.maxCardHeight,
        ),
      ),
    );
  }

  @override
  String get claimSourceScreen => 'map_marker_claim';

  @override
  bool get claimLeftWithRoute => !isRouteVisible;

  @override
  bool isCurrentMarkerOpenRequest(ArtMarker marker, int? requestId) {
    if (!mounted) return false;
    if (requestId == null) return true;
    if (requestId != markerOpenRequestId) return false;
    final selectedMarkerId = kubusMapController.selectedMarkerId;
    return selectedMarkerId == null || selectedMarkerId == marker.id;
  }

  @override
  void noteMarkerOpen() {}

  Widget _buildPassiveMapChrome({
    required GlobalKey measurementKey,
    required bool Function(MapMarkerChromeOcclusionPlan plan) isOccluded,
    required Widget child,
  }) {
    final motion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).overlayReposition;
    return MapPassiveChromeVisibility(
      planListenable: _markerChromeOcclusionNotifier,
      isOccluded: isOccluded,
      measurementKey: measurementKey,
      duration: motion.duration,
      curve: motion.curve,
      child: child,
    );
  }

  /// The free strip between the island and the lowest edge a card may reach.
  double _creditsRoom(BuildContext context) =>
      KubusIslandMetrics.contentClearance(context) -
      KubusIslandMetrics.top(context);

  /// "Nearby" holds the map's credits in its row. An open card puts it away, and
  /// under the filters or the results of a search it does not stand at all: the
  /// credits move to the strip that no card and no sheet covers.
  Widget _buildCreditsWithoutNearby({required bool nearbyStands}) {
    final duration = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).overlayReposition.duration;
    return ValueListenableBuilder<MapMarkerChromeOcclusionPlan>(
      valueListenable: _markerChromeOcclusionNotifier,
      builder: (context, plan, _) => AnimatedSwitcher(
        duration: duration,
        child: nearbyStands && !plan.nearbyOccluded
            ? const SizedBox.shrink()
            : const Align(
                alignment: Alignment.centerRight,
                child: MapOverlayBlocker(child: MapRowCredits(narrow: false)),
              ),
      ),
    );
  }

  /// Where a sheet under the search row starts.
  double _sheetTop(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      24 +
      MapSearchRow.height(context) +
      24;

  /// In a low window held sideways there is no room for a row of Nearby under
  /// the search row: the raised sheet takes the search row's place.
  bool _nearbyTakesSearch(BuildContext context, double availableHeight) =>
      MapNearbyPeek.besideTools(context) &&
      availableHeight - _sheetTop(context) < 144;

  Widget _buildTopOverlays(
    ThemeData theme,
    TaskProvider? taskProvider,
  ) {
    final discoveryTaskCount =
        taskProvider?.getActiveTaskProgress().length ?? 0;
    final hasDiscovery = discoveryTaskCount > 0;
    final activeSurface = mapUiStateCoordinator.value.contextSurface;

    final top = MediaQuery.paddingOf(context).top + 24;
    final sheetTop = _sheetTop(context);
    final filters = activeSurface == MapContextSurface.filters;
    final results = activeSurface == MapContextSurface.searchResults;
    return Positioned.fill(child: LayoutBuilder(builder: (context, box) {
      final media = MediaQuery.of(context);
      final keyboard = math.max(
          0.0, media.viewInsets.bottom - (media.size.height - box.maxHeight));
      final bottom =
          math.max(keyboard, KubusIslandMetrics.contentClearance(context));
      final room = math.max(0.0, box.maxHeight - bottom - sheetTop);
      final discoveryOpen = activeSurface == MapContextSurface.discovery;
      // Keep both the selected model and its tether clear of the task strip.
      // In a low window the strip never lies over the row "Nearby".
      final showDiscovery = hasDiscovery &&
          mapContextAllowsDiscoveryChrome(activeSurface) &&
          (discoveryOpen ||
              room - (_nearbySheetMinHeight ?? 55) >=
                  KubusDiscoveryPathCard.closedHeight);
      // Held sideways, the open strip takes the whole room over the island and
      // scrolls in it.
      final openSideways = discoveryOpen && MapNearbyPeek.besideTools(context);
      return Stack(children: [
        if (activeSurface != MapContextSurface.nearby ||
            !_nearbyTakesSearch(context, box.maxHeight - bottom))
          Positioned(
              top: top,
              left: 21,
              right: 21,
              child: MapOverlayBlocker(
                  child: _buildPassiveMapChrome(
                      measurementKey: _searchSurfaceKey,
                      isOccluded: (plan) => plan.searchOccluded,
                      child: _buildSearchCard()))),
        if (filters || results)
          Positioned(
              top: sheetTop,
              left: 0,
              right: 0,
              bottom:
                  math.min(bottom, math.max(0.0, box.maxHeight - sheetTop - 1)),
              child: filters
                  ? _buildFilterPanel()
                  : ListenableBuilder(
                      listenable: mapSearchController,
                      builder: (context, _) {
                        final state = mapSearchController.state;
                        return MapSearchSheet(
                            results: state.results,
                            loading: state.isFetching,
                            onRetry: state.failed
                                ? () => mapSearchController.retry(context)
                                : null,
                            location: userLocation,
                            onDismiss: _dismissSearchResults,
                            select: (result) =>
                                unawaited(_handleSearchResultTap(result)));
                      }))
        else if (activeSurface == MapContextSurface.none || showDiscovery)
          Positioned(
              top: sheetTop,
              left: 21,
              // Cut where it scrolls, never through the offset block.
              right: openSideways ? 82 - 6 : 82,
              child: ConstrainedBox(
                  key: _searchExtraContentKey,
                  constraints: BoxConstraints(
                      maxHeight:
                          openSideways ? room + 6 : math.max(0, room - 88)),
                  child: SingleChildScrollView(
                      clipBehavior: openSideways ? Clip.hardEdge : Clip.none,
                      padding: openSideways
                          ? const EdgeInsets.only(right: 6, bottom: 6)
                          : null,
                      // Without it every tap here falls through to the map.
                      child: MapOverlayBlocker(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            if (activeSurface == MapContextSurface.none) ...[
                              if (_notice case final notice?)
                                _buildNotice(notice),
                              KubusMapConstraintStripBinding(
                                  searchController: mapSearchController,
                                  filters: filterState,
                                  hasLocation: userLocation != null,
                                  onFiltersChanged: handleFilterStateChanged)
                            ],
                            if (showDiscovery)
                              _buildPassiveMapChrome(
                                  measurementKey: _discoveryCardKey,
                                  isOccluded: (plan) => plan.discoveryOccluded,
                                  child:
                                      _buildDiscoveryCard(theme, taskProvider))
                          ])))))
      ]);
    }));
  }

  @override
  Future<void> openEventFromMarker(
    ArtMarker marker,
    KubusEvent? event, {
    required int requestId,
  }) async {
    final eventId = (event?.id ?? marker.subjectId ?? '').trim();
    if (eventId.isEmpty ||
        !AppConfig.isFeatureEnabled('events') ||
        (event == null && BackendApiService().eventsApiAvailable == false)) {
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    final eventsProvider = context.read<EventsProvider>();
    final navigator = Navigator.of(context);
    // No cache-first hop through `eventById`: a list-page entry is missing
    // detail fields. `fetchEvent` already returns instantly for ids that were
    // detail-loaded, so this stays cheap without serving list-shaped data.
    final fetched = event ??
        await (() async {
          try {
            return await eventsProvider.fetchEvent(eventId);
          } catch (_) {
            return null;
          }
        })();

    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
    if (fetched == null) {
      // Orphaned or unreachable event: present marker information through the
      // shared full-detail surface, never the legacy alert dialog.
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    navigator.push(
      MaterialPageRoute(builder: (_) => EventDetailScreen(eventId: fetched.id)),
    );
  }

  @override
  Future<void> presentExhibitionFromMarker(
    NavigatorState navigator,
    ArtMarker marker,
    String exhibitionId,
    Exhibition fetched,
  ) =>
      openMarkerWithArrival(marker, () async {
        await navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ExhibitionDetailScreen(
              exhibitionId: exhibitionId,
              attendanceMarkerId: marker.id,
              initialExhibition: fetched,
            ),
          ),
        );
      });

  @override
  Future<void> openMarkerDetail(
    ArtMarker marker,
    Artwork? artwork, {
    required int requestId,
  }) async {
    Artwork? resolvedArtwork = artwork;
    final artworkId = marker.isExhibitionMarker ? null : marker.artworkId;
    if (resolvedArtwork == null && artworkId != null && artworkId.isNotEmpty) {
      try {
        final artworkProvider = context.read<ArtworkProvider>();
        await artworkProvider.fetchArtworkIfNeeded(artworkId);
        resolvedArtwork = artworkProvider.getArtworkById(artworkId);
      } catch (e) {
        AppConfig.debugPrint(
          'MapScreen: failed to fetch artwork $artworkId for marker ${marker.id}: $e',
        );
      }
    }

    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (resolvedArtwork == null) {
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    final artworkToOpen = resolvedArtwork;
    if (!mounted) return;
    await openMarkerWithArrival(
      marker,
      () => openArtwork(
        context,
        artworkToOpen.id,
        source: 'map_marker',
        attendanceMarkerId: marker.id,
      ),
    );
  }

  @override
  Future<void> openMarkerWithArrival(
    ArtMarker marker,
    FutureOr<void> Function() openDestination,
  ) =>
      KubusArrival.open(
        context: context,
        origin: markerArrivalOrigin(),
        drawing: markerArrivalDrawing(marker),
        openDestination: openDestination,
      );

  /// Opens the shared generic marker-detail surface.
  ///
  /// Used whenever a marker has no canonical linked entity to open (missing
  /// subject id, orphaned reference, 404, or a failed fetch). Mobile pushes the
  /// full-detail page; the desktop screen docks the same content into its
  /// left-hand detail panel. The obsolete marker-info alert dialog is gone: a
  /// hydration failure must never bypass the marker card into a popup.
  @override
  Future<void> openMarkerInfoDetail(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
    int? requestId,
  }) async {
    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
    final navigator = Navigator.of(context);
    final distanceText = KubusMarkerOverlayHelpers.resolveDistanceText(
      l10n: AppLocalizations.of(context)!,
      userLocation: userLocation,
      marker: marker,
      distance: _distanceCalculator,
    );

    if (!mapUiStateCoordinator.openMarkerDetails()) return;
    try {
      final overlayExitMotion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayEnter;
      await KubusMapSurfaceTransitionHelpers.awaitOverlayExit(
        overlayExitMotion,
      );
      if (!mounted ||
          mapUiStateCoordinator.value.contextSurface !=
              MapContextSurface.markerDetails) {
        return;
      }
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => MarkerInfoDetailScreen(
            marker: marker,
            artwork: artwork,
            event: event,
            exhibition: exhibition,
            distanceLabel: distanceText,
            linkedSubjectUnavailable: isMarkerOverlayLinkedSubjectUnavailable(
              marker,
            ),
          ),
        ),
      );
    } finally {
      if (mounted &&
          mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.markerDetails) {
        mapUiStateCoordinator.backFromMarkerDetails();
      }
    }
  }

  Widget _buildNotice((ArtMarker, int) notice) {
    final url = MediaUrlResolver.resolveDisplayUrl(notice.$1.coverImageUrl,
        maxWidth: 128);
    final plain = ColoredBox(color: KubusFamilyColors.of(context).photo);
    return MapProximityNotice(
        name: notice.$1.name,
        meters: notice.$2,
        cover: url == null
            ? plain
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (_, __, ___) => plain),
        view: () {
          _noticeTimer?.cancel();
          setState(() => _notice = null);
          unawaited(handleMarkerPrimaryAction(notice.$1));
        });
  }

  Widget _buildSearchCard() {
    final active =
        mapUiStateCoordinator.value.contextSurface == MapContextSurface.filters;
    return MapSearchRow(
        controller: mapSearchController,
        focus: _mapSearchFocusNode,
        filters: filterState.activeFilterCount,
        filterKey: _tutorialFilterButtonKey,
        open: active,
        toggle: () {
          _mapSearchFocusNode.unfocus();
          mapSearchController.dismissOverlay();
          if (active) {
            _closeTemporarySurface(MapContextSurface.filters);
          } else {
            _openTemporarySurface(MapContextSurface.filters);
          }
        });
  }

  Future<void> _handleSearchResultTap(KubusSearchResult result) async {
    mapEngagement.searchResultSelected();
    mapSearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();

    if (result.position != null) {
      yieldFollowToDeliberateCamera();
      await kubusMapController.animateTo(
        result.position!,
        zoom: math.max(cameraZoom, 16.0),
      );
      if (!mounted) return;
    }

    if (result.kind == KubusSearchResultKind.artwork && result.id != null) {
      // Find an existing marker for this artwork, or create a temporary one
      // so the floating info card can be shown instead of immediately navigating.
      final marker = _findOrCreateMarkerForArtwork(
        result.id!,
        result.position,
        result.label,
      );
      if (marker != null) {
        handleMarkerTap(marker);
        return;
      }
      // Fallback: open detail screen directly if no marker found
      await openArtwork(context, result.id!, source: 'map_search');
      return;
    }

    if (result.kind == KubusSearchResultKind.collection) {
      final collectionId = result.collectionId?.trim() ?? '';
      if (collectionId.isNotEmpty) {
        await CreatorShellNavigation.openCollectionDetailWorkspace(
          context,
          collectionId: collectionId,
          collectionName: result.label,
        );
      }
      return;
    }

    if (result.kind == KubusSearchResultKind.profile && result.id != null) {
      await UserProfileNavigation.open(context, userId: result.id!);
      return;
    }

    if (result.kind == KubusSearchResultKind.institution) {
      final marker = findLoadedMarkerForSearchResult(result);
      if (marker != null) {
        handleMarkerTap(marker);
        return;
      }

      final markerId = result.markerId?.trim() ?? '';
      if (markerId.isNotEmpty) {
        final opened = await openMarkerById(markerId);
        if (opened) return;
      }

      final openedBySelection = await openMarkerBySelection(
        exactMarkerId: result.markerId,
        artworkId: result.artworkId,
        subjectId: result.subjectId,
        subjectType: result.subjectType,
        preferredLabel: result.label,
        preferredPosition: result.position,
      );
      if (openedBySelection) return;

      final institutionId = result.id?.trim() ?? '';
      final profileTargetId = InstitutionNavigation.resolveProfileTargetId(
        institutionId: institutionId,
        data: result.data,
      );
      if (institutionId.isNotEmpty || profileTargetId != null) {
        if (!mounted) return;
        await InstitutionNavigation.open(
          context,
          institutionId: institutionId,
          profileTargetId: profileTargetId,
          data: result.data,
          title: result.label,
        );
      }
      return;
    }

    final isMarkerSelection = result.kind == KubusSearchResultKind.marker ||
        result.kind == KubusSearchResultKind.event ||
        result.kind == KubusSearchResultKind.exhibition;
    if (!isMarkerSelection) return;

    final marker = findLoadedMarkerForSearchResult(result);
    if (marker != null) {
      handleMarkerTap(marker);
      return;
    }

    final markerId = result.markerId?.trim() ?? '';
    if (markerId.isNotEmpty) {
      final opened = await openMarkerById(markerId);
      if (opened) return;
    }

    await openMarkerBySelection(
      exactMarkerId: result.markerId,
      artworkId: result.artworkId,
      subjectId: result.subjectId,
      subjectType: result.subjectType,
      preferredLabel: result.label,
      preferredPosition: result.position,
    );
  }

  /// Finds an existing marker for the artwork, or creates a temporary one
  /// using artwork data from the provider (if available).
  ArtMarker? _findOrCreateMarkerForArtwork(
    String artworkId,
    LatLng? suggestionPosition,
    String? fallbackName,
  ) {
    final artworkProvider = context.read<ArtworkProvider>();
    final artwork = artworkProvider.getArtworkById(artworkId);
    final existing = resolveBestMarkerCandidate(
      artMarkers,
      artworkId: artworkId,
      preferredPosition: suggestionPosition ??
          (artwork?.hasValidLocation == true ? artwork!.position : null),
    );
    if (existing != null) return existing;

    final position = suggestionPosition ??
        (artwork?.hasValidLocation == true ? artwork!.position : null);
    if (position == null) return null;

    // Create a temporary marker that will be replaced when real markers load
    final tempMarker = ArtMarker(
      id: '$kSearchTemporaryMarkerPrefix$artworkId',
      artworkId: artworkId,
      position: position,
      name: artwork?.title ?? fallbackName ?? '',
      description: artwork?.description ?? '',
      type: ArtMarkerType.artwork,
      createdAt: DateTime.now(),
      createdBy: 'search_temp',
      metadata: artwork != null
          ? {
              'artwork': {
                'id': artwork.id,
                'title': artwork.title,
                'artist': artwork.artist,
                'category': artwork.category,
                'imageUrl': artwork.imageUrl,
              },
            }
          : null,
    );

    // Add to the markers list so it can be selected. Route through the shared
    // filter pipeline (not raw setMarkers) so the active quick filter / search
    // keeps applying; the temp marker itself is pinned by _computeVisibleMarkers
    // so a restrictive filter cannot hide it before selection completes.
    setState(() {
      artMarkers = List<ArtMarker>.from(artMarkers)..add(tempMarker);
    });
    applyVisibleMarkers();

    return tempMarker;
  }

  Widget _buildFilterPanel() => MapOverlayBlocker(
      child: KubusOffsetBlock(
          child: LayoutBuilder(
              builder: (context, panel) => SingleChildScrollView(
                  primary: false,
                  child: ValueListenableBuilder<MapMarkerRead>(
                      valueListenable: markerRead,
                      builder: (context, _, __) => KubusMapFilterContent(
                          state: filterState,
                          onChanged: handleFilterStateChanged,
                          room: panel.maxHeight,
                          resultCount: saidResultCount,
                          loading: filterLoading,
                          onRetry: filterRequestFailed && !filterLoading
                              ? () => unawaited(
                                  loadMarkersForCurrentView(force: true))
                              : null,
                          onShow: () => _closeTemporarySurface(
                              MapContextSurface.filters)))))));

  Widget _buildDiscoveryCard(ThemeData theme, TaskProvider? taskProvider) {
    if (taskProvider == null) return const SizedBox.shrink();
    final activeProgress = taskProvider.getActiveTaskProgress();
    return KubusMapDiscoveryCardHelpers.build(
      activeProgress: activeProgress,
      expanded: mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.discovery,
      onToggleExpanded: () {
        if (mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.discovery) {
          _closeTemporarySurface(MapContextSurface.discovery);
        } else {
          _openTemporarySurface(MapContextSurface.discovery);
        }
        // The card keeps a constant-radius blur mounted and only animates its
        // size. On web the DOM backdrop region otherwise lags the size
        // animation (blur fades in/out late), so re-measure it across the
        // open/close. No-op off web.
        scheduleDiscoveryBackdropSync();
      },
      buildTaskRow: buildTaskProgressRow,
      titleStyle: KubusFamilyType.of(context).smallStrong,
      glassPadding: mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.discovery
          ? const EdgeInsets.all(KubusSpacing.md)
          : const EdgeInsets.symmetric(
              horizontal: KubusSpacing.md,
              vertical: KubusSpacing.xs,
            ),
      badgeGap: KubusSpacing.sm + KubusSpacing.xxs,
      tasksTopGap: KubusSpacing.sm + KubusSpacing.xxs,
      compactWhenCollapsed: true,
    );
  }

  Widget _buildPrimaryControls(
    MapUiStateSnapshot ui, {
    required double viewportHeight,
    required double reservedBottom,
    required bool beside,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final route = _isWalkingFocusedMode;
    final top = MediaQuery.paddingOf(context).top +
        (route ? 120 : 48 + MapSearchRow.height(context));
    return ValueListenableBuilder<double>(
        valueListenable: _nearbySheetExtentNotifier,
        builder: (context, extent, _) {
          // Held sideways, the tools stand beside the lowered sheet and the
          // island. The raised sheet takes their place.
          if (beside && extent > _nearbySheetBlockingOffThreshold) {
            return const SizedBox.shrink();
          }
          final room = math.max(
              0.0,
              beside
                  ? viewportHeight - top - 21
                  : (viewportHeight - reservedBottom) *
                          (route ? 1 : 1 - extent) -
                      top -
                      8);
          return Positioned(
              top: top,
              right: 21,
              child: _buildPassiveMapChrome(
                  measurementKey: _primaryControlsKey,
                  isOccluded: (plan) => plan.controlsOccluded,
                  child: MapOverlayBlocker(
                      child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: room),
                          child: SingleChildScrollView(
                              clipBehavior: Clip.none,
                              child: KubusMapPrimaryControls(
                                // The open sheet never cuts a button in two.
                                showCreate: !route &&
                                    AppConfig.markerWritesEnabled &&
                                    room >=
                                        KubusMapPrimaryControls.createHeight,
                                showZoomControls: !route &&
                                    room >= KubusMapPrimaryControls.phoneHeight,
                                controller: kubusMapController,
                                layout: KubusMapPrimaryControlsLayout
                                    .mobileRightRail,
                                onCenterOnMe: () =>
                                    unawaited(_handleCenterOnMeTap()),
                                onCreateMarker: () =>
                                    unawaited(_handleCurrentLocationTap()),
                                centerOnMeActive: autoFollow,
                                resetBearingTooltip:
                                    l10n.mapResetBearingTooltip,
                                centerOnMeKey: _tutorialCenterButtonKey,
                                centerOnMeTooltip: l10n.mapCenterOnMeTooltip,
                                createMarkerKey: _tutorialAddMarkerButtonKey,
                                createMarkerTooltip:
                                    l10n.mapAddMapMarkerTooltip,
                                createMarkerHighlighted: ui.contextSurface ==
                                    MapContextSurface.createMarker,
                                zoomInTooltip: l10n.mapZoomInTooltip,
                                zoomOutTooltip: l10n.mapEmptyZoomOutAction,
                                showIsometricViewToggle: !route &&
                                    AppConfig.isFeatureEnabled(
                                        'mapIsometricView'),
                                isometricViewActive: isometricViewEnabled,
                                onToggleIsometricView: () {
                                  unawaited(
                                    mapViewPreferencesController
                                        .setIsometricViewEnabled(
                                      !isometricViewEnabled,
                                    ),
                                  );
                                },
                                isometricViewTooltipWhenActive:
                                    l10n.mapIsometricViewDisableTooltip,
                                isometricViewTooltipWhenInactive:
                                    l10n.mapIsometricViewEnableTooltip,
                              ))))));
        });
  }

  void _scheduleNearbySheetGeometryMeasurement({
    required Size viewportSize,
    required double reservedBottom,
  }) {
    _pendingNearbyViewportSize = viewportSize;
    _pendingNearbyReservedBottom = reservedBottom;
    if (_nearbyGeometryMeasurementScheduled) return;
    _nearbyGeometryMeasurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearbyGeometryMeasurementScheduled = false;
      if (!mounted) return;
      final latestViewport = _pendingNearbyViewportSize;
      final headerObject =
          _nearbySheetHeaderKey.currentContext?.findRenderObject();
      final expandedHeaderObject =
          _nearbyExpandedHeaderKey.currentContext?.findRenderObject();
      final firstRowObject =
          _nearbyFirstRowKey.currentContext?.findRenderObject();
      if (latestViewport == null ||
          headerObject is! RenderBox ||
          !headerObject.hasSize) {
        return;
      }

      if (expandedHeaderObject is RenderBox && expandedHeaderObject.hasSize) {
        _nearbyExpandedHeaderHeight = expandedHeaderObject.size.height;
      }
      if (firstRowObject is RenderBox && firstRowObject.hasSize) {
        _nearbyFirstRowHeight = firstRowObject.size.height;
      }

      final media = MediaQuery.of(context);
      final locale = Localizations.maybeLocaleOf(context);
      final headerHeight = headerObject.size.height;
      final reservedBottom = _pendingNearbyReservedBottom;
      final availableHeight =
          math.max(0.0, latestViewport.height - reservedBottom);
      final topClear = _nearbyTakesSearch(context, availableHeight)
          ? media.padding.top + 24
          : _sheetTop(context);
      final signature = <Object?>[
        latestViewport.width,
        latestViewport.height,
        reservedBottom,
        topClear,
        media.textScaler,
        locale,
        headerHeight,
        _nearbyExpandedHeaderHeight,
        _nearbyFirstRowHeight,
      ].join(':');
      if (signature == _lastNearbyGeometrySignature) return;
      _lastNearbyGeometrySignature = signature;

      final bounds = KubusNearbyArtSheetExtentBounds(
        availableHeight: availableHeight,
        headerHeight: headerHeight,
        expandedHeaderHeight: _nearbyExpandedHeaderHeight,
        firstRowHeight: _nearbyFirstRowHeight,
        topClear: topClear,
      );
      final sameSnaps =
          _nearbySheetSnapSizes.length == bounds.snapSizes.length &&
              _nearbySheetSnapSizes.indexed.every((entry) =>
                  (entry.$2 - bounds.snapSizes[entry.$1]).abs() < 0.0001);
      final sameMinimum =
          (_nearbySheetMinExtent - bounds.minExtent).abs() < 0.0001;
      if (sameMinimum && sameSnaps) return;

      final previousMinimum = _nearbySheetMinExtent;
      final previousMiddle = _nearbySheetMiddleExtent;
      final previousExtent = _sheetController.isAttached
          ? _sheetController.size
          : _nearbySheetExtentNotifier.value;
      final wasCollapsed = previousExtent <= previousMinimum + 0.0001;
      final wasAtMiddle = (previousExtent - previousMiddle).abs() <= 0.012;
      _nearbySheetMinExtent = bounds.minExtent;
      _nearbySheetMinHeight = bounds.minExtent * availableHeight;
      _nearbySheetSnapSizes = bounds.snapSizes;
      safeSetState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        var extent = _sheetController.isAttached
            ? _sheetController.size
            : _nearbySheetExtentNotifier.value;
        if (_sheetController.isAttached &&
            wasCollapsed &&
            bounds.minExtent < previousMinimum &&
            extent > bounds.minExtent + 0.0001) {
          _sheetController.jumpTo(bounds.minExtent);
          extent = _sheetController.size;
        } else if (_sheetController.isAttached &&
            wasAtMiddle &&
            bounds.middleExtent > previousMiddle + 0.0001) {
          _sheetController.jumpTo(bounds.middleExtent);
          extent = _sheetController.size;
        }
        _handleSheetExtentNotification(extent);
      });
    });
  }

  Widget _buildBottomSheet(
    ThemeData theme,
    List<Artwork> artworks,
    double? discoveryProgress, {
    required double reservedBottom,
  }) {
    final sheet = Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        // Nearby remains a peek above the persistent mobile navigation rather
        // than being partially covered by it at short heights.
        padding: EdgeInsets.only(bottom: reservedBottom),
        child: NotificationListener<DraggableScrollableNotification>(
          onNotification: (notification) {
            _handleSheetExtentNotification(notification.extent);
            return false;
          },
          child: DraggableScrollableSheet(
            controller: _sheetController,
            // The collapsed sheet is deliberately compact; its outer padding
            // keeps the peek fully above the persistent navigation bar.
            initialChildSize: _nearbySheetMinExtent,
            minChildSize: _nearbySheetMinExtent,
            maxChildSize: _nearbySheetMax,
            snap: true,
            snapSizes: _nearbySheetSnapSizes,
            builder: (context, scrollController) {
              final base = userLocation ?? cameraCenter;
              return _buildPassiveMapChrome(
                measurementKey: _nearbyPeekKey,
                isOccluded: (plan) => plan.nearbyOccluded,
                child: ValueListenableBuilder<MapMarkerRead>(
                    valueListenable: markerRead,
                    builder: (context, markerRead, _) => KubusNearbyArtPanel(
                          controller: nearbyArtController,
                          layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
                          artworks: nearArtworks(artworks),
                          allArtworks: context.read<ArtworkProvider>().artworks,
                          markers: nearMarkers,
                          programmeVenues: nearVenues,
                          countKnown: settledNearbyCount != null &&
                              markerRead != MapMarkerRead.overview &&
                              markerRead != MapMarkerRead.noLocation,
                          displayCount: settledNearbyCount,
                          resultsLoading: !programmeReadHasSettled ||
                              programmeReadInFlight ||
                              markerRead == MapMarkerRead.reading,
                          filterState: filterState,
                          searchQuery: mapSearchController.state.query,
                          basePosition: base,
                          markerRead: markerRead,
                          location: locationProblem,
                          onRetry: () => unawaited(retryNearby()),
                          viewportScope: filterState.scope ==
                              KubusMapScope.currentViewport,
                          radiusKm: effectiveRadiusKm,
                          titleKey: _tutorialNearbyTitleKey,
                          headerMeasurementKey: _nearbySheetHeaderKey,
                          expandedHeaderKey: _nearbyExpandedHeaderKey,
                          firstRowKey: _nearbyFirstRowKey,
                          collapsedHeight: _nearbySheetMinHeight,
                          discoveryProgress: discoveryProgress,
                          onRadiusTap: _openMarkerRadiusDialog,
                          onExpand: () {
                            if (!_sheetController.isAttached) return;
                            if (_sheetController.size >
                                _nearbySheetBlockingOnThreshold) {
                              _closeTemporarySurface(MapContextSurface.nearby);
                              unawaited(
                                  _collapseNearbySheetForSurfaceTransition());
                              return;
                            }
                            _openTemporarySurface(
                              MapContextSurface.nearby,
                              collapseNearby: false,
                            );
                            unawaited(
                                _moveNearbySheet(_nearbySheetMiddleExtent));
                          },
                          scrollController: scrollController,
                          onInteractingChanged: _setSheetInteracting,
                        )),
              );
            },
          ),
        ),
      ),
    );
    return NotificationListener<SizeChangedLayoutNotification>(
      // Keeps this subtree's element across context-surface transitions so the
      // sheet is never re-inflated underneath _sheetController. The key belongs
      // on the outermost widget, the one the Stack holds. See
      // [_nearbySheetKey].
      key: _nearbySheetKey,
      onNotification: (_) {
        final viewportSize = _pendingNearbyViewportSize;
        if (viewportSize != null) {
          _scheduleNearbySheetGeometryMeasurement(
            viewportSize: viewportSize,
            reservedBottom: _pendingNearbyReservedBottom,
          );
        }
        return false;
      },
      child: sheet,
    );
  }

  @override
  String markerQueryFiltersKey() {
    final query = mapSearchController.state.query.trim().toLowerCase();
    return '${filterState.queryFingerprint}|query=$query';
  }

  @override
  Iterable<String> get extraVisibleMarkerIds => <String>[
        for (final marker in artMarkers)
          if (marker.id.startsWith(kSearchTemporaryMarkerPrefix)) marker.id,
      ];

  @override
  Future<void> reloadAfterServerReturns() => loadMarkers(force: true);

  List<Artwork> _filterArtworks(
    List<Artwork> artworks, {
    LatLng? basePosition,
  }) {
    return MapArtworkFiltering.filter(
      artworks: artworks,
      markers: artMarkers,
      context: KubusMapFilterContext(
        state: filterState,
        query: mapSearchController.state.query,
        basePosition: basePosition,
      ),
    );
  }
}

// (Marker clustering and icon pre-registration helpers moved to
// `lib/widgets/map/kubus_map_marker_rendering.dart`.)
