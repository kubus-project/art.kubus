import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../config/config.dart';
import '../features/map/map_view_mode_prefs.dart';
import '../features/map/capabilities/kubus_map_capabilities.dart';
import '../features/map/shared/map_spatial_framing.dart';
import '../services/map_style_service.dart';
import '../services/webgl_context_helper.dart';
import '../services/web_maplibre_runtime.dart';
import '../l10n/app_localizations.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/map_touch_witness.dart';
import '../utils/maplibre_style_utils.dart';
import '../services/large_canvas_hold.dart';
import 'common/kubus_offset_block.dart';
import 'common/kubus_pointer_shield.dart';
import 'common/kubus_problem_line.dart';
import 'map/map_still_loading.dart';

/// What [ArtMapView]'s style-load watchdog should do when it fires.
enum MapStyleTimeoutOutcome {
  /// The style already loaded, a fallback already ran, or the browser is still
  /// recovering a lost WebGL context — do nothing.
  ignore,

  /// The map never produced a controller, so there is nothing to swap a
  /// fallback style onto. Surface the error card + retry button instead of
  /// leaving a blank canvas up forever.
  failWithoutFallback,

  /// The map exists but never reported a loaded style — show the error card and
  /// try the bundled fallback style.
  failAndFallback,

  /// The web map is still fetching its tiles: a slow connection, not a failure.
  keepWaiting,
}

/// Shared MapLibre layer used by both mobile and desktop map screens.
///
/// UI overlays (filters, marker cards, discovery progress, etc.) remain
/// Flutter widgets layered above this view.
///
/// The native MapLibre compass is enabled by default on mobile platforms
/// (Android/iOS) for bearing reset functionality. On web, we use the
/// MapLibre GL JS NavigationControl added via JavaScript instead.
class ArtMapView extends StatefulWidget {
  const ArtMapView({
    super.key,
    required this.initialCenter,
    required this.initialZoom,
    this.initialTilt,
    this.initialBearing,
    required this.minZoom,
    required this.maxZoom,
    this.zoomLimits,
    required this.isDarkMode,
    required this.styleAsset,
    required this.onMapCreated,
    this.hasOwnCredits = false,
    this.onStyleLoaded,
    this.onStyleReloading,
    this.onStyleFailure,
    this.onCameraMove,
    this.onCameraIdle,
    this.onMapClick,
    this.onMapLongClick,
    this.rotateGesturesEnabled = true,
    this.scrollGesturesEnabled = true,
    this.zoomGesturesEnabled = true,
    this.tiltGesturesEnabled = true,
    this.compassEnabled,
    this.webResizeRecoveryToken = 0,
    this.styleResolverForTest,
  });

  final ll.LatLng initialCenter;
  final double initialZoom;

  /// The camera's tilt and turn when the view is made; the preference's
  /// opening view when not given.
  final double? initialTilt;
  final double? initialBearing;
  final double minZoom;
  final double maxZoom;

  /// Where the view says which zoom limits it enforces.
  final ValueNotifier<({double min, double max})>? zoomLimits;
  final bool isDarkMode;
  final String styleAsset;

  final void Function(ml.MapLibreMapController controller) onMapCreated;

  /// The page shows its own "Map credits". The round button that the map
  /// library draws on a phone would stand a second time, half under our
  /// controls, and it cannot be switched off: it is laid beside the map. On
  /// the web `web/index.html` hides it.
  final bool hasOwnCredits;
  final VoidCallback? onStyleLoaded;

  /// Called when this view determines that its style or platform view failed
  /// to start. Ordinary map screens keep their existing error and fallback UI;
  /// short-lived previews can replace the view with their local drawing.
  final ValueChanged<String>? onStyleFailure;

  /// Called right before this view swaps the style on a live map (theme
  /// change, fallback). Everything the app installed on the old style is about
  /// to vanish, so owners must stop addressing it until [onStyleLoaded].
  final VoidCallback? onStyleReloading;
  final void Function(ml.CameraPosition position)? onCameraMove;
  final VoidCallback? onCameraIdle;

  final void Function(math.Point<double> point, ll.LatLng latLng)? onMapClick;
  final void Function(math.Point<double> point, ll.LatLng latLng)?
      onMapLongClick;

  final bool rotateGesturesEnabled;
  final bool scrollGesturesEnabled;
  final bool zoomGesturesEnabled;
  final bool tiltGesturesEnabled;

  /// Whether to show the native MapLibre compass. If null (default), the
  /// compass is enabled on mobile platforms (Android/iOS) and disabled on
  /// web (where we use the JS NavigationControl instead).
  final bool? compassEnabled;

  /// Increment this value when the parent wants the shared map view to run the
  /// web resize recovery path after route/tab/overlay visibility changes.
  final int webResizeRecoveryToken;

  @visibleForTesting
  final Future<String> Function()? styleResolverForTest;

  /// Whether a tap on the map belongs to somebody else: something is open in
  /// front of it, it is only a picture of a place inside a button, or its own
  /// Retry stands over it.
  static bool yieldsTaps({
    required bool routeIsCurrent,
    required bool takesTapsOrGestures,
    required bool styleFailed,
  }) =>
      !routeIsCurrent || !takesTapsOrGestures || styleFailed;

