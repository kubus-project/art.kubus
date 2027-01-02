import 'dart:async';
import 'dart:convert' as convert;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../shared/map_spatial_framing.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../config/config.dart';
import '../../../services/account_identity.dart';
import '../map_view_mode_prefs.dart';
import '../../../models/art_marker.dart';
import '../../../utils/debouncer.dart';
import '../../../utils/map_tap_gating.dart';
import '../../../utils/map_touch_witness.dart';
import '../../../widgets/map_marker_style_config.dart';
import 'camera_arrival_tracker.dart';
import '../shared/map_marker_collision_config.dart';
import '../shared/map_screen_constants.dart';
import '../shared/map_marker_overlay_acknowledgement.dart';
import '../shared/map_marker_collision_utils.dart';
import '../shared/map_marker_entrance_tracker.dart';
import '../shared/map_marker_entry_schedule.dart';
import '../shared/map_marker_overlay_viewport_planner.dart';
import '../shared/map_cluster_activation.dart';
import '../map_layers_manager.dart';

@immutable
class KubusMapControllerIds {
  const KubusMapControllerIds({
    required this.layers,
  });

  final MapLayersIds layers;
}

@immutable
class KubusMarkerOverlayCompositionRequest {
  const KubusMarkerOverlayCompositionRequest({
    required this.selectionToken,
    required this.marker,
    required this.layoutSignature,
    required this.viewportSize,
    required this.markerAnchor,
    required this.cardSize,
    required this.safeInsets,
    required this.markerOffset,
    required this.topChromePx,
    required this.bottomChromePx,
    required this.finalLayoutIsValid,
    required this.cardIsFullyVisible,
    required this.cameraReserved,
    required this.cameraDuration,
    this.anchorPreference = MapMarkerOverlayAnchorPreference.above,
    this.markerRoomPx,
  });

  final int selectionToken;
  final ArtMarker marker;
  final String layoutSignature;
  final Size viewportSize;
  final Offset markerAnchor;
  final Size cardSize;
  final EdgeInsets safeInsets;
  final double markerOffset;
  final double topChromePx;
  final double bottomChromePx;
  final bool finalLayoutIsValid;

  /// The card lies fully inside the viewport, even if it could not be placed
  /// above the marker. See [kubusMarkerOverlayMayAcknowledge].
  final bool cardIsFullyVisible;
  final bool cameraReserved;
  final Duration cameraDuration;

  /// What the marker asks for between the safe area and its foot on a phone,
  /// when that is more than a cube under the search field.
  final double? markerRoomPx;
  final MapMarkerOverlayAnchorPreference anchorPreference;
}

@immutable
class KubusMapCameraState {
  const KubusMapCameraState({
    required this.center,
    required this.zoom,
    required this.bearing,
    required this.pitch,
  });

  final LatLng center;
  final double zoom;
  final double bearing;
  final double pitch;

  /// Whether [other] is a different camera beyond rounding noise.
  ///
  /// MapLibre also emits move events that leave the camera where it was (the
  /// canvas re-measuring itself when the map becomes visible again). Those are
  /// not gestures, so they must not dismiss the open marker card.
  bool differsFrom(KubusMapCameraState other) {
    const double centerEpsilonDeg = 1e-7;
    const double zoomEpsilon = 1e-4;
    const double angleEpsilonDeg = 1e-3;
    return (center.latitude - other.center.latitude).abs() > centerEpsilonDeg ||
        (center.longitude - other.center.longitude).abs() > centerEpsilonDeg ||
        (zoom - other.zoom).abs() > zoomEpsilon ||
        (bearing - other.bearing).abs() > angleEpsilonDeg ||
        (pitch - other.pitch).abs() > angleEpsilonDeg;
  }
}

@immutable
class KubusMarkerSelectionState {
  const KubusMarkerSelectionState({
    required this.selectionToken,
    required this.selectedMarkerId,
    required this.selectedMarker,
    required this.selectedAt,
    required this.stackedMarkers,
    required this.stackIndex,
  });

  final int selectionToken;
  final String? selectedMarkerId;
  final ArtMarker? selectedMarker;
  final DateTime? selectedAt;

  /// Markers considered "stacked" at the same coordinate (within tolerance).
  final List<ArtMarker> stackedMarkers;

  /// Index into [stackedMarkers] for [selectedMarker].
  final int stackIndex;

  bool get hasSelection =>
      selectedMarkerId != null && selectedMarkerId!.isNotEmpty;
}

@immutable
class KubusRenderedMarker {
  const KubusRenderedMarker({
    required this.marker,
    required this.position,
    required this.entryScale,
    required this.entryOpacity,
    required this.entrySerial,
    required this.sameCoordinateKey,
    required this.isSpiderfied,
  });

  final ArtMarker marker;
  final LatLng position;
  final double entryScale;
  final double entryOpacity;
  final int entrySerial;
  final String sameCoordinateKey;
  final bool isSpiderfied;
}

@immutable
class KubusMapTapConfig {
  const KubusMapTapConfig({
    this.sameCoordinateMeters = 0.75,
    this.tapTolerancePx = 6.0,
    this.clusterIdPrefix = 'cluster:',
    this.sameLocationClusterIdPrefix = 'cluster_same:',
    this.clusterTapZoomDelta = 1.5,
    this.clusterTapMaxZoom = 18.0,
    this.clusterGridLevelForZoom,
    this.spiderfyAutoExpandZoom =
        MapMarkerCollisionConfig.spiderfyAutoExpandZoom,
  });

  /// Distance threshold for considering two markers as "stacked".
  final double sameCoordinateMeters;

  /// Tap query rect size (radius).
  final double tapTolerancePx;

  /// Prefix used by web feature-tap events for clusters.
  final String clusterIdPrefix;

  /// Prefix used by web feature-tap events for same-location clusters.
  final String sameLocationClusterIdPrefix;

  /// How much to zoom in when tapping a cluster.
  final double clusterTapZoomDelta;

  /// Upper bound for cluster-tap zoom.
  final double clusterTapMaxZoom;

  /// The renderer's grid-level resolver, used to open a cluster at the first
  /// zoom where its children actually separate.
  final int Function(double zoom)? clusterGridLevelForZoom;

  /// Zoom threshold where stacked same-location marker selections auto-spiderfy.
  final double spiderfyAutoExpandZoom;
}

