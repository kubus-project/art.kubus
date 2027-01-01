import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
import '../features/map/shared/map_target_marker_read_state.dart';
import '../features/map/shared/map_marker_overlay_acknowledgement.dart';
import '../features/map/shared/map_artwork_filtering.dart';
import '../features/map/shared/map_marker_filtering.dart';
import '../features/map/shared/map_marker_collision_config.dart';
import '../features/map/controller/map_overview_controller.dart';
import '../features/map/shared/map_spatial_framing.dart';
import '../features/map/filters/map_filter_state.dart';
import '../models/map_marker_overview.dart';
import '../features/map/telemetry/map_engagement_tracker.dart';
import '../features/map/shared/map_marker_overlay_actions.dart';
import '../features/map/shared/map_marker_chrome_occlusion_plan.dart';
import '../features/map/shared/map_marker_overlay_presentation.dart';
import '../features/map/shared/gang_presence.dart';
import '../features/map/shared/gang_venue.dart';
import '../features/map/shared/map_marker_selection_resolver.dart';
import '../features/map/shared/map_overlay_sizing.dart';
import '../features/map/shared/map_marker_overlay_viewport_planner.dart';
import '../features/map/shared/marker_overlay_card_metrics.dart';
import '../features/map/shared/map_passive_chrome_visibility.dart';
import '../features/map/shared/map_recenter_controller.dart';
import '../features/map/shared/map_recenter_feedback.dart';
import '../widgets/map/map_result_rows.dart';
import '../widgets/map/map_holiday_snow.dart';
import '../widgets/map/marker_model.dart';
import '../widgets/common/kubus_arrival.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../providers/artwork_provider.dart';
import '../providers/task_provider.dart';
import '../providers/wallet_provider.dart';
import '../providers/profile_provider.dart';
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
import '../providers/presence_provider.dart';
import '../models/artwork.dart';
import '../models/pending_action_intent.dart';
import '../models/public_venue_projection.dart';
import '../models/task.dart';
import '../models/map_marker_subject.dart';
import '../services/account_identity.dart';
import '../services/large_canvas_hold.dart';
import '../services/ar_integration_service.dart';
import '../services/guest_session_service.dart';
import '../services/telemetry/telemetry_service.dart';
import '../services/map_marker_service.dart';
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

import '../utils/app_color_utils.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/keyboard_activation_tracker.dart';
import '../utils/kubus_map_tokens.dart';
import '../utils/art_marker_list_diff.dart';
import '../utils/debouncer.dart';
import '../utils/map_marker_helper.dart';
import '../utils/map_marker_subject_loader.dart';
import '../utils/map_destination_actions.dart';
import '../utils/map_viewport_utils.dart';
import '../utils/map_perf_tracker.dart';
import '../utils/map_performance_debug.dart';
import '../utils/presence_marker_visit.dart';
import '../utils/geo_bounds.dart';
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
import '../features/map/navigation/walking_navigation_map_coordinator.dart';
import '../features/map/map_layers_manager.dart';
import '../features/map/map_overlay_stack.dart';
import '../widgets/map/marker_selection_detail.dart';
import '../widgets/map/gang_tip_overlay.dart';
import '../features/map/controller/kubus_map_controller.dart';
import '../features/map/controller/kubus_map_marker_creation_coordinator.dart';
import '../features/map/controller/map_marker_linked_subject_coordinator.dart';
import '../features/map/controller/map_target_coordinator.dart';
import '../features/map/engine/kubus_map_marker_sync_engine.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import '../features/map/shared/map_marker_lod.dart';
import '../features/map/shared/map_marker_regroup_gate.dart';
import '../features/map/nearby/nearby_art_controller.dart';
import '../features/map/nearby/nearby_results.dart';
import '../features/map/nearby/public_programme_flag_tracker.dart';
import '../features/map/nearby/public_programme_flags.dart';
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
import '../widgets/map/nearby/kubus_nearby_art_panel_states.dart';
import '../widgets/tutorial/interactive_tutorial_overlay.dart';
import '../widgets/tutorial/tutorial_overlay_controller.dart';
import '../widgets/tutorial/tutorial_overlay_scope.dart';
import '../widgets/map/filters/kubus_map_constraint_strip.dart';
import '../widgets/map/filters/kubus_map_filter_content.dart';
import '../widgets/map/controls/kubus_map_primary_controls.dart';

import '../widgets/map/dialogs/kubus_map_attribution_dialog.dart';
import '../widgets/map/dialogs/street_art_claims_dialog.dart';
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

enum _MarkerSocketScope { inScope, outOfScope, unknown }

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

class MapScreen extends StatefulWidget {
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

