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
import '../../providers/wallet_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../models/artwork.dart';
import '../../models/public_venue_projection.dart';
import '../../models/art_marker.dart';
import '../../models/event.dart';
import '../../models/exhibition.dart';
import '../../models/map_marker_subject.dart';
import '../../config/config.dart';
import '../../core/app_route_observer.dart';
import '../../core/public_entry_navigation.dart';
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
import '../../utils/presence_marker_visit.dart';
import '../../utils/map_viewport_utils.dart';
import '../../utils/geo_bounds.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../../widgets/common/kubus_size_reporter.dart';
import '../../widgets/map_marker_style_config.dart';
import '../../widgets/artwork_creator_byline.dart';
import '../../widgets/art_map_view.dart';
import '../../widgets/map_marker_dialog.dart';
import '../../widgets/map/panels/kubus_create_marker_panel.dart';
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
import '../../features/map/shared/map_marker_collision_config.dart';
import '../../features/map/shared/map_screen_constants.dart';
import '../../features/map/shared/map_initial_viewport.dart';
import '../../features/map/shared/map_recenter_controller.dart';
import '../../features/map/shared/map_recenter_feedback.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../features/map/navigation/walking_navigation_map_coordinator.dart';
import '../../features/map/shared/map_artwork_filtering.dart';
import '../../features/map/shared/map_marker_filtering.dart';
import '../../features/map/controller/map_overview_controller.dart';
import '../../features/map/filters/map_filter_state.dart';
import '../../models/map_marker_overview.dart';
import '../../features/map/shared/map_marker_overlay_actions.dart';
import '../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../features/map/shared/map_marker_selection_resolver.dart';
import '../../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../../features/map/shared/map_overlay_sizing.dart';
import '../../features/map/shared/map_search_filter_assembly.dart';
import '../../features/map/map_layers_manager.dart';
import '../../features/map/map_overlay_stack.dart';
import '../../features/map/controller/kubus_map_controller.dart';
import '../../features/map/controller/kubus_map_marker_creation_coordinator.dart';
import '../../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../../features/map/controller/map_target_coordinator.dart';
import '../../features/map/engine/kubus_map_marker_sync_engine.dart';
import '../../features/map/session/kubus_map_session_memory.dart';
import '../../features/map/shared/map_marker_lod.dart';
import '../../features/map/shared/map_marker_regroup_gate.dart';
import '../../features/map/tutorial/map_tutorial_coordinator.dart';
import '../../utils/design_tokens.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/kubus_map_tokens.dart';
import '../../utils/kubus_color_roles.dart';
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
import '../../widgets/map/kubus_map_chrome.dart';
import '../../widgets/map/dialogs/street_art_claims_dialog.dart';
import '../../widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import '../../widgets/map/kubus_map_glass_surface.dart';
import '../../widgets/common/kubus_filter_panel.dart';
import '../../features/map/detail/marker_info_detail_presentation.dart';
import '../../widgets/map/panels/marker_info_detail_view.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_map_controls.dart';
import '../../widgets/common/marker_attribution_section.dart';
import '../../widgets/common/kubus_sort_option.dart';
import '../../widgets/common/kubus_search_overlay_scaffold.dart';
import '../../widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart'
    as overlay_wrapper;