/// Shared controller for MapLibre-based map screens.
///
/// Responsibilities (shared between mobile + desktop):
/// - attach/detach MapLibre controller + feature listeners
/// - style epoch handling + MapLayersManager initialization
/// - marker selection + stacked marker logic
/// - camera state tracking + auto-follow cancellation on user pan
/// - marker overlay anchor refresh (screen-space anchor)
///
/// Non-responsibilities:
/// - marker fetching/networking
/// - UI composition/layout
/// - provider initialization
///
/// The screen remains responsible for:
/// - calling [setMarkers] when the marker list changes
/// - calling [setMarkerTypeVisibility] when filter toggles change
/// - wiring [handleCameraMove]/[handleCameraIdle]/[handleMapClick] into the map widget
/// - reacting to selection changes (open/close overlays, side panels)
class KubusMapController {
  KubusMapController({
    required this.ids,
    required this.debugTracing,
    required this.tapConfig,
    required Distance distance,
    this.supportsPendingMarker = false,
    this.dismissSelectionOnUserGesture = true,
    this.clusterTopologyZoomFor,
    this.viewPixelRatio,
    this.viewportHeight,
    Set<String>? managedLayerIdsOut,
    Set<String>? managedSourceIdsOut,
    Set<String>? registeredMapImagesOut,
    this.onSelectionChanged,
    this.onAutoFollowChanged,
    this.onBackgroundTap,
    this.onUserMarkerInteraction,
    this.onRequestMarkerLayerStyleUpdate,
    this.onRequestMarkerDataSync,
    this.onMarkerOverlayAcknowledged,
  })  : _distance = distance,
        managedLayerIds = managedLayerIdsOut ?? <String>{},
        managedSourceIds = managedSourceIdsOut ?? <String>{},
        registeredMapImages = registeredMapImagesOut ?? <String>{} {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  final KubusMapControllerIds ids;
  final bool debugTracing;
  final KubusMapTapConfig tapConfig;
  final bool supportsPendingMarker;

  /// Whether a user pan/zoom gesture should close an active marker selection.
  ///
  /// Desktop uses this to avoid confusing anchored overlays while panning.
  /// Mobile keeps the selection open and just re-anchors it.
  final bool dismissSelectionOnUserGesture;

  /// The zoom the rendered marker grouping was built at for a camera zoom
  /// (the screen's `KubusMarkerRegroupGate.topologyZoomFor`, which lags a
  /// zoom-out). Cluster taps must resolve their feature id at this zoom: the id
  /// carries the grid level it was rendered with. Null means the camera zoom.
  final double Function(double cameraZoom)? clusterTopologyZoomFor;
  final double Function()? viewPixelRatio;

  /// The map's height on screen in logical pixels, null before its first
  /// layout. A target can only be put beside the middle when it is known.
  final double? Function()? viewportHeight;

  // MapLibre keeps registered images for the controller lifetime. Freeze the
  // density so moving a window to another display cannot resize existing pins.
  late final double symbolRasterPixelRatio =
      MapMarkerStyleConfig.markerIconRasterPixelRatio(
    viewPixelRatio?.call() ?? 1,
    web: kIsWeb,
  );

  /// Android's native MapLibre projection reports physical pixels. Web and
  /// iOS already use logical units. Apply this once for the card and detail.
  static Offset overlayPoint(
    Offset point, {
    required double devicePixelRatio,
    required TargetPlatform platform,
    required bool web,
  }) =>
      !web && platform == TargetPlatform.android && devicePixelRatio > 0
          ? point / devicePixelRatio
          : point;

  final Distance _distance;

  /// Called when selection changes (including dismissal).
  final ValueChanged<KubusMarkerSelectionState>? onSelectionChanged;

  /// Called when auto-follow changes due to a user gesture.
  final ValueChanged<bool>? onAutoFollowChanged;

  /// Called when the user taps/clicks on the map background (no marker hit).
  ///
  /// Screens can use this to close side panels / overlays that are not owned
  /// by this controller.
  final VoidCallback? onBackgroundTap;

  /// Called when the *user* tapped a marker, cluster or same-location group on
  /// the map: the web feature-tap path and the native hit-test path. Never
  /// called for programmatic selection (deep-link targets, search) or for a
  /// click that web suppresses because its feature tap already handled it, so
  /// it is a deliberate-interaction signal and cannot double-count.
  final VoidCallback? onUserMarkerInteraction;

  /// Called when pressed/hover/selection changes and the screen should restyle marker layers.
  final VoidCallback? onRequestMarkerLayerStyleUpdate;

  /// Called when marker feature payload should be rebuilt (spiderfy or
  /// viewport entry animation state changed).
  final VoidCallback? onRequestMarkerDataSync;

  /// Called once a selected marker's overlay has reached its final placement.
  final void Function(String markerId, int selectionToken)?
      onMarkerOverlayAcknowledged;

  ml.MapLibreMapController? _mapController;
  MapLayersManager? _layersManager;

  ml.MapLibreMapController? get mapController => _mapController;
  MapLayersManager? get layersManager => _layersManager;

  bool _styleInitialized = false;
  bool _styleInitializationInProgress = false;
  int _styleEpoch = 0;

  /// Exposed so screens can keep their existing guards while the refactor is incremental.
  ///
  /// Screens may pass their own sets to the constructor to keep existing debug
  /// overlays / guards in sync with the manager.
  final Set<String> managedLayerIds;
  final Set<String> managedSourceIds;
  final Set<String> registeredMapImages;

  bool _hitboxLayerReady = false;
  int _hitboxLayerEpoch = -1;

  // Feature listener bookkeeping.
  ml.MapLibreMapController? _featureTapBoundController;
  ml.MapLibreMapController? _featureHoverBoundController;
  DateTime? _lastFeatureTapAt;
  math.Point<double>? _lastFeatureTapPoint;

  /// Timestamp of the most recent web feature-tap event.
  ///
  /// Used by screens to ignore a subsequent `onMapClick` that MapLibre may fire
  /// for the same user action (common on web when interactive layers are hit).
  DateTime? get lastFeatureTapAt => _lastFeatureTapAt;

  /// Screen-space point of the most recent web feature-tap event.
  math.Point<double>? get lastFeatureTapPoint => _lastFeatureTapPoint;

  // Camera state.
  KubusMapCameraState _camera = KubusMapCameraState(
    center: const LatLng(46.056946, 14.505751),
    zoom: 16.0,
    bearing: MapViewModePrefs.initialBearing,
    pitch: MapViewModePrefs.initialPitch,
  );

  bool _programmaticCameraMove = false;
  bool _hasCameraFrame = false;
  bool _cameraIsMoving = false;

  static const Duration _hoverUpdateThrottle = Duration(milliseconds: 16);
  static const double _hoverMovementEpsilonPx = 1.0;

  bool get programmaticCameraMove => _programmaticCameraMove;

  final KubusCameraArrivalTracker _arrival = KubusCameraArrivalTracker();

  /// Completes once the camera is idle at [target] and [zoom]. See
  /// [KubusCameraArrivalTracker]: issuing a camera animation is not arrival.
  Future<void> awaitCameraArrival(LatLng target, double zoom) {
    return _arrival.wait(
      center: _camera.center,
      currentZoom: _camera.zoom,
      settled: _hasCameraFrame && !_cameraIsMoving,
      target: target,
      zoom: zoom,
    );
  }

  /// Screens that still own some camera animations can keep gesture detection
  /// consistent by syncing their programmatic-move flag into this controller.
  void setProgrammaticCameraMove(bool value) {
    _programmaticCameraMove = value;
  }

  bool _autoFollow = true;

  // A selection waiting for its marker to load (see selectMarkerWhenLoaded).
  ArtMarker? Function(List<ArtMarker> markers)? _pendingSelectionResolver;
  DateTime? _pendingSelectionDeadline;

  // Marker data.
  List<ArtMarker> _markers = const <ArtMarker>[];
  Map<ArtMarkerType, bool> _markerTypeVisibility =
      const <ArtMarkerType, bool>{};

  // Selection / interaction.
  int _markerSelectionToken = 0;
  String? _selectedMarkerId;
  ArtMarker? _selectedMarkerData;
  List<ArtMarker> _selectedMarkerStack = const <ArtMarker>[];
  int _selectedMarkerStackIndex = 0;
  DateTime? _selectedMarkerAt;

  String? _hoveredMarkerId;
  String? _pendingHoverMarkerId;
  int _lastHoverUpdateMs = 0;
  math.Point<double>? _lastHoverPoint;
  Timer? _hoverUpdateTimer;

  final ValueNotifier<double> bearingDegrees =
      ValueNotifier<double>(MapViewModePrefs.initialBearing);

  /// Screen-space anchor for the selected marker. Used by both mobile and desktop overlays.
  /// The camera's zoom, for the zoom buttons.
  final ValueNotifier<double> zoomLevel = ValueNotifier<double>(16.0);

  /// The zoom limits the map view itself enforces; [ArtMapView] writes them, the
  /// zoom buttons of phone and desktop read them.
  final ValueNotifier<({double min, double max})> zoomLimits = ValueNotifier((
    min: MapSpatialFraming.flatMinZoom,
    max: MapSpatialFraming.maxZoom,
  ));

  final ValueNotifier<Offset?> selectedMarkerAnchor =
      ValueNotifier<Offset?>(null);

  final Debouncer _overlayAnchorDebouncer = Debouncer();
  final Debouncer _viewportVisibilityDebouncer = Debouncer();
  Timer? _viewportInitRetryTimer;
  int _viewportInitAttemptCount = 0;

  Timer? _entryAnimationTicker;
  Timer? _entryAnimationSyncTimer;
  Timer? _spiderfyMotionTicker;
  bool _viewportStateInitialized = false;
  Set<String> _visibleMarkerIds = <String>{};
  Set<String>? _streetImageVisibleMarkerIds;
  final KubusMarkerEntranceTracker _markerEntranceTracker =
      KubusMarkerEntranceTracker();
  final Map<String, _MarkerEntryAnimationState> _entryAnimationByMarkerId =
      <String, _MarkerEntryAnimationState>{};

  String? _expandedCoordinateKey;
  List<String>? _selectedCrowdPagerMemberIds;
  String _accountKeyAtLastChange = AccountIdentity.accountKey;
  Map<String, List<String>> _renderedCrowdStackMemberIdsByFeatureId =
      const <String, List<String>>{};
  final Map<String, LatLng> _spiderfiedPositionByMarkerId = <String, LatLng>{};
  KubusSpiderfyPositionTransition? _spiderfyPositionTransition;
  int _spiderfyLayoutGeneration = 0;
  bool _reduceMotion = false;
  int _entrySerialCounter = 0;
  int _lastEntryAnimationSyncMs = 0;
  int _debugFeatureTapCount = 0;
  int _debugFeatureHoverCount = 0;
  int _debugMarkerDataSyncCount = 0;
  int _debugQueuedMarkerDataSyncCount = 0;

  int _markerOverlayLayoutRevision = 0;
  String? _markerOverlayLayoutSignature;
  int? _lastCorrectedMarkerOverlayLayoutRevision;
  int? _markerCompositionInFlightToken;
  int? _awaitingFinalMarkerLayoutToken;

  KubusMapCameraState get camera => _camera;
  bool get autoFollow => _autoFollow;
  bool get cameraIsMoving => _cameraIsMoving;

  /// Whether at least one real camera frame has been received. Until then
  /// [camera] is only the constructor default, not where the map is.
  bool get hasCameraFrame => _hasCameraFrame;

  bool get styleInitialized => _styleInitialized;
  bool get styleInitializationInProgress => _styleInitializationInProgress;
  int get styleEpoch => _styleEpoch;

  /// Whether markers of [type] are currently shown (the content-layer toggles).
  bool isMarkerTypeVisible(ArtMarkerType type) =>
      _markerTypeVisibility[type] ?? true;

  String? get selectedMarkerId => _selectedMarkerId;
  ArtMarker? get selectedMarkerData => _selectedMarkerData;
  List<ArtMarker> get selectedMarkerStack => _selectedMarkerStack;
  int get selectedMarkerStackIndex => _selectedMarkerStackIndex;
  bool get hasCrowdPager => _selectedCrowdPagerMemberIds != null;
  List<ArtMarker> get selectedCrowdPagerRecords =>
      _selectedCrowdPagerMemberIds == null
          ? const <ArtMarker>[]
          : _selectedMarkerStack;
  DateTime? get selectedMarkerAt => _selectedMarkerAt;
  String? get expandedCoordinateKey => _expandedCoordinateKey;

  /// Ids of the markers currently inside the viewport (maintained by the
  /// viewport visibility refresh). Close-level covers are chosen from these.
  Set<String> get visibleMarkerIds => _visibleMarkerIds;

  /// Null until MapLibre has returned a measured viewport. Street-size images
  /// use this set instead of the animation's initial all-marker visibility.
  Set<String>? get streetImageVisibleMarkerIds => _streetImageVisibleMarkerIds;

  /// Remembers current crowd stacks for renderers whose tap payload omits the
  /// member-id array (native MapLibre can do this for feature properties).
  void setRenderedCrowdStackMemberIds(
    Map<String, List<String>> memberIdsByFeatureId,
  ) {
    _renderedCrowdStackMemberIdsByFeatureId = Map.unmodifiable(
      <String, List<String>>{
        for (final entry in memberIdsByFeatureId.entries)
          if (entry.key.startsWith('${tapConfig.clusterIdPrefix}crowd:') &&
              entry.value.isNotEmpty)
            entry.key: List<String>.unmodifiable(entry.value),
      },
    );
  }

  bool get hasExpandedSameLocation => _expandedCoordinateKey != null;
  bool get reduceMotion => _reduceMotion;
  int get markerOverlayLayoutRevision => _markerOverlayLayoutRevision;

  void resetMarkerOverlayComposition() {
    _markerOverlayLayoutRevision += 1;
    _markerOverlayLayoutSignature = null;
    _lastCorrectedMarkerOverlayLayoutRevision = null;
    _markerCompositionInFlightToken = null;
    _awaitingFinalMarkerLayoutToken = null;
  }

  /// Owns the one-shot camera correction for an anchored marker overlay.
  /// Screens provide measured Flutter geometry only; selection, camera motion,
  /// revision tracking, and target acknowledgement stay shared here.
  void handleMarkerOverlayComposition(
    KubusMarkerOverlayCompositionRequest request,
  ) {
    if (!_styleInitialized || _styleInitializationInProgress) return;
    if (request.selectionToken != _markerSelectionToken ||
        request.marker.id != _selectedMarkerId) {
      return;
    }

    if (_markerOverlayLayoutSignature != request.layoutSignature) {
      _markerOverlayLayoutSignature = request.layoutSignature;
      _markerOverlayLayoutRevision += 1;
      _lastCorrectedMarkerOverlayLayoutRevision = null;
      _markerCompositionInFlightToken = null;
      _awaitingFinalMarkerLayoutToken = null;
    }

    // Called only from settled states: the camera is at rest and the one-shot
    // composition correction was applied or is not possible.
    void acknowledge() {
      if (!kubusMarkerOverlayMayAcknowledge(
        finalLayoutIsValid: request.finalLayoutIsValid,
        cardIsFullyVisible: request.cardIsFullyVisible,
        compositionSettled: true,
      )) {
        return;
      }
      onMarkerOverlayAcknowledged?.call(
          request.marker.id, request.selectionToken);
    }

    if (request.cameraReserved) {
      acknowledge();
      return;
    }

    final selectionToken = request.selectionToken;
    final compositionIsOurs = _markerCompositionInFlightToken == selectionToken;
    if ((_programmaticCameraMove || _cameraIsMoving) && !compositionIsOurs) {
      return;
    }
    // The overlay is presented as soon as its card is on screen at a settled
    // camera. The composition correction below only polishes the placement, and
    // waiting for it would make readiness depend on one more layout pass that a
    // correction which moves nothing (or an anchor that ends where it was
    // mid-move) never produces. Acknowledging is idempotent.
    acknowledge();
    if (compositionIsOurs) return;

    if (_awaitingFinalMarkerLayoutToken == selectionToken) {
      _awaitingFinalMarkerLayoutToken = null;
      acknowledge();
      return;
    }

    final plan = planSelectedMarkerOverlayViewport(
      viewportSize: request.viewportSize,
      markerAnchor: request.markerAnchor,
      cardSize: request.cardSize,
      safeInsets: request.safeInsets,
      markerOffset: request.markerOffset,
      topChromePx: request.topChromePx,
      bottomChromePx: request.bottomChromePx,
      markerRoomPx: request.markerRoomPx,
      maxNudgePx: math.max(120.0, request.viewportSize.height * 0.75),
      verticalComposition: MapMarkerOverlayVerticalComposition.lowerThird,
      anchorPreference: request.anchorPreference,
      layoutRevision: _markerOverlayLayoutRevision,
      expectedLayoutRevision: _markerOverlayLayoutRevision,
      lastCorrectedLayoutRevision: _lastCorrectedMarkerOverlayLayoutRevision,
    );
    if (!plan.canApplyCorrection) {
      acknowledge();
      return;
    }

    _lastCorrectedMarkerOverlayLayoutRevision = _markerOverlayLayoutRevision;
    _markerCompositionInFlightToken = selectionToken;
    unawaited(() async {
      var succeeded = false;
      try {
        await animateTo(
          request.marker.position,
          zoom: _camera.zoom,
          rotation: _camera.bearing,
          tilt: _camera.pitch,
          duration: request.cameraDuration,
          // The shift is counted from the middle of the screen.
          compositionYOffsetPx: request.markerAnchor.dy +
              plan.compositionYOffsetPx -
              request.viewportSize.height / 2,
          viewportHeight: request.viewportSize.height,
        );
        succeeded = true;
      } catch (_) {
        // A style/controller transition can invalidate a queued projection.
      }
      if (selectionToken != _markerSelectionToken) return;
      _markerCompositionInFlightToken = null;
      if (succeeded) {
        _awaitingFinalMarkerLayoutToken = selectionToken;
      } else {
        _lastCorrectedMarkerOverlayLayoutRevision = null;
      }
      queueOverlayAnchorRefresh(force: true);
    }());
  }

  String? get hoveredMarkerId => _hoveredMarkerId;
  String? get pressedMarkerId => null;

  Map<String, Object?> get debugResourceSnapshot {
    final layersStats = _layersManager?.stats;
    return <String, Object?>{
      'styleEpoch': _styleEpoch,
      'styleInitialized': _styleInitialized,
      'styleInitializationInProgress': _styleInitializationInProgress,
      'managedLayerCount': managedLayerIds.length,
      'managedSourceCount': managedSourceIds.length,
      'registeredImageCount': registeredMapImages.length,
      'activeTimers': <String, bool>{
        'viewportInitRetry': _viewportInitRetryTimer?.isActive ?? false,
        'entryAnimationTicker': _entryAnimationTicker?.isActive ?? false,
        'entryAnimationSync': _entryAnimationSyncTimer?.isActive ?? false,
        'spiderfyMotion': _spiderfyMotionTicker?.isActive ?? false,
      },
      'markerState': <String, Object?>{
        'totalMarkers': _markers.length,
        'visibleMarkerIds': _visibleMarkerIds.length,
        'entryAnimations': _entryAnimationByMarkerId.length,
        'knownMarkerIds': _markerEntranceTracker.knownCount,
        'pendingTrueEntrances': _markerEntranceTracker.pendingTrueEntranceCount,
        'spiderfiedMarkers': _spiderfiedPositionByMarkerId.length,
        'expandedCoordinateKey': _expandedCoordinateKey,
        'spiderfyMotionActive': _spiderfyPositionTransition != null,
      },
      'interactionCounts': <String, int>{
        'featureTaps': _debugFeatureTapCount,
        'featureHovers': _debugFeatureHoverCount,
        'markerDataSyncs': _debugMarkerDataSyncCount,
        'queuedMarkerDataSyncs': _debugQueuedMarkerDataSyncCount,
      },
      'layers': layersStats == null
          ? null
          : <String, int>{
              'addSourceCalls': layersStats.addSourceCalls,
              'addLayerCalls': layersStats.addLayerCalls,
              'removeLayerCalls': layersStats.removeLayerCalls,
              'removeSourceCalls': layersStats.removeSourceCalls,
              'sourceUpdateCalls': layersStats.sourceUpdateCalls,
              'sourceUpdateSkips': layersStats.sourceUpdateSkips,
              'layerPropertiesCalls': layersStats.layerPropertiesCalls,
              'visibilityCalls': layersStats.visibilityCalls,
              'modeToggles': layersStats.modeToggles,
            },
    };
  }

  KubusMarkerSelectionState get selectionState => KubusMarkerSelectionState(
        selectionToken: _markerSelectionToken,
        selectedMarkerId: _selectedMarkerId,
        selectedMarker: _selectedMarkerData,
        selectedAt: _selectedMarkerAt,
        stackedMarkers: _selectedMarkerStack,
        stackIndex: _selectedMarkerStackIndex,
      );

  void setAutoFollow(bool enabled) {
    if (_autoFollow == enabled) return;
    _autoFollow = enabled;
    onAutoFollowChanged?.call(_autoFollow);
  }

  /// Applies the platform accessibility motion preference to map interactions.
  ///
  /// If motion is disabled during an active expansion or collapse, the
  /// transition settles immediately into its intended final state.
  void setReduceMotion(bool reduceMotion) {
    if (_reduceMotion == reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (reduceMotion) {
      if (_spiderfyPositionTransition != null) {
        _completeSpiderfyMotion(requestSync: true);
      }
      _entryAnimationTicker?.cancel();
      _entryAnimationTicker = null;
      _entryAnimationSyncTimer?.cancel();
      _entryAnimationSyncTimer = null;
      _entryAnimationByMarkerId.clear();
      _requestMarkerDataSync(force: true);
    }
  }

  /// Selects the marker [resolve] finds, now if it is loaded, otherwise as soon
  /// as a marker list that contains it arrives, for up to [timeout].
  ///
  /// A nearby row whose marker is outside the loaded set uses this: the camera
  /// moves to the artwork and the card opens once its marker loads. A user
  /// gesture on the map cancels the wait.
  void selectMarkerWhenLoaded(
    ArtMarker? Function(List<ArtMarker> markers) resolve, {
    Duration timeout = const Duration(seconds: 8),
  }) {
    final immediate = resolve(_markers);
    if (immediate != null) {
      _pendingSelectionResolver = null;
      _pendingSelectionDeadline = null;
      selectMarker(immediate);
      return;
    }
    _pendingSelectionResolver = resolve;
    _pendingSelectionDeadline = DateTime.now().add(timeout);
  }

  void _resolvePendingSelection() {
    final resolve = _pendingSelectionResolver;
    if (resolve == null) return;
    final deadline = _pendingSelectionDeadline;
    if (deadline == null || DateTime.now().isAfter(deadline)) {
      _pendingSelectionResolver = null;
      _pendingSelectionDeadline = null;
      return;
    }
    final marker = resolve(_markers);
    if (marker == null) return;
    _pendingSelectionResolver = null;
    _pendingSelectionDeadline = null;
    // setMarkers runs inside the screen's data refresh, which can be in the
    // middle of a build; select once that work has returned.
    scheduleMicrotask(() => selectMarker(marker));
  }

  bool hasPaintedMarker(String id) => _findMarkerById(id) != null;

  /// Offscreen neighbours are already loaded when a pan starts. Keep
  /// the active selection and leave the visible frame alone on a cache hit.
  bool updatePaintMargin(
    List<ArtMarker> markers, {
    List<ArtMarker>? crowdPagerCandidates,
  }) {
    final candidateIds =
        (crowdPagerCandidates ?? markers).map((marker) => marker.id).toSet();
    final pagerCandidatesChanged = _selectedCrowdPagerMemberIds?.any(
          (id) => !candidateIds.contains(id),
        ) ??
        false;
    if (markers.length == _markers.length &&
        markers.every((m) => _paintIds.contains(m.id)) &&
        !pagerCandidatesChanged) {
      return false;
    }
    setMarkers(
      markers,
      preloaded: true,
      crowdPagerCandidates: crowdPagerCandidates,
    );
    return true;
  }

  Set<String> _paintIds = const {};

  void setMarkers(
    List<ArtMarker> markers, {
    bool preloaded = false,
    List<ArtMarker>? crowdPagerCandidates,
    Set<String> removedCrowdPagerMemberIds = const <String>{},
  }) {
    final incomingIds = markers.map((marker) => marker.id).toSet();
    _paintIds = incomingIds;
    _markerEntranceTracker.observeIncoming(
      incomingIds,
      viewportInitialized: !preloaded && _viewportStateInitialized,
    );
    _markers = markers;
    _resolvePendingSelection();
    _pruneSpiderfyStateIfNeeded();

    // Keep selection data fresh when marker instances are replaced during
    // polling/refresh.
    _refreshSelectionFromLatestMarkers(
      crowdPagerCandidates: crowdPagerCandidates,
      removedCrowdPagerMemberIds: removedCrowdPagerMemberIds,
    );
    _primeInitialViewportVisibilityIfNeeded();
    _queueViewportVisibilityRefresh(force: true);
  }

  void _refreshSelectionFromLatestMarkers({
    List<ArtMarker>? crowdPagerCandidates,
    Set<String> removedCrowdPagerMemberIds = const <String>{},
  }) {
    final selectedId = _selectedMarkerId;
    if (selectedId == null || selectedId.isEmpty) return;

    final retainedMemberIds = _selectedCrowdPagerMemberIds;
    if (retainedMemberIds != null) {
      final nextStack = _retainCrowdPagerRecords(
        retainedMemberIds,
        crowdPagerCandidates ?? _markers,
        removedMemberIds: removedCrowdPagerMemberIds,
      );
      if (nextStack.isEmpty) {
        dismissSelection();
        return;
      }
      final selectedIndex = nextStack.indexWhere((m) => m.id == selectedId);
      final resolvedIndex = selectedIndex >= 0
          ? selectedIndex
          : _selectedMarkerStackIndex.clamp(0, nextStack.length - 1).toInt();
      final latest = nextStack[resolvedIndex];
      final dataChanged = !identical(_selectedMarkerData, latest);
      final stackChanged = nextStack.length != _selectedMarkerStack.length ||
          !_listsEqualById(_selectedMarkerStack, nextStack);
      final indexChanged = resolvedIndex != _selectedMarkerStackIndex;

      _selectedMarkerData = latest;
      _selectedMarkerId = latest.id;
      _selectedMarkerStack = nextStack;
      _selectedMarkerStackIndex = resolvedIndex;
      _selectedCrowdPagerMemberIds = nextStack.length > 1
          ? List<String>.unmodifiable(nextStack.map((marker) => marker.id))
          : null;

      if (dataChanged || stackChanged || indexChanged) {
        onSelectionChanged?.call(selectionState);
        queueOverlayAnchorRefresh(force: true);
        _maybeAutoExpandSelectedSameLocation();
      }
      return;
    }

    final latest = _findMarkerById(selectedId);
    if (latest == null) {
      // Selected marker no longer exists.
      dismissSelection();
      return;
    }

    final nextStack = _orderStackByPreviousSelection(
      _computeMarkerStack(latest, pinSelectedFirst: false),
    );
    final nextIndex = nextStack.indexWhere((m) => m.id == latest.id);
    final resolvedIndex = nextIndex >= 0 ? nextIndex : 0;

    final dataChanged = !identical(_selectedMarkerData, latest);
    final stackChanged = nextStack.length != _selectedMarkerStack.length ||
        !_listsEqualById(_selectedMarkerStack, nextStack);
    final indexChanged = resolvedIndex != _selectedMarkerStackIndex;

    _selectedMarkerData = latest;
    _selectedMarkerStack = nextStack;
    _selectedMarkerStackIndex = resolvedIndex;

    if (dataChanged || stackChanged || indexChanged) {
      onSelectionChanged?.call(selectionState);
      queueOverlayAnchorRefresh(force: true);
      _maybeAutoExpandSelectedSameLocation();
    }
  }

  List<ArtMarker> _retainCrowdPagerRecords(
    List<String> memberIds,
    List<ArtMarker> candidates, {
    Set<String> removedMemberIds = const <String>{},
  }) {
    final eligibleById = <String, ArtMarker>{
      for (final marker in candidates) marker.id: marker,
    };
    return List<ArtMarker>.unmodifiable(<ArtMarker>[
      for (final id in memberIds)
        if (!removedMemberIds.contains(id) && eligibleById[id] != null)
          eligibleById[id]!,
    ]);
  }

  void _handleAccountIdentityChanged() {
    final nextAccountKey = AccountIdentity.accountKey;
    if (nextAccountKey == _accountKeyAtLastChange) return;
    _accountKeyAtLastChange = nextAccountKey;
    dismissSelection();
    _renderedCrowdStackMemberIdsByFeatureId = const <String, List<String>>{};
  }

  static bool _listsEqualById(List<ArtMarker> a, List<ArtMarker> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  List<ArtMarker> _orderStackByPreviousSelection(List<ArtMarker> stack) {
    if (stack.length <= 1) return stack;
    if (_selectedMarkerStack.isEmpty) return stack;

    final previousOrder = <String, int>{
      for (var i = 0; i < _selectedMarkerStack.length; i++)
        _selectedMarkerStack[i].id: i,
    };

    final ordered = List<ArtMarker>.of(stack)
      ..sort((a, b) {
        final aIndex = previousOrder[a.id];
        final bIndex = previousOrder[b.id];
        if (aIndex != null && bIndex != null) {
          return aIndex.compareTo(bIndex);
        }
        if (aIndex != null) return -1;
        if (bIndex != null) return 1;
        return a.id.compareTo(b.id);
      });
    return ordered;
  }

  void setMarkerTypeVisibility(Map<ArtMarkerType, bool> visibility) {
    _markerTypeVisibility = visibility;
    _pruneSpiderfyStateIfNeeded();
    _primeInitialViewportVisibilityIfNeeded();
    _queueViewportVisibilityRefresh(force: true);
  }

  void attachMapController(ml.MapLibreMapController controller) {
    // Idempotent attach.
    if (_mapController == controller) return;

    // Detach any existing controller first.
    detachMapController();

    _mapController = controller;
    // The first platform frame often just repeats the opening camera.
    // Compare against that camera, so a late fix still owns follow unless
    // the visitor actually moved the map.
    final initial = controller.cameraPosition;
    if (initial != null) {
      _camera = KubusMapCameraState(
        center: LatLng(initial.target.latitude, initial.target.longitude),
        zoom: initial.zoom,
        bearing: initial.bearing,
        pitch: initial.tilt,
      );
      zoomLevel.value = initial.zoom;
    }

    _layersManager = MapLayersManager(
      controller: MapLibreLayersController(controller),
      ids: ids.layers,
      debugTracing: debugTracing,
      managedLayerIdsOut: managedLayerIds,
      managedSourceIdsOut: managedSourceIds,
      registeredMapImagesOut: registeredMapImages,
      symbolRasterPixelRatio: symbolRasterPixelRatio,
    );

    _bindFeatureTapController(controller);

    _styleInitialized = false;
    _styleInitializationInProgress = false;
    _hitboxLayerReady = false;
    _hitboxLayerEpoch = -1;
    _styleEpoch += 1;

    registeredMapImages.clear();
    managedLayerIds.clear();
    managedSourceIds.clear();
  }

  void detachMapController() {
    // No idle will come from a map that is gone.
    _arrival.release();
    final controller = _mapController;
    if (controller == null) return;

    try {
      controller.onFeatureTapped.remove(_handleMapFeatureTapped);
      controller.onFeatureHover.remove(_handleMapFeatureHover);
    } catch (_) {
      // Best-effort.
    }

    if (_featureTapBoundController == controller) {
      _featureTapBoundController = null;
    }
    if (_featureHoverBoundController == controller) {
      _featureHoverBoundController = null;
    }

    _mapController = null;
    _layersManager = null;

    _styleInitialized = false;
    _styleInitializationInProgress = false;
    _hitboxLayerReady = false;
    _hitboxLayerEpoch = -1;
    _styleEpoch += 1;

    registeredMapImages.clear();
    managedLayerIds.clear();
    managedSourceIds.clear();

    _hoverUpdateTimer?.cancel();
    _hoverUpdateTimer = null;
    _pendingHoverMarkerId = null;
    _lastHoverPoint = null;

    // Clear anchor.
    selectedMarkerAnchor.value = null;

    _collapseSpiderfy(requestSync: false);
    _entryAnimationTicker?.cancel();
    _entryAnimationTicker = null;
    _entryAnimationSyncTimer?.cancel();
    _entryAnimationSyncTimer = null;
    _entryAnimationByMarkerId.clear();
    _visibleMarkerIds.clear();
    _streetImageVisibleMarkerIds = null;
    _renderedCrowdStackMemberIdsByFeatureId = const <String, List<String>>{};
    _viewportStateInitialized = false;
    _viewportInitRetryTimer?.cancel();
    _viewportInitRetryTimer = null;
    _viewportInitAttemptCount = 0;

    // Cancel debouncers so in-flight callbacks don't fire after detach and
    // try to call methods on the now-null controller.
    _overlayAnchorDebouncer.cancel();
    _viewportVisibilityDebouncer.cancel();
  }

  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    _arrival.release();
    detachMapController();
    _hoverUpdateTimer?.cancel();
    _hoverUpdateTimer = null;
    _overlayAnchorDebouncer.dispose();
    _viewportVisibilityDebouncer.dispose();
    bearingDegrees.dispose();
    zoomLevel.dispose();
    zoomLimits.dispose();
    selectedMarkerAnchor.dispose();
  }

  void _bindFeatureTapController(ml.MapLibreMapController controller) {
    if (_featureTapBoundController == controller) return;

    if (_featureTapBoundController != null) {
      _featureTapBoundController?.onFeatureTapped
          .remove(_handleMapFeatureTapped);
    }

    _featureTapBoundController = controller;
    controller.onFeatureTapped.add(_handleMapFeatureTapped);

    _bindFeatureHoverController(controller);
  }

  void _bindFeatureHoverController(ml.MapLibreMapController controller) {
    if (!kIsWeb) return;
    if (_featureHoverBoundController == controller) return;

    if (_featureHoverBoundController != null) {
      _featureHoverBoundController?.onFeatureHover
          .remove(_handleMapFeatureHover);
    }

    _featureHoverBoundController = controller;
    controller.onFeatureHover.add(_handleMapFeatureHover);
  }

  /// Call from the screen's `onStyleLoaded` callback.
  Future<void> handleStyleLoaded({
    required MapLayersThemeSpec themeSpec,
    bool applyIsometric = false,
  }) async {
    final controller = _mapController;
    final layersManager = _layersManager;
    if (controller == null || layersManager == null) return;
    if (_styleInitializationInProgress) return;

    _styleInitializationInProgress = true;
    _styleInitialized = false;

    _styleEpoch += 1;
    _hitboxLayerReady = false;
    _hitboxLayerEpoch = -1;

    registeredMapImages.clear();
    managedLayerIds.clear();
    managedSourceIds.clear();

    layersManager.onNewStyle(styleEpoch: _styleEpoch);
    layersManager.updateThemeSpec(themeSpec);

    try {
      await layersManager.ensureInitialized(styleEpoch: _styleEpoch);

      _styleInitialized = true;
      _hitboxLayerReady = true;
      _hitboxLayerEpoch = _styleEpoch;

      // Optional camera adjustment.
      if (applyIsometric) {
        await applyIsometricCamera(enabled: true);
      }

      // Refresh overlay anchor (if any selection exists).
      queueOverlayAnchorRefresh(force: true);
      _primeInitialViewportVisibilityIfNeeded();
      _queueViewportVisibilityRefresh(force: true);
    } catch (e, st) {
      _styleInitialized = false;
      if (kDebugMode) {
        AppConfig.debugPrint('KubusMapController: style init failed: $e');
        AppConfig.debugPrint('KubusMapController: style init stack: $st');
      }
    } finally {
      _styleInitializationInProgress = false;
    }
  }

  /// A style swap (theme change, fallback style) is about to start, so every
  /// installed layer is about to disappear until [handleStyleLoaded] runs again.
  ///
  /// Marking the controller not-initialised first stops marker restyles (the
  /// ambient badge bob and pulse tick every ~66 ms) from addressing layers that
  /// are already gone, which MapLibre reports as "Cannot style non-existing
  /// layer". The epoch is not bumped here: [handleStyleLoaded] owns that.
  void markStyleReloading() {
    _styleInitialized = false;
    _hitboxLayerReady = false;
    _hitboxLayerEpoch = -1;
  }

  void handleCameraMove(ml.CameraPosition position) {
    if (_mapController == null) return;
    _cameraIsMoving = true;
    _hasCameraFrame = true;

    final nextCenter =
        LatLng(position.target.latitude, position.target.longitude);
    final nextZoom = position.zoom;
    final nextBearing = position.bearing;
    final nextPitch = position.tilt;

    final previousCamera = _camera;
    final nextCamera = KubusMapCameraState(
      center: nextCenter,
      zoom: nextZoom,
      bearing: nextBearing,
      pitch: nextPitch,
    );
    // A move that leaves the camera unchanged is not a gesture (see
    // [KubusMapCameraState.differsFrom]); it must not close the card.
    final bool hasGesture =
        !_programmaticCameraMove && nextCamera.differsFrom(previousCamera);
    if (hasGesture) {
      _pendingSelectionResolver = null;
      _pendingSelectionDeadline = null;
    }
    if (hasGesture && _autoFollow) {
      _autoFollow = false;
      onAutoFollowChanged?.call(_autoFollow);
    }

    final bearingChanged = (nextBearing - previousCamera.bearing).abs() > 0.1;

    _camera = nextCamera;
    zoomLevel.value = nextCamera.zoom;

    if (bearingChanged) {
      bearingDegrees.value = nextBearing;
    }

    if (_expandedCoordinateKey != null && hasGesture) {
      _collapseSpiderfy();
    }

    // If the user is panning while an overlay is open, close it.
    // This keeps selection + composition stable.
    if (dismissSelectionOnUserGesture &&
        hasGesture &&
        _selectedMarkerId != null) {
      dismissSelection();
    }

    if (_selectedMarkerData != null) {
      queueOverlayAnchorRefresh();
    }

    _queueViewportVisibilityRefresh();
  }

  void handleCameraIdle({required bool fromProgrammaticMove}) {
    if (_mapController == null) return;
    _cameraIsMoving = false;
    _arrival.cameraIdle(center: _camera.center, zoom: _camera.zoom);
    _programmaticCameraMove = false;

    if (_selectedMarkerData != null) {
      queueOverlayAnchorRefresh(force: true);
    }
    unawaited(_maybeAutoExpandSameLocationAtHighZoom());

    _queueViewportVisibilityRefresh(force: true);

    // Screen handles marker refresh scheduling; controller does not fetch.
    // This is intentionally a hook rather than embedded side effects.
    // (keeps provider lifecycle stable and avoids surprises.)
    //
    // Note: the hook is invoked with `fromGesture = !fromProgrammaticMove`.
    //
    // No-op here; screens can still wire their existing logic.
  }

  math.Point<double>? _coerceScreenPoint(Object? rawPoint) {
    if (rawPoint is math.Point) {
      final x = (rawPoint.x as num?)?.toDouble();
      final y = (rawPoint.y as num?)?.toDouble();
      if (x == null || y == null || !x.isFinite || !y.isFinite) {
        return null;
      }
      return math.Point<double>(x, y);
    }

    if (rawPoint is Map) {
      final x = (rawPoint['x'] as num?)?.toDouble();
      final y = (rawPoint['y'] as num?)?.toDouble();
      if (x == null || y == null || !x.isFinite || !y.isFinite) {
        return null;
      }
      return math.Point<double>(x, y);
    }

    return null;
  }

  LatLng? _coerceLatLng(Object? rawCoordinates) {
    if (rawCoordinates is ml.LatLng) {
      final lat = rawCoordinates.latitude;
      final lng = rawCoordinates.longitude;
      if (!lat.isFinite || !lng.isFinite) return null;
      return LatLng(lat, lng);
    }

    if (rawCoordinates is Map) {
      final lat =
          ((rawCoordinates['lat'] ?? rawCoordinates['latitude']) as num?)
              ?.toDouble();
      final lng =
          ((rawCoordinates['lng'] ?? rawCoordinates['longitude']) as num?)
              ?.toDouble();
      if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
        return null;
      }
      return LatLng(lat, lng);
    }

    return null;
  }

  bool _isFiniteScreenPoint(math.Point<double> point) =>
      point.x.isFinite && point.y.isFinite;

  /// Test seam for the web-only MapLibre feature-tap callback.
  @visibleForTesting
  void debugHandleMapFeatureTapped(
          dynamic point, dynamic coordinates, dynamic id,
          {dynamic clusterMemberIds}) =>
      _handleMapFeatureTapped(point, coordinates, id, null, null,
          clusterMemberIds: clusterMemberIds);

  /// Web only: invoked via MapLibre's onFeatureTapped.
  void _handleMapFeatureTapped(dynamic point, dynamic coordinates, dynamic id,
      dynamic layerId, dynamic annotation,
      {dynamic clusterMemberIds}) {
    if (MapTouchWitness.clickIsAnEcho) return;
    final tapPoint = _coerceScreenPoint(point);
    final tappedCoordinates = _coerceLatLng(coordinates);
    final featureId = id?.toString();
    if (tapPoint == null ||
        tappedCoordinates == null ||
        featureId == null ||
        featureId.isEmpty) {
      return;
    }

    _lastFeatureTapAt = DateTime.now();
    _lastFeatureTapPoint = tapPoint;
    _debugFeatureTapCount += 1;
    onUserMarkerInteraction?.call();

    if (featureId.startsWith(tapConfig.sameLocationClusterIdPrefix)) {
      final coordinateKey =
          featureId.substring(tapConfig.sameLocationClusterIdPrefix.length);
      unawaited(
        expandSpiderfyForCoordinateKey(
          coordinateKey,
          anchor: tappedCoordinates,
          triggerSelection: true,
        ),
      );
      return;
    }

    if (featureId.startsWith(tapConfig.clusterIdPrefix)) {
      unawaited(_activateCluster(
        featureId,
        tappedCoordinates,
        clusterMemberIds: clusterMemberIds,
      ));
      return;
    }

    final selected = _findMarkerById(featureId);
    if (selected == null) return;

    final stack = _computeMarkerStack(selected, pinSelectedFirst: true);
    selectMarker(stack.first, stackedMarkers: stack);
  }

  /// Web only: invoked via MapLibre's onFeatureHover.
  void _handleMapFeatureHover(
    dynamic point,
    dynamic coordinates,
    dynamic id,
    dynamic annotation,
    dynamic eventType,
  ) {
    if (!kIsWeb) return;
    _debugFeatureHoverCount += 1;

    final hoverPoint = _coerceScreenPoint(point);
    if (hoverPoint != null &&
        _lastHoverPoint != null &&
        _hoveredMarkerId != null) {
      final dx = (hoverPoint.x - _lastHoverPoint!.x).abs();
      final dy = (hoverPoint.y - _lastHoverPoint!.y).abs();
      if (dx < _hoverMovementEpsilonPx && dy < _hoverMovementEpsilonPx) {
        if (_pendingHoverMarkerId == _hoveredMarkerId) {
          _hoverUpdateTimer?.cancel();
          _hoverUpdateTimer = null;
        }
        return;
      }
    }

    final featureId = id?.toString();
    if (featureId == null || featureId.isEmpty) {
      _lastHoverPoint = null;
      _queueHoverStyleUpdate(null);
      return;
    }

    if (featureId.startsWith(tapConfig.clusterIdPrefix) ||
        featureId.startsWith(tapConfig.sameLocationClusterIdPrefix)) {
      _lastHoverPoint = hoverPoint;
      _queueHoverStyleUpdate(null);
      return;
    }

    final isLeave = eventType == ml.HoverEventType.leave ||
        eventType?.toString() == 'HoverEventType.leave';
    _lastHoverPoint = isLeave ? null : hoverPoint;
    final next = isLeave ? null : featureId;
    if (next == _hoveredMarkerId || next == _pendingHoverMarkerId) return;
    _queueHoverStyleUpdate(next);
  }

  void _queueHoverStyleUpdate(String? next) {
    _pendingHoverMarkerId = next;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final elapsedMs = nowMs - _lastHoverUpdateMs;
    final throttleMs = _hoverUpdateThrottle.inMilliseconds;
    if (elapsedMs >= throttleMs) {
      _flushHoverStyleUpdate();
      return;
    }

    final waitMs = throttleMs - elapsedMs;
    _hoverUpdateTimer?.cancel();
    _hoverUpdateTimer = Timer(Duration(milliseconds: waitMs), () {
      _flushHoverStyleUpdate();
    });
  }

  void _flushHoverStyleUpdate() {
    _hoverUpdateTimer?.cancel();
    _hoverUpdateTimer = null;
    _lastHoverUpdateMs = DateTime.now().millisecondsSinceEpoch;
    final next = _pendingHoverMarkerId;
    _pendingHoverMarkerId = null;

    if (next == _hoveredMarkerId) return;
    _hoveredMarkerId = next;
    onRequestMarkerLayerStyleUpdate?.call();
  }

  /// Non-web: call from the map widget's onMapClick.
  Future<void> handleMapClick(
    math.Point<double> point, {
    required bool isWeb,
  }) async {
    if (!_isFiniteScreenPoint(point)) return;

    // The suppressed click after a web feature tap, and the web background
    // tap, need no native map controller: neither is a marker interaction.
    if (MapTapGating.shouldIgnoreMapClickAfterFeatureTap(
      lastFeatureTapAt: _lastFeatureTapAt,
      lastFeatureTapPoint: _lastFeatureTapPoint,
      clickPoint: point,
    )) {
      return;
    }

    if (isWeb) {
      // On web, feature hits are delivered via onFeatureTapped; treat this
      // callback as "background" tap.
      _collapseSpiderfy();
      onBackgroundTap?.call();
      dismissSelection();
      return;
    }

    final controller = _mapController;
    if (controller == null) return;

    // If style isn't ready, try a best-effort fallback pick.
    if (_styleInitializationInProgress || !_styleInitialized) {
      final fallback = await _fallbackPickMarkerAtPoint(point);
      if (fallback != null) {
        onUserMarkerInteraction?.call();
        final stack = _computeMarkerStack(fallback, pinSelectedFirst: true);
        selectMarker(stack.first, stackedMarkers: stack);
      }
      return;
    }

    if (!await _canQueryMarkerHitbox(forceRefresh: true)) {
      final fallback = await _fallbackPickMarkerAtPoint(point);
      if (fallback != null) {
        onUserMarkerInteraction?.call();
        final stack = _computeMarkerStack(fallback, pinSelectedFirst: true);
        selectMarker(stack.first, stackedMarkers: stack);
      }
      return;
    }

    try {
      const double tapTolerance = 6.0;
      final rect = Rect.fromCenter(
        center: Offset(point.x, point.y),
        width: tapTolerance * 2,
        height: tapTolerance * 2,
      );

      final features = await controller.queryRenderedFeaturesInRect(
        rect,
        _markerHitboxQueryLayerIds(),
        null,
      );

      if (features.isEmpty) {
        _collapseSpiderfy();
        onBackgroundTap?.call();
        dismissSelection();
        return;
      }

      final dynamic first = features.first;
      final propsRaw = first is Map ? first['properties'] : null;
      final Map props = propsRaw is Map ? propsRaw : const <String, dynamic>{};
      final kind = props['kind']?.toString();
      onUserMarkerInteraction?.call();

      if (kind == 'cluster') {
        final coordinateKey = props['sameCoordinateKey']?.toString();
        if (coordinateKey != null && coordinateKey.isNotEmpty) {
          await expandSpiderfyForCoordinateKey(
            coordinateKey,
            anchor: LatLng(
              (props['lat'] as num?)?.toDouble() ?? _camera.center.latitude,
              (props['lng'] as num?)?.toDouble() ?? _camera.center.longitude,
            ),
            triggerSelection: true,
          );
          return;
        }

        final lng = (props['lng'] as num?)?.toDouble();
        final lat = (props['lat'] as num?)?.toDouble();
        if (lat == null || lng == null) return;
        final featureId = (props['id'] ?? '').toString();
        await _activateCluster(
          featureId,
          LatLng(lat, lng),
          clusterMemberIds: props['clusterMemberIds'],
        );
        return;
      }

      final markerId = (props['markerId'] ?? props['id'])?.toString() ?? '';
      if (markerId.isEmpty) return;

      final selected = _findMarkerById(markerId);
      if (selected == null) return;

      final stack = _computeMarkerStack(selected, pinSelectedFirst: true);
      selectMarker(stack.first, stackedMarkers: stack);
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint(
            'KubusMapController: queryRenderedFeatures failed: $e');
      }
      _hitboxLayerReady = false;
      _hitboxLayerEpoch = -1;

      // Treat failures as a background tap (but still try fallback picking).
      _collapseSpiderfy();
      onBackgroundTap?.call();

      final fallback = await _fallbackPickMarkerAtPoint(point);
      if (fallback == null) return;
      onUserMarkerInteraction?.call();
      final stack = _computeMarkerStack(fallback, pinSelectedFirst: true);
      selectMarker(stack.first, stackedMarkers: stack);
    }
  }

