import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../widgets/common/kubus_meter_bar.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/event.dart';
import '../../../models/exhibition.dart';
import '../../../models/map_marker_subject.dart';
import '../../../models/task.dart';
import '../../../providers/profile_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/ar_service.dart';
import '../../../services/task_service.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/category_accent_color.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_map_tokens.dart';
import '../../../utils/kubus_distance_format.dart';
import '../../../utils/maplibre_style_utils.dart';
import '../../../widgets/common/kubus_marker_overlay_card.dart';
import '../../../widgets/map/marker_model.dart';
import '../../../widgets/map_marker_style_config.dart';
import '../../../widgets/map/cards/kubus_discovery_card.dart';
import '../../../widgets/map/discovery/kubus_discovery_path_card.dart';
import 'map_marker_overlay_presentation.dart';
import 'marker_overlay_card_metrics.dart';
import '../map_layers_manager.dart';
import '../controller/kubus_map_controller.dart';
import '../../../screens/map_core/map_ui_state_coordinator.dart';
import '../../../widgets/common/kubus_pointer_shield.dart';
import '../../../widgets/common/kubus_stock_icon.dart';

/// Shared helper utilities used by both MapScreen (mobile) and DesktopMapScreen.
///
/// Intentionally:
/// - no provider reads
/// - no navigation side-effects
/// - no long-lived state
///
/// These helpers are extracted to reduce duplication while keeping the
/// screen-local method signatures stable.
class KubusMapWebPointerInterceptor {
  const KubusMapWebPointerInterceptor._();

  /// Wraps [child] with [KubusPointerShield] on web to prevent pointer events
  /// leaking through overlays to MapLibre's DOM surface.
  static Widget wrap({required Widget child, bool enabled = true}) {
    if (!kIsWeb || !enabled) return child;
    return KubusPointerShield(child: child);
  }
}

class KubusMapRouteAwareHelpers {
  const KubusMapRouteAwareHelpers._();

  static void didPushNext({required ValueChanged<bool> setRouteVisible}) {
    setRouteVisible(false);
  }

  static void didPopNext({required ValueChanged<bool> setRouteVisible}) {
    setRouteVisible(true);
  }
}

class KubusMapSurfaceTransitionHelpers {
  const KubusMapSurfaceTransitionHelpers._();

  /// Lets an outgoing map surface finish before a modal route snapshots the
  /// underlying scene. This prevents a dismissed glass preview from remaining
  /// visibly frozen behind the modal barrier on web platform views.
  static Future<void> awaitOverlayExit(KubusMapMotionSpec motion) async {
    await WidgetsBinding.instance.endOfFrame;
    if (motion.duration > Duration.zero) {
      await Future<void>.delayed(motion.duration);
    }
  }
}

class KubusMapTutorialNav {
  const KubusMapTutorialNav._();

  static void dismiss({
    required bool mounted,
    required MapUiStateCoordinator coordinator,
    required AsyncCallback persistSeen,
  }) {
    if (!mounted) return;
    final idx = coordinator.value.tutorial.index;
    coordinator.setTutorial(show: false, index: idx);
    unawaited(persistSeen());
  }

  static void next({
    required bool mounted,
    required MapUiStateCoordinator coordinator,
    required int stepsLength,
    required VoidCallback onDismiss,
  }) {
    if (!mounted) return;
    final current = coordinator.value.tutorial;
    if (current.index >= stepsLength - 1) {
      onDismiss();
      return;
    }
    coordinator.setTutorial(show: true, index: current.index + 1);
  }

  static void back({
    required bool mounted,
    required MapUiStateCoordinator coordinator,
  }) {
    if (!mounted) return;
    final current = coordinator.value.tutorial;
    if (current.index <= 0) return;
    coordinator.setTutorial(show: true, index: current.index - 1);
  }
}

class KubusMarkerLayerAnimationHelpers {
  const KubusMarkerLayerAnimationHelpers._();

  static void startSelectionPopAnimation({
    required bool styleInitialized,
    required AnimationController animationController,
    required VoidCallback requestMarkerLayerStyleUpdate,
  }) {
    if (!styleInitialized) return;
    animationController.forward(from: 0.0);
    requestMarkerLayerStyleUpdate();
  }

  /// Starts/stops the ambient marker animation ticker (drives the dot pulse and
  /// the floating-badge bob). Runs whenever the map is visible/active.
  static void updateAmbientTicker({
    required bool shouldAnimate,
    required AnimationController controller,
  }) {
    if (shouldAnimate) {
      if (!controller.isAnimating) {
        controller.repeat();
      }
      return;
    }

    if (controller.isAnimating) {
      controller.stop();
    }
  }

