import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../../providers/walking_navigation_provider.dart';
import '../../../services/walking_location_service.dart';
import '../../../services/walking_navigation_diagnostics.dart';
import '../map_layers_manager.dart';
import 'walking_navigation_models.dart';

/// Owns walking-route MapLibre side effects shared by mobile and desktop.
///
/// Camera priority while a session is visible is:
/// walking follow > explicit Resume > passive destination/marker centering.
/// A user gesture clears the screen's [shouldFollow] flag; only Resume restores
/// it. Marker previews may still be opened explicitly, but never start or
/// replace navigation camera ownership on their own.
///
/// Rendering synchronization rules:
/// - Route geometry and visibility are cached only after MapLibre confirms the
///   mutation. A failed write keeps the route pending so the next sync retries.
/// - Writes are serialized: one in flight, at most one (latest) queued. An
///   older revision can never overwrite a newer one.
/// - A style epoch change invalidates the confirmed state so the retained route
///   is re-written onto the freshly installed source and layers.
class WalkingNavigationMapCoordinator {
  WalkingNavigationMapCoordinator({
    required this.layersManager,
    required this.isStyleReady,
    required this.shouldFollow,
    required this.followCamera,
    required this.fitRouteBounds,
  });

  final MapLayersManager? Function() layersManager;
  final bool Function() isStyleReady;
  final bool Function() shouldFollow;
  final Future<void> Function(LatLng position) followCamera;

  /// Moves the camera so the whole route is inside the visible viewport.
  /// Screens supply the padding for panels, safe areas, and side rails.
  final Future<void> Function(WalkingRouteBounds bounds) fitRouteBounds;

  /// Confirmed rendered state — only ever updated after a successful write.
  WalkingRoute? _renderedRoute;
  bool? _renderedVisibility;
  int? _renderedStyleEpoch;

  /// Route identity that already received its overview camera fit.
  WalkingRoute? _fittedRoute;

  /// True between the route overview and the user explicitly resuming follow.
  ///
  /// Close follow re-centres on the walker at high zoom, which would instantly
  /// throw the freshly fitted route back out of the viewport, so passive
  /// centering and follow are both suppressed until Resume.
  bool _routeOverviewActive = false;

  /// Set once the walk was started: from then on a new way around a wrong turn
  /// never takes the camera away from the walker.
  bool _started = false;

  bool get isRouteOverviewActive => _routeOverviewActive;

  /// Applies a compass bearing only after the overview has handed the camera
  /// back to the walker. The location sign can keep updating independently.
  void applyHeadingToCamera(
    double heading, {
    required bool passiveCameraAllowed,
    required void Function(double) rotateCamera,
  }) {
    if (!passiveCameraAllowed || _routeOverviewActive) return;
    rotateCamera(heading);
  }

  /// Leaves route-overview mode and hands the camera back to follow mode.
  void resumeFollow() {
    _routeOverviewActive = false;
    _started = true;
  }

  int _revisionCounter = 0;
  int _latestRevision = 0;
  _WalkingRouteRenderRequest? _pending;
  bool _draining = false;
  bool _disposed = false;

  /// Retry state for syncs that could not run because the map was not ready.
  WalkingNavigationProvider? _pendingNavigation;
  Timer? _retryTimer;
  int _retryAttempts = 0;

  /// Bounded so a permanently broken controller cannot spin forever.
  static const int _maximumRetryAttempts = 40;
  static const Duration _retryInterval = Duration(milliseconds: 250);

  /// True once geometry and visibility for the active route are confirmed.
  bool get isRouteVisuallyReady =>
      _renderedRoute != null && _renderedVisibility == true;

  void resetForMapController() {
    _renderedRoute = null;
    _renderedVisibility = null;
    _renderedStyleEpoch = null;
    _fittedRoute = null;
    _dropRequests();
    _cancelRetry();
    // A recreated controller must re-render whatever the session still shows.
    final navigation = _pendingNavigation;
    if (navigation != null) _scheduleRetry(navigation, reason: 'newController');
  }