  const MapScreen({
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
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with
        WidgetsBindingObserver,
        TickerProviderStateMixin,
        RouteAware,
        MapShellReceiver<MapScreen>
    implements KubusMapMarkerSyncHost {
  final MapPerfTracker _perf = MapPerfTracker('MapScreen');
  // Location and Map State
  LatLng? _currentPosition;
  double? _currentPositionAccuracyMeters;
  int? _currentPositionTimestampMs;
  bool _hasLiveLocationFix = false;
  late final Future<void> _legacyLocationPreferencesCleanup;
  @visibleForTesting
  LatLng? get debugCurrentPositionForTest => _currentPosition;
  @visibleForTesting
  double? get debugDirectionForTest => _direction;
  @visibleForTesting
  void debugUpdateDirectionForTest(double? heading) =>
      _updateDirection(heading);
  @visibleForTesting
  Future<WalkingLocationAccessResult?> debugGetLocationForTest({
    bool promptForPermission = false,
  }) =>
      _getLocation(promptForPermission: promptForPermission);
  late final WalkingLocationApi _walkingLocationApi;
  Timer? _timer;
  ml.MapLibreMapController? _mapController;
  ml.MapLibreMapController? _deactivateDetachedMapController;
  MapLayersManager? _layersManager;
  late final KubusMapController _kubusMapController;
  late final MapMarkerInteractionController _markerInteractionController;
  late final MapEngagementTracker _mapEngagement = MapEngagementTracker(
    onEngaged: (kind) => unawaited(
      TelemetryService().trackMapEngaged(kind: kind).catchError((_) {}),
    ),
  );
  late final MapCameraController _mapCameraController;
  late final MarkerVisualSyncCoordinator _markerVisualSyncCoordinator;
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
  bool _autoFollow = true;
  double? _direction; // Compass direction
  int _lastHeadingUpdateMs = 0;
  Timer? _headingExpiryTimer;
  StreamSubscription<CompassEvent>? _compassSubscription;
  StreamSubscription<WalkingLocationFix>? _mobileLocationSubscription;
  StreamSubscription<WalkingLocationFix>? _webPositionSubscription;
  bool _cameraIsMoving = false;
  double _lastBearing = MapViewModePrefs.initialBearing;
  double _lastPitch = MapViewModePrefs.initialPitch;
  DateTime _lastCameraUpdateTime = DateTime.now();
  static const Duration _cameraUpdateThrottle =
      MapScreenConstants.cameraUpdateThrottle; // ~60fps
  bool _styleInitialized = false;
  bool _styleInitializationInProgress = false;
  WalkingNavigationIntent? _walkingIntent;
  WalkingNavigationProvider? _walkingNavigationProvider;
  WalkingNavigationSessionLease? _walkingNavigationLease;
  WalkingNavigationMapCoordinator? _walkingNavigationMapCoordinator;
  bool _walkingLocationPromptScheduled = false;
  int _styleEpoch = 0;
  final Set<String> _registeredMapImages = <String>{};
  final Set<String> _managedLayerIds = <String>{};
  final Set<String> _managedSourceIds = <String>{};
  double _lastWebAttributionBottomPx = -1;
  // Shared constants – canonical values live in MapScreenConstants.
  static const String _markerSourceId = MapScreenConstants.markerSourceId;
  static const String _markerLayerId = MapScreenConstants.markerLayerId;
  static const String _cubeLayerId = MapScreenConstants.cubeLayerId;
  static const String _cubeIconLayerId = MapScreenConstants.cubeIconLayerId;
  static const String _locationSourceId = MapScreenConstants.locationSourceId;
  static const String _locationLayerId = MapScreenConstants.locationLayerId;

  AppLifecycleState? _lastLifecycleState;

  // Animation
  late AnimationController _animationController;
  AnimationController? _locationIndicatorController;

  // AR Integration
  final ARIntegrationService _arIntegrationService = ARIntegrationService();
  final MapMarkerService _mapMarkerService = MapMarkerService();
  late final KubusMapMarkerCreationCoordinator _markerCreationCoordinator =
      KubusMapMarkerCreationCoordinator(mapMarkerService: _mapMarkerService);
  final PushNotificationService _pushNotificationService =
      PushNotificationService();
  List<ArtMarker> _artMarkers = [];
  final Set<String> _notifiedMarkers =
      {}; // Track which markers we've notified about
  final PageController _markerStackPageController = PageController();
  late final ValueNotifier<Offset?> _selectedMarkerAnchorNotifier;
  final Debouncer _radiusChangeDebouncer = Debouncer();
  late final MapTargetCoordinator _mapTargetCoordinator;
  late final KubusMapOverviewController _overviewController =
      KubusMapOverviewController(
    fetch: (bounds, zoom) =>
        _mapMarkerService.loadMarkerOverview(bounds: bounds, zoom: zoom),
  );
  String? _directTargetMarkerId;
  MapDeepLinkProvider? _mapDeepLinkProvider;
  MapDeepLinkClaim? _mapDeepLinkClaim;
  Object? _publicMarkerUrlClaim;
  String? _publicMarkerUrlClaimId;
  String? _publicMarkerUrlLanguage;
  MainTabProvider? _tabProvider;
  Timer? _proximityCheckTimer;
  bool _proximityChecksEnabled = false;
  StreamSubscription<ArtMarker>? _markerSocketSubscription;
  StreamSubscription<String>? _markerDeletedSubscription;
  bool _isMapTabVisible = true;
  bool _isAppForeground = true;
  bool _isRouteVisible = true;
  bool _mapViewMounted = true;
  PageRoute<dynamic>? _subscribedRoute;
  PendingActionProvider? _pendingActionProvider;
  PendingActionIntent? _refusedMapEntryIntent;
  String? _refusedMapEntryAccountKey;
  int _lastHandledPendingActionRevision = 0;
  bool _openMapEntryResumeInFlight = false;
  int _markerOpenRequestId = 0;
  bool _pendingMarkerRefresh = false;
  bool _pendingMarkerRefreshForce = false;

  late final MapDataCoordinator _mapDataCoordinator;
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

  // Map search (shared controller + UI)
  late final KubusSearchController _mapSearchController;
  final FocusNode _mapSearchFocusNode = FocusNode(
    debugLabel: 'mobile_map_search',
  );

  KubusMapFilterState _filterState = KubusMapFilterState.defaults();
  Map<ArtMarkerType, bool> get _markerLayerVisibility => <ArtMarkerType, bool>{
        for (final type in ArtMarkerType.values)
          type: _filterState.visibleContentLayers.contains(type),
      };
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
  bool _isometricViewEnabled = MapViewModePrefs.enabled;

  static const double _nearbySheetDefaultMin =
      KubusNearbyArtSheetExtentBounds.baselineMinExtent;
  static const double _nearbySheetMax =
      KubusNearbyArtSheetExtentBounds.maxExtent;
  double get _nearbySheetBlockingOnThreshold => _nearbySheetMinExtent + 0.02;
  double get _nearbySheetBlockingOffThreshold => _nearbySheetMinExtent + 0.008;
  double get _nearbySheetMiddleExtent => _nearbySheetSnapSizes.length > 1
      ? _nearbySheetSnapSizes[1]
      : _nearbySheetMinExtent;

  double get _effectiveMarkerRadiusKm => _filterState.nearMeRadiusKm;

  // Interactive onboarding tutorial (coach marks)
  final GlobalKey _tutorialMapKey = GlobalKey();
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
  final ValueNotifier<GangTipOverlayCardLayout?> _gangTipCardLayout =
      ValueNotifier<GangTipOverlayCardLayout?>(null);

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
  double get syncZoom => _lastZoom;
  @override
  double get clusterTopologyZoom => _regroupGate.topologyZoomFor(_lastZoom);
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
  bool get sortClustersBySizeDesc => true;
  @override
  String get debugLabel => 'MapScreen';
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
  int _debugSheetExtentEventCount = 0;
  DateTime _debugSheetExtentWindowStart = DateTime.now();

  late AnimationController _ambientMarkerController;

  final GlobalKey _mapViewKey = GlobalKey();
  bool? _lastAppliedMapThemeDark;
  int? _lastAppliedMapAccentArgb;
  bool _themeResyncScheduled = false;

  static const double _clusterMaxZoom = MapScreenConstants.clusterMaxZoom;
  static const int _markerVisualSyncThrottleMs =
      MapScreenConstants.markerVisualSyncThrottleMs;
  final KubusMarkerRegroupGate _regroupGate = KubusMarkerRegroupGate();

  // Camera helpers
  late LatLng _cameraCenter;
  late double _lastZoom;

  final Distance _distanceCalculator = const Distance();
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
  static const double _markerRefreshDistanceMeters =
      MapScreenConstants.markerRefreshDistanceMeters;
  static const Duration _markerRefreshInterval =
      MapScreenConstants.markerRefreshInterval;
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
      onRetry: () => unawaited(_getLocation(promptForPermission: true)),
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
          _currentPosition == null &&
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

  /// NOTE: Do not cache a BuildContext-backed loader as a field/getter.
  /// Timer/async callbacks can outlive this State, and reading providers via a
  /// deactivated context triggers "Looking up a deactivated widget's ancestor".
  MarkerSubjectLoader _createSubjectLoader() => MarkerSubjectLoader(context);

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
        _perf.recordSetState('safeSetState(postFrame)');
        setState(fn);
      });
      return;
    }
    _perf.recordSetState('safeSetState');
    setState(fn);
  }

  Future<void> _handleMapStyleLoaded(ThemeProvider themeProvider) async {
    final scheme = Theme.of(context).colorScheme;
    final layersManager = _layersManager;
    if (layersManager == null) {
      return;
    }

    await KubusMapStyleInitHelpers.handleStyleLoaded(
      controller: _mapController,
      mounted: mounted,
      styleInitializationInProgress:
          _kubusMapController.styleInitializationInProgress,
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
      ),
      debugLabel: 'MapScreen',
      onStyleReady: () async {
        if (!mounted) return;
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
        await _syncMapMarkers(themeProvider: themeProvider);
        await _renderCoordinator.updateRenderMode();
        // Start the ambient dot-pulse / floating-badge bob ticker.
        _renderCoordinator.updateAmbientTicker();
        await _applyInitialLocaleViewportIfNeeded();
        await _loadMarkersForCurrentView(force: true);
        unawaited(_resumeOpenMapEntry());
      },
    );
    if (mounted) {
      _mapTargetCoordinator.setStyleReady(_styleInitialized);
    }
  }

  Future<void> _applyInitialLocaleViewportIfNeeded() async {
    if (_openingLocationPending ||
        _initialLocaleViewportApplied ||
        !MapInitialViewport.shouldApplyLocaleFallback(
          hasExplicitTarget: widget.initialCenter != null ||
              widget.initialZoom != null ||
              _hasInitialDirectTarget,
          hasWalkingIntent: _walkingIntent != null,
          autoFollowHasLiveLocation: _autoFollow && _currentPosition != null,
        )) {
      return;
    }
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

  @override
  void receiveMapRequest(MapShellRequest request) {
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
      _cameraCenter = center;
      _lastZoom = target.minZoom;
      unawaited(_animateMapTo(center, zoom: target.minZoom));
    }
    if (walking != null) {
      _walkingLocationPromptScheduled = true;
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
    unawaited(() async {
      final status = await _promptForLocationThenCenter(
        reason: 'walking_navigation',
      );
      if (!mounted || !identical(lease, _walkingNavigationLease)) return;
      _reportWalkingLocationStartupOutcome(status);
    }());
  }

  void _releaseWalking() {
    final navigation = _walkingNavigationProvider;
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
  void didUpdateWidget(covariant MapScreen oldWidget) {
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

    // Browser Back/Forward can update a map URL while this screen is still
    // mounted. Route the new camera through the shared map camera controller;
    // never let location follow or marker-target selection take ownership.
    _yieldFollowToDeliberateCamera();
    _autoFollow = false;
    _kubusMapController.setAutoFollow(false);
    _cameraCenter = center;
    _lastZoom = widget.initialZoom ?? _lastZoom;
    _initialLocaleViewportApplied = true;
    unawaited(
      _mapCameraController.animateTo(
        center,
        zoom: _lastZoom,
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
    _legacyLocationPreferencesCleanup = _clearLegacyLocationPreferences();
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
        if (_mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          _safeSetState(() {});
        }
      },
      onLoaded: (venues) {
        _programmeReadInFlight = false;
        _programmeReadHasSettled = true;
        _setProgrammeVenues(venues);
        _programmeFlagsTracker.update(venues);
        _refreshNearbyCountSnapshotIfSettled();
        if (_mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          _safeSetState(() {});
        }
      },
      onFailure: (error) {
        _programmeReadInFlight = false;
        _programmeReadHasSettled = true;
        AppConfig.debugPrint(
          'MapScreen: nearby programme read failed: $error',
        );
        _programmeFlagsTracker.recordFailure();
        // The works and places that were read are counted all the same.
        _refreshNearbyCountSnapshotIfSettled();
        if (_mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
          _safeSetState(() {});
        }
      },
    );
    final fallbackService = PublicFallbackService();
    _lastObservedIpfsFallbackMode = fallbackService.isIpfsFallbackMode;
    fallbackService.addListener(_handlePublicFallbackModeChanged);
    KeyboardActivationTracker.install();
    _cameraCenter =
        widget.initialCenter ?? MapInitialViewport.europe.initialCenter;
    _lastZoom = widget.initialZoom ?? MapInitialViewport.europe.initialZoom;
    _walkingLocationApi =
        widget.walkingLocationApi ?? GeolocatorWalkingLocationService.shared;
    StartupTrace.mark('map screen init');
    MapAttributionHelper.setMobileMapEnabled(true);
    _autoFollow = widget.autoFollow;
    if (_walkingIntent != null &&
        AppConfig.isFeatureEnabled('mapWalkingNavigation')) {
      _isometricViewEnabled = true;
    }

    // Guest-first funnel: record that a guest reached the map (campaign
    // attribution is attached automatically by the telemetry layer).
    unawaited(_trackGuestMapEntry());

    // Shared dominant-surface and selection state for the mobile composition.
    _mapUiStateCoordinator = MapUiStateCoordinator();
    _mapUiStateCoordinator.state.addListener(_tellOpenPanel);
    _mapViewPreferencesController = MapViewPreferencesController();
    _mapViewPreferencesController.addListener(_handleMapViewPreferencesChanged);
    _mapTutorialCoordinator = MapTutorialCoordinator(
      seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
    );
    _mapTutorialCoordinator.addListener(_handleMapTutorialStateChanged);

    _mapSearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.map,
        limit: 8,
        showOverlayOnFocus: true,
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
        layers: MapScreenConstants.mobileLayerIds,
      ),
      debugTracing: kDebugMode && MapPerformanceDebug.isEnabled,
      tapConfig: KubusMapTapConfig(
        clusterTapZoomDelta: 1.5,
        clusterGridLevelForZoom: MapScreenConstants.clusterGridLevelForZoom,
      ),
      distance: _distanceCalculator,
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

        // Marker taps must not interrupt the isolated create-marker context.
        // Keep the MapLibre/controller selection in sync with the coordinator's
        // rejected selection instead of allowing a hidden marker selection to
        // surface after the dialog closes.
        if (_mapUiStateCoordinator.value.contextSurface ==
                MapContextSurface.createMarker &&
            state.selectedMarker != null) {
          _kubusMapController.dismissSelection();
          return;
        }

        final prevSelection = _mapUiStateCoordinator.value.markerSelection;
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
        _syncPublicMarkerUrlClaim(state.selectedMarkerId);
        if (tokenChanged || marker == null) {
          _resetMarkerOverlayComposition();
        }
        if (marker != null && (tokenChanged || idChanged)) {
          _reportNearness(marker);
          _maybeRecordPresenceVisitForMarker(marker);
        }

        _mapUiStateCoordinator.setMarkerSelection(
          selectionToken: state.selectionToken,
          selectedMarkerId: state.selectedMarkerId,
          selectedMarker: state.selectedMarker,
          stackedMarkers: state.stackedMarkers,
          stackIndex: state.stackIndex,
          selectedAt: state.selectedAt,
        );

        if (marker != null &&
            _mapUiStateCoordinator.value.contextSurface ==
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
          _linkedSubjectCoordinator.selectionChanged(marker);
          if (tokenChanged) {
            _renderCoordinator.requestStyleUpdate(force: true);
            unawaited(_playMarkerSelectionFeedback());
            _syncMarkerStackPager(state.selectionToken);
            if (!marker.isExhibitionMarker) {
              _ensureLinkedArtworkLoaded(marker);
            }
          } else if (idChanged) {
            // Paged within a stacked selection.
            _renderCoordinator.requestStyleUpdate(force: true);
            if (!marker.isExhibitionMarker) {
              _ensureLinkedArtworkLoaded(marker);
            }
          } else if (stackChanged || stackIndexChanged) {
            // Marker payload refresh can update stack order/size without a new
            // selection token. Keep pager + UI in sync to avoid snap-back.
            _renderCoordinator.requestStyleUpdate(force: true);
            _syncMarkerStackPager(state.selectionToken);
          } else {
            // Selection is unchanged; marker instances may have refreshed.
            _renderCoordinator.requestStyleUpdate(force: true);
          }
        } else {
          // Selection dismissed.
          _syncMarkerStackPager(state.selectionToken);
          _renderCoordinator.requestStyleUpdate(force: true);
          unawaited(_restoreNearbySheetAfterMarkerDismissal());
        }
        _mapTargetCoordinator.selectionChanged(
          state.selectedMarkerId,
          selectionToken: state.selectionToken,
        );
      },
      onUserMarkerInteraction: _mapEngagement.markerOpened,
      onBackgroundTap: () {
        _dismissMapContext();
      },
      onRequestMarkerLayerStyleUpdate: () {
        _renderCoordinator.requestStyleUpdate(force: true);
      },
      onRequestMarkerDataSync: () {
        _requestMarkerVisualSync();
      },
      onMarkerOverlayAcknowledged: (markerId, selectionToken) {
        _mapTargetCoordinator.acknowledgeOverlay(
          markerId,
          selectionToken: selectionToken,
        );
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
        return _animateMapTo(position, zoom: zoom);
      },
      awaitCameraArrival: _kubusMapController.awaitCameraArrival,
      selectMarker: _showArtMarkerDialog,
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

    _mapCameraController = MapCameraController(
      mapController: _kubusMapController,
      isReady: () => mounted && _mapController != null,
    );

    _mapDataCoordinator = MapDataCoordinator(
      pollingEnabled: () => _pollingEnabled,
      mapReady: () => mounted && _mapController != null && _styleInitialized,
      scope: () => _filterState.scope,
      cameraCenter: () => _cameraCenter,
      cameraZoom: () => _lastZoom,
      hasMarkers: () => _artMarkers.isNotEmpty,
      lastFetchCenter: () => _lastMarkerFetchCenter,
      lastFetchTime: () => _lastMarkerFetchTime,
      loadedViewportBounds: () => _loadedViewportBounds,
      loadedViewportZoomBucket: () => _loadedViewportZoomBucket,
      distance: _distanceCalculator,
      nearReadInFlight: () => _isLoadingMarkers && _readingNear,
      nearReadFailedAt: () => _nearReadFailedAt,
      refreshInterval: _markerRefreshInterval,
      refreshDistanceMeters: _markerRefreshDistanceMeters,
      getVisibleBounds: _getVisibleGeoBounds,
      overviewNeedsRefresh: (visible) => _overviewController.needsRefresh(
        visible: visible,
        zoom: _lastZoom,
        allowed: _overviewAllowedByFilters,
      ),
      refreshNearMe: ({required center}) async {
        await _loadArtMarkers(center: center, force: false);
      },
      refreshViewport: (
          {required center, required bounds, required zoomBucket}) async {
        await _loadArtMarkers(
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
    _selectedMarkerAnchorNotifier = _kubusMapController.selectedMarkerAnchor;
    _kubusMapController.setMarkerTypeVisibility(_markerLayerVisibility);
    _kubusMapController.setMarkers(_artMarkers);
    _kubusMapController.setAutoFollow(_autoFollow);

    _nearbyArtController = NearbyArtController(
      map: KubusNearbyArtMapDelegate(_kubusMapController),
      distance: _distanceCalculator,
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
      screenName: 'MapScreen',
      markerLayerId: _markerLayerId,
      pulseLayerId: MapScreenConstants.markerPulseLayerId,
      cubeLayerId: _cubeLayerId,
      cubeIconLayerId: _cubeIconLayerId,
      isMounted: () => mounted,
      isStyleInitialized: () => _styleInitialized,
      isStyleInitInProgress: () => _styleInitializationInProgress,
      isCameraMoving: () => _cameraIsMoving,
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
    _locationIndicatorController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _ambientMarkerController = AnimationController(
      duration: MapMarkerStyleConfig.badgeBobPeriod,
      vsync: this,
    )..addListener(_renderCoordinator.handleAnimationTick);
    _perf.controllerCreated('selection_pop');
    _perf.controllerCreated('location_indicator');
    _perf.controllerCreated('marker_ambient');
    _perf.logEvent('initState');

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

      await _loadMapViewPreferences();
      if (!mounted) return;

      _initializeMap();

      if (!mounted) return;
      if (widget.initialCenter != null && !_initialLocaleViewportApplied) {
        _autoFollow = widget.autoFollow;
        _kubusMapController.setAutoFollow(_autoFollow);
        _cameraCenter = widget.initialCenter!;
        _lastZoom = widget.initialZoom ?? _lastZoom;
      }

      // Initialize providers and calculate progress after build completes
      if (!mounted) return;
      final artworkProvider = context.read<ArtworkProvider>();
      // One work opened by its address is not the list the count needs.
      if (!artworkProvider.hasLoadedArtworks) {
        _perf.recordFetch('artworks:load');
        artworkProvider.loadArtworks();
      }
      // The account's own progress is loaded at start-up and at sign-in.
      final taskProvider = context.read<TaskProvider>();
      if (taskProvider.taskProgress.isEmpty) taskProvider.initializeProgress();

      _scheduleMapTutorialStartIfEligible(reason: 'initial-layout');
    });
  }

  bool _searchRestrictsMarkers = false;

  void _handleMapSearchControllerChanged() {
    if (!mounted) return;
    _sessionMemory?.rememberQuery(_mapSearchController.state.query);
    final searchState = _mapSearchController.state;
    final trimmedQuery = searchState.query.trim();
    final searchVisible = searchState.isOverlayVisible &&
        (searchState.isFetching ||
            searchState.results.isNotEmpty ||
            trimmedQuery.length >= _mapSearchController.config.minChars);
    final activeSurface = _mapUiStateCoordinator.value.contextSurface;
    if (searchVisible) {
      if (activeSurface != MapContextSurface.searchResults &&
          activeSurface != MapContextSurface.createMarker) {
        if (activeSurface == MapContextSurface.nearby) {
          _closeTemporarySurface(MapContextSurface.nearby);
        }
        _mapUiStateCoordinator.openSurface(
          MapContextSurface.searchResults,
          intent: MapSurfaceTransitionIntent.suspendCurrent,
        );
        unawaited(_collapseNearbySheetForSurfaceTransition());
      }
    } else if (activeSurface == MapContextSurface.searchResults) {
      if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
        _mapUiStateCoordinator.closeSurface(MapContextSurface.searchResults);
      }
    }

    // Keep legacy behaviors that rely on widget rebuilds (e.g. filtering the
    // nearby panel list by query) without reintroducing screen-local search
    // state.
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

  void _handleMapTutorialStateChanged() {
    final tutorial = _mapTutorialCoordinator.state;
    _mapUiStateCoordinator.setTutorial(
      show: tutorial.show,
      index: tutorial.index,
    );
  }

  void _dismissSearchResults() {
    _mapSearchController.dismissOverlay();
  }

  void _openTemporarySurface(
    MapContextSurface surface, {
    bool collapseNearby = true,
  }) {
    if (surface != MapContextSurface.nearby &&
        _mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.nearby) {
      _closeTemporarySurface(MapContextSurface.nearby);
    }
    if (surface != MapContextSurface.searchResults &&
        _mapSearchController.state.isOverlayVisible) {
      _mapSearchController.dismissOverlay();
    }
    _mapUiStateCoordinator.openSurface(
      surface,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
    if (collapseNearby && surface != MapContextSurface.nearby) {
      unawaited(_collapseNearbySheetForSurfaceTransition());
    }
  }

  void _closeTemporarySurface(MapContextSurface surface) {
    if (_mapUiStateCoordinator.value.contextSurface != surface) return;
    if (!_mapUiStateCoordinator.restoreSuspendedSurface()) {
      _mapUiStateCoordinator.closeSurface(surface);
    }
  }

  void _dismissMapContext() {
    if (_mapSearchController.state.isOverlayVisible) {
      _mapSearchController.dismissOverlay();
    }
    // Tapping the map background asks for a clean map, so forget the remembered
    // Nearby extent rather than springing the sheet back open.
    _nearbySheetExtentBeforeMarker = null;
    _mapUiStateCoordinator.dismissToMap(
      nextSelectionToken: _kubusMapController.selectionState.selectionToken,
    );
    _kubusMapController.dismissSelection();
    unawaited(_collapseNearbySheetForSurfaceTransition());
  }

  /// Whether a panel without an address of its own stands open over the map.
  /// A selected marker has one, so it is not such a step.
  bool get _panelIsOpen =>
      _isMapTabVisible &&
      switch (_mapUiStateCoordinator.value.contextSurface) {
        MapContextSurface.searchResults ||
        MapContextSurface.filters ||
        MapContextSurface.nearby ||
        MapContextSurface.discovery =>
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
          _isMapTabVisible &&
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
        _closeTemporarySurface(MapContextSurface.filters);
      case MapContextSurface.nearby:
        _closeTemporarySurface(MapContextSurface.nearby);
        unawaited(_collapseNearbySheetForSurfaceTransition());
      case MapContextSurface.markerPreview:
        // Back undoes the marker tap, which is exactly what dismissing the
        // card does — including handing control back to the suspended surface.
        _dismissSelectedMarker();
      case MapContextSurface.markerDetails:
        _mapUiStateCoordinator.backFromMarkerDetails();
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
    if (_mapUiStateCoordinator.value.contextSurface != MapContextSurface.none) {
      return;
    }
    if (_mapUiStateCoordinator.value.suspendedSurface ==
        MapContextSurface.nearby) {
      // The sheet animation re-opens `nearby` as the dominant surface via the
      // extent notification; leaving the stale restore point behind would make
      // collapsing the sheet again a no-op.
      _mapUiStateCoordinator.clearSuspendedSurface();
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
      if (!identical(_pendingActionProvider, pendingActions)) {
        _pendingActionProvider = pendingActions;
        _lastHandledPendingActionRevision = pendingActions.settledRevision;
      }
    } catch (_) {}
    _resolveInitialLocaleViewport();
    _claimPanelStep();
    final initial = _walkingIntent;
    if (initial != null && !_walkingLocationPromptScheduled) {
      _walkingLocationPromptScheduled = true;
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

    final tabProvider = Provider.of<MainTabProvider>(context);
    if (_tabProvider != tabProvider) {
      _tabProvider?.removeListener(_handleTabProviderChanged);
      _tabProvider = tabProvider;
      _tabProvider?.addListener(_handleTabProviderChanged);
      _handleTabProviderChanged();
    }

    final overlayController = TutorialOverlayScope.maybeOf(context);
    if (_tutorialOverlayController != overlayController) {
      _debugMapTutorialBindingLog('scope changed; unbinding previous driver');
      _deactivateRootTutorialOwner(reason: 'mobile-map-scope-changed');
      _tutorialOverlayController = overlayController;
    }
    _syncRootTutorialBinding();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_resumeOpenMapEntry());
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
    _syncPublicMarkerUrlClaim(_kubusMapController.selectedMarkerId);
  }

  void _resolveInitialLocaleViewport() {
    if (_initialLocaleResolved) return;
    _initialLocaleResolved = true;

    final viewport = MapInitialViewport.forLocale(
      Localizations.localeOf(context),
    );
    _cameraCenter = widget.initialCenter ?? viewport.initialCenter;
    _lastZoom = widget.initialZoom ?? viewport.initialZoom;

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
      _lastZoom = saved.zoom;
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

  void _syncRootTutorialBinding() {
    final controller = _tutorialOverlayController;
    if (controller == null) {
      _debugMapTutorialBindingLog(
        'skip bind: TutorialOverlayScope unavailable',
      );
      return;
    }

    final shouldBind = _isMapTabVisible && _isRouteVisible;
    if (!shouldBind) {
      _debugMapTutorialBindingLog(
        'unbind: inactive tab=$_isMapTabVisible route=$_isRouteVisible '
        'visible=${_mapTutorialCoordinator.visible} '
        'index=${_mapTutorialCoordinator.currentIndex} '
        'steps=${_mapTutorialCoordinator.steps.length}',
      );
      _deactivateRootTutorialOwner(reason: 'mobile-map-inactive');
      return;
    }

    _debugMapTutorialBindingLog(
      'bind owner=mobile-map visible=${_mapTutorialCoordinator.visible} '
      'index=${_mapTutorialCoordinator.currentIndex} '
      'steps=${_mapTutorialCoordinator.steps.length}',
    );
    controller.bindDriver(
      tutorialId: 'map',
      ownerRoute: 'mobile-map',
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
          reason: 'mobile-map-configure-inactive-$reason',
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
      // Guest-first: bindings are configured (so the tutorial stays launchable),
      // but we don't auto-pop it for cold visitors who came to explore.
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
      _mapSearchController.state.isOverlayVisible ||
      (_isSheetBlocking &&
          _nearbySheetExtentNotifier.value > _nearbySheetBlockingOnThreshold);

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
    if (!_isMapTabVisible) return false;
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
    debugPrint('MapScreen tutorial: $message');
  }

  void _deactivateRootTutorialOwner({required String reason}) {
    _mapTutorialOwnerGeneration += 1;
    _cancelMapTutorialStartRetry();
    _lastMapTutorialBindingSignature = null;
    _mapTutorialStartAttempts = 0;
    _mapTutorialCoordinator.deactivateForOwnerExit(reason: reason);
    _tutorialOverlayController?.unbindDriver(_mapTutorialCoordinator);
  }

  bool get _pollingEnabled =>
      _isAppForeground && _isMapTabVisible && _isRouteVisible;

  void _handleTabProviderChanged() {
    final isVisible = (_tabProvider?.currentIndex ?? 0) == 0;
    _setMapTabVisible(isVisible);
  }

  void _setMapTabVisible(bool isVisible) {
    if (_isMapTabVisible == isVisible) return;
    if (!isVisible) {
      _deactivateRootTutorialOwner(reason: 'mobile-map-tab-hidden');
    }
    _isMapTabVisible = isVisible;
    PublicEntryNavigation.instance.visibilityChanged();
    _handleActiveStateChanged();
    _syncRootTutorialBinding();
    if (isVisible) {
      _scheduleWebMapResizeRecovery(reason: 'tabVisible');
    }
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
          'MapScreen: route observer unsubscribe failed ($source): $error',
        );
        debugPrintStack(stackTrace: stack);
      }
    }
  }

  void _setRouteVisible(bool isVisible) {
    if (_isRouteVisible == isVisible) return;
    if (!isVisible) {
      _forgetRefusedMapEntry();
      _deactivateRootTutorialOwner(reason: 'mobile-map-route-hidden');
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
    if (!_isRouteVisible || (route != null && !route.isCurrent)) {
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
      _setMapViewMounted(!LargeCanvasHold.held);
      _resumePolling();
      _resumeProgramme();
    } else {
      _pausePolling();
      _suspendProgramme();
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
    if (_mapViewMounted == mounted) return;
    if (!mounted) {
      _detachMapControllerForInactivity();
    }
    MapAttributionHelper.setMobileMapEnabled(mounted);
    _safeSetState(() => _mapViewMounted = mounted);
  }

  void _detachMapControllerForInactivity() {
    final detachedController = KubusMapLifecycleHelpers.detachMapController(
      controller: _mapController,
      kubusMapController: _kubusMapController,
      setMapController: (controller) => _mapController = controller,
      setLayersManager: (manager) => _layersManager = manager,
    );
    if (detachedController == null) return;
    // A "show on map" asked while the view is away waits for the next one.
    _mapTargetCoordinator.setMapControllerReady(false);
    _styleInitialized = false;
    _styleInitializationInProgress = false;
    _styleEpoch = _kubusMapController.styleEpoch;
    _perf.logEvent('mapDetached');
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
        !_isRouteVisible) {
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

  void _pausePolling() {
    _userLocationAnimator.pause();
    _headingExpiryTimer?.cancel();
    _direction = null;
    _timer?.cancel();
    _perf.timerStopped('location_timer');
    _proximityCheckTimer?.cancel();
    _perf.timerStopped('proximity_timer');
    // Search UI is local-only; no background polling required.
    _mapDataCoordinator.cancelPending();
    _radiusChangeDebouncer.cancel();

    _renderCoordinator.updateAmbientTicker();
    final mobileSub = _mobileLocationSubscription;
    if (mobileSub != null) {
      try {
        mobileSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('mobile_location_stream');
    }
    final webSub = _webPositionSubscription;
    if (webSub != null) {
      try {
        webSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('web_location_stream');
    }
    final compassSub = _compassSubscription;
    if (compassSub != null) {
      try {
        compassSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('compass');
    }
    final markerCreatedSub = _markerSocketSubscription;
    if (markerCreatedSub != null) {
      try {
        markerCreatedSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('marker_socket_created');
    }
    final markerDeletedSub = _markerDeletedSubscription;
    if (markerDeletedSub != null) {
      try {
        markerDeletedSub.pause();
      } catch (_) {}
      _perf.subscriptionStopped('marker_socket_deleted');
    }
  }

  void _resumePolling() {
    if (_styleInitialized) unawaited(_syncUserLocation());
    final mobileSub = _mobileLocationSubscription;
    if (mobileSub != null) {
      try {
        mobileSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('mobile_location_stream');
    }
    final webSub = _webPositionSubscription;
    if (webSub != null) {
      try {
        webSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('web_location_stream');
    }
    final compassSub = _compassSubscription;
    if (compassSub != null) {
      try {
        compassSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('compass');
    }
    final markerCreatedSub = _markerSocketSubscription;
    if (markerCreatedSub != null) {
      try {
        markerCreatedSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('marker_socket_created');
    }
    final markerDeletedSub = _markerDeletedSubscription;
    if (markerDeletedSub != null) {
      try {
        markerDeletedSub.resume();
      } catch (_) {}
      _perf.subscriptionStarted('marker_socket_deleted');
    }

    _startLocationTimer();

    if (_proximityChecksEnabled &&
        (_proximityCheckTimer == null ||
            !(_proximityCheckTimer?.isActive ?? false))) {
      _proximityCheckTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _checkProximityNotifications(),
      );
      _perf.timerStarted('proximity_timer');
    }

    _renderCoordinator.updateAmbientTicker();
    _flushPendingMarkerRefresh();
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
      for (final artwork in _nearArtworks(_filterArtworks(
        artworkProvider.artworks,
        basePosition: _currentPosition,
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
        radiusKm: math.max(_effectiveMarkerRadiusKm, 5),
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
      AppConfig.debugPrint('MapScreen: error loading target markers: $error');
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

  void _handleMapViewPreferencesChanged() {
    if (!mounted) return;
    final next = _mapViewPreferencesController.value;
    if (_isometricViewEnabled == next.isometricViewEnabled) {
      return;
    }
    _safeSetState(() {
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
        next.scope == KubusMapScope.nearMe && _currentPosition == null;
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
    if (next.scope == KubusMapScope.nearMe && _currentPosition == null) {
      unawaited(_getLocation(promptForPermission: true));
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
          if (!mounted) return;
          unawaited(
            _loadMarkersForCurrentView(force: true).then((_) {
              if (!mounted) return;
              _applyVisibleMarkers();
              _requestMarkerVisualSync(force: true);
            }),
          );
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
    _deactivateRootTutorialOwner(reason: 'mobile-map-deactivate');
    // Detach the controller early (deactivate runs top-down, before children
    // dispose). This removes feature tap/hover listeners before the MapLibre
    // plugin disposes the controller, preventing "used after being disposed".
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
    _noticeTimer?.cancel();
    _programmeViewportLoader.dispose();
    _programmeFlagsTracker.dispose();
    PublicFallbackService().removeListener(_handlePublicFallbackModeChanged);
    PublicEntryNavigation.instance.release(_publicMarkerUrlClaim);
    PublicEntryNavigation.instance.releaseBackStep(_panelStep);
    _publicMarkerUrlClaim = null;
    _publicMarkerUrlClaimId = null;
    _recenter.dispose();
    _userLocationAnimator.dispose();
    _headingExpiryTimer?.cancel();
    _mapSearchFocusNode.dispose();
    if (_walkingIntent != null) {
      _walkingNavigationProvider?.stopOwned(_walkingNavigationLease);
    }
    _markerSyncEngine.dispose();
    _unsubscribeRouteObserver(source: 'dispose');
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
    _mapViewPreferencesController.removeListener(
      _handleMapViewPreferencesChanged,
    );
    _mapViewPreferencesController.dispose();
    _deactivateRootTutorialOwner(reason: 'mobile-map-dispose');
    _tutorialOverlayController = null;
    _mapTutorialCoordinator.removeListener(_handleMapTutorialStateChanged);
    _mapTutorialCoordinator.dispose();
    _mapCameraController.dispose();
    _markerVisualSyncCoordinator.dispose();
    _mapDataCoordinator.dispose();
    _mapUiStateCoordinator.state.removeListener(_tellOpenPanel);
    _mapUiStateCoordinator.dispose();
    _mapTargetCoordinator.dispose();
    _linkedSubjectCoordinator.dispose();
    _kubusMapController.dispose();
    _deactivateDetachedMapController = null;
    _mapController = null;
    _layersManager = null;
    _styleInitialized = false;
    _registeredMapImages.clear();
    _managedLayerIds.clear();
    _managedSourceIds.clear();
    _timer?.cancel();
    _perf.timerStopped('location_timer');
    _mapSearchController.dispose();
    final compassSubscription = _compassSubscription;
    _compassSubscription = null;
    if (compassSubscription != null) {
      _perf.subscriptionStopped('compass');
      unawaited(
        compassSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final mobileLocationSubscription = _mobileLocationSubscription;
    _mobileLocationSubscription = null;
    if (mobileLocationSubscription != null) {
      _perf.subscriptionStopped('mobile_location_stream');
      unawaited(
        mobileLocationSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final webPositionSubscription = _webPositionSubscription;
    _webPositionSubscription = null;
    if (webPositionSubscription != null) {
      _perf.subscriptionStopped('web_location_stream');
      unawaited(
        webPositionSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    _proximityCheckTimer?.cancel();
    _perf.timerStopped('proximity_timer');
    _pushNotificationService.dispose();
    _arIntegrationService.dispose();
    final markerSocketSubscription = _markerSocketSubscription;
    _markerSocketSubscription = null;
    if (markerSocketSubscription != null) {
      _perf.subscriptionStopped('marker_socket_created');
      unawaited(
        markerSocketSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    final markerDeletedSubscription = _markerDeletedSubscription;
    _markerDeletedSubscription = null;
    if (markerDeletedSubscription != null) {
      _perf.subscriptionStopped('marker_socket_deleted');
      unawaited(
        markerDeletedSubscription.cancel().catchError((_) {
          /* ignore */
        }),
      );
    }
    _radiusChangeDebouncer.dispose();
    _animationController.dispose();
    _perf.controllerDisposed('selection_pop');
    _ambientMarkerController.dispose();
    _perf.controllerDisposed('marker_ambient');
    _locationIndicatorController?.dispose();
    _perf.controllerDisposed('location_indicator');
    _markerStackPageController.dispose();
    _sheetController.dispose();
    _walkingNavigationMapCoordinator?.dispose();
    _nearbySheetExtentNotifier.dispose();
    _markerChromeOcclusionNotifier.dispose();
    _gangTipCardLayout.dispose();
    _mapBackdropHostController.dispose();
    LargeCanvasHold.holders.removeListener(_handleLargeCanvasHold);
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lastLifecycleState = state;
    // Only `resumed` is foreground: on the web a hidden browser tab reports
    // `hidden`, which must stop the polling as `paused` and `inactive` do.
    _isAppForeground = state == AppLifecycleState.resumed;
    _handleActiveStateChanged();
    // Timers do not run while the app is suspended: what the clock did to the
    // programme flags in the meantime is applied now.
    if (state == AppLifecycleState.resumed) _refreshProgrammeAfterResume();
    super.didChangeAppLifecycleState(state);
  }

  void _initializeMap() {
    // Do not block first entry with OS permission dialogs. We'll still resolve
    // location immediately when already granted, and only prompt on explicit
    // user action (e.g. tapping the location controls).
    unawaited(_getLocation(promptForPermission: false).whenComplete(() async {
      _openingLocationPending = false;
      if (mounted && _styleInitialized && _autoFollow) {
        await _applyInitialLocaleViewportIfNeeded();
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
          _compassSubscription?.cancel();
          _perf.subscriptionStopped('compass');
          _compassSubscription = compassStream.listen((CompassEvent event) {
            if (mounted) {
              _updateDirection(
                KubusMapSourceSyncHelpers.reliableHeading(
                  event.heading,
                  event.accuracy,
                ),
              );
            }
          });
          _perf.subscriptionStarted('compass');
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
      _markerSocketSubscription = _mapMarkerService.onMarkerCreated.listen(
        _handleMarkerCreated,
      );
      _perf.subscriptionStarted('marker_socket_created');
    }
    if (_markerDeletedSubscription == null) {
      _markerDeletedSubscription = _mapMarkerService.onMarkerDeleted.listen(
        _handleMarkerDeleted,
      );
      _perf.subscriptionStarted('marker_socket_deleted');
    }
  }

  Future<void> _initializeARIntegration() async {
    try {
      await _arIntegrationService.initialize();
      await _pushNotificationService.initialize();

      // Start proximity checking timer (every 10 seconds)
      _proximityCheckTimer?.cancel();
      _perf.timerStopped('proximity_timer');
      _proximityCheckTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _checkProximityNotifications(),
      );
      _perf.timerStarted('proximity_timer');
      _proximityChecksEnabled = true;
    } catch (e) {
      _proximityChecksEnabled = false;
      AppConfig.debugPrint(
        'MapScreen: failed to initialize AR integration: $e',
      );
    }
  }

  Future<void> _loadMarkersForCurrentView({bool force = false}) async {
    if (!_pollingEnabled) {
      _queuePendingMarkerRefresh(force: force);
      return;
    }
    if (_filterState.scope == KubusMapScope.nearMe &&
        _currentPosition == null) {
      return;
    }
    final useBoundsQuery = _filterState.scope == KubusMapScope.currentViewport;
    if (useBoundsQuery && !_styleInitialized) return;
    final center = useBoundsQuery ? _cameraCenter : _currentPosition!;
    GeoBounds? bounds;
    int? zoomBucket;
    if (useBoundsQuery) {
      zoomBucket = MapViewportUtils.zoomBucket(_lastZoom);
      final visible = await _getVisibleGeoBounds();
      if (visible == null) return;
      bounds = MapViewportUtils.expandBounds(
        visible,
        MapViewportUtils.paddingFractionForZoomBucket(zoomBucket),
      );
    }

    await _loadArtMarkers(
      center: center,
      bounds: bounds,
      force: force,
      zoomBucket: zoomBucket,
    );
  }

  void _handleMapDeepLinkProviderChanged() {
    final provider = _mapDeepLinkProvider;
    if (provider == null) return;
    final claim = provider.claimPending();
    if (claim == null || claim.token == _mapDeepLinkClaim?.token) return;
    _askedForPlace = true;
    _mapDeepLinkClaim = claim;
    unawaited(_mapTargetCoordinator.submit(claim.intent));
  }

  Future<bool> _openMarkerById(String markerId) async {
    final id = markerId.trim();
    if (id.isEmpty) return false;
    _perf.recordFetch('marker:get');
    final result = await _mapTargetCoordinator.submit(
      MapTargetIntent(exactMarkerId: id, minZoom: math.max(_lastZoom, 16)),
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
      minZoom: math.max(_lastZoom, 16),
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
          for (final artwork in _nearArtworks(_filterArtworks(
            artworkProvider.artworks,
            basePosition: _currentPosition,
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

  Future<void> _loadArtMarkers({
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
    if (!useBoundsQuery && (bounds != null || _currentPosition == null)) return;
    final queryCenter =
        center ?? (useBoundsQuery ? _cameraCenter : _currentPosition!);
    final artworkProvider = context.read<ArtworkProvider>();
    final themeProvider = context.read<ThemeProvider>();

    int? bucket = zoomBucket;
    if (useBoundsQuery && bucket == null) {
      bucket = MapViewportUtils.zoomBucket(_lastZoom);
    }

    GeoBounds? queryBounds = bounds;
    GeoBounds? visibleBoundsForOverview;
    if (useBoundsQuery && queryBounds == null) {
      final visible = await _getVisibleGeoBounds();
      if (PublicFallbackService().isIpfsFallbackMode) return;
      if (visible == null) return;
      // Something else was asked for while the map was measuring.
      if (!isMapReadStillAsked(requestedFilters, _filterState)) return;
      visibleBoundsForOverview = visible;
      final effectiveBucket = bucket ?? MapViewportUtils.zoomBucket(_lastZoom);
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
      bucket = math.max(bucket, MapViewportUtils.zoomBucket(_lastZoom));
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
        zoom: _lastZoom,
        // The coordinator already decided a refetch is needed when it hands us
        // its padded bounds; only a bounds-less call checks coverage.
        force: force || visibleBoundsForOverview == null,
        allowed: _overviewAllowedByFilters,
      );
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      final currentBounds = await _getVisibleGeoBounds();
      final currentBucket = MapViewportUtils.zoomBucket(_lastZoom);
      if (!mounted) return;
      if (PublicFallbackService().isIpfsFallbackMode) return;
      switch (overviewOutcome) {
        case KubusMapOverviewRefresh.applied:
          if (isMapWorld(_lastZoom)) {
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
        ? (dev.TimelineTask()..start('MapScreen.loadArtMarkers'))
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
              radiusKm: _effectiveMarkerRadiusKm,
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
        currentZoomBucket = MapViewportUtils.zoomBucket(_lastZoom);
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

      final String? selectedIdBeforeSetState =
          _kubusMapController.selectedMarkerId;
      final ArtMarker? selectedMarkerBeforeSetState =
          _kubusMapController.selectedMarkerData;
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

      final releasedHandoff =
          overviewHandoff && _overviewController.releaseHandoff();
      if (markersChanged ||
          selectionNeedsRefresh ||
          marginChanged ||
          wasStale != _viewListStale ||
          targetMarkersPromoted) {
        setState(() {
          _artMarkers = merged;
        });
        _applyVisibleMarkers();
        unawaited(_syncMapMarkers(themeProvider: themeProvider));
      } else if (releasedHandoff) {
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
                MapViewportUtils.zoomBucket(_lastZoom) == bucket,
          ));
        }
      }
    } catch (e) {
      failed = true;
      AppConfig.debugPrint('MapScreen: error loading markers: $e');
    } finally {
      timeline?.finish();
      if (requestId == _markerRequestId) {
        _isLoadingMarkers = false;
        _filterLoading = false;
        if (mounted && isMapReadStillAsked(requestedFilters, _filterState)) {
          if (!checkedCurrentViewport && useBoundsQuery) {
            currentViewportBounds = await _getVisibleGeoBounds();
            currentZoomBucket = MapViewportUtils.zoomBucket(_lastZoom);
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

  void _handleMarkerCreated(ArtMarker marker) {
    try {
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
        final working = List<ArtMarker>.from(_artMarkers, growable: true);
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
          _artMarkers = working;
        }
      });
      if (!changed) return;
      _applyVisibleMarkers();
      unawaited(_syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
      AppConfig.debugPrint('MapScreen: added marker from socket ${marker.id}');
    } catch (e) {
      AppConfig.debugPrint('MapScreen: failed to handle socket marker: $e');
    }
  }

  _MarkerSocketScope _resolveMarkerScope(ArtMarker marker) {
    if (_filterState.scope == KubusMapScope.currentViewport) {
      final bounds = _loadedViewportBounds;
      if (bounds == null) {
        return _MarkerSocketScope.unknown;
      }
      return MapViewportUtils.containsPoint(bounds, marker.position)
          ? _MarkerSocketScope.inScope
          : _MarkerSocketScope.outOfScope;
    }

    if (_currentPosition == null) return _MarkerSocketScope.unknown;

    final distanceKm = _distanceCalculator.as(
      LengthUnit.Kilometer,
      _currentPosition!,
      marker.position,
    );
    return distanceKm <= _mapMarkerService.lastQueryRadiusKm + 1
        ? _MarkerSocketScope.inScope
        : _MarkerSocketScope.outOfScope;
  }

  void _handleMarkerDeleted(String markerId) {
    try {
      if (_artMarkers.indexWhere((m) => m.id == markerId) < 0) {
        _applyVisibleMarkers(
          removedCrowdPagerMemberIds: <String>{markerId},
        );
        if (_kubusMapController.hasPaintedMarker(markerId)) _syncPaintMargin();
        return;
      }
      setState(() {
        _artMarkers.removeWhere((m) => m.id == markerId);
      });
      _applyVisibleMarkers(
        removedCrowdPagerMemberIds: <String>{markerId},
      );
      unawaited(_syncMapMarkers(themeProvider: context.read<ThemeProvider>()));
    } catch (_) {}
  }

  bool _markersHaveEquivalentVisibleState(ArtMarker current, ArtMarker next) {
    try {
      return jsonEncode(current.toMap()) == jsonEncode(next.toMap());
    } catch (_) {
      return false;
    }
  }

  Future<void> _maybeRefreshMarkers(LatLng center, {bool force = false}) async {
    _mapDataCoordinator.refreshNearMeForLocation(center, force: force);
  }

  /// Tells the visit how far the person stands from [marker]. The work's page
  /// offers "Confirm visit" only while this is recent.
  void _reportNearness(ArtMarker marker) {
    final position = _currentPosition;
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
          accuracyMeters: _currentPositionAccuracyMeters,
          timestampMs: _currentPositionTimestampMs,
          markerPosition: marker.position,
        );
  }

  @visibleForTesting
  void debugCheckProximityForTest() => _checkProximityNotifications();

  void _checkProximityNotifications() {
    if (_currentPosition == null) return;

    final currentLatLng = _currentPosition!;

    for (final marker in _artMarkers) {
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
      final index = _artMarkers.indexWhere((m) => m.id == markerId);
      if (index < 0) return true;
      final marker = _artMarkers[index];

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

  Future<void> _openMarkerRadiusDialog() async {
    double tempRadius = _filterState.nearMeRadiusKm;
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
      _handleFilterStateChanged(
        _filterState.withScope(KubusMapScope.nearMe).withNearMeRadiusKm(result),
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

  void _handleMarkerTap(
    ArtMarker marker, {
    List<ArtMarker> stackedMarkers = const [],
  }) {
    _markerInteractionController.handleMarkerTap(
      marker,
      stackedMarkers: stackedMarkers,
      beforeSelect: () {
        // Keep debug instrumentation local to the screen.
        if (kDebugMode) {
          _debugMarkerTapCount += 1;
          if (_debugMarkerTapCount % 30 == 0) {
            AppConfig.debugPrint(
              'MapScreen: marker taps=$_debugMarkerTapCount',
            );
          }
        }
      },
    );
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
          _isMapTabVisible &&
          _isRouteVisible &&
          _kubusMapController.selectedMarkerId == nextId,
    );
    _publicMarkerUrlClaimId = nextId;
    _publicMarkerUrlLanguage = locale;
    navigation.visibilityChanged();
  }

  void _setSheetInteracting(bool value) {
    if (_isSheetInteracting == value) return;
    _safeSetState(() => _isSheetInteracting = value);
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
    final activeSurface = _mapUiStateCoordinator.value.contextSurface;
    if (blocking &&
        activeSurface != MapContextSurface.nearby &&
        activeSurface != MapContextSurface.createMarker) {
      if (_mapSearchController.state.isOverlayVisible) {
        _mapSearchController.dismissOverlay();
      }
      _mapUiStateCoordinator.openSurface(
        MapContextSurface.nearby,
        intent: MapSurfaceTransitionIntent.suspendCurrent,
      );
      unawaited(_loadProgrammeVenuesForViewport());
    } else if (!blocking && activeSurface == MapContextSurface.nearby) {
      _closeTemporarySurface(MapContextSurface.nearby);
    }
    if (!blocking && !_somethingIsOpen) {
      _resumeMapTutorialWhenFree(reason: 'nearby-sheet-lowered');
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
    _safeSetState(() => _isSheetBlocking = value);
  }

  void _syncWebAttributionBottomForSheet(double sheetExtent) {
    if (!kIsWeb || !_mapViewMounted || !mounted) return;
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
    final suspended = _mapUiStateCoordinator.value.suspendedSurface;
    final nearbyReopensWithSheet = suspended == MapContextSurface.nearby &&
        _nearbySheetExtentBeforeMarker != null;
    _kubusMapController.dismissSelection();
    if (suspended != null && !nearbyReopensWithSheet) {
      _mapUiStateCoordinator.restoreSuspendedSurface();
    }
  }

  void _syncMarkerStackPager(int selectionToken) {
    // Ensure the PageView shows the first marker in the stack when a new marker
    // is selected (or when the overlay is dismissed).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (selectionToken != _kubusMapController.selectionState.selectionToken) {
        return;
      }
      if (!_markerStackPageController.hasClients) return;
      final targetPage = (_kubusMapController.selectedMarkerData == null)
          ? 0
          : _kubusMapController.selectedMarkerStackIndex;
      try {
        _markerStackPageController.jumpToPage(targetPage);
      } catch (_) {
        // Best-effort; controller may not be attached during transitions.
      }
    });
  }

  void _handleMarkerStackPageChanged(int index) {
    if (!mounted) return;
    if (index == _kubusMapController.selectedMarkerStackIndex) return;
    if (index < 0 || index >= _kubusMapController.selectedMarkerStack.length) {
      return;
    }

    // Keep shared controller selection state in sync without bumping the
    // selection token.
    _kubusMapController.setSelectedStackIndex(index);
  }

  void _nextStackedMarker() {
    final stack = _kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final next =
        (_kubusMapController.selectedMarkerStackIndex + 1) % stack.length;
    if (_markerStackPageController.hasClients) {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      unawaited(
        _markerStackPageController.animateToPage(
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
    final stack = _kubusMapController.selectedMarkerStack;
    if (stack.length <= 1) return;
    final prev =
        (_kubusMapController.selectedMarkerStackIndex - 1 + stack.length) %
            stack.length;
    if (_markerStackPageController.hasClients) {
      final motion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayReposition;
      unawaited(
        _markerStackPageController.animateToPage(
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
      } catch (_) {}
    }
  }

  void _maybeRecordPresenceVisitForMarker(ArtMarker marker) {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!AppConfig.isFeatureEnabled('presenceLastVisitedLocation')) return;
    final visit = presenceVisitFromMarker(marker);
    if (visit == null) return;

    final userLocation = _currentPosition;
    if (!shouldRecordPresenceVisitForMarker(
      marker: marker,
      userLocation: userLocation,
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
      if (_kubusMapController.selectedMarkerId == marker.id) {
        setState(() {});
      }
    } catch (e) {
      AppConfig.debugPrint(
        'MapScreen: failed to load linked artwork $artworkId for marker ${marker.id}: $e',
      );
    }
  }

  /// Repaints the marker overlay after a save/like toggle so the action icon
  /// and label reflect the new engagement state immediately.
  void _handleOverlayEngagementChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _showArtMarkerDialog(ArtMarker marker) {
    // For compatibility with legacy calls: center and show inline overlay
    _handleMarkerTap(marker);
  }

  Color _resolveArtMarkerColor(ArtMarker marker, ThemeProvider themeProvider) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    // Delegate to centralized marker color utility for consistency with desktop
    return AppColorUtils.markerSubjectColor(
      markerType: marker.displayType.name,
      metadata: marker.displayType == marker.type ? marker.metadata : null,
      scheme: scheme,
      roles: roles,
    );
  }

  // Isometric overlay removed - grid is now integrated in tile provider

  Future<void> _handleCurrentLocationTap() async {
    await _startMarkerCreationFlow(
      position: _currentPosition ?? _cameraCenter,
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

  Future<void> _startMarkerCreationFlow({
    LatLng? position,
    PendingActionIntent? resumedIntent,
    Future<bool> Function()? takeResumedIntent,
  }) async {
    if (!AppConfig.markerWritesEnabled) return;
    final accountStillCurrent = kubusAccountHeld(context);
    final l10n = AppLocalizations.of(context)!;
    final pendingPosition = position ?? _currentPosition;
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
    if (targetPosition == null && _currentPosition == null) {
      await _promptForLocationThenCenter(reason: 'marker_creation');
      if (!mounted || !accountStillCurrent()) return;
      if (_currentPosition == null) return;
    }
    targetPosition ??= _currentPosition;
    if (targetPosition == null) return;
    final place = targetPosition;

    final refreshed = await _refreshMarkerSubjectData(force: true);
    if (!mounted || !accountStillCurrent()) return;
    final subjectData = refreshed ?? _snapshotMarkerSubjectData();
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && !_isRouteVisible) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(_resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted || !accountStillCurrent() || !_isRouteVisible) {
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

    ArtMarker? nearbyRecord;
    var nearestDistance = double.infinity;
    for (final marker in _artMarkers) {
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

    if (!_mapUiStateCoordinator.beginCreateMarker()) return;
    _kubusMapController.dismissSelection();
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
        mapCenter: _cameraCenter,
        initialSubjectType: initialSubjectType,
        allowedSubjectTypes: allowedSubjectTypes,
        blockedArtworkIds: _artMarkers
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
        _mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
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
      await _loadArtMarkers(force: true);
    } finally {
      // MapMarkerDialog.show is account-bound and completes only after its
      // route has closed. Keep creation dominant through the write result.
      if (mounted) {
        _mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker);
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
    final outcome = await _markerCreationCoordinator.createMarker(
      position: position,
      currentZoom: _lastZoom,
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
      _artMarkers.add(marker);
    });
    _applyVisibleMarkers();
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
      mounted && identical(lease, _walkingNavigationLease);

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
        moveCamera && (promptForPermission || _recenter.allowsPassiveCamera);
    final navigation = _walkingNavigationProvider;
    final lease = _walkingNavigationLease;
    await _legacyLocationPreferencesCleanup;
    if (!_ownsLocationRequest(lease)) return null;
    if (promptForPermission && navigation?.isVisible == true) {
      _hasLiveLocationFix = false;
      navigation!.beginLocationRequest(lease: lease);
    }
    if (promptForPermission && mounted) {
      _locationFailure = null;
      _publishMarkerRead();
    }
    final result = await _walkingLocationApi.acquireLiveFix(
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
        _locationFailure = result.status;
        _publishMarkerRead();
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
    if (!fromTimer || _artMarkers.isEmpty) {
      await _maybeRefreshMarkers(fix.position, force: false);
    }
    return result;
  }

  void _startLocationTimer() {
    _timer?.cancel();
    _perf.timerStopped('location_timer');
    // Only start when app is in foreground
    if (_lastLifecycleState != null &&
        _lastLifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!_pollingEnabled) return;
    if (_isLocationStreamActive) return;
    _timer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _getLocation(fromTimer: true, promptForPermission: false);
    });
    _perf.timerStarted('location_timer');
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
      _mobileLocationSubscription = _walkingLocationApi.liveFixes().listen(
        (fix) {
          _updateCurrentPosition(
            fix.position,
            accuracyMeters: fix.accuracyMeters,
            timestampMs: fix.timestamp.millisecondsSinceEpoch,
            isLiveFix: true,
            allowCamera: _recenter.allowsPassiveCamera,
          );
        },
        onError: (Object error, StackTrace st) {
          AppConfig.debugPrint(
            'MapScreen: mobile location stream error: $error',
          );
          _hasLiveLocationFix = false;
          _walkingNavigationProvider?.reportLocationUnavailable(
            lease: _walkingNavigationLease,
          );
          final failedSubscription = _mobileLocationSubscription;
          _mobileLocationSubscription = null;
          try {
            if (failedSubscription != null) {
              _perf.subscriptionStopped('mobile_location_stream');
              unawaited(
                failedSubscription.cancel().catchError((_) {
                  /* ignore */
                }),
              );
            }
          } catch (_) {}
          _startLocationTimer();
        },
      );
      _perf.subscriptionStarted('mobile_location_stream');
      _timer?.cancel();
      _timer = null;
      _perf.timerStopped('location_timer');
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
    _perf.subscriptionStopped('web_location_stream');
    try {
      final stream = _walkingLocationApi.liveFixes();
      _webPositionSubscription = stream.listen(
        (fix) {
          _updateCurrentPosition(
            fix.position,
            accuracyMeters: fix.accuracyMeters,
            timestampMs: fix.timestamp.millisecondsSinceEpoch,
            isLiveFix: true,
            allowCamera: _recenter.allowsPassiveCamera,
          );
        },
        onError: (Object error, StackTrace stack) {
          AppConfig.debugPrint('MapScreen: web location stream error: $error');
          _hasLiveLocationFix = false;
          _walkingNavigationProvider?.reportLocationUnavailable(
            lease: _walkingNavigationLease,
          );
          final failedSubscription = _webPositionSubscription;
          _webPositionSubscription = null;
          if (failedSubscription != null) {
            _perf.subscriptionStopped('web_location_stream');
            unawaited(
              failedSubscription.cancel().catchError((_) {
                /* ignore */
              }),
            );
          }
          _startLocationTimer();
        },
      );
      _perf.subscriptionStarted('web_location_stream');
      _timer?.cancel();
      _timer = null;
      _perf.timerStopped('location_timer');
    } catch (e) {
      AppConfig.debugPrint(
        'MapScreen: unable to start web location stream: $e',
      );
      _webPositionSubscription = null;
      _startLocationTimer();
    }
  }

  /// What of [marker] stands above its point as it is drawn now.
  MapMarkerExtent _markerExtent(ArtMarker marker) {
    final flags = marker.programmeFlags;
    return MapMarkerExtent.forMarker(
      scale: MapMarkerStyleConfig.symbolScale(_lastZoom,
          institution: marker.type == ArtMarkerType.institution,
          pitched: _renderCoordinator.cubeLayerVisible),
      flagged: flags.hasExhibition || flags.hasEvent,
    );
  }

  double _desiredPitch() {
    if (!_isometricViewEnabled) return 0.0;
    return MapViewModePrefs.initialPitch;
  }

  Future<void> _animateMapTo(
    LatLng center, {
    double? zoom,
    double? rotation,
    Offset offset = Offset.zero,
    Duration? duration,
  }) async {
    final double targetZoom = zoom ?? _lastZoom;
    final double targetRotation = rotation ?? _lastBearing;
    final double targetPitch = _desiredPitch();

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
    await _mapCameraController.animateTo(
      center,
      zoom: targetZoom,
      rotation: targetRotation,
      tilt: targetPitch,
      duration: duration ?? cameraMotion.duration,
      compositionYOffsetPx: compositionYOffsetPx,
      queueIfNotReady: true,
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

  void _resetMarkerOverlayComposition() {
    _kubusMapController.resetMarkerOverlayComposition();
    _scheduledChromeMeasurementRevision = null;
    _latestMarkerCardRect = null;
    _gangTipCardLayout.value = null;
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
    final currentSelection = _kubusMapController.selectionState;
    if (marker == null ||
        selection.selectionToken != currentSelection.selectionToken ||
        marker.id != currentSelection.selectedMarkerId) {
      return;
    }

    final anchor = resolvedLayout.layout.anchor;
    final viewportSize = _mapViewportSize() ?? resolvedLayout.viewportSize;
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
    _gangTipCardLayout.value = GangTipOverlayCardLayout(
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
    _kubusMapController.handleMarkerOverlayComposition(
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
        cameraReserved: _isWalkingFocusedMode || _autoFollow,
        cameraDuration: cameraMotion.duration,
        anchorPreference: resolvedLayout.anchorPreference,
        markerRoomPx: _markerRoomFor(marker),
      ),
    );
  }

  void _publishMarkerChromeOcclusion(Rect cardRect) {
    _latestMarkerCardRect = cardRect;
    _resolveMarkerChromeOcclusion(cardRect);

    final revision = _kubusMapController.markerOverlayLayoutRevision;
    if (_scheduledChromeMeasurementRevision == revision) return;
    _scheduledChromeMeasurementRevision = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _kubusMapController.markerOverlayLayoutRevision ||
          _kubusMapController.selectedMarkerId == null) {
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
        _kubusMapController.selectionState.selectedMarker?.programmeFlags;
    final next = MapMarkerChromeOcclusionPlan.resolve(
      revision: _kubusMapController.markerOverlayLayoutRevision,
      cardRect: cardRect,
      markerAnchor: _selectedMarkerAnchorNotifier.value,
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
    final mapRenderObject = _mapViewKey.currentContext?.findRenderObject();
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

    final bool previousAutoFollow = _autoFollow;
    final lease = _walkingNavigationLease;

    if (!_autoFollow) {
      setState(() {
        _autoFollow = true;
      });
      _kubusMapController.setAutoFollow(true);
    }

    final status = (await _getLocation(promptForPermission: true))?.status;
    if (!_ownsLocationRequest(lease)) return null;

    final isWalkingRequest = reason.startsWith('walking_navigation');
    if (_currentPosition == null ||
        (isWalkingRequest && !_hasLiveLocationFix)) {
      if (_autoFollow != previousAutoFollow) {
        setState(() {
          _autoFollow = previousAutoFollow;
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
          _currentPosition!,
          zoom: math.max(_lastZoom, 16),
          rotation: _autoFollow ? _direction : null,
        ),
      );
    }
    return status;
  }

  /// A deliberate camera move (a map link, a search result) outranks
  /// follow-me. While following, every compass heading update re-aims the
  /// camera at its current centre and zoom, and on a device with a heading
  /// stream that cancels the move before it gets anywhere: a cold map link
  /// selected the right marker but stayed at world scale.
  void _yieldFollowToDeliberateCamera() {
    _recenter.supersede();
    if (!_autoFollow) return;
    _kubusMapController.setAutoFollow(false);
    _safeSetState(() => _autoFollow = false);
  }

  /// The "center on me" control. Every tap recenters and engages follow; it
  /// never switches follow off. Follow-off is a manual pan or zoom.
  Future<void> _handleCenterOnMeTap() async {
    if (!mounted) return;
    await _recenter.recenterOnUser(
      knownPosition: _hasLiveLocationFix ? _currentPosition : null,
      knownAccuracyMeters: _currentPositionAccuracyMeters,
      knownTimestampMs: _currentPositionTimestampMs,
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
        _walkingNavigationMapCoordinator?.isRouteOverviewActive ?? false;
    final targetZoom = MapInitialViewport.followZoom(
      following: _autoFollow,
      deliberate: shouldCenter,
      zoom: _lastZoom,
    );

    setState(() {
      _currentPosition = position;
      _currentPositionAccuracyMeters = accuracyMeters;
      _currentPositionTimestampMs = timestampMs;
      if (isLiveFix) _hasLiveLocationFix = true;
    });
    _locationFailure = null;
    _publishMarkerRead();
    unawaited(_syncUserLocation());
    if (isLiveFix) {
      final selected = _kubusMapController.selectedMarkerData;
      if (selected != null) _reportNearness(selected);
      // Records of another view are replaced now, however near it was read.
      _mapDataCoordinator.refreshNearMeForLocation(position,
          force: _viewListStale);
    }
    final walkingNavigation = _walkingNavigationProvider;
    if (isLiveFix && walkingNavigation != null && walkingNavigation.isVisible) {
      unawaited(
        walkingNavigation.updatePosition(
          position,
          accuracyMeters: accuracyMeters,
          lease: _walkingNavigationLease,
        ),
      );
    }

    if (allowCamera && !routeOverviewOwnsCamera && targetZoom != null) {
      final double? rotation = _autoFollow ? _direction : null;
      unawaited(_animateMapTo(position, zoom: targetZoom, rotation: rotation));
    }
  }

  void _updateDirection(double? heading) {
    if (!mounted) return;
    _headingExpiryTimer?.cancel();
    if (heading != null) {
      _headingExpiryTimer = Timer(
        const Duration(seconds: 10),
        () => _updateDirection(null),
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      final delta = _direction == null
          ? 360.0
          : ((heading - _direction! + 540) % 360 - 180).abs();
      if (now - _lastHeadingUpdateMs < 100 || delta < 3) return;
      _lastHeadingUpdateMs = now;
    } else if (_direction == null) {
      return;
    }
    _direction = heading;
    unawaited(_syncUserLocation());
    if (mounted && heading != null) {
      setState(() {
        _direction = heading;
      });
      // Animate to navigation icon when moving
      _locationIndicatorController?.forward();

      // A heading update re-aims a follow camera, but never restarts a
      // deliberate move that owns the camera (see MapRecenterController).
      final navigationMap = _walkingNavigationMapCoordinator;
      final canFollow = _autoFollow && _recenter.allowsPassiveCamera;
      final routeAwaitingOverview = _walkingIntent != null &&
          (_walkingNavigationProvider?.hasActiveRoute ?? false);
      if (navigationMap == null) {
        if (canFollow && !routeAwaitingOverview) {
          unawaited(
            _animateMapTo(
              _currentPosition ?? _cameraCenter,
              zoom: _lastZoom,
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
              _currentPosition ?? _cameraCenter,
              zoom: _lastZoom,
              rotation: rotation,
            ),
          ),
        );
      }
    } else if (mounted && heading == null) {
      setState(() => _direction = null);
      // Animate back to dot when stationary
      _locationIndicatorController?.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    _perf.recordBuild();
    assert(_renderCoordinator.assertMarkerModeInvariant());
    assert(_renderCoordinator.assertRenderModeInvariant());
    final theme = Theme.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    _maybeScheduleThemeResync(themeProvider);
    final artworkProvider = Provider.of<ArtworkProvider>(context);
    final taskProvider = Provider.of<TaskProvider>(context);

    final artworks = artworkProvider.artworks;
    if (artworkProvider.hasLoadedArtworks ||
        artworkProvider.artworksReadFailed) {
      _scheduleNearbyCountSnapshot();
    }
    final filteredArtworks = _filterArtworks(
      artworks,
      basePosition: _currentPosition,
    );
    final nearArtworks = _nearArtworks(filteredArtworks);
    final discoveryProgress = nearArtworks.isEmpty
        ? null
        : nearArtworks.where((artwork) => artwork.isDiscovered).length /
            nearArtworks.length;
    final l10n = AppLocalizations.of(context)!;
    final tutorialBindings = _buildMapTutorialStepBindings(l10n);
    _scheduleMapTutorialConfigure(reason: 'build', bindings: tutorialBindings);
    _scheduleMapTutorialStartIfEligible(reason: 'build');
    final stack = ValueListenableBuilder<MapUiStateSnapshot>(
      valueListenable: _mapUiStateCoordinator.state,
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
                controller: _mapBackdropHostController,
                child: Stack(
                  children: [
                    KeyedSubtree(
                      key: _tutorialMapKey,
                      child: IgnorePointer(
                        ignoring: _isSheetInteracting,
                        child: _mapViewMounted
                            ? _buildMap(
                                themeProvider,
                              )
                            : const SizedBox.expand(
                                child: ColoredBox(color: Colors.transparent),
                              ),
                      ),
                    ),
                    if (kIsWeb) const Positioned.fill(child: MapHolidaySnow()),
                    if (_mapViewMounted &&
                        ui.contextSurface == MapContextSurface.none)
                      Positioned.fill(
                          child: RestingMarkerDetail(
                        target: _markerSyncEngine.restingModel,
                        project: _markerSyncEngine.projectStructure,
                        scale: () => MapMarkerStyleConfig.symbolScale(_lastZoom,
                            pitched: _renderCoordinator.cubeLayerVisible),
                      )),
                    if (platformBackdropHostEnabled)
                      KubusMapPlatformBackdropHost(
                        controller: _mapBackdropHostController,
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
                        !isMapWorld(_lastZoom))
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
                    if (_walkingIntent != null)
                      _buildWalkingNavigationOverlay(),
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
      key: _mapViewKey,
      child: ArtMapView(
        initialCenter: (_autoFollow && _currentPosition != null)
            ? _currentPosition!
            : _cameraCenter,
        initialZoom: _lastZoom,
        // A view that is made again (after a 3D stage) opens as it was left.
        initialTilt: _lastPitch,
        initialBearing: _lastBearing,
        minZoom: 3.0,
        maxZoom: MapSpatialFraming.maxZoom,
        zoomLimits: _kubusMapController.zoomLimits,
        isDarkMode: isDark,
        styleAsset: styleAsset,
        rotateGesturesEnabled: !disableGesturesForOverlays,
        scrollGesturesEnabled: !disableGesturesForOverlays,
        zoomGesturesEnabled: !disableGesturesForOverlays,
        tiltGesturesEnabled: !disableGesturesForOverlays,
        compassEnabled: false,
        hasOwnCredits: true,
        webResizeRecoveryToken: _webResizeRecoveryToken,
        onCameraMove: _handleCameraMove,
        onCameraIdle: _handleCameraIdle,
        onMapClick: (dynamic point, _) {
          unawaited(_handleMapTap(point));
        },
        onMapLongClick: (_, point) {
          unawaited(_startMarkerCreationFlow(position: point));
        },
        onMapCreated: (controller) {
          KubusMapLifecycleHelpers.handleMapCreated(
            controller: controller,
            kubusMapController: _kubusMapController,
            setMapController: (value) => _mapController = value,
            setLayersManager: (manager) => _layersManager = manager,
          );
          _mapCameraController.flushQueuedIfReady();
          _walkingNavigationMapCoordinator?.resetForMapController();

          // Mirror controller state into legacy screen guards while migration is incremental.
          _styleInitialized = _kubusMapController.styleInitialized;
          _styleInitializationInProgress =
              _kubusMapController.styleInitializationInProgress;
          _styleEpoch = _kubusMapController.styleEpoch;
          _mapTargetCoordinator.setMapControllerReady(true);
          _mapTargetCoordinator.setStyleReady(false);
          AppConfig.debugPrint(
            'MapScreen: map created (dark=$isDark, style="$styleAsset")',
          );
          _perf.logEvent(
            'mapCreated',
            extra: <String, Object?>{'dark': isDark},
          );
        },
        onStyleReloading: () {
          _styleInitialized = false;
          _kubusMapController.markStyleReloading();
        },
        onStyleLoaded: () {
          AppConfig.debugPrint('MapScreen: onStyleLoadedCallback');
          _perf.logEvent('styleLoadedCallback');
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

  double _markerPixelRatio() {
    if (kIsWeb) return 1.0;
    final dpr = WidgetsBinding
            .instance.platformDispatcher.implicitView?.devicePixelRatio ??
        1.0;
    return dpr.clamp(1.0, 2.5);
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
      zoom: _lastZoom,
      bearing: _lastBearing,
      duration: cameraMotion.duration,
      queueIfNotReady: false,
    );

    _lastPitch = enabled ? MapViewModePrefs.initialPitch : 0.0;
    if (enabled && _lastBearing.abs() < 1.0) {
      _lastBearing = MapViewModePrefs.initialBearing;
    } else if (!enabled) {
      _lastBearing = 0.0;
    }

    if (!mounted) return;
    unawaited(_renderCoordinator.updateRenderMode());
  }

  void _handleCameraMove(ml.CameraPosition position) {
    if (!mounted || _mapController == null) return;
    _markerSyncEngine.pauseDetails();
    _kubusMapController.handleCameraMove(position);
    _cameraIsMoving = _kubusMapController.cameraIsMoving;
    if (!_kubusMapController.programmaticCameraMove) {
      _mapEngagement.cameraGesture(
        latitude: position.target.latitude,
        longitude: position.target.longitude,
        zoom: position.zoom,
      );
    }

    final now = DateTime.now();
    if (now.difference(_lastCameraUpdateTime) < _cameraUpdateThrottle) return;
    _lastCameraUpdateTime = now;

    final nextCenter = LatLng(
      position.target.latitude,
      position.target.longitude,
    );
    final nextZoom = position.zoom;
    final nextBearing = position.bearing;
    final nextPitch = position.tilt;

    final bool zoomChanged = (nextZoom - _lastZoom).abs() > 0.001;
    // Bearing changes are tracked by the shared controller.

    // Camera moves are high-frequency; avoid rebuilding the entire screen on
    // every frame. Store camera state locally and only notify tiny, isolated
    // widgets via ValueNotifiers when needed.
    _cameraCenter = nextCenter;
    _lastZoom = nextZoom;
    _lastBearing = nextBearing;
    _lastPitch = nextPitch;
    // Bearing + overlay anchor are handled by the shared controller.

    if (_styleInitialized && zoomChanged) {
      _queueMarkerVisualRefreshForZoom(nextZoom);
    }
  }

  bool _wasWorld = false;
  void _handleCameraIdle() {
    if (!mounted) return;
    // The settled viewport's programme is read whether or not the nearby panel
    // is open: it also decides the flags on the institution markers. This
    // comes first because it needs no platform view: it measures the viewport
    // itself once its wait is over.
    _scheduleProgrammeVenueLoad();
    if (_mapController == null) return;
    final wasProgrammatic = _kubusMapController.programmaticCameraMove;
    if (wasProgrammatic) _mapEngagement.resetBaseline();
    // The move handler throttles `_lastZoom`, so the final frame of a fast move
    // (or a jump) can be skipped. Marker artwork depends on the zoom the camera
    // actually settled at, so take it from the controller, which tracks every
    // frame, before anything below decides what to draw.
    final settled = _kubusMapController.camera.zoom;
    if (isMapWorld(settled) || _wasWorld) {
      _safeSetState(() => _wasWorld = isMapWorld(settled));
    }
    if (_kubusMapController.hasCameraFrame &&
        settled.isFinite &&
        (settled - _lastZoom).abs() > 0.001) {
      _lastZoom = settled;
    }
    if (_kubusMapController.hasCameraFrame) {
      _sessionMemory?.rememberCamera(
        _kubusMapController.camera.center,
        _kubusMapController.camera.zoom,
      );
    }
    _kubusMapController.handleCameraIdle(fromProgrammaticMove: wasProgrammatic);
    _markerSyncEngine.resumeDetails();
    _cameraIsMoving = _kubusMapController.cameraIsMoving;

    _queueMarkerRefresh(fromGesture: !wasProgrammatic);
    if (_styleInitialized) {
      _queueMarkerVisualRefreshForZoom(_lastZoom);
      // Close-level covers are chosen from what the settled viewport holds,
      // so a pan that ends at cover scale re-plans
      // (and prefetches) them once.
      if (KubusMarkerLod.plansCoversAt(
        _lastZoom,
        hasSelection: _kubusMapController.selectedMarkerId != null,
      )) {
        _requestMarkerVisualSync();
      }
      unawaited(_renderCoordinator.updateRenderMode());
    }

    // Nearby list filtering may depend on camera center when precise user
    // location is unavailable. When the nearby quick filter is anchored to the
    // camera (no GPS fix), re-apply it so the visible markers track the
    // viewport instead of a stale center.
    if (_filterState.scope == KubusMapScope.nearMe &&
        _currentPosition == null) {
      _applyVisibleMarkers();
      _requestMarkerVisualSync();
    }
    _safeSetState(() {});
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
    if (_mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.nearby) {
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
    final base = _currentPosition ?? _cameraCenter;
    final visible = nearbyResults(
      artworks: _nearArtworks(
          _filterArtworks(allArtworks, basePosition: _currentPosition)),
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
    _mapUiStateCoordinator.openSurface(
      MapContextSurface.nearby,
      intent: MapSurfaceTransitionIntent.suspendCurrent,
    );
  }

  @visibleForTesting
  void debugCloseNearbyPanelForTest() =>
      _closeTemporarySurface(MapContextSurface.nearby);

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
  String? get debugSelectedMarkerIdForTest =>
      _kubusMapController.selectedMarkerId;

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
  bool get debugTutorialShownForTest =>
      _mapUiStateCoordinator.value.tutorial.show;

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

  Future<void> _handleMapTap(Object? point) async {
    await _markerInteractionController.handleMapClick(point);
  }

  late final KubusUserLocationAnimator _userLocationAnimator =
      KubusUserLocationAnimator(write: _writeUserLocation);

  /// "Center on me" intent. Explicit taps, passive acquisitions and camera
  /// ownership are arbitrated here, see [MapRecenterController].
  late final MapRecenterController _recenter = MapRecenterController(
    acquire: ({required bool requestPermission}) async =>
        await _getLocation(
          promptForPermission: requestPermission,
          moveCamera: false,
        ) ??
        const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.liveLocationUnavailable,
        ),
    isFollowing: () => _autoFollow,
    setFollowing: (value) {
      _kubusMapController.setAutoFollow(value);
      _safeSetState(() => _autoFollow = value);
    },
    moveCamera: (target) => unawaited(
      _animateMapTo(
        target,
        zoom: math.max(_lastZoom, 16),
        rotation: _autoFollow ? _direction : null,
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
        api: _walkingLocationApi,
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

  Future<void> _syncUserLocation() async {
    if (!mounted || !_styleInitialized) return;
    final media = MediaQuery.maybeOf(context);
    await _userLocationAnimator.update(
      _currentPosition,
      styleEpoch: _kubusMapController.styleEpoch,
      headingDegrees: _hasLiveLocationFix &&
              _currentPositionTimestampMs != null &&
              DateTime.now().millisecondsSinceEpoch -
                      _currentPositionTimestampMs! <
                  30000
          ? _direction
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
      accuracyMeters:
          _hasLiveLocationFix ? _currentPositionAccuracyMeters : null,
      headingDegrees:
          _hasLiveLocationFix ? _userLocationAnimator.headingDegrees : null,
    );
  }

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
                    destination: _walkingIntent!.destinationLabel,
                    close: _exitWalkingNavigationScreen))));
  }

  void _exitWalkingNavigationScreen() {
    final navigation = _walkingNavigationProvider;
    if (navigation != null) _endWalkingNavigation(navigation);
  }

  Widget _buildWalkingNavigationOverlay() {
    return KubusWalkingNavigationBinding(
      coordinator: _walkingCoordinator,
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
                    onResume: () => _resumeWalkingNavigation(navigation),
                    onRetry: () =>
                        unawaited(_retryWalkingNavigation(navigation)),
                    onAllowLocation: () =>
                        unawaited(_requestWalkingLocation(navigation)),
                    onOpenAppSettings: () =>
                        unawaited(_openWalkingAppSettings(navigation)),
                    onOpenLocationSettings: () =>
                        unawaited(_openWalkingLocationSettings(navigation)),
                    onUseExternalMaps: () =>
                        unawaited(_openExternalWalking(navigation)),
                    onViewDestination: () =>
                        _viewWalkingDestination(navigation),
                  ),
                )),
              ]),
        );
      },
    );
  }

  /// Both standalone and shell-owned walks hide the browse controls.
  bool get _isWalkingFocusedMode => _walkingIntent != null;

  WalkingNavigationMapCoordinator get _walkingCoordinator =>
      _walkingNavigationMapCoordinator ??= WalkingNavigationMapCoordinator(
        layersManager: () => _layersManager,
        isStyleReady: () => _styleInitialized,
        shouldFollow: () => _autoFollow,
        followCamera: (position) => _animateMapTo(
          position,
          zoom: math.max(_lastZoom, 18),
          rotation: _direction,
        ),
        fitRouteBounds: _fitWalkingRouteBounds,
      );

  /// The whole way at once, in what the destination, the panel, the menu and
  /// the map's buttons leave of the map.
  Future<void> _fitWalkingRouteBounds(WalkingRouteBounds bounds) async {
    if (!mounted) return;
    final size = _mapViewportSize() ?? MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context).top;
    final right = size.width - 90; // the map's own buttons
    await _mapCameraController.showBox(
      bounds.southWest,
      bounds.northEast,
      viewport: size,
      isometric: _isometricViewEnabled,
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
    unawaited(_animateMapTo(position, zoom: math.max(_lastZoom, 18)));
    WalkingNavigationDiagnostics.record('navigation_resumed');
  }

  void _endWalkingNavigation(WalkingNavigationProvider navigation) {
    if (!identical(navigation, _walkingNavigationProvider)) return;
    _releaseWalking();
    _yieldFollowToDeliberateCamera();
    _kubusMapController.dismissSelection();
    if (widget.walkingNavigationIntent != null && Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }
    setState(() {});
    unawaited(_applyIsometricCamera(enabled: _isometricViewEnabled));
  }

  Future<void> _requestWalkingLocation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = _walkingNavigationLease;
    if (lease == null) return;
    await navigation.retry(lease: lease);
    if (!_ownsLocationRequest(lease)) return;
    await _promptForLocationThenCenter(reason: 'walking_navigation_allow');
  }

  Future<void> _openWalkingAppSettings(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = _walkingNavigationLease;
    await _walkingLocationApi.openAppSettings();
    if (lease == null || !_ownsLocationRequest(lease)) return;
    await _requestWalkingLocation(navigation);
  }

  Future<void> _openWalkingLocationSettings(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = _walkingNavigationLease;
    await _walkingLocationApi.openLocationSettings();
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
    if (_hasLiveLocationFix) return;
    _walkingNavigationProvider?.reportLocationUnavailable(
      lease: _walkingNavigationLease,
    );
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
    unawaited(_animateMapTo(destination, zoom: math.max(_lastZoom, 17)));
  }

  Future<void> _retryWalkingNavigation(
    WalkingNavigationProvider navigation,
  ) async {
    final lease = _walkingNavigationLease;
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
        !_hasLiveLocationFix) {
      _reportWalkingLocationStartupOutcome(status);
    }
  }

  Future<void> _syncMapMarkers({required ThemeProvider themeProvider}) =>
      _markerSyncEngine.syncMarkers(themeProvider: themeProvider);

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
        buildingHeight: _buildingWidthPx,
        anchor: _selectedMarkerAnchorNotifier,
        cardLayout: _gangTipCardLayout,
        topClearance: MapOverlaySizing.topSafeInset(MediaQuery.of(context)) +
            _searchFieldFootPx,
      );

  /// The search field's foot under the safe area, its offset block and a gap.
  static const double _searchFieldFootPx = 72 + 8 + 8;

  double _buildingWidthPx() => MapMarkerStyleConfig.symbolSquareWidthPx(
        _lastZoom,
        institution: true,
        pitched: _renderCoordinator.cubeLayerVisible,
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
      anchorListenable: _selectedMarkerAnchorNotifier,
      contentKey: animationKey,
      onDismiss: _dismissSelectedMarker,
      underlay: marker == null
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
                    zoom: () => _lastZoom,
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
      markerExtent: marker == null ? null : () => _markerExtent(marker),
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
        final linkedSubjects = _linkedSubjectCoordinator.resolveCached(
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
            userLocation: _currentPosition,
            marker: selectedMarker,
            distance: _distanceCalculator,
          ),
          venueFactText: _venueFactTextForMarker(selectedMarker),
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
      final linkedSubjects = _linkedSubjectCoordinator.resolveCached(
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
        userLocation: _currentPosition,
        marker: pageMarker,
        distance: _distanceCalculator,
      );

      final pageBaseColor = _resolveArtMarkerColor(pageMarker, themeProvider);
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
                unawaited(_openStreetArtClaimsDialog(pageMarker));
              }
            : null,
        onEngagementChanged: _handleOverlayEngagementChanged,
      );

      void openDetails() {
        unawaited(
          _handleMarkerPrimaryAction(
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
        venueFactText: _venueFactTextForMarker(pageMarker),
        onClose: _dismissSelectedMarker,
        onOpenDetails: openDetails,
        nearbyCount: nearbyOthersCount(
          selected: pageMarker,
          artworks: _nearArtworks(_filterArtworks(
              context.read<ArtworkProvider>().artworks,
              basePosition: _currentPosition)),
          allArtworks: context.read<ArtworkProvider>().artworks,
          markers: _nearMarkers,
          programmeVenues: _nearVenues,
          filterState: _filterState,
          searchQuery: _mapSearchController.state.query,
          basePosition: _currentPosition ?? _cameraCenter,
        ),
        onNearby: () {
          _mapUiStateCoordinator.clearSuspendedSurface();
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
      sourceScreen: 'map_marker_claim',
    );
    if (!authenticated || !mounted || !accountStillCurrent()) {
      if (resumedIntent != null &&
          (!mounted || !accountStillCurrent() || !_isRouteVisible)) {
        unawaited(_pendingActionProvider?.discardOpenEntry(resumedIntent) ??
            Future<void>.value());
      }
      return;
    }
    // Another page came over the map meanwhile: the wallet is not asked over
    // it. The entry waits and is taken up when the map is seen again.
    if (resumedIntent != null && !_isRouteVisible) return;
    final signerReady = await ensureMarkerSignerReady(
      context,
      isAccountCurrent: accountStillCurrent,
      onRetry: resumedIntent == null
          ? null
          : () => unawaited(_resumeOpenMapEntry(retry: true)),
    );
    if (!signerReady) {
      if (resumedIntent != null) {
        if (!mounted || !accountStillCurrent() || !_isRouteVisible) {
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
    final activeSurface = _mapUiStateCoordinator.value.contextSurface;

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
                      listenable: _mapSearchController,
                      builder: (context, _) {
                        final state = _mapSearchController.state;
                        return MapSearchSheet(
                            results: state.results,
                            loading: state.isFetching,
                            onRetry: state.failed
                                ? () => _mapSearchController.retry(context)
                                : null,
                            location: _currentPosition,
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
                                  searchController: _mapSearchController,
                                  filters: _filterState,
                                  hasLocation: _currentPosition != null,
                                  onFiltersChanged: _handleFilterStateChanged)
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

    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
    if (fetched == null) {
      // Orphaned or unreachable event: present marker information through the
      // shared full-detail surface, never the legacy alert dialog.
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    navigator.push(
      MaterialPageRoute(builder: (_) => EventDetailScreen(eventId: fetched.id)),
    );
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

  Future<void> _openExhibitionFromMarker(
    ArtMarker marker,
    ExhibitionSummaryDto? exhibition,
    Artwork? artwork, {
    Exhibition? initialExhibition,
    required int requestId,
  }) async {
    final navigator = Navigator.of(context);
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
      // Missing/404 exhibition: keep the user on the shared marker-detail
      // surface instead of the obsolete popup.
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    await _openMarkerWithArrival(marker, () async {
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ExhibitionDetailScreen(
            exhibitionId: resolved.id,
            attendanceMarkerId: marker.id,
            initialExhibition: fetched,
          ),
        ),
      );
    });
  }

  Future<void> _openMarkerDetail(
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

    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;

    if (resolvedArtwork == null) {
      await _openMarkerInfoDetail(marker, requestId: requestId);
      return;
    }

    final artworkToOpen = resolvedArtwork;
    if (!mounted) return;
    await _openMarkerWithArrival(
      marker,
      () => openArtwork(
        context,
        artworkToOpen.id,
        source: 'map_marker',
        attendanceMarkerId: marker.id,
      ),
    );
  }

  Future<void> _openMarkerWithArrival(
    ArtMarker marker,
    FutureOr<void> Function() openDestination,
  ) =>
      KubusArrival.open(
        context: context,
        origin: _markerArrivalOrigin(),
        drawing: _markerArrivalDrawing(marker),
        openDestination: openDestination,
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

  /// Opens the shared generic marker-detail surface.
  ///
  /// Used whenever a marker has no canonical linked entity to open (missing
  /// subject id, orphaned reference, 404, or a failed fetch). Mobile pushes the
  /// full-detail page; the desktop screen docks the same content into its
  /// left-hand detail panel. The obsolete marker-info alert dialog is gone: a
  /// hydration failure must never bypass the marker card into a popup.
  Future<void> _openMarkerInfoDetail(
    ArtMarker marker, {
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
    int? requestId,
  }) async {
    if (!_isCurrentMarkerOpenRequest(marker, requestId)) return;
    final navigator = Navigator.of(context);
    final distanceText = KubusMarkerOverlayHelpers.resolveDistanceText(
      l10n: AppLocalizations.of(context)!,
      userLocation: _currentPosition,
      marker: marker,
      distance: _distanceCalculator,
    );

    if (!_mapUiStateCoordinator.openMarkerDetails()) return;
    try {
      final overlayExitMotion = KubusMapMotion.fromMediaQuery(
        animationTheme: context.animationTheme,
        mediaQuery: MediaQuery.of(context),
      ).overlayEnter;
      await KubusMapSurfaceTransitionHelpers.awaitOverlayExit(
        overlayExitMotion,
      );
      if (!mounted ||
          _mapUiStateCoordinator.value.contextSurface !=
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
          _mapUiStateCoordinator.value.contextSurface ==
              MapContextSurface.markerDetails) {
        _mapUiStateCoordinator.backFromMarkerDetails();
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
          unawaited(_handleMarkerPrimaryAction(notice.$1));
        });
  }

  Widget _buildSearchCard() {
    final active = _mapUiStateCoordinator.value.contextSurface ==
        MapContextSurface.filters;
    return MapSearchRow(
        controller: _mapSearchController,
        focus: _mapSearchFocusNode,
        filters: _filterState.activeFilterCount,
        filterKey: _tutorialFilterButtonKey,
        open: active,
        toggle: () {
          _mapSearchFocusNode.unfocus();
          _mapSearchController.dismissOverlay();
          if (active) {
            _closeTemporarySurface(MapContextSurface.filters);
          } else {
            _openTemporarySurface(MapContextSurface.filters);
          }
        });
  }

  Future<void> _handleSearchResultTap(KubusSearchResult result) async {
    _mapEngagement.searchResultSelected();
    _mapSearchController.commitSelection(result.label);
    FocusScope.of(context).unfocus();

    if (result.position != null) {
      _yieldFollowToDeliberateCamera();
      await _kubusMapController.animateTo(
        result.position!,
        zoom: math.max(_lastZoom, 16.0),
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
        _handleMarkerTap(marker);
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
      _artMarkers,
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
      _artMarkers = List<ArtMarker>.from(_artMarkers)..add(tempMarker);
    });
    _applyVisibleMarkers();

    return tempMarker;
  }

  Widget _buildFilterPanel() => MapOverlayBlocker(
      child: KubusOffsetBlock(
          child: LayoutBuilder(
              builder: (context, panel) => SingleChildScrollView(
                  primary: false,
                  child: ValueListenableBuilder<MapMarkerRead>(
                      valueListenable: _markerRead,
                      builder: (context, _, __) => KubusMapFilterContent(
                          state: _filterState,
                          onChanged: _handleFilterStateChanged,
                          room: panel.maxHeight,
                          resultCount: _saidResultCount,
                          loading: _filterLoading,
                          onRetry: _filterRequestFailed && !_filterLoading
                              ? () => unawaited(
                                  _loadMarkersForCurrentView(force: true))
                              : null,
                          onShow: () => _closeTemporarySurface(
                              MapContextSurface.filters)))))));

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

  Widget _buildDiscoveryCard(ThemeData theme, TaskProvider? taskProvider) {
    if (taskProvider == null) return const SizedBox.shrink();
    final activeProgress = taskProvider.getActiveTaskProgress();
    return KubusMapDiscoveryCardHelpers.build(
      activeProgress: activeProgress,
      expanded: _mapUiStateCoordinator.value.contextSurface ==
          MapContextSurface.discovery,
      onToggleExpanded: () {
        if (_mapUiStateCoordinator.value.contextSurface ==
            MapContextSurface.discovery) {
          _closeTemporarySurface(MapContextSurface.discovery);
        } else {
          _openTemporarySurface(MapContextSurface.discovery);
        }
        // The card keeps a constant-radius blur mounted and only animates its
        // size. On web the DOM backdrop region otherwise lags the size
        // animation (blur fades in/out late), so re-measure it across the
        // open/close. No-op off web.
        _scheduleDiscoveryBackdropSync();
      },
      buildTaskRow: _buildTaskProgressRow,
      titleStyle: KubusFamilyType.of(context).smallStrong,
      glassPadding: _mapUiStateCoordinator.value.contextSurface ==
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

  Widget _buildTaskProgressRow(TaskProgress progress) {
    return KubusMapTaskProgressRow.build(context: context, progress: progress);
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
                                controller: _kubusMapController,
                                layout: KubusMapPrimaryControlsLayout
                                    .mobileRightRail,
                                onCenterOnMe: () =>
                                    unawaited(_handleCenterOnMeTap()),
                                onCreateMarker: () =>
                                    unawaited(_handleCurrentLocationTap()),
                                centerOnMeActive: _autoFollow,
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
                                isometricViewActive: _isometricViewEnabled,
                                onToggleIsometricView: () {
                                  unawaited(
                                    _setIsometricViewEnabled(
                                        !_isometricViewEnabled),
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
      _safeSetState(() {});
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
              final base = _currentPosition ?? _cameraCenter;
              return _buildPassiveMapChrome(
                measurementKey: _nearbyPeekKey,
                isOccluded: (plan) => plan.nearbyOccluded,
                child: ValueListenableBuilder<MapMarkerRead>(
                    valueListenable: _markerRead,
                    builder: (context, markerRead, _) => KubusNearbyArtPanel(
                          controller: _nearbyArtController,
                          layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
                          artworks: _nearArtworks(artworks),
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
                          viewportScope: _filterState.scope ==
                              KubusMapScope.currentViewport,
                          radiusKm: _effectiveMarkerRadiusKm,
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

  String _markerQueryFiltersKey() {
    final query = _mapSearchController.state.query.trim().toLowerCase();
    return '${_filterState.queryFingerprint}|query=$query';
  }

  /// Applies the active quick filter / search / radius to the raw loaded marker
  /// set and pushes the resulting visible markers into the shared controller.
  ///
  /// The controller drives both the rendered marker icons and clustering, so
  /// filtering here is what actually changes the visible map (and therefore the
  /// clusters built from the filtered set).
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
    // Pin the selection and any temporary search-navigation markers so an
    // active quick filter can never hide the marker the user just asked for.
    final pinnedIds = forCrowdPager
        ? <String>{}
        : <String>{
            if (selectedId != null) selectedId,
            if (_directTargetMarkerId != null) _directTargetMarkerId!,
            for (final marker in _artMarkers)
              if (marker.id.startsWith(kSearchTemporaryMarkerPrefix)) marker.id,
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
        basePosition: _currentPosition,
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

    unawaited(_loadArtMarkers(force: true));
  }

  /// A read of a view, as the camera asks for it; the test map has no style.
  @visibleForTesting
  Future<void> debugReadViewForTest(GeoBounds bounds, LatLng centre) {
    debugVisibleBoundsForTest = bounds;
    // No map view in a test asks for the programme.
    _programmeReadHasSettled = true;
    return _loadArtMarkers(
        center: centre, bounds: bounds, force: true, zoomBucket: 13);
  }

  /// A read around the visitor standing at [here]. For tests.
  @visibleForTesting
  Future<void> debugReadNearForTest(LatLng here) {
    _currentPosition = here;
    return _loadArtMarkers(center: here, force: true);
  }

  /// Called when a moved view is asked for again. For tests.
  @visibleForTesting
  VoidCallback? debugOnAskedAgainForTest;

  /// A read that has to ask the map for its bounds first. For tests.
  @visibleForTesting
  Future<void> debugReadCurrentViewForTest() => _loadArtMarkers(force: true);

  @visibleForTesting
  List<String> get debugNearMarkerIdsForTest =>
      [for (final marker in _nearMarkers) marker.id];

  @visibleForTesting
  void debugSetFilterStateForTest(KubusMapFilterState next) {
    _safeSetState(() => _filterState = next);
    _applyVisibleMarkers();
  }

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

  List<Artwork> _filterArtworks(
    List<Artwork> artworks, {
    LatLng? basePosition,
  }) {
    return MapArtworkFiltering.filter(
      artworks: artworks,
      markers: _artMarkers,
      context: KubusMapFilterContext(
        state: _filterState,
        query: _mapSearchController.state.query,
        basePosition: basePosition,
      ),
    );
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
}

// (Marker clustering and icon pre-registration helpers moved to
// `lib/widgets/map/kubus_map_marker_rendering.dart`.)