  static void handleMarkerLayerAnimationTick({
    required bool mounted,
    required bool styleInitialized,
    required bool ambientActive,
    required bool shouldPop,
    required ValueChanged<double> setPulsePhase,
    required ValueChanged<double> setBadgeBobOffsetPx,
    required VoidCallback requestMarkerLayerStyleUpdate,
  }) {
    if (!mounted) return;
    if (!styleInitialized) return;

    if (!ambientActive && !shouldPop) return;

    if (ambientActive) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      // Synchronized soft pulse around every dot (cheap: one layer update).
      final pulseMs = MapMarkerStyleConfig.pulsePeriod.inMilliseconds;
      setPulsePhase((nowMs % pulseMs) / pulseMs);

      // Subtle vertical bob of the floating badge.
      final bobMs = MapMarkerStyleConfig.badgeBobPeriod.inMilliseconds;
      final bobT = (nowMs % bobMs) / bobMs;
      setBadgeBobOffsetPx(
        math.sin(bobT * 2 * math.pi) * MapMarkerStyleConfig.badgeBobAmplitudePx,
      );
    }

    requestMarkerLayerStyleUpdate();
  }
}

class KubusMapLifecycleHelpers {
  const KubusMapLifecycleHelpers._();

  static void handleMapCreated({
    required ml.MapLibreMapController controller,
    required KubusMapController kubusMapController,
    required ValueChanged<ml.MapLibreMapController?> setMapController,
    required ValueChanged<MapLayersManager?> setLayersManager,
    VoidCallback? clearManagedState,
  }) {
    setMapController(controller);
    kubusMapController.attachMapController(controller);
    setLayersManager(kubusMapController.layersManager);
    clearManagedState?.call();
  }

  static ml.MapLibreMapController? detachMapController({
    required ml.MapLibreMapController? controller,
    required KubusMapController kubusMapController,
    required ValueChanged<ml.MapLibreMapController?> setMapController,
    required ValueChanged<MapLayersManager?> setLayersManager,
  }) {
    if (controller == null) return null;
    kubusMapController.detachMapController();
    setMapController(null);
    setLayersManager(null);
    return controller;
  }

  static void reactivateDetachedMapController({
    required ml.MapLibreMapController? currentMapController,
    required ml.MapLibreMapController? detachedController,
    required KubusMapController kubusMapController,
    required ValueChanged<ml.MapLibreMapController?> setMapController,
    required ValueChanged<MapLayersManager?> setLayersManager,
  }) {
    if (detachedController == null || currentMapController != null) return;
    setMapController(detachedController);
    kubusMapController.attachMapController(detachedController);
    setLayersManager(kubusMapController.layersManager);
  }
}

class KubusMapMarkerCreationHelpers {
  const KubusMapMarkerCreationHelpers._();

  static bool shouldUploadStreetArtCover({
    required ArtMarkerType markerType,
    required MarkerSubjectType? subjectType,
    required Uint8List? coverImageBytes,
  }) {
    final isStreetArtMarker = subjectType == MarkerSubjectType.streetArt ||
        markerType == ArtMarkerType.streetArt;
    return isStreetArtMarker &&
        coverImageBytes != null &&
        coverImageBytes.isNotEmpty;
  }

  static Future<String?> uploadStreetArtCover({
    required Uint8List fileBytes,
    required String? fileName,
    required String? fileType,
    required String? walletAddress,
    required String source,
    required String debugLabel,
  }) async {
    final coverImageUrl = await BackendApiService().uploadMarkerCoverImage(
      fileBytes: fileBytes,
      fileName: fileName ?? 'street-art-cover.png',
      fileType: fileType ?? 'image',
      walletAddress: walletAddress,
      source: source,
    );

    if (coverImageUrl == null || coverImageUrl.isEmpty) {
      AppConfig.debugPrint(
        '$debugLabel: cover upload failed for street-art marker creation',
      );
      return null;
    }

    return coverImageUrl;
  }

  static bool shouldCreateStreetArtArtwork({
    required ArtMarkerType markerType,
    required MarkerSubjectType? subjectType,
    required Artwork? linkedArtwork,
  }) {
    final isStreetArtMarker = subjectType == MarkerSubjectType.streetArt ||
        markerType == ArtMarkerType.streetArt;
    return isStreetArtMarker && linkedArtwork == null;
  }

  static Future<Artwork> createStreetArtArtwork({
    required String title,
    required String description,
    required String coverImageUrl,
    required String walletAddress,
    required String category,
    required LatLng position,
    required bool isPublic,
    required String? artistName,
    required String imageAuthor,
    required String imageLicense,
    bool authoredBySelf = false,
  }) async {
    final normalizedCategory =
        category.trim().isEmpty ? 'Street Art' : category.trim();
    final attribution = '$imageAuthor / $imageLicense';
    final artwork = await BackendApiService().createArtworkRecord(
      title: title,
      description: description,
      imageUrl: coverImageUrl,
      walletAddress: walletAddress,
      artistName: artistName,
      // Self-declared authorship of the acting account, sent only when ticked.
      authoredBySelf: authoredBySelf ? true : null,
      imageAuthor: imageAuthor,
      imageLicense: imageLicense,
      imageAttribution: attribution,
      category: normalizedCategory,
      tags: <String>[
        'street art',
        if (normalizedCategory.toLowerCase() != 'street art')
          normalizedCategory,
      ],
      isPublic: isPublic,
      enableAR: false,
      latitude: position.latitude,
      longitude: position.longitude,
      metadata: const <String, dynamic>{
        'createdFrom': 'map_street_art_marker',
        'subjectType': 'streetArt',
      },
    );
    if (artwork == null) {
      throw StateError('Street-art artwork creation returned no record.');
    }
    return artwork;
  }