  /// Test-only helper used by widget/service tests to validate the style-ready
  /// gating logic.
  ///
  /// This is intentionally a pure function with no widget state access.
  /// Where the library's own credits button stands, from the lower left corner.
  @visibleForTesting
  static math.Point<double>? libraryCreditsMargins({
    required bool hasOwnCredits,
  }) =>
      hasOwnCredits ? const math.Point<double>(-610, 0) : null;

  @visibleForTesting
  static bool isStyleReadyForTest({
    required bool styleLoaded,
    required bool styleFailed,
    required bool pendingStyleApply,
  }) {
    return styleLoaded && !styleFailed && !pendingStyleApply;
  }

  /// How many more timeouts the web map may take before it counts as failed.
  @visibleForTesting
  static const int webStyleWaits = 4;

  /// Decides what the style-load watchdog does when it fires.
  ///
  /// Kept pure so the "platform view never initialized" path is testable: when
  /// `MapLibreMap.onPlatformViewCreated` throws inside `initPlatform(...)` it
  /// never invokes `onMapCreated`, so [ArtMapView] never receives a controller
  /// and cannot apply a fallback style. That case must still surface the error
  /// card rather than hang on a blank canvas.
  @visibleForTesting
  static MapStyleTimeoutOutcome styleTimeoutOutcomeForTest({
    required bool styleLoaded,
    required bool didFallback,
    required bool isWeb,
    required bool webGLRecovering,
    required bool hasController,
    int waits = 0,
  }) {
    if (styleLoaded) return MapStyleTimeoutOutcome.ignore;
    if (didFallback) return MapStyleTimeoutOutcome.ignore;
    // WebGL loss is transient; the recovery path re-arms the watchdog.
    if (isWeb && webGLRecovering) return MapStyleTimeoutOutcome.ignore;
    if (!hasController) return MapStyleTimeoutOutcome.failWithoutFallback;
    // On the web a style counts as loaded only once every tile in view is
    // there, so a slow connection alone takes longer than one timeout.
    if (isWeb && waits < webStyleWaits) {
      return MapStyleTimeoutOutcome.keepWaiting;
    }
    return MapStyleTimeoutOutcome.failAndFallback;
  }

  /// Whether a manual retry from the error card must force the MapLibre
  /// platform view to be recreated (by changing its widget key) rather than
  /// just re-applying a style to the existing controller.
  ///
  /// True exactly when there is no controller: `initPlatform` failed before
  /// `onMapCreated` ever fired, so there is nothing to call `setStyle` on,
  /// and rebuilding with the same key would keep the failed platform view
  /// alive — the retry button would then only hide the error card until the
  /// next watchdog timeout instead of actually retrying.
  @visibleForTesting
  static bool retryRequiresMapRecreation({required bool hasController}) =>
      !hasController;

  /// Web-only policy for MapLibre's `preserveDrawingBuffer`.
  ///
  /// Mobile browsers are more prone to compositing artifacts ("burn-in"/trail
  /// frames where overlay UI appears baked into the map canvas) when this is
  /// enabled, so we force it off on Android/iOS web even if the feature flag
  /// is enabled.
  @visibleForTesting
  static bool shouldUseWebPreserveDrawingBufferForTest({
    required bool isWeb,
    required TargetPlatform platform,
    required bool featureEnabled,
  }) {
    if (!isWeb || !featureEnabled) return false;
    return !LargeCanvasHold.isMobileWeb(isWeb: isWeb, platform: platform);
  }

  /// The flat ground the map stands on until its style arrives.
  static Color loadingGround({required bool isDarkMode}) {
    if (isDarkMode) {
      return Color.lerp(
            KubusColors.backgroundDark,
            KubusColors.primaryVariantDark,
            0.10,
          ) ??
          KubusColors.backgroundDark;
    }

    return Color.lerp(
          KubusColors.backgroundLight,
          KubusGradients.animatedLightColors[2],
          0.55,
        ) ??
        KubusColors.backgroundLight;
  }

  @visibleForTesting
  static Color mapLoadingBackdropColorForTest({required bool isDarkMode}) =>
      loadingGround(isDarkMode: isDarkMode);

  /// Backdrop color used for transient WebGL recovery UI.
  ///
  /// This intentionally reuses the same dark/teal map-loading tone so the
  /// recovery state feels like a rendering transition rather than an error.
  @visibleForTesting
  static Color mapWebGLRecoveryBackdropColorForTest({
    required bool isDarkMode,
  }) {
    return mapLoadingBackdropColorForTest(isDarkMode: isDarkMode);
  }

  @visibleForTesting
  static bool shouldShowWebGLRecoveryOverlayForTest({
    required bool webGLRecovering,
    required bool styleFailed,
  }) {
    // Only show recovery UI for transient WebGL loss. If a real style failure
    // is present, the style error UI should take precedence.
    return webGLRecovering && !styleFailed;
  }

  @visibleForTesting
  static bool shouldShowStyleErrorOverlayForTest({
    required bool styleFailed,
  }) {
    // Style errors are independent of WebGL recovery state.
    return styleFailed;
  }