  Future<void> _activateCluster(
    String featureId,
    LatLng fallbackCenter, {
    dynamic clusterMemberIds,
  }) async {
    if (featureId.startsWith('${tapConfig.clusterIdPrefix}crowd:')) {
      _openCrowdClusterPager(featureId, clusterMemberIds);
      return;
    }

    _collapseSpiderfy();
    final gridLevelForZoom = tapConfig.clusterGridLevelForZoom;
    final topologyZoom =
        clusterTopologyZoomFor?.call(_camera.zoom) ?? _camera.zoom;
    final plan = gridLevelForZoom == null
        ? null
        : resolveKubusClusterActivationPlan(
            markers: _markers
                .where((marker) =>
                    _markerTypeVisibility[marker.displayType] ?? true)
                .toList(growable: false),
            clusterFeatureId: featureId,
            clusterIdPrefix: tapConfig.clusterIdPrefix,
            currentZoom: topologyZoom,
            maxZoom: tapConfig.clusterTapMaxZoom,
            gridLevelForZoom: gridLevelForZoom,
          );
    final nextZoom = plan?.targetZoom ??
        math.min(
          _camera.zoom + tapConfig.clusterTapZoomDelta,
          tapConfig.clusterTapMaxZoom,
        );
    await animateTo(plan?.center ?? fallbackCenter, zoom: nextZoom);
  }