  static bool shouldRollbackStreetArtArtwork({
    required Artwork? artwork,
    required bool markerPersistenceAttempted,
  }) {
    return !markerPersistenceAttempted &&
        artwork != null &&
        artwork.id.trim().isNotEmpty;
  }

  static Future<void> rollbackStreetArtArtwork(
    Artwork? artwork, {
    required bool markerPersistenceAttempted,
  }) async {
    if (!shouldRollbackStreetArtArtwork(
      artwork: artwork,
      markerPersistenceAttempted: markerPersistenceAttempted,
    )) {
      return;
    }
    final artworkToRollback = artwork!;
    try {
      await BackendApiService().deleteArtwork(artworkToRollback.id);
    } catch (error) {
      AppConfig.debugPrint(
        'KubusMapMarkerCreationHelpers: failed to roll back artwork '
        '${artworkToRollback.id}: $error',
      );
    }
  }
}

class KubusMapStyleInitHelpers {
  const KubusMapStyleInitHelpers._();

  static Future<void> handleStyleLoaded({
    required ml.MapLibreMapController? controller,
    required bool mounted,
    required bool styleInitializationInProgress,
    required ValueChanged<bool> setStyleInitializationInProgress,
    required ValueChanged<bool> setStyleInitialized,
    required ValueChanged<int> setStyleEpoch,
    required ValueChanged<bool> setLastAppliedMapThemeDark,
    required KubusMapController kubusMapController,
    required ColorScheme scheme,
    required bool isDarkMode,
    required MapLayersThemeSpec themeSpec,
    required String debugLabel,
    required Future<void> Function() onStyleReady,
    VoidCallback? onBeforeHandleStyleLoaded,
  }) async {
    if (controller == null) return;
    if (!mounted) return;
    if (styleInitializationInProgress) return;

    final stopwatch = Stopwatch()..start();
    setStyleInitializationInProgress(true);
    setStyleInitialized(false);

    AppConfig.debugPrint('$debugLabel: style init start');

    try {
      onBeforeHandleStyleLoaded?.call();

      await kubusMapController.handleStyleLoaded(themeSpec: themeSpec);

      final initialized = kubusMapController.styleInitialized;
      setStyleInitialized(initialized);
      if (!initialized || !mounted) {
        return;
      }

      setStyleEpoch(kubusMapController.styleEpoch);
      setLastAppliedMapThemeDark(isDarkMode);

      await onStyleReady();

      stopwatch.stop();
      AppConfig.debugPrint(
        '$debugLabel: style init done in ${stopwatch.elapsedMilliseconds}ms',
      );
    } catch (e, st) {
      setStyleInitialized(false);
      if (kDebugMode) {
        AppConfig.debugPrint('$debugLabel: style init failed: $e');
        AppConfig.debugPrint('$debugLabel: style init stack: $st');
      }
    } finally {
      setStyleInitializationInProgress(false);
    }
  }
}

