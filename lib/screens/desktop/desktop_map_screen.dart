import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/shared/map_marker_read.dart';
import '../../features/map/shared/marker_signer_ready.dart';
import '../../providers/themeprovider.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/attestation_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/walking_navigation_provider.dart';
import '../../providers/tile_providers.dart';
import '../../providers/profile_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../models/artwork.dart';
import '../../models/art_marker.dart';
import '../../models/pending_action_intent.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/map_marker_subject.dart';
import '../../config/config.dart';
import '../../core/app_route_observer.dart';
import '../../core/public_entry_navigation.dart';
import '../../services/account_identity.dart';
import '../../services/large_canvas_hold.dart';
import '../../services/map_attribution_helper.dart';
import '../../services/map_style_service.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/map_data_controller.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../widgets/public_entity_takeover_ready.dart';
import '../../widgets/creator/creator_poap_section.dart'
    show localizedPoapRarityLabel;
import '../../widgets/common/kubus_arrival.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../services/public_fallback_service.dart';
import '../../services/ar_service.dart';
import '../../services/walking_location_service.dart';
import '../../services/walking_navigation_diagnostics.dart';
import '../../utils/keyboard_activation_tracker.dart';
import '../../utils/map_destination_actions.dart';
import '../../utils/map_marker_subject_loader.dart';
import '../../utils/map_performance_debug.dart';
import '../../utils/poap_eligibility.dart';
import '../../utils/map_viewport_utils.dart';
import '../../utils/map_coordinate_rules.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../../widgets/map/map_desktop_chrome.dart';
import '../../widgets/map/map_holiday_snow.dart';
import '../../widgets/map/map_world_chrome.dart';
import '../../features/map/detail/work_category_label.dart';
import '../../widgets/map_marker_style_config.dart';
import '../../widgets/artwork_creator_byline.dart';
import '../../widgets/art_map_view.dart';
import '../../widgets/map_marker_dialog.dart';
import '../../widgets/map/panels/kubus_create_marker_panel.dart';
import '../../widgets/map/panels/kubus_marker_form_content.dart'
    show MarkerFormLeave;
import '../../widgets/map_overlay_blocker.dart';
import '../../widgets/map/navigation/kubus_walking_navigation_panel.dart';
import '../../widgets/map/navigation/kubus_walking_navigation_binding.dart';
import '../../utils/app_animations.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/navigation/kubus_island.dart';
import 'desktop_shell.dart';
import 'art/desktop_artwork_detail_screen.dart';
import '../events/event_detail_screen.dart';
import '../events/exhibition_detail_screen.dart';
import '../../features/map/controller/map_view_preferences_controller.dart';
import '../../features/map/map_view_mode_prefs.dart';
import '../../features/map/shared/map_screen_constants.dart';
import '../../features/map/shared/map_initial_viewport.dart';
import '../../features/map/shared/map_recenter_controller.dart';
import '../../features/map/shared/map_recenter_feedback.dart';
import '../../features/map/navigation/map_shell_request.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../features/map/navigation/walking_navigation_map_coordinator.dart';
import '../../features/map/shared/map_artwork_filtering.dart';
import '../../features/map/shared/map_marker_filtering.dart';
import '../../features/map/shared/map_spatial_framing.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../features/map/shared/map_marker_overlay_actions.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../../features/map/shared/map_overlay_sizing.dart';
import '../../widgets/map/map_result_rows.dart';
import '../../features/map/map_layers_manager.dart';
import '../../features/map/map_overlay_stack.dart';
import '../../widgets/map/marker_selection_detail.dart';
import '../../widgets/map/gang_tip_overlay.dart';
import '../../features/map/controller/kubus_map_controller.dart';
import '../../features/map/controller/kubus_map_marker_creation_coordinator.dart';
import '../../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../../features/map/controller/map_target_coordinator.dart';
import '../../features/map/shared/map_marker_lod.dart';
import '../../features/map/shared/marker_overlay_card_metrics.dart';
import '../../features/map/tutorial/map_tutorial_coordinator.dart';
import '../../utils/design_tokens.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/kubus_map_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_distance_format.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/tutorial/interactive_tutorial_overlay.dart';
import '../../widgets/tutorial/tutorial_overlay_scope.dart';
import '../../widgets/map/filters/kubus_map_constraint_strip.dart';
import '../../widgets/map/filters/kubus_map_filter_content.dart';
import '../../widgets/map/discovery/kubus_discovery_path_card.dart'
    show KubusDiscoveryExpansionDirection;
import '../../widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import '../../widgets/map/kubus_map_glass_surface.dart';

import '../../features/map/detail/marker_info_detail_presentation.dart';
import '../../widgets/map/panels/marker_info_detail_view.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_map_controls.dart';
import '../../widgets/common/marker_attribution_section.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_date_format.dart';
import '../../widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart'
    as overlay_wrapper;
import '../../widgets/detail/artwork_engagement_sections.dart';
import '../../widgets/detail/detail_shell_primitives.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../widgets/search/kubus_search_config.dart';
import '../../widgets/search/kubus_search_controller.dart';
import '../../widgets/search/kubus_search_result.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/detail/record_when.dart';
import '../../widgets/map/map_record_drawing.dart';
import '../../widgets/map/panels/kubus_detail_panel.dart';
import '../../features/map/nearby/nearby_art_controller.dart';
import '../../features/map/nearby/nearby_results.dart';
import '../../features/map/nearby/public_programme_flag_tracker.dart';
import '../../features/map/nearby/public_programme_viewport_loader.dart';
import '../../widgets/map/nearby/kubus_nearby_art_panel.dart';
import '../map_core/map_marker_interaction_controller.dart';
import '../map_core/marker_visual_sync_coordinator.dart';
import '../map_core/map_camera_controller.dart';
import '../map_core/map_data_coordinator.dart';
import '../map_core/map_ui_state_coordinator.dart';
import '../map_core/map_marker_render_coordinator.dart';
import '../../providers/task_provider.dart';
import '../../widgets/map/kubus_activation_prompt_card.dart';
import '../map_core/map_screen_base.dart';
import '../map_core/map_screen_reads.dart';
import '../map_core/map_screen_targets.dart';
import '../map_core/map_screen_tutorial.dart';

/// Desktop map screen with Google Maps-style presentation
/// Features side panel for artwork details and filters
enum _MarkerOverlayMode { anchored, centered }

enum _RightSidebarContent { nearby, createMarker }

enum _MarkerSocketScope { inScope, outOfScope, unknown }

/// What the left panel renders when a marker has no canonical linked entity.
///
/// Carries whatever partial subject data was already hydrated so the generic
/// marker-detail panel can still prefer canonical values where they exist.
@immutable
class _MarkerInfoPanelSelection {
  const _MarkerInfoPanelSelection({
    required this.marker,
    this.artwork,
    this.event,
    this.exhibition,
  });

  final ArtMarker marker;
  final Artwork? artwork;
  final KubusEvent? event;
  final Exhibition? exhibition;
}

@visibleForTesting
DateTime? desktopMapArtworkCreatedAt(Artwork artwork) =>
    artwork.hasCreatedAt ? artwork.createdAt : null;