  void _openCrowdClusterPager(String featureId, dynamic rawMemberIds) {
    final featureMemberIds = _parseClusterMemberIds(rawMemberIds);
    final memberIds = featureMemberIds == null || featureMemberIds.isEmpty
        ? _renderedCrowdStackMemberIdsByFeatureId[featureId] ??
            _memberIdsFromCrowdFeatureId(featureId)
        : featureMemberIds;
    if (memberIds.isEmpty) return;

    final currentById = <String, ArtMarker>{
      for (final marker in _markers)
        if (marker.hasValidPosition &&
            (_markerTypeVisibility[marker.displayType] ?? true))
          marker.id: marker,
    };
    final seen = <String>{};
    final stack = <ArtMarker>[
      for (final id in memberIds)
        if (seen.add(id) && currentById[id] != null) currentById[id]!,
    ]..sort((a, b) {
        final byBuilding = (b.type == ArtMarkerType.institution ? 1 : 0) -
            (a.type == ArtMarkerType.institution ? 1 : 0);
        return byBuilding != 0 ? byBuilding : a.id.compareTo(b.id);
      });
    if (stack.isEmpty) return;

    _collapseSpiderfy();
    selectMarker(
      stack.first,
      stackedMarkers: stack,
      preserveStackOnMarkerRefresh: true,
    );
  }