/// One screen-owned interpolation clock, with at most one source write in flight.
/// A new fix retargets from the displayed point; style swaps and disposal cancel
/// pending frames. Actual navigation/location state always retains the real fix.
class KubusUserLocationAnimator {
  KubusUserLocationAnimator({required this.write, int Function()? nowMs})
      : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);
  final Future<void> Function(LatLng? position, int styleEpoch) write;
  final int Function() _nowMs;
  LatLng? _displayed;
  LatLng? _from;
  LatLng? _target;
  double? _displayedHeading;
  double? _headingFrom;
  double? _headingTarget;
  double? get headingDegrees => _displayedHeading;
  int? _epoch;
  int _started = 0;
  int _generation = 0;
  bool _disposed = false;
  bool _writing = false;
  Timer? _timer;

  Future<void> update(
    LatLng? position, {
    required int styleEpoch,
    required bool reduceMotion,
    double? headingDegrees,
  }) async {
    if (_disposed) return;
    if (!reduceMotion &&
        _epoch == styleEpoch &&
        _timer != null &&
        position?.latitude == _target?.latitude &&
        position?.longitude == _target?.longitude &&
        headingDegrees == _headingTarget) {
      return;
    }
    _generation++;
    _timer?.cancel();
    final samePosition = _displayed != null &&
        position != null &&
        _displayed!.latitude == position.latitude &&
        _displayed!.longitude == position.longitude;
    final snap = reduceMotion ||
        _epoch != styleEpoch ||
        _displayed == null ||
        position == null ||
        (samePosition && headingDegrees == _headingTarget) ||
        const Distance().as(LengthUnit.Meter, _displayed!, position) > 120;
    _headingFrom = _displayedHeading;
    _headingTarget = headingDegrees;
    if (snap || _headingFrom == null || headingDegrees == null) {
      _displayedHeading = headingDegrees;
      _headingFrom = headingDegrees;
    }
    _epoch = styleEpoch;
    _target = position;
    _from = snap ? position : _displayed;
    _started = _nowMs();
    if (snap) _displayed = position;
    await _frame(_generation, snap: snap);
  }

  Future<void> _frame(int generation, {bool snap = false}) async {
    if (_disposed || generation != _generation) return;
    _timer = null;
    if (_writing) {
      _timer = Timer(
        const Duration(milliseconds: 33),
        () => _frame(generation, snap: snap),
      );
      return;
    }
    final progress =
        snap ? 1.0 : ((_nowMs() - _started) / 264).clamp(0.0, 1.0).toDouble();
    if (_from != null && _target != null) {
      final longitudeDelta =
          (_target!.longitude - _from!.longitude + 540) % 360 - 180;
      _displayed = LatLng(
        _from!.latitude + (_target!.latitude - _from!.latitude) * progress,
        (_from!.longitude + longitudeDelta * progress + 540) % 360 - 180,
      );
    }
    if (_headingFrom != null && _headingTarget != null) {
      final delta = (_headingTarget! - _headingFrom! + 540) % 360 - 180;
      _displayedHeading = (_headingFrom! + delta * progress + 360) % 360;
    }
    _writing = true;
    try {
      await write(_displayed, _epoch!);
    } catch (error) {
      AppConfig.debugPrint('User location paint failed: ${error.runtimeType}');
    } finally {
      _writing = false;
    }
    if (!_disposed && generation == _generation && progress < 1) {
      _timer = Timer(
        const Duration(milliseconds: 33),
        () => _frame(generation),
      );
    }
  }

  void pause() {
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
  }
}

class KubusMapSourceSyncHelpers {
  const KubusMapSourceSyncHelpers._();

  static Future<void> syncPointSource({
    required ml.MapLibreMapController? controller,
    required bool styleInitialized,
    required Set<String> managedSourceIds,
    required String sourceId,
    required String featureId,
    required LatLng? position,
    double? accuracyMeters,
    double? headingDegrees,
  }) async {
    if (controller == null) return;
    if (!styleInitialized) return;
    if (!managedSourceIds.contains(sourceId)) return;

    final data = pointFeatureCollection(
      featureId: featureId,
      position: position,
      accuracyMeters: accuracyMeters,
      headingDegrees: headingDegrees,
    );
    await controller.setGeoJsonSource(sourceId, data);
  }

  static Map<String, dynamic> pointFeatureCollection({
    required String featureId,
    required LatLng? position,
    double? accuracyMeters,
    double? headingDegrees,
  }) {
    if (position == null) {
      return const <String, dynamic>{
        'type': 'FeatureCollection',
        'features': <dynamic>[],
      };
    }

    return <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'id': featureId,
          'properties': <String, dynamic>{
            'id': featureId,
            if (headingDegrees != null && headingDegrees.isFinite)
              'headingDegrees': headingDegrees % 360,
            if (accuracyMeters != null &&
                accuracyMeters.isFinite &&
                accuracyMeters > 0)
              'accuracyRadiusZ0': accuracyMeters /
                  (78271.516964 *
                      math.cos(
                        position.latitude.clamp(-85.051129, 85.051129) *
                            math.pi /
                            180,
                      )),
          },
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <double>[position.longitude, position.latitude],
          },
        },
      ],
    };
  }

  /// Unknown or poorly calibrated sensors must not imply reliable direction.
  static double? reliableHeading(double? heading, double? accuracyDegrees) {
    if (heading == null ||
        !heading.isFinite ||
        accuracyDegrees == null ||
        !accuracyDegrees.isFinite ||
        accuracyDegrees < 0 ||
        accuracyDegrees > 25) {
      return null;
    }
    return heading % 360;
  }
}

class KubusMapMarkerHelpers {
  const KubusMapMarkerHelpers._();

  static String hexRgb(Color color) {
    return MapLibreStyleUtils.hexRgb(color);
  }

  static bool markersEquivalent(List<ArtMarker> current, List<ArtMarker> next) {
    if (identical(current, next)) return true;
    if (current.length != next.length) return false;
    final byId = <String, ArtMarker>{
      for (final marker in current) marker.id: marker,
    };
    if (byId.length != current.length) return false;
    for (final marker in next) {
      final existing = byId[marker.id];
      if (existing == null) return false;
      if (existing.type != marker.type) return false;
      if (existing.artworkId != marker.artworkId) return false;
      if (MarkerModel.forMarker(existing).key !=
          MarkerModel.forMarker(marker).key) {
        return false;
      }
      if (existing.position.latitude != marker.position.latitude) return false;
      if (existing.position.longitude != marker.position.longitude) {
        return false;
      }
    }
    return true;
  }