class DesktopMapScreen extends MapScreenWidget implements KubusIslandAware {
  const DesktopMapScreen({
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
  State<DesktopMapScreen> createState() => _DesktopMapScreenState();
}

class _DesktopMapScreenState extends State<DesktopMapScreen>
    with
        WidgetsBindingObserver,
        TickerProviderStateMixin,
        RouteAware,
        MapShellReceiver<DesktopMapScreen>,
        MapScreenBase<DesktopMapScreen>,
        MapScreenReads<DesktopMapScreen>,
        MapScreenTargets<DesktopMapScreen>,
        MapScreenTutorial<DesktopMapScreen> {
  late AnimationController _panelController;

  Artwork? _selectedArtwork;
  Exhibition? _selectedExhibition;
  KubusEvent? _selectedEvent;

  /// Generic marker information docked into the left detail panel when a
  /// marker has no canonical linked entity to open.
  _MarkerInfoPanelSelection? _selectedMarkerInfo;
  _MarkerOverlayMode _markerOverlayMode = _MarkerOverlayMode.anchored;
  bool _markerStackPagerSyncing = false;
  int _lastMarkerOverlayNudgeSelectionToken = -1;
  bool _isClaimingSelectedExhibitionPoap = false;

  @override
  List<Artwork> filteredNearbyArtworks(List<Artwork> artworks) =>
      _getFilteredArtworks(
        artworks,
        basePositionOverride: nearbyBasePosition,
      );
  final GlobalKey _tutorialSearchKey = GlobalKey();
  final GlobalKey _tutorialSearchPanelKey = GlobalKey();
  final GlobalKey _tutorialFilterChipsKey = GlobalKey();
  final GlobalKey _tutorialFiltersButtonKey = GlobalKey();
  final GlobalKey _tutorialNearbyButtonKey = GlobalKey();
  LatLng? _pendingMarkerLocation;
  bool _mapReady = false;
  @override
  double cameraZoom = 13.0;
  int _lastCameraZoomBucket = MapViewportUtils.zoomBucket(13.0);

  @override
  void askForLocation() =>
      unawaited(_refreshUserLocation(requestPermission: true));
  MarkerSubjectLoader get _subjectLoader => MarkerSubjectLoader(context);
  @override
  late final MapRecenterController recenter = MapRecenterController(
    acquire: ({required bool requestPermission}) =>
        _acquireUserFix(requestPermission: requestPermission),
    isFollowing: () => autoFollow,
    setFollowing: (value) {
      kubusMapController.setAutoFollow(value);
      safeSetState(() => autoFollow = value);
    },
    moveCamera: (target) =>
        unawaited(_moveCamera(target, math.max(cameraZoom, 15))),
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
        onRetry: _recenterOnUser,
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
    beforeCenter: () {
      if (!mounted) return;
      if (_isNearbyPanelOpen ||
          mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.nearby ||
          mapUiStateCoordinator.value.suspendedSurface ==
              MapContextSurface.nearby) {
        _closeNearbyArtPanel();
      }
      kubusMapController.dismissSelection();
    },
  );
  _RightSidebarContent? _rightSidebarContent;
  bool get _showFiltersPanel =>
      mapUiStateCoordinator.value.contextSurface == MapContextSurface.filters;
  bool get _isDiscoveryExpanded =>
      mapUiStateCoordinator.value.contextSurface == MapContextSurface.discovery;
  bool get _isNearbyPanelOpen =>
      _rightSidebarContent == _RightSidebarContent.nearby &&
      mapContextKeepsNearbyRailMounted(mapUiStateCoordinator.value);

  bool get _isCreateMarkerPanelOpen =>
      mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.createMarker &&
      _rightSidebarContent == _RightSidebarContent.createMarker;
  bool get _isRightSidebarOpen =>
      _isNearbyPanelOpen || _isCreateMarkerPanelOpen;
  bool _pendingInitialNearbyPanelOpen = false;
  int _nearbyPanelAutoloadAttempts = 0;
  bool _nearbyPanelAutoloadScheduled = false;
  static const int _maxNearbyPanelAutoloadAttempts = 8;
  LatLng? _nearbySidebarAnchor;
  // Create-marker sidebar state
  MarkerSubjectData? _createMarkerSubjectData;
  Set<MarkerSubjectType>? _createMarkerAllowedTypes;
  MarkerSubjectType? _createMarkerInitialType;
  LatLng? _createMarkerPosition;
  final Distance _distance = const Distance();
  StreamSubscription<ArtMarker>? _markerStreamSub;
  StreamSubscription<String>? _markerDeletedSub;
  late final WalkingNavigationLocationCoordinator _walkingLocationCoordinator;
  bool _shellVisible = true;
  bool Function()? _createMarkerAccountStillCurrent;
  int _markerOpenSurfaceRevision = -1;
  bool _walkingSessionStartScheduled = false;
  static const String _pendingSourceId = MapScreenConstants.pendingSourceId;
  final FocusNode _mapSearchFocusNode = FocusNode(
    debugLabel: 'desktop_map_search',
  );
  @override
  bool get sortClustersBySizeDesc => false;
  @override
  String get debugLabel => 'DesktopMapScreen';

  bool get _hasLeftDetailPanel =>
      mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.markerDetails &&
      (_selectedArtwork != null ||
          _selectedExhibition != null ||
          _selectedEvent != null ||
          _selectedMarkerInfo != null);

  bool get _isLeftPanelVisible => _hasLeftDetailPanel || _showFiltersPanel;

  String _selectedSort = 'distance';
  final ArtworkCommentsPanelController _mapCommentsPanelController =
      ArtworkCommentsPanelController();

  void _dismissMapContext() {
    mapUiStateCoordinator.dismissToMap();
    kubusMapController.dismissSelection();
    safeSetState(() {
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
      _pendingMarkerLocation = null;
      _rightSidebarContent = null;
      _nearbySidebarAnchor = null;
    });
  }

  @override
  void receiveMapRequest(MapShellRequest request) {
    // The map keeps a place being added while another one is open: a request
    // for the map asks before it takes that away.
    if (_markerFormLeave.isOpen) {
      unawaited(_leaveMarkerForm().then((left) {
        if (left && mounted) receiveMapRequest(request);
      }));
      return;
    }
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
    _pendingInitialNearbyPanelOpen = false;
    mapSearchController.dismissOverlay();
    DesktopShellScope.of(context)?.closeFunctionsPanel();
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
      unawaited(_moveCamera(center, target.minZoom));
    }
    if (walking != null) {
      _walkingSessionStartScheduled = true;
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
    unawaited(_refreshUserLocation(requestPermission: true));
  }

  void _releaseWalking() {
    final navigation = walkingNavigationProvider;
    unawaited(_walkingLocationCoordinator.stop());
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
        if (_isNearbyPanelOpen) safeSetState(() {});
      },
      onLoaded: (venues) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        setProgrammeVenues(venues);
        programmeFlagsTracker.update(venues);
        refreshNearbyCountSnapshotIfSettled();
        if (_isNearbyPanelOpen) safeSetState(() {});
      },
      onFailure: (error) {
        programmeReadInFlight = false;
        programmeReadHasSettled = true;
        AppConfig.debugPrint(
          'DesktopMapScreen: nearby programme read failed: $error',
        );
        programmeFlagsTracker.recordFailure();
        // The works and places that were read are counted all the same.
        refreshNearbyCountSnapshotIfSettled();
        if (_isNearbyPanelOpen) safeSetState(() {});
      },
    );
    final fallbackService = PublicFallbackService();
    lastObservedIpfsFallbackMode = fallbackService.isIpfsFallbackMode;
    fallbackService.addListener(handlePublicFallbackModeChanged);
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      compassSubscription = FlutterCompass.events?.listen((event) {
        if (!mounted || !pollingEnabled) return;
        final heading = KubusMapSourceSyncHelpers.reliableHeading(
          event.heading,
          event.accuracy,
        );
        headingExpiryTimer?.cancel();
        if (heading != null) {
          headingExpiryTimer = Timer(const Duration(seconds: 10), () {
            deviceHeading = null;
            unawaited(syncUserLocation());
          });
        }
        if (heading == deviceHeading) return;
        deviceHeading = heading;
        unawaited(syncUserLocation());
      });
    }
    KeyboardActivationTracker.install();
    cameraCenter =
        widget.initialCenter ?? MapInitialViewport.europe.initialCenter;
    cameraZoom = widget.initialZoom ?? MapInitialViewport.europe.initialZoom;
    walkingLocationApi =
        widget.walkingLocationApi ?? GeolocatorWalkingLocationService.shared;
    _walkingLocationCoordinator = WalkingNavigationLocationCoordinator(
      walkingLocationApi,
    );
    WidgetsBinding.instance.addObserver(this);

    // Guest-first funnel parity with the mobile map: record that a guest reached
    // the desktop map (campaign attribution is attached by the telemetry layer).
    unawaited(trackGuestMapEntry());

    // Shared UI state mirror (selection/tutorial/etc). Not yet used by the UI;
    // this is a no-behavior-change bridge for incremental refactors.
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
      seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
    );

    mapSearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        limit: 8,
        showOverlayOnFocus: false,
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
        layers: MapScreenConstants.desktopLayerIds,
      ),
      debugTracing: kDebugMode && MapPerformanceDebug.isEnabled,
      tapConfig: KubusMapTapConfig(
        clusterTapZoomDelta: 2.0,
        clusterGridLevelForZoom: MapScreenConstants.clusterGridLevelForZoom,
      ),
      distance: _distance,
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
        final creating = mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.createMarker;
        if (creating && state.selectedMarker != null) {
          // A place found late, after somebody began adding one, does not take
          // their form.
          scheduleMicrotask(() {
            if (mounted) kubusMapController.dismissSelection();
          });
          return;
        }
        sessionMemory?.rememberSelection(state.selectedMarker);
        final prevSelection = mapUiStateCoordinator.value.markerSelection;
        final prevToken = prevSelection.selectionToken;
        final tokenChanged = state.selectionToken != prevToken;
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
        if (tokenChanged) {
          perf.recordSetState('markerSelection');
          // The nearby rail is not part of the marker context: it owns the
          // right gutter and survives a marker tap, keeping both its list
          // scroll offset and the anchor its distances are measured from.
          final keepNearbyRail =
              _rightSidebarContent == _RightSidebarContent.nearby || creating;
          safeSetState(() {
            _selectedArtwork = null;
            _selectedExhibition = null;
            _selectedEvent = null;
            _selectedMarkerInfo = null;
            _pendingMarkerLocation = null;
            if (!keepNearbyRail) {
              _rightSidebarContent = null;
              _nearbySidebarAnchor = null;
            }
          });
        }

        mapUiStateCoordinator.setMarkerSelection(
          selectionToken: state.selectionToken,
          selectedMarkerId: state.selectedMarkerId,
          selectedMarker: state.selectedMarker,
          stackedMarkers: state.stackedMarkers,
          stackIndex: state.stackIndex,
          selectedAt: state.selectedAt,
        );

        final marker = state.selectedMarker;
        syncPublicMarkerUrlClaim(state.selectedMarkerId);
        if (marker != null) {
          linkedSubjectCoordinator.selectionChanged(marker);
          // Run selection-only side effects once per selection token.
          if (tokenChanged) {
            maybeRecordPresenceVisitForMarker(marker);
            final stackToPrefetch =
                nextStack.isNotEmpty ? nextStack : <ArtMarker>[marker];
            unawaited(_prefetchStackArtworkData(stackToPrefetch));
          } else if (stackChanged) {
            unawaited(_prefetchStackArtworkData(nextStack));
          }
          // Keep the active overlay card hydrated even when paging within an
          // existing stack selection, where the selection token does not change.
          unawaited(_ensureLinkedArtworkLoaded(marker));

          final userLocation = this.userLocation;
          if (userLocation != null) {
            context.read<AttendanceProvider>().updateProximity(
                  markerId: marker.id,
                  lat: userLocation.latitude,
                  lng: userLocation.longitude,
                  distanceMeters:
                      _calculateDistance(userLocation, marker.position),
                  activationRadiusMeters: marker.activationRadius,
                  requiresProximity: marker.requiresProximity,
                  accuracyMeters: userLocationAccuracyMeters,
                  timestampMs: userLocationTimestampMs,
                  markerPosition: marker.position,
                );
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncMarkerStackPager();
        });
        mapTargetCoordinator.selectionChanged(state.selectedMarkerId);
        // Last: closing the search refreshes the markers, which may select
        // again. Published earlier, that newer selection would be overwritten.
        if (tokenChanged) mapSearchController.dismissOverlay();
      },
      onUserMarkerInteraction: mapEngagement.markerOpened,
      onBackgroundTap: () {
        if (!mounted) return;
        perf.recordSetState('backgroundTap');
        mapSearchController.dismissOverlay();
        if (mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.createMarker) {
          return;
        }
        _dismissMapContext();
      },
      onRequestMarkerLayerStyleUpdate: () {
        renderCoordinator.requestStyleUpdate(force: true);
      },
      onRequestMarkerDataSync: () {
        requestMarkerVisualSync();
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
        return _moveCamera(position, zoom);
      },
      awaitCameraArrival: kubusMapController.awaitCameraArrival,
      selectMarker: handleMarkerTap,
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
    selectedMarkerAnchorNotifier = kubusMapController.selectedMarkerAnchor;
    kubusMapController.setMarkerTypeVisibility(markerLayerVisibility);
    kubusMapController.setMarkers(artMarkers);

    mapCameraController = MapCameraController(
      mapController: kubusMapController,
      isReady: () => mounted && _mapReady && mapController != null,
    );

    mapDataCoordinator = MapDataCoordinator(
      pollingEnabled: () => pollingEnabled,
      mapReady: () =>
          mounted && _mapReady && mapController != null && styleInitialized,
      scope: () => filterState.scope,
      cameraCenter: () => cameraCenter,
      cameraZoom: () => cameraZoom,
      hasMarkers: () => artMarkers.isNotEmpty,
      lastFetchCenter: () => lastMarkerFetchCenter,
      lastFetchTime: () => lastMarkerFetchTime,
      loadedViewportBounds: () => loadedViewportBounds,
      loadedViewportZoomBucket: () => loadedViewportZoomBucket,
      distance: _distance,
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

    nearbyArtController = NearbyArtController(
      map: KubusNearbyArtMapDelegate(kubusMapController),
      distance: _distance,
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
      screenName: 'DesktopMapScreen',
      markerLayerId: MapScreenConstants.markerLayerId,
      pulseLayerId: MapScreenConstants.markerPulseLayerId,
      cubeLayerId: MapScreenConstants.cubeLayerId,
      cubeIconLayerId: MapScreenConstants.cubeIconLayerId,
      isMounted: () => mounted,
      isStyleInitialized: () => styleInitialized,
      isStyleInitInProgress: () => styleInitializationInProgress,
      isCameraMoving: () => kubusMapController.cameraIsMoving,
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
    _panelController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    ambientMarkerController = AnimationController(
      duration: MapMarkerStyleConfig.badgeBobPeriod,
      vsync: this,
    )..addListener(renderCoordinator.handleAnimationTick);
    perf.controllerCreated('selection_pop');
    perf.controllerCreated('panel');
    perf.controllerCreated('marker_ambient');
    perf.logEvent('initState');

    autoFollow = widget.autoFollow;
    if (walkingIntent != null &&
        AppConfig.isFeatureEnabled('mapWalkingNavigation')) {
      isometricViewEnabled = true;
    }
    MapAttributionHelper.setDesktopMapEnabled(true);
    MapAttributionHelper.setDesktopMapAttributionBottomPx(
      MapScreenConstants.desktopAttributionBottomPx,
    );

    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    final isWidgetTest = bindingName.contains('TestWidgetsFlutterBinding') ||
        bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    if (isWidgetTest) {
      return;
    }

    _markerStreamSub = mapMarkerService.onMarkerCreated.listen(
      _handleMarkerCreated,
    );
    _markerDeletedSub = mapMarkerService.onMarkerDeleted.listen(
      handleMarkerDeleted,
    );
    perf.subscriptionStarted('marker_socket_created');
    perf.subscriptionStarted('marker_socket_deleted');

    unawaited(mapViewPreferencesController.restore());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Style readiness owns the first bounds request, after the viewport is
      // measurable and its marker source can be synchronized.
      unawaited(loadMarkersForCurrentView(force: true));

      // Only animate camera to user location when we're not deep-linking to a target.
      // When initialCenter is provided (e.g. "Open on Map"), keep the camera focused on that target.
      if (walkingIntent == null) {
        unawaited(_refreshUserLocation().whenComplete(() async {
          openingLocationPending = false;
          if (mounted &&
              styleInitialized &&
              autoFollow &&
              userLocation == null) {
            await _applyInitialLocaleViewportAndLoad();
          }
        }));
      }
      _prefetchMarkerSubjects();

      // Desktop UX: show the nearby list in the functions sidebar (right panel)
      // instead of rendering a "nearby" card overlay on the map.
      _scheduleInitialNearbyArtPanelOpen();

      scheduleMapTutorialStartIfEligible(reason: 'initial-layout');
    });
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
      // Standalone desktop maps can be mounted without the pending-action owner.
    }
    resolveInitialLocaleViewport();
    final initial = walkingIntent;
    if (initial != null && !_walkingSessionStartScheduled) {
      _walkingSessionStartScheduled = true;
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

    // Shell pages share a Navigator route. A covered map also has to
    // pause polling, location, programme work and its URL claim.
    _shellVisible = TickerMode.valuesOf(context).enabled;
    _claimPanelStep();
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

    final overlayController = TutorialOverlayScope.maybeOf(context);
    if (tutorialOverlayController != overlayController) {
      debugMapTutorialBindingLog('scope changed; unbinding previous driver');
      deactivateRootTutorialOwner(reason: 'desktop-map-scope-changed');
      tutorialOverlayController = overlayController;
    }
    syncRootTutorialBinding();
    syncPublicMarkerUrlClaim(kubusMapController.selectedMarkerId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(resumeOpenMapEntry());
    });
  }

  @override
  String get tutorialOwnerRoute => 'desktop-explore-map';

  @override
  String get tutorialReasonPrefix => 'desktop-map';

  @override
  String get tutorialHiddenReason => 'desktop-map-route-invisible';

  /// Somebody who has already opened a panel, a card or a search is not
  /// interrupted: the first tour waits until the map is free.
  @override
  bool get somethingIsOpen =>
      mapUiStateCoordinator.value.contextSurface != MapContextSurface.none ||
      mapSearchController.state.isOverlayVisible;

  void _handleMapViewPreferencesChanged() {
    if (!mounted) return;
    final next = mapViewPreferencesController.value;
    if (isometricViewEnabled == next.isometricViewEnabled) {
      return;
    }
    setState(() {
      isometricViewEnabled =
          walkingIntent != null ? true : next.isometricViewEnabled;
    });
  }

  @override
  Future<void> reloadAfterFilter() => loadMarkersForCurrentView(force: true);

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
        id: 'nearby',
        isAnchorAvailable: () =>
            _tutorialNearbyButtonKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialNearbyButtonKey,
          title: l10n.mapTutorialStepNearbyTitle,
          body: l10n.mapTutorialStepNearbyDesktopBody,
          advanceOnTargetTap: false,
          onTargetTap: _openNearbyArtPanel,
        ),
      ),
      MapTutorialStepBinding(
        id: 'types',
        // The strip stands there without a size until a filter is chosen. The
        // guide then goes on without this step instead of waiting for it.
        isAnchorAvailable: () =>
            mapTutorialTargetRect(_tutorialFilterChipsKey).ready,
        step: TutorialStepDefinition(
          targetKey: _tutorialFilterChipsKey,
          title: l10n.mapTutorialStepTypesTitle,
          body: l10n.mapTutorialStepTypesDesktopBody,
          advanceOnTargetTap: false,
          onTargetTap: _openDesktopFiltersPanel,
        ),
      ),
      MapTutorialStepBinding(
        id: 'filters',
        isAnchorAvailable: () =>
            _tutorialFiltersButtonKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialFiltersButtonKey,
          title: l10n.mapTutorialStepFiltersTitle,
          body: l10n.mapTutorialStepFiltersDesktopBody,
          advanceOnTargetTap: false,
          tooltipAlignToTargetRightEdge: true,
          onTargetTap: () {
            if (!mounted) return;
            _openDesktopFiltersPanel();
          },
        ),
      ),
      MapTutorialStepBinding(
        id: 'search',
        isAnchorAvailable: () => _tutorialSearchKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialSearchKey,
          title: l10n.mapTutorialStepSearchTitle,
          body: l10n.mapTutorialStepSearchBody,
          advanceOnTargetTap: false,
        ),
      ),
    ];

    return bindings;
  }

  void _scheduleInitialNearbyArtPanelOpen() {
    _ensureNearbyPanelAutoloadScheduled();
  }

  void _ensureNearbyPanelAutoloadScheduled() {
    if (!_pendingInitialNearbyPanelOpen || _isNearbyPanelOpen) return;
    if (_nearbyPanelAutoloadScheduled) return;
    if (_nearbyPanelAutoloadAttempts > _maxNearbyPanelAutoloadAttempts) {
      _nearbyPanelAutoloadAttempts = 0;
    }
    _nearbyPanelAutoloadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearbyPanelAutoloadScheduled = false;
      if (!mounted) return;
      _tryOpenInitialNearbyArtPanel();
    });
  }

  void _tryOpenInitialNearbyArtPanel() {
    if (!_pendingInitialNearbyPanelOpen) return;
    if (_isNearbyPanelOpen) {
      _pendingInitialNearbyPanelOpen = false;
      return;
    }

    _pendingInitialNearbyPanelOpen = false;
    _openNearbyArtPanel();
  }

  void _openNearbyArtPanel() {
    final accepted = mapUiStateCoordinator.openSurface(
      MapContextSurface.nearby,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (!accepted && !_isNearbyPanelOpen) return;
    unawaited(loadProgrammeVenuesForViewport());
    final anchor = userLocation ?? cameraCenter;

    safeSetState(() {
      _rightSidebarContent = _RightSidebarContent.nearby;
      _nearbySidebarAnchor = anchor;
      // Clear any lingering create-marker state.
      _createMarkerSubjectData = null;
      _createMarkerAllowedTypes = null;
      _createMarkerInitialType = null;
      _createMarkerPosition = null;
    });
    // The nearby panel is always rendered as a local glass overlay inside
    // the map Stack (see build → AnimatedPositioned). We no longer push it
    // into the DesktopShell's functions sidebar so the map stays full width.
  }

  @override
  void handleCameraIdle() {
    if (!mounted) return;
    // This comes first because it needs no platform view: it measures the
    // viewport itself once its wait is over.
    scheduleProgrammeVenueLoad();
    if (mapController == null) return;
    final world = isMapWorld(kubusMapController.camera.zoom);
    if (world || wasWorld) {
      safeSetState(() => wasWorld = world);
    }
    final wasProgrammatic = kubusMapController.programmaticCameraMove;
    if (wasProgrammatic) mapEngagement.resetBaseline();
    kubusMapController.handleCameraIdle(
      fromProgrammaticMove: wasProgrammatic,
    );
    markerSyncEngine.resumeDetails();
    if (kubusMapController.hasCameraFrame) {
      sessionMemory?.rememberCamera(
        kubusMapController.camera.center,
        kubusMapController.camera.zoom,
      );
    }
    if (styleInitialized) {
      queueMarkerVisualRefreshForZoom(cameraZoom);
      // Close-level covers are chosen from what the settled viewport
      // holds, so a pan that ends at cover scale re-plans
      // (and prefetches) them once.
      if (KubusMarkerLod.plansCoversAt(
        cameraZoom,
        hasSelection: kubusMapController.selectedMarkerId != null,
      )) {
        requestMarkerVisualSync();
      }
      unawaited(renderCoordinator.updateRenderMode());
    }
    if (_isNearbyPanelOpen && userLocation == null) {
      final nextAnchor = cameraCenter;
      final currentAnchor = _nearbySidebarAnchor;
      final anchorChanged = currentAnchor == null ||
          (currentAnchor.latitude - nextAnchor.latitude).abs() > 0.000001 ||
          (currentAnchor.longitude - nextAnchor.longitude).abs() > 0.000001;
      if (anchorChanged) {
        safeSetState(() => _nearbySidebarAnchor = nextAnchor);
      }
    }
    queueMarkerRefresh(fromGesture: false);
  }

  @override
  bool get nearbyListShown => _isNearbyPanelOpen;

  /// Opens the nearby panel as a user would. For tests.
  @visibleForTesting
  void debugOpenNearbyPanelForTest() {
    _openNearbyArtPanel();
  }

  @visibleForTesting
  void debugCloseNearbyPanelForTest() => _closeNearbyArtPanel();

  @visibleForTesting
  bool get debugTutorialShownForTest => mapTutorialCoordinator.visible;

  void _closeNearbyArtPanel() {
    if (mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.nearby) {
      if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
        mapUiStateCoordinator.closeSurface(MapContextSurface.nearby);
      }
    } else if (mapUiStateCoordinator.value.suspendedSurface ==
        MapContextSurface.nearby) {
      // The rail is visible while a marker card suspends it; closing it here
      // must also drop the restore point so it does not spring back when the
      // marker card is dismissed.
      mapUiStateCoordinator.clearSuspendedSurface();
    }
    safeSetState(() {
      _rightSidebarContent = null;
      _nearbySidebarAnchor = null;
    });
    // Close the shell panel too in case it was still open from a previous
    // session (defensive).
    DesktopShellScope.of(context)?.closeFunctionsPanel();
  }

  /// Whether a panel without an address of its own stands open over the map.
  /// A selected marker has one, so it is not such a step.
  @override
  bool get panelIsOpen =>
      _shellVisible &&
      switch (mapUiStateCoordinator.value.contextSurface) {
        MapContextSurface.searchResults ||
        MapContextSurface.filters ||
        MapContextSurface.nearby ||
        MapContextSurface.discovery ||
        MapContextSurface.createMarker =>
          true,
        _ => false,
      };

  void _claimPanelStep() {
    panelStep ??= PublicEntryNavigation.instance.claimBackStep(
      ModalRoute.of(context),
      () => mounted && panelIsOpen,
      takesBack: () =>
          mounted &&
          _shellVisible &&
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
        _closeDesktopFiltersPanel();
      case MapContextSurface.nearby:
        _closeNearbyArtPanel();
      case MapContextSurface.markerPreview:
        // Back undoes the marker tap, so drop the selection and hand control
        // back to whatever the tap suspended (typically the nearby rail)
        // instead of wiping every surface with `dismissToMap`.
        kubusMapController.dismissSelection();
        mapUiStateCoordinator.dismissMarkerSelection();
        mapUiStateCoordinator.restoreSuspendedSurface();
      case MapContextSurface.markerDetails:
        mapUiStateCoordinator.backFromMarkerDetails();
        safeSetState(() {
          _selectedArtwork = null;
          _selectedExhibition = null;
          _selectedEvent = null;
          _selectedMarkerInfo = null;
        });
      case MapContextSurface.createMarker:
        unawaited(_leaveMarkerForm());
      case MapContextSurface.discovery:
        if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
          mapUiStateCoordinator.closeSurface(MapContextSurface.discovery);
        }
    }
    return true;
  }

  @override
  bool get countsSafeSetStates => false;

  /// Somebody is adding a place: a search that answers late opens nothing.
  bool get _addingPlace =>
      !mounted ||
      mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.createMarker;

  void _handleMapTargetTerminal(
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

  void _handleMapReady() {
    if (!mounted) return;
    setState(() => _mapReady = true);
    mapTargetCoordinator.setMapControllerReady(true);
    mapTargetCoordinator.setStyleReady(styleInitialized);
    mapCameraController.flushQueuedIfReady();
  }

  Future<void> _applyInitialLocaleViewportAndLoad() async {
    await applyInitialLocaleViewportIfNeeded();
    if (mounted) await loadMarkersForCurrentView(force: true);
  }

  @override
  bool get mapTabShown => true;

  @override
  bool get shellShowsScreen => _shellVisible;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only `resumed` is foreground: on the web a hidden browser tab reports
    // `hidden`, which must stop the polling as `paused` and `inactive` do.
    isAppForeground = state == AppLifecycleState.resumed;
    _handleActiveStateChanged();
    // Timers do not run while the app is suspended: what the clock did to the
    // programme flags in the meantime is applied now.
    if (state == AppLifecycleState.resumed) refreshProgrammeAfterResume();
    super.didChangeAppLifecycleState(state);
  }

  @override
  void setRouteVisible(bool isVisible) {
    isVisible = isVisible && _shellVisible;
    if (isRouteVisible == isVisible) return;
    if (!isVisible) {
      forgetRefusedMapEntry();
      deactivateRootTutorialOwner(reason: 'desktop-map-route-hidden');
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
      _resumePolling();
      resumeProgramme();
    } else {
      _pausePolling();
      suspendProgramme();
    }
    renderCoordinator.updateAmbientTicker();
  }

  void _pausePolling() {
    userLocationAnimator.pause();
    compassSubscription?.pause();
    headingExpiryTimer?.cancel();
    deviceHeading = null;
    mapDataCoordinator.cancelPending();
    mapSearchController.dismissOverlay();

    final createdSub = _markerStreamSub;
    if (createdSub != null) {
      try {
        createdSub.pause();
      } catch (_) {
        // The socket may already be cancelled while the route is leaving.
      }
      perf.subscriptionStopped('marker_socket_created');
    }
    final deletedSub = _markerDeletedSub;
    if (deletedSub != null) {
      try {
        deletedSub.pause();
      } catch (_) {
        // The socket may already be cancelled while the route is leaving.
      }
      perf.subscriptionStopped('marker_socket_deleted');
    }
    try {
      _walkingLocationCoordinator.pause();
    } catch (_) {
      // The walking lease can end while the host is pausing.
    }
  }

  void _resumePolling() {
    if (styleInitialized) unawaited(syncUserLocation());
    if (compassSubscription?.isPaused == true) compassSubscription?.resume();
    final createdSub = _markerStreamSub;
    if (createdSub != null) {
      try {
        createdSub.resume();
      } catch (_) {
        // The socket may already be cancelled while the route is resuming.
      }
      perf.subscriptionStarted('marker_socket_created');
    }
    final deletedSub = _markerDeletedSub;
    if (deletedSub != null) {
      try {
        deletedSub.resume();
      } catch (_) {
        // The socket may already be cancelled while the route is resuming.
      }
      perf.subscriptionStarted('marker_socket_deleted');
    }
    try {
      _walkingLocationCoordinator.resume();
    } catch (_) {
      // The walking lease can end while the host is resuming.
    }
    flushPendingMarkerRefresh();
  }

  void _handleMapCreated(ml.MapLibreMapController controller) {
    KubusMapLifecycleHelpers.handleMapCreated(
      controller: controller,
      kubusMapController: kubusMapController,
      setMapController: (value) => mapController = value,
      setLayersManager: (manager) => layersManager = manager,
      clearManagedState: () {
        registeredMapImages.clear();
        managedLayerIds.clear();
        managedSourceIds.clear();
      },
    );
    styleInitialized = false;
    walkingNavigationMapCoordinator?.resetForMapController();
    mapTargetCoordinator.setMapControllerReady(true);
    mapTargetCoordinator.setStyleReady(false);
    AppConfig.debugPrint(
      'DesktopMapScreen: map created (platform=${defaultTargetPlatform.name}, web=$kIsWeb)',
    );
    perf.logEvent('mapCreated');
  }

  Future<void> _handleMapStyleLoaded(ThemeProvider themeProvider) async {
    final scheme = Theme.of(context).colorScheme;
    await KubusMapStyleInitHelpers.handleStyleLoaded(
      controller: mapController,
      mounted: mounted,
      styleInitializationInProgress: styleInitializationInProgress,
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
        pendingFill: scheme.primary,
        pendingStroke: scheme.surface,
      ),
      debugLabel: 'DesktopMapScreen',
      onBeforeHandleStyleLoaded: () {
        registeredMapImages.clear();
        managedLayerIds.clear();
        managedSourceIds.clear();
      },
      onStyleReady: () async {
        if (styleInitialized) {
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
          await _syncPendingMarker();
          await syncMapMarkers(themeProvider: themeProvider);
          await renderCoordinator.updateRenderMode();
          // Start the ambient dot-pulse / floating-badge bob ticker.
          renderCoordinator.updateAmbientTicker();
          await _applyInitialLocaleViewportAndLoad();
          unawaited(resumeOpenMapEntry());
        }
      },
    );
    if (mounted) {
      mapTargetCoordinator.setStyleReady(styleInitialized);
    }
  }

  @override
  bool get hasLiveLocationFix => true;

  /// The map runs under the upright island; everything standing on its left
  /// edge starts after it.
  double get _islandInset =>
      KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;

  /// The clock row of an installed app on a tablet: the map runs under it, its
  /// controls start below it, on the menu's own lines. Nothing in a browser.
  double get _clockInset => MediaQuery.viewPaddingOf(context).top;

  /// The binding stays mounted for the whole walking intent, because it is
  /// what keeps the map's route line and follow camera in step with the
  /// session. [show] only decides whether the panel is drawn: it gives way
  /// while search, filters or a side panel uses the same place.
  Widget _buildWalkingNavigationOverlay(
    MapDesktopFrame frame, {
    required bool show,
  }) {
    return KubusWalkingNavigationBinding(
      coordinator: walkingCoordinator,
      builder: (context, navigation) {
        if (!show || !navigation.isVisible) return const SizedBox.shrink();
        return Positioned(
          top: MapDesktopFrame.top + _clockInset,
          left: frame.left,
          width: frame.panelWidth,
          bottom: 40,
          child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 620),
                child: KubusWalkingNavigationPanel(
                  desktop: true,
                  navigation: navigation,
                  onEnd: () => _endWalkingNavigation(navigation),
                  onResume: () => resumeWalkingNavigation(navigation),
                  onRetry: () => unawaited(_retryWalkingNavigation(navigation)),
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
        );
      },
    );
  }

  @override
  Future<void> moveMapTo(LatLng target, double zoom, {double? heading}) =>
      _moveCamera(target, zoom);

  /// The whole way at once, in what the panels leave of the map.
  @override
  Future<void> fitWalkingRouteBounds(WalkingRouteBounds bounds) async {
    if (!mounted) return;
    final size =
        kubusMapController.viewportSize() ?? MediaQuery.sizeOf(context);
    final frame = MapDesktopFrame(size.width, _islandInset);
    await mapCameraController.showBox(
      bounds.southWest,
      bounds.northEast,
      viewport: size,
      isometric: isometricViewEnabled,
      // Beside the panel, before the map's buttons, over its credits; 34 more
      // at the top for the marker that stands at the end of the way.
      free: Rect.fromLTRB(
          frame.left + frame.panelWidth + 34,
          MapDesktopFrame.edge + _clockInset + 34,
          size.width - 109 - 13,
          size.height - 89),
    );
  }

  void _endWalkingNavigation(WalkingNavigationProvider navigation) {
    if (!identical(navigation, walkingNavigationProvider)) return;
    _releaseWalking();
    yieldFollowToDeliberateCamera();
    kubusMapController.dismissSelection();
    setState(() {});
    unawaited(applyIsometricCamera(enabled: isometricViewEnabled));
  }

  Future<void> _requestWalkingLocation(
    WalkingNavigationProvider navigation,
  ) async {
    await navigation.retry(lease: walkingNavigationLease);
    if (!mounted) return;
    await _refreshUserLocation(animate: true, requestPermission: true);
  }

  Future<void> _openWalkingAppSettings(
    WalkingNavigationProvider navigation,
  ) async {
    await walkingLocationApi.openAppSettings();
    if (!mounted) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _openWalkingLocationSettings(
    WalkingNavigationProvider navigation,
  ) async {
    await walkingLocationApi.openLocationSettings();
    if (!mounted) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _retryWalkingNavigation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = walkingNavigationLease;
    if (lease == null) return;
    if (!navigation.needsLiveLocation) {
      await navigation.retry(lease: lease);
      return;
    }
    await navigation.retry(lease: lease);
    if (!mounted || !identical(lease, walkingNavigationLease)) return;
    // The acquired fix starts the one route request through updatePosition.
    await _refreshUserLocation(
      animate: true,
      requestPermission: true,
      expectedWalkingLease: lease,
    );
  }

  Future<void> _syncPendingMarker() async {
    await KubusMapSourceSyncHelpers.syncPointSource(
      controller: mapController,
      styleInitialized: styleInitialized,
      managedSourceIds: managedSourceIds,
      sourceId: _pendingSourceId,
      featureId: 'pending',
      position: _pendingMarkerLocation,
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
    );
    if (!mounted) return;
    unawaited(renderCoordinator.updateRenderMode());
  }

  Future<void> _moveCamera(LatLng target, double zoom) async {
    cameraCenter = target;
    cameraZoom = zoom;
    final tilt = desiredPitch();
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    await mapCameraController.animateTo(
      target,
      zoom: zoom,
      rotation: lastBearing,
      tilt: tilt,
      duration: cameraMotion.duration,
    );
  }

  void _handleMarkerOverlayLayoutResolved(
    MapMarkerSelectionState selection,
    overlay_wrapper.KubusMarkerOverlayResolvedLayout resolvedLayout,
  ) {
    if (!mounted) return;
    if (styleInitializationInProgress || !styleInitialized) return;
    final marker = selection.selectedMarker;
    if (marker == null) return;
    if (selection.selectionToken !=
        kubusMapController.selectionState.selectionToken) {
      return;
    }
    mapTargetCoordinator.acknowledgeOverlay(marker.id);
    final cardRect = Rect.fromLTWH(
      resolvedLayout.cardLeft,
      resolvedLayout.cardTop,
      resolvedLayout.layout.cardWidth,
      resolvedLayout.layout.cardHeight,
    );
    if (cardRect.left.isFinite &&
        cardRect.top.isFinite &&
        cardRect.right.isFinite &&
        cardRect.bottom.isFinite &&
        cardRect.width > 0 &&
        cardRect.height > 0) {
      gangTipCardLayout.value = GangTipOverlayCardLayout(
        selectionToken: selection.selectionToken,
        // The card's lifted cover is part of the card.
        rect: resolvedLayout.anchorPreference ==
                MapMarkerOverlayAnchorPreference.above
            ? cardRect
            : Rect.fromLTRB(
                cardRect.left,
                cardRect.top - MarkerOverlayCardMetrics.coverLift,
                cardRect.right,
                cardRect.bottom,
              ),
        blockedRects: <Rect>[
          Rect.fromLTWH(0, 0, resolvedLayout.mediaQuery.size.width, 88),
        ],
      );
    }
    if (_lastMarkerOverlayNudgeSelectionToken == selection.selectionToken) {
      return;
    }
    if (_clearCoveredMarker(marker, selection, resolvedLayout)) return;

    final anchor = resolvedLayout.layout.anchor;
    if (anchor == null) return;
    final viewportSize =
        kubusMapController.viewportSize() ?? resolvedLayout.viewportSize;
    if (!viewportSize.width.isFinite || !viewportSize.height.isFinite) return;

    final media = resolvedLayout.mediaQuery;
    if (media.disableAnimations ||
        media.accessibleNavigation ||
        autoFollow ||
        resolvedLayout.anchorLayout?.side == MapMarkerOverlayAnchorSide.right ||
        resolvedLayout.anchorLayout?.side == MapMarkerOverlayAnchorSide.left) {
      _lastMarkerOverlayNudgeSelectionToken = selection.selectionToken;
      return;
    }
    final plan = planSelectedMarkerOverlayViewport(
      viewportSize: viewportSize,
      markerAnchor: anchor,
      cardSize: Size(
        resolvedLayout.layout.cardWidth,
        resolvedLayout.layout.cardHeight,
      ),
      safeInsets: EdgeInsets.only(
        top: media.padding.top,
        bottom: MapOverlaySizing.bottomSafeInset(media),
      ),
      markerOffset: resolvedLayout.markerOffset,
      topChromePx: KubusSpacing.md,
      bottomChromePx: MapOverlaySizing.defaultVerticalPadding,
    );

    _lastMarkerOverlayNudgeSelectionToken = selection.selectionToken;
    if (!plan.needsNudge) return;

    unawaited(
      mapCameraController
          .animateTo(
        marker.position,
        zoom: cameraZoom,
        rotation: lastBearing,
        tilt: desiredPitch(),
        duration: KubusMapMotion.fromMediaQuery(
          animationTheme: context.animationTheme,
          mediaQuery: media,
        ).overlayReposition.duration,
        compositionYOffsetPx:
            anchor.dy + plan.compositionYOffsetPx - viewportSize.height / 2,
        queueIfNotReady: false,
      )
          .then((_) {
        if (!mounted) return;
        kubusMapController.queueOverlayAnchorRefresh(force: true);
      }),
    );
  }

  /// A card with no room beside or above its marker must not stay on top of it:
  /// the marker moves below the card. With reduced motion it jumps.
  bool _clearCoveredMarker(
    ArtMarker marker,
    MapMarkerSelectionState selection,
    overlay_wrapper.KubusMarkerOverlayResolvedLayout resolvedLayout,
  ) {
    final anchor = resolvedLayout.layout.anchor;
    final layout = resolvedLayout.anchorLayout;
    if (anchor == null || layout == null || autoFollow) return false;
    final viewport =
        kubusMapController.viewportSize() ?? resolvedLayout.viewportSize;
    final nudge = mapMarkerCardClearanceNudge(
      layout: layout,
      markerAnchor: anchor,
      bottomLimit: viewport.height - resolvedLayout.bottomPadding,
      extent: markerExtent(marker),
    );
    if (nudge < 1) return false;
    _lastMarkerOverlayNudgeSelectionToken = selection.selectionToken;
    final motion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: resolvedLayout.mediaQuery,
    ).overlayReposition;
    unawaited(
      mapCameraController
          .animateTo(
        marker.position,
        zoom: cameraZoom,
        rotation: lastBearing,
        tilt: desiredPitch(),
        duration: motion.duration,
        compositionYOffsetPx: anchor.dy + nudge - viewport.height / 2,
        queueIfNotReady: false,
      )
          .then((_) {
        if (mounted) {
          kubusMapController.queueOverlayAnchorRefresh(force: true);
        }
      }),
    );
    return true;
  }

  @override
  void deactivate() {
    deactivateRootTutorialOwner(reason: 'desktop-map-deactivate');
    // Detach early (top-down) so listeners are removed before the MapLibre
    // plugin disposes the controller during child disposal.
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
    programmeViewportLoader.dispose();
    programmeFlagsTracker.dispose();
    PublicFallbackService().removeListener(handlePublicFallbackModeChanged);
    PublicEntryNavigation.instance.release(publicMarkerUrlClaim);
    PublicEntryNavigation.instance.releaseBackStep(panelStep);
    publicMarkerUrlClaim = null;
    publicMarkerUrlClaimId = null;
    recenter.dispose();
    userLocationAnimator.dispose();
    compassSubscription?.cancel();
    headingExpiryTimer?.cancel();
    if (walkingIntent != null) {
      walkingNavigationProvider?.stopOwned(walkingNavigationLease);
    }
    markerSyncEngine.dispose();
    gangTipCardLayout.dispose();
    _mapSearchFocusNode.dispose();
    MapAttributionHelper.setDesktopMapEnabled(false);
    unsubscribeRouteObserver(source: 'dispose');
    // Avoid leaving Explore-side panels open when navigating away.
    try {
      DesktopShellScope.of(context)?.closeFunctionsPanel();
    } catch (_) {
      // Embedded maps can be mounted without the desktop shell owner.
    }

    mapController = null;
    deactivateDetachedMapController = null;
    layersManager = null;
    styleInitialized = false;
    registeredMapImages.clear();
    managedLayerIds.clear();
    managedSourceIds.clear();
    animationController.dispose();
    perf.controllerDisposed('selection_pop');
    ambientMarkerController.dispose();
    perf.controllerDisposed('marker_ambient');
    _panelController.dispose();
    perf.controllerDisposed('panel');
    radiusChangeDebouncer.dispose();
    mapViewPreferencesController.removeListener(
      _handleMapViewPreferencesChanged,
    );
    mapViewPreferencesController.dispose();
    deactivateRootTutorialOwner(reason: 'desktop-map-dispose');
    tutorialOverlayController = null;
    mapTutorialCoordinator.dispose();
    final markerStreamSub = _markerStreamSub;
    _markerStreamSub = null;
    if (markerStreamSub != null) {
      perf.subscriptionStopped('marker_socket_created');
      unawaited(
        markerStreamSub.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final markerDeletedSub = _markerDeletedSub;
    _markerDeletedSub = null;
    if (markerDeletedSub != null) {
      perf.subscriptionStopped('marker_socket_deleted');
      unawaited(
        markerDeletedSub.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    unawaited(_walkingLocationCoordinator.stop());
    walkingNavigationMapCoordinator?.dispose();
    mapSearchController.removeListener(_handleMapSearchControllerChanged);
    mapSearchController.dispose();
    markerStackPageController.dispose();
    mapCameraController.dispose();
    markerVisualSyncCoordinator.dispose();
    mapDataCoordinator.dispose();
    mapUiStateCoordinator.state.removeListener(tellOpenPanel);
    mapUiStateCoordinator.dispose();
    mapTargetCoordinator.dispose();
    LargeCanvasHold.holders.removeListener(_handleLargeCanvasHold);
    linkedSubjectCoordinator.dispose();
    kubusMapController.dispose();
    mapBackdropHostController.dispose();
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
  Widget build(BuildContext context) {
    perf.recordBuild();
    _ensureNearbyPanelAutoloadScheduled();
    assert(renderCoordinator.assertMarkerModeInvariant());
    assert(renderCoordinator.assertRenderModeInvariant());
    final themeProvider = Provider.of<ThemeProvider>(context);
    maybeScheduleThemeResync(themeProvider);
    final animationTheme = context.animationTheme;
    final selectedEventId = _selectedEvent?.id;
    final selectedEventExhibitionsCount = context.select<EventsProvider, int>(
      (provider) => selectedEventId == null
          ? 0
          : provider.exhibitionsForEvent(selectedEventId).length,
    );
    final l10n = AppLocalizations.of(context)!;
    final tutorialBindings = buildMapTutorialStepBindings(l10n);
    scheduleMapTutorialConfigure(reason: 'build', bindings: tutorialBindings);
    scheduleMapTutorialStartIfEligible(reason: 'build');
    // Strict real-blur policy so the host mounts even on a narrow desktop
    // window (allowCompactWeb would disable it below 700px).
    final backdropDecision = resolveKubusMapBlurDecision(
      context,
      policy: KubusMapBlurPolicy.forceRealBlur,
      overMapPlatformView: true,
    );
    // Mount the region-sync host for BOTH platform-backed strategies: the web
    // DOM/CSS host and the native iOS Liquid Glass host (wide iPads land in
    // this desktop layout) share the same region tracking + sync widget.
    final platformBackdropHostEnabled = backdropDecision.enabled &&
        (backdropDecision.strategy ==
                KubusMapBackdropStrategy.platformViewBackdropHost ||
            backdropDecision.strategy ==
                KubusMapBackdropStrategy.nativeBackdropHost);

    return ValueListenableBuilder<MapUiStateSnapshot>(
      valueListenable: mapUiStateCoordinator.state,
      builder: (context, uiState, _) {
        // Context panels remain local overlays so the map retains its full
        // canvas. Their visibility is projected only from the coordinator.
        final search =
            uiState.contextSurface == MapContextSurface.searchResults;
        final route = walkingIntent != null &&
            !search &&
            !_showFiltersPanel &&
            !_hasLeftDetailPanel &&
            !_isRightSidebarOpen;
        final showMarkerPreview =
            uiState.contextSurface == MapContextSurface.markerPreview;
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final mapMotion = KubusMapMotion.fromMediaQuery(
          animationTheme: animationTheme,
          mediaQuery: MediaQuery.of(context),
        );
        final frame = MapDesktopFrame(viewportWidth, _islandInset);
        final contextPanelWidth = frame.panelWidth;
        final leftBusy =
            search || route || _isNearbyPanelOpen || _isLeftPanelVisible;
        final showDiscoveryChrome = mapContextAllowsDiscoveryChrome(
          uiState.contextSurface,
        );
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape):
                _handleMapContextBack,
          },
          child: PopScope(
            // A retained marker card must not consume Back on the venue
            // page that currently owns the shell's local history entry.
            canPop: !_shellVisible ||
                uiState.contextSurface == MapContextSurface.none,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _shellVisible) _handleMapContextBack();
            },
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: KubusMapBackdropScope(
                controller: mapBackdropHostController,
                child: Stack(
                  children: [
                    // Map layer
                    KeyedSubtree(
                      key: tutorialMapKey,
                      child: _buildMapLayer(themeProvider),
                    ),
                    if (kIsWeb) const Positioned.fill(child: MapHolidaySnow()),

                    if (uiState.contextSurface == MapContextSurface.none &&
                        !route)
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

                    _buildSearchOverlayScaffold(frame, search),
                    if (search)
                      Positioned(
                          left: frame.left,
                          top: MapDesktopFrame.top + _clockInset,
                          width: contextPanelWidth,
                          bottom: math.max(
                              40, MediaQuery.sizeOf(context).height - 783),
                          child: MapSearchSheet(
                              results: mapSearchController.state.results,
                              loading: mapSearchController.state.isFetching,
                              onRetry: mapSearchController.state.failed
                                  ? () => mapSearchController.retry(context)
                                  : null,
                              desktop: true,
                              location: userLocation,
                              onDismiss: mapSearchController.dismissOverlay,
                              select: (result) =>
                                  unawaited(_handleSearchResultTap(result)))),

                    // Left side panel (artwork/exhibition details or filters)
                    AnimatedPositioned(
                      duration: mapMotion.panelEnter.duration,
                      curve: mapMotion.panelEnter.curve,
                      left: _isLeftPanelVisible
                          ? frame.left
                          : -(contextPanelWidth +
                              KubusMapMetrics.desktopChromeInset),
                      top: MapDesktopFrame.top + _clockInset,
                      bottom: 40,
                      width: contextPanelWidth,
                      child: MapOverlayBlocker(
                        child: _buildLeftPanelChild(
                          themeProvider,
                          animationTheme,
                          selectedEventExhibitionsCount:
                              selectedEventExhibitionsCount,
                        ),
                      ),
                    ),

                    if (_isCreateMarkerPanelOpen ||
                        (_isNearbyPanelOpen &&
                            !search &&
                            !_isLeftPanelVisible &&
                            (!showMarkerPreview ||
                                frame.fitsSelection(viewportWidth))))
                      Positioned(
                        left: _isCreateMarkerPanelOpen
                            ? math.max(0, frame.left - 19)
                            : frame.left,
                        right: _isCreateMarkerPanelOpen ? 0 : null,
                        top: _isCreateMarkerPanelOpen
                            ? 0
                            : MapDesktopFrame.top + _clockInset,
                        bottom: _isCreateMarkerPanelOpen ? 0 : 40,
                        width:
                            _isCreateMarkerPanelOpen ? null : contextPanelWidth,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Consumer<ArtworkProvider>(
                            builder: (context, artworkProvider, _) {
                              return _buildRightSidebarContent(
                                themeProvider,
                                artworkProvider,
                              );
                            },
                          ),
                        ),
                      ),

                    Consumer<ArtworkProvider>(
                      builder: (context, artworkProvider, _) {
                        return _buildMarkerOverlayLayer(
                          themeProvider: themeProvider,
                          artworkProvider: artworkProvider,
                          selection: uiState.markerSelection,
                          isVisible: showMarkerPreview,
                        );
                      },
                    ),

                    if (walkingIntent != null)
                      _buildWalkingNavigationOverlay(frame, show: route),
                    if (!_isCreateMarkerPanelOpen && !showMarkerPreview)
                      ValueListenableBuilder<MapMarkerRead>(
                          valueListenable: markerRead,
                          builder: (context, read, _) {
                            // The open list and the filters say it themselves.
                            final failed = read == MapMarkerRead.failed &&
                                !_isNearbyPanelOpen &&
                                !_showFiltersPanel;
                            return Positioned(
                                left: frame.left +
                                    (leftBusy ? contextPanelWidth + 21 : 0),
                                bottom: failed
                                    ? MapDesktopFrame.edge
                                    : KubusMapMetrics.desktopChromeInset +
                                        KubusHeaderMetrics.actionHitArea +
                                        KubusSpacing.sm,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Blocked like the other chrome over
                                      // the platform view.
                                      if (viewportWidth > 980)
                                        const MapOverlayBlocker(
                                            child: SizedBox(
                                                width: 360,
                                                child:
                                                    KubusActivationPromptCard(
                                                        maxWidth: 360))),
                                      if (failed) ...[
                                        const SizedBox(height: 21),
                                        MapDesktopReadFailed(
                                            retry: () =>
                                                unawaited(retryNearby())),
                                      ],
                                    ]));
                          }),
                    if (showDiscoveryChrome && !showMarkerPreview)
                      Positioned(
                          bottom: 95,
                          // Open, the path is as tall as what the tools leave
                          // free at 900. On a lower window, or with larger
                          // text, it opens beside them.
                          right: _isCreateMarkerPanelOpen
                              ? contextPanelWidth + 40
                              : _isDiscoveryExpanded &&
                                      (MediaQuery.sizeOf(context).height -
                                                  _clockInset <
                                              900 ||
                                          MediaQuery.textScalerOf(context)
                                                  .scale(10) >
                                              10)
                                  ? 40 + 48 + 21
                                  : 40,
                          width: 324,
                          child: Consumer<TaskProvider>(
                              builder: (context, provider, _) => provider
                                      .getActiveTaskProgress()
                                      .isEmpty
                                  ? const SizedBox.shrink()
                                  : MapOverlayBlocker(
                                      child: _buildDiscoveryCard(provider)))),
                    if (!_isCreateMarkerPanelOpen)
                      Positioned(
                          right: 40,
                          top: MapDesktopFrame.edge + _clockInset,
                          child: MapOverlayBlocker(
                              child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxHeight: math.max(
                                          48,
                                          _mapHeight -
                                              (_toolsFillTheEdge ? 42 : 142))),
                                  child: SingleChildScrollView(
                                      clipBehavior: Clip.none,
                                      child:
                                          _buildMapControls(themeProvider))))),
                    if (!_isCreateMarkerPanelOpen)
                      Positioned(
                          right: _toolsFillTheEdge ? 40 + 48 + 21 : 40,
                          bottom: _toolsFillTheEdge ? 21 : 40,
                          child: MapDesktopCredit(
                              open: () => unawaited(
                                  showKubusMapAttributionDialog(context)))),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// A holder may say so while a frame is building, so the answer waits.
  void _handleLargeCanvasHold() {
    scheduleMicrotask(() {
      if (!mounted || mapViewMounted != LargeCanvasHold.held) return;
      if (mapViewMounted &&
          KubusMapLifecycleHelpers.detachMapController(
                controller: mapController,
                kubusMapController: kubusMapController,
                setMapController: (controller) => mapController = controller,
                setLayersManager: (manager) => layersManager = manager,
              ) !=
              null) {
        mapTargetCoordinator.setMapControllerReady(false);
        styleInitialized = false;
        styleInitializationInProgress = false;
        styleEpoch = kubusMapController.styleEpoch;
      }
      setState(() => mapViewMounted = !mapViewMounted);
    });
  }

  Widget _buildMapLayer(ThemeProvider themeProvider) {
    if (!mapViewMounted) return const SizedBox.expand();
    // The nearby art panel is rendered as a local overlay in the map's Stack
    // (not via DesktopShell functions panel), so it auto-updates through the
    // normal build cycle. No explicit sync needed here.
    final isDark = themeProvider.isDarkMode;
    final tileProviders = context.read<TileProviders?>();
    final styleAsset = tileProviders?.mapStyleAsset(isDarkMode: isDark) ??
        MapStyleService.primaryStyleRef(isDarkMode: isDark);

    final map = MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: KeyedSubtree(
        key: mapViewKey,
        child: ArtMapView(
          initialCenter: cameraCenter,
          initialZoom: cameraZoom,
          initialTilt: lastPitch,
          initialBearing: lastBearing,
          minZoom: 3.0,
          maxZoom: MapSpatialFraming.maxZoom,
          zoomLimits: kubusMapController.zoomLimits,
          isDarkMode: isDark,
          styleAsset: styleAsset,
          hasOwnCredits: true,
          webResizeRecoveryToken: webResizeRecoveryToken,
          onMapCreated: _handleMapCreated,
          onStyleReloading: () {
            styleInitialized = false;
            kubusMapController.markStyleReloading();
          },
          onStyleLoaded: () {
            AppConfig.debugPrint(
              'DesktopMapScreen: onStyleLoadedCallback (dark=$isDark, style="$styleAsset")',
            );
            unawaited(
              _handleMapStyleLoaded(
                themeProvider,
              ).then((_) => _handleMapReady()),
            );
          },
          onCameraMove: (position) {
            if (mapController == null) return;
            markerSyncEngine.pauseDetails();
            kubusMapController.handleCameraMove(position);
            if (!kubusMapController.programmaticCameraMove) {
              mapEngagement.cameraGesture(
                latitude: position.target.latitude,
                longitude: position.target.longitude,
                zoom: position.zoom,
              );
            }

            final previousZoom = cameraZoom;
            final nextBearing = position.bearing;
            cameraCenter = LatLng(
              position.target.latitude,
              position.target.longitude,
            );
            cameraZoom = position.zoom;
            lastBearing = nextBearing;
            lastPitch = position.tilt;

            final zoomChanged = (position.zoom - previousZoom).abs() > 0.001;
            if (styleInitialized && zoomChanged) {
              queueMarkerVisualRefreshForZoom(position.zoom);
            }

            final shouldShowCubes = renderCoordinator.is3DModeActive;
            if (shouldShowCubes != renderCoordinator.cubeLayerVisible) {
              unawaited(renderCoordinator.updateRenderMode());
            }

            final bucket = MapViewportUtils.zoomBucket(position.zoom);
            final bucketChanged = bucket != _lastCameraZoomBucket;
            final now = DateTime.now();
            final shouldSyncCubes = isometricViewEnabled &&
                now.difference(lastCameraUpdateTime) >
                    MapScreenConstants.cameraUpdateThrottle;
            if (bucketChanged || shouldSyncCubes) {
              lastCameraUpdateTime = now;
              _lastCameraZoomBucket = bucket;
            }
          },
          onCameraIdle: handleCameraIdle,
          onMapClick: (dynamic point, _) {
            if (_isCreateMarkerPanelOpen) return;
            unawaited(markerInteractionController.handleMapClick(point));
          },
          onMapLongClick: (_, point) {
            if (!AppConfig.markerWritesEnabled) return;
            if (_isCreateMarkerPanelOpen) {
              setState(() {
                _pendingMarkerLocation = point;
                _createMarkerPosition = point;
              });
              unawaited(_syncPendingMarker());
              return;
            }
            kubusMapController.dismissSelection();
            setState(() {
              _pendingMarkerLocation = point;
            });
            unawaited(_syncPendingMarker());
            startMarkerCreationFlow(position: point);
          },
        ),
      ),
    );

    return map;
  }

  /// The "center on me" control: a deliberate request, see
  /// [MapRecenterController].
  void _recenterOnUser() {
    unawaited(
      recenter.recenterOnUser(
        knownPosition: userLocation,
        knownAccuracyMeters: userLocationAccuracyMeters,
        knownTimestampMs: userLocationTimestampMs,
      ),
    );
  }

  /// Refreshes the live fix and, when asked or following, moves the camera.
  /// A result overtaken by a newer deliberate request or navigation updates the
  /// location but never moves the camera.
  Future<void> _refreshUserLocation({
    bool animate = false,
    bool requestPermission = false,
    WalkingNavigationSessionLease? expectedWalkingLease,
  }) async {
    final revision = recenter.revision;
    final lease = expectedWalkingLease ?? walkingNavigationLease;
    if (!identical(lease, walkingNavigationLease)) return;
    final result = await _acquireUserFix(
      requestPermission: requestPermission,
      expectedWalkingLease: lease,
      hasExpectedWalkingLease: true,
    );
    if (!identical(lease, walkingNavigationLease)) return;
    final fix = result.fix;
    if (!mounted || !result.isAvailable || fix == null) return;
    if (revision != recenter.revision || recenter.hasPendingRequest) return;
    // With a way found the walk moves the camera itself: the whole way first,
    // then the walker. This fix would throw the way out of the view again.
    if (walkingIntent != null &&
        (walkingNavigationProvider?.hasActiveRoute ?? false)) {
      return;
    }
    final zoom = MapInitialViewport.followZoom(
      following: autoFollow,
      deliberate: animate,
      zoom: cameraZoom,
    );
    if (zoom != null) {
      _moveCamera(fix.position, zoom);
    }
  }

  /// Acquires one live fix and applies it to the map's location state. It never
  /// moves the camera; callers decide that.
  Future<WalkingLocationAccessResult> _acquireUserFix({
    required bool requestPermission,
    WalkingNavigationSessionLease? expectedWalkingLease,
    bool hasExpectedWalkingLease = false,
  }) async {
    final navigation = walkingNavigationProvider;
    final lease =
        hasExpectedWalkingLease ? expectedWalkingLease : walkingNavigationLease;
    if (!identical(lease, walkingNavigationLease)) {
      return const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.liveLocationUnavailable,
      );
    }
    if (requestPermission && navigation?.isVisible == true) {
      navigation!.beginLocationRequest(lease: lease);
    }
    if (requestPermission && mounted) {
      locationFailure = null;
      publishMarkerRead();
    }
    final result = await walkingLocationApi.acquireLiveFix(
      requestPermission: requestPermission,
    );
    if (!mounted || !identical(lease, walkingNavigationLease)) return result;
    final fix = result.fix;
    if (!result.isAvailable || fix == null) {
      if (navigation?.isVisible == true) {
        navigation!.reportLocationAccess(
          result.status,
          lease: lease,
        );
      }
      locationFailure = result.status;
      publishMarkerRead();
      return result;
    }
    final current = fix.position;
    if (!mounted) return result;
    setState(() {
      userLocation = current;
      userLocationAccuracyMeters = fix.accuracyMeters;
      userLocationTimestampMs = fix.timestamp.millisecondsSinceEpoch;
      // The route overview owns the camera until Resume; see the mobile
      // screen for the same rule.
      if (autoFollow &&
          !(walkingNavigationMapCoordinator?.isRouteOverviewActive ?? false)) {
        cameraCenter = current;
      }
    });
    locationFailure = null;
    publishMarkerRead();
    unawaited(syncUserLocation());
    final walkingNavigation = navigation;
    if (walkingNavigation != null && walkingNavigation.isVisible) {
      await walkingNavigation.updatePosition(
        current,
        accuracyMeters: fix.accuracyMeters,
        lease: lease,
      );
      if (!mounted) return result;
      _startWalkingPositionStream();
    }
    WalkingNavigationDiagnostics.record('live_fix_acquired');
    // Records of another view are replaced now, however near it was read.
    mapDataCoordinator.refreshNearMeForLocation(current, force: viewListStale);

    final selectedMarker = kubusMapController.selectedMarkerData;
    if (selectedMarker != null) {
      context.read<AttendanceProvider>().updateProximity(
            markerId: selectedMarker.id,
            lat: current.latitude,
            lng: current.longitude,
            distanceMeters:
                _calculateDistance(current, selectedMarker.position),
            activationRadiusMeters: selectedMarker.activationRadius,
            requiresProximity: selectedMarker.requiresProximity,
            accuracyMeters: userLocationAccuracyMeters,
            timestampMs: userLocationTimestampMs,
            markerPosition: selectedMarker.position,
          );
    }
    return result;
  }

  void _startWalkingPositionStream() {
    if (_walkingLocationCoordinator.isRunning || walkingIntent == null) {
      return;
    }
    _walkingLocationCoordinator.start(
      onPosition: (fix) {
        if (!mounted) return;
        final current = fix.position;
        setState(() {
          userLocation = current;
          userLocationAccuracyMeters = fix.accuracyMeters;
          userLocationTimestampMs = fix.timestamp.millisecondsSinceEpoch;
        });
        unawaited(syncUserLocation());
        mapDataCoordinator.refreshNearMeForLocation(current);
        final navigation = walkingNavigationProvider;
        if (navigation != null && navigation.isVisible) {
          unawaited(
            navigation.updatePosition(
              current,
              accuracyMeters: fix.accuracyMeters,
              lease: walkingNavigationLease,
            ),
          );
        }
      },
      onError: (error) {
        AppConfig.debugPrint(
          'DesktopMapScreen: walking location stream failed: $error',
        );
        if (mounted) {
          setState(() => userLocation = null);
        }
        walkingNavigationProvider?.reportLocationUnavailable(
          lease: walkingNavigationLease,
        );
      },
    );
  }

  Widget _buildSearchOverlayScaffold(MapDesktopFrame frame, bool search) =>
      KeyedSubtree(
          key: _tutorialSearchPanelKey,
          child: MapDesktopHeader(
              frame: frame,
              controller: mapSearchController,
              focus: _mapSearchFocusNode,
              onSubmitted: _handleSearchSubmit,
              fieldKey: _tutorialSearchKey,
              filterKey: _tutorialFiltersButtonKey,
              filters: filterState.activeFilterCount,
              open: _showFiltersPanel,
              toggle: () {
                _mapSearchFocusNode.unfocus();
                if (_showFiltersPanel) {
                  _closeDesktopFiltersPanel();
                } else {
                  _openDesktopFiltersPanel();
                }
              },
              strip: _showFiltersPanel || search
                  ? null
                  : KubusMapConstraintStripBinding(
                      key: _tutorialFilterChipsKey,
                      searchController: mapSearchController,
                      filters: filterState,
                      hasLocation: userLocation != null,
                      onFiltersChanged: handleFilterStateChanged)));

  Widget _buildLeftPanelChild(
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme, {
    required int selectedEventExhibitionsCount,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final showDetails = mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.markerDetails;
    if (showDetails && _selectedExhibition != null) {
      return Semantics(
        label: l10n.commonDetails,
        container: true,
        child: Builder(
          builder: (panel) =>
              _buildExhibitionDetailPanel(panel, themeProvider, animationTheme),
        ),
      );
    }
    if (showDetails && _selectedEvent != null) {
      return Semantics(
        label: l10n.commonDetails,
        container: true,
        child: _buildEventDetailPanel(
          themeProvider,
          animationTheme,
          exhibitionsCount: selectedEventExhibitionsCount,
        ),
      );
    }
    if (showDetails && _selectedArtwork != null) {
      return Semantics(
        label: l10n.commonDetails,
        container: true,
        // The panel may be redrawn without its page, so it listens for itself.
        child: Builder(
          builder: (panel) =>
              _buildArtworkDetailPanel(panel, themeProvider, animationTheme),
        ),
      );
    }
    if (showDetails && _selectedMarkerInfo != null) {
      return Semantics(
        label: l10n.commonDetails,
        container: true,
        child: _buildMarkerInfoDetailPanel(themeProvider),
      );
    }

    final panelMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).panelEnter;
    return AnimatedSwitcher(
      duration: panelMotion.duration,
      switchInCurve: panelMotion.curve,
      switchOutCurve: panelMotion.curve,
      child: _showFiltersPanel
          ? KeyedSubtree(
              key: const ValueKey<String>('desktop_filter_panel_open'),
              child: _buildFiltersPanel(),
            )
          : const SizedBox.shrink(
              key: ValueKey<String>('desktop_filter_panel_closed'),
            ),
    );
  }

  void _closeDesktopMarkerDetails() {
    mapUiStateCoordinator.closeMarkerDetails();
    kubusMapController.dismissSelection();
    safeSetState(() {
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
  }

  void _openDesktopFiltersPanel() {
    mapSearchController.dismissOverlay();
    final accepted = mapUiStateCoordinator.openSurface(
      MapContextSurface.filters,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (!accepted && !_showFiltersPanel) return;
  }

  void _closeDesktopFiltersPanel() {
    if (!_showFiltersPanel) return;
    if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
      mapUiStateCoordinator.closeSurface(MapContextSurface.filters);
    }
  }

  Widget _buildArtworkDetailPanel(
    BuildContext panel,
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme,
  ) {
    // Guard against null to prevent race condition between check and access.
    final selectedArtwork = _selectedArtwork;
    if (selectedArtwork == null) {
      return const SizedBox.shrink();
    }
    final hydrated = panel
        .select<ArtworkProvider, ({Artwork? artwork, String? ownerWallet})>(
            (provider) {
      final work = provider.getArtworkById(selectedArtwork.id);
      return (artwork: work, ownerWallet: work?.walletAddress);
    });
    // Get the latest artwork from provider to ensure like/save states are updated
    final artwork = hydrated.artwork ?? selectedArtwork;
    final artworkCreatedAt = desktopMapArtworkCreatedAt(artwork);
    final artworkProvider = context.read<ArtworkProvider>();
    final savedItemsProvider = context.read<SavedItemsProvider>();
    final selectedMarker = kubusMapController.selectedMarkerData;
    // The kind in the reader's words; a work of no known kind has no such
    // fact (R59/10).
    final workKind = localizedArtworkWorkCategory(
        l10n: AppLocalizations.of(context)!,
        artwork: artwork,
        marker: selectedMarker);
    final categoryLabel = workKind == null ||
            workKind.trim().isEmpty ||
            workKind == 'General' ||
            workKind == AppLocalizations.of(context)!.commonArtwork
        ? null
        : shortMapKind(AppLocalizations.of(context)!, workKind);
    final l10n = AppLocalizations.of(context)!;
    final isSignedIn = panel.select<ProfileProvider, bool>(
      (provider) => provider.isSignedIn,
    );
    final coverUrl = ArtworkMediaResolver.resolveCover(
      artwork: artwork,
      metadata: selectedMarker?.metadata ?? artwork.metadata,
    );
    final distanceLabel = _formatDistanceToArtwork(artwork);
    final isSaved = savedItemsProvider.isArtworkSaved(artwork.id);

    return KubusDetailPanel(
      kind: DetailPanelKind.artwork,
      margin: const EdgeInsets.only(left: 24),
      header: ArrivalTarget(
        child: DetailHeader(
          imageUrl: coverUrl,
          imageVersion: KubusCachedImage.versionTokenFromDate(
            artwork.mediaVersionDate,
          ),
          height: 248,
          closeTooltip: l10n.commonClose,
          onClose: _closeDesktopMarkerDetails,
          fallback: MapRecordDrawing(
            type: ArtMarkerType.artwork,
            recordId: artwork.id,
          ),
        ),
      ),
      sections: [
        MapDetailContent(
          kindColor: selectedMarker == null
              ? KubusFamilyColors.of(context).artMember
              : resolveArtMarkerColor(selectedMarker, themeProvider),
          kind: [
            l10n.commonArtwork,
            if (artwork.arEnabled) l10n.mapArReadyChipLabel,
          ].join(' · '),
          title: artwork.title,
          byline: ArtworkCreatorByline(
            artwork: artwork,
            style: KubusFamilyType.of(context).body,
            maxLines: 2,
          ),
          facts: [
            if (distanceLabel != null) (KubusGlyph.locate, distanceLabel),
            if (categoryLabel != null) (KubusGlyph.tag, categoryLabel),
            if (artworkCreatedAt != null)
              (
                KubusGlyph.time,
                _formatPanelDates(artworkCreatedAt.toLocal(), null)!
              ),
            if (artwork.reportedViewsCount != null)
              (KubusGlyph.eye, artwork.viewsCount.toString()),
            if (artwork.reportedDiscoveryCount != null)
              (
                KubusGlyph.compass,
                l10n.desktopMapDiscoveriesCount(artwork.discoveryCount)
              ),
          ],
          primaryLabel: l10n.commonViewDetails,
          onPrimary: () {
            unawaited(
              openArtwork(
                context,
                artwork.id,
                source: 'desktop_map',
                attendanceMarkerId: artwork.arMarkerId,
              ),
            );
          },
          actions: [
            // Directions leads, as before.
            if (MapDestination.isValidCoordinate(artwork.position))
              MarkerInfoDetailAction(
                icon: Icons.directions,
                glyph: KubusGlyph.directions,
                label: '',
                tooltip: l10n.commonGetDirections,
                onTap: () => unawaited(
                  MapDestination(
                    id: artwork.id,
                    title: artwork.title,
                    position: artwork.position,
                  ).showNavigationOptions(context),
                ),
              ),
            if (artwork.arEnabled &&
                AppConfig.isFeatureEnabled('ar') &&
                !kIsWeb)
              MarkerInfoDetailAction(
                icon: Icons.view_in_ar,
                glyph: KubusGlyph.ar,
                label: '',
                tooltip: l10n.commonViewInAr,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final modelUrl = artwork.model3DURL ??
                      (artwork.model3DCID != null
                          ? 'ipfs://${artwork.model3DCID}'
                          : null);
                  if (modelUrl == null) {
                    messenger.showKubusSnackBar(
                      SnackBar(
                        content: Text(l10n.desktopMapNoArAssetToast),
                      ),
                      tone: KubusSnackBarTone.warning,
                      overMap: true,
                    );
                    return;
                  }
                  unawaited(
                    ARService().launchARViewer(
                      modelUrl: modelUrl,
                      title: artwork.title,
                    ),
                  );
                },
              ),
            MarkerInfoDetailAction(
              icon: isSaved ? Icons.bookmark : Icons.bookmark_border,
              glyph: KubusGlyph.bookmark(isSaved),
              label: '',
              tooltip: isSaved ? l10n.commonSavedToast : l10n.commonSave,
              isToggle: true,
              isActive: isSaved,
              onTap: () async {
                final authenticated =
                    await const ContextualAuthGate().ensureAuthenticated(
                  context,
                  actionLabel: l10n.commonSave.toLowerCase(),
                  returnRoute: '/a/${Uri.encodeComponent(artwork.id)}',
                  actionType: PendingActionType.save,
                  targetType: PendingActionTargetType.artwork,
                  targetId: artwork.id,
                  targetLabel: artwork.title,
                  sourceScreen: 'desktop_map_detail',
                );
                if (!authenticated || !context.mounted) return;
                await artworkProvider.toggleArtworkSaved(artwork.id);
              },
            ),
            MarkerInfoDetailAction(
              icon: artwork.isLikedByCurrentUser
                  ? Icons.favorite
                  : Icons.favorite_border,
              glyph: KubusGlyph.heart(artwork.isLikedByCurrentUser),
              label: artwork.reportedLikesCount == null
                  ? ''
                  : artwork.likesCount.toString(),
              tooltip: l10n.commonLikes,
              semanticsLabel: artwork.reportedLikesCount == null
                  ? l10n.commonLikes
                  : '${l10n.commonLikes}, ${artwork.likesCount}',
              isToggle: true,
              isActive: artwork.isLikedByCurrentUser,
              onTap: () async {
                final authenticated =
                    await const ContextualAuthGate().ensureAuthenticated(
                  context,
                  actionLabel: l10n.commonLikes.toLowerCase(),
                  returnRoute: '/a/${Uri.encodeComponent(artwork.id)}',
                  actionType: PendingActionType.like,
                  targetType: PendingActionTargetType.artwork,
                  targetId: artwork.id,
                  targetLabel: artwork.title,
                  sourceScreen: 'desktop_map_detail',
                );
                if (!authenticated || !context.mounted) return;
                await artworkProvider.toggleLike(artwork.id);
              },
            ),
            MarkerInfoDetailAction(
              icon: Icons.comment_outlined,
              glyph: KubusGlyph.comment,
              label: artwork.reportedCommentsCount == null
                  ? ''
                  : artwork.commentsCount.toString(),
              tooltip: l10n.commonComments,
              semanticsLabel: artwork.reportedCommentsCount == null
                  ? l10n.commonComments
                  : '${l10n.commonComments}, ${artwork.commentsCount}',
              onTap: () {
                _mapCommentsPanelController.openAndScrollToTop();
              },
            ),
            if (artwork.isPublic && artwork.isActive)
              MarkerInfoDetailAction(
                icon: Icons.share,
                glyph: KubusGlyph.share,
                label: '',
                tooltip: l10n.commonShare,
                onTap: () {
                  ShareService().showShareSheet(
                    context,
                    target: ShareTarget.artwork(
                      artworkId: artwork.id,
                      title: artwork.title,
                    ),
                    sourceScreen: 'desktop_map',
                  );
                },
              ),
          ],
          description: artwork.description,
          children: [
            MarkerAttributionSection.fromMarkerAndArtwork(
              selectedMarker,
              artwork,
            ),
            _buildArtworkPoapPanel(artwork),
            const SizedBox(height: KubusSpacing.lg),
            if (AppConfig.isFeatureEnabled('collabInvites') && isSignedIn)
              ArtworkCollaboratorsExpandableCard(
                artwork: artwork,
              ),
            ArtworkCommentsExpandableCard(
              artwork: artwork,
              isSignedIn: isSignedIn,
              controller: _mapCommentsPanelController,
              layoutMode: ArtworkCommentsLayoutMode.compact,
              sideGutter: 0,
              compactListConstraints: const BoxConstraints(
                minHeight: 120,
                maxHeight: 280,
              ),
              signInArguments: {
                'redirectRoute': '/artwork',
                'redirectArguments': {'artworkId': artwork.id},
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildArtworkPoapPanel(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final metadataPoap = artwork.metadata?['poap'];
    final poapMeta = metadataPoap is Map
        ? Map<String, dynamic>.from(metadataPoap)
        : const <String, dynamic>{};

    final enabled = artwork.poapEnabled ||
        artwork.poapMode != ArtworkPoapMode.none ||
        poapMeta['enabled'] == true ||
        poapMeta['poapEnabled'] == true ||
        poapMeta['poap_enabled'] == true;
    final eventId = (artwork.poapEventId ??
            poapMeta['eventId'] ??
            poapMeta['poapEventId'] ??
            poapMeta['event_id'])
        ?.toString()
        .trim();
    final claimUrl = (artwork.poapClaimUrl ??
            poapMeta['claimUrl'] ??
            poapMeta['poapClaimUrl'] ??
            poapMeta['claim_url'])
        ?.toString()
        .trim();
    final hasReference = (eventId != null && eventId.isNotEmpty) ||
        (claimUrl != null && claimUrl.isNotEmpty);
    if (!enabled && !hasReference) return const SizedBox.shrink();

    final rewardAmount = artwork.poapRewardAmount ??
        (poapMeta['rewardAmount'] is num
            ? (poapMeta['rewardAmount'] as num).toInt()
            : int.tryParse((poapMeta['poapRewardAmount'] ?? '').toString()));

    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.lg),
      child: PoapDetailCard(
        title: l10n.exhibitionDetailPoapTitle,
        description: (artwork.poapDescription ?? poapMeta['description'])
                    ?.toString()
                    .trim()
                    .isNotEmpty ==
                true
            ? (artwork.poapDescription ?? poapMeta['description']).toString()
            : l10n.exhibitionDetailPoapDescription,
        code: eventId,
        iconUrl: artwork.poapImageUrl ?? poapMeta['imageUrl']?.toString(),
        rewardLabel:
            AppConfig.web3Enabled && rewardAmount != null && rewardAmount > 0
                ? l10n.recentActivityKub8AmountDescription(rewardAmount)
                : null,
        stateLabel: l10n.exhibitionDetailPoapNotClaimedStatus,
        eligibilityLabel: l10n.exhibitionDetailPoapEligibilityVisitRequired,
        isClaimed: false,
        canClaim: false,
        claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
        claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
      ),
    );
  }

  Widget _buildExhibitionDetailPanel(
    BuildContext panel,
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme,
  ) {
    // Guard against null to prevent race condition between check and access.
    final exhibition = _selectedExhibition;
    if (exhibition == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final exhibitionAccent = KubusColorRoles.of(context).exhibition;

    final dateRange =
        _formatPanelDates(exhibition.startWall, exhibition.endWall);

    final location = (exhibition.locationName ?? '').trim().isNotEmpty
        ? exhibition.locationName!.trim()
        : null;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      exhibition.coverUrl,
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );
    final poap = panel.watch<ExhibitionsProvider>().poapStatusFor(
          exhibition.id,
        );

    List<DetailContextItem> buildPoapContextItems() {
      final items = <DetailContextItem>[];
      final currentPoap = poap;
      if (currentPoap == null) return items;
      if (currentPoap.proofType?.trim().isNotEmpty == true) {
        items.add(
          DetailContextItem(
            value: l10n.exhibitionDetailPoapProofTypeMarkerAttendance,
          ),
        );
      }
      if (currentPoap.linkedMarkerCount > 0) {
        items.add(
          DetailContextItem(
            value: currentPoap.linkedMarkerCount.toString(),
            label: l10n.exhibitionDetailPoapLinkedMarkersLabel,
          ),
        );
      }
      if (currentPoap.latestAttendanceAt != null) {
        items.add(
          DetailContextItem(
            value: MaterialLocalizations.of(
              context,
            ).formatMediumDate(currentPoap.latestAttendanceAt!.toLocal()),
            label: l10n.exhibitionDetailPoapLatestCheckInLabel,
          ),
        );
      }
      return items;
    }

    String? poapEligibilityLabel() {
      if (poap == null) return null;
      if (poap.claimed) return l10n.exhibitionDetailPoapEligibilityClaimed;
      if (poap.canClaim) return l10n.exhibitionDetailPoapEligibilityVerified;
      switch ((poap.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapEligibilitySignedOut;
        case 'exhibition_not_published':
          return l10n.exhibitionDetailPoapEligibilityNotPublished;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkRequired;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceRequired;
        default:
          return l10n.exhibitionDetailPoapEligibilityVisitRequired;
      }
    }

    String? poapEligibilityHint() {
      if (poap == null || poap.claimed) return null;
      if (poap.canClaim) {
        return l10n.exhibitionDetailPoapEligibilityClaimReadyHint;
      }
      switch ((poap.eligibilityReason ?? '').trim().toLowerCase()) {
        case 'sign_in_required':
          return l10n.exhibitionDetailPoapSignedOutHint;
        case 'exhibition_not_published':
          return l10n.exhibitionDetailPoapEligibilityNotPublishedHint;
        case 'marker_link_required':
          return l10n.exhibitionDetailPoapEligibilityMarkerLinkHint;
        case 'marker_attendance_required':
          return l10n.exhibitionDetailPoapEligibilityAttendanceHint;
        default:
          return l10n.exhibitionDetailPoapAttendanceHint;
      }
    }

    return KubusDetailPanel(
      kind: DetailPanelKind.exhibition,
      margin: const EdgeInsets.only(left: 24),
      header: ArrivalTarget(
        child: DetailHeader(
          imageUrl: coverUrl,
          imageVersion: KubusCachedImage.versionTokenFromDate(
            exhibition.updatedAt ?? exhibition.createdAt,
          ),
          height: 248,
          closeTooltip: l10n.commonClose,
          onClose: _closeDesktopMarkerDetails,
          fallback: MapRecordDrawing(
            type: ArtMarkerType.event,
            exhibition: true,
            recordId: exhibition.id,
          ),
        ),
      ),
      sections: [
        MapDetailContent(
          kindColor: exhibitionAccent,
          kind: l10n.commonExhibition,
          title: exhibition.title,
          byline: (exhibition.host?.displayName ?? exhibition.host?.username) ==
                  null
              ? null
              : Text(
                  l10n.exhibitionDetailHostedBy(
                    (exhibition.host!.displayName ??
                        exhibition.host!.username)!,
                  ),
                  style: KubusFamilyType.of(context).body,
                ),
          facts: [
            if (dateRange != null) (KubusGlyph.time, dateRange),
            if (location != null) (KubusGlyph.map, location),
            if ((exhibition.status ?? '').trim().isNotEmpty)
              (
                KubusGlyph.exhibition,
                programmeStatusLabel(l10n, exhibition.status)
              ),
            (
              KubusGlyph.artwork,
              '${l10n.exhibitionDetailArtworksTitle}: '
                  '${exhibition.artworkIds.length}'
            ),
          ],
          primaryLabel: l10n.exhibitionDetailOpenPageCta,
          onPrimary: () {
            final attendanceMarkerId =
                kubusMapController.selectedMarkerData?.id;
            _openDesktopSubScreenOrPush(
              title: exhibition.title,
              screenBuilder: (embedded) => ExhibitionDetailScreen(
                exhibitionId: exhibition.id,
                attendanceMarkerId: attendanceMarkerId,
                embedded: embedded,
              ),
            );
          },
          actions: [
            if (!exhibition.isDraft)
              MarkerInfoDetailAction(
                icon: Icons.share_outlined,
                glyph: KubusGlyph.share,
                label: l10n.commonShare,
                onTap: () {
                  ShareService().showShareSheet(
                    context,
                    target: ShareTarget.exhibition(
                      exhibitionId: exhibition.id,
                      title: exhibition.title,
                    ),
                    sourceScreen: 'desktop_map',
                  );
                },
              ),
            if (exhibition.lat != null &&
                exhibition.lng != null &&
                MapDestination.isValidCoordinate(
                  LatLng(exhibition.lat!, exhibition.lng!),
                ))
              MarkerInfoDetailAction(
                icon: Icons.directions,
                glyph: KubusGlyph.directions,
                label: l10n.commonGetDirections,
                onTap: () => unawaited(
                  MapDestination(
                    id: exhibition.id,
                    title: exhibition.title,
                    position: LatLng(exhibition.lat!, exhibition.lng!),
                  ).showNavigationOptions(context),
                ),
              ),
          ],
          description: exhibition.description,
          descriptionMaxLines: 7,
          children: [
            if (poap?.poap != null)
              PoapDetailCard(
                title: l10n.exhibitionDetailPoapTitle,
                description: poap!.poap.description?.trim().isNotEmpty == true
                    ? poap.poap.description!.trim()
                    : l10n.exhibitionDetailPoapDescription,
                code: poap.poap.code,
                iconUrl: poap.poap.iconUrl,
                rarityLabel: localizedPoapRarityLabel(l10n, poap.poap.rarity),
                stateLabel: poap.claimed
                    ? l10n.exhibitionDetailPoapClaimedStatus
                    : l10n.exhibitionDetailPoapNotClaimedStatus,
                eligibilityLabel: poapEligibilityLabel(),
                eligibilityHint: poapEligibilityHint(),
                signedOutHint: null,
                contextItems: buildPoapContextItems(),
                isClaimed: poap.claimed,
                canClaim: PoapEligibility.canClaimReward(
                  claimed: poap.claimed,
                  eligible: poap.canClaim,
                ),
                isClaiming: _isClaimingSelectedExhibitionPoap,
                onClaim: () =>
                    unawaited(_claimSelectedExhibitionPoap(exhibition.id)),
                claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
                claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildEventDetailPanel(
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme, {
    required int exhibitionsCount,
  }) {
    final event = _selectedEvent;
    if (event == null) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final eventAccent = AppColorUtils.eventColor;
    final dateRange = _formatPanelDates(event.startWall, event.endWall);

    final locationBits = <String>[
      if ((event.locationName ?? '').trim().isNotEmpty)
        event.locationName!.trim(),
      if ((event.city ?? '').trim().isNotEmpty) event.city!.trim(),
      if ((event.country ?? '').trim().isNotEmpty) event.country!.trim(),
    ];
    final location = locationBits.isNotEmpty ? locationBits.join(', ') : null;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      event.coverUrl,
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );
    return KubusDetailPanel(
      kind: DetailPanelKind.event,
      margin: const EdgeInsets.only(left: 24),
      header: ArrivalTarget(
        child: DetailHeader(
          imageUrl: coverUrl,
          imageVersion: KubusCachedImage.versionTokenFromDate(
            event.updatedAt ?? event.createdAt,
          ),
          height: 248,
          closeTooltip: l10n.commonClose,
          onClose: _closeDesktopMarkerDetails,
          fallback: MapRecordDrawing(
            type: ArtMarkerType.event,
            recordId: event.id,
          ),
        ),
      ),
      sections: [
        MapDetailContent(
          kindColor: eventAccent,
          kind: l10n.mapMarkerSubjectTypeEvent,
          title: event.title,
          byline: (event.host?.displayName ?? event.host?.username) == null
              ? null
              : Text(
                  l10n.exhibitionDetailHostedBy(
                    (event.host!.displayName ?? event.host!.username)!,
                  ),
                  style: KubusFamilyType.of(context).body,
                ),
          facts: [
            if (dateRange != null) (KubusGlyph.time, dateRange),
            if (location != null) (KubusGlyph.map, location),
            (
              KubusGlyph.exhibition,
              l10n.eventDetailLinkedExhibitionsSummary(exhibitionsCount)
            ),
            if ((event.status ?? '').trim().isNotEmpty)
              (KubusGlyph.check, programmeStatusLabel(l10n, event.status)),
          ],
          primaryLabel: l10n.commonViewDetails,
          onPrimary: () {
            _openDesktopSubScreenOrPush(
              title: event.title,
              screenBuilder: (_) => EventDetailScreen(
                eventId: event.id,
                initialEvent: event,
              ),
            );
          },
          actions: [
            if (!event.isDraft)
              MarkerInfoDetailAction(
                icon: Icons.share_outlined,
                glyph: KubusGlyph.share,
                label: l10n.commonShare,
                onTap: () {
                  ShareService().showShareSheet(
                    context,
                    target: ShareTarget.event(
                      eventId: event.id,
                      title: event.title,
                    ),
                    sourceScreen: 'desktop_map',
                  );
                },
              ),
            if (event.lat != null &&
                event.lng != null &&
                MapDestination.isValidCoordinate(
                  LatLng(event.lat!, event.lng!),
                ))
              MarkerInfoDetailAction(
                icon: Icons.directions,
                glyph: KubusGlyph.directions,
                label: l10n.commonGetDirections,
                onTap: () => unawaited(
                  MapDestination(
                    id: event.id,
                    title: event.title,
                    position: LatLng(event.lat!, event.lng!),
                  ).showNavigationOptions(context),
                ),
              ),
          ],
          description: event.description,
          descriptionMaxLines: 7,
        ),
      ],
    );
  }

  /// [start] and [end] are already the clock to show.
  String? _formatPanelDates(DateTime? start, DateTime? end) =>
      KubusDateFormat.range(
        start,
        end,
        locale: AppLocalizations.of(context)!.localeName,
      );

  void _openDesktopSubScreenOrPush({
    required String title,
    required Widget Function(bool embedded) screenBuilder,
  }) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(title: title, child: screenBuilder(true)),
      );
      return;
    }

    unawaited(
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => screenBuilder(false))),
    );
  }

  Widget _buildFiltersPanel() {
    final l = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final sortBy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.desktopMapSortByTitle, style: t.rowTitle),
        const SizedBox(height: KubusSpace.s13),
        Wrap(
          spacing: KubusSpace.s8,
          runSpacing: KubusSpace.s8,
          children: [
            for (final option in {
              'distance': l.desktopMapSortDistance,
              'popularity': l.desktopMapSortPopularity,
              'newest': l.desktopMapSortNewest,
              'rating': l.desktopMapSortRating,
            }.entries)
              KubusMapFilterChoice(
                label: option.value,
                selected: _selectedSort == option.key,
                onPressed: () => setState(() => _selectedSort = option.key),
              ),
          ],
        ),
      ],
    );
    return KubusOffsetBlock(
        child: SingleChildScrollView(
            primary: false,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ValueListenableBuilder<MapMarkerRead>(
                      valueListenable: markerRead,
                      builder: (context, _, __) => KubusMapFilterContent(
                          state: filterState,
                          onChanged: handleFilterStateChanged,
                          resultCount: saidResultCount,
                          loading: filterLoading,
                          onRetry: filterRequestFailed && !filterLoading
                              ? () => unawaited(
                                  loadMarkersForCurrentView(force: true))
                              : null,
                          aboveShow: sortBy,
                          onShow: _closeDesktopFiltersPanel,
                          onClose: _closeDesktopFiltersPanel)),
                ])));
  }

  double get _mapHeight => MediaQuery.sizeOf(context).height - _clockInset;

  /// In a low window, such as a large phone held sideways, the tools need the
  /// whole right edge and the credits stand beside them.
  bool get _toolsFillTheEdge => _mapHeight < 522;

  Widget _buildMapControls(ThemeProvider themeProvider) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        KubusMapControls(
          controller: kubusMapController,
          onCenterOnMe: _recenterOnUser,
          centerOnMeActive: autoFollow,
          centerOnMeTooltip: l10n.mapCenterOnMeTooltip,
          showCreate: AppConfig.markerWritesEnabled,
          // Lower still, the fingers and the wheel zoom.
          showZoomControls: _mapHeight >= 450,
          onCreateMarker: () {
            if (_isCreateMarkerPanelOpen) {
              unawaited(_leaveMarkerForm());
              return;
            }
            final target = _pendingMarkerLocation ?? cameraCenter;
            startMarkerCreationFlow(position: target);
          },
          createMarkerTooltip: l10n.mapCreateMarkerHereTooltip,
          createMarkerHighlighted: _isCreateMarkerPanelOpen,
          showIsometricViewToggle: AppConfig.isFeatureEnabled(
            'mapIsometricView',
          ),
          isometricViewActive: isometricViewEnabled,
          onToggleIsometricView: () => unawaited(mapViewPreferencesController
              .setIsometricViewEnabled(!isometricViewEnabled)),
          isometricViewTooltipWhenActive: l10n.mapIsometricViewDisableTooltip,
          isometricViewTooltipWhenInactive: l10n.mapIsometricViewEnableTooltip,
          showNearbyToggle: !_isNearbyPanelOpen,
          nearbyActive: _isNearbyPanelOpen,
          onToggleNearby:
              _isNearbyPanelOpen ? _closeNearbyArtPanel : _openNearbyArtPanel,
          nearbyKey: _tutorialNearbyButtonKey,
          nearbyTooltipWhenActive: l10n.commonClose,
          nearbyTooltipWhenInactive: l10n.arNearbyArtworksTitle,
          zoomOutTooltip: l10n.mapEmptyZoomOutAction,
          zoomInTooltip: l10n.mapZoomInTooltip,
          resetBearingTooltip: l10n.mapResetBearingTooltip,
        ),
      ],
    );
  }

  Widget _buildDiscoveryCard(TaskProvider taskProvider) {
    final activeProgress = taskProvider.getActiveTaskProgress();

    return KubusMapDiscoveryCardHelpers.build(
      activeProgress: activeProgress,
      expanded: _isDiscoveryExpanded,
      onToggleExpanded: () {
        if (_isDiscoveryExpanded) {
          if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
            mapUiStateCoordinator.closeSurface(MapContextSurface.discovery);
          }
        } else {
          mapSearchController.dismissOverlay();
          mapUiStateCoordinator.openSurface(
            MapContextSurface.discovery,
            intent: MapSurfaceTransitionIntent.suspendCurrent,
          );
        }
        // Keep the constant-radius blur mounted; re-measure the web DOM
        // backdrop region across the size animation so it doesn't lag.
        scheduleDiscoveryBackdropSync();
      },
      buildTaskRow: buildTaskProgressRow,
      expansionDirection: KubusDiscoveryExpansionDirection.upward,
      titleStyle: KubusFamilyType.of(context).smallStrong,
      glassPadding: _isDiscoveryExpanded
          ? const EdgeInsets.all(KubusSpacing.md)
          : const EdgeInsets.symmetric(
              horizontal: KubusSpacing.md,
              vertical: KubusSpacing.xs,
            ),
      constraints: const BoxConstraints(maxWidth: 340),
      enableMouseRegion: true,
      mouseCursor: SystemMouseCursors.basic,
      badgeGap: 12,
      tasksTopGap: 12,
      compactWhenCollapsed: true,
    );
  }

  Widget _buildRightSidebarContent(
    ThemeProvider themeProvider,
    ArtworkProvider artworkProvider,
  ) {
    if (_isCreateMarkerPanelOpen) {
      final l10n = AppLocalizations.of(context)!;
      return KubusAccountWatch(
        onChanged: (_, hadAccount) {
          if (hadAccount) _handleMarkerFormCancel();
        },
        child: Semantics(
          label: l10n.mapCreateMarkerHereTooltip,
          container: true,
          // The form covers the whole height; its words start under the clock.
          child: MapOverlayBlocker(
              child: ColoredBox(
                  color: KubusFamilyColors.of(context).ground,
                  child: Padding(
                      padding: EdgeInsets.only(top: _clockInset),
                      child: _buildCreateMarkerSidebar()))),
        ),
      );
    }
    // Default: nearby art panel
    if (artworkProvider.hasLoadedArtworks ||
        artworkProvider.artworksReadFailed) {
      scheduleNearbyCountSnapshot();
    }
    final nearbyBasePosition = this.nearbyBasePosition;
    final filteredArtworks = _getFilteredArtworks(
      artworkProvider.artworks,
      basePositionOverride: nearbyBasePosition,
    );
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.mapNearbyArtTitle,
      container: true,
      child: MapOverlayBlocker(
        child: _buildNearbyArtSidebar(
          themeProvider,
          filteredArtworks,
          basePosition: nearbyBasePosition,
        ),
      ),
    );
  }

  @override
  LatLng get nearbyBasePosition =>
      _nearbySidebarAnchor ?? userLocation ?? cameraCenter;

  Widget _buildCreateMarkerSidebar() {
    final subjectData = _createMarkerSubjectData;
    if (subjectData == null) return const SizedBox.shrink();
    final targetPosition = _createMarkerPosition ?? cameraCenter;
    ArtMarker? nearbyRecord;
    var nearestDistance = double.infinity;
    for (final marker in artMarkers) {
      final title = marker.name.trim();
      if (title.isEmpty) continue;
      final distance = _calculateDistance(targetPosition, marker.position);
      if (distance <= 30 && distance < nearestDistance) {
        nearbyRecord = marker;
        nearestDistance = distance;
      }
    }

    return KubusCreateMarkerPanel(
      key: const ValueKey<String>('kubus_create_marker_panel_desktop'),
      subjectData: subjectData,
      onRefreshSubjects: ({bool force = false}) =>
          _refreshMarkerSubjectData(force: force),
      initialPosition: targetPosition,
      allowManualPosition: true,
      mapCenter: cameraCenter,
      onUseMapCenter: () {
        final center = cameraCenter;
        setState(() {
          _pendingMarkerLocation = center;
          _createMarkerPosition = center;
        });
        kubusMapController.dismissSelection();
      },
      initialSubjectType: _createMarkerInitialType ?? MarkerSubjectType.artwork,
      allowedSubjectTypes: _createMarkerAllowedTypes,
      blockedArtworkIds: artMarkers
          .where((marker) => (marker.artworkId ?? '').trim().isNotEmpty)
          .map((marker) => marker.artworkId!.trim())
          .toSet(),
      nearbyRecordTitle: nearbyRecord?.name.trim(),
      onOpenNearbyRecord: nearbyRecord == null
          ? null
          : () {
              _handleMarkerFormCancel();
              handleMarkerTap(nearbyRecord!);
            },
      onSubmit: _handleMarkerFormSubmit,
      onCancel: _handleMarkerFormCancel,
      leave: _markerFormLeave,
    );
  }

  Future<void> _handleMarkerFormSubmit(MapMarkerFormResult result) async {
    final accountStillCurrent = _createMarkerAccountStillCurrent;
    if (accountStillCurrent == null || !accountStillCurrent()) return;
    final targetPosition = _createMarkerPosition ?? cameraCenter;
    final selectedPosition = result.positionOverride ?? targetPosition;

    var linkFailed = false;
    final success = await _createMarkerAtPosition(
      position: selectedPosition,
      form: result,
      isAccountCurrent: accountStillCurrent,
      onExhibitionLinkFailed: () => linkFailed = true,
    );

    if (!mounted || !accountStillCurrent() || success == null) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (success) {
      _finishDesktopMarkerCreation();
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(linkFailed
              ? l10n.markerEditorLinkSyncFailedWarning
              : l10n.mapMarkerCreatedToast),
        ),
        tone:
            linkFailed ? KubusSnackBarTone.warning : KubusSnackBarTone.success,
        overMap: true,
      );
      await loadMarkersForCurrentView(force: true);
    }
  }

  final MarkerFormLeave _markerFormLeave = MarkerFormLeave();

  /// Back and Escape: the form is asked before what was written goes.
  Future<bool> _leaveMarkerForm() async {
    if (!await _markerFormLeave.mayLeave() || !mounted) return false;
    _finishDesktopMarkerCreation();
    // The panel lets go of its question when it is taken down.
    await WidgetsBinding.instance.endOfFrame;
    return true;
  }

  void _handleMarkerFormCancel() {
    _finishDesktopMarkerCreation();
  }

  void _finishDesktopMarkerCreation() {
    _createMarkerAccountStillCurrent = null;
    mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
    safeSetState(() {
      _rightSidebarContent = null;
      _createMarkerSubjectData = null;
      _createMarkerAllowedTypes = null;
      _createMarkerInitialType = null;
      _createMarkerPosition = null;
      _pendingMarkerLocation = null;
    });
    unawaited(_syncPendingMarker());
  }

  Widget _buildNearbyArtSidebar(
    ThemeProvider themeProvider,
    List<Artwork> artworks, {
    LatLng? basePosition,
  }) {
    final base = basePosition ?? nearbyBasePosition;

    return ValueListenableBuilder<MapMarkerRead>(
        valueListenable: markerRead,
        builder: (context, markerRead, _) {
          final listed = nearArtworks(artworks);
          return KubusNearbyArtPanel(
            key: const ValueKey<String>('kubus_nearby_art_panel_desktop'),
            controller: nearbyArtController,
            layout: KubusNearbyArtPanelLayout.desktopSidePanel,
            artworks: listed,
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
            viewportScope: filterState.scope == KubusMapScope.currentViewport,
            radiusKm: effectiveRadiusKm,
            discoveryProgress: listed.isEmpty
                ? null
                : listed.where((artwork) => artwork.isDiscovered).length /
                    listed.length,
            onClose: _closeNearbyArtPanel,
            onRadiusTap: _openDesktopFiltersPanel,
          );
        });
  }

  bool _presentArtworkDetails(Artwork artwork) {
    if (!mapUiStateCoordinator.openMarkerDetails()) return false;
    safeSetState(() {
      _selectedArtwork = artwork;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
    return true;
  }

  bool _presentExhibitionDetails(Exhibition exhibition) {
    if (!mapUiStateCoordinator.openMarkerDetails()) return false;
    safeSetState(() {
      _selectedExhibition = exhibition;
      _selectedArtwork = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
    return true;
  }

  bool _presentEventDetails(KubusEvent event) {
    if (!mapUiStateCoordinator.openMarkerDetails()) return false;
    safeSetState(() {
      _selectedEvent = event;
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedMarkerInfo = null;
    });
    return true;
  }

  Future<void> _selectArtwork(
    Artwork artwork, {
    LatLng? focusPosition,
    double minZoom = 15,
    bool skipFetch = false,
  }) async {
    _presentArtworkDetails(artwork);

    if (focusPosition != null || artwork.hasValidLocation) {
      _moveCamera(
        focusPosition ?? artwork.position,
        math.max(cameraZoom, minZoom),
      );
    }

    if (skipFetch) return;

    final hydrated = await _fetchArtworkDetails(artwork.id);
    if (mounted && hydrated != null) {
      if (mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.markerDetails) {
        setState(() => _selectedArtwork = hydrated);
      }
    }
  }

  Future<void> _selectArtworkById(
    String artworkId, {
    LatLng? focusPosition,
    bool openDetail = false,
  }) async {
    try {
      final artworkProvider = context.read<ArtworkProvider>();
      await artworkProvider.fetchArtworkIfNeeded(artworkId);
      final hydrated = artworkProvider.getArtworkById(artworkId);
      if (hydrated != null) {
        await _selectArtwork(
          hydrated,
          focusPosition: focusPosition ?? hydrated.position,
          skipFetch: true,
        );
        if (openDetail && mounted) {
          final shellScope = DesktopShellScope.of(context);
          if (shellScope != null) {
            shellScope.pushScreen(
              DesktopSubScreen(
                title: hydrated.title,
                child: DesktopArtworkDetailScreen(
                  artworkId: hydrated.id,
                  openedFromMap: true,
                ),
              ),
            );
          } else {
            unawaited(
              openArtwork(context, hydrated.id, source: 'desktop_map_select'),
            );
          }
        }
      }
    } catch (e) {
      AppConfig.debugPrint(
        'DesktopMapScreen: failed to select artwork $artworkId: $e',
      );
    }
  }

  Future<Artwork?> _fetchArtworkDetails(String artworkId) async {
    try {
      final artworkProvider = context.read<ArtworkProvider>();
      await artworkProvider.fetchArtworkIfNeeded(artworkId);
      return artworkProvider.getArtworkById(artworkId);
    } catch (e) {
      AppConfig.debugPrint(
        'DesktopMapScreen: failed to hydrate artwork $artworkId: $e',
      );
      return null;
    }
  }

  /// Calculate distance in meters between two points
  double _calculateDistance(LatLng from, LatLng to) {
    return _distance.as(LengthUnit.Meter, from, to);
  }

  String? _formatDistanceToArtwork(Artwork artwork) {
    if (userLocation == null) return null;
    final meters = _calculateDistance(userLocation!, artwork.position);
    return formatDistanceMeters(AppLocalizations.of(context)!, meters,
        away: true);
  }

  Artwork? _artworkFromMarkerMetadata(ArtMarker marker) {
    final metaArt = marker.metadata?['artwork'];
    if (metaArt is! Map) return null;
    final map = Map<String, dynamic>.from(
      metaArt.map((key, value) => MapEntry(key.toString(), value)),
    );
    map['id'] ??= marker.artworkId ??
        map['_id'] ??
        map['artworkId'] ??
        map['artwork_id'] ??
        '';
    map['title'] ??= marker.name;
    map['artist'] ??=
        map['artistName'] ?? map['artist'] ?? map['creator'] ?? '';
    map['description'] ??= marker.description;
    map['imageUrl'] ??= map['coverImage'] ??
        map['cover_image'] ??
        map['image'] ??
        map['coverUrl'] ??
        map['cover_url'];
    map['latitude'] ??= marker.position.latitude;
    map['longitude'] ??= marker.position.longitude;
    map['status'] ??= ArtworkStatus.undiscovered.name;
    map['rewards'] ??= 0;
    map['model3DCID'] ??= map['modelCID'] ?? map['model_cid'];
    map['model3DURL'] ??= map['modelURL'] ?? map['model_url'];
    final metaRaw = map['metadata'];
    final Map<String, dynamic> meta = metaRaw is Map
        ? Map<String, dynamic>.from(
            metaRaw.map((key, value) => MapEntry(key.toString(), value)),
          )
        : <String, dynamic>{};
    map['metadata'] = {
      ...meta,
      ...?marker.metadata,
      'linkedMarkerId': marker.id,
    };

    try {
      return Artwork.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  void _handleMapSearchControllerChanged() {
    if (!mounted) return;
    sessionMemory?.rememberQuery(mapSearchController.state.query);
    final searchVisible = mapSearchController.state.isOverlayVisible;
    final surface = mapUiStateCoordinator.value.contextSurface;
    if (searchVisible && surface != MapContextSurface.searchResults) {
      final accepted = mapUiStateCoordinator.openSurface(
        MapContextSurface.searchResults,
        intent: MapSurfaceTransitionIntent.suspendCurrent,
      );
      if (!accepted) {
        mapSearchController.dismissOverlay();
      }
    } else if (!searchVisible && surface == MapContextSurface.searchResults) {
      if (!mapUiStateCoordinator.restoreSuspendedSurface()) {
        mapUiStateCoordinator.closeSurface(MapContextSurface.searchResults);
      }
    }
    // Rebuild to apply query-based filtering (lists/panels) in addition to the overlay.
    perf.recordSetState('map_search');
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

  void _handleSearchSubmit(String value) {
    final trimmed = value.trim();
    if (trimmed != mapSearchController.textController.text) {
      mapSearchController.textController.text = trimmed;
      mapSearchController.textController.selection = TextSelection.collapsed(
        offset: trimmed.length,
      );
      mapSearchController.onQueryChanged(context, trimmed);
    }
    mapSearchController.onSubmitted();
    if (trimmed.isEmpty) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final filtered = _getFilteredArtworks(artworkProvider.artworks);
    if (filtered.isNotEmpty) {
      yieldFollowToDeliberateCamera();
      unawaited(
        _selectArtworkById(
          filtered.first.id,
          focusPosition: filtered.first.position,
          openDetail: true,
        ),
      );
    }
  }

  Future<void> _handleSearchResultTap(KubusSearchResult result) async {
    mapEngagement.searchResultSelected();
    mapSearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();

    if (result.position != null) {
      yieldFollowToDeliberateCamera();
      _moveCamera(result.position!, math.max(cameraZoom, 15.0));
    }

    if (result.kind == KubusSearchResultKind.artwork && result.id != null) {
      unawaited(
        _selectArtworkById(
          result.id!,
          focusPosition: result.position,
          openDetail: true,
        ),
      );
      return;
    }

    if (result.kind == KubusSearchResultKind.collection) {
      final collectionId = result.collectionId?.trim() ?? '';
      if (collectionId.isNotEmpty) {
        unawaited(
          CreatorShellNavigation.openCollectionDetailWorkspace(
            context,
            collectionId: collectionId,
            collectionName: result.label,
          ),
        );
      }
      return;
    }

    if (result.kind == KubusSearchResultKind.profile && result.id != null) {
      unawaited(UserProfileNavigation.open(context, userId: result.id!));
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
        if (opened || _addingPlace) return;
      }

      final openedBySelection = await openMarkerBySelection(
        exactMarkerId: result.markerId,
        artworkId: result.artworkId,
        subjectId: result.subjectId,
        subjectType: result.subjectType,
        preferredLabel: result.label,
        preferredPosition: result.position,
      );
      if (openedBySelection || _addingPlace) return;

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
      if (opened || _addingPlace) return;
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

  @override
  String markerQueryFiltersKey() {
    final query = mapSearchController.state.query.trim().toLowerCase();
    return '${filterState.queryFingerprint}|sort=$_selectedSort|query=$query';
  }

  @override
  Iterable<String> get extraVisibleMarkerIds => const <String>[];

  @override
  Future<void> reloadAfterServerReturns() =>
      loadMarkersForCurrentView(force: true);

  List<Artwork> _getFilteredArtworks(
    List<Artwork> artworks, {
    LatLng? basePositionOverride,
  }) {
    final basePosition = basePositionOverride ?? userLocation;
    var filtered = MapArtworkFiltering.filter(
      artworks: artworks,
      markers: artMarkers,
      context: KubusMapFilterContext(
        state: filterState,
        query: mapSearchController.state.query,
        basePosition: basePosition,
      ),
    );

    switch (_selectedSort) {
      case 'distance':
        final center = basePosition;
        if (center != null) {
          filtered.sort(
            (a, b) =>
                a.getDistanceFrom(center).compareTo(b.getDistanceFrom(center)),
          );
        }
        break;
      case 'popularity':
        filtered.sort((a, b) {
          if (a.reportedViewsCount == null) {
            return b.reportedViewsCount == null ? a.id.compareTo(b.id) : 1;
          }
          if (b.reportedViewsCount == null) return -1;
          return b.viewsCount.compareTo(a.viewsCount);
        });
        break;
      case 'newest':
        filtered.sort(Artwork.compareNewestFirst);
        break;
      case 'rating':
        filtered.sort((a, b) {
          if (a.reportedRatingsCount == null) {
            return b.reportedRatingsCount == null ? a.id.compareTo(b.id) : 1;
          }
          if (b.reportedRatingsCount == null) return -1;
          if (a.averageRating == null) {
            return b.averageRating == null ? a.id.compareTo(b.id) : 1;
          }
          if (b.averageRating == null) return -1;
          return b.averageRating!.compareTo(a.averageRating!);
        });
        break;
      default:
        break;
    }
    return filtered;
  }

  @override
  bool get skipsViewReadOffline => true;

  @override
  bool get dropsMeasuredReadOffline => false;

  @override
  void commitLoadedMarkers(
    List<ArtMarker> merged, {
    required bool markersChanged,
    required bool viewChanged,
    required bool releasedHandoff,
    required ThemeProvider themeProvider,
  }) {
    if (markersChanged) {
      setState(() {
        artMarkers = merged;
      });
    }

    // Keep the shared map controller's marker list in sync so hit testing and
    // stacked-marker selection stays correct. Filtering is applied here so the
    // visible markers + clusters respect the active quick filter / search /
    // radius. (`_artMarkers` already equals `merged` at this point.)
    applyVisibleMarkers();

    if (markersChanged || releasedHandoff || viewChanged) {
      unawaited(syncMapMarkers(themeProvider: themeProvider));
    }
  }

  void _syncMarkerStackPager({int? targetIndex}) {
    if (!markerStackPageController.hasClients) return;
    final stack = kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired =
        (targetIndex ?? kubusMapController.selectedMarkerStackIndex).clamp(
      0,
      stack.length - 1,
    );
    final current = markerStackPageController.page?.round();
    if (current == desired) return;
    _markerStackPagerSyncing = true;
    try {
      markerStackPageController.jumpToPage(desired);
    } catch (_) {
      // Ignore pager sync failures when the controller detaches mid-frame.
    } finally {
      _markerStackPagerSyncing = false;
    }
  }

  Future<void> _animateMarkerStackToIndex(int index) async {
    final stack = kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired = index.clamp(0, stack.length - 1);

    if (!markerStackPageController.hasClients) {
      _handleMarkerStackPageChanged(desired);
      return;
    }

    try {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      await markerStackPageController.animateToPage(
        desired,
        duration: motion.duration,
        curve: motion.curve,
      );
    } catch (_) {
      // Fall back to state update if the controller is not attached.
      _handleMarkerStackPageChanged(desired);
    }
  }

  void _handleMarkerStackPageChanged(int index) {
    if (_markerStackPagerSyncing) return;
    final stack = kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired = index.clamp(0, stack.length - 1);
    if (desired == kubusMapController.selectedMarkerStackIndex) return;
    final marker = stack[desired];

    // Keep shared controller selection state in sync without triggering a new
    // selection token (no haptics/focus).
    kubusMapController.setSelectedStackIndex(desired);

    final userLocation = this.userLocation;
    if (userLocation != null) {
      context.read<AttendanceProvider>().updateProximity(
            markerId: marker.id,
            lat: userLocation.latitude,
            lng: userLocation.longitude,
            distanceMeters: _calculateDistance(userLocation, marker.position),
            activationRadiusMeters: marker.activationRadius,
            requiresProximity: marker.requiresProximity,
            accuracyMeters: userLocationAccuracyMeters,
            timestampMs: userLocationTimestampMs,
            markerPosition: marker.position,
          );
    }
  }

  @override
  void handleMarkerTap(
    ArtMarker marker, {
    _MarkerOverlayMode overlayMode = _MarkerOverlayMode.anchored,
    List<ArtMarker> stackedMarkers = const <ArtMarker>[],
  }) {
    markerInteractionController.handleMarkerTap(
      marker,
      stackedMarkers: stackedMarkers,
      beforeSelect: () {
        if (kDebugMode) {
          debugMarkerTapCount += 1;
          if (debugMarkerTapCount % 30 == 0) {
            AppConfig.debugPrint(
              'DesktopMapScreen: marker taps=$debugMarkerTapCount',
            );
          }
        }

        // Desktop UX: open the marker overlay anchored above the marker.
        if (markerStackPageController.hasClients) {
          _markerStackPagerSyncing = true;
          try {
            markerStackPageController.jumpToPage(0);
          } catch (_) {
            // Ignore pager reset failures when detaching/attaching between selections.
          } finally {
            _markerStackPagerSyncing = false;
          }
        }
        perf.recordSetState('markerTap');
        setState(() {
          _markerOverlayMode = overlayMode;
        });
      },
    );
  }

  void _handleMarkerCreated(ArtMarker marker) {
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
      final next = List<ArtMarker>.from(artMarkers, growable: true);
      if (scope == _MarkerSocketScope.outOfScope) {
        if (existingIndex >= 0) {
          next.removeAt(existingIndex);
          changed = true;
        }
      } else if (existingIndex >= 0) {
        next[existingIndex] = marker;
        changed = true;
      } else if (scope == _MarkerSocketScope.inScope) {
        next.add(marker);
        changed = true;
      }
      if (changed) {
        artMarkers = next;
      }
    });
    if (!changed) return;
    applyVisibleMarkers();
    unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
  }

  _MarkerSocketScope _resolveMarkerScope(ArtMarker marker) {
    if (filterState.scope == KubusMapScope.currentViewport) {
      final loadedBounds = loadedViewportBounds;
      if (loadedBounds == null) return _MarkerSocketScope.unknown;
      return MapViewportUtils.containsPoint(loadedBounds, marker.position)
          ? _MarkerSocketScope.inScope
          : _MarkerSocketScope.outOfScope;
    }

    if (userLocation == null) return _MarkerSocketScope.unknown;
    final withinRadius =
        _distance.as(LengthUnit.Kilometer, userLocation!, marker.position) <=
            (effectiveRadiusKm + 0.5);
    return withinRadius
        ? _MarkerSocketScope.inScope
        : _MarkerSocketScope.outOfScope;
  }

  @override
  void handleMarkerDeleted(String markerId) {
    if (!mounted) return;
    if (artMarkers.indexWhere((m) => m.id == markerId) < 0) {
      applyVisibleMarkers(
        removedCrowdPagerMemberIds: <String>{markerId},
      );
      if (kubusMapController.hasPaintedMarker(markerId)) syncPaintMargin();
      return;
    }

    try {
      setState(() {
        artMarkers.removeWhere((m) => m.id == markerId);
      });
    } catch (_) {
      // Best-effort; state may be tearing down.
      return;
    }

    applyVisibleMarkers(
      removedCrowdPagerMemberIds: <String>{markerId},
    );
    renderCoordinator.requestStyleUpdate(force: true);
    unawaited(syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
  }

  Widget _buildSelectedGangTip(ArtMarker marker, int selectionToken) =>
      venueFacts.tip(
        presence: markerSyncEngine.gangPresence,
        marker: marker,
        selectionToken: selectionToken,
        onLoaded: onVenueLoaded,
        buildingHeight: () => MapMarkerStyleConfig.symbolSquareWidthPx(
          cameraZoom,
          institution: true,
          pitched: renderCoordinator.cubeLayerVisible,
        ),
        anchor: selectedMarkerAnchorNotifier,
        cardLayout: gangTipCardLayout,
        topClearance:
            KubusMapMetrics.desktopContextPanelTopInset + 16 + _clockInset,
        bottomClearance: 112,
        leftClearance: _isLeftPanelVisible || _isNearbyPanelOpen ? 340 : 96,
        rightClearance: _isRightSidebarOpen ? 380 : 112,
      );

  Widget _buildMarkerOverlayCard(
    ArtMarker marker,
    Artwork? artwork,
    ThemeProvider themeProvider, {
    required double maxCardHeight,
    required int stackCount,
    required int stackIndex,
    VoidCallback? onNextStacked,
    VoidCallback? onPreviousStacked,
    ValueChanged<int>? onSelectStackIndex,
    ValueChanged<DragEndDetails>? onHorizontalDragEnd,
  }) {
    final baseColor = resolveArtMarkerColor(marker, themeProvider);
    final primaryExhibition = marker.resolvedExhibitionSummary;
    final linkedSubjects = linkedSubjectCoordinator.resolveCached(marker);
    final linkedEvent = linkedSubjects.event ??
        KubusMarkerOverlayHelpers.resolveLinkedEvent(
          marker: marker,
          events: context.read<EventsProvider>().events,
        );
    final linkedExhibition = linkedSubjects.exhibition;
    final canPresentExhibition =
        KubusMarkerOverlayHelpers.canPresentExhibitionForMarker(
      marker: marker,
      artwork: artwork,
      event: linkedEvent,
      exhibition: linkedExhibition,
    );

    final distanceText = KubusMarkerOverlayHelpers.resolveDistanceText(
      l10n: AppLocalizations.of(context)!,
      userLocation: userLocation,
      marker: marker,
      distance: _distance,
    );
    final overlayActions = buildMarkerOverlayActions(
      context: context,
      marker: marker,
      artwork: artwork,
      event: linkedEvent,
      exhibition: linkedExhibition,
      canPresentExhibition: canPresentExhibition,
      baseColor: baseColor,
      sourceScreen: 'desktop_map_marker',
      onClaimTap: KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker)
          ? () {
              unawaited(openStreetArtClaimsDialog(marker));
            }
          : null,
      onEngagementChanged: handleOverlayEngagementChanged,
    );

    void openDetails() {
      unawaited(
        handleMarkerPrimaryAction(
          marker,
          artwork: artwork,
          exhibition: primaryExhibition,
          hydratedExhibition: linkedExhibition,
          event: linkedEvent,
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MapOverlaySizing.maxCardWidth,
        maxHeight: maxCardHeight,
      ),
      child: KubusMarkerOverlayHelpers.buildOverlayCard(
        context: context,
        marker: marker,
        artwork: artwork,
        event: linkedEvent,
        exhibition: linkedExhibition,
        baseColor: baseColor,
        canPresentExhibition: canPresentExhibition,
        distanceText: distanceText,
        venueFactText: venueFactTextForMarker(marker),
        onClose: kubusMapController.dismissSelection,
        onOpenDetails: openDetails,
        onNearby: () {
          kubusMapController.dismissSelection();
          if (!_isNearbyPanelOpen) _openNearbyArtPanel();
        },
        nearbyCount: nearbyOthersCount(
          selected: marker,
          artworks: nearArtworks(_getFilteredArtworks(
              context.read<ArtworkProvider>().artworks,
              basePositionOverride: nearbyBasePosition)),
          allArtworks: context.read<ArtworkProvider>().artworks,
          markers: nearMarkers,
          programmeVenues: nearVenues,
          filterState: filterState,
          searchQuery: mapSearchController.state.query,
          basePosition: nearbyBasePosition,
        ),
        actions: overlayActions,
        stackCount: stackCount,
        stackIndex: stackIndex,
        onNextStacked: onNextStacked,
        onPreviousStacked: onPreviousStacked,
        onSelectStackIndex: onSelectStackIndex,
        onHorizontalDragEnd: onHorizontalDragEnd,
        maxCardHeight: maxCardHeight,
        offsetBlockExtent: 8,
        fallbackFocusNode: _mapSearchFocusNode,
      ),
    );
  }

  Widget _buildMarkerOverlayLayer({
    required ThemeProvider themeProvider,
    required ArtworkProvider artworkProvider,
    required MapMarkerSelectionState selection,
    required bool isVisible,
  }) {
    final marker = selection.selectedMarker;
    final mapMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    );
    final selectionKey = selection.selectionToken;
    final animationKey = marker == null
        ? const ValueKey<String>('marker_overlay_empty')
        : ValueKey<String>('marker_overlay:$selectionKey');
    final media = MediaQuery.of(context);
    final frame = MapDesktopFrame(media.size.width, _islandInset);
    return MediaQuery(
        data: media.copyWith(
            viewPadding: media.viewPadding.copyWith(
                left:
                    _isNearbyPanelOpen && frame.fitsSelection(media.size.width)
                        ? frame.left + frame.panelWidth + 21
                        : _islandInset,
                right: 109)),
        child: KubusMapMarkerOverlayShell.build(
          isVisible: isVisible && marker != null,
          anchorListenable: selectedMarkerAnchorNotifier,
          underlay: !isVisible || marker == null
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
          contentKey: animationKey,
          onDismiss: kubusMapController.dismissSelection,
          cursor: SystemMouseCursors.basic,
          // Keep map interactions live while a marker is selected; only the card
          // itself should intercept input.
          blockMapGestures: false,
          dismissOnBackdropTap: false,
          placementStrategy: _markerOverlayMode == _MarkerOverlayMode.centered
              ? overlay_wrapper.KubusMarkerOverlayPlacementStrategy.centered
              : overlay_wrapper.KubusMarkerOverlayPlacementStrategy.anchored,
          anchorPreference: MapMarkerOverlayAnchorPreference.desktop,
          markerExtent: marker == null ? null : () => markerExtent(marker),
          widthResolver: (constraints, mediaQuery) {
            return MapOverlaySizing.resolveMarkerOverlayCardLayout(
              constraints: constraints,
              media: mediaQuery,
              isDesktop: true,
              rightSidebarOpen: _isRightSidebarOpen,
              leftPanelOpen: _isLeftPanelVisible,
            ).width;
          },
          maxHeightResolver: (constraints, mediaQuery) {
            return MapOverlaySizing.resolveMarkerOverlayCardLayout(
              constraints: constraints,
              media: mediaQuery,
              isDesktop: true,
              rightSidebarOpen: _isRightSidebarOpen,
              leftPanelOpen: _isLeftPanelVisible,
              topChromePx: KubusMapMetrics.desktopContextPanelTopInset,
            ).maxHeight;
          },
          heightResolver: (constraints, mediaQuery, maxHeight) {
            final selectedMarker = selection.selectedMarker;
            if (selectedMarker == null) {
              return MapOverlaySizing.resolveFixedCardHeight(
                maxCardHeight: maxHeight,
              );
            }

            final selectedArtwork = selectedMarker.isExhibitionMarker
                ? null
                : artworkProvider
                    .getArtworkById(selectedMarker.artworkId ?? '');
            final linkedEvent = KubusMarkerOverlayHelpers.resolveLinkedEvent(
              marker: selectedMarker,
              events: context.read<EventsProvider>().events,
            );
            final linkedSubjects = linkedSubjectCoordinator.resolveCached(
              selectedMarker,
            );
            final resolvedEvent = linkedSubjects.event ?? linkedEvent;
            final resolvedExhibition = linkedSubjects.exhibition;
            final canPresentExhibition =
                KubusMarkerOverlayHelpers.canPresentExhibitionForMarker(
              marker: selectedMarker,
              artwork: selectedArtwork,
              event: resolvedEvent,
              exhibition: resolvedExhibition,
            );
            final cardWidth = MapOverlaySizing.resolveMarkerOverlayCardLayout(
              constraints: constraints,
              media: mediaQuery,
              isDesktop: true,
              rightSidebarOpen: _isRightSidebarOpen,
              leftPanelOpen: _isLeftPanelVisible,
            ).width;

            return KubusMarkerOverlayHelpers.estimateCardHeight(
              marker: selectedMarker,
              artwork: selectedArtwork,
              event: resolvedEvent,
              exhibition: resolvedExhibition,
              maxCardHeight: maxHeight,
              cardWidth: cardWidth,
              textScale: mediaQuery.textScaler.scale(100) / 100,
              locale: AppLocalizations.of(context)!.localeName,
              distanceText: KubusMarkerOverlayHelpers.resolveDistanceText(
                l10n: AppLocalizations.of(context)!,
                userLocation: userLocation,
                marker: selectedMarker,
                distance: _distance,
              ),
              venueFactText: venueFactTextForMarker(selectedMarker),
              canPresentExhibition: canPresentExhibition,
              hasSecondaryActions: markerOverlayHasSecondaryActions(
                marker: selectedMarker,
                artwork: selectedArtwork,
                event: resolvedEvent,
                exhibition: resolvedExhibition,
                canPresentExhibition: canPresentExhibition,
                canClaimStreetArt:
                    KubusMarkerOverlayHelpers.canOpenStreetArtClaims(
                  selectedMarker,
                ),
              ),
              stackCount: selection.stackedMarkers.isEmpty
                  ? 1
                  : selection.stackedMarkers.length,
            );
          },
          markerOffset: (() {
            final baseOffset = MapOverlaySizing.resolveMarkerOverlayCardLayout(
              constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 800),
              media: MediaQuery.of(context),
              isDesktop: true,
              rightSidebarOpen: _isRightSidebarOpen,
              leftPanelOpen: _isLeftPanelVisible,
            ).markerOffset;
            final zoomFactor = (cameraZoom / 15.0).clamp(0.5, 1.5);
            return baseOffset * zoomFactor;
          })(),
          horizontalPadding: 0, topPadding: 101, bottomPadding: 64,
          animation:
              overlay_wrapper.KubusMarkerOverlayAnimationConfig.fromMotion(
            mapMotion.overlayReposition,
          ),
          transitionMotion: mapMotion.overlayEnter,
          onLayoutResolved: (resolvedLayout) {
            _handleMarkerOverlayLayoutResolved(selection, resolvedLayout);
          },
          cardBuilder: (context, layout) {
            return _buildMarkerOverlayPositionedCard(
              selection: selection,
              marker: marker!,
              artworkProvider: artworkProvider,
              themeProvider: themeProvider,
              layout: layout,
            );
          },
        ));
  }

  Widget _buildMarkerOverlayPositionedCard({
    required MapMarkerSelectionState selection,
    required ArtMarker marker,
    required ArtworkProvider artworkProvider,
    required ThemeProvider themeProvider,
    required overlay_wrapper.KubusMarkerOverlayLayoutState layout,
  }) {
    final stack = selection.stackedMarkers.isNotEmpty
        ? selection.stackedMarkers
        : <ArtMarker>[marker];
    final count = stack.length;

    final int stackIndex = selection.stackIndex.clamp(
      0,
      math.max(0, count - 1),
    );
    final ArtMarker visibleMarker = stack[stackIndex];
    final Artwork? visibleArtwork = visibleMarker.isExhibitionMarker
        ? null
        : artworkProvider.getArtworkById(visibleMarker.artworkId ?? '');

    return SizedBox(
      width: layout.cardWidth,
      child: RepaintBoundary(
        child: _buildMarkerOverlayCard(
          visibleMarker,
          visibleArtwork,
          themeProvider,
          maxCardHeight: layout.maxCardHeight,
          stackCount: count,
          stackIndex: stackIndex,
          onPreviousStacked: count > 1
              ? () => unawaited(_animateMarkerStackToIndex(stackIndex - 1))
              : null,
          onNextStacked: count > 1
              ? () => unawaited(_animateMarkerStackToIndex(stackIndex + 1))
              : null,
          onSelectStackIndex: count > 1
              ? (i) {
                  unawaited(_animateMarkerStackToIndex(i));
                }
              : null,
          onHorizontalDragEnd: count > 1
              ? (details) {
                  final velocityX = details.primaryVelocity ??
                      details.velocity.pixelsPerSecond.dx;
                  if (!velocityX.isFinite || velocityX.abs() < 120) {
                    return;
                  }
                  if (velocityX < 0) {
                    unawaited(_animateMarkerStackToIndex(stackIndex + 1));
                  } else {
                    unawaited(_animateMarkerStackToIndex(stackIndex - 1));
                  }
                }
              : null,
        ),
      ),
    );
  }

  @override
  String get claimSourceScreen => 'desktop_map_marker_claim';

  @override
  bool get claimLeftWithRoute => false;

  @override
  bool isCurrentMarkerOpenRequest(ArtMarker marker, int? requestId) {
    if (!mounted) return false;
    if (requestId == null) return true;
    if (requestId != markerOpenRequestId) return false;
    if (!mapUiStateCoordinator.isSurfaceRevisionCurrent(
      _markerOpenSurfaceRevision,
    )) {
      return false;
    }
    final selectedMarkerId = kubusMapController.selectedMarkerId;
    return selectedMarkerId == null || selectedMarkerId == marker.id;
  }

  @override
  void noteMarkerOpen() =>
      _markerOpenSurfaceRevision = mapUiStateCoordinator.value.surfaceRevision;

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
      // Orphaned or unreachable event: dock marker information into the same
      // detail panel instead of opening the obsolete popup.
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    unawaited(eventsProvider.loadEventExhibitions(fetched.id));
    _presentEventDetails(fetched);
  }

  @override
  Future<void> openMarkerDetail(
    ArtMarker marker,
    Artwork? artwork, {
    required int requestId,
  }) async {
    final resolvedArtwork = await _ensureLinkedArtworkLoaded(
      marker,
      initial: artwork,
    );
    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (resolvedArtwork == null) {
      await openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    await openMarkerWithArrival(
      marker,
      () => _presentArtworkDetails(resolvedArtwork),
    );
  }

  @override
  Future<void> presentExhibitionFromMarker(
    NavigatorState navigator,
    ArtMarker marker,
    String exhibitionId,
    Exhibition fetched,
  ) async {
    final exhibitions = context.read<ExhibitionsProvider>();
    await openMarkerWithArrival(
      marker,
      () => _presentExhibitionDetails(fetched),
    );
    // POAP is optional and hydrates into the already-open side panel. A
    // missing badge must not delay or suppress exhibition details.
    unawaited(
      exhibitions
          .fetchExhibitionPoap(exhibitionId)
          .catchError((Object error, StackTrace _) {
        if (kDebugMode) {
          debugPrint('$debugLabel: exhibition POAP fetch failed: $error');
        }
        return null;
      }),
    );
  }

  Future<void> _claimSelectedExhibitionPoap(String exhibitionId) async {
    if (_isClaimingSelectedExhibitionPoap) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final attestationProvider = context.read<AttestationProvider>();

    setState(() {
      _isClaimingSelectedExhibitionPoap = true;
    });

    try {
      final status = await exhibitionsProvider.claimExhibitionPoap(
        exhibitionId,
      );
      if (!mounted) return;
      if (status == null) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.exhibitionDetailPoapClaimFailedToast)),
          tone: KubusSnackBarTone.warning,
          overMap: true,
        );
        return;
      }

      unawaited(attestationProvider.refresh(force: true));
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailPoapClaimSuccessToast)),
        tone: KubusSnackBarTone.success,
        overMap: true,
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailPoapClaimFailedToast)),
        tone: KubusSnackBarTone.error,
        overMap: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isClaimingSelectedExhibitionPoap = false;
        });
      }
    }
  }

  /// Reads the artwork behind a marker. It never opens the panel: opening is
  /// the caller's step, or the arrival would find the panel already there.
  Future<Artwork?> _ensureLinkedArtworkLoaded(
    ArtMarker marker, {
    Artwork? initial,
  }) async {
    if (marker.isExhibitionMarker) return initial;
    Artwork? resolvedArtwork = initial;
    final artworkProvider = context.read<ArtworkProvider>();

    final artworkId = marker.artworkId;
    if (artworkId != null && artworkId.isNotEmpty) {
      resolvedArtwork ??= artworkProvider.getArtworkById(artworkId);

      if (resolvedArtwork == null) {
        try {
          await artworkProvider.fetchArtworkIfNeeded(artworkId);
          resolvedArtwork = artworkProvider.getArtworkById(artworkId);
          if (mounted && kubusMapController.selectedMarkerId == marker.id) {
            setState(() {});
          }
        } catch (e) {
          AppConfig.debugPrint(
            'DesktopMapScreen: failed to fetch artwork $artworkId for marker ${marker.id}: $e',
          );
        }
      }
    }

    resolvedArtwork ??= _artworkFromMarkerMetadata(marker);
    if (resolvedArtwork != null) {
      if (artworkProvider.getArtworkById(resolvedArtwork.id) == null) {
        artworkProvider.addOrUpdateArtwork(resolvedArtwork);
      }
      if (mounted && kubusMapController.selectedMarkerId == marker.id) {
        setState(() {});
      }
    }

    return resolvedArtwork;
  }

  @override
  Future<void> openMarkerWithArrival(
    ArtMarker marker,
    FutureOr<Object?> Function() openDestination,
  ) =>
      KubusArrival.open(
        context: context,
        origin: markerArrivalOrigin(),
        drawing: markerArrivalDrawing(marker),
        openDestination: openDestination,
        finishOnDestinationReturn: false,
      );

  Future<void> _prefetchStackArtworkData(List<ArtMarker> markers) async {
    if (!mounted || markers.isEmpty) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final tasks = <Future<void>>[];

    for (final marker in markers) {
      if (marker.isExhibitionMarker) continue;
      final artworkId = (marker.artworkId ?? '').trim();
      if (artworkId.isEmpty ||
          artworkProvider.getArtworkById(artworkId) != null) {
        continue;
      }
      tasks.add(
        artworkProvider
            .fetchArtworkIfNeeded(artworkId)
            .then((_) {})
            .catchError((
          Object error,
          StackTrace _,
        ) {
          AppConfig.debugPrint(
            'DesktopMapScreen: failed to prefetch artwork $artworkId for marker ${marker.id}: $error',
          );
        }),
      );
    }

    if (tasks.isEmpty) return;
    await Future.wait(tasks, eagerError: false);
  }

  /// Docks the shared generic marker-detail surface into the left panel.
  ///
  /// Used whenever a marker has no canonical linked entity to open (missing
  /// subject id, orphaned reference, 404, or a failed fetch). Renders the same
  /// [MarkerInfoDetailSections] as the mobile full-detail page. The obsolete
  /// marker-info alert dialog is gone: a hydration failure must never bypass the
  /// marker card into a popup.
  @override
  Future<void> openMarkerInfoDetail(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
    int? requestId,
  }) async {
    if (!isCurrentMarkerOpenRequest(marker, requestId)) return;
    _presentMarkerInfoDetails(
      marker,
      artwork: artwork,
      event: event,
      exhibition: exhibition,
    );
  }

  bool _presentMarkerInfoDetails(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
  }) {
    if (!mapUiStateCoordinator.openMarkerDetails()) return false;
    safeSetState(() {
      _selectedMarkerInfo = _MarkerInfoPanelSelection(
        marker: marker,
        artwork: artwork,
        event: event,
        exhibition: exhibition,
      );
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedEvent = null;
    });
    return true;
  }

  Widget _buildMarkerInfoDetailPanel(ThemeProvider themeProvider) {
    final selected = _selectedMarkerInfo;
    if (selected == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final marker = selected.marker;
    final detail = resolveMarkerInfoDetail(
      marker: marker,
      l10n: l10n,
      artwork: selected.artwork,
      event: selected.event,
      exhibition: selected.exhibition,
      distanceLabel: KubusMarkerOverlayHelpers.resolveDistanceText(
        l10n: AppLocalizations.of(context)!,
        userLocation: userLocation,
        marker: marker,
        distance: _distance,
      ),
      linkedSubjectUnavailable: isMarkerOverlayLinkedSubjectUnavailable(marker),
    );

    return MarkerInfoDetailPanel(
      detail: detail,
      artwork: selected.artwork,
      accentColor: resolveArtMarkerColor(marker, themeProvider),
      closeAccentColor: themeProvider.accentColor,
      onClose: _closeDesktopMarkerDetails,
      actions: <MarkerInfoDetailAction>[
        if (MapDestination.isValidCoordinate(marker.position))
          MarkerInfoDetailAction(
            icon: Icons.directions,
            label: l10n.commonNavigate,
            tooltip: l10n.commonGetDirections,
            semanticsLabel: l10n.artDetailNavigateToTitle(detail.title),
            onTap: () => unawaited(
              MapDestination(
                id: marker.id,
                title: detail.title,
                position: marker.position,
              ).showNavigationOptions(context),
            ),
          ),
        if (markerCanBeShared(marker))
          MarkerInfoDetailAction(
            icon: Icons.share_outlined,
            label: l10n.commonShare,
            tooltip: l10n.commonShare,
            semanticsLabel: l10n.commonShare,
            onTap: () {
              ShareService().showShareSheet(
                context,
                target: ShareTarget.marker(
                  markerId: marker.id,
                  title: marker.name,
                ),
                sourceScreen: 'desktop_map_marker_info',
              );
            },
          ),
      ],
    );
  }

  MarkerSubjectData _snapshotMarkerSubjectData() => _subjectLoader.snapshot();

  Future<MarkerSubjectData?> _refreshMarkerSubjectData({bool force = false}) {
    return _subjectLoader.refresh(force: force);
  }

  Future<void> _prefetchMarkerSubjects() async {
    try {
      await _refreshMarkerSubjectData(force: true);
    } catch (e) {
      AppConfig.debugPrint('DesktopMapScreen: subject prefetch failed: $e');
    }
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
    final pendingPosition = position ?? _pendingMarkerLocation ?? cameraCenter;
    final validPendingPosition =
        isValidMapCoordinate(pendingPosition) ? pendingPosition : null;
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
      actionLabel: l10n.mapCreateMarkerHereTooltip.toLowerCase(),
      returnRoute: '/map',
      actionType: PendingActionType.addMarker,
      targetType: PendingActionTargetType.marker,
      targetId: pendingTargetId,
      targetLabel: l10n.mapCreateMarkerHereTooltip,
      sourceScreen: 'desktop_map_add_marker',
      returnArguments: returnArguments,
    );
    if (!authenticated || !mounted || !accountStillCurrent()) {
      if (resumedIntent != null && (!mounted || !accountStillCurrent())) {
        unawaited(pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }

    final targetPosition = position ?? _pendingMarkerLocation ?? cameraCenter;
    kubusMapController.dismissSelection();
    final subjectData = await _refreshMarkerSubjectData(force: true) ??
        _snapshotMarkerSubjectData();
    if (!mounted || !accountStillCurrent()) return;
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && (!isRouteVisible || !_shellVisible)) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted ||
            !accountStillCurrent() ||
            !isRouteVisible ||
            !_shellVisible) {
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

    if (!mapUiStateCoordinator.beginCreateMarker()) return;
    mapTargetCoordinator.cancel();
    _createMarkerAccountStillCurrent = accountStillCurrent;
    kubusMapController.dismissSelection();
    safeSetState(() {
      _createMarkerSubjectData = subjectData;
      _createMarkerAllowedTypes = allowedSubjectTypes;
      _createMarkerInitialType = initialSubjectType;
      _createMarkerPosition = targetPosition;
      _rightSidebarContent = _RightSidebarContent.createMarker;
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
  }

  Future<bool?> _createMarkerAtPosition({
    required LatLng position,
    required MapMarkerFormResult form,
    required bool Function() isAccountCurrent,
    required VoidCallback onExhibitionLinkFailed,
  }) async {
    if (!mounted || !isAccountCurrent()) return null;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: isAccountCurrent,
    );
    if (!signerReady || !mounted || !isAccountCurrent()) return null;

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
      if (mounted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.mapMarkerCreateFailedToast)),
          tone: KubusSnackBarTone.error,
          overMap: true,
        );
      }
      AppConfig.debugPrint(
        'DesktopMapScreen: marker creation failed'
        '${error == null ? '' : ': $error'}',
      );
      return false;
    }

    if (!mounted || !isAccountCurrent()) return null;
    if (outcome.exhibitionLinkFailed) onExhibitionLinkFailed();
    setState(() {
      _pendingMarkerLocation = null;
      artMarkers.add(marker);
    });
    return true;
  }
}