import '../../widgets/detail/artwork_engagement_sections.dart';
import '../../widgets/detail/detail_shell_primitives.dart';
import '../../widgets/detail/poap_detail_card.dart';
import '../../widgets/search/kubus_general_search.dart';
import '../../widgets/search/kubus_search_config.dart';
import '../../widgets/search/kubus_search_controller.dart';
import '../../widgets/search/kubus_search_result.dart';
import '../../widgets/map/panels/kubus_detail_panel.dart';
import '../../features/map/nearby/nearby_art_controller.dart';
import '../../features/map/nearby/public_programme_flag_tracker.dart';
import '../../features/map/nearby/public_programme_flags.dart';
import '../../features/map/nearby/public_programme_viewport_loader.dart';
import '../../widgets/map/nearby/kubus_nearby_art_panel.dart';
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
    with WidgetsBindingObserver, TickerProviderStateMixin, RouteAware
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

  /// Laid-out width of the bottom-right control cluster; the discovery card
  /// above it takes exactly this width so the group reads as one block.
  double? _controlClusterWidth;
  MapLayersManager? _layersManager;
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
  bool _isometricViewEnabled = false;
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
  Object? _publicMarkerUrlClaim;
  String? _publicMarkerUrlClaimId;
  String? _publicMarkerUrlLanguage;
  PageRoute<dynamic>? _subscribedRoute;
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
  KubusMapSessionMemory? _sessionMemory;
  ArtMarker? _pendingRestoreMarker;
  bool _initialLocaleResolved = false;
  LatLng? _pendingTargetMarkerLoad;
  Completer<void>? _pendingTargetMarkerLoadCompleter;
  double _lastBearing = 0.0;
  double _lastPitch = 0.0;
  DateTime _lastCameraUpdateTime = DateTime.now();
  static const Duration _cameraUpdateThrottle =
      MapScreenConstants.cameraUpdateThrottle; // ~60fps
  bool _styleInitialized = false;
  bool _styleInitializationInProgress = false;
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
      onLoading: () => _setProgrammeVenues(const []),
      onLoaded: (venues) {
        _setProgrammeVenues(venues);
        _programmeFlagsTracker.update(venues);
      },
      onFailure: (error) {
        AppConfig.debugPrint(
          'DesktopMapScreen: nearby programme read failed: $error',
        );
        _programmeFlagsTracker.recordFailure();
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
          _mapSearchController.dismissOverlay();
          // The nearby rail is not part of the marker context: it owns the
          // right gutter and survives a marker tap, keeping both its list
          // scroll offset and the anchor its distances are measured from.
          final keepNearbyRail =
              _rightSidebarContent == _RightSidebarContent.nearby;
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
            _renderCoordinator.startSelectionPopAnimation();
            _maybeRecordPresenceVisitForMarker(marker);
            final stackToPrefetch =
                nextStack.isNotEmpty ? nextStack : <ArtMarker>[marker];
            unawaited(_prefetchStackArtworkData(stackToPrefetch));
          } else if (stackChanged) {
            unawaited(_prefetchStackArtworkData(nextStack));
          }
          // Keep the active overlay card hydrated even when paging within an
          // existing stack selection, where the selection token does not change.
          unawaited(_ensureLinkedArtworkLoaded(marker, allowAutoSelect: false));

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
                );
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncMarkerStackPager();
        });
        _mapTargetCoordinator.selectionChanged(state.selectedMarkerId);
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
      fetchMarkersByArtwork: MapDataController().getArtMarkersByArtwork,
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
    if (widget.walkingNavigationIntent != null &&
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
      final bool shouldAnimateToUser =
          widget.initialCenter == null && widget.autoFollow;
      _refreshUserLocation(
        animate: shouldAnimateToUser,
        requestPermission: widget.walkingNavigationIntent != null,
      );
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
    _resolveInitialLocaleViewport();
    if (widget.walkingNavigationIntent != null) {
      _walkingNavigationProvider ??= context.read<WalkingNavigationProvider>();
      if (!_walkingSessionStartScheduled) {
        _walkingSessionStartScheduled = true;
        // `start` notifies listeners; running it during the build phase makes
        // the provider scope rebuild mid-build.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final provider = _walkingNavigationProvider;
          final intent = widget.walkingNavigationIntent;
          if (provider == null || intent == null) return;
          _walkingNavigationLease ??= provider.start(intent);
        });
      }
    }
    final media = MediaQuery.of(context);
    _kubusMapController.setReduceMotion(
      media.disableAnimations || media.accessibleNavigation,
    );
    _renderCoordinator.updateAmbientTicker();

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
          hasWalkingIntent: widget.walkingNavigationIntent != null,
        )) {
      _cameraCenter = saved.center;
      _cameraZoom = saved.zoom;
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
      unawaited(_mapTutorialCoordinator.maybeStart());
    });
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
      _isometricViewEnabled = widget.walkingNavigationIntent != null
          ? true
          : next.isometricViewEnabled;
    });
  }

  Future<void> _loadMapViewPreferences() async {
    final prefs = await _mapViewPreferencesController.load();
    if (!mounted) return;
    setState(() {
      _isometricViewEnabled = widget.walkingNavigationIntent != null
          ? true
          : prefs.isometricViewEnabled;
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
    if (previous.scope != next.scope) {
      _loadedViewportBounds = null;
      _loadedViewportZoomBucket = null;
    }
    setState(() => _filterState = next);
    if (layersChanged) {
      _kubusMapController.setMarkerTypeVisibility(_markerLayerVisibility);
      _renderCoordinator.requestStyleUpdate(force: true);
    }
    _applyVisibleMarkers();
    _requestMarkerVisualSync(force: true);
    if (next.scope == KubusMapScope.nearMe && _userLocation == null) {
      unawaited(_refreshUserLocation(requestPermission: true));
    }
    if (requiresDataReload) {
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
      _applyIsometricCamera(enabled: enabled, adjustZoomForScale: true),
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
          icon: Icons.map_outlined,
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
          icon: Icons.place_outlined,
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
          icon: Icons.view_list,
          title: l10n.mapTutorialStepNearbyTitle,
          body: l10n.mapTutorialStepNearbyDesktopBody,
          advanceOnTargetTap: false,
          onTargetTap: _openNearbyArtPanel,
        ),
      ),
      MapTutorialStepBinding(
        id: 'types',
        isAnchorAvailable: () => _tutorialFilterChipsKey.currentContext != null,
        step: TutorialStepDefinition(
          targetKey: _tutorialFilterChipsKey,
          icon: Icons.auto_awesome,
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
          icon: Icons.tune,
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
          icon: Icons.search,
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
  void _handleCameraIdle() {
    if (!mounted) return;
    // This comes first because it needs no platform view: it measures the
    // viewport itself once its wait is over.
    _scheduleProgrammeVenueLoad();
    if (_mapController == null) return;
    final wasProgrammatic = _kubusMapController.programmaticCameraMove;
    if (wasProgrammatic) _mapEngagement.resetBaseline();
    _kubusMapController.handleCameraIdle(
      fromProgrammaticMove: wasProgrammatic,
    );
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

  int _programmeVenuesRebuilds = 0;

  /// How often a programme read rebuilt the screen. For tests.
  @visibleForTesting
  int get debugProgrammeVenuesRebuildsForTest => _programmeVenuesRebuilds;

  /// Opens the nearby panel as a user would. For tests.
  @visibleForTesting
  void debugOpenNearbyPanelForTest() {
    _openNearbyArtPanel();
  }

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
        _finishDesktopMarkerCreation();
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

  void _mergeDirectTargetMarkers(List<ArtMarker> markers) {
    if (!mounted || markers.isEmpty) return;
    final merged = ArtMarkerListDiff.upsertById(
      current: _artMarkers,
      updates: markers,
    );
    if (_markersEquivalent(_artMarkers, merged)) return;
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
    messenger.showKubusSnackBar(SnackBar(content: Text(message)));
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
    if (!_initialLocaleViewportApplied &&
        MapInitialViewport.shouldApplyLocaleFallback(
          hasExplicitTarget: widget.initialCenter != null ||
              widget.initialZoom != null ||
              _hasInitialDirectTarget,
          hasWalkingIntent: widget.walkingNavigationIntent != null,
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
    if (_isRouteVisible == isVisible) return;
    if (!isVisible) {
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
    if (_isLoadingMarkers) {
      _pendingTargetMarkerLoad = position;
      return (_pendingTargetMarkerLoadCompleter ??= Completer<void>()).future;
    }

    await _loadMarkersAroundTargetNow(position);
  }

  Future<void> _loadMarkersAroundTargetNow(LatLng position) async {
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!_pollingEnabled || _isLoadingMarkers) return;

    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();
    final requestId = ++_markerRequestId;
    _isLoadingMarkers = true;

    try {
      _perf.recordFetch('markers:target-radius');
      final result = await MapMarkerHelper.loadAndHydrateMarkers(
        artworkProvider: artworkProvider,
        mapMarkerService: _mapMarkerService,
        center: position,
        radiusKm: math.max(_effectiveSearchRadiusKm, 5),
        forceRefresh: true,
        filtersKey: _markerQueryFiltersKey(),
      );
      if (!mounted || requestId != _markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;

      _mergeDirectTargetMarkers(result.markers);
      unawaited(_syncMapMarkers(themeProvider: themeProvider));
    } catch (error) {
      AppConfig.debugPrint(
        'DesktopMapScreen: error loading target markers: $error',
      );
    } finally {
      if (requestId == _markerRequestId) {
        _isLoadingMarkers = false;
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
    final completer = _pendingTargetMarkerLoadCompleter;
    if (position == null || completer == null) return;

    _pendingTargetMarkerLoad = null;
    _pendingTargetMarkerLoadCompleter = null;
    unawaited(
      _loadMarkersAroundTargetNow(position).whenComplete(() {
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
          await _applyIsometricCamera(enabled: _isometricViewEnabled);
          await _syncUserLocation();
          if (widget.walkingNavigationIntent != null && mounted) {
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

  Widget _buildWalkingNavigationOverlay() {
    return KubusWalkingNavigationBinding(
      coordinator: _walkingCoordinator,
      builder: (context, navigation) {
        if (!navigation.isVisible) return const SizedBox.shrink();
        return Positioned(
          top: KubusMapMetrics.desktopContextPanelTopInset,
          left: _islandInset,
          right: 0,
          child: Align(
            alignment: Alignment.topCenter,
            child: KubusWalkingNavigationPanel(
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
          ),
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

  /// Route overview padding: the desktop navigation panel and Nearby Art rail
  /// occupy the leading edge, so the route is fitted into the remaining canvas.
  Future<void> _fitWalkingRouteBounds(WalkingRouteBounds bounds) async {
    if (!mounted) return;
    await _kubusMapController.fitBounds(
      bounds.southWest,
      bounds.northEast,
      padding: EdgeInsets.only(
        left: _walkingRouteOverviewSidePadding + _islandInset,
        right: KubusSpacing.xl,
        top: KubusSpacing.xl,
        bottom: _walkingRouteOverviewBottomPadding,
      ),
    );
  }

  static const double _walkingRouteOverviewSidePadding = 380;
  static const double _walkingRouteOverviewBottomPadding = 120;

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
    if (!navigation.stopOwned(_walkingNavigationLease)) return;
    unawaited(_walkingLocationCoordinator.stop());
    setState(() {
      _autoFollow = false;
      _isometricViewEnabled = false;
    });
    _kubusMapController.setAutoFollow(false);
    _kubusMapController.dismissSelection();
    unawaited(_applyIsometricCamera(enabled: false));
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
    if (!navigation.needsLiveLocation) {
      await navigation.retry(lease: _walkingNavigationLease);
      return;
    }
    await navigation.retry(lease: _walkingNavigationLease);
    await _refreshUserLocation(animate: true, requestPermission: true);
    if (!mounted) return;
    if (!navigation.needsLiveLocation) {
      await navigation.retry(lease: _walkingNavigationLease);
    }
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

  void _queueMarkerRefresh({required bool fromGesture}) {
    _mapDataCoordinator.queueMarkerRefresh(fromGesture: fromGesture);
  }

  Future<void> _applyIsometricCamera({
    required bool enabled,
    bool adjustZoomForScale = false,
  }) async {
    final cameraMotion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).clusterExpand;
    final nextZoom = await _mapCameraController.applyIsometricCamera(
      enabled: enabled,
      center: _cameraCenter,
      zoom: _cameraZoom,
      bearing: _lastBearing,
      adjustZoomForScale: adjustZoomForScale,
      duration: cameraMotion.duration,
    );
    if (adjustZoomForScale) {
      _cameraZoom = nextZoom;
    }
    if (!mounted) return;
    unawaited(_renderCoordinator.updateRenderMode());
  }

  Future<void> _moveCamera(LatLng target, double zoom) async {
    _cameraCenter = target;
    _cameraZoom = zoom;
    final tilt =
        _isometricViewEnabled && AppConfig.isFeatureEnabled('mapIsometricView')
            ? 54.736
            : 0.0;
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

  double _desiredPitch() {
    if (!_isometricViewEnabled) return 0.0;
    if (!AppConfig.isFeatureEnabled('mapIsometricView')) return 0.0;
    return 54.736;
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
    if (_lastMarkerOverlayNudgeSelectionToken == selection.selectionToken) {
      return;
    }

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
        compositionYOffsetPx: plan.compositionYOffsetPx,
        queueIfNotReady: false,
      )
          .then((_) {
        if (!mounted) return;
        _kubusMapController.queueOverlayAnchorRefresh(force: true);
      }),
    );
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
    _programmeViewportLoader.dispose();
    _programmeFlagsTracker.dispose();
    PublicFallbackService().removeListener(_handlePublicFallbackModeChanged);
    PublicEntryNavigation.instance.release(_publicMarkerUrlClaim);
    _publicMarkerUrlClaim = null;
    _publicMarkerUrlClaimId = null;
    _recenter.dispose();
    _userLocationAnimator.dispose();
    _compassSubscription?.cancel();
    _headingExpiryTimer?.cancel();
    if (widget.walkingNavigationIntent != null) {
      _walkingNavigationProvider?.stopOwned(_walkingNavigationLease);
    }
    _markerSyncEngine.dispose();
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
    _mapUiStateCoordinator.dispose();
    _mapTargetCoordinator.dispose();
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
        final showLocalNearbyPanel = _isRightSidebarOpen;
        final showMarkerPreview =
            uiState.contextSurface == MapContextSurface.markerPreview;
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final mapMotion = KubusMapMotion.fromMediaQuery(
          animationTheme: animationTheme,
          mediaQuery: MediaQuery.of(context),
        );
        final contextPanelWidth =
            KubusMapMetrics.resolveDesktopContextPanelWidth(viewportWidth);
        final showDiscoveryChrome = mapContextAllowsDiscoveryChrome(
          uiState.contextSurface,
        );
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape):
                _handleMapContextBack,
          },
          child: PopScope(
            canPop: uiState.contextSurface == MapContextSurface.none,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _handleMapContextBack();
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

                    if (platformBackdropHostEnabled)
                      KubusMapPlatformBackdropHost(
                        controller: _mapBackdropHostController,
                        enabled: true,
                      ),

                    _buildSearchOverlayScaffold(
                      themeProvider,
                      mapMotion: mapMotion,
                      contextPanelWidth: contextPanelWidth,
                      nearbyPanelOpen: showLocalNearbyPanel,
                    ),

                    // Left side panel (artwork/exhibition details or filters)
                    AnimatedPositioned(
                      duration: mapMotion.panelEnter.duration,
                      curve: mapMotion.panelEnter.curve,
                      left: _isLeftPanelVisible
                          ? _islandInset
                          : -(contextPanelWidth +
                              KubusMapMetrics.desktopChromeInset),
                      top: KubusMapMetrics.desktopContextPanelTopInset,
                      bottom: KubusMapMetrics.desktopContextPanelBottomInset,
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

                    // Local nearby sidebar (only when DesktopMapScreen is opened
                    // outside of DesktopShellScope).
                    AnimatedPositioned(
                      duration: mapMotion.panelEnter.duration,
                      curve: mapMotion.panelEnter.curve,
                      right: showLocalNearbyPanel
                          ? 0
                          : -(contextPanelWidth +
                              KubusMapMetrics.desktopChromeInset),
                      top: 0,
                      bottom: 0,
                      width: contextPanelWidth,
                      child: showLocalNearbyPanel
                          ? Consumer<ArtworkProvider>(
                              builder: (context, artworkProvider, _) {
                                return _buildRightSidebarContent(
                                  themeProvider,
                                  artworkProvider,
                                );
                              },
                            )
                          : const SizedBox.shrink(),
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

                    if (widget.walkingNavigationIntent != null)
                      _buildWalkingNavigationOverlay(),

                    // Discovery path card + attribution + map controls (bottom-right).
                    //
                    // The discovery card sits directly above the controls and expands
                    // upward (the bottom-anchored stack keeps the controls fixed). The
                    // custom attribution button is bottom-aligned to the LEFT of the
                    // control toolbar instead of being left in the default
                    // MapLibre/OSM corner. This cluster is the last child in the Stack
                    // so the discovery path and controls always render above the map,
                    // side panels, glass chrome and any anchored marker overlay card.
                    // Engagement prompt, anchored to the left gutter so the
                    // control toolbar and attribution cluster on the right stay
                    // clear. Declared before that cluster so the controls
                    // always render above it.
                    Positioned(
                      left: math.max(
                            _islandInset,
                            KubusMapMetrics.desktopChromeInset,
                          ) +
                          (_hasLeftDetailPanel ? contextPanelWidth : 0),
                      bottom: KubusMapMetrics.desktopChromeInset +
                          KubusHeaderMetrics.actionHitArea +
                          KubusSpacing.sm,
                      // Blocked like the other chrome over the platform view.
                      child: MapOverlayBlocker(
                        child: const SizedBox(
                          width: 360,
                          child: KubusActivationPromptCard(maxWidth: 360),
                        ),
                      ),
                    ),
                    Positioned(
                      left: math.max(
                            _islandInset,
                            KubusMapMetrics.desktopChromeInset,
                          ) +
                          (_hasLeftDetailPanel ? contextPanelWidth : 0),
                      right: showLocalNearbyPanel
                          ? contextPanelWidth +
                              KubusMapMetrics.desktopChromeInset
                          : KubusMapMetrics.desktopChromeInset,
                      bottom: KubusMapMetrics.desktopChromeInset,
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Consumer<TaskProvider>(
                          builder: (context, taskProvider, _) {
                            final activeProgress =
                                taskProvider.getActiveTaskProgress();
                            return MapOverlayBlocker(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  // Basemap credit: the compact info button
                                  // sits beside the control cluster, bottom
                                  // aligned with it (spelled out for a few
                                  // seconds on arrival, then collapsed).
                                  _buildDesktopAttributionButton(),
                                  const SizedBox(width: KubusSpacing.sm),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      // Always reserve a discovery path area on desktop:
                                      // show progress when present, otherwise a compact
                                      // idle card. It sits directly above the controls,
                                      // exactly as wide as the control cluster, and
                                      // never collides with search/filters/cards.
                                      if (showDiscoveryChrome) ...[
                                        SizedBox(
                                          width: _controlClusterWidth,
                                          child: activeProgress.isNotEmpty
                                              ? _buildDiscoveryCard(
                                                  taskProvider,
                                                )
                                              : _buildDiscoveryIdleCard(),
                                        ),
                                        const SizedBox(height: KubusSpacing.sm),
                                      ],
                                      KubusSizeReporter(
                                        onSize: (size) {
                                          if (!mounted) return;
                                          final width =
                                              size.width.roundToDouble();
                                          if (_controlClusterWidth == width) {
                                            return;
                                          }
                                          setState(
                                            () => _controlClusterWidth = width,
                                          );
                                        },
                                        child: _buildMapControls(themeProvider),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMapLayer(ThemeProvider themeProvider) {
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
          minZoom: 3.0,
          maxZoom: 24.0,
          isDarkMode: isDark,
          styleAsset: styleAsset,
          attributionButtonPosition: ml.AttributionButtonPosition.bottomLeft,
          attributionButtonMargins: math.Point<double>(
            24.0,
            KubusSpacing.xl.toDouble(),
          ),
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
  }) async {
    final revision = _recenter.revision;
    final result = await _acquireUserFix(requestPermission: requestPermission);
    final fix = result.fix;
    if (!mounted || !result.isAvailable || fix == null) return;
    if (revision != _recenter.revision || _recenter.hasPendingRequest) return;
    if (animate || _autoFollow) {
      _moveCamera(fix.position, math.max(_effectiveZoom, 15));
    }
  }

  /// Acquires one live fix and applies it to the map's location state. It never
  /// moves the camera; callers decide that.
  Future<WalkingLocationAccessResult> _acquireUserFix({
    required bool requestPermission,
  }) async {
    final navigation = _walkingNavigationProvider;
    if (requestPermission && navigation?.isVisible == true) {
      navigation!.beginLocationRequest(lease: _walkingNavigationLease);
    }
    final result = await _walkingLocationApi.acquireLiveFix(
      requestPermission: requestPermission,
    );
    final fix = result.fix;
    if (!result.isAvailable || fix == null) {
      if (navigation?.isVisible == true) {
        navigation!.reportLocationAccess(
          result.status,
          lease: _walkingNavigationLease,
        );
      }
      if (requestPermission &&
          _filterState.scope == KubusMapScope.nearMe &&
          mounted) {
        setState(() {
          _filterState = _filterState.withScope(
            KubusMapScope.currentViewport,
          );
          _loadedViewportBounds = null;
          _loadedViewportZoomBucket = null;
        });
        unawaited(_loadMarkersForCurrentView(force: true));
      }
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
    unawaited(_syncUserLocation());
    final walkingNavigation = navigation;
    if (walkingNavigation != null && walkingNavigation.isVisible) {
      await walkingNavigation.updatePosition(
        current,
        accuracyMeters: fix.accuracyMeters,
        lease: _walkingNavigationLease,
      );
      if (!mounted) return result;
      _startWalkingPositionStream();
    }
    WalkingNavigationDiagnostics.record('live_fix_acquired');
    _mapDataCoordinator.refreshNearMeForLocation(current);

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
          );
    }
    return result;
  }

  void _startWalkingPositionStream() {
    if (_walkingLocationCoordinator.isRunning ||
        widget.walkingNavigationIntent == null) {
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

  Widget _buildSearchOverlayScaffold(
    ThemeProvider themeProvider, {
    required KubusMapMotion mapMotion,
    required double contextPanelWidth,
    required bool nearbyPanelOpen,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return KeyedSubtree(
      key: _tutorialSearchPanelKey,
      child: KubusMapSearchOverlayAssembly(
        controller: _mapSearchController,
        layout: KubusSearchOverlayLayout.sidePanel,
        // Hostless: the outer scaffold is layout-only; each individual control
        // (search field, chips, filter button) carries its own glass surface.
        // This removes the unwanted outer card behind the whole row.
        sidePanelSurfaceMode: KubusSearchSidePanelSurfaceMode.hostless,
        sidePanelAnimated: true,
        positionAnimationDuration: mapMotion.panelEnter.duration,
        positionAnimationCurve: mapMotion.panelEnter.curve,
        panelInsets: EdgeInsets.fromLTRB(
          math.max(_islandInset, KubusSpacing.lg),
          KubusSpacing.sm + KubusSpacing.xs,
          KubusSpacing.lg,
          0,
        ),
        maxWidth: KubusMapMetrics.resolveSearchWidth(
          MediaQuery.sizeOf(context).width,
        ),
        // Hostless: there is no surface to pad inside of, and the panel inset
        // already holds the row off the side edges. Horizontal inner padding
        // only took width away from the field; the vertical rhythm is kept.
        sidePanelInnerPadding: const EdgeInsets.symmetric(
          vertical: KubusSpacing.md,
        ),
        rightInset: nearbyPanelOpen ? contextPanelWidth : 0,
        // The family square carries the brand; the map header is title only.
        leading: Semantics(
          header: true,
          child: Text(
            l10n.desktopMapTitleDiscover,
            style: KubusTextStyles.screenTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        searchField: _buildDesktopSearchField(l10n, themeProvider),
        // What is narrowing the map, with a clear for each. Hidden while the
        // filters panel is open: it shows and resets the same state.
        extraContent: _showFiltersPanel
            ? null
            : KubusMapConstraintStripBinding(
                searchController: _mapSearchController,
                filters: _filterState,
                hasLocation: _userLocation != null,
                onFiltersChanged: _handleFilterStateChanged,
                accentColor: themeProvider.accentColor,
              ),
        accentColor: themeProvider.accentColor,
        minCharsHint: l10n.mapSearchMinCharsHint,
        noResultsText: l10n.commonNoResultsFound,
        onResultTap: (result) {
          unawaited(_handleSearchResultTap(result));
        },
      ),
    );
  }

  Widget _buildDesktopSearchField(
    AppLocalizations l10n,
    ThemeProvider themeProvider,
  ) {
    // No hard width cap here: the side-panel assembly resolves the field width
    // (comfortable when idle, expanded toward the right when focused / a query
    // is active) and the scaffold lays the field out at that width.
    //
    // The filter control lives INSIDE the field's flat surface (as on mobile),
    // so search and filter read as one bar instead of two stacked glass boxes.
    return KeyedSubtree(
      key: _tutorialSearchKey,
      child: KubusGeneralSearch(
        controller: _mapSearchController,
        focusNode: _mapSearchFocusNode,
        hintText: l10n.mapSearchHint,
        semanticsLabel: l10n.mapSearchHint,
        enableBlur: false,
        useMapGlassSurface: true,
        mouseCursor: SystemMouseCursors.text,
        onSubmitted: _handleSearchSubmit,
        trailingBuilder: (context, query) {
          if (query.trim().isNotEmpty) {
            return _buildDesktopSearchClear(l10n);
          }
          return _buildDesktopFilterToggle(l10n, themeProvider.accentColor);
        },
      ),
    );
  }

  Widget _buildDesktopSearchClear(AppLocalizations l10n) {
    return KubusMapChromeIconButton(
      icon: Icons.close,
      tooltip: l10n.mapClearSearchTooltip,
      onPressed: () => _mapSearchController.clearQueryWithContext(context),
    );
  }

  Widget _buildDesktopFilterToggle(AppLocalizations l10n, Color accent) {
    final count = _filterState.activeFilterCount;
    final tooltip = _showFiltersPanel
        ? l10n.commonClose
        : (count == 0
            ? l10n.mapFiltersTitle
            : l10n.mapFilterActiveCountLabel(count));
    return KeyedSubtree(
      key: _tutorialFilterChipsKey,
      child: KeyedSubtree(
        key: _tutorialFiltersButtonKey,
        child: KubusMapChromeIconButton(
          icon: _showFiltersPanel ? Icons.close : Icons.tune,
          tooltip: tooltip,
          active: _showFiltersPanel,
          accentColor: accent,
          badgeCount: count,
          tooltipPreferBelow: true,
          tooltipVerticalOffset: 18,
          tooltipMargin: const EdgeInsets.symmetric(horizontal: 24),
          onPressed: () {
            if (_showFiltersPanel) {
              _closeDesktopFiltersPanel();
            } else {
              _openDesktopFiltersPanel();
            }
          },
        ),
      ),
    );
  }

  /// The single left-panel child hosted by the sliding [AnimatedPositioned].
  ///
  /// Detail panels (artwork/exhibition/event) only exist while selected, so
  /// their platform backdrop regions register fresh when they appear. The
  /// filter panel, by contrast, shares the same slot and is the slot's resting
  /// child when nothing is selected — and the slot lives offscreen
  /// (`left: -400`) whenever [_isLeftPanelVisible] is false. To avoid measuring
  /// a backdrop region at that stale offscreen geometry (which is why the blur
  /// previously only appeared after an unrelated interaction), the filter panel
  /// only builds its region-tracked surface when actually open. A stable key
  /// per state keeps the open panel's element (and its region tracker) alive for
  /// the whole open lifetime and tears it down cleanly on close.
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
        child: _buildExhibitionDetailPanel(themeProvider, animationTheme),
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
        child: _buildArtworkDetailPanel(themeProvider, animationTheme),
      );
    }
    if (showDetails && _selectedMarkerInfo != null) {
      return Semantics(
        label: l10n.commonDetails,
        container: true,
        child: _buildMarkerInfoDetailPanel(themeProvider),
      );
    }

    // A keyed AnimatedSwitcher is the single open/close mechanism (mirroring the
    // mobile filter panel). The closed state is an empty placeholder that builds
    // NO live KubusFilterPanel and therefore no platform backdrop region, so the
    // tracker never measures the offscreen/stale geometry. The switcher also
    // defers tearing down the open panel until its out-transition completes, so
    // the region tracker's dispose (which removes its region and notifies the
    // backdrop controller) never runs while the widget tree is locked.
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
              child: _buildFiltersPanel(
                themeProvider,
                enableBackdropRegion: true,
              ),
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

  /// Opens the desktop filter panel and primes its backdrop region.
  ///
  /// Centralizes the dominant-surface transition + backdrop sync so every entry point
  /// (the search-row toggle, the tutorial step) gets correct blur on the first
  /// open frame instead of only after a later interaction.
  void _openDesktopFiltersPanel() {
    _mapSearchController.dismissOverlay();
    final accepted = _mapUiStateCoordinator.openSurface(
      MapContextSurface.filters,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (!accepted && !_showFiltersPanel) return;
    _scheduleFilterPanelBackdropSync();
  }

  void _closeDesktopFiltersPanel() {
    if (!_showFiltersPanel) return;
    if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
      _mapUiStateCoordinator.closeSurface(MapContextSurface.filters);
    }
  }

  /// Forces the platform backdrop region tracker to re-measure the desktop
  /// filter panel as it slides into its final geometry.
  ///
  /// The left panel slides in via [AnimatedPositioned], which animates the
  /// panel's offset WITHOUT rebuilding the region-tracker subtree. A single
  /// open frame would therefore measure the region at the start (offscreen)
  /// position and leave it stale until an unrelated rebuild — exactly the
  /// "blur appears only after interaction" symptom. These scheduled rebuilds
  /// re-run the tracker at the panel's mid- and final-slide geometry so the
  /// blur is correct without waiting for user interaction. No-op off web, where
  /// the panel uses the sheen/tint fallback (no DOM backdrop region).
  void _scheduleFilterPanelBackdropSync() {
    if (!kIsWeb) return;
    final medium = context.animationTheme.medium;
    void resync() {
      if (!mounted || !_showFiltersPanel) return;
      // A bare rebuild re-runs KubusMapBackdropRegionTracker, which re-measures
      // the panel's current (animated) geometry and upserts the region.
      setState(() {});
    }

    // First open frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => resync());
    // Halfway through the slide (covers short/long animation curves).
    Future.delayed(medium ~/ 2, resync);
    // After the slide settles at the final, visible geometry.
    Future.delayed(medium + const Duration(milliseconds: 32), resync);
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
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme,
  ) {
    // Guard against null to prevent race condition between check and access.
    final selectedArtwork = _selectedArtwork;
    if (selectedArtwork == null) {
      return const SizedBox.shrink();
    }
    final hydratedArtwork = context.select<ArtworkProvider, Artwork?>(
      (provider) => provider.getArtworkById(selectedArtwork.id),
    );
    // Get the latest artwork from provider to ensure like/save states are updated
    final artwork = hydratedArtwork ?? selectedArtwork;
    final artworkProvider = context.read<ArtworkProvider>();
    final savedItemsProvider = context.read<SavedItemsProvider>();
    final selectedMarker = _kubusMapController.selectedMarkerData;
    final scheme = Theme.of(context).colorScheme;
    final accent = themeProvider.accentColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final isSignedIn = context.select<ProfileProvider, bool>(
      (provider) => provider.isSignedIn,
    );
    final coverUrl = ArtworkMediaResolver.resolveCover(
      artwork: artwork,
      metadata: selectedMarker?.metadata ?? artwork.metadata,
    );
    final distanceLabel = _formatDistanceToArtwork(artwork);
    final categoryLabel = artwork.category.trim();
    final isSaved = savedItemsProvider.isArtworkSaved(artwork.id);
    final arBadge = artwork.arEnabled
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: isDark ? 0.88 : 0.92),
              borderRadius: BorderRadius.circular(KubusRadius.xl),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.view_in_ar, size: 16, color: accent),
                const SizedBox(width: 6),
                Text(
                  l10n.mapArReadyChipLabel,
                  style: KubusTextStyles.navMetaLabel.copyWith(
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ),
          )
        : null;

    return KubusDetailPanel(
      kind: DetailPanelKind.artwork,
      presentation: PanelPresentation.sidePanel,
      margin: const EdgeInsets.only(left: 24),
      blurPolicy: KubusMapBlurPolicy.forceMapChromeWhenCapable,
      overMapPlatformView: true,
      enablePlatformBackdropRegion: true,
      backdropRegionId: 'desktop-map-marker-detail-panel',
      header: DetailHeader(
        imageUrl: coverUrl,
        imageVersion: KubusCachedImage.versionTokenFromDate(
          artwork.updatedAt ?? artwork.createdAt,
        ),
        height: 248,
        accentColor: accent,
        closeTooltip: l10n.commonClose,
        onClose: _closeDesktopMarkerDetails,
        badge: arBadge,
        closeAccentColor: themeProvider.accentColor,
        fallbackIcon: Icons.image_not_supported,
      ),
      sections: [
        Padding(
          padding: const EdgeInsets.all(KubusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailIdentityBlock(
                title: artwork.title,
                kicker: l10n.commonArtwork,
              ),
              const SizedBox(height: KubusSpacing.xs),
              ArtworkCreatorByline(
                artwork: artwork,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: KubusHeaderMetrics.screenSubtitle,
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                maxLines: 1,
              ),
              const SizedBox(height: KubusSpacing.md),
              DetailMetadataBlock(
                compact: true,
                items: [
                  if (distanceLabel != null)
                    DetailMetaItem(icon: Icons.near_me, label: distanceLabel),
                  if (categoryLabel.isNotEmpty && categoryLabel != 'General')
                    DetailMetaItem(
                      icon: Icons.palette_outlined,
                      label: categoryLabel,
                    ),
                  DetailMetaItem(
                    icon: Icons.calendar_today_outlined,
                    label: _formatPanelDate(artwork.createdAt),
                  ),
                ],
              ),
              const SizedBox(height: KubusSpacing.lg),
              DetailActionsSection(
                title: l10n.commonActions,
                labelPosition: DetailActionLabelPosition.afterPrimary,
                primaryToLabelSpacing: KubusSpacing.md,
                // Six secondary actions at most; Directions is pinned so it
                // leads the grid and is never moved behind More.
                maxVisibleActions: 6,
                secondaryLayout: DetailSecondaryActionLayout.grid,
                primaryAction: SizedBox(
                  width: double.infinity,
                  child: DetailPrimaryCtaButton(
                    onPressed: () {
                      unawaited(
                        openArtwork(
                          context,
                          artwork.id,
                          source: 'desktop_map',
                          attendanceMarkerId: artwork.arMarkerId,
                        ),
                      );
                    },
                    icon: Icons.info_outline,
                    iconSize: 18,
                    label: l10n.commonViewDetails,
                    backgroundColor: accent,
                    foregroundColor: AppColorUtils.contrastText(accent),
                  ),
                ),
                actions: [
                  if (artwork.arEnabled &&
                      AppConfig.isFeatureEnabled('ar') &&
                      !kIsWeb)
                    DetailSecondaryAction(
                      icon: Icons.view_in_ar,
                      label: l10n.commonViewInAr,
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
                      tooltip: l10n.commonViewInAr,
                    ),
                  DetailSecondaryAction(
                    icon: isSaved ? Icons.bookmark : Icons.bookmark_border,
                    label: isSaved ? l10n.commonSavedToast : l10n.commonSave,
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
                    isActive: isSaved,
                    activeColor: accent,
                    tooltip: l10n.commonSave,
                  ),
                  DetailSecondaryAction(
                    icon: artwork.isLikedByCurrentUser
                        ? Icons.favorite
                        : Icons.favorite_border,
                    label: '${artwork.likesCount}',
                    semanticsLabel:
                        '${l10n.commonLikes}, ${artwork.likesCount}',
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
                    isActive: artwork.isLikedByCurrentUser,
                    activeColor: scheme.error,
                    tooltip: l10n.commonLikes,
                  ),
                  DetailSecondaryAction(
                    icon: Icons.comment_outlined,
                    label: '${artwork.commentsCount}',
                    semanticsLabel:
                        '${l10n.commonComments}, ${artwork.commentsCount}',
                    onTap: () {
                      _mapCommentsPanelController.openAndScrollToTop();
                    },
                    tooltip: l10n.commonComments,
                  ),
                  DetailSecondaryAction(
                    icon: Icons.share,
                    label: l10n.commonShare,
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
                    tooltip: l10n.commonShare,
                  ),
                  if (MapDestination.isValidCoordinate(artwork.position))
                    DetailSecondaryAction(
                      icon: Icons.directions,
                      label: l10n.commonGetDirections,
                      onTap: () => unawaited(
                        MapDestination(
                          id: artwork.id,
                          title: artwork.title,
                          position: artwork.position,
                        ).showNavigationOptions(context),
                      ),
                      tooltip: l10n.commonGetDirections,
                      pinned: true,
                    ),
                ],
              ),
              const SizedBox(height: KubusSpacing.lg),
              if (artwork.description.isNotEmpty) ...[
                const SizedBox(height: KubusSpacing.md),
                DetailSectionLabel(label: l10n.commonDescription),
              ],
              if (artwork.description.isNotEmpty) ...[
                Text(
                  artwork.description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: KubusHeaderMetrics.screenSubtitle,
                        height: 1.5,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.78),
                      ),
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: KubusSpacing.md),
              ],
              MarkerAttributionSection.fromMarkerAndArtwork(
                selectedMarker,
                artwork,
              ),
              DetailSectionLabel(label: l10n.commonDetails),
              DetailContextCluster(
                compact: true,
                items: [
                  DetailContextItem(
                    icon: Icons.visibility,
                    value: '${artwork.viewsCount}',
                  ),
                  if (artwork.discoveryCount > 0)
                    DetailContextItem(
                      icon: Icons.explore,
                      value: l10n.desktopMapDiscoveriesCount(
                        artwork.discoveryCount,
                      ),
                    ),
                ],
              ),
              _buildArtworkPoapPanel(artwork),
              const SizedBox(height: KubusSpacing.lg),
              if (AppConfig.isFeatureEnabled('collabInvites') && isSignedIn)
                ArtworkCollaboratorsExpandableCard(
                  artwork: artwork,
                  initiallyExpanded: false,
                ),
              if (AppConfig.isFeatureEnabled('collabInvites') && isSignedIn)
                const SizedBox(height: KubusSpacing.md),
              ArtworkCommentsExpandableCard(
                artwork: artwork,
                isSignedIn: isSignedIn,
                controller: _mapCommentsPanelController,
                layoutMode: ArtworkCommentsLayoutMode.compact,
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
        rewardLabel: rewardAmount != null && rewardAmount > 0
            ? '+$rewardAmount KUB8'
            : null,
        stateLabel: l10n.exhibitionDetailPoapNotClaimedStatus,
        eligibilityLabel: l10n.exhibitionDetailPoapEligibilityVisitRequired,
        eligibilityHint: l10n.exhibitionDetailPoapAttendanceHint,
        isClaimed: false,
        canClaim: false,
        claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
        claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
      ),
    );
  }

  Widget _buildExhibitionDetailPanel(
    ThemeProvider themeProvider,
    AppAnimationTheme animationTheme,
  ) {
    // Guard against null to prevent race condition between check and access.
    final exhibition = _selectedExhibition;
    if (exhibition == null) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final exhibitionAccent = KubusColorRoles.of(context).exhibition;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Format date range
    String? dateRange;
    if (exhibition.startsAt != null || exhibition.endsAt != null) {
      final start = exhibition.startsAt != null
          ? _formatExhibitionDate(exhibition.startsAt!)
          : null;
      final end = exhibition.endsAt != null
          ? _formatExhibitionDate(exhibition.endsAt!)
          : null;
      dateRange = [start, end].whereType<String>().join(' - ');
      if (dateRange.trim().isEmpty) dateRange = null;
    }

    final location = (exhibition.locationName ?? '').trim().isNotEmpty
        ? exhibition.locationName!.trim()
        : null;
    final coverUrl = MediaUrlResolver.resolveDisplayUrl(
      exhibition.coverUrl,
      maxWidth: MediaUrlResolver.cardMaxWidth,
    );
    final poap = context.watch<ExhibitionsProvider>().poapStatusFor(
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

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: isDark ? 0.88 : 0.92),
        borderRadius: BorderRadius.circular(KubusRadius.xl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppColorUtils.exhibitionIcon, size: 16, color: exhibitionAccent),
          const SizedBox(width: 6),
          Text(
            l10n.commonExhibition,
            style: KubusTextStyles.navMetaLabel.copyWith(
              fontWeight: FontWeight.w600,
              color: exhibitionAccent,
            ),
          ),
        ],
      ),
    );

    return KubusDetailPanel(
      kind: DetailPanelKind.exhibition,
      presentation: PanelPresentation.sidePanel,
      margin: const EdgeInsets.only(left: 24),
      blurPolicy: KubusMapBlurPolicy.forceMapChromeWhenCapable,
      overMapPlatformView: true,
      enablePlatformBackdropRegion: true,
      backdropRegionId: 'desktop-map-exhibition-detail-panel',
      header: DetailHeader(
        imageUrl: coverUrl,
        imageVersion: KubusCachedImage.versionTokenFromDate(
          exhibition.updatedAt ?? exhibition.createdAt,
        ),
        height: 248,
        accentColor: exhibitionAccent,
        closeTooltip: l10n.commonClose,
        onClose: _closeDesktopMarkerDetails,
        badge: badge,
        closeAccentColor: themeProvider.accentColor,
        fallbackIcon: AppColorUtils.exhibitionIcon,
      ),
      sections: [
        Padding(
          padding: const EdgeInsets.all(KubusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailIdentityBlock(
                title: exhibition.title,
                kicker: l10n.commonExhibition,
                subtitle: exhibition.host == null
                    ? null
                    : l10n.exhibitionDetailHostedBy(
                        exhibition.host!.displayName ??
                            exhibition.host!.username ??
                            l10n.commonUnknown,
                      ),
              ),
              const SizedBox(height: KubusSpacing.md),
              DetailMetadataBlock(
                compact: true,
                items: [
                  if (dateRange != null)
                    DetailMetaItem(icon: Icons.schedule, label: dateRange),
                  if (location != null)
                    DetailMetaItem(icon: Icons.place_outlined, label: location),
                  DetailMetaItem(
                    icon: AppColorUtils.exhibitionIcon,
                    label: _labelForExhibitionStatus(l10n, exhibition.status),
                  ),
                ],
              ),
              if ((exhibition.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: KubusSpacing.md),
                DetailSectionLabel(label: l10n.commonDescription),
                Text(
                  exhibition.description!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: KubusHeaderMetrics.screenSubtitle,
                        height: 1.5,
                        color: scheme.onSurface.withValues(alpha: 0.78),
                      ),
                  maxLines: 7,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: KubusSpacing.lg),
              ],
              DetailSectionLabel(label: l10n.commonDetails),
              DetailContextCluster(
                compact: true,
                items: [
                  DetailContextItem(
                    icon: Icons.art_track,
                    value: '${exhibition.artworkIds.length}',
                    label: l10n.exhibitionDetailArtworksTitle,
                  ),
                ],
              ),
              if (poap?.poap != null) ...[
                const SizedBox(height: KubusSpacing.lg),
                PoapDetailCard(
                  title: l10n.exhibitionDetailPoapTitle,
                  description: poap!.poap.description?.trim().isNotEmpty == true
                      ? poap.poap.description!.trim()
                      : l10n.exhibitionDetailPoapDescription,
                  code: poap.poap.code,
                  iconUrl: poap.poap.iconUrl,
                  rarityLabel: poap.poap.rarity,
                  rewardLabel: poap.poap.rewardKub8 > 0
                      ? '+${poap.poap.rewardKub8} KUB8'
                      : null,
                  stateLabel: poap.claimed
                      ? l10n.exhibitionDetailPoapClaimedStatus
                      : l10n.exhibitionDetailPoapNotClaimedStatus,
                  eligibilityLabel: poapEligibilityLabel(),
                  eligibilityHint: poapEligibilityHint(),
                  signedOutHint: null,
                  contextItems: buildPoapContextItems(),
                  isClaimed: poap.claimed,
                  canClaim: !poap.claimed && poap.canClaim,
                  isClaiming: _isClaimingSelectedExhibitionPoap,
                  onClaim: () =>
                      unawaited(_claimSelectedExhibitionPoap(exhibition.id)),
                  claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
                  claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
                ),
              ],
              const SizedBox(height: KubusSpacing.lg),
              DetailActionsSection(
                title: l10n.commonActions,
                labelPosition: DetailActionLabelPosition.afterPrimary,
                primaryToLabelSpacing: KubusSpacing.md,
                maxVisibleActions: 3,
                primaryAction: Row(
                  children: [
                    Expanded(
                      child: DetailPrimaryCtaButton(
                        onPressed: () {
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
                        icon: AppColorUtils.exhibitionIcon,
                        iconSize: 20,
                        label: l10n.exhibitionDetailOpenPageCta,
                        backgroundColor: exhibitionAccent,
                        foregroundColor: ThemeData.estimateBrightnessForColor(
                                  exhibitionAccent,
                                ) ==
                                Brightness.dark
                            ? KubusColors.textPrimaryDark
                            : KubusColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ),
                actions: [
                  DetailSecondaryAction(
                    icon: Icons.share_outlined,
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
                    tooltip: l10n.commonShare,
                  ),
                  if (exhibition.lat != null &&
                      exhibition.lng != null &&
                      MapDestination.isValidCoordinate(
                        LatLng(exhibition.lat!, exhibition.lng!),
                      ))
                    DetailSecondaryAction(
                      icon: Icons.directions,
                      label: l10n.commonGetDirections,
                      onTap: () => unawaited(
                        MapDestination(
                          id: exhibition.id,
                          title: exhibition.title,
                          position: LatLng(exhibition.lat!, exhibition.lng!),
                        ).showNavigationOptions(context),
                      ),
                      tooltip: l10n.commonGetDirections,
                    ),
                ],
              ),
            ],
          ),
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

    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final eventAccent = AppColorUtils.eventColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String? dateRange;
    if (event.startsAt != null || event.endsAt != null) {
      final start =
          event.startsAt != null ? _formatPanelDate(event.startsAt!) : null;
      final end = event.endsAt != null ? _formatPanelDate(event.endsAt!) : null;
      dateRange = [start, end].whereType<String>().join(' - ');
      if (dateRange.trim().isEmpty) dateRange = null;
    }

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
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: isDark ? 0.88 : 0.92),
        borderRadius: BorderRadius.circular(KubusRadius.xl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_outlined, size: 16, color: eventAccent),
          const SizedBox(width: 6),
          Text(
            l10n.mapMarkerSubjectTypeEvent,
            style: KubusTextStyles.navMetaLabel.copyWith(
              fontWeight: FontWeight.w600,
              color: eventAccent,
            ),
          ),
        ],
      ),
    );

    return KubusDetailPanel(
      kind: DetailPanelKind.event,
      presentation: PanelPresentation.sidePanel,
      margin: const EdgeInsets.only(left: 24),
      blurPolicy: KubusMapBlurPolicy.forceMapChromeWhenCapable,
      overMapPlatformView: true,
      enablePlatformBackdropRegion: true,
      backdropRegionId: 'desktop-map-event-detail-panel',
      header: DetailHeader(
        imageUrl: coverUrl,
        imageVersion: KubusCachedImage.versionTokenFromDate(
          event.updatedAt ?? event.createdAt,
        ),
        height: 248,
        accentColor: eventAccent,
        closeTooltip: l10n.commonClose,
        onClose: _closeDesktopMarkerDetails,
        badge: badge,
        closeAccentColor: themeProvider.accentColor,
        fallbackIcon: Icons.event_outlined,
      ),
      sections: [
        Padding(
          padding: const EdgeInsets.all(KubusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailIdentityBlock(
                title: event.title,
                kicker: l10n.mapMarkerSubjectTypeEvent,
                subtitle: event.host == null
                    ? null
                    : l10n.exhibitionDetailHostedBy(
                        event.host!.displayName ??
                            event.host!.username ??
                            l10n.commonUnknown,
                      ),
              ),
              const SizedBox(height: KubusSpacing.md),
              DetailMetadataBlock(
                compact: true,
                items: [
                  if (dateRange != null)
                    DetailMetaItem(icon: Icons.schedule, label: dateRange),
                  if (location != null)
                    DetailMetaItem(icon: Icons.place_outlined, label: location),
                  DetailMetaItem(
                    icon: AppColorUtils.exhibitionIcon,
                    label: l10n.eventDetailLinkedExhibitionsSummary(
                      exhibitionsCount,
                    ),
                  ),
                  if ((event.status ?? '').trim().isNotEmpty)
                    DetailMetaItem(
                      icon: Icons.event_available_outlined,
                      label: _labelForPanelStatus(l10n, event.status),
                    ),
                ],
              ),
              if ((event.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: KubusSpacing.md),
                DetailSectionLabel(label: l10n.commonDescription),
                Text(
                  event.description!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: KubusHeaderMetrics.screenSubtitle,
                        height: 1.5,
                        color: scheme.onSurface.withValues(alpha: 0.78),
                      ),
                  maxLines: 7,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: KubusSpacing.lg),
              ],
              DetailSectionLabel(label: l10n.commonDetails),
              DetailContextCluster(
                compact: true,
                items: [
                  DetailContextItem(
                    icon: AppColorUtils.exhibitionIcon,
                    value: '$exhibitionsCount',
                    label: l10n.eventDetailLinkedExhibitionsLabel,
                  ),
                ],
              ),
              const SizedBox(height: KubusSpacing.lg),
              DetailActionsSection(
                title: l10n.commonActions,
                labelPosition: DetailActionLabelPosition.afterPrimary,
                primaryToLabelSpacing: KubusSpacing.md,
                maxVisibleActions: 3,
                primaryAction: SizedBox(
                  width: double.infinity,
                  child: DetailPrimaryCtaButton(
                    onPressed: () {
                      _openDesktopSubScreenOrPush(
                        title: event.title,
                        screenBuilder: (_) => EventDetailScreen(
                          eventId: event.id,
                          initialEvent: event,
                        ),
                      );
                    },
                    icon: Icons.event_outlined,
                    iconSize: 20,
                    label: l10n.commonViewDetails,
                    backgroundColor: eventAccent,
                    foregroundColor:
                        ThemeData.estimateBrightnessForColor(eventAccent) ==
                                Brightness.dark
                            ? KubusColors.textPrimaryDark
                            : KubusColors.textPrimaryLight,
                  ),
                ),
                actions: [
                  DetailSecondaryAction(
                    icon: Icons.share_outlined,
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
                    tooltip: l10n.commonShare,
                  ),
                  if (event.lat != null &&
                      event.lng != null &&
                      MapDestination.isValidCoordinate(
                        LatLng(event.lat!, event.lng!),
                      ))
                    DetailSecondaryAction(
                      icon: Icons.directions,
                      label: l10n.commonGetDirections,
                      onTap: () => unawaited(
                        MapDestination(
                          id: event.id,
                          title: event.title,
                          position: LatLng(event.lat!, event.lng!),
                        ).showNavigationOptions(context),
                      ),
                      tooltip: l10n.commonGetDirections,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatPanelDate(DateTime dt) {
    final d = dt.toLocal();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  String _formatExhibitionDate(DateTime dt) => _formatPanelDate(dt);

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

  /// Builds the desktop filter panel.
  ///
  /// [enableBackdropRegion] gates the platform backdrop region: it is only true
  /// when the panel is actually open/visible. While the panel rests offscreen
  /// (filters closed, no detail selected) the region is disabled so the web
  /// backdrop host never tracks a stale offscreen rectangle — see
  /// [_buildLeftPanelChild] and [_scheduleFilterPanelBackdropSync].
  Widget _buildFiltersPanel(
    ThemeProvider themeProvider, {
    required bool enableBackdropRegion,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return KubusFilterPanel(
      title: l10n.mapFiltersTitle,
      onClose: _closeDesktopFiltersPanel,
      closeTooltip: l10n.commonClose,
      margin: const EdgeInsets.only(left: KubusSpacing.lg),
      contentPadding: const EdgeInsets.all(KubusSpacing.lg),
      expandContent: true,
      absorbPointer: true,
      showFooterDivider: false,
      useMapGlassSurface: true,
      mapBlurPolicy: KubusMapBlurPolicy.forceMapChromeWhenCapable,
      overMapPlatformView: true,
      enablePlatformBackdropRegion: enableBackdropRegion,
      backdropRegionId: 'desktop-map-filter-panel',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusMapFilterContent(
            state: _filterState,
            onChanged: _handleFilterStateChanged,
          ),
          const SizedBox(height: KubusSpacing.lg),
          Text(
            l10n.desktopMapSortByTitle,
            style: KubusTextStyles.navLabel.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: KubusSpacing.md),
          KubusSortOption(
            label: l10n.desktopMapSortDistance,
            icon: Icons.near_me,
            selected: _selectedSort == 'distance',
            accentColor: themeProvider.accentColor,
            onPressed: () => setState(() => _selectedSort = 'distance'),
          ),
          KubusSortOption(
            label: l10n.desktopMapSortPopularity,
            icon: Icons.trending_up,
            selected: _selectedSort == 'popularity',
            accentColor: themeProvider.accentColor,
            onPressed: () => setState(() => _selectedSort = 'popularity'),
          ),
          KubusSortOption(
            label: l10n.desktopMapSortNewest,
            icon: Icons.schedule,
            selected: _selectedSort == 'newest',
            accentColor: themeProvider.accentColor,
            onPressed: () => setState(() => _selectedSort = 'newest'),
          ),
          KubusSortOption(
            label: l10n.desktopMapSortRating,
            icon: Icons.star,
            selected: _selectedSort == 'rating',
            accentColor: themeProvider.accentColor,
            onPressed: () => setState(() => _selectedSort = 'rating'),
          ),
        ],
      ),
    );
  }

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
          onCreateMarker: () {
            if (_isCreateMarkerPanelOpen) {
              _handleMarkerFormCancel();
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
          showNearbyToggle: true,
          nearbyActive: _isNearbyPanelOpen,
          onToggleNearby:
              _isNearbyPanelOpen ? _closeNearbyArtPanel : _openNearbyArtPanel,
          nearbyKey: _tutorialNearbyButtonKey,
          nearbyTooltipWhenActive: l10n.commonClose,
          nearbyTooltipWhenInactive: l10n.arNearbyArtworksTitle,
          zoomOutTooltip: l10n.mapEmptyZoomOutAction,
          zoomInTooltip: 'Zoom in',
          resetBearingTooltip: l10n.mapResetBearingTooltip,
        ),
      ],
    );
  }

  Widget _buildDesktopAttributionButton() {
    final l10n = AppLocalizations.of(context)!;
    return KubusMapCollapsingAttribution(
      semanticsLabel: l10n.mapAttributionsTitle,
      onPressed: () => unawaited(showKubusMapAttributionDialog(context)),
    );
  }

  Widget _buildDiscoveryCard(TaskProvider taskProvider) {
    final activeProgress = taskProvider.getActiveTaskProgress();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overall = taskProvider.getOverallProgress();

    return KubusMapDiscoveryCardHelpers.build(
      activeProgress: activeProgress,
      overallProgress: overall,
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
      titleStyle: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      percentStyle: KubusTypography.textTheme.bodySmall?.copyWith(
        color: scheme.onSurface.withValues(alpha: 0.75),
      ),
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

  /// Compact idle state for the desktop discovery path module, shown when there
  /// is no active task progress so the discovery area is always present.
  ///
  /// Tapping the card opens the nearby art panel — the existing safe action for
  /// browsing/starting discovery from the map.
  Widget _buildDiscoveryIdleCard() {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      label: l10n.mapDiscoveryPathTitle,
      button: true,
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: _isNearbyPanelOpen ? null : _openNearbyArtPanel,
            child: buildKubusMapChromeSurface(
              context: context,
              borderRadius: BorderRadius.circular(KubusRadius.surface),
              padding: const EdgeInsets.all(KubusSpacing.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.explore_outlined, size: 22, color: scheme.primary),
                  const SizedBox(width: KubusSpacing.sm + KubusSpacing.xxs),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.mapDiscoveryPathTitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          l10n.mapDiscoveryPathIdleSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.75),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.mapDiscoveryPathIdleHint,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRightSidebarContent(
    ThemeProvider themeProvider,
    ArtworkProvider artworkProvider,
  ) {
    if (_isCreateMarkerPanelOpen) {
      final l10n = AppLocalizations.of(context)!;
      return Semantics(
        label: l10n.mapCreateMarkerHereTooltip,
        container: true,
        child: MapOverlayBlocker(child: _buildCreateMarkerSidebar()),
      );
    }
    // Default: nearby art panel
    final nearbyBasePosition =
        _nearbySidebarAnchor ?? _userLocation ?? _effectiveCenter;
    final filteredArtworks = _getFilteredArtworks(
      artworkProvider.artworks,
      basePositionOverride: nearbyBasePosition,
    );
    final isLoadingArtworks = artworkProvider.isLoading('load_artworks');
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.mapNearbyArtTitle,
      container: true,
      child: MapOverlayBlocker(
        child: _buildNearbyArtSidebar(
          themeProvider,
          filteredArtworks,
          basePosition: nearbyBasePosition,
          isLoading: isLoadingArtworks,
        ),
      ),
    );
  }

  Widget _buildCreateMarkerSidebar() {
    final subjectData = _createMarkerSubjectData;
    if (subjectData == null) return const SizedBox.shrink();

    return KubusCreateMarkerPanel(
      key: const ValueKey<String>('kubus_create_marker_panel_desktop'),
      subjectData: subjectData,
      onRefreshSubjects: ({bool force = false}) =>
          _refreshMarkerSubjectData(force: force),
      initialPosition: _createMarkerPosition ?? _effectiveCenter,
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
      onSubmit: _handleMarkerFormSubmit,
      onCancel: _handleMarkerFormCancel,
    );
  }

  Future<void> _handleMarkerFormSubmit(MapMarkerFormResult result) async {
    final targetPosition = _createMarkerPosition ?? _effectiveCenter;
    final selectedPosition = result.positionOverride ?? targetPosition;

    final success = await _createMarkerAtPosition(
      position: selectedPosition,
      form: result,
    );

    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (success) {
      _finishDesktopMarkerCreation();
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerCreatedToast)),
        tone: KubusSnackBarTone.success,
      );
      await _loadMarkersForCurrentView(force: true);
    } else {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerCreateFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  void _handleMarkerFormCancel() {
    _finishDesktopMarkerCreation();
  }

  void _finishDesktopMarkerCreation() {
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
    required bool isLoading,
  }) {
    final base = basePosition ??
        _nearbySidebarAnchor ??
        _userLocation ??
        _effectiveCenter;

    return KubusNearbyArtPanel(
      key: const ValueKey<String>('kubus_nearby_art_panel_desktop'),
      controller: _nearbyArtController,
      layout: KubusNearbyArtPanelLayout.desktopSidePanel,
      artworks: artworks,
      markers: _artMarkers,
      programmeVenues: _programmeVenues,
      basePosition: base,
      isLoading: isLoading,
      viewportScope: _filterState.scope == KubusMapScope.currentViewport,
      radiusKm: _effectiveSearchRadiusKm,
      onClose: _closeNearbyArtPanel,
    );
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
                child: DesktopArtworkDetailScreen(artworkId: hydrated.id),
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

  /// Format distance in meters to human-readable string
  String _formatDistance(double meters, {bool includeAway = false}) {
    final l10n = AppLocalizations.of(context)!;
    if (meters < 1) return l10n.mapDistanceHere;
    final suffix = includeAway ? l10n.mapDistanceAwaySuffix : '';
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(1)} km$suffix';
    }
    return '${meters.round()} m$suffix';
  }

  String? _formatDistanceToArtwork(Artwork artwork) {
    if (_userLocation == null) return null;
    final meters = _calculateDistance(_userLocation!, artwork.position);
    return _formatDistance(meters, includeAway: true);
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
        if (opened) return;
      }

      final openedBySelection = await _openMarkerBySelection(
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

    final marker = _findLoadedMarkerForSearchResult(result);
    if (marker != null) {
      _handleMarkerTap(marker);
      return;
    }

    final markerId = result.markerId?.trim() ?? '';
    if (markerId.isNotEmpty) {
      final opened = await _openMarkerById(markerId);
      if (opened) return;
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
  void _applyVisibleMarkers() {
    _kubusMapController.setMarkers(_computeVisibleMarkers());
  }

  List<ArtMarker> _computeVisibleMarkers() {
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
    final pinnedIds = <String>{
      if (selectedId != null) selectedId,
      if (_directTargetMarkerId != null) _directTargetMarkerId!,
    };
    final visible = filterVisibleMapMarkers(
      markers: _artMarkers,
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
      alwaysIncludeMarkerIds: pinnedIds.isEmpty ? null : pinnedIds,
    );
    // Flags are applied after the filters: a programme marker is left out only
    // when the institution marker that carries its flag is itself drawn.
    return _programmeFlagDecorator.apply(
      visible,
      _programmeFlags,
      institutionProgrammeIds: _programmeFlagsTracker.institutionProgrammeIds,
      keepIds: pinnedIds,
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

  @visibleForTesting
  void debugSetLoadedMarkersForTest(List<ArtMarker> markers) {
    _safeSetState(() => _artMarkers = List<ArtMarker>.of(markers));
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
        filtered.sort((a, b) => b.viewsCount.compareTo(a.viewsCount));
        break;
      case 'newest':
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case 'rating':
        filtered.sort(
          (a, b) => (b.averageRating ?? 0).compareTo(a.averageRating ?? 0),
        );
        break;
      default:
        break;
    }
    return filtered;
  }

  bool _markersEquivalent(List<ArtMarker> current, List<ArtMarker> next) {
    return KubusMapMarkerHelpers.markersEquivalent(current, next);
  }

  Color _resolveArtMarkerColor(ArtMarker marker, ThemeProvider themeProvider) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    // Delegate to centralized marker color utility for consistency with mobile
    return AppColorUtils.markerSubjectColor(
      markerType: marker.type.name,
      metadata: marker.metadata,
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
    if (PublicFallbackService().isIpfsFallbackMode) return;
    if (!_pollingEnabled) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }

    if (_isLoadingMarkers) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }

    final useBoundsQuery = _filterState.scope == KubusMapScope.currentViewport;
    if (!useBoundsQuery && _userLocation == null) return;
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
      switch (overviewOutcome) {
        case KubusMapOverviewRefresh.applied:
          unawaited(_syncMapMarkers(themeProvider: themeProvider));
          _loadedViewportBounds = queryBounds;
          _loadedViewportZoomBucket = bucket;
          return;
        case KubusMapOverviewRefresh.unchanged:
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
            );
      if (!mounted) return;
      if (requestId != _markerRequestId) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;

      final merged = useBoundsQuery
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

      final markersChanged = !_markersEquivalent(_artMarkers, merged);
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

      if (markersChanged || releasedHandoff) {
        unawaited(_syncMapMarkers(themeProvider: themeProvider));
      }
      _restorePendingSelection();
      _lastMarkerFetchCenter = result.center;
      _lastMarkerFetchTime = result.fetchedAt;
      if (useBoundsQuery && queryBounds != null && bucket != null) {
        _loadedViewportBounds = queryBounds;
        _loadedViewportZoomBucket = bucket;
      } else {
        _loadedViewportBounds = null;
        _loadedViewportZoomBucket = null;
      }
    } catch (e) {
      AppConfig.debugPrint('DesktopMapScreen: error loading markers: $e');
    } finally {
      timeline?.finish();
      if (requestId == _markerRequestId) {
        _isLoadingMarkers = false;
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
          );
    }
  }

  void _handleMarkerTap(
    ArtMarker marker, {
    _MarkerOverlayMode overlayMode = _MarkerOverlayMode.anchored,
  }) {
    _markerInteractionController.handleMarkerTap(
      marker,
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

    _applyVisibleMarkers();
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
        onClose: _kubusMapController.dismissSelection,
        onOpenDetails: openDetails,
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
    return KubusMapMarkerOverlayShell.build(
      isVisible: isVisible && marker != null,
      anchorListenable: _selectedMarkerAnchorNotifier,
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
            : artworkProvider.getArtworkById(selectedMarker.artworkId ?? '');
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
          distanceText: KubusMarkerOverlayHelpers.resolveDistanceText(
            userLocation: _userLocation,
            marker: selectedMarker,
            distance: _distance,
          ),
          canPresentExhibition: canPresentExhibition,
          hasSecondaryActions: markerOverlayHasSecondaryActions(
            marker: selectedMarker,
            artwork: selectedArtwork,
            event: resolvedEvent,
            exhibition: resolvedExhibition,
            canPresentExhibition: canPresentExhibition,
            canClaimStreetArt: KubusMarkerOverlayHelpers.canOpenStreetArtClaims(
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
      horizontalPadding: math.max(
        _islandInset,
        MapOverlaySizing.resolveMarkerOverlayCardLayout(
          constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 800),
          media: MediaQuery.of(context),
          isDesktop: true,
          rightSidebarOpen: _isRightSidebarOpen,
          leftPanelOpen: _isLeftPanelVisible,
        ).horizontalPadding,
      ),
      topPadding: MapOverlaySizing.resolveMarkerOverlayCardLayout(
        constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 800),
        media: MediaQuery.of(context),
        isDesktop: true,
        rightSidebarOpen: _isRightSidebarOpen,
        leftPanelOpen: _isLeftPanelVisible,
        topChromePx: KubusMapMetrics.desktopContextPanelTopInset,
      ).topPadding,
      bottomPadding: MapOverlaySizing.resolveMarkerOverlayCardLayout(
        constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 800),
        media: MediaQuery.of(context),
        isDesktop: true,
        rightSidebarOpen: _isRightSidebarOpen,
        leftPanelOpen: _isLeftPanelVisible,
      ).bottomPadding,
      animation: overlay_wrapper.KubusMarkerOverlayAnimationConfig.fromMotion(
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
    );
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

  Future<void> _openStreetArtClaimsDialog(ArtMarker marker) async {
    if (!_canOpenStreetArtClaims(marker)) return;

    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.participant,
      context,
      actionLabel: l10n.mapMarkerClaimButton.toLowerCase(),
      returnRoute: '/map',
    );
    if (!authenticated || !mounted) return;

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
    final l10n = AppLocalizations.of(context);
    final message = l10n?.commonActionFailedToast ??
        'Could not open marker details. Please try again.';
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
      tone: KubusSnackBarTone.error,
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
    await InstitutionNavigation.open(
      context,
      institutionId: institutionId,
      profileTargetId: profileTargetId,
      data: marker.metadata,
      title: marker.subjectTitle?.trim().isNotEmpty == true
          ? marker.subjectTitle!.trim()
          : marker.name,
    );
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

    _presentArtworkDetails(resolvedArtwork);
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
        );
        setState(() {});
      }
      // Missing/404 exhibition: present marker information in the shared
      // detail panel rather than the obsolete popup.
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    _presentExhibitionDetails(fetched);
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
        );
        return;
      }

      unawaited(attestationProvider.refresh(force: true));
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailPoapClaimSuccessToast)),
        tone: KubusSnackBarTone.success,
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailPoapClaimFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isClaimingSelectedExhibitionPoap = false;
        });
      }
    }
  }

  Future<Artwork?> _ensureLinkedArtworkLoaded(
    ArtMarker marker, {
    Artwork? initial,
    bool allowAutoSelect = true,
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
        if (allowAutoSelect) {
          if (_mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.markerPreview) {
            _presentArtworkDetails(resolvedArtwork);
          }
        } else {
          setState(() {});
        }
      }
    }

    return resolvedArtwork;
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

  Future<void> _startMarkerCreationFlow({LatLng? position}) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      requirements: ProtectedActionRequirements.participant,
      context,
      actionLabel: l10n.mapCreateMarkerHereTooltip.toLowerCase(),
      returnRoute: '/map',
    );
    if (!authenticated || !mounted) return;

    final targetPosition =
        position ?? _pendingMarkerLocation ?? _effectiveCenter;
    _kubusMapController.dismissSelection();
    final subjectData = await _refreshMarkerSubjectData(force: true) ??
        _snapshotMarkerSubjectData();
    if (!mounted) return;

    final wallet = context.read<WalletProvider>().currentWalletAddress;
    if (wallet == null || wallet.isEmpty) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerCreateWalletRequired)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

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

  Future<bool> _createMarkerAtPosition({
    required LatLng position,
    required MapMarkerFormResult form,
  }) async {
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
    );
    final marker = outcome.marker;
    if (marker == null) {
      final error = outcome.error;
      if (error is StateError && mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.showKubusSnackBar(
          SnackBar(content: Text(error.message)),
          tone: KubusSnackBarTone.error,
        );
      }
      AppConfig.debugPrint(
        'DesktopMapScreen: marker creation failed'
        '${error == null ? '' : ': $error'}',
      );
      return false;
    }

    if (!mounted) return false;
    setState(() {
      _pendingMarkerLocation = null;
      _artMarkers.add(marker);
    });
    return true;
  }
}