  static IconData resolveArtMarkerIcon(ArtMarkerType type) {
    switch (type) {
      case ArtMarkerType.artwork:
        return Icons.auto_awesome;
      case ArtMarkerType.streetArt:
        return AppColorUtils.streetArtIcon;
      case ArtMarkerType.institution:
        return Icons.museum_outlined;
      case ArtMarkerType.event:
        return Icons.event_available;
      case ArtMarkerType.exhibition:
        return AppColorUtils.exhibitionIcon;
      case ArtMarkerType.residency:
        return Icons.apartment;
      case ArtMarkerType.drop:
        return Icons.wallet_giftcard;
      case ArtMarkerType.experience:
        return Icons.view_in_ar;
      case ArtMarkerType.other:
        return Icons.location_on_outlined;
    }
  }

  static String markerTypeLabel(AppLocalizations l10n, ArtMarkerType type) {
    switch (type) {
      case ArtMarkerType.artwork:
        return l10n.mapMarkerTypeArtworks;
      case ArtMarkerType.streetArt:
        return l10n.mapMarkerTypeStreetArt;
      case ArtMarkerType.institution:
        return l10n.mapMarkerTypeInstitutions;
      case ArtMarkerType.event:
        return l10n.mapMarkerTypeEvents;
      case ArtMarkerType.exhibition:
        return l10n.commonExhibition;
      case ArtMarkerType.residency:
        return l10n.mapMarkerTypeResidencies;
      case ArtMarkerType.drop:
        return l10n.mapMarkerTypeDrops;
      case ArtMarkerType.experience:
        return l10n.mapMarkerTypeExperiences;
      case ArtMarkerType.other:
        return l10n.mapMarkerTypeMisc;
    }
  }

  static Widget markerImageFallback({
    required Color baseColor,
    required ColorScheme scheme,
    required ArtMarker marker,
  }) {
    final hasExhibitions =
        marker.isExhibitionMarker || marker.exhibitionSummaries.isNotEmpty;
    final icon = hasExhibitions
        ? AppColorUtils.exhibitionIcon
        : resolveArtMarkerIcon(marker.type);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            baseColor.withValues(alpha: 0.25),
            baseColor.withValues(alpha: 0.55),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: KubusStockIcon(icon, color: scheme.onPrimary, size: 42),
    );
  }
}

class KubusMapTaskProgressRow {
  const KubusMapTaskProgressRow._();

  /// The app's own tasks, by their stable id.
  static String _taskName(AppLocalizations l10n, Task task) =>
      switch (task.id) {
        'discover_local_art' => l10n.mapTaskNameDiscoverLocalArt,
        'visit_museums' => l10n.mapTaskNameVisitMuseums,
        'ar_experiences' => l10n.mapTaskNameArExperiences,
        'artist_interactions' => l10n.mapTaskNameArtistInteractions,
        'build_collection' => l10n.mapTaskNameBuildCollection,
        'become_ar_master' => l10n.mapTaskNameBecomeArMaster,
        'world_traveler' => l10n.mapTaskNameBecomeArtMaster,
        'community_leader' => l10n.mapTaskNameCommunityLeader,
        'mega_collector' => l10n.mapTaskNameArchiveSupporter,
        'web3_patron' => l10n.mapTaskNameWeb3Patron,
        _ => task.name,
      };

  static Widget build({
    required BuildContext context,
    required TaskProgress progress,
  }) {
    final task = TaskService().getTaskById(progress.taskId);
    if (task == null) return const SizedBox.shrink();
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final pct = progress.progressPercentage;
    final total = progress.total < 0 ? 0 : progress.total;
    final completed = progress.completed.clamp(0, total).toInt();
    final accent = CategoryAccentColor.resolve(context, task.category);

    final l10n = AppLocalizations.of(context)!;
    final name = _taskName(l10n, task);
    final count = l10n.mapTaskProgressCount(completed, total);
    final scaler = MediaQuery.textScalerOf(context);
    final meter = KubusMeterBar(
      progress: pct,
      height: 3,
      borderRadius: BorderRadius.zero,
      color: accent,
      trackColor: colors.photo,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
      child: LayoutBuilder(builder: (context, box) {
        TextPainter measure(String text, double width) => TextPainter(
              text: TextSpan(text: text, style: type.smallStrong),
              textDirection: Directionality.of(context),
              textScaler: scaler,
            )..layout(maxWidth: width);
        final value = measure(count, double.infinity);
        // A long task name gets the full width, with its count below it.
        final beside = measure(
            name,
            math.max(
                0,
                box.maxWidth -
                    13 -
                    KubusSpace.s8 -
                    KubusSpace.s13 -
                    value.width));
        final stacked = beside.computeLineMetrics().length > 2;
        final line = value.height;
        value.dispose();
        beside.dispose();
        return Row(
          // The square, the name and the count stand on one line, the meter
          // under it.
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The category's colour is its 13 px square and the meter.
            Padding(
              padding: EdgeInsets.only(top: math.max(0, (line - 13) / 2)),
              child: ColoredBox(
                  color: accent, child: const SizedBox.square(dimension: 13)),
            ),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: type.smallStrong),
                  if (stacked) Text(count, style: type.smallStrong),
                  const SizedBox(height: 4),
                  meter,
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: KubusSpace.s13),
              Text(count, style: type.smallStrong),
            ],
          ],
        );
      }),
    );
  }
}