  List<String>? _parseClusterMemberIds(dynamic raw) {
    final Iterable<dynamic> values;
    if (raw is List) {
      values = raw;
    } else if (raw is String) {
      final text = raw.trim();
      if (text.isEmpty) return null;
      dynamic decoded;
      if (text.startsWith('[') && text.endsWith(']')) {
        try {
          decoded = convert.jsonDecode(text);
        } on FormatException {
          decoded = null;
        }
        if (decoded is List) {
          values = decoded;
        } else {
          values = text.substring(1, text.length - 1).split(',');
        }
      } else {
        values = text.split(',');
      }
    } else {
      return null;
    }

    final unique = <String>{};
    for (final value in values) {
      var id = value.toString().trim();
      if (id.length >= 2 &&
          ((id.startsWith('"') && id.endsWith('"')) ||
              (id.startsWith("'") && id.endsWith("'")))) {
        id = id.substring(1, id.length - 1).trim();
      }
      if (id.isNotEmpty) unique.add(id);
    }
    return unique.toList(growable: false);
  }

  List<String> _memberIdsFromCrowdFeatureId(String featureId) {
    final prefix = '${tapConfig.clusterIdPrefix}crowd:';
    if (!featureId.startsWith(prefix)) return const <String>[];
    return featureId
        .substring(prefix.length)
        .split('|')
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
  }

  void selectMarker(
    ArtMarker marker, {
    List<ArtMarker>? stackedMarkers,
    int? stackIndex,
    bool preserveStackOnMarkerRefresh = false,
  }) {
    // Guard against rapid repeated taps on the same marker.
    if (_selectedMarkerId == marker.id && _selectedMarkerAt != null) {
      final elapsed = DateTime.now().difference(_selectedMarkerAt!);
      if (elapsed.inMilliseconds < 300 && !preserveStackOnMarkerRefresh) return;
    }

    final stack =
        stackedMarkers ?? _computeMarkerStack(marker, pinSelectedFirst: true);
    final int nextIndex;
    if (stackIndex != null) {
      nextIndex = stackIndex.clamp(0, math.max(0, stack.length - 1));
    } else {
      nextIndex = 0;
    }

    final effective = stack.isNotEmpty ? stack[nextIndex] : marker;
    _selectedCrowdPagerMemberIds = preserveStackOnMarkerRefresh
        ? List<String>.unmodifiable(stack.map((item) => item.id))
        : null;

    // Selecting a marker implies exploration; stop snapping back to user.
    if (_autoFollow) {
      _autoFollow = false;
      onAutoFollowChanged?.call(_autoFollow);
    }

    _markerSelectionToken += 1;
    _selectedMarkerStack = stack;
    _selectedMarkerStackIndex = nextIndex;
    _selectedMarkerId = effective.id;
    _selectedMarkerData = effective;
    _selectedMarkerAt = DateTime.now();

    selectedMarkerAnchor.value = null;

    onSelectionChanged?.call(selectionState);
    onRequestMarkerLayerStyleUpdate?.call();

    queueOverlayAnchorRefresh(force: true);
    _maybeAutoExpandSelectedSameLocation();
  }

  void dismissSelection() {
    if (_selectedMarkerId == null && _selectedMarkerData == null) return;

    _selectedMarkerId = null;
    _selectedMarkerData = null;
    _selectedMarkerAt = null;
    _selectedMarkerStack = const <ArtMarker>[];
    _selectedMarkerStackIndex = 0;
    _selectedCrowdPagerMemberIds = null;

    selectedMarkerAnchor.value = null;

    onSelectionChanged?.call(selectionState);
    onRequestMarkerLayerStyleUpdate?.call();
    _collapseSpiderfy();
  }

  /// Update the active marker within the current stacked selection without
  /// incrementing the selection token.
  ///
  /// Used when paging through overlapping markers; this should not trigger
  /// "new selection" side effects like haptics/focus animations.
  void setSelectedStackIndex(int index) {
    final stack = _selectedMarkerStack;
    if (stack.isEmpty) return;
    final int desired = index < 0
        ? 0
        : (index >= stack.length ? math.max(0, stack.length - 1) : index);
    if (desired == _selectedMarkerStackIndex) return;

    // Check if the previous and next marker share the same position.
    // If so, keep the current anchor to avoid a layout flash in the overlay.
    final prev = stack[_selectedMarkerStackIndex];
    final next = stack[desired];
    final samePosition = prev.position.latitude == next.position.latitude &&
        prev.position.longitude == next.position.longitude;

    _selectedMarkerStackIndex = desired;
    _selectedMarkerId = next.id;
    _selectedMarkerData = next;

    if (!samePosition) {
      selectedMarkerAnchor.value = null;
    }

    onSelectionChanged?.call(selectionState);
    onRequestMarkerLayerStyleUpdate?.call();
    queueOverlayAnchorRefresh(force: true);
    _maybeAutoExpandSelectedSameLocation();
  }

  void queueOverlayAnchorRefresh({bool force = false}) {
    if (_selectedMarkerData == null) return;
    if (!_styleInitialized) return;

    final delay = force
        ? (_cameraIsMoving
            ? const Duration(milliseconds: 100)
            : const Duration(milliseconds: 16))
        : (_cameraIsMoving
            ? const Duration(milliseconds: 100)
            : const Duration(milliseconds: 66));
    _overlayAnchorDebouncer(delay, () {
      unawaited(_refreshActiveMarkerAnchor());
    });
  }

  Future<void> _refreshActiveMarkerAnchor() async {
    final controller = _mapController;
    final marker = _selectedMarkerData;
    final token = _markerSelectionToken;
    final epoch = _styleEpoch;
    if (controller == null || marker == null) return;
    if (!_styleInitialized) return;

    try {
      final renderedPosition =
          _spiderfiedPositionByMarkerId[marker.id] ?? marker.position;
      final screen = await controller.toScreenLocation(
        ml.LatLng(renderedPosition.latitude, renderedPosition.longitude),
      );
      // Another selection or a style reload can overtake a native projection.
      if (token != _markerSelectionToken ||
          epoch != _styleEpoch ||
          marker.id != _selectedMarkerId ||
          controller != _mapController) {
        return;
      }
      final next = overlayPoint(
          Offset(screen.x.toDouble(), screen.y.toDouble()),
          devicePixelRatio: viewPixelRatio?.call() ?? 1,
          platform: defaultTargetPlatform,
          web: kIsWeb);
      if (selectedMarkerAnchor.value == next) return;
      selectedMarkerAnchor.value = next;
    } catch (_) {
      // Ignore projection failures during style transitions.
    }
  }

  List<ArtMarker> _computeMarkerStack(
    ArtMarker marker, {
    required bool pinSelectedFirst,
  }) {
    if (!marker.hasValidPosition) return <ArtMarker>[marker];

    final visibleMarkers = _markers
        .where((m) =>
            m.hasValidPosition &&
            (_markerTypeVisibility[m.displayType] ?? true))
        .toList(growable: false);

    // Prefer the same coordinate-key grouping used by marker rendering and
    // same-location cluster behavior. This keeps pager length/order stable
    // while swiping stacked markers, instead of dropping entries due to strict
    // per-marker distance checks.
    final coordinateKey = mapMarkerCoordinateKey(marker.position);
    final keyedStack = visibleMarkers
        .where(
            (other) => mapMarkerCoordinateKey(other.position) == coordinateKey)
        .toList(growable: true);

    if (keyedStack.isNotEmpty) {
      keyedStack.sort((a, b) => a.id.compareTo(b.id));

      if (pinSelectedFirst) {
        final idx = keyedStack.indexWhere((m) => m.id == marker.id);
        if (idx > 0) {
          final selected = keyedStack.removeAt(idx);
          keyedStack.insert(0, selected);
        }
      }

      return List<ArtMarker>.unmodifiable(keyedStack);
    }

    final stacked = <ArtMarker>[];
    for (final other in visibleMarkers) {
      final meters = _distance.as(
        LengthUnit.Meter,
        marker.position,
        other.position,
      );
      if (meters <= tapConfig.sameCoordinateMeters) {
        stacked.add(other);
      }
    }

    if (stacked.isEmpty) return <ArtMarker>[marker];

    stacked.sort((a, b) => a.id.compareTo(b.id));

    if (pinSelectedFirst) {
      final idx = stacked.indexWhere((m) => m.id == marker.id);
      if (idx > 0) {
        final selected = stacked.removeAt(idx);
        stacked.insert(0, selected);
      }
    }

    return List<ArtMarker>.unmodifiable(stacked);
  }