  @override
  State<ArtMapView> createState() => _ArtMapViewState();
}

class _ArtMapViewState extends State<ArtMapView> {
  static int _debugLiveInstances = 0;
  static int _debugMapCreateSeq = 0;

  Future<String>? _resolvedStyleFuture;
  String? _resolvedStyleString;
  Color? _familyGroundColor;
  String? _familyGroundColorHex;
  String? _resolvedStyleAsset;
  bool? _resolvedStyleIsDarkMode;
  String? _resolvedStyleGroundColorHex;
  ml.MapLibreMapController? _controller;
  Size? _lastWebLayoutSize;
  Timer? _webResizeDebounce;

  /// Set to `true` once [deactivate] fires; prevents late callbacks from
  /// touching the [_controller] after the widget is going away.
  bool _disposed = false;

  // Web: repeated layout changes (side panels, route transitions) can trigger a
  // storm of resize calls. This is costly across browsers; on some engines it
  // can cause noticeable startup jank. We adapt the debounce based on how
  // quickly layout sizes are changing.
  int _lastWebLayoutChangeMs = 0;
  int _webResizeDebounceMs = 16;

  // Web: force-resize is heavier than resize; throttle to avoid double-calls
  // across lifecycle hooks (map created + style loaded).
  int _lastWebForceResizeMs = 0;
  int _webResizeRecoveryCount = 0;
  int _webResizeCallCount = 0;
  int _webForceResizeCallCount = 0;

  int _styleRequestId = 0;
  bool _pendingStyleApply = false;
  bool _mapCreated = false;
  int? _debugMapId;

  // Bumped on retry when the platform view never produced a controller (i.e.
  // `initPlatform` failed before `onMapCreated`). The MapLibreMap widget's key
  // is derived from this, so bumping it forces Flutter to tear down and
  // recreate the platform view instead of rebuilding in place; a rebuild with
  // the same key would keep the failed view alive and retry would never do
  // anything but hide the error card until the next timeout.
  int _mapViewEpoch = 0;

  Timer? _styleLoadTimer;
  bool _styleWatchdogArmed = false;
  bool _styleLoaded = false;
  bool _didFallback = false;
  bool _styleFailed = false;
  int _styleWaits = 0;
  Stopwatch? _styleStopwatch;
  bool _webGLHealthy = true;
  bool _webGLRecovering = false;
  late Future<void> _webRuntimeReady;
  bool _webRuntimeFailed = false;

  @override
  void initState() {
    super.initState();
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    final isWidgetTest = bindingName.contains('TestWidgetsFlutterBinding') ||
        bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    if (kIsWeb && !isWidgetTest) {
      _awaitWebRuntime();
    } else {
      _webRuntimeReady = Future<void>.value();
    }

    assert(() {
      _debugLiveInstances += 1;
      AppConfig.debugPrint(
        'ArtMapView: instance mounted (live=$_debugLiveInstances)',
      );
      return true;
    }());
    if (kIsWeb) {
      MapTouchWitness.watch();
      _webGLHealthy = webGLContextHealthy.value;
      _webGLRecovering = !_webGLHealthy;
      webGLContextHealthy.addListener(_handleWebGLHealthChanged);
    }
  }

  /// The web map's own script. Without it there is no map to report anything,
  /// so a request that got lost is said here, and Retry asks for it again.
  void _awaitWebRuntime() {
    final ready = ensureWebMapLibreRuntimeReady();
    _webRuntimeReady = ready;
    ready.then<void>((_) {}, onError: (Object error) {
      if (!mounted || _disposed || !identical(_webRuntimeReady, ready)) return;
      AppConfig.debugPrint('ArtMapView: map runtime failed: $error');
      _webRuntimeFailed = true;
      _markStyleFailure('The map runtime did not load.', force: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ground = KubusFamilyColors.of(context).ground;
    if (_familyGroundColor == ground) return;
    _familyGroundColor = ground;
    _familyGroundColorHex = MapLibreStyleUtils.hexRgb(ground);
    _resolveAndApplyStyleIfChanged();
    _scheduleGroundColorSync();
  }

  /// A globe leaves space around the sphere; give it the theme's ground
  /// instead of the static boot colour so light and dark both read as intended.
  void _scheduleGroundColorSync() {
    if (!kIsWeb || !KubusMapCapabilities.current.supportsGlobe) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _disposed) return;
      final ground = _familyGroundColor;
      if (ground == null) return;
      setWebMapGroundColor(ground.toARGB32());
    });
  }

