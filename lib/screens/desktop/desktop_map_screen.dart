import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../features/map/telemetry/map_engagement_tracker.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/shared/map_marker_read.dart';
import '../../features/map/shared/marker_signer_ready.dart';
import '../../features/map/shared/map_target_marker_read_state.dart';
import '../../providers/themeprovider.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/attestation_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/presence_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/walking_navigation_provider.dart';
import '../../providers/tile_providers.dart';
import '../../providers/profile_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../models/artwork.dart';
import '../../models/public_venue_projection.dart';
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
import '../../services/guest_session_service.dart';
import '../../services/telemetry/telemetry_service.dart';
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
import '../../widgets/map/marker_model.dart';
import '../../services/map_marker_service.dart';
import '../../services/public_fallback_service.dart';
import '../../services/ar_service.dart';
import '../../services/walking_location_service.dart';
import '../../services/walking_navigation_diagnostics.dart';
import '../../utils/keyboard_activation_tracker.dart';
import '../../utils/map_destination_actions.dart';
import '../../utils/map_marker_subject_loader.dart';
import '../../utils/map_perf_tracker.dart';
import '../../utils/map_performance_debug.dart';
import '../../utils/map_marker_helper.dart';
import '../../utils/art_marker_list_diff.dart';
import '../../utils/debouncer.dart';
import '../../utils/poap_eligibility.dart';
import '../../utils/presence_marker_visit.dart';
import '../../utils/map_viewport_utils.dart';
import '../../utils/geo_bounds.dart';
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
import '../../features/map/shared/map_marker_collision_config.dart';
import '../../features/map/shared/map_screen_constants.dart';
import '../../features/map/shared/map_initial_viewport.dart';
import '../../features/map/shared/map_recenter_controller.dart';
import '../../features/map/shared/map_recenter_feedback.dart';
import '../../features/map/navigation/map_shell_request.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../features/map/navigation/walking_navigation_map_coordinator.dart';
import '../../features/map/shared/map_artwork_filtering.dart';
import '../../features/map/shared/map_marker_filtering.dart';
import '../../features/map/controller/map_overview_controller.dart';
import '../../features/map/shared/map_spatial_framing.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../models/map_marker_overview.dart';
import '../../features/map/shared/map_marker_overlay_actions.dart';
import '../../features/map/shared/gang_venue.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../features/map/shared/map_marker_selection_resolver.dart';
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
import '../../features/map/engine/kubus_map_marker_sync_engine.dart';
import '../../features/map/session/kubus_map_session_memory.dart';
import '../../features/map/shared/map_marker_lod.dart';
import '../../features/map/shared/map_marker_regroup_gate.dart';
import '../../features/map/shared/marker_overlay_card_metrics.dart';
import '../../features/map/tutorial/map_tutorial_coordinator.dart';
import '../../utils/design_tokens.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/kubus_map_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_distance_format.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/tutorial/interactive_tutorial_overlay.dart';
import '../../widgets/tutorial/tutorial_overlay_controller.dart';
import '../../widgets/tutorial/tutorial_overlay_scope.dart';
import '../../widgets/map/controls/kubus_map_primary_controls.dart'
    show KubusMapPrimaryControlsLayout;
import '../../widgets/map/filters/kubus_map_constraint_strip.dart';
import '../../widgets/map/filters/kubus_map_filter_content.dart';
import '../../widgets/map/discovery/kubus_discovery_path_card.dart'
    show KubusDiscoveryExpansionDirection;
import '../../widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/map/dialogs/street_art_claims_dialog.dart';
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
import '../../widgets/map/map_record_drawing.dart';
import '../../widgets/map/panels/kubus_detail_panel.dart';
import '../../features/map/nearby/nearby_art_controller.dart';
import '../../features/map/nearby/nearby_results.dart';
import '../../features/map/nearby/public_programme_flag_tracker.dart';
import '../../features/map/nearby/public_programme_flags.dart';
import '../../features/map/nearby/public_programme_viewport_loader.dart';
import '../../widgets/map/nearby/kubus_nearby_art_panel.dart';
import '../../widgets/map/nearby/kubus_nearby_art_panel_states.dart';
import '../map_core/map_marker_interaction_controller.dart';
import '../map_core/marker_visual_sync_coordinator.dart';
import '../map_core/map_camera_controller.dart';
import '../map_core/map_data_coordinator.dart';
import '../map_core/map_ui_state_coordinator.dart';
import '../map_core/map_marker_render_coordinator.dart';
import '../../providers/task_provider.dart';
import '../../models/task.dart';
import '../../widgets/map/kubus_activation_prompt_card.dart';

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

class _MapTutorialReadiness {
  const _MapTutorialReadiness({
    required this.ready,
    required this.reason,
    required this.signature,
    required this.bindings,
    this.firstTargetRect,
  });

  final bool ready;
  final String reason;
  final String signature;
  final List<MapTutorialStepBinding> bindings;
  final Rect? firstTargetRect;
}

class _MapTutorialTargetRectResult {
  const _MapTutorialTargetRectResult.ready([this.rect])
      : ready = true,
        reason = 'ready';

  const _MapTutorialTargetRectResult.notReady(this.reason)
      : ready = false,
        rect = null;

  final bool ready;
  final String reason;
  final Rect? rect;
}

@visibleForTesting
DateTime? desktopMapArtworkCreatedAt(Artwork artwork) =>
    artwork.hasCreatedAt ? artwork.createdAt : null;

class DesktopMapScreen extends StatefulWidget implements KubusIslandAware {
  final LatLng? initialCenter;
  final double? initialZoom;
  final bool autoFollow;
  final String? initialMarkerId;
  final String? initialArtworkId;
  final String? initialSubjectId;
  final String? initialSubjectType;
  final String? initialTargetLabel;
  final WalkingNavigationIntent? walkingNavigationIntent;
  final WalkingLocationApi? walkingLocationApi;

  const DesktopMapScreen({
    super.key,
    this.initialCenter,
    this.initialZoom,
    this.autoFollow = true,
    this.initialMarkerId,
    this.initialArtworkId,
    this.initialSubjectId,
    this.initialSubjectType,
    this.initialTargetLabel,
    this.walkingNavigationIntent,
    this.walkingLocationApi,
  });

  @override
  State<DesktopMapScreen> createState() => _DesktopMapScreenState();
}