  bool _isRenderedMarkerCandidate(ArtMarker marker) =>
      marker.hasValidPosition &&
      ((_markerTypeVisibility[marker.displayType] ?? true) ||
          marker.id == _selectedMarkerId);

  List<KubusRenderedMarker> buildRenderedMarkers() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    // The selected marker is always rendered: hiding its content layer while
    // it is selected must not make the selection invisible on the map (the
    // filter pipeline pins it for the same reason).
    final visibleMarkers =
        _markers.where(_isRenderedMarkerCandidate).toList(growable: false);

    final rendered = <KubusRenderedMarker>[];
    for (final marker in visibleMarkers) {
      final coordinateKey = mapMarkerCoordinateKey(marker.position);
      final isSpiderfied = _expandedCoordinateKey == coordinateKey &&
          _spiderfiedPositionByMarkerId.containsKey(marker.id);
      final overridePosition = _spiderfiedPositionByMarkerId[marker.id];
      final entry = _entryValuesForMarker(marker.id, nowMs: nowMs);

      rendered.add(
        KubusRenderedMarker(
          marker: marker,
          position: overridePosition ?? marker.position,
          entryScale: entry.scale,
          entryOpacity: entry.opacity,
          entrySerial: entry.serial,
          sameCoordinateKey: coordinateKey,
          isSpiderfied: isSpiderfied,
        ),
      );
    }