class KubusMapDiscoveryCardHelpers {
  const KubusMapDiscoveryCardHelpers._();

  static Widget build({
    required Iterable<TaskProgress> activeProgress,
    required bool expanded,
    required VoidCallback onToggleExpanded,
    required Widget Function(TaskProgress progress) buildTaskRow,
    required TextStyle? titleStyle,
    TextStyle? percentStyle,
    required EdgeInsets glassPadding,
    BoxConstraints? constraints,
    bool enableMouseRegion = false,
    MouseCursor mouseCursor = SystemMouseCursors.basic,
    double expandButtonSize = 48,
    double badgeGap = KubusSpacing.sm,
    double tasksTopGap = KubusSpacing.sm,
    double surfaceRadius = 0,
    KubusDiscoveryExpansionDirection expansionDirection =
        KubusDiscoveryExpansionDirection.downward,
    bool compactWhenCollapsed = false,
  }) {
    final progressList = activeProgress
        .where((progress) =>
            AppConfig.enableWeb3 || progress.taskId != 'web3_patron')
        .toList(growable: false);
    if (progressList.isEmpty) return const SizedBox.shrink();
    final total = progressList.fold<int>(
        0, (sum, item) => sum + (item.total < 0 ? 0 : item.total));
    final completed = progressList.fold<int>(
      0,
      (sum, item) =>
          sum +
          item.completed.clamp(0, item.total < 0 ? 0 : item.total).toInt(),
    );
    final overallProgress = total == 0 ? 0.0 : completed / total;
    final compactProgressLabel = '$completed/$total';

    // Always build keyed rows so the expanded area animates between a stable
    // child and zero height (instead of inserting/removing rows, which pops).
    return KubusDiscoveryCard(
      overallProgress: overallProgress,
      expanded: expanded,
      taskRows: [
        for (final progress in progressList)
          KeyedSubtree(
            key: ValueKey<String>(progress.taskId),
            child: buildTaskRow(progress),
          ),
      ],
      onToggleExpanded: onToggleExpanded,
      expansionDirection: expansionDirection,
      compactWhenCollapsed: compactWhenCollapsed,
      compactProgressLabel: compactProgressLabel,
      titleStyle: titleStyle,
      percentStyle: percentStyle,
      glassPadding: glassPadding,
      constraints: constraints,
      enableMouseRegion: enableMouseRegion,
      mouseCursor: mouseCursor,
      expandButtonSize: expandButtonSize,
      badgeGap: badgeGap,
      tasksTopGap: tasksTopGap,
      surfaceRadius: surfaceRadius,
    );
  }
}

class KubusMarkerOverlayHelpers {
  const KubusMarkerOverlayHelpers._();

  /// Reserves the overlay slot for the marker quick card.
  ///
  /// Delegates the whole vertical composition to
  /// [MarkerOverlayCardMetrics.resolveComposition] — the same resolver
  /// `KubusMarkerOverlayCard` lays itself out with — so the reserved height and
  /// the rendered content cannot drift apart and the card never needs an
  /// internal scroll view.
  static double estimateCardHeight({
    required ArtMarker marker,
    required Artwork? artwork,
    required KubusEvent? event,
    required Exhibition? exhibition,
    required double maxCardHeight,
    required double cardWidth,
    double textScale = 1.0,
    String locale = 'en',
    String? distanceText,
    String? venueFactText,
    bool canPresentExhibition = false,
    bool hasSecondaryActions = false,
    int stackCount = 1,
  }) {
    final isCompactWidth = MarkerOverlayCardMetrics.isCompactCard(cardWidth);
    final spec = MarkerOverlayCardMetrics.resolveContentSpec(
      marker: marker,
      artwork: artwork,
      event: event,
      exhibition: exhibition,
      distanceText: distanceText,
      canPresentExhibition: canPresentExhibition,
      hasSecondaryActions: hasSecondaryActions,
      stackCount: stackCount,
      isCompactWidth: isCompactWidth,
      cardWidth: cardWidth,
      textScale: textScale,
      locale: locale,
      venueFactText: venueFactText,
    );
    final composition = MarkerOverlayCardMetrics.resolveComposition(
      spec: spec,
      availableHeight: maxCardHeight,
      isCompactWidth: isCompactWidth,
      textScale: textScale,
      cardWidth: cardWidth,
    );

    // The composition already fits inside [maxCardHeight] whenever that is
    // geometrically possible, and otherwise reports the irreducible minimum
    // (header + attribution + action rows). It is deliberately not clamped
    // below that minimum: a shorter slot would overflow the card's own layout
    // instead of trimming content, which is exactly the failure mode this
    // hotfix removes.
    return composition.estimatedHeight;
  }