class _DesktopMapScreenState extends State<DesktopMapScreen>
    with
        WidgetsBindingObserver,
        TickerProviderStateMixin,
        RouteAware,
        MapShellReceiver<DesktopMapScreen>
    implements KubusMapMarkerSyncHost {
  final MapPerfTracker _perf = MapPerfTracker('DesktopMapScreen');

  late final KubusMapController _kubusMapController;
  late final MapMarkerInteractionController _markerInteractionController;
  late final MapEngagementTracker _mapEngagement = MapEngagementTracker(
    onEngaged: (kind) => unawaited(
      TelemetryService().trackMapEngaged(kind: kind).catchError((_) {}),
    ),
  );
  late final MapCameraController _mapCameraController;
  late final MarkerVisualSyncCoordinator _markerVisualSyncCoordinator;
  late final MapDataCoordinator _mapDataCoordinator;
  late final NearbyArtController _nearbyArtController;
  List<PublicVenueProjection> _programmeVenues = const [];
  bool _programmeReadHasSettled = false;
  bool _programmeReadInFlight = false;
  int? _settledNearbyCount;
  bool _nearbyCountSnapshotScheduled = false;
  // What each venue's programme looks like on its institution marker (see
  // public_programme_flags.dart). Applied to the loaded markers only inside
  // the visible-marker computation; the loaded marker list itself is not
  // touched, so a viewport refresh can never lose or duplicate a flag.
  Map<String, ProgrammeFlags> _programmeFlags =
      const <String, ProgrammeFlags>{};
  final ProgrammeFlagDecorator _programmeFlagDecorator =
      ProgrammeFlagDecorator();
  // Recomputes the flags from the loaded venues as the clock passes the start
  // or end of a programme, and decides what a failed read does to them.
  late final ProgrammeFlagsTracker _programmeFlagsTracker;
  late final PublicProgrammeViewportLoader _programmeViewportLoader;
  late final MapMarkerLinkedSubjectCoordinator _linkedSubjectCoordinator;
  late final MapUiStateCoordinator _mapUiStateCoordinator;
  late final MapMarkerRenderCoordinator _renderCoordinator;
  final KubusMapBackdropHostController _mapBackdropHostController =
      KubusMapBackdropHostController();

  ml.MapLibreMapController? _mapController;
  ml.MapLibreMapController? _deactivateDetachedMapController;

  MapLayersManager? _layersManager;
  final ValueNotifier<GangTipOverlayCardLayout?> _gangTipCardLayout =
      ValueNotifier<GangTipOverlayCardLayout?>(null);
  late AnimationController _animationController;
  late AnimationController _panelController;
  final MapMarkerService _mapMarkerService = MapMarkerService();
  late final KubusMapMarkerCreationCoordinator _markerCreationCoordinator =
      KubusMapMarkerCreationCoordinator(mapMarkerService: _mapMarkerService);

  Artwork? _selectedArtwork;
  Exhibition? _selectedExhibition;
  KubusEvent? _selectedEvent;

  /// Generic marker information docked into the left detail panel when a
  /// marker has no canonical linked entity to open.
  _MarkerInfoPanelSelection? _selectedMarkerInfo;
  _MarkerOverlayMode _markerOverlayMode = _MarkerOverlayMode.anchored;
  bool _markerStackPagerSyncing = false;
  final PageController _markerStackPageController = PageController();
  int _lastMarkerOverlayNudgeSelectionToken = -1;
  KubusMapFilterState _filterState = KubusMapFilterState.defaults();
  bool _isometricViewEnabled = MapViewModePrefs.enabled;
  bool _isClaimingSelectedExhibitionPoap = false;

  double get _effectiveSearchRadiusKm => _filterState.nearMeRadiusKm;

  // Interactive onboarding tutorial (coach marks)
  final GlobalKey _tutorialMapKey = GlobalKey();
  final GlobalKey _tutorialSearchKey = GlobalKey();
  final GlobalKey _tutorialSearchPanelKey = GlobalKey();
  final GlobalKey _tutorialFilterChipsKey = GlobalKey();
  final GlobalKey _tutorialFiltersButtonKey = GlobalKey();
  final GlobalKey _tutorialNearbyButtonKey = GlobalKey();
  LatLng? _pendingMarkerLocation;
  bool _mapReady = false;
  double _cameraZoom = 13.0;
  int _lastCameraZoomBucket = MapViewportUtils.zoomBucket(13.0);
  List<ArtMarker> _artMarkers = [];
  bool _isLoadingMarkers = false; // Tracks the latest marker request
  bool _filterRequestFailed = false;

  /// Where the last read around the person failed, for what is still asked.
  LatLng? _nearReadFailedAt;
  bool _filterLoading = false;
  bool _hasReadMarkers = false;

  /// The world view was drawn since the last read of a place: the records held
  /// describe an earlier view and are not listed.
  bool _viewListStale = false;

  /// Whether what the list holds was read around the visitor, not for a view.
  bool _listReadNear = false;

  /// Whether the read in flight is one around the person, not of a view.
  bool _readingNear = false;

  /// What the Nearby surfaces may say. A notifier, so a read redraws only them.
  final ValueNotifier<MapMarkerRead> _markerRead =
      ValueNotifier<MapMarkerRead>(MapMarkerRead.reading);
  final MapMarkerReadGate _markerReadGate = MapMarkerReadGate();

  /// Why the latest location request brought no position; null while one the
  /// visitor asked for runs, and after a position.
  WalkingLocationAccessStatus? _locationFailure;

  /// What Filters may count: nothing while the view's records are not those
  /// read last (nothing read yet, the world view, no location).
  int? get _saidResultCount =>
      !_hasReadMarkers || _viewListStale || _overviewController.isActive
          ? null
          : _computeVisibleMarkers().length;

  MapLocationProblem? get _locationProblem {
    final status = _locationFailure;
    if (status == null) return null;
    final said = MapRecenterFeedback.describe(
      AppLocalizations.of(context)!,
      status: status,
      api: _walkingLocationApi,
      onRetry: () => unawaited(_refreshUserLocation(requestPermission: true)),
    );
    return MapLocationProblem(
      message:
          MapRecenterFeedback.blockedInBrowser(status) ? said.message : null,
      actionLabel: said.label,
      action: said.action,
      lookAround: () => _handleFilterStateChanged(
          _filterState.withScope(KubusMapScope.currentViewport)),
    );
  }

  bool _checkingServer = false;

  /// Retry in the Near list. An unreachable server is checked first, as often
  /// as recovery needs; once it is back the mode listener reads the places.
  Future<void> _retryNearby() async {
    final fallback = PublicFallbackService();
    if (!fallback.isIpfsFallbackMode) {
      return _loadMarkersForCurrentView(force: true);
    }
    _checkingServer = true;
    _publishMarkerRead();
    await fallback.checkRecovery();
    _checkingServer = false;
    _publishMarkerRead();
  }

  void _publishMarkerRead() {
    void publish() {
      if (!mounted) return;
      final noLocation = _filterState.scope == KubusMapScope.nearMe &&
          _userLocation == null &&
          _locationFailure != null;
      if (_overviewController.isActive || noLocation) {
        _viewListStale = true;
        // The number of the city left behind says nothing about the next one.
        _settledNearbyCount = null;
      }
      final hasRead =
          _hasReadMarkers && (!_viewListStale || _overviewController.isActive);
      // No read is made while the server is away: whatever still waits for
      // one has failed, unless the server is being checked right now.
      final offline = PublicFallbackService().isIpfsFallbackMode;
      _markerRead.value = resolveMapMarkerRead(
        loading: _isLoadingMarkers,
        pending: _checkingServer || (_markerReadGate.isWaiting && !offline),
        readingNear: _readingNear,
        scope: _filterState.scope,
        failed: _filterRequestFailed ||
            (offline && (_markerReadGate.isWaiting || !hasRead)),
        hasRead: hasRead,
        overview: _overviewController.isActive,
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

  int _markerRequestId = 0;
  bool _lastObservedIpfsFallbackMode = false;
  MarkerSubjectLoader get _subjectLoader => MarkerSubjectLoader(context);
  StreamSubscription<CompassEvent>? _compassSubscription;
  Timer? _headingExpiryTimer;
  double? _deviceHeading;
  LatLng? _userLocation;
  double? _userLocationAccuracyMeters;
  int? _userLocationTimestampMs;
  bool _autoFollow = true;
  late final MapRecenterController _recenter = MapRecenterController(
    acquire: ({required bool requestPermission}) =>
        _acquireUserFix(requestPermission: requestPermission),
    isFollowing: () => _autoFollow,
    setFollowing: (value) {
      _kubusMapController.setAutoFollow(value);
      _safeSetState(() => _autoFollow = value);
    },
    moveCamera: (target) =>
        unawaited(_moveCamera(target, math.max(_effectiveZoom, 15))),
    cameraDuration: () => KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand.duration,
    reportUnavailable: (status) {
      if (!mounted) return;
      MapRecenterFeedback.showUnavailable(
        context,
        status: status,
        api: _walkingLocationApi,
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
          _mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.nearby ||
          _mapUiStateCoordinator.value.suspendedSurface ==
              MapContextSurface.nearby) {
        _closeNearbyArtPanel();
      }
      _kubusMapController.dismissSelection();
    },
  );
  _RightSidebarContent? _rightSidebarContent;
  bool get _showFiltersPanel =>
      _mapUiStateCoordinator.value.contextSurface == MapContextSurface.filters;
  bool get _isDiscoveryExpanded =>
      _mapUiStateCoordinator.value.contextSurface ==
      MapContextSurface.discovery;
  bool get _isNearbyPanelOpen =>
      _rightSidebarContent == _RightSidebarContent.nearby &&
      mapContextKeepsNearbyRailMounted(_mapUiStateCoordinator.value);

  bool get _isCreateMarkerPanelOpen =>
      _mapUiStateCoordinator.value.contextSurface ==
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
  late final WalkingLocationApi _walkingLocationApi;
  late final WalkingNavigationLocationCoordinator _walkingLocationCoordinator;
  bool _isAppForeground = true;
  bool _isRouteVisible = true;
  bool _shellVisible = true;
  Object? _publicMarkerUrlClaim;
  String? _publicMarkerUrlClaimId;
  String? _publicMarkerUrlLanguage;
  PageRoute<dynamic>? _subscribedRoute;
  PendingActionProvider? _pendingActionProvider;
  PendingActionIntent? _refusedMapEntryIntent;
  String? _refusedMapEntryAccountKey;
  int _lastHandledPendingActionRevision = 0;
  bool _openMapEntryResumeInFlight = false;
  bool Function()? _createMarkerAccountStillCurrent;
  int _markerOpenRequestId = 0;
  int _markerOpenSurfaceRevision = -1;
  bool _pendingMarkerRefresh = false;
  bool _pendingMarkerRefreshForce = false;
  late LatLng _cameraCenter;
  LatLng? _lastMarkerFetchCenter;
  DateTime? _lastMarkerFetchTime;
  GeoBounds? _loadedViewportBounds;
  int? _loadedViewportZoomBucket;
  bool _initialLocaleViewportApplied = false;
  bool _openingLocationPending = true;
  KubusMapSessionMemory? _sessionMemory;
  ArtMarker? _pendingRestoreMarker;
  bool _initialLocaleResolved = false;
  LatLng? _pendingTargetMarkerLoad;
  int? _pendingTargetMarkerLoadRequest;
  Completer<void>? _pendingTargetMarkerLoadCompleter;
  final MapTargetMarkerReadState _targetMarkerReadState =
      MapTargetMarkerReadState();
  double _lastBearing = MapViewModePrefs.initialBearing;
  double _lastPitch = MapViewModePrefs.initialPitch;
  DateTime _lastCameraUpdateTime = DateTime.now();
  static const Duration _cameraUpdateThrottle =
      MapScreenConstants.cameraUpdateThrottle; // ~60fps
  bool _styleInitialized = false;

  /// Off while a 3D stage holds the large canvas (a tablet's browser).
  bool _mapViewMounted = true;
  bool _styleInitializationInProgress = false;
  WalkingNavigationIntent? _walkingIntent;
  WalkingNavigationProvider? _walkingNavigationProvider;
  WalkingNavigationSessionLease? _walkingNavigationLease;
  WalkingNavigationMapCoordinator? _walkingNavigationMapCoordinator;
  bool _walkingSessionStartScheduled = false;
  int _styleEpoch = 0;
  final Set<String> _registeredMapImages = <String>{};
  final Set<String> _managedLayerIds = <String>{};
  final Set<String> _managedSourceIds = <String>{};
  final Debouncer _radiusChangeDebouncer = Debouncer();
  late final ValueNotifier<Offset?> _selectedMarkerAnchorNotifier;
  late final MapTargetCoordinator _mapTargetCoordinator;
  late final KubusMapOverviewController _overviewController =
      KubusMapOverviewController(
    fetch: (bounds, zoom) =>
        _mapMarkerService.loadMarkerOverview(bounds: bounds, zoom: zoom),
  );
  String? _directTargetMarkerId;
  // Shared constants – canonical values live in MapScreenConstants.
  static const String _markerSourceId = MapScreenConstants.markerSourceId;
  static const String _markerLayerId = MapScreenConstants.markerLayerId;
  static const String _cubeLayerId = MapScreenConstants.cubeLayerId;
  static const String _cubeIconLayerId = MapScreenConstants.cubeIconLayerId;
  static const String _locationSourceId = MapScreenConstants.locationSourceId;
  static const String _locationLayerId = MapScreenConstants.locationLayerId;
  static const String _pendingSourceId = MapScreenConstants.pendingSourceId;
  static const double _markerRefreshDistanceMeters =
      MapScreenConstants.markerRefreshDistanceMeters;
  static const Duration _markerRefreshInterval =
      MapScreenConstants.markerRefreshInterval;

  late final KubusSearchController _mapSearchController;
  final FocusNode _mapSearchFocusNode = FocusNode(
    debugLabel: 'desktop_map_search',
  );
  late final MapViewPreferencesController _mapViewPreferencesController;
  late final MapTutorialCoordinator _mapTutorialCoordinator;
  TutorialOverlayController? _tutorialOverlayController;
  bool _mapTutorialConfigureScheduled = false;
  bool _mapTutorialStartScheduled = false;
  String? _lastMapTutorialBindingSignature;
  int _mapTutorialOwnerGeneration = 0;
  int _mapTutorialStartAttempts = 0;
  Timer? _mapTutorialStartRetryTimer;
  static const int _maxMapTutorialStartAttempts = 20;
  static const Duration _mapTutorialStartRetryDelay = Duration(
    milliseconds: 100,
  );
  bool _pendingSafeSetState = false;
  int _debugMarkerTapCount = 0;
  late final KubusMapMarkerSyncEngine _markerSyncEngine =
      KubusMapMarkerSyncEngine(this);

  // --- KubusMapMarkerSyncHost ---------------------------------------------
  @override
  ml.MapLibreMapController? get mapController => _mapController;
  @override
  MapLayersManager? get layersManager => _layersManager;
  @override
  bool get styleInitialized => _styleInitialized;
  @override
  bool get hostMounted => mounted;
  @override
  BuildContext get hostContext => context;
  @override
  Set<String> get managedSourceIds => _managedSourceIds;
  @override
  String get markerSourceId => _markerSourceId;
  @override
  KubusMapController get kubusMapController => _kubusMapController;
  @override
  Set<String> get registeredMapImages => _registeredMapImages;
  @override
  double get syncZoom => _cameraZoom;
  @override
  double get clusterTopologyZoom => _regroupGate.topologyZoomFor(_cameraZoom);
  @override
  MapMarkerOverview? get markerOverview =>
      PublicFallbackService().isIpfsFallbackMode
          ? null
          : _overviewController.drawableOverview;

  /// The overview can express the content-layer toggles but not filters that
  /// depend on per-artwork state, so those fall back to detailed markers.
  bool get _overviewAllowedByFilters =>
      _filterState.discoveryStatus == KubusMapDiscoveryStatus.all &&
      !_filterState.arOnly &&
      !_filterState.favoritesOnly &&
      _mapSearchController.state.query.trim().isEmpty;
  @override
  double get clusterMaxZoom => _clusterMaxZoom;
  @override
  bool get sortClustersBySizeDesc => false;
  @override
  String get debugLabel => 'DesktopMapScreen';
  @override
  int clusterGridLevelForZoom(double zoom) => _clusterGridLevelForZoom(zoom);
  @override
  double markerPixelRatio() => _markerPixelRatio();
  @override
  Color resolveArtMarkerBaseColor(
    ArtMarker marker,
    ThemeProvider themeProvider,
  ) =>
      _resolveArtMarkerColor(marker, themeProvider);
  @override
  void onMarkerSourceWrite() => _debugMarkerSourceWriteCount += 1;

  @override
  void requestMarkerResync() => _requestMarkerVisualSync(force: true);
  @override
  Future<void> afterMarkerSync(ThemeProvider themeProvider) async {}
  // -------------------------------------------------------------------------

  int _debugMarkerSourceWriteCount = 0;
  int _webResizeRecoveryToken = 0;

  late AnimationController _ambientMarkerController;

  final GlobalKey _mapViewKey = GlobalKey();
  bool? _lastAppliedMapThemeDark;
  int? _lastAppliedMapAccentArgb;
  bool _themeResyncScheduled = false;

  bool get _hasLeftDetailPanel =>
      _mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.markerDetails &&
      (_selectedArtwork != null ||
          _selectedExhibition != null ||
          _selectedEvent != null ||
          _selectedMarkerInfo != null);

  bool get _isLeftPanelVisible => _hasLeftDetailPanel || _showFiltersPanel;

  static const double _clusterMaxZoom = MapScreenConstants.clusterMaxZoom;
  static const int _markerVisualSyncThrottleMs =
      MapScreenConstants.markerVisualSyncThrottleMs;
  final KubusMarkerRegroupGate _regroupGate = KubusMarkerRegroupGate();

  String _selectedSort = 'distance';
  final ArtworkCommentsPanelController _mapCommentsPanelController =
      ArtworkCommentsPanelController();

  // Marker type layer visibility - same as mobile for parity
  Map<ArtMarkerType, bool> get _markerLayerVisibility => <ArtMarkerType, bool>{
        for (final type in ArtMarkerType.values)
          type: _filterState.visibleContentLayers.contains(type),
      };

  void _dismissMapContext() {
    _mapUiStateCoordinator.dismissToMap();
    _kubusMapController.dismissSelection();
    _safeSetState(() {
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
    _askedForPlace = _askedForPlace ||
        walking != null ||
        request.target.hasIdentity ||
        request.target.preferredPosition != null;
    _mapTargetCoordinator.cancel();
    _yieldFollowToDeliberateCamera();
    _initialLocaleViewportApplied = true;
    _mapSearchFocusNode.unfocus();
    _pendingInitialNearbyPanelOpen = false;
    _mapSearchController.dismissOverlay();
    DesktopShellScope.of(context)?.closeFunctionsPanel();
    _dismissMapContext();
    if (_walkingIntent != null) _releaseWalking();
    final target = request.target;
    setState(() {
      _walkingIntent = walking;
      _autoFollow = request.autoFollow;
      if (walking != null) _isometricViewEnabled = true;
    });
    _kubusMapController.setAutoFollow(_autoFollow);
    if (walking == null && target.hasIdentity) {
      unawaited(_mapTargetCoordinator.submit(target));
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
    _walkingNavigationProvider = provider;
    _walkingNavigationLease ??= provider.start(intent);
    final lease = _walkingNavigationLease;
    if (lease == null) {
      _walkingNavigationProvider = null;
      setState(() => _walkingIntent = null);
      return;
    }
    unawaited(_refreshUserLocation(requestPermission: true));
  }

  void _releaseWalking() {
    final navigation = _walkingNavigationProvider;
    unawaited(_walkingLocationCoordinator.stop());
    if (navigation != null && navigation.stopOwned(_walkingNavigationLease)) {
      // Removing the binding also removes its scheduled idle update. Clear
      // the line now while this controller still owns the map.
      _walkingNavigationMapCoordinator?.resumeFollow();
      unawaited(_walkingNavigationMapCoordinator?.sync(navigation));
    }
    _walkingNavigationLease = null;
    _walkingNavigationProvider = null;
    _walkingIntent = null;
    _isometricViewEnabled =
        _mapViewPreferencesController.value.isometricViewEnabled;
  }

  @override
  void didUpdateWidget(covariant DesktopMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final center = widget.initialCenter;
    final cameraChanged = oldWidget.initialCenter != center ||
        oldWidget.initialZoom != widget.initialZoom;
    if (!cameraChanged ||
        center == null ||
        widget.initialMarkerId != null ||
        widget.initialArtworkId != null ||
        widget.initialSubjectId != null) {
      return;
    }

    // Browser Back/Forward may change a map URL without rebuilding the shell.
    // The existing map controller applies the new entry camera while marker
    // targets and user-follow continue to own their established paths.
    _yieldFollowToDeliberateCamera();
    _autoFollow = false;
    _kubusMapController.setAutoFollow(false);
    _cameraCenter = center;
    _cameraZoom = widget.initialZoom ?? _cameraZoom;
    _initialLocaleViewportApplied = true;
    unawaited(
      _mapCameraController.animateTo(
        center,
        zoom: _cameraZoom,
        duration: Duration.zero,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_handleMapIdentityChanged);
    _mapViewMounted = !LargeCanvasHold.held;
    LargeCanvasHold.holders.addListener(_handleLargeCanvasHold);
    _walkingIntent = widget.walkingNavigationIntent;
    _programmeFlagsTracker = ProgrammeFlagsTracker(
      includeEvents: () => AppConfig.isFeatureEnabled('events'),
      includeExhibitions: () => AppConfig.isFeatureEnabled('exhibitions'),
      onChanged: _applyProgrammeFlags,
      // The failed reads have run out and the flags are gone: read again
      // without waiting for the camera to move.
      onExpired: _scheduleProgrammeVenueLoad,
      now: () => debugProgrammeClockForTest?.call() ?? DateTime.now(),
    );
    _programmeViewportLoader = PublicProgrammeViewportLoader(
      fetch: (bounds, read) =>
          (debugProgrammeFetchForTest ?? _fetchProgrammeVenues)(bounds, read),
      onLoading: () {
        _programmeReadInFlight = true;
        if (_isNearbyPanelOpen) _safeSetState(() {});
      },
      onLoaded: (venues) {
        _programmeReadInFlight = false;
        _programmeReadHasSettled = true;
        _setProgrammeVenues(venues);
        _programmeFlagsTracker.update(venues);
        _refreshNearbyCountSnapshotIfSettled();
        if (_isNearbyPanelOpen) _safeSetState(() {});
      },
      onFailure: (error) {
        _programmeReadInFlight = false;
        _programmeReadHasSettled = true;
        AppConfig.debugPrint(
          'DesktopMapScreen: nearby programme read failed: $error',
        );
        _programmeFlagsTracker.recordFailure();
        // The works and places that were read are counted all the same.
        _refreshNearbyCountSnapshotIfSettled();
        if (_isNearbyPanelOpen) _safeSetState(() {});
      },
    );
    final fallbackService = PublicFallbackService();
    _lastObservedIpfsFallbackMode = fallbackService.isIpfsFallbackMode;
    fallbackService.addListener(_handlePublicFallbackModeChanged);
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      _compassSubscription = FlutterCompass.events?.listen((event) {
        if (!mounted || !_pollingEnabled) return;
        final heading = KubusMapSourceSyncHelpers.reliableHeading(
          event.heading,
          event.accuracy,
        );
        _headingExpiryTimer?.cancel();
        if (heading != null) {
          _headingExpiryTimer = Timer(const Duration(seconds: 10), () {
            _deviceHeading = null;
            unawaited(_syncUserLocation());
          });
        }
        if (heading == _deviceHeading) return;
        _deviceHeading = heading;
        unawaited(_syncUserLocation());
      });
    }
    KeyboardActivationTracker.install();
    _cameraCenter =
        widget.initialCenter ?? MapInitialViewport.europe.initialCenter;
    _cameraZoom = widget.initialZoom ?? MapInitialViewport.europe.initialZoom;
    _walkingLocationApi =
        widget.walkingLocationApi ?? GeolocatorWalkingLocationService.shared;
    _walkingLocationCoordinator = WalkingNavigationLocationCoordinator(
      _walkingLocationApi,
    );
    WidgetsBinding.instance.addObserver(this);

    // Guest-first funnel parity with the mobile map: record that a guest reached
    // the desktop map (campaign attribution is attached by the telemetry layer).
    unawaited(_trackGuestMapEntry());

    // Shared UI state mirror (selection/tutorial/etc). Not yet used by the UI;
    // this is a no-behavior-change bridge for incremental refactors.
    _mapUiStateCoordinator = MapUiStateCoordinator();
    _mapUiStateCoordinator.state.addListener(_tellOpenPanel);
    _mapViewPreferencesController = MapViewPreferencesController();
    _mapViewPreferencesController.addListener(_handleMapViewPreferencesChanged);
    _mapTutorialCoordinator = MapTutorialCoordinator(
      seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
    );

    _mapSearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        limit: 8,
        showOverlayOnFocus: false,
      ),
    );
    _mapSearchController.addListener(_handleMapSearchControllerChanged);

    _markerVisualSyncCoordinator = MarkerVisualSyncCoordinator(
      throttleMs: _markerVisualSyncThrottleMs,
      isReady: () => mounted && _styleInitialized && _mapController != null,
      sync: () async {
        if (!mounted) return;
        final themeProvider = context.read<ThemeProvider>();
        await _syncMapMarkersSafe(themeProvider: themeProvider);
      },
    );

    _kubusMapController = KubusMapController(
      viewPixelRatio: () => View.of(context).devicePixelRatio,
      viewportHeight: () => _mapViewportSize()?.height,
      ids: const KubusMapControllerIds(
        layers: MapScreenConstants.desktopLayerIds,
      ),
      debugTracing: kDebugMode && MapPerformanceDebug.isEnabled,
      tapConfig: KubusMapTapConfig(
        clusterTapZoomDelta: 2.0,
        clusterGridLevelForZoom: MapScreenConstants.clusterGridLevelForZoom,
      ),
      distance: _distance,
      supportsPendingMarker: true,
      dismissSelectionOnUserGesture: false,
      clusterTopologyZoomFor: _regroupGate.topologyZoomFor,
      managedLayerIdsOut: _managedLayerIds,
      managedSourceIdsOut: _managedSourceIds,
      registeredMapImagesOut: _registeredMapImages,
      onAutoFollowChanged: (value) {
        if (!mounted) return;
        // Follow-off is a manual pan or zoom, a selection or a deliberate
        // navigation. Each one outranks a pending center request.
        if (!value) _recenter.supersede();
        _safeSetState(() => _autoFollow = value);
      },
      onSelectionChanged: (state) {
        if (!mounted) return;
        final creating = _mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.createMarker;
        if (creating && state.selectedMarker != null) {
          // A place found late, after somebody began adding one, does not take
          // their form.
          scheduleMicrotask(() {
            if (mounted) _kubusMapController.dismissSelection();
          });
          return;
        }
        _sessionMemory?.rememberSelection(state.selectedMarker);
        final prevSelection = _mapUiStateCoordinator.value.markerSelection;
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
          _perf.recordSetState('markerSelection');
          // The nearby rail is not part of the marker context: it owns the
          // right gutter and survives a marker tap, keeping both its list
          // scroll offset and the anchor its distances are measured from.
          final keepNearbyRail =
              _rightSidebarContent == _RightSidebarContent.nearby || creating;
          _safeSetState(() {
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

        _mapUiStateCoordinator.setMarkerSelection(
          selectionToken: state.selectionToken,
          selectedMarkerId: state.selectedMarkerId,
          selectedMarker: state.selectedMarker,
          stackedMarkers: state.stackedMarkers,
          stackIndex: state.stackIndex,
          selectedAt: state.selectedAt,
        );

        final marker = state.selectedMarker;
        _syncPublicMarkerUrlClaim(state.selectedMarkerId);
        if (marker != null) {
          _linkedSubjectCoordinator.selectionChanged(marker);
          // Run selection-only side effects once per selection token.
          if (tokenChanged) {
            _maybeRecordPresenceVisitForMarker(marker);
            final stackToPrefetch =
                nextStack.isNotEmpty ? nextStack : <ArtMarker>[marker];
            unawaited(_prefetchStackArtworkData(stackToPrefetch));
          } else if (stackChanged) {
            unawaited(_prefetchStackArtworkData(nextStack));
          }
          // Keep the active overlay card hydrated even when paging within an
          // existing stack selection, where the selection token does not change.
          unawaited(_ensureLinkedArtworkLoaded(marker));

          final userLocation = _userLocation;
          if (userLocation != null) {
            context.read<AttendanceProvider>().updateProximity(
                  markerId: marker.id,
                  lat: userLocation.latitude,
                  lng: userLocation.longitude,
                  distanceMeters:
                      _calculateDistance(userLocation, marker.position),
                  activationRadiusMeters: marker.activationRadius,
                  requiresProximity: marker.requiresProximity,
                  accuracyMeters: _userLocationAccuracyMeters,
                  timestampMs: _userLocationTimestampMs,
                  markerPosition: marker.position,
                );
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncMarkerStackPager();
        });
        _mapTargetCoordinator.selectionChanged(state.selectedMarkerId);
        // Last: closing the search refreshes the markers, which may select
        // again. Published earlier, that newer selection would be overwritten.
        if (tokenChanged) _mapSearchController.dismissOverlay();
      },
      onUserMarkerInteraction: _mapEngagement.markerOpened,
      onBackgroundTap: () {
        if (!mounted) return;
        _perf.recordSetState('backgroundTap');
        _mapSearchController.dismissOverlay();
        if (_mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.createMarker) {
          return;
        }
        _dismissMapContext();
      },
      onRequestMarkerLayerStyleUpdate: () {
        _renderCoordinator.requestStyleUpdate(force: true);
      },
      onRequestMarkerDataSync: () {
        _requestMarkerVisualSync();
      },
    );

    _mapTargetCoordinator = MapTargetCoordinator(
      loadedMarkers: () => _artMarkers,
      fetchMarkerById: MapDataController().getArtMarkerForDirectTarget,
      fetchMarkersByArtwork: MapDataController().getArtMarkersForDirectTarget,
      loadMarkersAround: _loadMarkersAroundTarget,
      mergeMarkers: _mergeDirectTargetMarkers,
      moveCamera: (position, zoom) {
        _yieldFollowToDeliberateCamera();
        return _moveCamera(position, zoom);
      },
      awaitCameraArrival: _kubusMapController.awaitCameraArrival,
      selectMarker: _handleMarkerTap,
      setPinnedMarker: (markerId) {
        if (_directTargetMarkerId == markerId) return;
        _directTargetMarkerId = markerId;
        if (mounted) _applyVisibleMarkers();
      },
      showFallback: _showMapTargetFallback,
      onTerminal: _handleMapTargetTerminal,
      onTargetSubmitted: _targetMarkerReadState.supersedeOutstandingTargetRead,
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
      unawaited(_mapTargetCoordinator.submit(initialTarget));
    }
    _selectedMarkerAnchorNotifier = _kubusMapController.selectedMarkerAnchor;
    _kubusMapController.setMarkerTypeVisibility(_markerLayerVisibility);
    _kubusMapController.setMarkers(_artMarkers);

    _mapCameraController = MapCameraController(
      mapController: _kubusMapController,
      isReady: () => mounted && _mapReady && _mapController != null,
    );

    _mapDataCoordinator = MapDataCoordinator(
      pollingEnabled: () => _pollingEnabled,
      mapReady: () =>
          mounted && _mapReady && _mapController != null && _styleInitialized,
      scope: () => _filterState.scope,
      cameraCenter: () => _cameraCenter,
      cameraZoom: () => _cameraZoom,
      hasMarkers: () => _artMarkers.isNotEmpty,
      lastFetchCenter: () => _lastMarkerFetchCenter,
      lastFetchTime: () => _lastMarkerFetchTime,
      loadedViewportBounds: () => _loadedViewportBounds,
      loadedViewportZoomBucket: () => _loadedViewportZoomBucket,
      distance: _distance,
      nearReadInFlight: () => _isLoadingMarkers && _readingNear,
      nearReadFailedAt: () => _nearReadFailedAt,
      refreshInterval: _markerRefreshInterval,
      refreshDistanceMeters: _markerRefreshDistanceMeters,
      getVisibleBounds: _getVisibleGeoBounds,
      overviewNeedsRefresh: (visible) => _overviewController.needsRefresh(
        visible: visible,
        zoom: _cameraZoom,
        allowed: _overviewAllowedByFilters,
      ),
      refreshNearMe: ({required center}) async {
        await _loadMarkers(center: center, force: false);
      },
      refreshViewport: (
          {required center, required bounds, required zoomBucket}) async {
        await _loadMarkers(
          center: center,
          bounds: bounds,
          force: false,
          zoomBucket: zoomBucket,
        );
      },
      queuePendingRefresh: ({bool force = false}) {
        _queuePendingMarkerRefresh(force: force);
      },
    );

    _markerInteractionController = MapMarkerInteractionController(
      mapController: _kubusMapController,
      isWeb: kIsWeb,
    );

    _nearbyArtController = NearbyArtController(
      map: KubusNearbyArtMapDelegate(_kubusMapController),
      distance: _distance,
      onMissingProgrammeMarker: (venue, item) async {
        await _mapTargetCoordinator.submit(MapTargetIntent(
          exactMarkerId: venue.markerId,
          subjectId: item.id,
          subjectType: item.type,
          preferredPosition: LatLng(venue.latitude, venue.longitude),
          preferredLabel: item.title,
        ));
      },
    );

    _linkedSubjectCoordinator = MapMarkerLinkedSubjectCoordinator(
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
      selectedMarkerId: () => _kubusMapController.selectedMarkerId,
      onSubjectHydrated: () {
        if (!mounted) return;
        setState(() {});
      },
    );

    _renderCoordinator = MapMarkerRenderCoordinator(
      screenName: 'DesktopMapScreen',
      markerLayerId: _markerLayerId,
      pulseLayerId: MapScreenConstants.markerPulseLayerId,
      cubeLayerId: _cubeLayerId,
      cubeIconLayerId: _cubeIconLayerId,
      isMounted: () => mounted,
      isStyleInitialized: () => _styleInitialized,
      isStyleInitInProgress: () => _styleInitializationInProgress,
      isCameraMoving: () => _kubusMapController.cameraIsMoving,
      getLastPitch: () => _lastPitch,
      getKubusMapController: () => _kubusMapController,
      getMapController: () => _mapController,
      getLayersManager: () => _layersManager,
      getLocationAccentColor: () => context.read<ThemeProvider>().accentColor,
      getSelectionController: () => _animationController,
      getAmbientController: () => _ambientMarkerController,
      getManagedLayerIds: () => _managedLayerIds,
      isPollingEnabled: () => _pollingEnabled,
    );

    _animationController = AnimationController(
      duration: MapMarkerStyleConfig.selectionPopDuration,
      vsync: this,
    );
    _animationController.addListener(_renderCoordinator.handleAnimationTick);
    _panelController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _ambientMarkerController = AnimationController(
      duration: MapMarkerStyleConfig.badgeBobPeriod,
      vsync: this,
    )..addListener(_renderCoordinator.handleAnimationTick);
    _perf.controllerCreated('selection_pop');
    _perf.controllerCreated('panel');
    _perf.controllerCreated('marker_ambient');
    _perf.logEvent('initState');

    _autoFollow = widget.autoFollow;
    if (_walkingIntent != null &&
        AppConfig.isFeatureEnabled('mapWalkingNavigation')) {
      _isometricViewEnabled = true;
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

    _markerStreamSub = _mapMarkerService.onMarkerCreated.listen(
      _handleMarkerCreated,
    );
    _markerDeletedSub = _mapMarkerService.onMarkerDeleted.listen(
      _handleMarkerDeleted,
    );
    _perf.subscriptionStarted('marker_socket_created');
    _perf.subscriptionStarted('marker_socket_deleted');

    unawaited(_loadMapViewPreferences());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Style readiness owns the first bounds request, after the viewport is
      // measurable and its marker source can be synchronized.
      unawaited(_loadMarkersForCurrentView(force: true));

      // Only animate camera to user location when we're not deep-linking to a target.
      // When initialCenter is provided (e.g. "Open on Map"), keep the camera focused on that target.
      if (_walkingIntent == null) {
        unawaited(_refreshUserLocation().whenComplete(() async {
          _openingLocationPending = false;
          if (mounted &&
              _styleInitialized &&
              _autoFollow &&
              _userLocation == null) {
            await _applyInitialLocaleViewportAndLoad();
          }
        }));
      }
      _prefetchMarkerSubjects();

      // Desktop UX: show the nearby list in the functions sidebar (right panel)
      // instead of rendering a "nearby" card overlay on the map.
      _scheduleInitialNearbyArtPanelOpen();

      _scheduleMapTutorialStartIfEligible(reason: 'initial-layout');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      final pendingActions = context.read<PendingActionProvider>();
      if (!identical(_pendingActionProvider, pendingActions)) {
        _pendingActionProvider = pendingActions;
        _lastHandledPendingActionRevision = pendingActions.settledRevision;
      }
    } catch (_) {}
    _resolveInitialLocaleViewport();
    final initial = _walkingIntent;
    if (initial != null && !_walkingSessionStartScheduled) {
      _walkingSessionStartScheduled = true;
      // Starting a lease notifies listeners. A shell request can replace this
      // initial destination before the first frame finishes.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !identical(initial, _walkingIntent) ||
            _walkingNavigationLease != null) {
          return;
        }
        _beginWalking(initial);
      });
    }
    final media = MediaQuery.of(context);
    _kubusMapController.setReduceMotion(
      media.disableAnimations || media.accessibleNavigation,
    );
    _renderCoordinator.updateAmbientTicker();

    // Shell pages share a Navigator route. A covered map also has to
    // pause polling, location, programme work and its URL claim.
    _shellVisible = TickerMode.valuesOf(context).enabled;
    _claimPanelStep();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) {
      if (_subscribedRoute != route) {
        if (_subscribedRoute != null) {
          _unsubscribeRouteObserver(source: 'didChangeDependencies');
        }
        _subscribedRoute = route;
        appRouteObserver.subscribe(this, route);
      }
      _setRouteVisible(route.isCurrent);
    }

    final overlayController = TutorialOverlayScope.maybeOf(context);
    if (_tutorialOverlayController != overlayController) {
      _debugMapTutorialBindingLog('scope changed; unbinding previous driver');
      _deactivateRootTutorialOwner(reason: 'desktop-map-scope-changed');
      _tutorialOverlayController = overlayController;
    }
    _syncRootTutorialBinding();
    _syncPublicMarkerUrlClaim(_kubusMapController.selectedMarkerId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_resumeOpenMapEntry());
    });
  }

  void _resolveInitialLocaleViewport() {
    if (_initialLocaleResolved) return;
    _initialLocaleResolved = true;

    final viewport = MapInitialViewport.forLocale(
      Localizations.localeOf(context),
    );
    _cameraCenter = widget.initialCenter ?? viewport.initialCenter;
    _cameraZoom = widget.initialZoom ?? viewport.initialZoom;

    // A layout swap (rotation, resized window) recreates this screen. Open
    // where the previous map was instead of at the locale opening, unless this
    // entry carries an explicit target.
    final memory = Provider.of<KubusMapSessionMemory?>(context, listen: false);
    _sessionMemory = memory;
    final saved = memory?.camera;
    if (saved != null &&
        memory!.canRestore(
          hasExplicitCenterOrZoom:
              widget.initialCenter != null || widget.initialZoom != null,
          hasDirectTarget: _hasInitialDirectTarget,
          hasWalkingIntent: _walkingIntent != null,
        )) {
      _cameraCenter = saved.center;
      _cameraZoom = saved.zoom;
      _kubusMapController.setAutoFollow(false);
      _autoFollow = false;
      _initialLocaleViewportApplied = true;
      _filterState = memory.filters;
      _kubusMapController.setMarkerTypeVisibility(_markerLayerVisibility);
      _pendingRestoreMarker = memory.selectedMarker;
      final query = memory.query;
      if (query.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _mapSearchController.commitSelection(query);
        });
      }
    }
  }

  /// Restores the marker that was selected before a layout swap, once the
  /// style is ready and markers have loaded. It goes through the screen's own
  /// marker-tap path, so there is still exactly one selection owner.
  void _restorePendingSelection() {
    final marker = _pendingRestoreMarker;
    if (marker == null || !_styleInitialized || !mounted) return;
    _pendingRestoreMarker = null;
    ArtMarker? loaded;
    for (final candidate in _artMarkers) {
      if (candidate.id == marker.id) {
        loaded = candidate;
        break;
      }
    }
    if (loaded == null) {
      loaded = marker;
      setState(
        () => _artMarkers = List<ArtMarker>.from(_artMarkers)..add(marker),
      );
      _applyVisibleMarkers();
    }
    _handleMarkerTap(loaded);
  }

  void _unsubscribeRouteObserver({required String source}) {
    final route = _subscribedRoute;
    if (route == null) return;
    _subscribedRoute = null;
    try {
      appRouteObserver.unsubscribe(this);
    } catch (error, stack) {
      if (kDebugMode) {
        debugPrint(
          'DesktopMapScreen: route observer unsubscribe failed ($source): $error',
        );
        debugPrintStack(stackTrace: stack);
      }
    }
  }

  void _syncRootTutorialBinding() {
    final controller = _tutorialOverlayController;
    if (controller == null) {
      _debugMapTutorialBindingLog(
        'skip bind: TutorialOverlayScope unavailable',
      );
      return;
    }

    if (!_isRouteVisible) {
      _debugMapTutorialBindingLog(
        'unbind: route invisible visible=${_mapTutorialCoordinator.visible} '
        'index=${_mapTutorialCoordinator.currentIndex} '
        'steps=${_mapTutorialCoordinator.steps.length}',
      );
      _deactivateRootTutorialOwner(reason: 'desktop-map-route-invisible');
      return;
    }

    _debugMapTutorialBindingLog(
      'bind owner=desktop-explore-map '
      'visible=${_mapTutorialCoordinator.visible} '
      'index=${_mapTutorialCoordinator.currentIndex} '
      'steps=${_mapTutorialCoordinator.steps.length}',
    );
    controller.bindDriver(
      tutorialId: 'map',
      ownerRoute: 'desktop-explore-map',
      driver: _mapTutorialCoordinator,
    );
  }

  void _scheduleMapTutorialConfigure({
    required String reason,
    required List<MapTutorialStepBinding> bindings,
  }) {
    if (_mapTutorialConfigureScheduled) return;
    _mapTutorialConfigureScheduled = true;
    final generation = _mapTutorialOwnerGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapTutorialConfigureScheduled = false;
      if (!_isMapTutorialOwnerActive(generation)) {
        _deactivateRootTutorialOwner(
          reason: 'desktop-map-configure-inactive-$reason',
        );
        return;
      }

      final readiness = _resolveMapTutorialReadiness(bindings);
      final previousSignature = _lastMapTutorialBindingSignature;
      _lastMapTutorialBindingSignature = readiness.signature;
      if (!readiness.ready) {
        _scheduleMapTutorialStartRetry(reason: readiness.reason);
        return;
      }
      if (readiness.signature == previousSignature &&
          readiness.bindings.isEmpty) {
        return;
      }

      _mapTutorialCoordinator.configure(bindings: readiness.bindings);
      _syncRootTutorialBinding();
    });
  }

  void _scheduleMapTutorialStartIfEligible({required String reason}) {
    // A direct target must remain the only foreground task until its exact
    // marker card is visible. The tutorial remains manually launchable.
    if (_hasInitialDirectTarget) return;
    if (_askedForPlace) return;
    if (_somethingIsOpen) return;
    if (_mapTutorialStartScheduled) return;
    if (_mapTutorialCoordinator.visible) return;
    if (_mapTutorialStartAttempts >= _maxMapTutorialStartAttempts) return;
    _debugMapTutorialBindingLog('start gate scheduled reason=$reason');
    _mapTutorialStartScheduled = true;
    final generation = _mapTutorialOwnerGeneration;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _mapTutorialStartScheduled = false;
      if (!_isMapTutorialOwnerActive(generation)) return;

      final l10n = AppLocalizations.of(context)!;
      final first = _resolveMapTutorialReadiness(
        _buildMapTutorialStepBindings(l10n),
      );
      if (!first.ready) {
        _scheduleMapTutorialStartRetry(reason: first.reason);
        return;
      }

      await WidgetsBinding.instance.endOfFrame;
      if (!_isMapTutorialOwnerActive(generation)) return;

      final second = _resolveMapTutorialReadiness(
        _buildMapTutorialStepBindings(l10n),
      );
      if (!second.ready ||
          second.signature != first.signature ||
          !_isMapTutorialFirstRectStable(
            first.firstTargetRect,
            second.firstTargetRect,
          )) {
        _scheduleMapTutorialStartRetry(reason: second.reason);
        return;
      }

      if (await _mapTutorialCoordinator.hasPersistedSeen()) return;
      if (!_isMapTutorialOwnerActive(generation)) return;

      _mapTutorialCoordinator.configure(bindings: second.bindings);
      _lastMapTutorialBindingSignature = second.signature;
      _syncRootTutorialBinding();

      if (!_isMapTutorialOwnerActive(generation)) return;
      if (_tutorialOverlayController?.driver != _mapTutorialCoordinator) {
        return;
      }

      _mapTutorialStartAttempts = 0;
      // Guest-first: bindings stay configured (tutorial remains launchable) but
      // we don't auto-pop it for cold visitors who came to explore.
      if (await GuestSessionService.isGuestActive()) return;
      if (_askedForPlace ||
          _somethingIsOpen ||
          !_isMapTutorialOwnerActive(generation)) {
        return;
      }
      unawaited(_offerFirstTour(generation));
    });
  }

  Future<void> _offerFirstTour(int generation) async {
    if (!_isMapTutorialOwnerActive(generation) ||
        _askedForPlace ||
        _somethingIsOpen ||
        _hasInitialDirectTarget) {
      return;
    }
    await _mapTutorialCoordinator.maybeStart(
        mayShow: () =>
            !_somethingIsOpen &&
            !_askedForPlace &&
            !_hasInitialDirectTarget &&
            _isMapTutorialOwnerActive(generation));
  }

  /// The shell handed this map a place somebody asked for: that place is what
  /// they came to see, so the first tour waits for the next time.
  bool _askedForPlace = false;

  /// Somebody who has already opened a panel, a card or a search is not
  /// interrupted: the first tour waits until the map is free.
  bool get _somethingIsOpen =>
      _mapUiStateCoordinator.value.contextSurface != MapContextSurface.none ||
      _mapSearchController.state.isOverlayVisible;

  void _resumeMapTutorialWhenFree({required String reason}) {
    if (_somethingIsOpen || _askedForPlace || _hasInitialDirectTarget) return;
    if (_mapTutorialCoordinator.startPending) {
      _mapTutorialCoordinator.retryPendingStart();
      return;
    }
    _scheduleMapTutorialStartIfEligible(reason: reason);
  }

  bool get _hasInitialDirectTarget => <String?>[
        widget.initialMarkerId,
        widget.initialArtworkId,
        widget.initialSubjectId,
      ].any((value) => value?.trim().isNotEmpty ?? false);

  Future<void> _trackGuestMapEntry() async {
    try {
      await TelemetryService().trackMapOpened();
      if (await GuestSessionService.isGuestActive()) {
        await TelemetryService().trackGuestMapLoaded();
      }
    } catch (_) {
      // Analytics must never affect the map.
    }
  }

  void _scheduleMapTutorialStartRetry({required String reason}) {
    if (!_isMapTutorialOwnerActive()) return;
    if (_mapTutorialStartAttempts >= _maxMapTutorialStartAttempts) return;
    if (_mapTutorialStartRetryTimer != null) return;
    _mapTutorialStartAttempts += 1;
    final generation = _mapTutorialOwnerGeneration;
    _mapTutorialStartRetryTimer = Timer(_mapTutorialStartRetryDelay, () {
      _mapTutorialStartRetryTimer = null;
      if (!_isMapTutorialOwnerActive(generation)) return;
      _scheduleMapTutorialStartIfEligible(reason: 'retry-$reason');
    });
  }

  void _cancelMapTutorialStartRetry() {
    _mapTutorialStartRetryTimer?.cancel();
    _mapTutorialStartRetryTimer = null;
    _mapTutorialStartScheduled = false;
    _mapTutorialConfigureScheduled = false;
  }

  bool _isMapTutorialOwnerActive([int? generation]) {
    if (!mounted) return false;
    if (generation != null && generation != _mapTutorialOwnerGeneration) {
      return false;
    }
    if (!_isRouteVisible) return false;
    if (_tutorialOverlayController == null) return false;
    return true;
  }

  _MapTutorialReadiness _resolveMapTutorialReadiness(
    List<MapTutorialStepBinding> bindings,
  ) {
    final resolved = <MapTutorialStepBinding>[];
    final ids = <String>[];
    Rect? firstRect;

    for (final binding in bindings) {
      if (!binding.enabled) continue;
      if (binding.isAnchorAvailable?.call() == false) continue;
      final rectResult = _mapTutorialTargetRect(binding.step.targetKey);
      if (!rectResult.ready) {
        return _MapTutorialReadiness(
          ready: false,
          reason: rectResult.reason,
          signature: ids.join('|'),
          bindings: resolved,
        );
      }
      resolved.add(binding);
      ids.add(binding.id);
      firstRect ??= rectResult.rect;
    }

    final signature = ids.join('|');
    if (resolved.isEmpty) {
      return _MapTutorialReadiness(
        ready: false,
        reason: 'no-ready-bindings',
        signature: signature,
        bindings: resolved,
      );
    }

    return _MapTutorialReadiness(
      ready: true,
      reason: 'ready',
      signature: signature,
      bindings: resolved,
      firstTargetRect: firstRect,
    );
  }

  _MapTutorialTargetRectResult _mapTutorialTargetRect(GlobalKey? key) {
    if (key == null) {
      return const _MapTutorialTargetRectResult.ready();
    }
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) {
      return const _MapTutorialTargetRectResult.notReady('missing-context');
    }
    final RenderObject? render;
    try {
      render = ctx.findRenderObject();
    } catch (_) {
      return const _MapTutorialTargetRectResult.notReady('inactive-context');
    }
    if (render is! RenderBox) {
      return const _MapTutorialTargetRectResult.notReady('not-render-box');
    }
    if (!render.attached || !render.hasSize) {
      return const _MapTutorialTargetRectResult.notReady('invalid-render-box');
    }
    final size = render.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return const _MapTutorialTargetRectResult.notReady('invalid-size');
    }
    final Offset offset;
    try {
      offset = render.localToGlobal(Offset.zero);
    } catch (_) {
      return const _MapTutorialTargetRectResult.notReady('invalid-transform');
    }
    final rect = offset & size;
    if (!_isMapTutorialRectUsable(rect)) {
      return const _MapTutorialTargetRectResult.notReady('invalid-rect');
    }
    return _MapTutorialTargetRectResult.ready(rect);
  }

  bool _isMapTutorialRectUsable(Rect rect) {
    return rect.left.isFinite &&
        rect.top.isFinite &&
        rect.right.isFinite &&
        rect.bottom.isFinite &&
        rect.width > 0 &&
        rect.height > 0;
  }

  bool _isMapTutorialFirstRectStable(Rect? first, Rect? second) {
    if (first == null || second == null) return first == null && second == null;
    const tolerance = 1.0;
    return (first.left - second.left).abs() <= tolerance &&
        (first.top - second.top).abs() <= tolerance &&
        (first.width - second.width).abs() <= tolerance &&
        (first.height - second.height).abs() <= tolerance;
  }

  void _debugMapTutorialBindingLog(String message) {
    if (!kDebugMode) return;
    debugPrint('DesktopMapScreen tutorial: $message');
  }

  void _deactivateRootTutorialOwner({required String reason}) {
    _mapTutorialOwnerGeneration += 1;
    _cancelMapTutorialStartRetry();
    _lastMapTutorialBindingSignature = null;
    _mapTutorialStartAttempts = 0;
    _mapTutorialCoordinator.deactivateForOwnerExit(reason: reason);
    _tutorialOverlayController?.unbindDriver(_mapTutorialCoordinator);
  }

  void _handleMapViewPreferencesChanged() {
    if (!mounted) return;
    final next = _mapViewPreferencesController.value;
    if (_isometricViewEnabled == next.isometricViewEnabled) {
      return;
    }
    setState(() {
      _isometricViewEnabled =
          _walkingIntent != null ? true : next.isometricViewEnabled;
    });
  }

  Future<void> _loadMapViewPreferences() async {
    final prefs = await _mapViewPreferencesController.load();
    if (!mounted) return;
    setState(() {
      _isometricViewEnabled =
          _walkingIntent != null ? true : prefs.isometricViewEnabled;
    });
  }

  void _handleFilterStateChanged(KubusMapFilterState next) {
    _sessionMemory?.rememberFilters(next);
    final previous = _filterState;
    final requiresDataReload = previous.scope != next.scope ||
        (next.scope == KubusMapScope.nearMe &&
            previous.nearMeRadiusKm != next.nearMeRadiusKm);
    final layersChanged = !setEquals(
      previous.visibleContentLayers,
      next.visibleContentLayers,
    );
    if (requiresDataReload) {
      _markerReadGate.waitFor(next);
      _publishMarkerRead();
    }
    if (previous.scope != next.scope) {
      _loadedViewportBounds = null;
      _loadedViewportZoomBucket = null;
    }
    setState(() {
      _filterState = next;
      if (requiresDataReload) {
        _filterRequestFailed = false;
        _nearReadFailedAt = null;
      }
    });
    // "Near me" before a position: the records held are of a view, not near
    // anybody, and the first fix has to read however recent the last one is.
    final awaitsFix =
        next.scope == KubusMapScope.nearMe && _userLocation == null;
    if (awaitsFix) _viewListStale = true;
    _publishMarkerRead();
    if (layersChanged) {
      _kubusMapController.setMarkerTypeVisibility(_markerLayerVisibility);
      _renderCoordinator.requestStyleUpdate(force: true);
    }
    _applyVisibleMarkers();
    _requestMarkerVisualSync(force: true);
    // "Near me" lists records, never the world's counted groups.
    if (next.scope == KubusMapScope.nearMe) {
      final drawn =
          _overviewController.isActive || _overviewController.hasHandoff;
      // Also drops a world read still in flight, so that it cannot turn the
      // groups on afterwards.
      _overviewController.deactivate();
      if (drawn) {
        unawaited(
            _syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
      }
    }
    if (next.scope == KubusMapScope.nearMe && _userLocation == null) {
      unawaited(_refreshUserLocation(requestPermission: true));
    }
    if (awaitsFix) {
      // The fix reads. A delayed read beside it would be a second one.
      _radiusChangeDebouncer.cancel();
    } else if (requiresDataReload) {
      _radiusChangeDebouncer(
        const Duration(
          milliseconds: MapMarkerCollisionConfig.nearbyRadiusDebounceMs,
        ),
        () {
          if (mounted) {
            unawaited(_loadMarkersForCurrentView(force: true));
          }
        },
      );
    }
  }

  Future<void> _setIsometricViewEnabled(bool enabled) async {
    if (!mounted) return;
    setState(() {
      _isometricViewEnabled = enabled;
    });

    try {
      await _mapViewPreferencesController.setIsometric(enabled);
    } catch (_) {
      // Best-effort.
    }

    unawaited(
      _applyIsometricCamera(enabled: enabled),
    );
  }

  List<MapTutorialStepBinding> _buildMapTutorialStepBindings(
    AppLocalizations l10n,
  ) {
    final bindings = <MapTutorialStepBinding>[
      MapTutorialStepBinding(
        id: 'map',
        isAnchorAvailable: () => _tutorialMapKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialMapKey,
          title: l10n.mapTutorialStepMapTitle,
          body: l10n.mapTutorialStepMapBody,
          advanceOnTargetTap: false,
        ),
      ),
      MapTutorialStepBinding(
        id: 'markers',
        isAnchorAvailable: () => _tutorialMapKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialMapKey,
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
            _mapTutorialTargetRect(_tutorialFilterChipsKey).ready,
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
    final accepted = _mapUiStateCoordinator.openSurface(
      MapContextSurface.nearby,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (!accepted && !_isNearbyPanelOpen) return;
    unawaited(_loadProgrammeVenuesForViewport());
    final anchor = _userLocation ?? _effectiveCenter;

    _safeSetState(() {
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

  /// The programme flags changed (a read, the clock, or a failure): redraw the
  /// institution markers. Replaces the previous flags wholesale: a venue that
  /// left the read, or lost its programme, loses its flags.
  void _applyProgrammeFlags(Map<String, ProgrammeFlags> flags) {
    if (!mounted) return;
    _programmeFlags = flags;
    _applyVisibleMarkers();
    unawaited(
      _syncMapMarkersSafe(themeProvider: context.read<ThemeProvider>()),
    );
  }

  @visibleForTesting
  void debugApplyProgrammeVenuesForTest(List<PublicVenueProjection> venues) =>
      _programmeFlagsTracker.update(venues);

  @visibleForTesting
  void debugRecordProgrammeFailureForTest() =>
      _programmeFlagsTracker.recordFailure();

  @visibleForTesting
  Map<String, String> get debugMarkerFlagKeysForTest => <String, String>{
        for (final rendered in _kubusMapController.buildRenderedMarkers())
          rendered.marker.id: rendered.marker.programmeFlags.key,
      };

  /// The map settled. The viewport's programme is read whether or not the
  /// nearby panel is open: it also decides the flags on the institution
  /// markers.
  bool _wasWorld = false;
  void _handleCameraIdle() {
    if (!mounted) return;
    // This comes first because it needs no platform view: it measures the
    // viewport itself once its wait is over.
    _scheduleProgrammeVenueLoad();
    if (_mapController == null) return;
    final world = isMapWorld(_kubusMapController.camera.zoom);
    if (world || _wasWorld) {
      _safeSetState(() => _wasWorld = world);
    }
    final wasProgrammatic = _kubusMapController.programmaticCameraMove;
    if (wasProgrammatic) _mapEngagement.resetBaseline();
    _kubusMapController.handleCameraIdle(
      fromProgrammaticMove: wasProgrammatic,
    );
    _markerSyncEngine.resumeDetails();
    if (_kubusMapController.hasCameraFrame) {
      _sessionMemory?.rememberCamera(
        _kubusMapController.camera.center,
        _kubusMapController.camera.zoom,
      );
    }
    if (_styleInitialized) {
      _queueMarkerVisualRefreshForZoom(_cameraZoom);
      // Close-level covers are chosen from what the settled viewport
      // holds, so a pan that ends at cover scale re-plans
      // (and prefetches) them once.
      if (KubusMarkerLod.plansCoversAt(
        _cameraZoom,
        hasSelection: _kubusMapController.selectedMarkerId != null,
      )) {
        _requestMarkerVisualSync();
      }
      unawaited(_renderCoordinator.updateRenderMode());
    }
    if (_isNearbyPanelOpen && _userLocation == null) {
      final nextAnchor = _effectiveCenter;
      final currentAnchor = _nearbySidebarAnchor;
      final anchorChanged = currentAnchor == null ||
          (currentAnchor.latitude - nextAnchor.latitude).abs() > 0.000001 ||
          (currentAnchor.longitude - nextAnchor.longitude).abs() > 0.000001;
      if (anchorChanged) {
        _safeSetState(() => _nearbySidebarAnchor = nextAnchor);
      }
    }
    _queueMarkerRefresh(fromGesture: false);
  }

  Future<List<PublicVenueProjection>> _fetchProgrammeVenues(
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
  void _setProgrammeVenues(List<PublicVenueProjection> venues) {
    if (_programmeVenues.isEmpty && venues.isEmpty) return;
    if (_isNearbyPanelOpen) {
      _programmeVenuesRebuilds += 1;
      _safeSetState(() => _programmeVenues = venues);
    } else {
      _programmeVenues = venues;
    }
  }

  void _scheduleNearbyCountSnapshot() {
    if (_nearbyCountSnapshotScheduled) return;
    _nearbyCountSnapshotScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearbyCountSnapshotScheduled = false;
      _refreshNearbyCountSnapshotIfSettled();
    });
  }

  void _refreshNearbyCountSnapshotIfSettled() {
    if (!mounted ||
        !_programmeReadHasSettled ||
        _programmeReadInFlight ||
        _isLoadingMarkers ||
        !_hasReadMarkers ||
        _viewListStale ||
        _overviewController.isActive) {
      return;
    }
    final provider = context.read<ArtworkProvider>();
    if (!provider.hasLoadedArtworks && !provider.artworksReadFailed) {
      // Nobody else may be reading the list: a sign-out forgets it.
      unawaited(provider.loadArtworks());
      return;
    }
    final allArtworks = provider.artworks;
    final base = _nearbyBasePosition;
    final visible = nearbyResults(
      artworks: _nearArtworks(_getFilteredArtworks(
        allArtworks,
        basePositionOverride: base,
      )),
      allArtworks: allArtworks,
      markers: _nearMarkers,
      programmeVenues: _nearVenues,
      filterState: _filterState,
      searchQuery: _mapSearchController.state.query,
      basePosition: base,
    );
    if (_settledNearbyCount == visible.count) return;
    _settledNearbyCount = visible.count;
    _safeSetState(() {});
  }

  int _programmeVenuesRebuilds = 0;

  /// How often a programme read rebuilt the screen. For tests.
  @visibleForTesting
  int get debugProgrammeVenuesRebuildsForTest => _programmeVenuesRebuilds;

  /// Opens the nearby panel as a user would. For tests.
  @visibleForTesting
  void debugOpenNearbyPanelForTest() {
    _openNearbyArtPanel();
  }

  @visibleForTesting
  void debugCloseNearbyPanelForTest() => _closeNearbyArtPanel();

  /// Starts a one-step tour through the automatic map gate. For tests.
  @visibleForTesting
  Future<void> debugRequestAutomaticTutorialForTest() {
    _mapTutorialCoordinator.configure(bindings: const <MapTutorialStepBinding>[
      MapTutorialStepBinding(
          id: 'test', step: TutorialStepDefinition(title: '', body: '')),
    ]);
    return _offerFirstTour(_mapTutorialOwnerGeneration);
  }

  @visibleForTesting
  bool get debugTutorialShownForTest => _mapTutorialCoordinator.visible;

  /// A venue read to use in place of the backend's, for tests.
  @visibleForTesting
  Future<List<PublicVenueProjection>> Function(
    GeoBounds bounds,
    ProgrammeReadControl read,
  )? debugProgrammeFetchForTest;

  /// The clock the programme flags read, in place of the real one, for tests.
  @visibleForTesting
  DateTime Function()? debugProgrammeClockForTest;

  /// A viewport to report in place of the platform map's, for tests.
  @visibleForTesting
  GeoBounds? debugVisibleBoundsForTest;

  @visibleForTesting
  void debugHandleCameraIdleForTest() => _handleCameraIdle();

  /// Selects a marker as a tap would. For tests.
  @visibleForTesting
  void debugSelectMarkerForTest(ArtMarker marker) => _handleMarkerTap(marker);

  @visibleForTesting
  void debugSelectMarkerStackForTest(List<ArtMarker> markers) {
    if (markers.isEmpty) return;
    _handleMarkerTap(markers.first, stackedMarkers: markers);
  }

  @visibleForTesting
  void debugSelectCrowdPagerForTest(List<ArtMarker> markers) {
    if (markers.isEmpty) return;
    _kubusMapController.selectMarker(
      markers.first,
      stackedMarkers: markers,
      preserveStackOnMarkerRefresh: true,
    );
  }

  @visibleForTesting
  void debugDeleteMarkerForTest(String markerId) =>
      _handleMarkerDeleted(markerId);

  /// Shows the state a marker read leaves behind. For tests.
  @visibleForTesting
  void debugSetMarkerReadForTest({bool loading = false, bool failed = false}) =>
      setState(() {
        _isLoadingMarkers = loading;
        _filterLoading = loading;
        _filterRequestFailed = failed;
        _hasReadMarkers = !loading && !failed;
        // No map view in a test asks for the programme.
        _programmeReadHasSettled |= _hasReadMarkers;
        _publishMarkerRead();
        _scheduleNearbyCountSnapshot();
      });

  @visibleForTesting
  bool get debugFilterRequestFailedForTest => _filterRequestFailed;

  @visibleForTesting
  bool get debugHasReadMarkersForTest => _hasReadMarkers;

  @visibleForTesting
  List<String> get debugLoadedMarkerIdsForTest =>
      [for (final marker in _artMarkers) marker.id];

  @visibleForTesting
  void debugHandleLifecycleForTest(AppLifecycleState state) =>
      didChangeAppLifecycleState(state);

  @visibleForTesting
  List<PublicVenueProjection> get debugProgrammeVenuesForTest =>
      _programmeVenues;

  /// Back in the foreground: apply what the clock did meanwhile, and when the
  /// last read is older than the tracker's interval read again, as the area it
  /// covered may have a programme it did not have.
  void _refreshProgrammeAfterResume() {
    _programmeFlagsTracker.refresh();
    if (!_programmeFlagsTracker.isStale) return;
    _programmeViewportLoader.invalidate();
    _scheduleProgrammeVenueLoad();
  }

  /// The map is hidden (another tab or route on top, or the app in the
  /// background): the programme read waits and the flags stand still. Nothing
  /// is scheduled, sent, retried or redrawn until the map is visible again.
  void _suspendProgramme() {
    _programmeViewportLoader.suspend();
    _programmeReadInFlight = false;
    _programmeFlagsTracker.suspend();
  }

  /// The map is visible again: the flags are recomputed from the venues held
  /// and the viewport is read once.
  void _resumeProgramme() {
    if (!_programmeViewportLoader.resume()) return;
    _programmeFlagsTracker.resume();
    _scheduleProgrammeVenueLoad();
  }

  Future<void> _loadProgrammeVenuesForViewport() async {
    if (!_pollingEnabled) {
      _suspendProgramme();
      return;
    }
    final bounds = await _getVisibleGeoBounds();
    if (!mounted || bounds == null) return;
    await _programmeViewportLoader.load(bounds);
  }

  /// Camera idles come in bursts (a fling, a zoom, a recentre), so the
  /// programme read waits for the camera to have been still for a moment.
  /// Programmatic moves are not skipped: a search, a deep link or the first
  /// recentre lands somewhere new and its institutions need their flags.
  void _scheduleProgrammeVenueLoad() {
    if (!_pollingEnabled) {
      _suspendProgramme();
      return;
    }
    _programmeViewportLoader.scheduleLoad(() async {
      if (!mounted) return null;
      return _getVisibleGeoBounds();
    });
  }

  void _closeNearbyArtPanel() {
    if (_mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.nearby) {
      if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
        _mapUiStateCoordinator.closeSurface(MapContextSurface.nearby);
      }
    } else if (_mapUiStateCoordinator.value.suspendedSurface ==
        MapContextSurface.nearby) {
      // The rail is visible while a marker card suspends it; closing it here
      // must also drop the restore point so it does not spring back when the
      // marker card is dismissed.
      _mapUiStateCoordinator.clearSuspendedSurface();
    }
    _safeSetState(() {
      _rightSidebarContent = null;
      _nearbySidebarAnchor = null;
    });
    // Close the shell panel too in case it was still open from a previous
    // session (defensive).
    DesktopShellScope.of(context)?.closeFunctionsPanel();
  }

  /// Whether a panel without an address of its own stands open over the map.
  /// A selected marker has one, so it is not such a step.
  bool get _panelIsOpen =>
      _shellVisible &&
      switch (_mapUiStateCoordinator.value.contextSurface) {
        MapContextSurface.searchResults ||
        MapContextSurface.filters ||
        MapContextSurface.nearby ||
        MapContextSurface.discovery ||
        MapContextSurface.createMarker =>
          true,
        _ => false,
      };

  Object? _panelStep;
  bool _panelWasOpen = false;

  void _tellOpenPanel() {
    final open = _panelIsOpen;
    if (!open) _resumeMapTutorialWhenFree(reason: 'surface-closed');
    if (open == _panelWasOpen) return;
    _panelWasOpen = open;
    PublicEntryNavigation.instance.visibilityChanged();
  }

  void _claimPanelStep() {
    _panelStep ??= PublicEntryNavigation.instance.claimBackStep(
      ModalRoute.of(context),
      () => mounted && _panelIsOpen,
      takesBack: () =>
          mounted &&
          _shellVisible &&
          _mapUiStateCoordinator.value.contextSurface != MapContextSurface.none,
    );
  }

  bool _handleMapContextBack() {
    FocusManager.instance.primaryFocus?.unfocus();
    switch (_mapUiStateCoordinator.value.contextSurface) {
      case MapContextSurface.none:
        return false;
      case MapContextSurface.searchResults:
        _mapSearchController.dismissOverlay();
      case MapContextSurface.filters:
        _closeDesktopFiltersPanel();
      case MapContextSurface.nearby:
        _closeNearbyArtPanel();
      case MapContextSurface.markerPreview:
        // Back undoes the marker tap, so drop the selection and hand control
        // back to whatever the tap suspended (typically the nearby rail)
        // instead of wiping every surface with `dismissToMap`.
        _kubusMapController.dismissSelection();
        _mapUiStateCoordinator.dismissMarkerSelection();
        _mapUiStateCoordinator.restoreSuspendedSurface();
      case MapContextSurface.markerDetails:
        _mapUiStateCoordinator.backFromMarkerDetails();
        _safeSetState(() {
          _selectedArtwork = null;
          _selectedExhibition = null;
          _selectedEvent = null;
          _selectedMarkerInfo = null;
        });
      case MapContextSurface.createMarker:
        unawaited(_leaveMarkerForm());
      case MapContextSurface.discovery:
        if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
          _mapUiStateCoordinator.closeSurface(MapContextSurface.discovery);
        }
    }
    return true;
  }

  void _safeSetState(VoidCallback fn) {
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
        setState(fn);
      });
      return;
    }
    setState(fn);
  }

  int _clusterGridLevelForZoom(double zoom) =>
      MapScreenConstants.clusterGridLevelForZoom(zoom);

  void _queueMarkerVisualRefreshForZoom(double zoom) {
    final change = _regroupGate.update(
      zoom: zoom,
      clusterMaxZoom: _clusterMaxZoom,
      gridLevelForZoom: _clusterGridLevelForZoom,
    );
    if (change == KubusMarkerRegroup.none) return;
    // The grouping changed: ease the new marker/cluster arrangement in with a
    // soft scale/opacity pop instead of snapping between layouts. A level of
    // detail boundary only rewrites the artwork, so it does not regroup.
    if (change == KubusMarkerRegroup.topology) {
      _kubusMapController.animateMarkerRegroup();
    }
    _requestMarkerVisualSync();
  }

  void _requestMarkerVisualSync({bool force = false}) {
    _markerVisualSyncCoordinator.request(force: force);
  }

  Future<void> _syncMapMarkersSafe({required ThemeProvider themeProvider}) =>
      _markerSyncEngine.syncMarkersSafe(themeProvider: themeProvider);

  Future<void> _applyThemeToMapStyle({
    required ThemeProvider themeProvider,
  }) async {
    final controller = _mapController;
    if (controller == null) return;
    if (!_styleInitialized) return;

    final scheme = Theme.of(context).colorScheme;
    try {
      await _layersManager?.safeSetLayerProperties(
        _locationLayerId,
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

    await _layersManager?.safeSetLayerProperties(
      _kubusMapController.ids.layers.locationAccuracyLayerId,
      kubusLocationAccuracyProperties(color: themeProvider.accentColor),
    );
    await _layersManager?.refreshLocationAccent(themeProvider.accentColor);
    if (!mounted) return;
    _renderCoordinator.requestStyleUpdate(force: true);
  }

  void _maybeScheduleThemeResync(ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    final last = _lastAppliedMapThemeDark;
    final accentArgb = themeProvider.accentColor.toARGB32();
    if (last == isDark && _lastAppliedMapAccentArgb == accentArgb) return;
    _lastAppliedMapAccentArgb = accentArgb;
    _lastAppliedMapThemeDark = isDark;
    if (!_styleInitialized) return;
    if (_themeResyncScheduled) return;
    _themeResyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _themeResyncScheduled = false;
      if (!mounted) return;
      unawaited(_applyThemeToMapStyle(themeProvider: themeProvider));
      unawaited(_syncMapMarkersSafe(themeProvider: themeProvider));
    });
  }

  /// Somebody is adding a place: a search that answers late opens nothing.
  bool get _addingPlace =>
      !mounted ||
      _mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.createMarker;

  Future<bool> _openMarkerById(String markerId) async {
    final id = markerId.trim();
    if (id.isEmpty) return false;
    _perf.recordFetch('marker:get');
    final result = await _mapTargetCoordinator.submit(
      MapTargetIntent(exactMarkerId: id, minZoom: math.max(_effectiveZoom, 16)),
    );
    return result == MapTargetResult.overlayOpened;
  }

  Future<bool> _openMarkerBySelection({
    String? exactMarkerId,
    String? artworkId,
    String? subjectId,
    String? subjectType,
    String? preferredLabel,
    LatLng? preferredPosition,
  }) async {
    final target = MapTargetIntent(
      exactMarkerId: exactMarkerId,
      artworkId: artworkId,
      subjectId: subjectId,
      subjectType: subjectType,
      preferredLabel: preferredLabel,
      preferredPosition: preferredPosition ?? widget.initialCenter,
      minZoom: math.max(_effectiveZoom, 16),
    );
    if (!target.hasIdentity) return false;
    final result = await _mapTargetCoordinator.submit(target);
    return result == MapTargetResult.overlayOpened;
  }

  void _mergeDirectTargetMarkers(
    List<ArtMarker> markers, {
    Set<String>? alreadyNearbyArtworkIds,
  }) {
    if (!mounted || markers.isEmpty) return;
    final artworkProvider = context.read<ArtworkProvider>();
    final nearbyArtworkIds = alreadyNearbyArtworkIds ??
        <String>{
          for (final artwork in _nearArtworks(_getFilteredArtworks(
            artworkProvider.artworks,
            basePositionOverride: _nearbyBasePosition,
          )))
            artwork.id,
        };
    final provenanceChanged = _targetMarkerReadState.recordTargetMarkers(
      markers,
      alreadyNearby: _nearMarkers,
      alreadyNearbyArtworkIds: nearbyArtworkIds,
    );
    final merged = ArtMarkerListDiff.upsertById(
      current: _artMarkers,
      updates: markers,
    );
    if (_markersEquivalent(_artMarkers, merged)) {
      if (provenanceChanged) setState(() {});
      return;
    }
    setState(() => _artMarkers = merged);
    _applyVisibleMarkers();
    _mapTargetCoordinator.notifyMarkersChanged();
  }

  void _showMapTargetFallback(MapTargetIntent intent, MapTargetResult result) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    if (messenger == null || l10n == null) return;
    final message = switch (result) {
      MapTargetResult.coordinatesOnly => l10n.mapTargetMarkerUnavailableToast,
      MapTargetResult.transientFailure => l10n.entityUnavailableBody,
      _ => l10n.mapTargetNotFoundToast,
    };
    messenger.showKubusSnackBar(
      SnackBar(content: Text(message)),
      overMap: true,
    );
  }

  void _signalMarkerTakeoverOutcome(
      String markerId, PublicEntityOutcome outcome) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final takeover = context.read<PublicEntityTakeoverProvider>();
        unawaited(switch (outcome) {
          PublicEntityOutcome.notFound => takeover.markEntityResolvedNotFound(
              ShareEntityType.marker,
              markerId,
            ),
          PublicEntityOutcome.failed => takeover.markEntityFailed(
              ShareEntityType.marker,
              markerId,
            ),
        });
      } catch (_) {}
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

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
        _signalMarkerTakeoverOutcome(markerId, PublicEntityOutcome.notFound);
      case MapTargetEntryEffect.markFailed:
        // The lookup failed without an answer: the marker may exist, so the
        // entity keeps its address (no entryUnresolved, no URL rewrite).
        _signalMarkerTakeoverOutcome(markerId, PublicEntityOutcome.failed);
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
          } catch (_) {}
        });
        // An idle app schedules no frame, and a post-frame callback does not ask
        // for one: without this the readiness (and with it the public takeover)
        // would wait for the next unrelated frame.
        WidgetsBinding.instance.ensureVisualUpdate();
      case MapTargetEntryEffect.none:
        break;
    }
  }

  LatLng get _effectiveCenter => _cameraCenter;
  double get _effectiveZoom => _cameraZoom;

  void _handleMapReady() {
    if (!mounted) return;
    setState(() => _mapReady = true);
    _mapTargetCoordinator.setMapControllerReady(true);
    _mapTargetCoordinator.setStyleReady(_styleInitialized);
    _mapCameraController.flushQueuedIfReady();
  }

  Future<void> _applyInitialLocaleViewportAndLoad() async {
    if (!_openingLocationPending &&
        !_initialLocaleViewportApplied &&
        MapInitialViewport.shouldApplyLocaleFallback(
          hasExplicitTarget: widget.initialCenter != null ||
              widget.initialZoom != null ||
              _hasInitialDirectTarget,
          hasWalkingIntent: _walkingIntent != null,
          autoFollowHasLiveLocation: _autoFollow && _userLocation != null,
        )) {
      _initialLocaleViewportApplied = true;
      final viewport = MapInitialViewport.forLocale(
        Localizations.localeOf(context),
      );
      _perf.logEvent('initialViewportResolved');
      await _kubusMapController.fitBounds(
        viewport.fitBounds.southWest,
        viewport.fitBounds.northEast,
      );
    }
    if (mounted) await _loadMarkersForCurrentView(force: true);
  }

  bool get _pollingEnabled => _isAppForeground && _isRouteVisible;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only `resumed` is foreground: on the web a hidden browser tab reports
    // `hidden`, which must stop the polling as `paused` and `inactive` do.
    _isAppForeground = state == AppLifecycleState.resumed;
    _handleActiveStateChanged();
    // Timers do not run while the app is suspended: what the clock did to the
    // programme flags in the meantime is applied now.
    if (state == AppLifecycleState.resumed) _refreshProgrammeAfterResume();
    super.didChangeAppLifecycleState(state);
  }

  void _setRouteVisible(bool isVisible) {
    isVisible = isVisible && _shellVisible;
    if (_isRouteVisible == isVisible) return;
    if (!isVisible) {
      _forgetRefusedMapEntry();
      _deactivateRootTutorialOwner(reason: 'desktop-map-route-hidden');
    }
    _isRouteVisible = isVisible;
    PublicEntryNavigation.instance.visibilityChanged();
    _handleActiveStateChanged();
    _syncRootTutorialBinding();
    if (isVisible) {
      _scheduleWebMapResizeRecovery(reason: 'routeVisible');
    }
  }

  void _handleMapIdentityChanged() {
    // Saved and found works differ between accounts, and so does the count.
    _settledNearbyCount = null;
    _scheduleNearbyCountSnapshot();
    final owner = _refusedMapEntryAccountKey;
    if (owner != null && owner != AccountIdentity.accountKey) {
      _forgetRefusedMapEntry();
    }
  }

  void _rememberRefusedMapEntry(PendingActionIntent intent) {
    _refusedMapEntryIntent = intent;
    _refusedMapEntryAccountKey = AccountIdentity.accountKey;
  }

  void _forgetRefusedMapEntry() {
    final intent = _refusedMapEntryIntent;
    _refusedMapEntryIntent = null;
    _refusedMapEntryAccountKey = null;
    if (intent != null) {
      unawaited(_pendingActionProvider?.discardOpenEntry(intent) ??
          Future<void>.value());
    }
  }

  Future<bool> _takeResumedMapEntry(
    PendingActionProvider pendingActions,
    PendingActionIntent intent,
    bool Function() sameAccount,
  ) async {
    if (!mounted || !sameAccount()) {
      await pendingActions.discardOpenEntry(intent);
      return false;
    }
    // Covered for a moment: the request stays and is resumed with the map.
    final route = ModalRoute.of(context);
    if (!_isRouteVisible ||
        !_shellVisible ||
        (route != null && !route.isCurrent)) {
      return false;
    }
    final taken = await pendingActions.takeOpenEntry(
      actionType: intent.actionType,
      targetType: PendingActionTargetType.marker,
      targetId: intent.targetId,
      expectedIntent: intent,
    );
    // The entry is spent now: whoever took it opens the form, even when the
    // page was covered in the moment the stored copy was being removed.
    if (taken == null || !mounted || !sameAccount()) return false;
    if (_refusedMapEntryIntent?.identityKey == intent.identityKey) {
      _refusedMapEntryIntent = null;
      _refusedMapEntryAccountKey = null;
    }
    return true;
  }

  void _syncPublicMarkerUrlClaim(String? selectedMarkerId) {
    final navigation = PublicEntryNavigation.instance;
    final nextId = selectedMarkerId?.trim();
    final locale = Localizations.maybeLocaleOf(context)?.languageCode == 'sl'
        ? 'sl'
        : 'en';
    if (!kIsWeb || nextId == null || nextId.isEmpty) {
      final previousId = _publicMarkerUrlClaimId;
      final hadClaim = _publicMarkerUrlClaim != null;
      navigation.release(_publicMarkerUrlClaim);
      _publicMarkerUrlClaim = null;
      _publicMarkerUrlClaimId = null;
      _publicMarkerUrlLanguage = null;
      if (previousId != null) {
        navigation.abandonEntry(ShareEntityType.marker, previousId);
      }
      if (hadClaim || previousId != null) navigation.visibilityChanged();
      return;
    }
    if (_publicMarkerUrlClaimId == nextId &&
        _publicMarkerUrlLanguage == locale) {
      return;
    }

    final previousId = _publicMarkerUrlClaimId;
    navigation.release(_publicMarkerUrlClaim);
    if (previousId != null && previousId != nextId) {
      navigation.abandonEntry(ShareEntityType.marker, previousId);
    }
    _publicMarkerUrlClaim = navigation.claim(
      context,
      type: ShareEntityType.marker,
      entityId: nextId,
      localizedPath: (languageCode) =>
          PublicEntityTakeoverProvider.localizedCanonicalPath(
        ShareEntityType.marker,
        nextId,
        languageCode,
      ),
      isShowing: () =>
          mounted &&
          _isRouteVisible &&
          _kubusMapController.selectedMarkerId == nextId,
    );
    _publicMarkerUrlClaimId = nextId;
    _publicMarkerUrlLanguage = locale;
    navigation.visibilityChanged();
  }

  void _scheduleWebMapResizeRecovery({required String reason}) {
    if (!kIsWeb) return;
    _safeSetState(() => _webResizeRecoveryToken += 1);
    _perf.logEvent(
      'webResizeRecovery',
      extra: <String, Object?>{'reason': reason},
    );
  }

  void _handleActiveStateChanged() {
    if (_pollingEnabled) {
      _resumePolling();
      _resumeProgramme();
    } else {
      _pausePolling();
      _suspendProgramme();
    }
    _renderCoordinator.updateAmbientTicker();
  }

  void _pausePolling() {
    _userLocationAnimator.pause();
    _compassSubscription?.pause();
    _headingExpiryTimer?.cancel();
    _deviceHeading = null;
    _mapDataCoordinator.cancelPending();
    _mapSearchController.dismissOverlay();

    final createdSub = _markerStreamSub;
    if (createdSub != null) {
      try {
        createdSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('marker_socket_created');
    }
    final deletedSub = _markerDeletedSub;
    if (deletedSub != null) {
      try {
        deletedSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('marker_socket_deleted');
    }
    try {
      _walkingLocationCoordinator.pause();
    } catch (_) {}
  }

  void _resumePolling() {
    if (_styleInitialized) unawaited(_syncUserLocation());
    if (_compassSubscription?.isPaused == true) _compassSubscription?.resume();
    final createdSub = _markerStreamSub;
    if (createdSub != null) {
      try {
        createdSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('marker_socket_created');
    }
    final deletedSub = _markerDeletedSub;
    if (deletedSub != null) {
      try {
        deletedSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('marker_socket_deleted');
    }
    try {
      _walkingLocationCoordinator.resume();
    } catch (_) {}
    _flushPendingMarkerRefresh();
  }

  @override
  void didPushNext() {
    KubusMapRouteAwareHelpers.didPushNext(setRouteVisible: _setRouteVisible);
  }

  @override
  void didPop() {
    _setRouteVisible(false);
  }

  @override
  void didPopNext() {
    KubusMapRouteAwareHelpers.didPopNext(setRouteVisible: _setRouteVisible);
    unawaited(_resumeSettledPendingAction());
    unawaited(_resumeOpenMapEntry());
  }

  Future<void> _resumeSettledPendingAction() async {
    final pendingActions = _pendingActionProvider;
    if (!mounted || !_isRouteVisible || pendingActions == null) return;
    final revision = pendingActions.settledRevision;
    if (revision <= _lastHandledPendingActionRevision) return;
    _lastHandledPendingActionRevision = revision;
    final intent = pendingActions.lastSettled;
    if (intent == null) return;
    if (intent.actionType.opensFormAfterConfirmation) {
      await _resumeOpenMapEntry();
    }
  }

  // The form does not wait for the map's own drawing: on a device where the map
  // never draws, the person would be promised a form that never opens.
  Future<void> _resumeOpenMapEntry({bool retry = false}) async {
    _handleMapIdentityChanged();
    if (!AppConfig.web3Enabled ||
        _openMapEntryResumeInFlight ||
        !mounted ||
        !_isRouteVisible ||
        !_shellVisible) {
      return;
    }
    final sameAccount = kubusSameAccount(context);
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final pendingActions = _pendingActionProvider;
    if (pendingActions == null) return;

    _openMapEntryResumeInFlight = true;
    try {
      final intent = pendingActions.pending ?? await pendingActions.restore();
      if (!mounted) return;
      final currentUserId =
          (context.read<ProfileProvider>().currentUser?.accountId ?? '').trim();
      final capturedByUserId = (intent?.capturedByUserId ?? '').trim();
      if (intent != null &&
          currentUserId.isNotEmpty &&
          capturedByUserId.isNotEmpty &&
          capturedByUserId != currentUserId) {
        await pendingActions.discardOpenEntry(intent);
        return;
      }
      if (capturedByUserId.isNotEmpty && currentUserId.isEmpty) return;
      if (!mounted ||
          !sameAccount() ||
          intent == null ||
          intent.status != PendingActionStatus.done ||
          intent.targetType != PendingActionTargetType.marker ||
          !intent.actionType.opensFormAfterConfirmation) {
        return;
      }
      // A refused signature is asked for again only by the person's Retry,
      // never because the map was refreshed meanwhile.
      if (!retry && _refusedMapEntryIntent?.identityKey == intent.identityKey) {
        return;
      }

      ArtMarker? marker;
      final markerId = (intent.markerId ?? intent.targetId).trim();
      if (intent.actionType == PendingActionType.claimMarker) {
        if (markerId.isEmpty || markerId != intent.targetId) return;
        for (final candidate in _artMarkers) {
          if (candidate.id == markerId) {
            marker = candidate;
            break;
          }
        }
        marker ??= await MapDataController().getArtMarkerById(markerId);
        if (!mounted || marker == null) return;
      } else if (intent.actionType != PendingActionType.addMarker) {
        return;
      }

      if (intent.actionType == PendingActionType.addMarker) {
        await _startMarkerCreationFlow(
          position: _pendingMarkerPositionFromIntent(intent),
          resumedIntent: intent,
          takeResumedIntent: () =>
              _takeResumedMapEntry(pendingActions, intent, sameAccount),
        );
      } else if (marker != null) {
        await _openStreetArtClaimsDialog(
          marker,
          resumedIntent: intent,
          takeResumedIntent: () =>
              _takeResumedMapEntry(pendingActions, intent, sameAccount),
        );
      }
    } finally {
      _openMapEntryResumeInFlight = false;
    }
  }

  LatLng? _pendingMarkerPositionFromIntent(PendingActionIntent intent) {
    final latitude = double.tryParse(intent.returnArguments['lat'] ?? '');
    final longitude = double.tryParse(intent.returnArguments['lng'] ?? '');
    if (latitude == null || longitude == null) return null;
    final position = LatLng(latitude, longitude);
    return isValidMapCoordinate(position) ? position : null;
  }

  void _queuePendingMarkerRefresh({bool force = false}) {
    _pendingMarkerRefresh = true;
    if (force) {
      _pendingMarkerRefreshForce = true;
    }
  }

  void _flushPendingMarkerRefresh() {
    if (!_pendingMarkerRefresh || !_pollingEnabled) return;
    final shouldForce = _pendingMarkerRefreshForce;
    _pendingMarkerRefresh = false;
    _pendingMarkerRefreshForce = false;
    unawaited(_loadMarkersForCurrentView(force: shouldForce));
  }

  /// Explicit target resolution must query around [position], never around the
  /// current camera viewport. This keeps deep links and search selections
  /// reliable when their marker is outside the loaded viewport snapshot.
  Future<void> _loadMarkersAroundTarget(LatLng position) async {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!_pollingEnabled) return;
    final targetReadRequest = _targetMarkerReadState.beginTargetRead();
    if (_isLoadingMarkers) {
      _pendingTargetMarkerLoad = position;
      _pendingTargetMarkerLoadRequest = targetReadRequest;
      return (_pendingTargetMarkerLoadCompleter ??= Completer<void>()).future;
    }

    await _loadMarkersAroundTargetNow(position, targetReadRequest);
  }

  @visibleForTesting
  Future<void> debugLoadMarkersAroundTargetForTest(LatLng position) =>
      _loadMarkersAroundTarget(position);

  Future<void> _loadMarkersAroundTargetNow(
    LatLng position,
    int targetReadRequest,
  ) async {
    if (!_targetMarkerReadState.isLatestTargetRead(targetReadRequest)) return;
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!_pollingEnabled || _isLoadingMarkers) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();
    final alreadyNearbyArtworkIds = <String>{
      for (final artwork in _nearArtworks(_getFilteredArtworks(
        artworkProvider.artworks,
        basePositionOverride: _nearbyBasePosition,
      )))
        artwork.id,
    };
    final requestId = ++_markerRequestId;
    _isLoadingMarkers = true;
    _readingNear = false;
    _publishMarkerRead();

    // Null while the read says nothing: superseded, or the fallback took over.
    bool? read;
    var refused = false;
    final asked = _filterState;
    try {
      _perf.recordFetch('markers:target-radius');
      final result = await MapMarkerHelper.loadAndHydrateMarkers(
        artworkProvider: artworkProvider,
        mapMarkerService: _mapMarkerService,
        center: position,
        radiusKm: math.max(_effectiveSearchRadiusKm, 5),
        forceRefresh: true,
        filtersKey: _markerQueryFiltersKey(),
        onFailure: () => refused = true,
      );
      if (!mounted) return;
      if (requestId != _markerRequestId ||
          !_targetMarkerReadState.isLatestTargetRead(targetReadRequest)) {
        final provenanceChanged =
            _targetMarkerReadState.recordSupersededTargetArtworks(
          result.markers,
          alreadyNearbyArtworkIds: alreadyNearbyArtworkIds,
        );
        if (provenanceChanged) setState(() {});
        return;
      }
      if (PublicFallbackService().isIpfsFallbackMode) return;

      read = !refused;
      _mergeDirectTargetMarkers(
        result.markers,
        alreadyNearbyArtworkIds: alreadyNearbyArtworkIds,
      );
      unawaited(_syncMapMarkers(themeProvider: themeProvider));
    } catch (error) {
      if (!_targetMarkerReadState.isLatestTargetRead(targetReadRequest)) return;
      read = false;
      AppConfig.debugPrint(
        'DesktopMapScreen: error loading target markers: $error',
      );
    } finally {
      if (requestId == _markerRequestId) {
        _isLoadingMarkers = false;
        // It speaks for the view only: a target says nothing about what is
        // near the person, so "Near me" keeps what its own read said.
        if (mounted &&
            _targetMarkerReadState.isLatestTargetRead(targetReadRequest) &&
            read != null &&
            asked.scope == KubusMapScope.currentViewport &&
            isMapReadStillAsked(asked, _filterState)) {
          _filterRequestFailed = !read;
          _hasReadMarkers = _hasReadMarkers || read;
        }
        _publishMarkerRead();
      }
      _flushPendingTargetMarkerLoad();
      if (_pendingMarkerRefresh && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _flushPendingMarkerRefresh();
        });
      }
    }
  }

  void _flushPendingTargetMarkerLoad() {
    if (_isLoadingMarkers || !_pollingEnabled) return;
    final position = _pendingTargetMarkerLoad;
    final request = _pendingTargetMarkerLoadRequest;
    final completer = _pendingTargetMarkerLoadCompleter;
    if (position == null || request == null || completer == null) return;

    _pendingTargetMarkerLoad = null;
    _pendingTargetMarkerLoadRequest = null;
    _pendingTargetMarkerLoadCompleter = null;
    unawaited(
      _loadMarkersAroundTargetNow(position, request).whenComplete(() {
        if (!completer.isCompleted) completer.complete();
      }),
    );
  }

  void _handleMapCreated(ml.MapLibreMapController controller) {
    KubusMapLifecycleHelpers.handleMapCreated(
      controller: controller,
      kubusMapController: _kubusMapController,
      setMapController: (value) => _mapController = value,
      setLayersManager: (manager) => _layersManager = manager,
      clearManagedState: () {
        _registeredMapImages.clear();
        _managedLayerIds.clear();
        _managedSourceIds.clear();
      },
    );
    _styleInitialized = false;
    _walkingNavigationMapCoordinator?.resetForMapController();
    _mapTargetCoordinator.setMapControllerReady(true);
    _mapTargetCoordinator.setStyleReady(false);
    AppConfig.debugPrint(
      'DesktopMapScreen: map created (platform=${defaultTargetPlatform.name}, web=$kIsWeb)',
    );
    _perf.logEvent('mapCreated');
  }

  double _markerPixelRatio() {
    if (kIsWeb) return 1.0;
    final dpr = WidgetsBinding
            .instance.platformDispatcher.implicitView?.devicePixelRatio ??
        1.0;
    return dpr.clamp(1.0, 2.5);
  }

  Future<void> _handleMapStyleLoaded(ThemeProvider themeProvider) async {
    final scheme = Theme.of(context).colorScheme;
    await KubusMapStyleInitHelpers.handleStyleLoaded(
      controller: _mapController,
      mounted: mounted,
      styleInitializationInProgress: _styleInitializationInProgress,
      setStyleInitializationInProgress: (value) =>
          _styleInitializationInProgress = value,
      setStyleInitialized: (value) => _styleInitialized = value,
      setStyleEpoch: (value) => _styleEpoch = value,
      setLastAppliedMapThemeDark: (value) => _lastAppliedMapThemeDark = value,
      kubusMapController: _kubusMapController,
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
        _registeredMapImages.clear();
        _managedLayerIds.clear();
        _managedSourceIds.clear();
      },
      onStyleReady: () async {
        if (_styleInitialized) {
          await _applyThemeToMapStyle(themeProvider: themeProvider);
          if (_isometricViewEnabled != MapViewModePrefs.enabled) {
            await _applyIsometricCamera(enabled: _isometricViewEnabled);
          }
          await _syncUserLocation();
          if (_walkingIntent != null && mounted) {
            await _walkingCoordinator.sync(
              context.read<WalkingNavigationProvider>(),
            );
          }
          await _syncPendingMarker();
          await _syncMapMarkers(themeProvider: themeProvider);
          await _renderCoordinator.updateRenderMode();
          // Start the ambient dot-pulse / floating-badge bob ticker.
          _renderCoordinator.updateAmbientTicker();
          await _applyInitialLocaleViewportAndLoad();
          unawaited(_resumeOpenMapEntry());
        }
      },
    );
    if (mounted) {
      _mapTargetCoordinator.setStyleReady(_styleInitialized);
    }
  }

  late final KubusUserLocationAnimator _userLocationAnimator =
      KubusUserLocationAnimator(write: _writeUserLocation);

  Future<void> _syncUserLocation() async {
    if (!mounted || !_styleInitialized) return;
    final media = MediaQuery.maybeOf(context);
    await _userLocationAnimator.update(
      _userLocation,
      styleEpoch: _kubusMapController.styleEpoch,
      headingDegrees: _userLocationTimestampMs != null &&
              DateTime.now().millisecondsSinceEpoch -
                      _userLocationTimestampMs! <
                  30000
          ? _deviceHeading
          : null,
      reduceMotion: media?.disableAnimations == true ||
          media?.accessibleNavigation == true,
    );
  }

  Future<void> _writeUserLocation(LatLng? position, int epoch) async {
    if (!mounted || _kubusMapController.styleEpoch != epoch) return;
    await KubusMapSourceSyncHelpers.syncPointSource(
      controller: _mapController,
      styleInitialized: _styleInitialized,
      managedSourceIds: _managedSourceIds,
      sourceId: _locationSourceId,
      featureId: 'me',
      position: position,
      accuracyMeters: _userLocationAccuracyMeters,
      headingDegrees: _userLocationAnimator.headingDegrees,
    );
  }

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
      coordinator: _walkingCoordinator,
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
                  onResume: () => _resumeWalkingNavigation(navigation),
                  onRetry: () => unawaited(_retryWalkingNavigation(navigation)),
                  onAllowLocation: () =>
                      unawaited(_requestWalkingLocation(navigation)),
                  onOpenAppSettings: () =>
                      unawaited(_openWalkingAppSettings(navigation)),
                  onOpenLocationSettings: () =>
                      unawaited(_openWalkingLocationSettings(navigation)),
                  onUseExternalMaps: () =>
                      unawaited(_openExternalWalking(navigation)),
                  onViewDestination: () => _viewWalkingDestination(navigation),
                ),
              )),
        );
      },
    );
  }

  WalkingNavigationMapCoordinator get _walkingCoordinator =>
      _walkingNavigationMapCoordinator ??= WalkingNavigationMapCoordinator(
        layersManager: () => _layersManager,
        isStyleReady: () => _styleInitialized,
        shouldFollow: () => _autoFollow,
        followCamera: (position) =>
            _moveCamera(position, math.max(_cameraZoom, 18)),
        fitRouteBounds: _fitWalkingRouteBounds,
      );

  /// The whole way at once, in what the panels leave of the map.
  Future<void> _fitWalkingRouteBounds(WalkingRouteBounds bounds) async {
    if (!mounted) return;
    final size = _mapViewportSize() ?? MediaQuery.sizeOf(context);
    final frame = MapDesktopFrame(size.width, _islandInset);
    await _mapCameraController.showBox(
      bounds.southWest,
      bounds.northEast,
      viewport: size,
      isometric: _isometricViewEnabled,
      // Beside the panel, before the map's buttons, over its credits; 34 more
      // at the top for the marker that stands at the end of the way.
      free: Rect.fromLTRB(
          frame.left + frame.panelWidth + 34,
          MapDesktopFrame.edge + _clockInset + 34,
          size.width - 109 - 13,
          size.height - 89),
    );
  }

  void _resumeWalkingNavigation(WalkingNavigationProvider navigation) {
    final position = navigation.currentPosition;
    if (position == null) return;
    _walkingCoordinator.resumeFollow();
    setState(() {
      _autoFollow = true;
      _isometricViewEnabled = true;
    });
    _kubusMapController.setAutoFollow(true);
    unawaited(_applyIsometricCamera(enabled: true));
    unawaited(_moveCamera(position, math.max(_cameraZoom, 18)));
    WalkingNavigationDiagnostics.record('navigation_resumed');
  }

  /// A deliberate camera move (a map link, a search result) outranks
  /// follow-me, whose location refreshes would otherwise re-centre the camera
  /// and undo it (see the matching helper on the phone map).
  void _yieldFollowToDeliberateCamera() {
    _recenter.supersede();
    if (!_autoFollow) return;
    _kubusMapController.setAutoFollow(false);
    _safeSetState(() => _autoFollow = false);
  }

  void _endWalkingNavigation(WalkingNavigationProvider navigation) {
    if (!identical(navigation, _walkingNavigationProvider)) return;
    _releaseWalking();
    _yieldFollowToDeliberateCamera();
    _kubusMapController.dismissSelection();
    setState(() {});
    unawaited(_applyIsometricCamera(enabled: _isometricViewEnabled));
  }

  Future<void> _requestWalkingLocation(
    WalkingNavigationProvider navigation,
  ) async {
    await navigation.retry(lease: _walkingNavigationLease);
    if (!mounted) return;
    await _refreshUserLocation(animate: true, requestPermission: true);
  }

  Future<void> _openWalkingAppSettings(
    WalkingNavigationProvider navigation,
  ) async {
    await _walkingLocationApi.openAppSettings();
    if (!mounted) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _openWalkingLocationSettings(
    WalkingNavigationProvider navigation,
  ) async {
    await _walkingLocationApi.openLocationSettings();
    if (!mounted) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _openExternalWalking(
    WalkingNavigationProvider navigation,
  ) async {
    final intent = navigation.intent;
    if (intent == null) return;
    await MapDestination.fromWalkingIntent(intent).openWalkingExternally();
  }

  void _viewWalkingDestination(WalkingNavigationProvider navigation) {
    final destination = navigation.intent?.destination;
    if (destination == null) return;
    _kubusMapController.dismissSelection();
    unawaited(_moveCamera(destination, math.max(_cameraZoom, 17)));
  }

  Future<void> _retryWalkingNavigation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = _walkingNavigationLease;
    if (lease == null) return;
    if (!navigation.needsLiveLocation) {
      await navigation.retry(lease: lease);
      return;
    }
    await navigation.retry(lease: lease);
    if (!mounted || !identical(lease, _walkingNavigationLease)) return;
    // The acquired fix starts the one route request through updatePosition.
    await _refreshUserLocation(
      animate: true,
      requestPermission: true,
      expectedWalkingLease: lease,
    );
  }

  Future<void> _syncPendingMarker() async {
    await KubusMapSourceSyncHelpers.syncPointSource(
      controller: _mapController,
      styleInitialized: _styleInitialized,
      managedSourceIds: _managedSourceIds,
      sourceId: _pendingSourceId,
      featureId: 'pending',
      position: _pendingMarkerLocation,
    );
  }

  Future<void> _syncMapMarkers({required ThemeProvider themeProvider}) =>
      _markerSyncEngine.syncMarkers(themeProvider: themeProvider);

  Future<GeoBounds?> _getVisibleGeoBounds() async {
    final override = debugVisibleBoundsForTest;
    if (override != null) return override;
    final controller = _mapController;
    if (controller == null) return null;
    try {
      final bounds = await controller.getVisibleRegion();
      return GeoBounds.fromVisibleCorners(
        LatLng(bounds.southwest.latitude, bounds.southwest.longitude),
        LatLng(bounds.northeast.latitude, bounds.northeast.longitude),
      );
    } catch (_) {
      return null;
    }
  }

  /// The newest answer was for a view the map has left. The camera may already
  /// stand still, so nothing else would ask for the view now shown.
  void _askAgainForMovedView() {
    debugOnAskedAgainForTest?.call();
    _queueMarkerRefresh(fromGesture: false);
  }

  void _queueMarkerRefresh({required bool fromGesture}) {
    _mapDataCoordinator.queueMarkerRefresh(fromGesture: fromGesture);
  }

  Future<void> _applyIsometricCamera({
    required bool enabled,
  }) async {
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    await _mapCameraController.applyIsometricCamera(
      enabled: enabled,
      center: _cameraCenter,
      zoom: _cameraZoom,
      bearing: _lastBearing,
      duration: cameraMotion.duration,
    );
    if (!mounted) return;
    unawaited(_renderCoordinator.updateRenderMode());
  }

  Future<void> _moveCamera(LatLng target, double zoom) async {
    _cameraCenter = target;
    _cameraZoom = zoom;
    final tilt = _desiredPitch();
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    await _mapCameraController.animateTo(
      target,
      zoom: zoom,
      rotation: _lastBearing,
      tilt: tilt,
      duration: cameraMotion.duration,
    );
  }

  Size? _mapViewportSize() {
    final context = _mapViewKey.currentContext;
    final renderObject = context?.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.size;
    }
    return null;
  }

  /// What of [marker] stands above its point as it is drawn now.
  MapMarkerExtent _markerExtent(ArtMarker marker) {
    final flags = marker.programmeFlags;
    return MapMarkerExtent.forMarker(
      scale: MapMarkerStyleConfig.symbolScale(_cameraZoom,
          institution: marker.type == ArtMarkerType.institution,
          pitched: _renderCoordinator.cubeLayerVisible),
      flagged: flags.hasExhibition || flags.hasEvent,
    );
  }

  double _desiredPitch() {
    if (!_isometricViewEnabled) return 0.0;
    return MapViewModePrefs.initialPitch;
  }

  void _handleMarkerOverlayLayoutResolved(
    MapMarkerSelectionState selection,
    overlay_wrapper.KubusMarkerOverlayResolvedLayout resolvedLayout,
  ) {
    if (!mounted) return;
    if (_styleInitializationInProgress || !_styleInitialized) return;
    final marker = selection.selectedMarker;
    if (marker == null) return;
    if (selection.selectionToken !=
        _kubusMapController.selectionState.selectionToken) {
      return;
    }
    _mapTargetCoordinator.acknowledgeOverlay(marker.id);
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
      _gangTipCardLayout.value = GangTipOverlayCardLayout(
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
    final viewportSize = _mapViewportSize() ?? resolvedLayout.viewportSize;
    if (!viewportSize.width.isFinite || !viewportSize.height.isFinite) return;

    final media = resolvedLayout.mediaQuery;
    if (media.disableAnimations ||
        media.accessibleNavigation ||
        _autoFollow ||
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
      _mapCameraController
          .animateTo(
        marker.position,
        zoom: _cameraZoom,
        rotation: _lastBearing,
        tilt: _desiredPitch(),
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
        _kubusMapController.queueOverlayAnchorRefresh(force: true);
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
    if (anchor == null || layout == null || _autoFollow) return false;
    final viewport = _mapViewportSize() ?? resolvedLayout.viewportSize;
    final nudge = mapMarkerCardClearanceNudge(
      layout: layout,
      markerAnchor: anchor,
      bottomLimit: viewport.height - resolvedLayout.bottomPadding,
      extent: _markerExtent(marker),
    );
    if (nudge < 1) return false;
    _lastMarkerOverlayNudgeSelectionToken = selection.selectionToken;
    final motion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: resolvedLayout.mediaQuery,
    ).overlayReposition;
    unawaited(
      _mapCameraController
          .animateTo(
        marker.position,
        zoom: _cameraZoom,
        rotation: _lastBearing,
        tilt: _desiredPitch(),
        duration: motion.duration,
        compositionYOffsetPx: anchor.dy + nudge - viewport.height / 2,
        queueIfNotReady: false,
      )
          .then((_) {
        if (mounted) {
          _kubusMapController.queueOverlayAnchorRefresh(force: true);
        }
      }),
    );
    return true;
  }

  @override
  void deactivate() {
    _deactivateRootTutorialOwner(reason: 'desktop-map-deactivate');
    // Detach early (top-down) so listeners are removed before the MapLibre
    // plugin disposes the controller during child disposal.
    _deactivateDetachedMapController =
        KubusMapLifecycleHelpers.detachMapController(
      controller: _mapController,
      kubusMapController: _kubusMapController,
      setMapController: (controller) => _mapController = controller,
      setLayersManager: (manager) => _layersManager = manager,
    );
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    final controller = _deactivateDetachedMapController;
    _deactivateDetachedMapController = null;
    KubusMapLifecycleHelpers.reactivateDetachedMapController(
      currentMapController: _mapController,
      detachedController: controller,
      kubusMapController: _kubusMapController,
      setMapController: (value) => _mapController = value,
      setLayersManager: (manager) => _layersManager = manager,
    );
    _syncRootTutorialBinding();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleMapIdentityChanged);
    _forgetRefusedMapEntry();
    _markerRead.dispose();
    _programmeViewportLoader.dispose();
    _programmeFlagsTracker.dispose();
    PublicFallbackService().removeListener(_handlePublicFallbackModeChanged);
    PublicEntryNavigation.instance.release(_publicMarkerUrlClaim);
    PublicEntryNavigation.instance.releaseBackStep(_panelStep);
    _publicMarkerUrlClaim = null;
    _publicMarkerUrlClaimId = null;
    _recenter.dispose();
    _userLocationAnimator.dispose();
    _compassSubscription?.cancel();
    _headingExpiryTimer?.cancel();
    if (_walkingIntent != null) {
      _walkingNavigationProvider?.stopOwned(_walkingNavigationLease);
    }
    _markerSyncEngine.dispose();
    _gangTipCardLayout.dispose();
    _mapSearchFocusNode.dispose();
    MapAttributionHelper.setDesktopMapEnabled(false);
    _unsubscribeRouteObserver(source: 'dispose');
    // Avoid leaving Explore-side panels open when navigating away.
    try {
      DesktopShellScope.of(context)?.closeFunctionsPanel();
    } catch (_) {}

    _mapController = null;
    _deactivateDetachedMapController = null;
    _layersManager = null;
    _styleInitialized = false;
    _registeredMapImages.clear();
    _managedLayerIds.clear();
    _managedSourceIds.clear();
    _animationController.dispose();
    _perf.controllerDisposed('selection_pop');
    _ambientMarkerController.dispose();
    _perf.controllerDisposed('marker_ambient');
    _panelController.dispose();
    _perf.controllerDisposed('panel');
    _radiusChangeDebouncer.dispose();
    _mapViewPreferencesController.removeListener(
      _handleMapViewPreferencesChanged,
    );
    _mapViewPreferencesController.dispose();
    _deactivateRootTutorialOwner(reason: 'desktop-map-dispose');
    _tutorialOverlayController = null;
    _mapTutorialCoordinator.dispose();
    final markerStreamSub = _markerStreamSub;
    _markerStreamSub = null;
    if (markerStreamSub != null) {
      _perf.subscriptionStopped('marker_socket_created');
      unawaited(
        markerStreamSub.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final markerDeletedSub = _markerDeletedSub;
    _markerDeletedSub = null;
    if (markerDeletedSub != null) {
      _perf.subscriptionStopped('marker_socket_deleted');
      unawaited(
        markerDeletedSub.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    unawaited(_walkingLocationCoordinator.stop());
    _walkingNavigationMapCoordinator?.dispose();
    _mapSearchController.removeListener(_handleMapSearchControllerChanged);
    _mapSearchController.dispose();
    _markerStackPageController.dispose();
    _mapCameraController.dispose();
    _markerVisualSyncCoordinator.dispose();
    _mapDataCoordinator.dispose();
    _mapUiStateCoordinator.state.removeListener(_tellOpenPanel);
    _mapUiStateCoordinator.dispose();
    _mapTargetCoordinator.dispose();
    LargeCanvasHold.holders.removeListener(_handleLargeCanvasHold);
    _linkedSubjectCoordinator.dispose();
    _kubusMapController.dispose();
    _mapBackdropHostController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _perf.logSummary(
      'dispose',
      extra: <String, Object?>{
        'markerTaps': _debugMarkerTapCount,
        'markerSourceWrites': _debugMarkerSourceWriteCount,
        'styleEpoch': _styleEpoch,
      },
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _perf.recordBuild();
    _ensureNearbyPanelAutoloadScheduled();
    assert(_renderCoordinator.assertMarkerModeInvariant());
    assert(_renderCoordinator.assertRenderModeInvariant());
    final themeProvider = Provider.of<ThemeProvider>(context);
    _maybeScheduleThemeResync(themeProvider);
    final animationTheme = context.animationTheme;
    final selectedEventId = _selectedEvent?.id;
    final selectedEventExhibitionsCount = context.select<EventsProvider, int>(
      (provider) => selectedEventId == null
          ? 0
          : provider.exhibitionsForEvent(selectedEventId).length,
    );
    final l10n = AppLocalizations.of(context)!;
    final tutorialBindings = _buildMapTutorialStepBindings(l10n);
    _scheduleMapTutorialConfigure(reason: 'build', bindings: tutorialBindings);
    _scheduleMapTutorialStartIfEligible(reason: 'build');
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
      valueListenable: _mapUiStateCoordinator.state,
      builder: (context, uiState, _) {
        // Context panels remain local overlays so the map retains its full
        // canvas. Their visibility is projected only from the coordinator.
        final search =
            uiState.contextSurface == MapContextSurface.searchResults;
        final route = _walkingIntent != null &&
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
                controller: _mapBackdropHostController,
                child: Stack(
                  children: [
                    // Map layer
                    KeyedSubtree(
                      key: _tutorialMapKey,
                      child: _buildMapLayer(themeProvider),
                    ),
                    if (kIsWeb) const Positioned.fill(child: MapHolidaySnow()),

                    if (uiState.contextSurface == MapContextSurface.none &&
                        !route)
                      Positioned.fill(
                          child: RestingMarkerDetail(
                        target: _markerSyncEngine.restingModel,
                        project: _markerSyncEngine.projectStructure,
                        scale: () => MapMarkerStyleConfig.symbolScale(
                            _cameraZoom,
                            pitched: _renderCoordinator.cubeLayerVisible),
                      )),
                    if (platformBackdropHostEnabled)
                      KubusMapPlatformBackdropHost(
                        controller: _mapBackdropHostController,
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
                              results: _mapSearchController.state.results,
                              loading: _mapSearchController.state.isFetching,
                              onRetry: _mapSearchController.state.failed
                                  ? () => _mapSearchController.retry(context)
                                  : null,
                              desktop: true,
                              location: _userLocation,
                              onDismiss: _mapSearchController.dismissOverlay,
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

                    if (_walkingIntent != null)
                      _buildWalkingNavigationOverlay(frame, show: route),
                    if (!_isCreateMarkerPanelOpen && !showMarkerPreview)
                      ValueListenableBuilder<MapMarkerRead>(
                          valueListenable: _markerRead,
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
                                                unawaited(_retryNearby())),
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
      if (!mounted || _mapViewMounted != LargeCanvasHold.held) return;
      if (_mapViewMounted &&
          KubusMapLifecycleHelpers.detachMapController(
                controller: _mapController,
                kubusMapController: _kubusMapController,
                setMapController: (controller) => _mapController = controller,
                setLayersManager: (manager) => _layersManager = manager,
              ) !=
              null) {
        _mapTargetCoordinator.setMapControllerReady(false);
        _styleInitialized = false;
        _styleInitializationInProgress = false;
        _styleEpoch = _kubusMapController.styleEpoch;
      }
      setState(() => _mapViewMounted = !_mapViewMounted);
    });
  }

  Widget _buildMapLayer(ThemeProvider themeProvider) {
    if (!_mapViewMounted) return const SizedBox.expand();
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
        key: _mapViewKey,
        child: ArtMapView(
          initialCenter: _effectiveCenter,
          initialZoom: _cameraZoom,
          initialTilt: _lastPitch,
          initialBearing: _lastBearing,
          minZoom: 3.0,
          maxZoom: MapSpatialFraming.maxZoom,
          zoomLimits: _kubusMapController.zoomLimits,
          isDarkMode: isDark,
          styleAsset: styleAsset,
          hasOwnCredits: true,
          webResizeRecoveryToken: _webResizeRecoveryToken,
          onMapCreated: _handleMapCreated,
          onStyleReloading: () {
            _styleInitialized = false;
            _kubusMapController.markStyleReloading();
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
            if (_mapController == null) return;
            _markerSyncEngine.pauseDetails();
            _kubusMapController.handleCameraMove(position);
            if (!_kubusMapController.programmaticCameraMove) {
              _mapEngagement.cameraGesture(
                latitude: position.target.latitude,
                longitude: position.target.longitude,
                zoom: position.zoom,
              );
            }

            final previousZoom = _cameraZoom;
            final nextBearing = position.bearing;
            _cameraCenter = LatLng(
              position.target.latitude,
              position.target.longitude,
            );
            _cameraZoom = position.zoom;
            _lastBearing = nextBearing;
            _lastPitch = position.tilt;

            final zoomChanged = (position.zoom - previousZoom).abs() > 0.001;
            if (_styleInitialized && zoomChanged) {
              _queueMarkerVisualRefreshForZoom(position.zoom);
            }

            final shouldShowCubes = _renderCoordinator.is3DModeActive;
            if (shouldShowCubes != _renderCoordinator.cubeLayerVisible) {
              unawaited(_renderCoordinator.updateRenderMode());
            }

            final bucket = MapViewportUtils.zoomBucket(position.zoom);
            final bucketChanged = bucket != _lastCameraZoomBucket;
            final now = DateTime.now();
            final shouldSyncCubes = _isometricViewEnabled &&
                now.difference(_lastCameraUpdateTime) > _cameraUpdateThrottle;
            if (bucketChanged || shouldSyncCubes) {
              _lastCameraUpdateTime = now;
              _lastCameraZoomBucket = bucket;
            }
          },
          onCameraIdle: _handleCameraIdle,
          onMapClick: (dynamic point, _) {
            if (_isCreateMarkerPanelOpen) return;
            unawaited(_markerInteractionController.handleMapClick(point));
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
            _kubusMapController.dismissSelection();
            setState(() {
              _pendingMarkerLocation = point;
            });
            unawaited(_syncPendingMarker());
            _startMarkerCreationFlow(position: point);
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
      _recenter.recenterOnUser(
        knownPosition: _userLocation,
        knownAccuracyMeters: _userLocationAccuracyMeters,
        knownTimestampMs: _userLocationTimestampMs,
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
    final revision = _recenter.revision;
    final lease = expectedWalkingLease ?? _walkingNavigationLease;
    if (!identical(lease, _walkingNavigationLease)) return;
    final result = await _acquireUserFix(
      requestPermission: requestPermission,
      expectedWalkingLease: lease,
      hasExpectedWalkingLease: true,
    );
    if (!identical(lease, _walkingNavigationLease)) return;
    final fix = result.fix;
    if (!mounted || !result.isAvailable || fix == null) return;
    if (revision != _recenter.revision || _recenter.hasPendingRequest) return;
    // With a way found the walk moves the camera itself: the whole way first,
    // then the walker. This fix would throw the way out of the view again.
    if (_walkingIntent != null &&
        (_walkingNavigationProvider?.hasActiveRoute ?? false)) {
      return;
    }
    final zoom = MapInitialViewport.followZoom(
      following: _autoFollow,
      deliberate: animate,
      zoom: _effectiveZoom,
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
    final navigation = _walkingNavigationProvider;
    final lease = hasExpectedWalkingLease
        ? expectedWalkingLease
        : _walkingNavigationLease;
    if (!identical(lease, _walkingNavigationLease)) {
      return const WalkingLocationAccessResult(
        WalkingLocationAccessStatus.liveLocationUnavailable,
      );
    }
    if (requestPermission && navigation?.isVisible == true) {
      navigation!.beginLocationRequest(lease: lease);
    }
    if (requestPermission && mounted) {
      _locationFailure = null;
      _publishMarkerRead();
    }
    final result = await _walkingLocationApi.acquireLiveFix(
      requestPermission: requestPermission,
    );
    if (!mounted || !identical(lease, _walkingNavigationLease)) return result;
    final fix = result.fix;
    if (!result.isAvailable || fix == null) {
      if (navigation?.isVisible == true) {
        navigation!.reportLocationAccess(
          result.status,
          lease: lease,
        );
      }
      _locationFailure = result.status;
      _publishMarkerRead();
      return result;
    }
    final current = fix.position;
    if (!mounted) return result;
    setState(() {
      _userLocation = current;
      _userLocationAccuracyMeters = fix.accuracyMeters;
      _userLocationTimestampMs = fix.timestamp.millisecondsSinceEpoch;
      // The route overview owns the camera until Resume; see the mobile
      // screen for the same rule.
      if (_autoFollow &&
          !(_walkingNavigationMapCoordinator?.isRouteOverviewActive ?? false)) {
        _cameraCenter = current;
      }
    });
    _locationFailure = null;
    _publishMarkerRead();
    unawaited(_syncUserLocation());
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
    _mapDataCoordinator.refreshNearMeForLocation(current,
        force: _viewListStale);

    final selectedMarker = _kubusMapController.selectedMarkerData;
    if (selectedMarker != null) {
      context.read<AttendanceProvider>().updateProximity(
            markerId: selectedMarker.id,
            lat: current.latitude,
            lng: current.longitude,
            distanceMeters:
                _calculateDistance(current, selectedMarker.position),
            activationRadiusMeters: selectedMarker.activationRadius,
            requiresProximity: selectedMarker.requiresProximity,
            accuracyMeters: _userLocationAccuracyMeters,
            timestampMs: _userLocationTimestampMs,
            markerPosition: selectedMarker.position,
          );
    }
    return result;
  }

  void _startWalkingPositionStream() {
    if (_walkingLocationCoordinator.isRunning || _walkingIntent == null) {
      return;
    }
    _walkingLocationCoordinator.start(
      onPosition: (fix) {
        if (!mounted) return;
        final current = fix.position;
        setState(() {
          _userLocation = current;
          _userLocationAccuracyMeters = fix.accuracyMeters;
          _userLocationTimestampMs = fix.timestamp.millisecondsSinceEpoch;
        });
        unawaited(_syncUserLocation());
        _mapDataCoordinator.refreshNearMeForLocation(current);
        final navigation = _walkingNavigationProvider;
        if (navigation != null && navigation.isVisible) {
          unawaited(
            navigation.updatePosition(
              current,
              accuracyMeters: fix.accuracyMeters,
              lease: _walkingNavigationLease,
            ),
          );
        }
      },
      onError: (error) {
        AppConfig.debugPrint(
          'DesktopMapScreen: walking location stream failed: $error',
        );
        if (mounted) {
          setState(() => _userLocation = null);
        }
        _walkingNavigationProvider?.reportLocationUnavailable(
          lease: _walkingNavigationLease,
        );
      },
    );
  }

  Widget _buildSearchOverlayScaffold(MapDesktopFrame frame, bool search) =>
      KeyedSubtree(
          key: _tutorialSearchPanelKey,
          child: MapDesktopHeader(
              frame: frame,
              controller: _mapSearchController,
              focus: _mapSearchFocusNode,
              onSubmitted: _handleSearchSubmit,
              fieldKey: _tutorialSearchKey,
              filterKey: _tutorialFiltersButtonKey,
              filters: _filterState.activeFilterCount,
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
                      searchController: _mapSearchController,
                      filters: _filterState,
                      hasLocation: _userLocation != null,
                      onFiltersChanged: _handleFilterStateChanged)));

  Widget _buildLeftPanelChild(
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme, {
    required int selectedEventExhibitionsCount,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final showDetails = _mapUiStateCoordinator.value.contextSurface ==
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
    _mapUiStateCoordinator.closeMarkerDetails();
    _kubusMapController.dismissSelection();
    _safeSetState(() {
      _selectedArtwork = null;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
  }

  void _openDesktopFiltersPanel() {
    _mapSearchController.dismissOverlay();
    final accepted = _mapUiStateCoordinator.openSurface(
      MapContextSurface.filters,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (!accepted && !_showFiltersPanel) return;
  }

  void _closeDesktopFiltersPanel() {
    if (!_showFiltersPanel) return;
    if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
      _mapUiStateCoordinator.closeSurface(MapContextSurface.filters);
    }
  }

  /// Re-measures the Discovery Path card's platform backdrop region across its
  /// open/close size animation so the web DOM blur tracks the card instead of
  /// lagging behind. No-op off web (native uses a real BackdropFilter that
  /// follows the size automatically).
  void _scheduleDiscoveryBackdropSync() {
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
    final selectedMarker = _kubusMapController.selectedMarkerData;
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
      presentation: PanelPresentation.sidePanel,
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
              : _resolveArtMarkerColor(selectedMarker, themeProvider),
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
                initiallyExpanded: false,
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
            icon: Icons.verified_outlined,
            value: l10n.exhibitionDetailPoapProofTypeMarkerAttendance,
          ),
        );
      }
      if (currentPoap.linkedMarkerCount > 0) {
        items.add(
          DetailContextItem(
            icon: Icons.route_outlined,
            value: currentPoap.linkedMarkerCount.toString(),
            label: l10n.exhibitionDetailPoapLinkedMarkersLabel,
          ),
        );
      }
      if (currentPoap.latestAttendanceAt != null) {
        items.add(
          DetailContextItem(
            icon: Icons.schedule_outlined,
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
      presentation: PanelPresentation.sidePanel,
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
                _labelForExhibitionStatus(l10n, exhibition.status)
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
                _kubusMapController.selectedMarkerData?.id;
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
      presentation: PanelPresentation.sidePanel,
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
              (KubusGlyph.check, _labelForPanelStatus(l10n, event.status)),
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

  String _labelForPanelStatus(AppLocalizations l10n, String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return l10n.commonUnknown;
    if (v == 'published') return l10n.commonPublished;
    if (v == 'draft') return l10n.commonDraft;
    return v;
  }

  String _labelForExhibitionStatus(AppLocalizations l10n, String? raw) =>
      _labelForPanelStatus(l10n, raw);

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
                      valueListenable: _markerRead,
                      builder: (context, _, __) => KubusMapFilterContent(
                          state: _filterState,
                          onChanged: _handleFilterStateChanged,
                          resultCount: _saidResultCount,
                          loading: _filterLoading,
                          onRetry: _filterRequestFailed && !_filterLoading
                              ? () => unawaited(
                                  _loadMarkersForCurrentView(force: true))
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
          controller: _kubusMapController,
          layout: KubusMapPrimaryControlsLayout.desktopToolbar,
          accentColor: themeProvider.accentColor,
          onCenterOnMe: _recenterOnUser,
          centerOnMeActive: _autoFollow,
          centerOnMeTooltip: l10n.mapCenterOnMeTooltip,
          showCreate: AppConfig.markerWritesEnabled,
          // Lower still, the fingers and the wheel zoom.
          showZoomControls: _mapHeight >= 450,
          onCreateMarker: () {
            if (_isCreateMarkerPanelOpen) {
              unawaited(_leaveMarkerForm());
              return;
            }
            final target = _pendingMarkerLocation ?? _effectiveCenter;
            _startMarkerCreationFlow(position: target);
          },
          createMarkerTooltip: l10n.mapCreateMarkerHereTooltip,
          createMarkerHighlighted: _isCreateMarkerPanelOpen,
          showIsometricViewToggle: AppConfig.isFeatureEnabled(
            'mapIsometricView',
          ),
          isometricViewActive: _isometricViewEnabled,
          onToggleIsometricView: () =>
              unawaited(_setIsometricViewEnabled(!_isometricViewEnabled)),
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
          if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
            _mapUiStateCoordinator.closeSurface(MapContextSurface.discovery);
          }
        } else {
          _mapSearchController.dismissOverlay();
          _mapUiStateCoordinator.openSurface(
            MapContextSurface.discovery,
            intent: MapSurfaceTransitionIntent.suspendCurrent,
          );
        }
        // Keep the constant-radius blur mounted; re-measure the web DOM
        // backdrop region across the size animation so it doesn't lag.
        _scheduleDiscoveryBackdropSync();
      },
      buildTaskRow: _buildTaskProgressRow,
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

  Widget _buildTaskProgressRow(TaskProgress progress) {
    return KubusMapTaskProgressRow.build(context: context, progress: progress);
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
      _scheduleNearbyCountSnapshot();
    }
    final nearbyBasePosition = _nearbyBasePosition;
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

  LatLng get _nearbyBasePosition =>
      _nearbySidebarAnchor ?? _userLocation ?? _effectiveCenter;

  Widget _buildCreateMarkerSidebar() {
    final subjectData = _createMarkerSubjectData;
    if (subjectData == null) return const SizedBox.shrink();
    final targetPosition = _createMarkerPosition ?? _effectiveCenter;
    ArtMarker? nearbyRecord;
    var nearestDistance = double.infinity;
    for (final marker in _artMarkers) {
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
      mapCenter: _effectiveCenter,
      onUseMapCenter: () {
        final center = _effectiveCenter;
        setState(() {
          _pendingMarkerLocation = center;
          _createMarkerPosition = center;
        });
        _kubusMapController.dismissSelection();
      },
      initialSubjectType: _createMarkerInitialType ?? MarkerSubjectType.artwork,
      allowedSubjectTypes: _createMarkerAllowedTypes,
      blockedArtworkIds: _artMarkers
          .where((marker) => (marker.artworkId ?? '').trim().isNotEmpty)
          .map((marker) => marker.artworkId!.trim())
          .toSet(),
      nearbyRecordTitle: nearbyRecord?.name.trim(),
      onOpenNearbyRecord: nearbyRecord == null
          ? null
          : () {
              _handleMarkerFormCancel();
              _handleMarkerTap(nearbyRecord!);
            },
      onSubmit: _handleMarkerFormSubmit,
      onCancel: _handleMarkerFormCancel,
      leave: _markerFormLeave,
    );
  }

  Future<void> _handleMarkerFormSubmit(MapMarkerFormResult result) async {
    final accountStillCurrent = _createMarkerAccountStillCurrent;
    if (accountStillCurrent == null || !accountStillCurrent()) return;
    final targetPosition = _createMarkerPosition ?? _effectiveCenter;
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
      await _loadMarkersForCurrentView(force: true);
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
    _mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
    _safeSetState(() {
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
    final base = basePosition ?? _nearbyBasePosition;

    return ValueListenableBuilder<MapMarkerRead>(
        valueListenable: _markerRead,
        builder: (context, markerRead, _) {
          final listed = _nearArtworks(artworks);
          return KubusNearbyArtPanel(
            key: const ValueKey<String>('kubus_nearby_art_panel_desktop'),
            controller: _nearbyArtController,
            layout: KubusNearbyArtPanelLayout.desktopSidePanel,
            artworks: listed,
            allArtworks: context.read<ArtworkProvider>().artworks,
            markers: _nearMarkers,
            programmeVenues: _nearVenues,
            countKnown: _settledNearbyCount != null &&
                markerRead != MapMarkerRead.overview &&
                markerRead != MapMarkerRead.noLocation,
            displayCount: _settledNearbyCount,
            resultsLoading: !_programmeReadHasSettled ||
                _programmeReadInFlight ||
                markerRead == MapMarkerRead.reading,
            filterState: _filterState,
            searchQuery: _mapSearchController.state.query,
            basePosition: base,
            markerRead: markerRead,
            location: _locationProblem,
            onRetry: () => unawaited(_retryNearby()),
            viewportScope: _filterState.scope == KubusMapScope.currentViewport,
            radiusKm: _effectiveSearchRadiusKm,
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
    if (!_mapUiStateCoordinator.openMarkerDetails()) return false;
    _safeSetState(() {
      _selectedArtwork = artwork;
      _selectedExhibition = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
    return true;
  }

  bool _presentExhibitionDetails(Exhibition exhibition) {
    if (!_mapUiStateCoordinator.openMarkerDetails()) return false;
    _safeSetState(() {
      _selectedExhibition = exhibition;
      _selectedArtwork = null;
      _selectedEvent = null;
      _selectedMarkerInfo = null;
    });
    return true;
  }

  bool _presentEventDetails(KubusEvent event) {
    if (!_mapUiStateCoordinator.openMarkerDetails()) return false;
    _safeSetState(() {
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
        math.max(_effectiveZoom, minZoom),
      );
    }

    if (skipFetch) return;

    final hydrated = await _fetchArtworkDetails(artwork.id);
    if (mounted && hydrated != null) {
      if (_mapUiStateCoordinator.value.contextSurface ==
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
    if (_userLocation == null) return null;
    final meters = _calculateDistance(_userLocation!, artwork.position);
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

  bool _searchRestrictsMarkers = false;

  void _handleMapSearchControllerChanged() {
    if (!mounted) return;
    _sessionMemory?.rememberQuery(_mapSearchController.state.query);
    final searchVisible = _mapSearchController.state.isOverlayVisible;
    final surface = _mapUiStateCoordinator.value.contextSurface;
    if (searchVisible && surface != MapContextSurface.searchResults) {
      final accepted = _mapUiStateCoordinator.openSurface(
        MapContextSurface.searchResults,
        intent: MapSurfaceTransitionIntent.suspendCurrent,
      );
      if (!accepted) {
        _mapSearchController.dismissOverlay();
      }
    } else if (!searchVisible && surface == MapContextSurface.searchResults) {
      if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
        _mapUiStateCoordinator.closeSurface(MapContextSurface.searchResults);
      }
    }
    // Rebuild to apply query-based filtering (lists/panels) in addition to the overlay.
    _perf.recordSetState('map_search');
    _safeSetState(() {});
    // Compose the search query with the active quick filter on the actual map
    // markers + clusters, not just the nearby list.
    _applyVisibleMarkers();
    _requestMarkerVisualSync(force: true);
    // The far-zoom overview cannot express a text query (see
    // _overviewAllowedByFilters). Crossing between an empty and a non-empty
    // query must reload so the overview is dropped, or restored, instead of
    // leaving every bubble on a map the search says it has restricted.
    final searchRestrictsMarkers =
        _mapSearchController.state.query.trim().isNotEmpty;
    if (searchRestrictsMarkers != _searchRestrictsMarkers) {
      _searchRestrictsMarkers = searchRestrictsMarkers;
      unawaited(_loadMarkersForCurrentView(force: true));
    }
    if (!_somethingIsOpen) {
      _resumeMapTutorialWhenFree(reason: 'search-closed');
    }
  }

  void _handleSearchSubmit(String value) {
    final trimmed = value.trim();
    if (trimmed != _mapSearchController.textController.text) {
      _mapSearchController.textController.text = trimmed;
      _mapSearchController.textController.selection = TextSelection.collapsed(
        offset: trimmed.length,
      );
      _mapSearchController.onQueryChanged(context, trimmed);
    }
    _mapSearchController.onSubmitted();
    if (trimmed.isEmpty) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final filtered = _getFilteredArtworks(artworkProvider.artworks);
    if (filtered.isNotEmpty) {
      _yieldFollowToDeliberateCamera();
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
    _mapEngagement.searchResultSelected();
    _mapSearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();

    if (result.position != null) {
      _yieldFollowToDeliberateCamera();
      _moveCamera(result.position!, math.max(_effectiveZoom, 15.0));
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
      final marker = _findLoadedMarkerForSearchResult(result);
      if (marker != null) {
        _handleMarkerTap(marker);
        return;
      }

      final markerId = result.markerId?.trim() ?? '';
      if (markerId.isNotEmpty) {
        final opened = await _openMarkerById(markerId);
        if (opened || _addingPlace) return;
      }

      final openedBySelection = await _openMarkerBySelection(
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

    final marker = _findLoadedMarkerForSearchResult(result);
    if (marker != null) {
      _handleMarkerTap(marker);
      return;
    }

    final markerId = result.markerId?.trim() ?? '';
    if (markerId.isNotEmpty) {
      final opened = await _openMarkerById(markerId);
      if (opened || _addingPlace) return;
    }

    await _openMarkerBySelection(
      exactMarkerId: result.markerId,
      artworkId: result.artworkId,
      subjectId: result.subjectId,
      subjectType: result.subjectType,
      preferredLabel: result.label,
      preferredPosition: result.position,
    );
  }

  ArtMarker? _findLoadedMarkerForSearchResult(KubusSearchResult result) {
    return resolveBestMarkerCandidate(
      _artMarkers,
      exactMarkerId: result.markerId,
      artworkId: result.artworkId,
      subjectId: result.subjectId,
      subjectType: result.subjectType,
      preferredLabel: result.label,
      preferredPosition: result.position,
    );
  }

  String _markerQueryFiltersKey() {
    final query = _mapSearchController.state.query.trim().toLowerCase();
    return '${_filterState.queryFingerprint}|sort=$_selectedSort|query=$query';
  }

  /// Applies the active quick filter / search / radius to the raw loaded marker
  /// set and pushes the resulting visible markers into the shared controller,
  /// which drives both rendered markers and clustering.
  void _syncPaintMargin() {
    if (!mounted || !_pollingEnabled) return;
    if (_kubusMapController.updatePaintMargin(
      _computeVisibleMarkers(forPaint: true),
      crowdPagerCandidates: _computeVisibleMarkers(forCrowdPager: true),
    )) {
      unawaited(_syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
    }
  }

  void _applyVisibleMarkers({
    Set<String> removedCrowdPagerMemberIds = const <String>{},
  }) {
    _kubusMapController.setMarkers(
      _computeVisibleMarkers(forPaint: true),
      crowdPagerCandidates: _computeVisibleMarkers(forCrowdPager: true),
      removedCrowdPagerMemberIds: removedCrowdPagerMemberIds,
    );
    _refreshNearbyCountSnapshotIfSettled();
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

    final selectedId = _kubusMapController.selectedMarkerId;
    final pinnedIds = forCrowdPager
        ? <String>{}
        : <String>{
            if (selectedId != null) selectedId,
            if (_directTargetMarkerId != null) _directTargetMarkerId!,
          };
    final pagerCandidatesById = <String, ArtMarker>{
      for (final marker in _kubusMapController.selectedCrowdPagerRecords)
        marker.id: marker,
      for (final marker in _artMarkers) marker.id: marker,
    };
    final bucket = _loadedViewportZoomBucket;
    final visible = filterVisibleMapMarkers(
      markers: forPaint
          ? _mapMarkerService.forViewportPaint(
              _artMarkers,
              selected: _kubusMapController.selectedMarkerData,
              bounds: _filterState.scope == KubusMapScope.currentViewport
                  ? _loadedViewportBounds
                  : null,
              zoomBucket: bucket,
              limit: bucket == null
                  ? null
                  : MapViewportUtils.markerLimitForZoomBucket(bucket),
              filtersKey: _markerQueryFiltersKey(),
            )
          : forCrowdPager
              ? pagerCandidatesById.values.toList(growable: false)
              : _artMarkers,
      context: KubusMapFilterContext(
        state: _filterState,
        query: _mapSearchController.state.query,
        basePosition: _userLocation,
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
    return _programmeFlagDecorator.apply(
      visible,
      _programmeFlags,
      institutionProgrammeIds: _programmeFlagsTracker.institutionProgrammeIds,
      keepIds: forCrowdPager ? const <String>{} : pinnedIds,
    );
  }

  void _handlePublicFallbackModeChanged() {
    final isIpfsFallback = PublicFallbackService().isIpfsFallbackMode;
    if (_lastObservedIpfsFallbackMode == isIpfsFallback) return;
    _lastObservedIpfsFallbackMode = isIpfsFallback;
    if (!mounted) return;

    if (isIpfsFallback) {
      _markerRequestId += 1;
      _isLoadingMarkers = false;
      _filterLoading = false;
      _filterRequestFailed = false;
      _nearReadFailedAt = null;
      _hasReadMarkers = false;
      _publishMarkerRead();
      _pendingMarkerRefresh = false;
      _pendingMarkerRefreshForce = false;
      _lastMarkerFetchCenter = null;
      _lastMarkerFetchTime = null;
      _loadedViewportBounds = null;
      _loadedViewportZoomBucket = null;
      _pendingRestoreMarker = null;
      _overviewController.deactivate();
      _artMarkers = const <ArtMarker>[];
      _kubusMapController.dismissSelection();
      _kubusMapController.setMarkers(const <ArtMarker>[]);
      _safeSetState(() {});
      _applyVisibleMarkers();
      unawaited(
        _syncMapMarkersSafe(themeProvider: context.read<ThemeProvider>()),
      );
      return;
    }

    unawaited(_loadMarkersForCurrentView(force: true));
  }

  @visibleForTesting
  void debugSetFilterStateForTest(KubusMapFilterState next) {
    _safeSetState(() => _filterState = next);
    _applyVisibleMarkers();
  }

  /// A read of a view, as the camera asks for it; the test map has no style.
  @visibleForTesting
  Future<void> debugReadViewForTest(GeoBounds bounds, LatLng centre) {
    debugVisibleBoundsForTest = bounds;
    // No map view in a test asks for the programme.
    _programmeReadHasSettled = true;
    return _loadMarkers(
        center: centre, bounds: bounds, force: true, zoomBucket: 13);
  }

  /// A read around the visitor standing at [here]. For tests.
  @visibleForTesting
  Future<void> debugReadNearForTest(LatLng here) {
    _userLocation = here;
    return _loadMarkers(center: here, force: true);
  }

  /// Called when a moved view is asked for again. For tests.
  @visibleForTesting
  VoidCallback? debugOnAskedAgainForTest;

  /// A read that has to ask the map for its bounds first. For tests.
  @visibleForTesting
  Future<void> debugReadCurrentViewForTest() => _loadMarkers(force: true);

  @visibleForTesting
  List<String> get debugNearMarkerIdsForTest =>
      [for (final marker in _nearMarkers) marker.id];

  @visibleForTesting
  void debugSetLoadedMarkersForTest(List<ArtMarker> markers) {
    _viewListStale = false;
    _safeSetState(() => _artMarkers = List<ArtMarker>.of(markers));
    _hasReadMarkers = true;
    // No map view in a test asks for the programme.
    _programmeReadHasSettled = true;
    _publishMarkerRead();
    _applyVisibleMarkers();
  }

  @visibleForTesting
  Future<void> debugLoadOverviewForTest({
    required GeoBounds bounds,
    required double zoom,
    bool keepForHandoff = false,
  }) async {
    final outcome = await _overviewController.refresh(
      visible: bounds,
      queryBounds: bounds,
      zoom: zoom,
      force: true,
      allowed: true,
    );
    if (keepForHandoff &&
        (outcome == KubusMapOverviewRefresh.applied ||
            outcome == KubusMapOverviewRefresh.unchanged)) {
      _overviewController.deactivate(keepForHandoff: true);
    }
    _publishMarkerRead();
    _safeSetState(() {});
  }

  @visibleForTesting
  List<String> get debugMarkerSourceInputIdsForTest => _kubusMapController
      .buildRenderedMarkers()
      .map((rendered) => rendered.marker.id)
      .toList(growable: false);

  @visibleForTesting
  bool get debugHasDrawableOverviewForTest => markerOverview != null;

  List<Artwork> _getFilteredArtworks(
    List<Artwork> artworks, {
    LatLng? basePositionOverride,
  }) {
    final basePosition = basePositionOverride ?? _userLocation;
    var filtered = MapArtworkFiltering.filter(
      artworks: artworks,
      markers: _artMarkers,
      context: KubusMapFilterContext(
        state: _filterState,
        query: _mapSearchController.state.query,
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

  /// What Near and the card may list: the records of the view read last.
  List<ArtMarker> get _nearMarkers => _viewListStale
      ? const <ArtMarker>[]
      : _targetMarkerReadState.markersForNearby(_artMarkers);

  List<PublicVenueProjection> get _nearVenues => _viewListStale
      ? const <PublicVenueProjection>[]
      : _targetMarkerReadState.venuesForNearby(_programmeVenues);

  /// No marker in the view means no work in it: the shared filter alone would
  /// keep every loaded work.
  List<Artwork> _nearArtworks(List<Artwork> filtered) => _nearMarkers.isEmpty
      ? const <Artwork>[]
      : _targetMarkerReadState.artworksForNearby(filtered);

  bool _markersEquivalent(List<ArtMarker> current, List<ArtMarker> next) {
    return KubusMapMarkerHelpers.markersEquivalent(current, next);
  }

  Color _resolveArtMarkerColor(ArtMarker marker, ThemeProvider themeProvider) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    // Delegate to centralized marker color utility for consistency with mobile
    return AppColorUtils.markerSubjectColor(
      markerType: marker.displayType.name,
      metadata: marker.displayType == marker.type ? marker.metadata : null,
      scheme: scheme,
      roles: roles,
    );
  }

  Future<void> _loadMarkersForCurrentView({bool force = false}) async {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!_pollingEnabled) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }
    final useBoundsQuery = _filterState.scope == KubusMapScope.currentViewport;
    if (useBoundsQuery && !_styleInitialized) return;
    if (!useBoundsQuery && _userLocation == null) return;
    final center = useBoundsQuery ? _cameraCenter : _userLocation!;
    GeoBounds? bounds;
    int? zoomBucket;

    if (useBoundsQuery) {
      zoomBucket = MapViewportUtils.zoomBucket(_cameraZoom);
      final visible = await _getVisibleGeoBounds();
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (visible == null) return;
      bounds = MapViewportUtils.expandBounds(
        visible,
        MapViewportUtils.paddingFractionForZoomBucket(zoomBucket),
      );
    }

    await _loadMarkers(
      center: center,
      bounds: bounds,
      force: force,
      zoomBucket: zoomBucket,
    );
  }

  Future<void> _loadMarkers({
    LatLng? center,
    GeoBounds? bounds,
    bool force = false,
    int? zoomBucket,
  }) async {
    if (PublicFallbackService().isIpfsFallbackMode) {
      _publishMarkerRead();
      return;
    }
    if (!_pollingEnabled) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }

    if (_isLoadingMarkers) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }

    final requestedFilters = _filterState;
    final useBoundsQuery = _filterState.scope == KubusMapScope.currentViewport;
    // A read that brings bounds is a read of the view, begun before "Near
    // me" was chosen: it would be asked around the wrong place.
    if (!useBoundsQuery && (bounds != null || _userLocation == null)) return;
    final queryCenter =
        center ?? (useBoundsQuery ? _effectiveCenter : _userLocation!);
    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();

    int? bucket = zoomBucket;
    if (useBoundsQuery && bucket == null) {
      bucket = MapViewportUtils.zoomBucket(_cameraZoom);
    }

    GeoBounds? queryBounds = bounds;
    GeoBounds? visibleBoundsForOverview;
    if (useBoundsQuery && queryBounds == null) {
      final visible = await _getVisibleGeoBounds();
      if (visible == null) return;
      // Something else was asked for while the map was measuring.
      if (!isMapReadStillAsked(requestedFilters, _filterState)) return;
      visibleBoundsForOverview = visible;
      final effectiveBucket =
          bucket ?? MapViewportUtils.zoomBucket(_cameraZoom);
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
      bucket = math.max(bucket, MapViewportUtils.zoomBucket(_cameraZoom));
    }

    final readTicket = _markerReadGate.begin(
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
      final overviewWasActive = _overviewController.isActive;
      final overviewOutcome = await _overviewController.refresh(
        visible: visibleBoundsForOverview ?? queryBounds,
        queryBounds: queryBounds,
        zoom: _cameraZoom,
        // The coordinator already decided a refetch is needed when it hands us
        // its padded bounds; only a bounds-less call checks coverage.
        force: force || visibleBoundsForOverview == null,
        allowed: _overviewAllowedByFilters,
      );
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      final currentBounds = await _getVisibleGeoBounds();
      final currentBucket = MapViewportUtils.zoomBucket(_cameraZoom);
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      switch (overviewOutcome) {
        case KubusMapOverviewRefresh.applied:
          if (isMapWorld(_cameraZoom)) {
            _safeSetState(() {});
          }
          if (_filterRequestFailed) {
            _safeSetState(() => _filterRequestFailed = false);
          }
          if (_markerReadGate.complete(
            readTicket,
            _filterState,
            currentViewportBounds: currentBounds,
            currentZoomBucket: currentBucket,
          )) {
            _hasReadMarkers = true;
          } else if (_markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
          _publishMarkerRead();
          unawaited(_syncMapMarkers(themeProvider: themeProvider));
          _loadedViewportBounds = queryBounds;
          _loadedViewportZoomBucket = bucket;
          return;
        case KubusMapOverviewRefresh.unchanged:
          if (_markerReadGate.complete(
            readTicket,
            _filterState,
            currentViewportBounds: currentBounds,
            currentZoomBucket: currentBucket,
          )) {
            _hasReadMarkers = true;
          } else if (_markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
          _publishMarkerRead();
          return;
        case KubusMapOverviewRefresh.superseded:
          return;
        case KubusMapOverviewRefresh.detailed:
        case KubusMapOverviewRefresh.unavailable:
          // Leaving the overview: redraw from the detailed markers already held
          // even if the fetch below brings nothing new.
          if (overviewWasActive) {
            unawaited(_syncMapMarkers(themeProvider: themeProvider));
          }
      }
    } else if (useBoundsQuery && _overviewController.isActive) {
      // Zoomed in to detailed markers: the overview is done, redraw from them.
      _overviewController.deactivate(keepForHandoff: _overviewAllowedByFilters);
      unawaited(_syncMapMarkers(themeProvider: themeProvider));
    }

    // A hand-off bridges a zoom crossing only. If a filter the overview cannot
    // express switched on meanwhile, the held dots are no longer valid, and a
    // failing detailed fetch below must not leave them on screen.
    if (!_overviewAllowedByFilters && _overviewController.hasHandoff) {
      _overviewController.deactivate();
      unawaited(_syncMapMarkers(themeProvider: themeProvider));
    }

    final requestId = ++_markerRequestId;
    _isLoadingMarkers = true;
    _readingNear = !useBoundsQuery;
    var failed = false;
    GeoBounds? currentViewportBounds;
    int? currentZoomBucket;
    var checkedCurrentViewport = !useBoundsQuery;
    _filterLoading = true;
    _publishMarkerRead();
    if (_mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.filters) {
      _safeSetState(() {});
    }
    final dev.TimelineTask? timeline = MapPerformanceDebug.isEnabled
        ? (dev.TimelineTask()..start('DesktopMapScreen.loadMarkers'))
        : null;

    try {
      final int? viewportLimit = bucket == null
          ? null
          : MapViewportUtils.markerLimitForZoomBucket(bucket);

      _perf.recordFetch(
        (useBoundsQuery && queryBounds != null)
            ? 'markers:bounds'
            : 'markers:radius',
      );
      final result = (useBoundsQuery && queryBounds != null)
          ? await MapMarkerHelper.loadAndHydrateMarkersInBounds(
              artworkProvider: artworkProvider,
              mapMarkerService: _mapMarkerService,
              center: queryCenter,
              bounds: queryBounds,
              limit: viewportLimit,
              forceRefresh: force,
              zoomBucket: bucket,
              filtersKey: _markerQueryFiltersKey(),
              onFailure: () => failed = true,
            )
          : await MapMarkerHelper.loadAndHydrateMarkers(
              artworkProvider: artworkProvider,
              mapMarkerService: _mapMarkerService,
              center: queryCenter,
              radiusKm: _effectiveSearchRadiusKm,
              limit: useBoundsQuery ? viewportLimit : null,
              forceRefresh: force,
              zoomBucket: bucket,
              filtersKey: _markerQueryFiltersKey(),
              onFailure: () => failed = true,
            );
      if (!mounted || requestId != _markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (useBoundsQuery) {
        currentViewportBounds = await _getVisibleGeoBounds();
        currentZoomBucket = MapViewportUtils.zoomBucket(_cameraZoom);
        checkedCurrentViewport = true;
      }
      if (!mounted || requestId != _markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;

      // A failed read answers with whatever was read last, perhaps of another
      // place: it may add to what is on the map, never take from it.
      final merged = failed
          ? ArtMarkerListDiff.upsertById(
              current: result.markers,
              updates: _artMarkers,
            )
          : useBoundsQuery
              ? ArtMarkerListDiff.upsertById(
                  current: result.markers,
                  updates: markersPreservedAcrossViewportRefresh(
                    _artMarkers,
                    fetched: result.markers,
                    selectedMarkerId: _kubusMapController.selectedMarkerId,
                    directTargetMarkerId: _directTargetMarkerId,
                  ),
                )
              : ArtMarkerListDiff.mergeById(
                  current: _artMarkers,
                  next: result.markers,
                );

      final previousBounds = _loadedViewportBounds;
      final previousBucket = _loadedViewportZoomBucket;
      _loadedViewportBounds = useBoundsQuery ? queryBounds : null;
      _loadedViewportZoomBucket = useBoundsQuery ? bucket : null;
      final marginChanged = previousBucket != _loadedViewportZoomBucket ||
          previousBounds != _loadedViewportBounds;
      final markersChanged = !_markersEquivalent(_artMarkers, merged);
      final wasStale = _viewListStale;
      if (useBoundsQuery &&
          !_markerReadGate.isNewestFor(
            readTicket,
            _filterState,
            currentViewportBounds: currentViewportBounds,
            currentZoomBucket: currentZoomBucket,
          )) {
        // The view moved on while this read ran: its records may stand on the
        // map, but they are not what this view lists or counts.
        _viewListStale = true;
      } else if (failed &&
          !(useBoundsQuery
              ? previousBounds != null &&
                  MapViewportUtils.containsBounds(
                      previousBounds, currentViewportBounds ?? queryBounds!)
              : _listReadNear)) {
        // Nothing was read for this view: what stands on the map was read for
        // another one and is not listed as being here.
        _viewListStale = true;
      } else if (!failed &&
          isMapReadStillAsked(requestedFilters, _filterState)) {
        _viewListStale = false;
        _listReadNear = !useBoundsQuery;
      }
      final targetMarkersPromoted = !failed &&
              !_viewListStale &&
              isMapReadStillAsked(requestedFilters, _filterState)
          ? _targetMarkerReadState.confirmViewRead(result.markers)
          : false;
      // The overview dots stay on screen until these detailed markers are in.
      // They replace dots that were already visible, so they ease in softly
      // instead of fading up from nothing.
      final overviewHandoff = _overviewController.hasHandoff;
      if (overviewHandoff) {
        _kubusMapController.beginOverviewHandoffEntrances(<String>[
          for (final m in merged)
            if (m.hasValidPosition) m.id,
        ]);
      }
      final releasedHandoff =
          overviewHandoff && _overviewController.releaseHandoff();

      if (markersChanged) {
        setState(() {
          _artMarkers = merged;
        });
      }

      // Keep the shared map controller's marker list in sync so hit testing and
      // stacked-marker selection stays correct. Filtering is applied here so the
      // visible markers + clusters respect the active quick filter / search /
      // radius. (`_artMarkers` already equals `merged` at this point.)
      _applyVisibleMarkers();

      if (markersChanged ||
          releasedHandoff ||
          marginChanged ||
          wasStale != _viewListStale ||
          targetMarkersPromoted) {
        unawaited(_syncMapMarkers(themeProvider: themeProvider));
      }
      _restorePendingSelection();
      _lastMarkerFetchCenter = result.center;
      _lastMarkerFetchTime = result.fetchedAt;
      if (useBoundsQuery && queryBounds != null && bucket != null) {
        if (!failed && viewportLimit != null) {
          final signature = _markerQueryFiltersKey();
          unawaited(MapMarkerHelper.warmAfterSettling(
            bounds: queryBounds,
            zoomBucket: bucket,
            markerCount: result.markers.length,
            limit: viewportLimit,
            filtersKey: signature,
            onReady: _syncPaintMargin,
            service: _mapMarkerService,
            stillCurrent: () =>
                mounted &&
                requestId == _markerRequestId &&
                _pollingEnabled &&
                !_kubusMapController.cameraIsMoving &&
                _filterState == requestedFilters &&
                signature == _markerQueryFiltersKey() &&
                MapViewportUtils.zoomBucket(_cameraZoom) == bucket,
          ));
        }
      }
    } catch (e) {
      failed = true;
      AppConfig.debugPrint('DesktopMapScreen: error loading markers: $e');
    } finally {
      timeline?.finish();
      if (requestId == _markerRequestId) {
        _isLoadingMarkers = false;
        _filterLoading = false;
        if (mounted && isMapReadStillAsked(requestedFilters, _filterState)) {
          if (!checkedCurrentViewport && useBoundsQuery) {
            currentViewportBounds = await _getVisibleGeoBounds();
            currentZoomBucket = MapViewportUtils.zoomBucket(_cameraZoom);
            checkedCurrentViewport = true;
          }
          if (mounted &&
              requestId == _markerRequestId &&
              _markerReadGate.complete(
                readTicket,
                _filterState,
                currentViewportBounds: currentViewportBounds,
                currentZoomBucket: currentZoomBucket,
              )) {
            _filterRequestFailed = failed;
            _nearReadFailedAt = failed && !useBoundsQuery ? queryCenter : null;
            _hasReadMarkers = _hasReadMarkers || !failed;
          } else if (mounted &&
              requestId == _markerRequestId &&
              _markerReadGate.isNewest(readTicket)) {
            _askAgainForMovedView();
          }
        }
        if (requestId == _markerRequestId) {
          _publishMarkerRead();
          _refreshNearbyCountSnapshotIfSettled();
        }
        if (mounted &&
            requestId == _markerRequestId &&
            _mapUiStateCoordinator.value.contextSurface ==
                MapContextSurface.filters) {
          _safeSetState(() {});
        }
      }
      _flushPendingTargetMarkerLoad();
      // Schedule flush for next frame to avoid tight retry loop on repeated errors.
      if (_pendingMarkerRefresh && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _flushPendingMarkerRefresh();
        });
      }
    }
  }

  void _syncMarkerStackPager({int? targetIndex}) {
    if (!_markerStackPageController.hasClients) return;
    final stack = _kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired =
        (targetIndex ?? _kubusMapController.selectedMarkerStackIndex).clamp(
      0,
      stack.length - 1,
    );
    final current = _markerStackPageController.page?.round();
    if (current == desired) return;
    _markerStackPagerSyncing = true;
    try {
      _markerStackPageController.jumpToPage(desired);
    } catch (_) {
      // Ignore pager sync failures when the controller detaches mid-frame.
    } finally {
      _markerStackPagerSyncing = false;
    }
  }

  Future<void> _animateMarkerStackToIndex(int index) async {
    final stack = _kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired = index.clamp(0, stack.length - 1);

    if (!_markerStackPageController.hasClients) {
      _handleMarkerStackPageChanged(desired);
      return;
    }

    try {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      await _markerStackPageController.animateToPage(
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
    final stack = _kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final desired = index.clamp(0, stack.length - 1);
    if (desired == _kubusMapController.selectedMarkerStackIndex) return;
    final marker = stack[desired];

    // Keep shared controller selection state in sync without triggering a new
    // selection token (no haptics/focus).
    _kubusMapController.setSelectedStackIndex(desired);

    final userLocation = _userLocation;
    if (userLocation != null) {
      context.read<AttendanceProvider>().updateProximity(
            markerId: marker.id,
            lat: userLocation.latitude,
            lng: userLocation.longitude,
            distanceMeters: _calculateDistance(userLocation, marker.position),
            activationRadiusMeters: marker.activationRadius,
            requiresProximity: marker.requiresProximity,
            accuracyMeters: _userLocationAccuracyMeters,
            timestampMs: _userLocationTimestampMs,
            markerPosition: marker.position,
          );
    }
  }

  void _handleMarkerTap(
    ArtMarker marker, {
    _MarkerOverlayMode overlayMode = _MarkerOverlayMode.anchored,
    List<ArtMarker> stackedMarkers = const <ArtMarker>[],
  }) {
    _markerInteractionController.handleMarkerTap(
      marker,
      stackedMarkers: stackedMarkers,
      beforeSelect: () {
        if (kDebugMode) {
          _debugMarkerTapCount += 1;
          if (_debugMarkerTapCount % 30 == 0) {
            AppConfig.debugPrint(
              'DesktopMapScreen: marker taps=$_debugMarkerTapCount',
            );
          }
        }

        // Desktop UX: open the marker overlay anchored above the marker.
        if (_markerStackPageController.hasClients) {
          _markerStackPagerSyncing = true;
          try {
            _markerStackPageController.jumpToPage(0);
          } catch (_) {
            // Ignore pager reset failures when detaching/attaching between selections.
          } finally {
            _markerStackPagerSyncing = false;
          }
        }
        _perf.recordSetState('markerTap');
        setState(() {
          _markerOverlayMode = overlayMode;
        });
      },
    );
  }

  void _maybeRecordPresenceVisitForMarker(ArtMarker marker) {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!AppConfig.isFeatureEnabled('presenceLastVisitedLocation')) return;
    final visit = presenceVisitFromMarker(marker);
    if (visit == null) return;
    if (!shouldRecordPresenceVisitForMarker(
      marker: marker,
      userLocation: _userLocation,
      radiusMeters: kPresenceMarkerVisitRadiusMeters,
    )) {
      return;
    }

    try {
      context.read<PresenceProvider>().recordVisit(
            type: visit.type,
            id: visit.id,
          );
    } catch (_) {}
  }

  void _handleMarkerCreated(ArtMarker marker) {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!marker.hasValidPosition) return;

    final existingIndex = _artMarkers.indexWhere((m) => m.id == marker.id);
    final scope = _resolveMarkerScope(marker);
    if (scope == _MarkerSocketScope.outOfScope && existingIndex < 0) {
      if (_kubusMapController.hasPaintedMarker(marker.id)) _syncPaintMargin();
      return;
    }
    if (existingIndex >= 0 &&
        scope != _MarkerSocketScope.outOfScope &&
        _markersHaveEquivalentVisibleState(
          _artMarkers[existingIndex],
          marker,
        )) {
      return;
    }

    var changed = false;
    setState(() {
      final next = List<ArtMarker>.from(_artMarkers, growable: true);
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
        _artMarkers = next;
      }
    });
    if (!changed) return;
    _applyVisibleMarkers();
    unawaited(_syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
  }

  _MarkerSocketScope _resolveMarkerScope(ArtMarker marker) {
    if (_filterState.scope == KubusMapScope.currentViewport) {
      final loadedBounds = _loadedViewportBounds;
      if (loadedBounds == null) return _MarkerSocketScope.unknown;
      return MapViewportUtils.containsPoint(loadedBounds, marker.position)
          ? _MarkerSocketScope.inScope
          : _MarkerSocketScope.outOfScope;
    }

    if (_userLocation == null) return _MarkerSocketScope.unknown;
    final withinRadius =
        _distance.as(LengthUnit.Kilometer, _userLocation!, marker.position) <=
            (_effectiveSearchRadiusKm + 0.5);
    return withinRadius
        ? _MarkerSocketScope.inScope
        : _MarkerSocketScope.outOfScope;
  }

  void _handleMarkerDeleted(String markerId) {
    if (!mounted) return;
    if (_artMarkers.indexWhere((m) => m.id == markerId) < 0) {
      _applyVisibleMarkers(
        removedCrowdPagerMemberIds: <String>{markerId},
      );
      if (_kubusMapController.hasPaintedMarker(markerId)) _syncPaintMargin();
      return;
    }

    try {
      setState(() {
        _artMarkers.removeWhere((m) => m.id == markerId);
      });
    } catch (_) {
      // Best-effort; state may be tearing down.
      return;
    }

    _applyVisibleMarkers(
      removedCrowdPagerMemberIds: <String>{markerId},
    );
    _renderCoordinator.requestStyleUpdate(force: true);
    unawaited(_syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
  }

  bool _markersHaveEquivalentVisibleState(ArtMarker current, ArtMarker next) {
    try {
      return jsonEncode(current.toMap()) == jsonEncode(next.toMap());
    } catch (_) {
      return false;
    }
  }

  /// Repaints the marker overlay after a save/like toggle so the action icon
  /// and label reflect the new engagement state immediately.
  void _handleOverlayEngagementChanged() {
    if (!mounted) return;
    setState(() {});
  }

  final MapVenueFacts _venueFacts = MapVenueFacts();

  void _onVenueLoaded() {
    if (mounted) setState(() {});
  }

  String? _venueFactTextForMarker(ArtMarker marker) =>
      _venueFacts.factText(context, marker, onLoaded: _onVenueLoaded);

  Widget _buildSelectedGangTip(ArtMarker marker, int selectionToken) =>
      _venueFacts.tip(
        presence: _markerSyncEngine.gangPresence,
        marker: marker,
        selectionToken: selectionToken,
        onLoaded: _onVenueLoaded,
        buildingHeight: () => MapMarkerStyleConfig.symbolSquareWidthPx(
          _cameraZoom,
          institution: true,
          pitched: _renderCoordinator.cubeLayerVisible,
        ),
        anchor: _selectedMarkerAnchorNotifier,
        cardLayout: _gangTipCardLayout,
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
    final baseColor = _resolveArtMarkerColor(marker, themeProvider);
    final primaryExhibition = marker.resolvedExhibitionSummary;
    final linkedSubjects = _linkedSubjectCoordinator.resolveCached(marker);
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
      userLocation: _userLocation,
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
              unawaited(_openStreetArtClaimsDialog(marker));
            }
          : null,
      onEngagementChanged: _handleOverlayEngagementChanged,
    );

    void openDetails() {
      unawaited(
        _handleMarkerPrimaryAction(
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
        venueFactText: _venueFactTextForMarker(marker),
        onClose: _kubusMapController.dismissSelection,
        onOpenDetails: openDetails,
        onNearby: () {
          _kubusMapController.dismissSelection();
          if (!_isNearbyPanelOpen) _openNearbyArtPanel();
        },
        nearbyCount: nearbyOthersCount(
          selected: marker,
          artworks: _nearArtworks(_getFilteredArtworks(
              context.read<ArtworkProvider>().artworks,
              basePositionOverride: _nearbyBasePosition)),
          allArtworks: context.read<ArtworkProvider>().artworks,
          markers: _nearMarkers,
          programmeVenues: _nearVenues,
          filterState: _filterState,
          searchQuery: _mapSearchController.state.query,
          basePosition: _nearbyBasePosition,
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
          anchorListenable: _selectedMarkerAnchorNotifier,
          underlay: !isVisible || marker == null
              ? null
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    if (mapMotion.markerSelect.allowsSpatialTransform)
                      MarkerSelectionDetail(
                        marker: _markerSyncEngine.modelRecord(marker),
                        pitched: () => _renderCoordinator.cubeLayerVisible,
                        anchor: _selectedMarkerAnchorNotifier,
                        color: _resolveArtMarkerColor(marker, themeProvider),
                        zoom: () => _cameraZoom,
                      ),
                    _buildSelectedGangTip(marker, selection.selectionToken),
                  ],
                ),
          contentKey: animationKey,
          onDismiss: _kubusMapController.dismissSelection,
          cursor: SystemMouseCursors.basic,
          // Keep map interactions live while a marker is selected; only the card
          // itself should intercept input.
          blockMapGestures: false,
          dismissOnBackdropTap: false,
          placementStrategy: _markerOverlayMode == _MarkerOverlayMode.centered
              ? overlay_wrapper.KubusMarkerOverlayPlacementStrategy.centered
              : overlay_wrapper.KubusMarkerOverlayPlacementStrategy.anchored,
          anchorPreference: MapMarkerOverlayAnchorPreference.desktop,
          markerExtent: marker == null ? null : () => _markerExtent(marker),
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
            final linkedSubjects = _linkedSubjectCoordinator.resolveCached(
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
                userLocation: _userLocation,
                marker: selectedMarker,
                distance: _distance,
              ),
              venueFactText: _venueFactTextForMarker(selectedMarker),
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
            final zoomFactor = (_cameraZoom / 15.0).clamp(0.5, 1.5);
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

  bool _canOpenStreetArtClaims(ArtMarker marker) {
    return KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker);
  }

  Future<void> _openStreetArtClaimsDialog(
    ArtMarker marker, {
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  }) async {
    if (!_canOpenStreetArtClaims(marker)) return;

    final accountStillCurrent = kubusAccountHeld(context);
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.markerWriter,
      context,
      actionLabel: l10n.mapMarkerClaimButton.toLowerCase(),
      returnRoute: '/map',
      actionType: PendingActionType.claimMarker,
      targetType: PendingActionTargetType.marker,
      targetId: marker.id,
      markerId: marker.id,
      targetLabel: marker.name,
      sourceScreen: 'desktop_map_marker_claim',
    );
    if (!authenticated || !mounted || !accountStillCurrent()) {
      if (resumedIntent != null && (!mounted || !accountStillCurrent())) {
        unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && (!_isRouteVisible || !_shellVisible)) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(_resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted ||
            !accountStillCurrent() ||
            !_isRouteVisible ||
            !_shellVisible) {
          unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
              Future<void>.value());
        } else {
          _rememberRefusedMapEntry(resumedIntent);
        }
      }
      return;
    }
    if (!mounted || !accountStillCurrent()) {
      if (resumedIntent != null) {
        unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    if (resumedIntent != null &&
        (takeResumedIntent == null || !await takeResumedIntent())) {
      return;
    }
    if (!mounted) return;

    await StreetArtClaimsDialog.show(
      context: context,
      marker: marker,
      isMarkerOwner: KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
        marker: marker,
        profile: context.read<ProfileProvider>(),
      ),
      canUseDaoReviewActions: false,
    );
  }

  bool _isCurrentMarkerOpenRequest(ArtMarker marker, int? requestId) {
    if (!mounted) return false;
    if (requestId == null) return true;
    if (requestId != _markerOpenRequestId) return false;
    if (!_mapUiStateCoordinator.isSurfaceRevisionCurrent(
      _markerOpenSurfaceRevision,
    )) {
      return false;
    }
    final selectedMarkerId = _kubusMapController.selectedMarkerId;
    return selectedMarkerId == null || selectedMarkerId == marker.id;
  }

  Future<void> _handleMarkerPrimaryAction(
    ArtMarker marker, {
    Artwork? artwork,
    ExhibitionSummaryDto? exhibition,
    Exhibition? hydratedExhibition,
    KubusEvent? event,
  }) async {
    final requestId = ++_markerOpenRequestId;
    _markerOpenSurfaceRevision = _mapUiStateCoordinator.value.surfaceRevision;
    if (kDebugMode) {
      debugPrint('[marker.tap] start id=${marker.id} type=${marker.type.name}');
    }

    try {
      if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
      await _openMarkerPrimaryTarget(
        marker,
        artwork: artwork,
        exhibition: exhibition,
        hydratedExhibition: hydratedExhibition,
        event: event,
        requestId: requestId,
      );
      if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
      if (kDebugMode) {
        debugPrint('[marker.tap] opened id=${marker.id}');
      }
    } on ProviderNotFoundException catch (error, stack) {
      if (kDebugMode) {
        debugPrint('[marker.tap] ProviderNotFound id=${marker.id}: $error');
        debugPrintStack(stackTrace: stack);
      }
      if (_isCurrentMarkerOpenRequest(marker, requestId)) {
        _showMarkerOpenError();
      }
    } catch (error, stack) {
      if (kDebugMode) {
        debugPrint('[marker.tap] failed id=${marker.id}: $error');
        debugPrintStack(stackTrace: stack);
      }
      if (_isCurrentMarkerOpenRequest(marker, requestId)) {
        _showMarkerOpenError();
      }
    }
  }

  void _showMarkerOpenError() {
    if (!mounted) return;
    final message = AppLocalizations.of(context)!.commonActionFailedToast;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: KubusSnackBarTone.error,
      overMap: true,
    );
  }

  Future<void> _openMarkerPrimaryTarget(
    ArtMarker marker, {
    Artwork? artwork,
    ExhibitionSummaryDto? exhibition,
    Exhibition? hydratedExhibition,
    KubusEvent? event,
    required int requestId,
  }) async {
    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
    final resolvedEvent = event ??
        KubusMarkerOverlayHelpers.resolveLinkedEvent(
          marker: marker,
          events: context.read<EventsProvider>().events,
        );
    final presentation = resolveMarkerOverlayPresentation(
      marker: marker,
      locale: Localizations.localeOf(context).toLanguageTag(),
      artwork: artwork,
      event: resolvedEvent,
      exhibition: hydratedExhibition,
    );
    switch (presentation.primaryTarget) {
      case MapMarkerOverlayPrimaryTarget.exhibition:
        await _openExhibitionFromMarker(
          marker,
          exhibition,
          artwork,
          initialExhibition: hydratedExhibition,
          requestId: requestId,
        );
        return;
      case MapMarkerOverlayPrimaryTarget.event:
        await _openEventFromMarker(marker, resolvedEvent, requestId: requestId);
        return;
      case MapMarkerOverlayPrimaryTarget.institution:
        await _openInstitutionFromMarker(
          marker,
          presentation.linkedSubject.id,
          requestId: requestId,
        );
        return;
      case MapMarkerOverlayPrimaryTarget.artwork:
        await _openMarkerDetail(marker, artwork, requestId: requestId);
        return;
      case MapMarkerOverlayPrimaryTarget.markerInfo:
        await _openMarkerInfoDetail(
          marker,
          artwork: artwork,
          event: resolvedEvent,
          exhibition: hydratedExhibition,
          requestId: requestId,
        );
        return;
    }
  }

  Future<void> _openEventFromMarker(
    ArtMarker marker,
    KubusEvent? event, {
    required int requestId,
  }) async {
    final eventId = (event?.id ?? marker.subjectId ?? '').trim();
    if (eventId.isEmpty ||
        !AppConfig.isFeatureEnabled('events') ||
        (event == null && BackendApiService().eventsApiAvailable == false)) {
      await _openMarkerInfoDetail(marker, requestId: requestId);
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

    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
    if (fetched == null) {
      // Orphaned or unreachable event: dock marker information into the same
      // detail panel instead of opening the obsolete popup.
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    unawaited(eventsProvider.loadEventExhibitions(fetched.id, refresh: true));
    _presentEventDetails(fetched);
  }

  Future<void> _openInstitutionFromMarker(
    ArtMarker marker,
    String? linkedInstitutionId, {
    required int requestId,
  }) async {
    final institutionId =
        (linkedInstitutionId ?? marker.subjectId ?? '').trim();
    final profileTargetId = InstitutionNavigation.resolveProfileTargetId(
      institutionId: institutionId,
      data: marker.metadata,
    );
    if (institutionId.isEmpty && profileTargetId == null) {
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
    Future<void> openInstitution() => InstitutionNavigation.open(
          context,
          institutionId: institutionId,
          profileTargetId: profileTargetId,
          data: marker.metadata,
          title: marker.subjectTitle?.trim().isNotEmpty == true
              ? marker.subjectTitle!.trim()
              : marker.name,
        );
    if (profileTargetId == null) {
      await _openMarkerWithArrival(marker, openInstitution);
    } else {
      await openInstitution();
    }
  }

  Future<void> _openMarkerDetail(
    ArtMarker marker,
    Artwork? artwork, {
    required int requestId,
  }) async {
    final resolvedArtwork = await _ensureLinkedArtworkLoaded(
      marker,
      initial: artwork,
    );
    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (resolvedArtwork == null) {
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    await _openMarkerWithArrival(
      marker,
      () => _presentArtworkDetails(resolvedArtwork),
    );
  }

  Future<void> _openExhibitionFromMarker(
    ArtMarker marker,
    ExhibitionSummaryDto? exhibition,
    Artwork? artwork, {
    Exhibition? initialExhibition,
    required int requestId,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final exhibitionsProvider = context.read<ExhibitionsProvider>();

    final resolved = exhibition ?? marker.resolvedExhibitionSummary;
    final isExhibitionMarker = marker.isExhibitionMarker;

    if (resolved == null || resolved.id.isEmpty) {
      if (isExhibitionMarker) {
        await _openMarkerInfoDetail(marker, requestId: requestId);
        return;
      }
      await _openMarkerDetail(marker, artwork, requestId: requestId);
      return;
    }

    if (!AppConfig.isFeatureEnabled('exhibitions')) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapExhibitionsUnavailableToast)),
        tone: KubusSnackBarTone.warning,
        overMap: true,
      );
      setState(() {});
      return;
    }

    if (BackendApiService().exhibitionsApiAvailable == false &&
        !isExhibitionMarker) {
      await _openMarkerDetail(marker, artwork, requestId: requestId);
      return;
    }

    Object? fetchError;
    final fetched = initialExhibition ??
        await (() async {
          try {
            return await exhibitionsProvider.fetchExhibition(resolved.id);
          } catch (e) {
            fetchError = e;
            return null;
          }
        })();

    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (fetched == null) {
      final serviceUnavailable = fetchError is BackendApiRequestException &&
          ((fetchError as BackendApiRequestException).statusCode == 503 ||
              (fetchError as BackendApiRequestException).statusCode == 502 ||
              (fetchError as BackendApiRequestException).statusCode == 522 ||
              (fetchError as BackendApiRequestException).statusCode == 523 ||
              (fetchError as BackendApiRequestException).statusCode == 524 ||
              (fetchError as BackendApiRequestException).statusCode == 530);
      if (serviceUnavailable) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapExhibitionsUnavailableToast)),
          tone: KubusSnackBarTone.warning,
          overMap: true,
        );
        setState(() {});
      }
      // Missing/404 exhibition: present marker information in the shared
      // detail panel rather than the obsolete popup.
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    await _openMarkerWithArrival(
      marker,
      () => _presentExhibitionDetails(fetched),
    );
    // POAP is optional and hydrates into the already-open side panel. A
    // missing badge must not delay or suppress exhibition details.
    unawaited(
      exhibitionsProvider
          .fetchExhibitionPoap(resolved.id, force: true)
          .catchError((Object error, StackTrace _) {
        if (kDebugMode) {
          debugPrint(
            'DesktopMapScreen: exhibition POAP fetch failed: $error',
          );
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
          if (mounted && _kubusMapController.selectedMarkerId == marker.id) {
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
      if (mounted && _kubusMapController.selectedMarkerId == marker.id) {
        setState(() {});
      }
    }

    return resolvedArtwork;
  }

  Future<void> _openMarkerWithArrival(
    ArtMarker marker,
    FutureOr<Object?> Function() openDestination,
  ) =>
      KubusArrival.open(
        context: context,
        origin: _markerArrivalOrigin(),
        drawing: _markerArrivalDrawing(marker),
        openDestination: openDestination,
        finishOnDestinationReturn: false,
      );

  Rect? _markerArrivalOrigin() {
    final anchor = _selectedMarkerAnchorNotifier.value;
    final mapContext = _mapViewKey.currentContext;
    final renderObject = mapContext?.findRenderObject();
    if (anchor == null || renderObject is! RenderBox || !renderObject.hasSize) {
      return null;
    }
    final pin = renderObject.localToGlobal(anchor);
    return Rect.fromLTWH(pin.dx - 28, pin.dy - 56, 56, 56);
  }

  Widget? _markerArrivalDrawing(ArtMarker marker) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sheet = MarkerModelSheet.cached(dark);
    if (sheet == null) return null;
    return sheet.drawing(MarkerModel.forMarker(marker).image(selected: true));
  }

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
  Future<void> _openMarkerInfoDetail(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
    int? requestId,
  }) async {
    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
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
    if (!_mapUiStateCoordinator.openMarkerDetails()) return false;
    _safeSetState(() {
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
        userLocation: _userLocation,
        marker: marker,
        distance: _distance,
      ),
      linkedSubjectUnavailable: isMarkerOverlayLinkedSubjectUnavailable(marker),
    );

    return MarkerInfoDetailPanel(
      detail: detail,
      artwork: selected.artwork,
      accentColor: _resolveArtMarkerColor(marker, themeProvider),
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

  Future<void> _startMarkerCreationFlow({
    LatLng? position,
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  }) async {
    if (!AppConfig.markerWritesEnabled) return;
    final accountStillCurrent = kubusAccountHeld(context);
    final l10n = AppLocalizations.of(context)!;
    final pendingPosition =
        position ?? _pendingMarkerLocation ?? _effectiveCenter;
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
        unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }

    final targetPosition =
        position ?? _pendingMarkerLocation ?? _effectiveCenter;
    _kubusMapController.dismissSelection();
    final subjectData = await _refreshMarkerSubjectData(force: true) ??
        _snapshotMarkerSubjectData();
    if (!mounted || !accountStillCurrent()) return;
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && (!_isRouteVisible || !_shellVisible)) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(_resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted ||
            !accountStillCurrent() ||
            !_isRouteVisible ||
            !_shellVisible) {
          unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
              Future<void>.value());
        } else {
          _rememberRefusedMapEntry(resumedIntent);
        }
      }
      return;
    }
    if (!mounted || !accountStillCurrent()) {
      if (resumedIntent != null) {
        unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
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

    if (!_mapUiStateCoordinator.beginCreateMarker()) return;
    _mapTargetCoordinator.cancel();
    _createMarkerAccountStillCurrent = accountStillCurrent;
    _kubusMapController.dismissSelection();
    _safeSetState(() {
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
    final outcome = await _markerCreationCoordinator.createMarker(
      position: position,
      currentZoom: _effectiveZoom,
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
      _artMarkers.add(marker);
    });
    return true;
  }
}