  /// Releases the retry timer. Screens must call this when disposing.
  void dispose() {
    _disposed = true;
    _dropRequests();
    _cancelRetry();
    _pendingNavigation = null;
  }

  /// A write still waiting for the old map no longer counts as rendered.
  void _dropRequests() {
    _pending = null;
    _latestRevision = ++_revisionCounter;
  }

  void _scheduleRetry(
    WalkingNavigationProvider navigation, {
    required String reason,
  }) {
    if (_retryTimer != null) return;
    if (_retryAttempts >= _maximumRetryAttempts) return;
    _retryTimer = Timer(_retryInterval, () {
      _retryTimer = null;
      _retryAttempts += 1;
      unawaited(sync(navigation));
    });
    if (_retryAttempts == 0) {
      WalkingNavigationDiagnostics.record(
        'route_render_deferred',
        reason: reason,
      );
    }
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempts = 0;
  }

  Future<void> sync(WalkingNavigationProvider navigation) async {
    if (_disposed) return;
    _pendingNavigation = navigation;
    // The next destination is shown whole again.
    if (navigation.route == null) _started = false;
    final incomingRoute = navigation.route;
    if (incomingRoute != null &&
        !_started &&
        !identical(incomingRoute, _fittedRoute)) {
      // Take camera ownership as soon as a new route exists. Rendering and its
      // fit can wait for the style, but compass events cannot steal that view.
      _routeOverviewActive = true;
    }
    final manager = layersManager();
    if (manager == null || !isStyleReady()) {
      // The controller or style is not usable yet. Nothing external is
      // guaranteed to call us again once it becomes ready — a style reload that
      // lands after the last provider notification would otherwise leave the
      // route permanently undrawn — so schedule our own bounded retry.
      _scheduleRetry(navigation, reason: 'styleNotReady');
      return;
    }

    final styleEpoch = manager.initializedStyleEpoch;
    if (styleEpoch == null) {
      _scheduleRetry(navigation, reason: 'layersNotInstalled');
      return;
    }
    _cancelRetry();
    if (styleEpoch != _renderedStyleEpoch) {
      // The previous style's source and layers are gone; nothing that was
      // written to them still counts as rendered.
      _renderedRoute = null;
      _renderedVisibility = null;
      _fittedRoute = null;
    }

    final route = navigation.route;
    final visible = navigation.isVisible && route != null;
    final needsWrite = !identical(route, _renderedRoute) ||
        visible != _renderedVisibility ||
        styleEpoch != _renderedStyleEpoch;

    if (needsWrite) {
      _latestRevision = ++_revisionCounter;
      _pending = _WalkingRouteRenderRequest(
        manager: manager,
        revision: _revisionCounter,
        route: route,
        visible: visible,
        styleEpoch: styleEpoch,
      );
      await _drain();
    }

    final position = navigation.currentPosition;
    if (position != null &&
        !_routeOverviewActive &&
        shouldFollow() &&
        navigation.hasActiveRoute) {
      await followCamera(position);
    }
  }