    return List<KubusRenderedMarker>.unmodifiable(rendered);
  }

  Future<void> expandSpiderfyForCoordinateKey(
    String coordinateKey, {
    LatLng? anchor,
    bool triggerSelection = false,
  }) async {
    final key = coordinateKey.trim();
    if (key.isEmpty) return;

    final grouped = _markersForCoordinateKey(key);
    if (grouped.length <= 1) {
      _collapseSpiderfy();
      return;
    }

    if (triggerSelection) {
      final selected = _selectedMarkerData;
      if (selected == null || !grouped.any((m) => m.id == selected.id)) {
        selectMarker(grouped.first, stackedMarkers: grouped);
      }
    }

    final applied = await _applySpiderfyLayout(
      coordinateKey: key,
      markers: grouped,
      anchor: anchor,
    );
    if (!applied) return;

    // Position interpolation provides the spatial feedback; replaying marker
    // entrance animation here would incorrectly treat regrouping as new data.
  }

  void _maybeAutoExpandSelectedSameLocation() {
    final selected = _selectedMarkerData;
    if (selected == null) {
      _collapseSpiderfy();
      return;
    }

    if (_camera.zoom < tapConfig.spiderfyAutoExpandZoom) {
      return;
    }

    final key = mapMarkerCoordinateKey(selected.position);
    final grouped = _markersForCoordinateKey(key);
    if (grouped.length <= 1) {
      _collapseSpiderfy();
      return;
    }

    if (_expandedCoordinateKey == key) return;
    unawaited(
      expandSpiderfyForCoordinateKey(
        key,
        anchor: selected.position,
        triggerSelection: false,
      ),
    );
  }

  Future<void> _maybeAutoExpandSameLocationAtHighZoom() async {
    if (_camera.zoom < tapConfig.spiderfyAutoExpandZoom) {
      return;
    }

    // Prefer the active selection when present.
    _maybeAutoExpandSelectedSameLocation();
    if (_expandedCoordinateKey != null) return;

    final controller = _mapController;
    if (controller == null) return;

    try {
      final bounds = await controller.getVisibleRegion();
      final visibleMarkers = _markers.where(
        (m) =>
            m.hasValidPosition &&
            (_markerTypeVisibility[m.displayType] ?? true) &&
            _isMarkerWithinBounds(m.position, bounds),
      );
      final grouped = groupMarkersByCoordinateKey(visibleMarkers);

      String? bestKey;
      LatLng? bestAnchor;
      double? bestDistance;
      for (final entry in grouped.entries) {
        final markers = entry.value;
        if (markers.length <= 1) continue;
        final anchor = markers.first.position;
        final meters = _distance.as(LengthUnit.Meter, _camera.center, anchor);
        if (bestDistance == null || meters < bestDistance) {
          bestDistance = meters;
          bestKey = entry.key;
          bestAnchor = anchor;
        }
      }

      if (bestKey != null && bestAnchor != null) {
        await expandSpiderfyForCoordinateKey(
          bestKey,
          anchor: bestAnchor,
          triggerSelection: false,
        );
      }
    } catch (_) {
      // Best effort only during style/camera transitions.
    }
  }

  Future<bool> _applySpiderfyLayout({
    required String coordinateKey,
    required List<ArtMarker> markers,
    LatLng? anchor,
  }) async {
    final controller = _mapController;
    if (controller == null) return false;
    final layoutGeneration = ++_spiderfyLayoutGeneration;

    final sorted = List<ArtMarker>.of(markers)
      ..sort((a, b) => a.id.compareTo(b.id));

    final resolvedAnchor = anchor ?? sorted.first.position;
    try {
      final anchorScreen = await controller.toScreenLocation(
        ml.LatLng(resolvedAnchor.latitude, resolvedAnchor.longitude),
      );
      final offsets = buildSpiderfyOffsets(sorted.length);
      if (offsets.length != sorted.length) return false;

      final nextPositions = <String, LatLng>{};
      for (var i = 0; i < sorted.length; i++) {
        final offset = offsets[i];
        final point = math.Point<double>(
          anchorScreen.x.toDouble() + offset.dx,
          anchorScreen.y.toDouble() + offset.dy,
        );
        final latLng = await controller.toLatLng(point);
        nextPositions[sorted[i].id] = LatLng(latLng.latitude, latLng.longitude);
      }

      if (layoutGeneration != _spiderfyLayoutGeneration) return false;

      _startSpiderfyMotion(
        targetPositions: nextPositions,
        finalPositions: nextPositions,
        coordinateKeyAfterCompletion: coordinateKey,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _collapseSpiderfy({bool requestSync = true}) {
    _spiderfyLayoutGeneration += 1;
    if (_expandedCoordinateKey == null &&
        _spiderfiedPositionByMarkerId.isEmpty &&
        _spiderfyPositionTransition == null) {
      return;
    }

    if (!requestSync || _reduceMotion) {
      _cancelSpiderfyMotion();
      _expandedCoordinateKey = null;
      _spiderfiedPositionByMarkerId.clear();
      if (requestSync) _requestMarkerDataSync(force: true);
      return;
    }

    final currentPositions = _currentSpiderfyPositions();
    final geographicTargets = <String, LatLng>{};
    for (final markerId in currentPositions.keys) {
      final marker = _findMarkerById(markerId);
      if (marker != null) geographicTargets[markerId] = marker.position;
    }
    if (geographicTargets.isEmpty) {
      _cancelSpiderfyMotion();
      _expandedCoordinateKey = null;
      _spiderfiedPositionByMarkerId.clear();
      _requestMarkerDataSync(force: true);
      return;
    }

    _startSpiderfyMotion(
      targetPositions: geographicTargets,
      finalPositions: const <String, LatLng>{},
      coordinateKeyAfterCompletion: null,
    );
  }

  void _startSpiderfyMotion({
    required Map<String, LatLng> targetPositions,
    required Map<String, LatLng> finalPositions,
    required String? coordinateKeyAfterCompletion,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final currentPositions = _currentSpiderfyPositions(nowMs: nowMs);
    final starts = <String, LatLng>{};
    final targets = <String, LatLng>{};
    final markerIds = <String>{
      ...currentPositions.keys,
      ...targetPositions.keys,
    };

    for (final markerId in markerIds) {
      final marker = _findMarkerById(markerId);
      final geographic = marker?.position;
      final start = currentPositions[markerId] ?? geographic;
      final target = targetPositions[markerId] ?? geographic;
      if (start == null || target == null) continue;
      starts[markerId] = start;
      targets[markerId] = target;
    }

    _cancelSpiderfyMotion();
    if (coordinateKeyAfterCompletion != null) {
      // Disable geographic clustering before the first expansion frame so the
      // individual animated markers and their hitboxes remain addressable.
      _expandedCoordinateKey = coordinateKeyAfterCompletion;
    }

    if (_reduceMotion || starts.isEmpty) {
      _spiderfiedPositionByMarkerId
        ..clear()
        ..addAll(finalPositions);
      _expandedCoordinateKey = coordinateKeyAfterCompletion;
      _requestMarkerDataSync(force: true);
      queueOverlayAnchorRefresh(force: true);
      return;
    }

    _spiderfyPositionTransition = KubusSpiderfyPositionTransition(
      startedAtMs: nowMs,
      durationMs: MapMarkerCollisionConfig.spiderfyMotionDurationMs,
      startPositions: starts,
      targetPositions: targets,
      finalPositions: finalPositions,
      coordinateKeyAfterCompletion: coordinateKeyAfterCompletion,
    );
    _spiderfiedPositionByMarkerId
      ..clear()
      ..addAll(starts);
    _requestMarkerDataSync(force: true);
    queueOverlayAnchorRefresh(force: true);
    _spiderfyMotionTicker = Timer.periodic(
      const Duration(
        milliseconds: MapMarkerCollisionConfig.spiderfyMotionFrameIntervalMs,
      ),
      _handleSpiderfyMotionTick,
    );
  }

  Map<String, LatLng> _currentSpiderfyPositions({int? nowMs}) {
    final transition = _spiderfyPositionTransition;
    if (transition == null) {
      return Map<String, LatLng>.of(_spiderfiedPositionByMarkerId);
    }
    final positions = transition.positionsAtMs(
      nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    _spiderfiedPositionByMarkerId
      ..clear()
      ..addAll(positions);
    return positions;
  }

  void _handleSpiderfyMotionTick(Timer timer) {
    final transition = _spiderfyPositionTransition;
    if (transition == null) {
      timer.cancel();
      _spiderfyMotionTicker = null;
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _spiderfiedPositionByMarkerId
      ..clear()
      ..addAll(transition.positionsAtMs(nowMs));
    if (transition.isCompleteAtMs(nowMs)) {
      _completeSpiderfyMotion(requestSync: true);
      return;
    }
    _requestMarkerDataSync();
    queueOverlayAnchorRefresh();
  }

  void _completeSpiderfyMotion({required bool requestSync}) {
    final transition = _spiderfyPositionTransition;
    if (transition == null) return;
    _spiderfiedPositionByMarkerId
      ..clear()
      ..addAll(transition.finalPositions);
    _expandedCoordinateKey = transition.coordinateKeyAfterCompletion;
    _cancelSpiderfyMotion();
    if (requestSync) _requestMarkerDataSync(force: true);
    queueOverlayAnchorRefresh(force: true);
  }

  void _cancelSpiderfyMotion() {
    _spiderfyMotionTicker?.cancel();
    _spiderfyMotionTicker = null;
    _spiderfyPositionTransition = null;
  }

  void _pruneSpiderfyStateIfNeeded() {
    final key = _expandedCoordinateKey;
    if (key == null) return;
    final grouped = _markersForCoordinateKey(key);
    if (grouped.length <= 1) {
      _collapseSpiderfy();
      return;
    }

    final ids = grouped.map((m) => m.id).toSet();
    final removedAny =
        _spiderfiedPositionByMarkerId.keys.any((id) => !ids.contains(id));
    if (removedAny || _spiderfiedPositionByMarkerId.length != ids.length) {
      _collapseSpiderfy();
    }
  }

  List<ArtMarker> _markersForCoordinateKey(String coordinateKey) {
    final visible = _markers
        .where((m) =>
            m.hasValidPosition &&
            (_markerTypeVisibility[m.displayType] ?? true))
        .toList(growable: false);
    final grouped = groupMarkersByCoordinateKey(visible);
    final markers = grouped[coordinateKey] ?? const <ArtMarker>[];
    final sorted = List<ArtMarker>.of(markers)
      ..sort((a, b) => a.id.compareTo(b.id));
    return sorted;
  }

  void _queueViewportVisibilityRefresh({bool force = false}) {
    if (!_styleInitialized) return;
    if (_mapController == null) return;

    final delay = force
        ? Duration.zero
        : const Duration(
            milliseconds: MapMarkerCollisionConfig.viewportVisibilityDebounceMs,
          );
    _viewportVisibilityDebouncer(delay, () {
      unawaited(_refreshViewportVisibility());
    });
  }

  void _primeInitialViewportVisibilityIfNeeded() {
    if (_viewportStateInitialized) return;
    if (!_styleInitialized) return;

    final initialVisible = _markers
        .where((m) =>
            m.hasValidPosition &&
            (_markerTypeVisibility[m.displayType] ?? true))
        .map((m) => m.id)
        .toSet();

    _viewportStateInitialized = true;
    _visibleMarkerIds = initialVisible;
    _viewportInitAttemptCount = 0;
    _viewportInitRetryTimer?.cancel();
    _viewportInitRetryTimer = null;

    if (initialVisible.isNotEmpty) {
      _scheduleEntryAnimations(
        initialVisible.toList(growable: false),
        staggered: true,
      );
    }
  }

  Future<void> _refreshViewportVisibility() async {
    final controller = _mapController;
    if (controller == null) return;
    if (!_styleInitialized) return;

    try {
      final bounds = await controller.getVisibleRegion();
      final visibleMarkers = _markers.where(
        (m) =>
            m.hasValidPosition &&
            (_markerTypeVisibility[m.displayType] ?? true) &&
            _isMarkerWithinBounds(m.position, bounds),
      );
      final nextVisible = visibleMarkers.map((m) => m.id).toSet();
      final eligibleMarkerIds = _markers
          .where((m) =>
              m.hasValidPosition &&
              (_markerTypeVisibility[m.displayType] ?? true))
          .map((m) => m.id)
          .toSet();

      if (!_viewportStateInitialized) {
        if (nextVisible.isEmpty &&
            eligibleMarkerIds.isNotEmpty &&
            _viewportInitAttemptCount <
                MapMarkerCollisionConfig.viewportInitMaxRetries) {
          _viewportInitAttemptCount += 1;
          _scheduleViewportInitRetry();
          return;
        }

        _streetImageVisibleMarkerIds = Set<String>.unmodifiable(nextVisible);
        _viewportStateInitialized = true;
        _viewportInitAttemptCount = 0;
        _viewportInitRetryTimer?.cancel();
        _viewportInitRetryTimer = null;

        final initialVisible =
            nextVisible.isNotEmpty ? nextVisible : eligibleMarkerIds;
        _visibleMarkerIds = initialVisible;
        if (initialVisible.isNotEmpty) {
          _scheduleEntryAnimations(
            initialVisible.toList(growable: false),
            staggered: true,
          );
        }
        return;
      }

      _streetImageVisibleMarkerIds = Set<String>.unmodifiable(nextVisible);
      final entered = nextVisible.difference(_visibleMarkerIds);
      final trueEntrances = _markerEntranceTracker.consumeTrueEntrances(
        enteredIds: entered,
        eligibleIds: eligibleMarkerIds,
      );
      final exited = _visibleMarkerIds.difference(nextVisible);
      for (final id in exited) {
        _entryAnimationByMarkerId.remove(id);
      }
      if (trueEntrances.isNotEmpty) {
        _scheduleEntryAnimations(trueEntrances.toList(growable: false),
            staggered: true);
      }
      final visibleSetChanged = entered.isNotEmpty || exited.isNotEmpty;
      _visibleMarkerIds = nextVisible;
      // Refresh cover priority and spatial grouping independently of opacity.
      if (visibleSetChanged && trueEntrances.isEmpty) {
        _requestMarkerDataSync();
      }
    } catch (_) {
      // Best effort: viewport checks can fail during style transitions,
      // especially on first web navigation into the map route.
      if (!_viewportStateInitialized) {
        final fallbackVisible = _markers
            .where((m) =>
                m.hasValidPosition &&
                (_markerTypeVisibility[m.displayType] ?? true))
            .map((m) => m.id)
            .toSet();
        _viewportStateInitialized = true;
        _viewportInitAttemptCount = 0;
        _viewportInitRetryTimer?.cancel();
        _viewportInitRetryTimer = null;
        _visibleMarkerIds = fallbackVisible;
        if (fallbackVisible.isNotEmpty) {
          _scheduleEntryAnimations(
            fallbackVisible.toList(growable: false),
            staggered: true,
          );
        }
      }
    }
  }

  void _scheduleViewportInitRetry() {
    _viewportInitRetryTimer?.cancel();
    _viewportInitRetryTimer = Timer(
      const Duration(
          milliseconds: MapMarkerCollisionConfig.viewportInitRetryDelayMs),
      () {
        _viewportInitRetryTimer = null;
        if (_viewportStateInitialized) return;
        if (!_styleInitialized) return;
        if (_mapController == null) return;
        unawaited(_refreshViewportVisibility());
      },
    );
  }

  /// A globe zoomed far out has no rectangular viewport: MapLibre reports
  /// `west == east` (a zero-width span) or a non-finite box. That means the whole
  /// world is in view, not that nothing is.
  static bool isDegenerateVisibleBounds(ml.LatLngBounds bounds) {
    final south = bounds.southwest.latitude;
    final north = bounds.northeast.latitude;
    final west = bounds.southwest.longitude;
    final east = bounds.northeast.longitude;
    if (!south.isFinite ||
        !north.isFinite ||
        !west.isFinite ||
        !east.isFinite) {
      return true;
    }
    return (west - east).abs() < 1e-6 || (north - south).abs() < 1e-6;
  }

  bool _isMarkerWithinBounds(LatLng point, ml.LatLngBounds bounds) {
    if (isDegenerateVisibleBounds(bounds)) return true;
    final south = bounds.southwest.latitude;
    final north = bounds.northeast.latitude;
    if (point.latitude < south || point.latitude > north) return false;

    final west = bounds.southwest.longitude;
    final east = bounds.northeast.longitude;
    if (west <= east) {
      return point.longitude >= west && point.longitude <= east;
    }
    return point.longitude >= west || point.longitude <= east;
  }

  /// Soft re-entry animation for the currently visible markers.
  ///
  /// Used when the cluster grouping changes (zoom crossed a grid level or
  /// clustering toggled) so the new marker/cluster arrangement eases in with a
  /// quick scale/opacity pop instead of snapping. The wave starts at the
  /// viewport centre and spreads outwards within a bounded time, so a city's
  /// clusters dissolving into dozens of individual markers read as one
  /// progressive reveal rather than a simultaneous replacement. Markers whose
  /// full entry animation is still in flight are left untouched so the
  /// staggered initial pop-in never gets interrupted.
  void animateMarkerRegroup() {
    // The existing topology transition owns split/merge opacity and position.
    // Replaying a per-record entrance here gives siblings different clocks
    // and needlessly rebuilds their source for a second animation.
    _requestMarkerDataSync(force: true);
  }

  /// Detailed markers arriving to replace the overview dots the map was just
  /// showing. They are already represented, so they ease in softly (never from
  /// invisible) and are treated as in view straight away, rather than waiting
  /// for the next asynchronous viewport check to reveal them.
  void beginOverviewHandoffEntrances(Iterable<String> markerIds) {
    final ids = markerIds.toList(growable: false);
    if (ids.isEmpty) return;
    if (!_viewportStateInitialized) return;
    _visibleMarkerIds = <String>{..._visibleMarkerIds, ...ids};
    _scheduleEntryAnimations(ids, staggered: true, soft: true);
  }

  void _scheduleEntryAnimations(
    List<String> markerIds, {
    required bool staggered,
    bool soft = false,
  }) {
    if (markerIds.isEmpty) return;
    if (_reduceMotion) {
      for (final id in markerIds) {
        _entryAnimationByMarkerId.remove(id);
      }
      _requestMarkerDataSync(force: true);
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final Map<String, int> offsets;
    if (staggered) {
      final positions = <String, LatLng>{
        for (final marker in _markers)
          if (marker.hasValidPosition) marker.id: marker.position,
      };
      offsets = kubusEntryRevealOffsets(
        ids: markerIds,
        positionOf: (id) => _spiderfiedPositionByMarkerId[id] ?? positions[id],
        center: _hasCameraFrame ? _camera.center : null,
        maxStepMs: MapMarkerCollisionConfig.entryStaggerMs,
        maxSpreadMs: soft
            ? MapMarkerCollisionConfig.entryRegroupStaggerMaxSpreadMs
            : MapMarkerCollisionConfig.entryStaggerMaxSpreadMs,
      );
    } else {
      offsets = <String, int>{for (final id in markerIds) id: 0};
    }

    for (final entry in offsets.entries) {
      final id = entry.key;
      _entrySerialCounter += 1;
      _entryAnimationByMarkerId[id] = _MarkerEntryAnimationState(
        revealAtMs: nowMs + entry.value,
        serial: _entrySerialCounter,
        soft: soft,
      );
    }

    _requestMarkerDataSync(force: true);
    _startEntryAnimationTicker();
  }

  _MarkerEntryValues _entryValuesForMarker(
    String markerId, {
    required int nowMs,
  }) {
    const hidden = _MarkerEntryValues(
      scale: MapMarkerCollisionConfig.entryStartScale,
      opacity: 0.0,
      serial: 0,
    );
    final state = _entryAnimationByMarkerId[markerId];
    if (state == null) {
      if (!_viewportStateInitialized) return hidden;
      // MapLibre clips the viewport. Keep already loaded symbols painted
      // beyond its edges instead of waiting for a source write on pan-back.
      if (!_spiderfiedPositionByMarkerId.containsKey(markerId) &&
          _markerEntranceTracker.awaitsFirstReveal(markerId)) {
        return hidden;
      }
      return const _MarkerEntryValues(scale: 1.0, opacity: 1.0, serial: 0);
    }

    final durationMs = state.durationMs;
    final elapsed = nowMs - state.revealAtMs;
    if (elapsed <= 0) {
      return _MarkerEntryValues(
        scale: state.startScale,
        opacity: state.startOpacity,
        serial: state.serial,
      );
    }
    if (elapsed >= durationMs) {
      return _MarkerEntryValues(scale: 1.0, opacity: 1.0, serial: state.serial);
    }

    final t = (elapsed / durationMs).clamp(0.0, 1.0);
    final scaleT = Curves.easeOutBack.transform(t);
    final opacityT = Curves.easeOutCubic.transform(t);
    final scale = state.startScale + (1.0 - state.startScale) * scaleT;
    final opacity = state.startOpacity + (1.0 - state.startOpacity) * opacityT;

    return _MarkerEntryValues(
      scale:
          scale.clamp(MapMarkerCollisionConfig.entryStartScale, 1.2).toDouble(),
      opacity: opacity.clamp(0.0, 1.0).toDouble(),
      serial: state.serial,
    );
  }

  void _startEntryAnimationTicker() {
    if (_entryAnimationTicker?.isActive ?? false) return;
    _entryAnimationTicker = Timer.periodic(
      const Duration(milliseconds: 32),
      _handleEntryAnimationTick,
    );
  }

  void _handleEntryAnimationTick(Timer timer) {
    if (_entryAnimationByMarkerId.isEmpty) {
      timer.cancel();
      _entryAnimationTicker = null;
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    var boundaryCrossed = false;
    var hasActiveAnimations = false;
    final removeIds = <String>[];
    _entryAnimationByMarkerId.forEach((markerId, state) {
      if (!state.revealSyncIssued && nowMs >= state.revealAtMs) {
        state.revealSyncIssued = true;
        boundaryCrossed = true;
      }
      final completeAtMs = state.revealAtMs + state.durationMs;
      if (!state.completeSyncIssued && nowMs >= completeAtMs) {
        state.completeSyncIssued = true;
        boundaryCrossed = true;
      }
      if (nowMs >= state.revealAtMs && nowMs < completeAtMs) {
        hasActiveAnimations = true;
      }
      if (nowMs - state.revealAtMs > state.durationMs + 120) {
        removeIds.add(markerId);
      }
    });
    for (final markerId in removeIds) {
      _entryAnimationByMarkerId.remove(markerId);
    }

    if (_entryAnimationByMarkerId.isEmpty) {
      timer.cancel();
      _entryAnimationTicker = null;
      _requestMarkerDataSync(force: true);
      return;
    }

    if (boundaryCrossed || hasActiveAnimations) {
      _requestMarkerDataSync();
    }
  }

  void _requestMarkerDataSync({bool force = false}) {
    if (onRequestMarkerDataSync == null) return;
    if (force) {
      _entryAnimationSyncTimer?.cancel();
      _entryAnimationSyncTimer = null;
      _lastEntryAnimationSyncMs = DateTime.now().millisecondsSinceEpoch;
      _debugMarkerDataSyncCount += 1;
      onRequestMarkerDataSync!.call();
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deltaMs = nowMs - _lastEntryAnimationSyncMs;
    if (deltaMs >= MapMarkerCollisionConfig.entrySyncThrottleMs) {
      _lastEntryAnimationSyncMs = nowMs;
      _debugMarkerDataSyncCount += 1;
      onRequestMarkerDataSync!.call();
      return;
    }

    _debugQueuedMarkerDataSyncCount += 1;
    if (_entryAnimationSyncTimer?.isActive ?? false) return;
    final remainingMs = MapMarkerCollisionConfig.entrySyncThrottleMs - deltaMs;
    _entryAnimationSyncTimer = Timer(
      Duration(milliseconds: remainingMs.clamp(1, 250).toInt()),
      () {
        _entryAnimationSyncTimer = null;
        if (onRequestMarkerDataSync == null) return;
        _lastEntryAnimationSyncMs = DateTime.now().millisecondsSinceEpoch;
        _debugMarkerDataSyncCount += 1;
        onRequestMarkerDataSync!.call();
      },
    );
  }

  ArtMarker? _findMarkerById(String id) {
    for (final marker in _markers) {
      if (marker.id == id) return marker;
    }
    return null;
  }

  Future<bool> _canQueryMarkerHitbox({bool forceRefresh = false}) async {
    final controller = _mapController;
    if (controller == null) return false;
    if (!_styleInitialized) return false;

    if (!forceRefresh &&
        _hitboxLayerReady &&
        _hitboxLayerEpoch == _styleEpoch) {
      return true;
    }

    // Prefer the manager's internal knowledge if available.
    final manager = _layersManager;
    if (manager != null && manager.hasLayer(ids.layers.markerHitboxLayerId)) {
      _hitboxLayerReady = true;
      _hitboxLayerEpoch = _styleEpoch;
      return true;
    }

    try {
      final raw = await controller.getLayerIds();
      for (final id in raw) {
        if (id == ids.layers.markerHitboxLayerId) {
          _hitboxLayerReady = true;
          _hitboxLayerEpoch = _styleEpoch;
          return true;
        }
      }
    } catch (_) {
      // Ignore.
    }

    _hitboxLayerReady = false;
    _hitboxLayerEpoch = -1;
    return false;
  }

  List<String> _markerHitboxQueryLayerIds() {
    final layerIds = <String>[ids.layers.markerHitboxLayerId];
    final manager = _layersManager;
    if (manager?.hasLayer(ids.layers.markerHitboxClusterLayerId) == true) {
      layerIds.add(ids.layers.markerHitboxClusterLayerId);
    }
    return layerIds;
  }

  Future<ArtMarker?> _fallbackPickMarkerAtPoint(
      math.Point<double> point) async {
    final controller = _mapController;
    if (controller == null) return null;

    ArtMarker? best;
    double bestDistance = double.infinity;
    bool bestIsSelected = false;
    var bestScreenRow = -1 << 62;
    var bestVisibleOrder = -1;
    final fallbackRadius = kIsWeb
        ? MapMarkerCollisionConfig.webFallbackPickRadiusForZoom(_camera.zoom)
        : 22.0 * (_camera.zoom / 15.0).clamp(0.7, 1.4);
    final isIsometricView = AppConfig.isFeatureEnabled('mapIsometricView') &&
        _camera.pitch > MapScreenConstants.cubePitchThreshold;
    final tapPoint = Offset(point.x, point.y);

    final visibleMarkers = _markers.where(_isRenderedMarkerCandidate);

    var visibleOrder = 0;
    for (final marker in visibleMarkers) {
      final markerVisibleOrder = visibleOrder++;
      try {
        final renderedPosition =
            _spiderfiedPositionByMarkerId[marker.id] ?? marker.position;
        final screen = await controller.toScreenLocation(
          ml.LatLng(renderedPosition.latitude, renderedPosition.longitude),
        );
        final markerPoint = math.Point<double>(
          screen.x.toDouble(),
          screen.y.toDouble(),
        );
        final hitbox = MapMarkerCollisionConfig.hitboxRectForProjectedPoint(
          markerPoint,
          _camera.zoom,
          web: kIsWeb,
          institution: marker.type == ArtMarkerType.institution,
        );
        final dx = screen.x.toDouble() - point.x;
        final dy = screen.y.toDouble() - point.y;
        final distance = math.sqrt(dx * dx + dy * dy);
        if (!hitbox.contains(tapPoint) && distance > fallbackRadius) continue;

        final isSelected = marker.id == _selectedMarkerId;
        final selectedWinsTie = isSelected && !bestIsSelected;
        final laterWinsTie = isSelected == bestIsSelected &&
            markerVisibleOrder > bestVisibleOrder;
        // GL JS 5.24.0 sorts auto-z symbols by viewport Y rounded to a whole
        // pixel, then reverse feature index. The later draw is on top: the
        // larger screen row wins and an earlier source feature wins a tie in
        // the same row. Native same-row order is not verified:
        // https://github.com/maplibre/maplibre-gl-js/blob/v5.24.0/src/data/bucket/symbol_bucket.ts#L3574-L3609
        final markerScreenRow = markerPoint.y.round();
        final winsEqualDistance = distance == bestDistance &&
            (isIsometricView
                ? markerScreenRow > bestScreenRow ||
                    (markerScreenRow == bestScreenRow &&
                        markerVisibleOrder < bestVisibleOrder)
                : selectedWinsTie || laterWinsTie);
        if (distance < bestDistance || winsEqualDistance) {
          bestDistance = distance;
          best = marker;
          bestIsSelected = isSelected;
          bestScreenRow = markerScreenRow;
          bestVisibleOrder = markerVisibleOrder;
        }
      } catch (_) {
        // Ignore.
      }
    }

    return best;
  }

  Future<void> animateTo(
    LatLng target, {
    double? zoom,
    double? rotation,
    double? tilt,
    Duration duration = const Duration(milliseconds: 320),
    double? compositionYOffsetPx,
    double? viewportHeight,
  }) async {
    final controller = _mapController;
    if (controller == null) return;

    final double nextZoom = zoom ?? _camera.zoom;
    final double nextBearing = rotation ?? _camera.bearing;
    final double nextTilt = tilt ?? _camera.pitch;

    var center = target;
    final height = viewportHeight ?? this.viewportHeight?.call();
    if (compositionYOffsetPx != null &&
        compositionYOffsetPx.abs() > 0.5 &&
        height != null &&
        height > 0) {
      center = MapSpatialFraming.cameraCenterFor(
        target,
        below: compositionYOffsetPx,
        viewportHeight: height,
        zoom: nextZoom,
        bearing: nextBearing,
        pitch: nextTilt,
      );
    }
    final mlTarget = ml.LatLng(center.latitude, center.longitude);

    _programmaticCameraMove = true;

    try {
      final update = ml.CameraUpdate.newCameraPosition(ml.CameraPosition(
          target: mlTarget,
          zoom: nextZoom,
          bearing: nextBearing,
          tilt: nextTilt));
      if (duration == Duration.zero ||
          (_reduceMotion && nextZoom != _camera.zoom)) {
        await controller.moveCamera(update);
      } else {
        await controller.animateCamera(update, duration: duration);
      }
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('KubusMapController: animateTo failed: $e');
      }
    }
  }

  Future<void> applyIsometricCamera({
    required bool enabled,
  }) async {
    final controller = _mapController;
    if (controller == null) return;

    final shouldEnable =
        enabled && AppConfig.isFeatureEnabled('mapIsometricView');
    final targetPitch = shouldEnable ? MapViewModePrefs.initialPitch : 0.0;
    final targetBearing = shouldEnable
        ? (_camera.bearing.abs() < 1.0
            ? MapViewModePrefs.initialBearing
            : _camera.bearing)
        : 0.0;

    await animateTo(
      _camera.center,
      zoom: _camera.zoom,
      rotation: targetBearing,
      tilt: targetPitch,
    );
  }

  /// Fits a geographic box into the visible viewport.
  ///
  /// [padding] is in logical pixels and must account for navigation panels,
  /// safe areas, map controls, the Nearby Art surface, and desktop side rails,
  /// so the fitted geometry is never technically inside the map but visually
  /// behind an overlay. MapLibre resets tilt and bearing to 0 for a bounds fit,
  /// which is what a route overview wants before follow mode re-applies pitch.
  Future<bool> fitBounds(
    LatLng southWest,
    LatLng northEast, {
    EdgeInsets padding = EdgeInsets.zero,
    Duration duration = const Duration(milliseconds: 550),
  }) async {
    final controller = _mapController;
    if (controller == null) return false;

    // A zero-area box makes MapLibre refuse the fit on some platforms.
    const minimumSpan = 0.0004; // ~45 m
    final latSpan = (northEast.latitude - southWest.latitude).abs();
    final lngSpan = (northEast.longitude - southWest.longitude).abs();
    final latPad = latSpan < minimumSpan ? (minimumSpan - latSpan) / 2 : 0.0;
    final lngPad = lngSpan < minimumSpan ? (minimumSpan - lngSpan) / 2 : 0.0;

    final bounds = ml.LatLngBounds(
      southwest: ml.LatLng(
        (southWest.latitude - latPad).clamp(-90.0, 90.0),
        (southWest.longitude - lngPad).clamp(-180.0, 180.0),
      ),
      northeast: ml.LatLng(
        (northEast.latitude + latPad).clamp(-90.0, 90.0),
        (northEast.longitude + lngPad).clamp(-180.0, 180.0),
      ),
    );

    _programmaticCameraMove = true;
    try {
      await controller.animateCamera(
        ml.CameraUpdate.newLatLngBounds(
          bounds,
          left: padding.left,
          top: padding.top,
          right: padding.right,
          bottom: padding.bottom,
        ),
        duration: duration,
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('KubusMapController: fitBounds failed: $e');
      }
      return false;
    }
  }

  /// The camera that shows a whole box inside [free] of the screen, on the
  /// tilted map too.
  ({LatLng center, double zoom, double bearing, double pitch}) cameraForBox(
    LatLng southWest,
    LatLng northEast, {
    required Rect free,
    required Size viewport,
    required bool isometric,
  }) {
    final tilted = isometric && MapViewModePrefs.enabled;
    final bearing = !tilted
        ? 0.0
        : _camera.bearing.abs() < 1
            ? MapViewModePrefs.initialBearing
            : _camera.bearing;
    final pitch = tilted ? MapViewModePrefs.initialPitch : 0.0;
    final camera = MapSpatialFraming.cameraForBox(
        southWest: southWest,
        northEast: northEast,
        free: free,
        viewport: viewport,
        bearing: bearing,
        pitch: pitch);
    return (
      center: camera.center,
      zoom: camera.zoom,
      bearing: bearing,
      pitch: pitch
    );
  }

  Future<void> resetBearing() async {
    if (_camera.bearing.abs() < 0.5) return;
    await animateTo(
      _camera.center,
      zoom: _camera.zoom,
      rotation: 0.0,
      tilt: _camera.pitch,
    );
  }
}

/// Pure position interpolation used by reversible same-location spiderfy.
///
/// Layout projection is computed once before this transition is created. Each
/// frame only interpolates the retained geographic coordinates.
@immutable
class KubusSpiderfyPositionTransition {
  KubusSpiderfyPositionTransition({
    required this.startedAtMs,
    required this.durationMs,
    required Map<String, LatLng> startPositions,
    required Map<String, LatLng> targetPositions,
    required Map<String, LatLng> finalPositions,
    required this.coordinateKeyAfterCompletion,
    this.curve = Curves.easeInOutCubic,
  })  : assert(durationMs >= 0),
        assert(startPositions.length == targetPositions.length),
        assert(startPositions.keys.every(targetPositions.containsKey)),
        startPositions = Map<String, LatLng>.unmodifiable(startPositions),
        targetPositions = Map<String, LatLng>.unmodifiable(targetPositions),
        finalPositions = Map<String, LatLng>.unmodifiable(finalPositions);

  final int startedAtMs;
  final int durationMs;
  final Map<String, LatLng> startPositions;
  final Map<String, LatLng> targetPositions;
  final Map<String, LatLng> finalPositions;
  final String? coordinateKeyAfterCompletion;
  final Curve curve;

  double progressAtMs(int nowMs) {
    if (durationMs == 0) return 1.0;
    return ((nowMs - startedAtMs) / durationMs).clamp(0.0, 1.0).toDouble();
  }

  bool isCompleteAtMs(int nowMs) => progressAtMs(nowMs) >= 1.0;

  Map<String, LatLng> positionsAtMs(int nowMs) {
    final progress = curve.transform(progressAtMs(nowMs));
    return Map<String, LatLng>.unmodifiable(<String, LatLng>{
      for (final entry in startPositions.entries)
        entry.key: _lerpPosition(
          entry.value,
          targetPositions[entry.key]!,
          progress,
        ),
    });
  }

  static LatLng _lerpPosition(LatLng start, LatLng end, double progress) {
    return LatLng(
      start.latitude + ((end.latitude - start.latitude) * progress),
      start.longitude + ((end.longitude - start.longitude) * progress),
    );
  }
}

class _MarkerEntryAnimationState {
  _MarkerEntryAnimationState({
    required this.revealAtMs,
    required this.serial,
    this.soft = false,
  });

  final int revealAtMs;
  final int serial;

  /// Soft re-entry (cluster regroup): higher scale/opacity floor and a shorter
  /// duration than a full viewport-entry pop-in.
  final bool soft;

  int get durationMs => soft
      ? MapMarkerCollisionConfig.entryRegroupDurationMs
      : MapMarkerCollisionConfig.entryDurationMs;

  double get startScale => soft
      ? MapMarkerCollisionConfig.entryRegroupStartScale
      : MapMarkerCollisionConfig.entryStartScale;

  double get startOpacity =>
      soft ? MapMarkerCollisionConfig.entryRegroupStartOpacity : 0.0;

  bool revealSyncIssued = false;
  bool completeSyncIssued = false;
}

@immutable
class _MarkerEntryValues {
  const _MarkerEntryValues({
    required this.scale,
    required this.opacity,
    required this.serial,
  });

  final double scale;
  final double opacity;
  final int serial;
}