  @override
  void didUpdateWidget(covariant ArtMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.styleAsset != widget.styleAsset ||
        oldWidget.isDarkMode != widget.isDarkMode) {
      _scheduleGroundColorSync();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _disposed) return;
        _resolveAndApplyStyleIfChanged();
      });
    }

    if (kIsWeb &&
        oldWidget.webResizeRecoveryToken != widget.webResizeRecoveryToken &&
        _controller != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestWebResizeRecovery(reason: 'externalRecovery');
      });
    }
  }

  @override
  void deactivate() {
    // Mark inactive early (top-down) so callbacks that fire during child
    // disposal (MapLibre plugin removing the platform view) see this flag
    // and bail out instead of touching the already-disposed controller.
    _disposed = true;
    _styleLoadTimer?.cancel();
    _styleLoadTimer = null;
    _webResizeDebounce?.cancel();
    _webResizeDebounce = null;
    _controller = null;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    // A state can be deactivated and reinserted (e.g. GlobalKey reparenting)
    // without being disposed. Re-enable callbacks in that case.
    _disposed = false;
  }

  @override
  void dispose() {
    // Timers were already cancelled in deactivate; null-guard for safety.
    _styleLoadTimer?.cancel();
    _styleLoadTimer = null;
    _webResizeDebounce?.cancel();
    _webResizeDebounce = null;
    // Do NOT call controller.dispose() here. The MapLibre plugin's own
    // State.dispose() disposes the controller when the platform view is
    // removed. Calling dispose again causes "used after being disposed".
    _controller = null;
    if (kIsWeb) {
      webGLContextHealthy.removeListener(_handleWebGLHealthChanged);
      if (kDebugMode &&
          (_webResizeRecoveryCount > 0 ||
              _webResizeCallCount > 0 ||
              _webForceResizeCallCount > 0)) {
        AppConfig.debugPrint(
          'ArtMapView: web resize stats '
          'recoveries=$_webResizeRecoveryCount '
          'resizeCalls=$_webResizeCallCount '
          'forceResizeCalls=$_webForceResizeCallCount',
        );
      }
    }
    assert(() {
      _debugLiveInstances = math.max(0, _debugLiveInstances - 1);
      AppConfig.debugPrint(
        'ArtMapView: instance disposed (live=$_debugLiveInstances)',
      );
      return true;
    }());
    super.dispose();
  }

  void _handleWebGLHealthChanged() {
    if (!mounted || _disposed) return;
    final healthy = webGLContextHealthy.value;
    if (_webGLHealthy == healthy) return;
    _webGLHealthy = healthy;

    if (!healthy) {
      // WebGL loss is transient. Do not convert it into a map style failure.
      // Also pause the style load timeout while the browser is recovering,
      // otherwise we can incorrectly trigger fallback/retry paths.
      _styleLoadTimer?.cancel();
      _styleLoadTimer = null;
      if (!_webGLRecovering) {
        setState(() {
          _webGLRecovering = true;
        });
      }
      return;
    }

    if (_webGLRecovering) {
      setState(() {
        _webGLRecovering = false;
      });
    }

    // If the style is still pending, restart the style health check now that
    // WebGL is healthy again.
    if (!_styleLoaded && !_didFallback && !_styleFailed) {
      _startStyleHealthCheck();
    }

    if (_pendingStyleApply && _controller != null) {
      _pendingStyleApply = false;
      _resetStyleLoadState();
      _startStyleHealthCheck();
      unawaited(_applyStyleToController());
    }

    _requestWebResizeRecovery(reason: 'webGLRecovered');
  }

  void _handleWebLayoutChanged(Size size) {
    if (!kIsWeb || _disposed) return;
    if (size.width.isNaN ||
        size.height.isNaN ||
        !size.width.isFinite ||
        !size.height.isFinite) {
      return;
    }
    if (size.width <= 1 || size.height <= 1) return;
    if (_lastWebLayoutSize == size) return;
    _lastWebLayoutSize = size;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deltaMs =
        _lastWebLayoutChangeMs == 0 ? 999999 : (nowMs - _lastWebLayoutChangeMs);
    _lastWebLayoutChangeMs = nowMs;

    // If layout is churning rapidly, back off from 60fps resizing.
    // Keep it discrete so we don't oscillate.
    _webResizeDebounceMs = deltaMs < 120 ? 66 : 16;

    // Debounce: this can be called repeatedly during animated layout changes
    // (e.g., opening the desktop sidebar). MapLibre GL JS requires an explicit
    // resize to correctly re-measure its canvas within the container.
    _scheduleResizeWebMap();
  }

  void _scheduleResizeWebMap() {
    _webResizeDebounce?.cancel();
    final debounce = Duration(milliseconds: _webResizeDebounceMs);
    _webResizeDebounce = Timer(debounce, () {
      if (!mounted || _disposed) return;
      final controller = _controller;
      if (controller == null) return;
      try {
        _webResizeCallCount += 1;
        controller.resizeWebMap();
      } catch (e, st) {
        AppConfig.debugPrint('ArtMapView: resizeWebMap failed: $e');
        if (kDebugMode) {
          AppConfig.debugPrint('ArtMapView: resizeWebMap stack: $st');
        }
      }
    });
  }

  void _requestWebResizeRecovery({required String reason}) {
    if (!kIsWeb || !mounted || _disposed) return;
    final controller = _controller;
    if (controller == null) return;
    _webResizeRecoveryCount += 1;
    _forceResizeWebMapThrottled(controller, reason: reason);
    _scheduleResizeWebMap();
  }

  void _forceResizeWebMapThrottled(
    ml.MapLibreMapController controller, {
    required String reason,
  }) {
    if (!kIsWeb) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastWebForceResizeMs < 250) return;
    _lastWebForceResizeMs = nowMs;

    try {
      _webForceResizeCallCount += 1;
      controller.forceResizeWebMap();
    } catch (e, st) {
      AppConfig.debugPrint(
          'ArtMapView: forceResizeWebMap failed ($reason): $e');
      if (kDebugMode) {
        AppConfig.debugPrint('ArtMapView: forceResizeWebMap stack: $st');
      }
    }
  }

  bool _refreshStyleFuture() {
    final groundColorHex = _familyGroundColorHex;
    if (groundColorHex == null ||
        (_resolvedStyleAsset == widget.styleAsset &&
            _resolvedStyleIsDarkMode == widget.isDarkMode &&
            _resolvedStyleGroundColorHex == groundColorHex)) {
      return false;
    }
    _resolvedStyleAsset = widget.styleAsset;
    _resolvedStyleIsDarkMode = widget.isDarkMode;
    _resolvedStyleGroundColorHex = groundColorHex;
    final future = widget.styleResolverForTest?.call() ??
        MapStyleService.resolveStyleString(
          widget.styleAsset,
          globe: KubusMapCapabilities.current.supportsGlobe,
          isDarkMode: widget.isDarkMode,
          groundColorHex: groundColorHex,
        );
    _resolvedStyleFuture = future;
    future.then((resolved) {
      if (!mounted || _disposed) return;
      if (_resolvedStyleFuture != future) return;
      if (_resolvedStyleString == resolved) return;
      setState(() {
        _resolvedStyleString = resolved;
      });
    }).catchError((e, st) {
      if (!mounted || _disposed || _resolvedStyleFuture != future) return;
      _resolvedStyleFuture = null;
      _resolvedStyleAsset = null;
      _resolvedStyleIsDarkMode = null;
      _resolvedStyleGroundColorHex = null;
      AppConfig.debugPrint('ArtMapView: resolveStyleString failed: $e');
      if (kDebugMode) {
        AppConfig.debugPrint('ArtMapView: resolveStyleString stack: $st');
      }
      _markStyleFailure('Failed to resolve map style.');
    });
    return true;
  }

  void _resolveAndApplyStyleIfChanged() {
    if (!_refreshStyleFuture()) return;
    _pendingStyleApply = _controller != null && !_styleLoaded;
    if (_controller != null && _styleLoaded) {
      _resetStyleLoadState();
      _startStyleHealthCheck();
      unawaited(_applyStyleToController());
    }
  }

  void _resetStyleLoadState() {
    _styleLoadTimer?.cancel();
    _styleWatchdogArmed = false;
    _styleLoaded = false;
    _didFallback = false;
    _styleFailed = false;
    _styleWaits = 0;
    _styleRequestId++;
    _styleStopwatch = Stopwatch()..start();
  }

  void _markStyleFailure(String reason, {bool force = false}) {
    if (!mounted || _disposed) return;
    if (!force && _styleLoaded) return;
    if (kIsWeb && _webGLRecovering && !force) {
      // WebGL loss is transient; do not permanently classify this as a style
      // failure while the browser is still recovering.
      return;
    }
    final wasFailed = _styleFailed;
    setState(() {
      _styleFailed = true;
    });
    if (!wasFailed) widget.onStyleFailure?.call(reason);
  }

  Future<void> _attemptFallbackStyle() async {
    if (_didFallback || _disposed) return;

    final controller = _controller;
    if (controller == null) return;

    _didFallback = true;
    final requestId = _styleRequestId;

    final fallbackRef = MapStyleService.devFallbackEnabled
        ? MapStyleService.devFallbackStyleUrl
        : MapStyleService.fallbackStyleRef(isDarkMode: widget.isDarkMode);

    // The replacement style draws the same map; nobody needs to be told.
    AppConfig.debugPrint('ArtMapView: using the fallback map style');

    try {
      final groundColorHex = _familyGroundColorHex;
      if (groundColorHex == null) return;
      final resolved = await MapStyleService.resolveStyleString(
        fallbackRef,
        globe: KubusMapCapabilities.current.supportsGlobe,
        isDarkMode: widget.isDarkMode,
        groundColorHex: groundColorHex,
      );
      if (!mounted || _disposed || requestId != _styleRequestId) return;
      if (_controller == null) return;
      widget.onStyleReloading?.call();
      await controller.setStyle(resolved);
    } catch (e, st) {
      AppConfig.debugPrint('ArtMapView: failed to apply fallback style: $e');
      if (kDebugMode) {
        AppConfig.debugPrint('ArtMapView: fallback style stack: $st');
      }
    }
  }

  Future<void> _applyStyleToController() async {
    final controller = _controller;
    final future = _resolvedStyleFuture;
    if (controller == null || future == null || _disposed) return;

    final requestId = _styleRequestId;
    // Light, dark and light again: only the newest read counts. The map was
    // never given this one, so no style callback would bring the newest in.
    bool giveWayToNewerRead() {
      final newest = _resolvedStyleFuture;
      if (newest == null || newest == future) return false;
      _pendingStyleApply = false;
      unawaited(_applyStyleToController());
      return true;
    }

    try {
      final styleString = await future;
      if (!mounted || _disposed) return;
      if (requestId != _styleRequestId) return;
      if (_controller == null || giveWayToNewerRead()) return;
      widget.onStyleReloading?.call();
      await controller.setStyle(styleString);
    } catch (e, st) {
      if (!mounted || _disposed || requestId != _styleRequestId) return;
      if (giveWayToNewerRead()) return;
      AppConfig.debugPrint(
          'ArtMapView: failed to apply style via setStyle: $e');
      if (kDebugMode) {
        AppConfig.debugPrint('ArtMapView: setStyle stack: $st');
      }
      if (kIsWeb && _webGLRecovering) {
        // During WebGL recovery, setStyle can fail for transient reasons.
        // Defer any failure UI and retry once WebGL is healthy.
        _pendingStyleApply = true;
        return;
      }
      _markStyleFailure('Failed to apply map style.');
      unawaited(_attemptFallbackStyle());
    }
  }

  void _startStyleHealthCheck() {
    _styleLoadTimer?.cancel();
    _styleWatchdogArmed = true;
    _styleLoadTimer = Timer(MapStyleService.styleLoadTimeout, () {
      if (!mounted || _disposed) return;

      final outcome = ArtMapView.styleTimeoutOutcomeForTest(
        styleLoaded: _styleLoaded,
        didFallback: _didFallback,
        isWeb: kIsWeb,
        webGLRecovering: _webGLRecovering,
        hasController: _controller != null,
        waits: _styleWaits,
      );

      switch (outcome) {
        case MapStyleTimeoutOutcome.ignore:
          return;
        case MapStyleTimeoutOutcome.keepWaiting:
          _styleWaits++;
          _startStyleHealthCheck();
          return;
        case MapStyleTimeoutOutcome.failWithoutFallback:
          AppConfig.debugPrint(
              'ArtMapView: map never initialized within style load timeout');
          _markStyleFailure('Map failed to load.');
          return;
        case MapStyleTimeoutOutcome.failAndFallback:
          _markStyleFailure('Map style failed to load.');
          // On the web the bundled style is the one already in use: applying
          // it again would only throw away the tiles that did arrive.
          if (kIsWeb &&
              widget.styleAsset ==
                  MapStyleService.fallbackStyleRef(
                      isDarkMode: widget.isDarkMode)) {
            return;
          }
          AppConfig.debugPrint(
              'ArtMapView: style load timeout; switching to fallback');
          unawaited(_attemptFallbackStyle());
          return;
      }
    });
  }

  /// A globe must keep filling the view: below this zoom it would shrink into
  /// a small ball in an empty field. The flat map keeps its own minimum.
  /// Quantised so a resize does not rewrite the option per pixel.
  double _minZoomFor(Size size) => KubusMapCapabilities.current.supportsGlobe
      ? (MapSpatialFraming.globeMinZoomFor(size) * 20).roundToDouble() / 20
      : widget.minZoom;

  void _publishZoomLimits(Size size) {
    final target = widget.zoomLimits;
    if (target == null) return;
    final next = (min: _minZoomFor(size), max: widget.maxZoom);
    if (target.value == next) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) target.value = next;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          _publishZoomLimits(box.biggest);
          return _buildView(context);
        },
      );

  Widget _buildView(BuildContext context) {
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    final isWidgetTest = bindingName.contains('TestWidgetsFlutterBinding') ||
        bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    final Widget view;
    if (isWidgetTest) {
      view = const SizedBox.expand(
        child: ColoredBox(
          key: Key('art_map_view_test_placeholder'),
          color: Colors.transparent,
        ),
      );
    } else if (kIsWeb) {
      view = FutureBuilder<void>(
        future: _webRuntimeReady,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError) {
            return _buildMapLibre(context);
          }
          return SizedBox.expand(
            child: ColoredBox(color: _mapLoadingBackdropColor()),
          );
        },
      );
    } else {
      view = _buildMapLibre(context);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        view,
        if (ArtMapView.shouldShowStyleErrorOverlayForTest(
          styleFailed: _styleFailed,
        ))
          _styleFailureOverlay(context)
        else if (!isWidgetTest && !_styleLoaded && !_webGLRecovering)
          const Positioned.fill(child: MapStillLoading()),
      ],
    );
  }

  Widget _styleFailureOverlay(BuildContext context) => Positioned.fill(
        child: ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: MapWaitingPlace(
            child: KubusProblemLine(
              AppLocalizations.of(context)!.commonDidNotLoad,
              retryLabel: AppLocalizations.of(context)!.commonRetry,
              onRetry: _retryStyle,
            ),
          ),
        ),
      );

  void _retryStyle() {
    if (!mounted) return;
    final needsRecreate = ArtMapView.retryRequiresMapRecreation(
      hasController: _controller != null,
    );
    final runtimeFailed = _webRuntimeFailed;
    setState(() {
      _styleFailed = false;
      if (runtimeFailed) {
        _webRuntimeFailed = false;
        _awaitWebRuntime();
      }
      if (needsRecreate) {
        _mapViewEpoch += 1;
      }
    });
    _resetStyleLoadState();
    _refreshStyleFuture();
    // Without the script there is no map yet; building one arms the watchdog.
    if (!runtimeFailed) _startStyleHealthCheck();
    // A fresh platform view reports its own style through onMapCreated. With a
    // controller, apply the read there.
    if (!needsRecreate) {
      unawaited(_applyStyleToController());
    }
  }

  Widget _buildMapLibre(BuildContext context) {
    final resolved = _resolvedStyleString;

    // MapLibre is a platform view; in a loose Stack it can end up with a 0-size
    // layout. SizedBox.expand guarantees fullscreen rendering for our map screens.
    if (resolved == null) {
      return SizedBox.expand(
        child: ColoredBox(color: _mapLoadingBackdropColor()),
      );
    }

    // Arm the style watchdog as soon as the platform view is about to be
    // created rather than waiting for `onMapCreated`: platform init can fail
    // before `onMapCreated` is ever invoked, and previously nothing would then
    // ever time out, so the map hung on a blank canvas with no error card.
    // `_startStyleHealthCheck()` is idempotent-guarded via `_styleWatchdogArmed`
    // so rebuilds do not keep restarting the timeout window.
    if (!_styleWatchdogArmed) {
      _startStyleHealthCheck();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _handleWebLayoutChanged(
          Size(constraints.maxWidth, constraints.maxHeight),
        );

        // Capture the epoch this specific platform view was built under. A
        // retry that bumps `_mapViewEpoch` disposes this widget but cannot
        // cancel MapLibre's in-flight `initPlatform`; if that original
        // initialization was merely slow (not actually failed) and completes
        // after the replacement view, its callbacks must be recognized as
        // stale and ignored rather than overwriting state that now belongs
        // to the newer view.
        final viewEpoch = _mapViewEpoch;
        final effectiveMinZoom =
            _minZoomFor(Size(constraints.maxWidth, constraints.maxHeight));
        return SizedBox.expand(
          child: Stack(
            children: [
              MapTouchArea(
                  child: ml.MapLibreMap(
                key: ValueKey<String>('art_map_view_maplibre-$_mapViewEpoch'),
                styleString: resolved,
                // MapLibre is a platform view on all supported targets (incl.
                // web via MapLibre GL JS). Leaving this null can cause the
                // platform view to eagerly claim all gestures, making Flutter
                // overlays (search, buttons, dropdowns) appear but not receive
                // taps/clicks.
                //
                // Use an explicit empty set so the map only receives gestures
                // that are not claimed by Flutter overlays.
                gestureRecognizers: const <Factory<
                    OneSequenceGestureRecognizer>>{},
                initialCameraPosition: ml.CameraPosition(
                  target: ml.LatLng(
                    widget.initialCenter.latitude,
                    widget.initialCenter.longitude,
                  ),
                  zoom: widget.initialZoom,
                  tilt: widget.initialTilt ?? MapViewModePrefs.initialPitch,
                  bearing:
                      widget.initialBearing ?? MapViewModePrefs.initialBearing,
                ),
                // Preserve the WebGL drawing buffer to improve context stability
                // in some environments, but can significantly hurt performance.
                // Keep it off by default and enable only when needed.
                webPreserveDrawingBuffer:
                    ArtMapView.shouldUseWebPreserveDrawingBufferForTest(
                  isWeb: kIsWeb,
                  platform: defaultTargetPlatform,
                  featureEnabled:
                      AppConfig.isFeatureEnabled('mapWebPreserveDrawingBuffer'),
                ),
                // We don't use the plugin's annotation managers (we manage sources/layers
                // directly). Disabling them avoids plugin-managed sources being added
                // during style swaps, which can cause platform errors.
                annotationOrder: const <ml.AnnotationType>[],
                minMaxZoomPreference: ml.MinMaxZoomPreference(
                  effectiveMinZoom,
                  widget.maxZoom,
                ),
                rotateGesturesEnabled: widget.rotateGesturesEnabled,
                scrollGesturesEnabled: widget.scrollGesturesEnabled,
                zoomGesturesEnabled: widget.zoomGesturesEnabled,
                tiltGesturesEnabled: widget.tiltGesturesEnabled,
                // Use explicit value if provided, otherwise enable compass on
                // mobile (for native CompassView) and disable on web (JS
                // NavigationControl handles it via webgl_context_handler.js).
                compassEnabled: widget.compassEnabled ?? !kIsWeb,
                attributionButtonPosition: widget.hasOwnCredits
                    ? ml.AttributionButtonPosition.bottomLeft
                    : null,
                attributionButtonMargins: ArtMapView.libraryCreditsMargins(
                  hasOwnCredits: widget.hasOwnCredits,
                ),
                myLocationEnabled: false,
                onMapCreated: (controller) {
                  if (_disposed) {
                    // Widget is going away; don't attach this controller.
                    return;
                  }
                  if (viewEpoch != _mapViewEpoch) {
                    // A retry superseded this view before its (slow, not
                    // actually failed) initialization finished. Ignore the
                    // stale callback instead of overwriting the controller
                    // for the view that replaced it.
                    AppConfig.debugPrint(
                      'ArtMapView: ignoring onMapCreated from superseded '
                      'view epoch $viewEpoch (current: $_mapViewEpoch)',
                    );
                    return;
                  }
                  assert(() {
                    if (_mapCreated) {
                      AppConfig.debugPrint(
                        'ArtMapView: duplicate onMapCreated for same State; replacing controller reference',
                      );
                    }
                    _mapCreated = true;
                    _debugMapId = ++_debugMapCreateSeq;
                    return true;
                  }());
                  _controller = controller;
                  _resetStyleLoadState();
                  _startStyleHealthCheck();
                  AppConfig.debugPrint(
                    'ArtMapView: map created (id=$_debugMapId, style="$resolved", platform=${defaultTargetPlatform.name}, web=$kIsWeb)',
                  );
                  widget.onMapCreated(controller);
                  if (kIsWeb) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (_controller != controller) return;
                      _requestWebResizeRecovery(reason: 'mapCreated');
                    });
                  }
                },
                onStyleLoadedCallback: () {
                  if (_disposed) return;
                  if (viewEpoch != _mapViewEpoch) return;
                  _styleStopwatch?.stop();
                  _styleLoadTimer?.cancel();
                  final elapsedMs = _styleStopwatch?.elapsedMilliseconds;
                  if (elapsedMs != null) {
                    AppConfig.debugPrint(
                        'ArtMapView: style loaded in ${elapsedMs}ms');
                  } else {
                    AppConfig.debugPrint('ArtMapView: style loaded');
                  }
                  if (kIsWeb) {
                    _requestWebResizeRecovery(reason: 'styleLoaded');
                  }
                  if (_pendingStyleApply) {
                    _pendingStyleApply = false;
                    _resetStyleLoadState();
                    _startStyleHealthCheck();
                    unawaited(_applyStyleToController());
                    return;
                  }
                  if (!mounted || _disposed) return;
                  setState(() {
                    _styleLoaded = true;
                    _styleFailed = false;
                  });
                  widget.onStyleLoaded?.call();
                },
                onCameraMove: widget.onCameraMove,
                onCameraIdle: widget.onCameraIdle,
                onMapClick: widget.onMapClick == null
                    ? null
                    : (math.Point<double> point, ml.LatLng latLng) {
                        if (!_styleLoaded || MapTouchWitness.clickIsAnEcho) {
                          return;
                        }
                        widget.onMapClick!(
                          point,
                          ll.LatLng(latLng.latitude, latLng.longitude),
                        );
                      },
                onMapLongClick: widget.onMapLongClick == null
                    ? null
                    : (math.Point<double> point, ml.LatLng latLng) {
                        if (!_styleLoaded || MapTouchWitness.clickIsAnEcho) {
                          return;
                        }
                        widget.onMapLongClick!(
                          point,
                          ll.LatLng(latLng.latitude, latLng.longitude),
                        );
                      },
                trackCameraPosition: true,
              )),
              // On the web the map is a layer of the page and takes every tap
              // that nothing in front of it catches, also through a dialog, a
              // sheet or a menu. Always in the tree, so nothing after it moves.
              Positioned.fill(
                key: const ValueKey<String>('art_map_view_tap_shield'),
                child: KubusPointerShield(
                  intercepting: kIsWeb &&
                      ArtMapView.yieldsTaps(
                        routeIsCurrent: ModalRoute.isCurrentOf(context) ?? true,
                        takesTapsOrGestures: _takesTapsOrGestures,
                        styleFailed: _styleFailed,
                      ),
                  child: const SizedBox.expand(),
                ),
              ),
              if (ArtMapView.shouldShowWebGLRecoveryOverlayForTest(
                webGLRecovering: _webGLRecovering,
                styleFailed: _styleFailed,
              ))
                // Non-covering recovery indicator. WebGL context loss is usually
                // transient and MapLibre restores its own context, so we must
                // NOT hide the live map behind a full-screen tint (that made the
                // whole map read as a flat green/teal surface on mobile web when
                // a single context-loss/CanvasKit event flipped the health flag).
                // Show a small bottom toast instead and keep the map visible.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: KubusSpace.s21,
                  child: IgnorePointer(
                    ignoring: true,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KubusSpace.s21,
                        ),
                        child: KubusOffsetBlock(
                          child: Padding(
                            padding: const EdgeInsets.all(KubusSpace.s13),
                            child: Text(
                              AppLocalizations.of(context)!.mapComingBack,
                              textAlign: TextAlign.center,
                              style: KubusFamilyType.of(context).small,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  bool get _takesTapsOrGestures =>
      widget.onMapClick != null ||
      widget.onMapLongClick != null ||
      widget.rotateGesturesEnabled ||
      widget.scrollGesturesEnabled ||
      widget.zoomGesturesEnabled ||
      widget.tiltGesturesEnabled;

  Color _mapLoadingBackdropColor() {
    return ArtMapView.mapLoadingBackdropColorForTest(
      isDarkMode: widget.isDarkMode,
    );
  }
}