  /// Serialized writer: one MapLibre mutation sequence at a time, always
  /// finishing with the newest requested revision.
  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_pending != null) {
        final request = _pending!;
        _pending = null;
        await _render(request);
      }
    } finally {
      _draining = false;
    }
  }

  Future<void> _render(_WalkingRouteRenderRequest request) async {
    final manager = request.manager;
    final route = request.route;
    final geoJson = route?.toGeoJson() ?? _emptyFeatureCollection;
    final featureCount = (geoJson['features'] as List<dynamic>).length;
    if (route != null) {
      WalkingNavigationDiagnostics.record(
        'geojson_created',
        reason: 'features=$featureCount',
      );
      if (featureCount == 0) {
        WalkingNavigationDiagnostics.record(
          'route_source_write_failed',
          reason: 'invalidGeometry',
        );
        return;
      }
    }

    WalkingNavigationDiagnostics.record('route_source_write_started');
    final writeResult = await manager.upsertWalkingRouteData(
      geoJson,
      expectedStyleEpoch: request.styleEpoch,
    );
    if (!writeResult.isSuccess) {
      WalkingNavigationDiagnostics.record(
        'route_source_write_failed',
        reason: writeResult.status.name,
      );
      return;
    }
    WalkingNavigationDiagnostics.record('route_source_write_succeeded');

    // A newer revision arrived while this write was in flight. Leave the
    // confirmed state untouched so the newer write owns it.
    if (request.revision != _latestRevision) return;

    _renderedRoute = route;
    _renderedStyleEpoch = request.styleEpoch;

    final visibilityResult = await manager.setWalkingNavigationVisibility(
      request.visible,
      expectedStyleEpoch: request.styleEpoch,
    );
    // Replaced or disposed while the write waited.
    if (request.revision != _latestRevision) return;
    if (!visibilityResult.isSuccess) {
      // Force the next sync to redo both halves rather than trusting a
      // half-applied state.
      _renderedRoute = null;
      _renderedVisibility = null;
      WalkingNavigationDiagnostics.record(
        'route_visibility_failed',
        reason: visibilityResult.status.name,
      );
      return;
    }

    _renderedVisibility = request.visible;
    WalkingNavigationDiagnostics.record('route_visibility_succeeded');

    if (route != null && request.visible) {
      // Overview first, so follow mode never starts on a route that is
      // technically drawn outside the viewport.
      if (_started) {
        _fittedRoute = route;
      } else if (!identical(route, _fittedRoute)) {
        final bounds = route.renderableBounds;
        if (bounds != null) {
          _fittedRoute = route;
          _routeOverviewActive = true;
          await fitRouteBounds(bounds);
          WalkingNavigationDiagnostics.record('route_camera_fitted');
        }
      }
      WalkingNavigationDiagnostics.record('route_visually_ready');
    }
  }

  static const Map<String, dynamic> _emptyFeatureCollection = <String, dynamic>{
    'type': 'FeatureCollection',
    'features': <Object>[],
  };
}

class _WalkingRouteRenderRequest {
  const _WalkingRouteRenderRequest({
    required this.manager,
    required this.revision,
    required this.route,
    required this.visible,
    required this.styleEpoch,
  });

  final MapLayersManager manager;
  final int revision;
  final WalkingRoute? route;
  final bool visible;
  final int styleEpoch;
}

/// The map's one subscription to the visitor's position. It listens while the
/// map is shown: hidden it pauses, and one that ended starts again with the map.
class WalkingNavigationLocationCoordinator {
  WalkingNavigationLocationCoordinator(
    this.locationApi, {
    required this.isShown,
    required this.onFix,
    required this.onError,
    this.onEnded,
  });

  final WalkingLocationApi locationApi;
  final bool Function() isShown;
  final void Function(WalkingLocationFix fix) onFix;
  final void Function(Object error) onError;
  final void Function()? onEnded;
  StreamSubscription<WalkingLocationFix>? _subscription;
  bool _wanted = false;

  bool get isRunning => _subscription?.isPaused == false;

  void start() {
    _wanted = true;
    resume();
  }

  void resume() {
    if (!_wanted || !isShown()) return;
    if (_subscription?.isPaused == true) _subscription!.resume();
    if (_subscription != null) return;
    late final StreamSubscription<WalkingLocationFix> subscription;
    void ended() {
      unawaited(subscription.cancel());
      if (!identical(_subscription, subscription)) return;
      _subscription = null;
      onEnded?.call();
    }

    subscription = locationApi.liveFixes().listen(
      onFix,
      onError: (Object error) {
        onError(error);
        ended();
      },
      onDone: ended,
    );
    _subscription = subscription;
  }

  /// Once only: a stream counts its pauses.
  void pause() {
    if (isRunning) _subscription!.pause();
  }

  Future<void> stop() async {
    _wanted = false;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }
}
