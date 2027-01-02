import 'dart:async';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../features/map/shared/map_marker_chrome_occlusion_plan.dart';
import '../../features/map/shared/map_screen_shared_helpers.dart';
import '../../features/map/tutorial/map_tutorial_coordinator.dart';
import '../../services/guest_session_service.dart';
import '../../widgets/tutorial/interactive_tutorial_overlay.dart';
import '../../widgets/tutorial/tutorial_overlay_controller.dart';
import 'map_screen_base.dart';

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

class MapTutorialTargetRectResult {
  const MapTutorialTargetRectResult.ready([this.rect])
      : ready = true,
        reason = 'ready';

  const MapTutorialTargetRectResult.notReady(this.reason)
      : ready = false,
        rect = null;

  final bool ready;
  final String reason;
  final Rect? rect;
}

/// The map tour, on either map.
mixin MapScreenTutorial<T extends MapScreenWidget>
    on State<T>, MapScreenBase<T> {
  /// The tour starts the same way on both maps: the map, then its markers.
  List<MapTutorialStepBinding> mapTutorialOpeningSteps(AppLocalizations l10n) {
    return <MapTutorialStepBinding>[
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
    ];
  }

  late final MapTutorialCoordinator mapTutorialCoordinator;
  TutorialOverlayController? tutorialOverlayController;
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

  // Interactive onboarding tutorial (coach marks)
  final GlobalKey tutorialMapKey = GlobalKey();

  void syncRootTutorialBinding() {
    final controller = tutorialOverlayController;
    if (controller == null) {
      debugMapTutorialBindingLog(
        'skip bind: TutorialOverlayScope unavailable',
      );
      return;
    }

    final shouldBind = mapTabShown && isRouteVisible;
    if (!shouldBind) {
      debugMapTutorialBindingLog(
        'unbind: inactive tab=$mapTabShown route=$isRouteVisible '
        'visible=${mapTutorialCoordinator.visible} '
        'index=${mapTutorialCoordinator.currentIndex} '
        'steps=${mapTutorialCoordinator.steps.length}',
      );
      deactivateRootTutorialOwner(reason: tutorialHiddenReason);
      return;
    }

    debugMapTutorialBindingLog(
      'bind owner=$tutorialOwnerRoute visible=${mapTutorialCoordinator.visible} '
      'index=${mapTutorialCoordinator.currentIndex} '
      'steps=${mapTutorialCoordinator.steps.length}',
    );
    controller.bindDriver(
      tutorialId: 'map',
      ownerRoute: tutorialOwnerRoute,
      driver: mapTutorialCoordinator,
    );
  }

  void scheduleMapTutorialConfigure({
    required String reason,
    required List<MapTutorialStepBinding> bindings,
  }) {
    if (_mapTutorialConfigureScheduled) return;
    _mapTutorialConfigureScheduled = true;
    final generation = _mapTutorialOwnerGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapTutorialConfigureScheduled = false;
      if (!_isMapTutorialOwnerActive(generation)) {
        deactivateRootTutorialOwner(
          reason: '$tutorialReasonPrefix-configure-inactive-$reason',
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

      mapTutorialCoordinator.configure(bindings: readiness.bindings);
      syncRootTutorialBinding();
    });
  }

  void scheduleMapTutorialStartIfEligible({required String reason}) {
    // A direct target must remain the only foreground task until its exact
    // marker card is visible. The tutorial remains manually launchable.
    if (askedForPlace) return;
    if (somethingIsOpen) return;
    if (_mapTutorialStartScheduled) return;
    if (mapTutorialCoordinator.visible) return;
    if (_mapTutorialStartAttempts >= _maxMapTutorialStartAttempts) return;
    debugMapTutorialBindingLog('start gate scheduled reason=$reason');
    _mapTutorialStartScheduled = true;
    final generation = _mapTutorialOwnerGeneration;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _mapTutorialStartScheduled = false;
      if (!_isMapTutorialOwnerActive(generation)) return;

      final l10n = AppLocalizations.of(context)!;
      final first = _resolveMapTutorialReadiness(
        buildMapTutorialStepBindings(l10n),
      );
      if (!first.ready) {
        _scheduleMapTutorialStartRetry(reason: first.reason);
        return;
      }

      await WidgetsBinding.instance.endOfFrame;
      if (!_isMapTutorialOwnerActive(generation)) return;

      final second = _resolveMapTutorialReadiness(
        buildMapTutorialStepBindings(l10n),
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

      if (await mapTutorialCoordinator.hasPersistedSeen()) return;
      if (!_isMapTutorialOwnerActive(generation)) return;

      mapTutorialCoordinator.configure(bindings: second.bindings);
      _lastMapTutorialBindingSignature = second.signature;
      syncRootTutorialBinding();

      if (!_isMapTutorialOwnerActive(generation)) return;
      if (tutorialOverlayController?.driver != mapTutorialCoordinator) {
        return;
      }

      _mapTutorialStartAttempts = 0;
      // Guest-first: bindings are configured (so the tutorial stays launchable),
      // but we don't auto-pop it for cold visitors who came to explore.
      if (await GuestSessionService.isGuestActive()) return;
      if (askedForPlace ||
          somethingIsOpen ||
          !_isMapTutorialOwnerActive(generation)) {
        return;
      }
      unawaited(_offerFirstTour(generation));
    });
  }

  Future<void> _offerFirstTour(int generation) async {
    if (!_isMapTutorialOwnerActive(generation) ||
        askedForPlace ||
        somethingIsOpen) {
      return;
    }
    await mapTutorialCoordinator.maybeStart(
        mayShow: () =>
            !somethingIsOpen &&
            !askedForPlace &&
            _isMapTutorialOwnerActive(generation));
  }

  @override
  void resumeMapTutorialWhenFree({required String reason}) {
    if (somethingIsOpen || askedForPlace) return;
    if (mapTutorialCoordinator.startPending) {
      mapTutorialCoordinator.retryPendingStart();
      return;
    }
    scheduleMapTutorialStartIfEligible(reason: reason);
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
      scheduleMapTutorialStartIfEligible(reason: 'retry-$reason');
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
    if (!isRouteVisible) return false;
    if (!mapTabShown) return false;
    if (tutorialOverlayController == null) return false;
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
      final rectResult = mapTutorialTargetRect(binding.step.targetKey);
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

  MapTutorialTargetRectResult mapTutorialTargetRect(GlobalKey? key) {
    if (key == null) {
      return const MapTutorialTargetRectResult.ready();
    }
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) {
      return const MapTutorialTargetRectResult.notReady('missing-context');
    }
    final RenderObject? render;
    try {
      render = ctx.findRenderObject();
    } catch (_) {
      return const MapTutorialTargetRectResult.notReady('inactive-context');
    }
    if (render is! RenderBox) {
      return const MapTutorialTargetRectResult.notReady('not-render-box');
    }
    if (!render.attached || !render.hasSize) {
      return const MapTutorialTargetRectResult.notReady('invalid-render-box');
    }
    final size = render.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return const MapTutorialTargetRectResult.notReady('invalid-size');
    }
    final Offset offset;
    try {
      offset = render.localToGlobal(Offset.zero);
    } catch (_) {
      return const MapTutorialTargetRectResult.notReady('invalid-transform');
    }
    final rect = offset & size;
    if (!usableRect(rect)) {
      return const MapTutorialTargetRectResult.notReady('invalid-rect');
    }
    return MapTutorialTargetRectResult.ready(rect);
  }

  bool _isMapTutorialFirstRectStable(Rect? first, Rect? second) {
    if (first == null || second == null) return first == null && second == null;
    const tolerance = 1.0;
    return (first.left - second.left).abs() <= tolerance &&
        (first.top - second.top).abs() <= tolerance &&
        (first.width - second.width).abs() <= tolerance &&
        (first.height - second.height).abs() <= tolerance;
  }

  void debugMapTutorialBindingLog(String message) {
    if (!kDebugMode) return;
    debugPrint('$debugLabel tutorial: $message');
  }

  void deactivateRootTutorialOwner({required String reason}) {
    _mapTutorialOwnerGeneration += 1;
    _cancelMapTutorialStartRetry();
    _lastMapTutorialBindingSignature = null;
    _mapTutorialStartAttempts = 0;
    mapTutorialCoordinator.deactivateForOwnerExit(reason: reason);
    tutorialOverlayController?.unbindDriver(mapTutorialCoordinator);
  }

  @override
  void activate() {
    super.activate();
    final controller = deactivateDetachedMapController;
    deactivateDetachedMapController = null;
    KubusMapLifecycleHelpers.reactivateDetachedMapController(
      currentMapController: mapController,
      detachedController: controller,
      kubusMapController: kubusMapController,
      setMapController: (value) => mapController = value,
      setLayersManager: (manager) => layersManager = manager,
    );
    syncRootTutorialBinding();
  }

  /// Starts a one-step tour through the automatic map gate. For tests.
  @visibleForTesting
  Future<void> debugRequestAutomaticTutorialForTest() {
    mapTutorialCoordinator.configure(bindings: const <MapTutorialStepBinding>[
      MapTutorialStepBinding(
          id: 'test', step: TutorialStepDefinition(title: '', body: '')),
    ]);
    return _offerFirstTour(_mapTutorialOwnerGeneration);
  }
}