  static String? resolveDistanceText({
    required AppLocalizations l10n,
    required LatLng? userLocation,
    required ArtMarker marker,
    required Distance distance,
  }) {
    if (userLocation == null || !marker.hasValidPosition) return null;
    final meters = distance.as(LengthUnit.Meter, userLocation, marker.position);
    if (!meters.isFinite || meters < 0) return null;
    return formatDistanceMeters(l10n, meters);
  }

  /// Whether the quick card may advertise this marker as an exhibition
  /// attendance surface.
  ///
  /// Shared by both map screens and by the overlay height estimator so the
  /// attendance badge, the More info label, and the reserved height agree.
  /// A stale `exhibitionsApiAvailable == false` flag is deliberately ignored:
  /// the open flow retries the fetch and falls back to the generic marker
  /// detail surface on a real failure.
  static bool canPresentExhibitionForMarker({
    required ArtMarker marker,
    Artwork? artwork,
    KubusEvent? event,
    Exhibition? exhibition,
  }) {
    final presentation = resolveMarkerOverlayPresentation(
      marker: marker,
      // The classification is language-independent; this presentation's
      // translated subtitle is not rendered by the eligibility check.
      locale: 'en',
      artwork: artwork,
      event: event,
      exhibition: exhibition,
    );
    if (presentation.primaryTarget !=
        MapMarkerOverlayPrimaryTarget.exhibition) {
      return false;
    }
    if (!AppConfig.isFeatureEnabled('exhibitions')) return false;
    final summary = marker.resolvedExhibitionSummary;
    return summary != null && summary.id.isNotEmpty;
  }

  static bool canOpenStreetArtClaims(ArtMarker marker) {
    return AppConfig.markerWritesEnabled &&
        AppConfig.isFeatureEnabled('streetArtClaims') &&
        marker.type == ArtMarkerType.streetArt &&
        marker.isPublic;
  }

  /// Whether the signed-in account owns [marker]. Asks the one owner of
  /// "who is signed in" ([ProfileProvider.isCurrentAccount]), so nobody owns a
  /// marker without a live session.
  static bool markerOwnedByCurrentUser({
    required ArtMarker marker,
    required ProfileProvider profile,
  }) {
    final metadata = marker.metadata ?? const <String, dynamic>{};
    final nestedMetadataRaw = metadata['metadata'] ?? metadata['meta'];
    final nestedMetadata = nestedMetadataRaw is Map
        ? Map<String, dynamic>.from(
            nestedMetadataRaw.map(
              (key, value) => MapEntry(key.toString(), value),
            ),
          )
        : const <String, dynamic>{};

    final ownerCandidates = <String>{
      marker.createdBy,
      (marker.ownerWalletAddress ?? '').toString(),
      (metadata['ownerWalletAddress'] ?? '').toString(),
      (metadata['owner_wallet_address'] ?? '').toString(),
      (metadata['ownerWallet'] ?? '').toString(),
      (metadata['owner_wallet'] ?? '').toString(),
      (metadata['walletAddress'] ?? '').toString(),
      (metadata['wallet_address'] ?? '').toString(),
      (metadata['createdBy'] ?? '').toString(),
      (metadata['created_by'] ?? '').toString(),
      (nestedMetadata['ownerWalletAddress'] ?? '').toString(),
      (nestedMetadata['owner_wallet_address'] ?? '').toString(),
      (nestedMetadata['ownerWallet'] ?? '').toString(),
      (nestedMetadata['owner_wallet'] ?? '').toString(),
      (nestedMetadata['walletAddress'] ?? '').toString(),
      (nestedMetadata['wallet_address'] ?? '').toString(),
      (nestedMetadata['createdBy'] ?? '').toString(),
      (nestedMetadata['created_by'] ?? '').toString(),
    };

    for (final candidate in ownerCandidates) {
      final value = candidate.trim();
      if (value.isEmpty) continue;
      if (profile.isCurrentAccount(value)) return true;
    }

    return false;
  }

  static KubusEvent? resolveLinkedEvent({
    required ArtMarker marker,
    required Iterable<KubusEvent> events,
  }) {
    final subjectType = (marker.subjectType ?? '').trim().toLowerCase();
    if (!subjectType.contains('event')) return null;
    final eventId = (marker.subjectId ?? '').trim();
    if (eventId.isEmpty) return null;
    for (final event in events) {
      if (event.id == eventId) return event;
    }
    return null;
  }

  static String? subjectTypeLabel(
    AppLocalizations l10n,
    MapMarkerOverlayLinkedSubjectKind kind,
  ) {
    switch (kind) {
      case MapMarkerOverlayLinkedSubjectKind.artwork:
        return l10n.commonArtwork;
      case MapMarkerOverlayLinkedSubjectKind.exhibition:
        return l10n.commonExhibition;
      case MapMarkerOverlayLinkedSubjectKind.event:
        return l10n.mapMarkerSubjectTypeEvent;
      case MapMarkerOverlayLinkedSubjectKind.institution:
        return l10n.commonInstitution;
      case MapMarkerOverlayLinkedSubjectKind.group:
        return l10n.mapMarkerSubjectTypeGroup;
      case MapMarkerOverlayLinkedSubjectKind.misc:
      case MapMarkerOverlayLinkedSubjectKind.none:
        return null;
    }
  }

  static KubusMarkerOverlayCard buildOverlayCard({
    required BuildContext context,
    required ArtMarker marker,
    required Artwork? artwork,
    required KubusEvent? event,
    required Exhibition? exhibition,
    required Color baseColor,
    required bool canPresentExhibition,
    required String? distanceText,
    String? venueFactText,
    required VoidCallback onClose,
    required VoidCallback onOpenDetails,
    VoidCallback? onNearby,
    int? nearbyCount,
    required List<MarkerOverlayActionSpec> actions,
    required int stackCount,
    required int stackIndex,
    ValueChanged<int>? onSelectStackIndex,
    VoidCallback? onNextStacked,
    VoidCallback? onPreviousStacked,
    GestureDragEndCallback? onHorizontalDragEnd,
    required double maxCardHeight,
    double offsetBlockExtent = 6,
    FocusNode? fallbackFocusNode,
    bool escapeCloses = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final presentation = resolveMarkerOverlayPresentation(
      marker: marker,
      artwork: artwork,
      event: event,
      exhibition: exhibition,
      locale: l10n.localeName,
    );

    final model = artwork?.model3DURL ??
        (artwork?.model3DCID != null ? 'ipfs://${artwork!.model3DCID}' : null);
    final ar = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) &&
        AppConfig.isFeatureEnabled('ar') &&
        (artwork?.arEnabled ?? false) &&
        model != null &&
        model.trim().isNotEmpty;
    final institution = marker.type == ArtMarkerType.institution ||
        actions.any((a) => a.id == 'marker_institution_save');
    return KubusMarkerOverlayCard(
      onNearby: onNearby, nearbyCount: nearbyCount,
      marker: marker,
      artwork: artwork,
      subjectImageUrl: presentation.mediaUrl,
      subjectImageUpdatedAt: presentation.mediaUpdatedAt,
      baseColor: baseColor,
      displayTitle: presentation.title,
      canPresentExhibition: canPresentExhibition,
      distanceText: distanceText,
      description: presentation.description,
      linkedSubjectTypeLabel: subjectTypeLabel(
        l10n,
        presentation.linkedSubject.kind,
      ),
      linkedSubjectTitle: presentation.linkedSubject.title,
      linkedSubjectSubtitle: presentation.linkedSubject.subtitle,
      placeText: MarkerOverlayCardMetrics.placeLine(
        presentation.placeText,
        venueFactText,
      ),
      onClose: onClose,
      onPrimaryAction: !ar
          ? onOpenDetails
          : () async {
              final opened = await ARService()
                  .launchARViewer(modelUrl: model, title: artwork?.title);
              if (!opened && context.mounted) onOpenDetails();
            },
      onCardTap: onOpenDetails,
      onTitleTap: onOpenDetails,
      // Exhibition markers open the more-info surface (desktop sidebar /
      // mobile full page) rather than a generic detail view.
      primaryActionLabel: ar
          ? l10n.commonViewInAr
          : institution
              ? l10n.mapViewPlace
              : presentation.primaryTarget ==
                      MapMarkerOverlayPrimaryTarget.exhibition
                  ? l10n.mapMarkerMoreInfo
                  : l10n.commonViewDetails,
      actions: [
        ...actions,
        if (!institution && actions.isNotEmpty)
          MarkerOverlayActionSpec(
              id: "marker_info",
              icon: Icons.info_outline,
              label: l10n.mapMarkerMoreInfo,
              tooltip: l10n.mapMarkerMoreInfo,
              isActive: false,
              activeColor: baseColor,
              onTap: onOpenDetails)
      ],
      stackCount: stackCount,
      stackIndex: stackIndex,
      onNextStacked: onNextStacked,
      onPreviousStacked: onPreviousStacked,
      onSelectStackIndex: onSelectStackIndex,
      onHorizontalDragEnd: onHorizontalDragEnd,
      maxHeight: maxCardHeight,
      offsetBlockExtent: offsetBlockExtent,
      fallbackFocusNode: fallbackFocusNode,
      onEscape: escapeCloses ? onClose : null,
    );
  }
}
