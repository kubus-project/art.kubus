import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/art_marker.dart';
import '../../../services/public_entity_load_outcome.dart';
import '../shared/map_marker_collision_config.dart';
import '../shared/map_marker_selection_resolver.dart';
import '../shared/map_screen_constants.dart';

@immutable
class MapTargetIntent {
  const MapTargetIntent({
    this.exactMarkerId,
    this.artworkId,
    this.subjectId,
    this.subjectType,
    this.preferredPosition,
    this.preferredLabel,
    this.minZoom = 16,
  });

  final String? exactMarkerId;
  final String? artworkId;
  final String? subjectId;
  final String? subjectType;
  final LatLng? preferredPosition;
  final String? preferredLabel;
  final double minZoom;

  String get markerId => _normalized(exactMarkerId);
  LatLng? get center => preferredPosition;
  double get zoom => minZoom;

  bool get hasIdentity =>
      _normalized(exactMarkerId).isNotEmpty ||
      _normalized(artworkId).isNotEmpty ||
      _normalized(subjectId).isNotEmpty;

  String get identityKey => <String>[
        _normalized(exactMarkerId),
        _normalized(artworkId),
        _normalized(subjectId),
        _normalized(subjectType).toLowerCase(),
      ].join('|');

  static String _normalized(String? value) => value?.trim() ?? '';
}

enum MapTargetPhase {
  idle,
  waitingForMap,
  resolving,
  movingCamera,
  waitingForOverlay,
  completed,
}

enum MapTargetResult {
  overlayOpened,
  coordinatesOnly,
  notFound,

  /// The target's lookup failed without an answer (rate limit, outage). The
  /// target may exist: it is not reported as not found.
  transientFailure,
  cancelled,
  superseded,
}

/// What a direct marker target's terminal result means for its public entry.
enum MapTargetEntryEffect {
  /// The marker is on screen: the entry's entity is ready.
  markReady,

  /// The lookup failed without an answer: the handoff is reported as failed and
  /// the entry keeps its address.
  markFailed,

  /// The marker does not resolve: the entry is dropped so that it stops
  /// pinning its address over the plain map.
  unresolved,

  none,
}

MapTargetEntryEffect mapTargetEntryEffectFor(MapTargetResult result) =>
    switch (result) {
      MapTargetResult.overlayOpened => MapTargetEntryEffect.markReady,
      MapTargetResult.transientFailure => MapTargetEntryEffect.markFailed,
      MapTargetResult.notFound ||
      MapTargetResult.coordinatesOnly =>
        MapTargetEntryEffect.unresolved,
      MapTargetResult.cancelled ||
      MapTargetResult.superseded =>
        MapTargetEntryEffect.none,
    };

typedef MapTargetTerminalCallback = void Function(
  MapTargetIntent intent,
  MapTargetResult result,
);

/// Resolves a direct map target only when the map, style, and target data are
/// explicitly ready. No timer or fixed-delay retry participates in readiness.
class MapTargetCoordinator {
  MapTargetCoordinator({
    required List<ArtMarker> Function() loadedMarkers,
    required Future<ArtMarker?> Function(String markerId) fetchMarkerById,
    required Future<List<ArtMarker>> Function(String artworkId)
        fetchMarkersByArtwork,
    required Future<void> Function(LatLng position) loadMarkersAround,
    required void Function(List<ArtMarker> markers) mergeMarkers,
    required Future<void> Function(LatLng position, double zoom) moveCamera,
    required Future<void> Function(LatLng position, double zoom)
        awaitCameraArrival,
    required void Function(ArtMarker marker) selectMarker,
    required void Function(String? markerId) setPinnedMarker,
    required void Function(MapTargetIntent intent, MapTargetResult result)
        showFallback,
    required MapTargetTerminalCallback onTerminal,
    VoidCallback? onTargetSubmitted,
  })  : _loadedMarkers = loadedMarkers,
        _fetchMarkerById = fetchMarkerById,
        _fetchMarkersByArtwork = fetchMarkersByArtwork,
        _loadMarkersAround = loadMarkersAround,
        _mergeMarkers = mergeMarkers,
        _moveCamera = moveCamera,
        _awaitCameraArrival = awaitCameraArrival,
        _selectMarker = selectMarker,
        _setPinnedMarker = setPinnedMarker,
        _showFallback = showFallback,
        _onTerminal = onTerminal,
        _onTargetSubmitted = onTargetSubmitted;

  final List<ArtMarker> Function() _loadedMarkers;
  final Future<ArtMarker?> Function(String markerId) _fetchMarkerById;
  final Future<List<ArtMarker>> Function(String artworkId)
      _fetchMarkersByArtwork;
  final Future<void> Function(LatLng position) _loadMarkersAround;
  final void Function(List<ArtMarker> markers) _mergeMarkers;
  final Future<void> Function(LatLng position, double zoom) _moveCamera;

  /// Completes when the camera is idle at the target. Issuing the move is not
  /// arrival: selecting while the flight is still under way lets later camera
  /// events read as a user pan and dismiss the selection.
  final Future<void> Function(LatLng position, double zoom) _awaitCameraArrival;
  final void Function(ArtMarker marker) _selectMarker;
  final void Function(String? markerId) _setPinnedMarker;
  final void Function(MapTargetIntent intent, MapTargetResult result)
      _showFallback;
  final MapTargetTerminalCallback _onTerminal;
  final VoidCallback? _onTargetSubmitted;

  MapTargetIntent? _pending;
  MapTargetPhase _phase = MapTargetPhase.idle;
  bool _mapControllerReady = false;
  bool _styleReady = false;
  bool _driving = false;
  bool _driveAgain = false;
  bool _disposed = false;
  int _generation = 0;

  /// Counts the maps that were taken away under a target.
  int _mapEpoch = 0;
  String? _awaitingOverlayMarkerId;
  int? _awaitingOverlaySelectionToken;
  String? _pinnedMarkerId;
  Completer<MapTargetResult>? _completion;

  MapTargetIntent? get pending => _pending;
  MapTargetPhase get phase => _phase;

  static double focusZoomFor(MapTargetIntent intent) => math.max(
        intent.minZoom,
        math.max(
          MapScreenConstants.clusterMaxZoom + 1,
          MapMarkerCollisionConfig.spiderfyAutoExpandZoom,
        ),
      );

  Future<MapTargetResult> submit(MapTargetIntent intent) {
    if (_disposed || !intent.hasIdentity) {
      return Future<MapTargetResult>.value(MapTargetResult.notFound);
    }
    final previous = _pending;
    if (previous == null || previous.identityKey != intent.identityKey) {
      _onTargetSubmitted?.call();
    }
    if (previous != null) {
      _finish(previous, MapTargetResult.superseded, clearPin: true);
    } else {
      _clearPin();
    }
    _pending = intent;
    _completion = Completer<MapTargetResult>();
    _awaitingOverlayMarkerId = null;
    _awaitingOverlaySelectionToken = null;
    _phase = MapTargetPhase.waitingForMap;
    _generation += 1;
    _requestDrive();
    return _completion!.future;
  }

  void setMapControllerReady(bool ready) {
    if (_disposed || _mapControllerReady == ready) return;
    _mapControllerReady = ready;
    if (!ready) {
      _styleReady = false;
      _mapEpoch += 1;
    }
    _requestDrive();
  }

  void setStyleReady(bool ready) {
    if (_disposed || _styleReady == ready) return;
    _styleReady = ready;
    _requestDrive();
  }

  void notifyMarkersChanged() => _requestDrive();

  void acknowledgeOverlay(
    String markerId, {
    int? selectionToken,
  }) {
    if (_disposed || _phase != MapTargetPhase.waitingForOverlay) return;
    final normalizedId = markerId.trim();
    if (normalizedId.isEmpty || normalizedId != _awaitingOverlayMarkerId) {
      return;
    }
    final expectedToken = _awaitingOverlaySelectionToken;
    if (expectedToken != null && selectionToken != expectedToken) return;
    final intent = _pending;
    if (intent == null) return;
    _finish(intent, MapTargetResult.overlayOpened, clearPin: false);
  }

  void selectionChanged(
    String? markerId, {
    int? selectionToken,
  }) {
    if (_disposed) return;
    final normalizedId = markerId?.trim() ?? '';
    final expectedId = _awaitingOverlayMarkerId ?? _pinnedMarkerId;
    if (expectedId == null) return;
    if (normalizedId == expectedId) {
      if (_phase == MapTargetPhase.waitingForOverlay) {
        _awaitingOverlaySelectionToken = selectionToken;
      }
      return;
    }

    final intent = _pending;
    if (intent != null) {
      _finish(intent, MapTargetResult.cancelled, clearPin: true);
    } else {
      _clearPin();
    }
  }

  void cancel() {
    if (_disposed) return;
    final intent = _pending;
    if (intent != null) {
      _finish(intent, MapTargetResult.cancelled, clearPin: true);
    } else {
      _clearPin();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation += 1;
    _pending = null;
    final completion = _completion;
    _completion = null;
    _awaitingOverlayMarkerId = null;
    _awaitingOverlaySelectionToken = null;
    if (completion != null && !completion.isCompleted) {
      completion.complete(MapTargetResult.cancelled);
    }
    // The owning map is being torn down and can no longer refresh its layers.
    _pinnedMarkerId = null;
  }

  void _requestDrive() {
    if (_disposed || _pending == null) return;
    if (_driving) {
      _driveAgain = true;
      return;
    }
    unawaited(_drive());
  }

  Future<void> _drive() async {
    if (_disposed || _driving) return;
    _driving = true;
    MapTargetIntent? activeIntent;
    int? activeGeneration;
    try {
      do {
        _driveAgain = false;
        final intent = _pending;
        if (intent == null || _disposed) return;
        final generation = _generation;
        activeIntent = intent;
        activeGeneration = generation;

        if (!_mapControllerReady || !_styleReady) {
          _phase = MapTargetPhase.waitingForMap;
          return;
        }
        if (_phase == MapTargetPhase.waitingForOverlay) return;

        _phase = MapTargetPhase.resolving;
        // A warm viewport can contain a sibling, an old position or a
        // withdrawn pin. Artwork visits use only freshly read public pins.
        final artworkId = intent.artworkId?.trim() ?? '';
        var candidate =
            artworkId.isEmpty ? _resolve(intent, _loadedMarkers()) : null;
        // A failed exact-marker lookup does not end the search: the artwork
        // relation and the coordinates may still resolve it. It is reported as
        // a transient failure only when nothing else does.
        var markerLookupFailed = false;
        if (candidate == null) {
          final fetched = <ArtMarker>[];
          final markerId = intent.markerId;
          var excludeHint = false;
          if (markerId.isNotEmpty) {
            final lookup = await _lookupMarker(markerId);
            if (!_isCurrent(intent, generation)) return;
            switch (lookup) {
              case PublicEntityFound<ArtMarker>(:final value):
                if (artworkId.isEmpty ||
                    (value.id == markerId &&
                        value.isPublic &&
                        value.isActive &&
                        _resolve(intent, [value]) != null)) {
                  fetched.add(value);
                } else {
                  excludeHint = true;
                }
              case PublicEntityTransientFailure<ArtMarker>():
                markerLookupFailed = true;
              case PublicEntityNotFound<ArtMarker>():
                excludeHint = true;
            }
          }

          // A verified exact marker already wins the artwork ranking. Avoid
          // blocking its camera move on a second network request. A stale
          // hint, invalid position or different relation still needs lookup.
          if (artworkId.isNotEmpty && fetched.isEmpty) {
            List<ArtMarker> related;
            try {
              related = await _fetchMarkersByArtwork(artworkId);
            } catch (error) {
              if (!_isCurrent(intent, generation)) return;
              if (classifyPublicEntityLoadError<List<ArtMarker>>(error)
                  is PublicEntityTransientFailure<List<ArtMarker>>) {
                _finishTransientFailure(intent);
                return;
              }
              related = const [];
            }
            if (!_isCurrent(intent, generation)) return;
            fetched.addAll(related.where((marker) =>
                marker.isPublic &&
                marker.isActive &&
                marker.artworkId?.trim() == artworkId &&
                (!excludeHint || marker.id != markerId)));
          }

          final validated = _dedupeValidMarkers(fetched);
          if (validated.isNotEmpty) {
            _mergeMarkers(validated);
            if (!_isCurrent(intent, generation)) return;
          }
          candidate = _resolve(
            intent,
            artworkId.isEmpty ? _loadedMarkers() : validated,
          );
        }

        if (candidate == null &&
            artworkId.isEmpty &&
            intent.preferredPosition != null) {
          await _loadMarkersAround(intent.preferredPosition!);
          if (!_isCurrent(intent, generation)) return;
          candidate = _resolve(intent, _loadedMarkers());
        }

        if (candidate == null) {
          if (markerLookupFailed) {
            _finishTransientFailure(intent);
            return;
          }
          final position = intent.preferredPosition;
          if (position != null) {
            _phase = MapTargetPhase.movingCamera;
            final map = _mapEpoch;
            await _moveCamera(position, intent.minZoom);
            if (!_isCurrent(intent, generation)) return;
            if (map != _mapEpoch) {
              _driveAgain = true;
              continue;
            }
            _showFallback(intent, MapTargetResult.coordinatesOnly);
            _finish(intent, MapTargetResult.coordinatesOnly, clearPin: true);
          } else {
            _showFallback(intent, MapTargetResult.notFound);
            _finish(intent, MapTargetResult.notFound, clearPin: true);
          }
          return;
        }

        _pin(candidate.id);
        _phase = MapTargetPhase.movingCamera;
        final focusZoom = focusZoomFor(intent);
        final map = _mapEpoch;
        await _moveCamera(candidate.position, focusZoom);
        if (!_isCurrent(intent, generation)) return;
        await _awaitCameraArrival(candidate.position, focusZoom);
        if (!_isCurrent(intent, generation)) return;
        if (map != _mapEpoch) {
          _driveAgain = true;
          continue;
        }

        _awaitingOverlayMarkerId = candidate.id;
        _phase = MapTargetPhase.waitingForOverlay;
        _selectMarker(candidate);
      } while (_driveAgain);
    } catch (_) {
      final intent = activeIntent;
      final generation = activeGeneration;
      if (intent != null &&
          generation != null &&
          _isCurrent(intent, generation)) {
        try {
          _showFallback(intent, MapTargetResult.notFound);
        } catch (_) {
          // A fallback notice cannot prevent the not-found result from finishing.
        }
        _finish(intent, MapTargetResult.notFound, clearPin: true);
      }
    } finally {
      _driving = false;
      if (_driveAgain && !_disposed && _pending != null) {
        _requestDrive();
      }
    }
  }

  /// A fetch that throws is classified, not treated as "no marker": a rate
  /// limit or outage must not look like an absent marker.
  Future<PublicEntityLoadOutcome<ArtMarker>> _lookupMarker(
    String markerId,
  ) async {
    try {
      final marker = await _fetchMarkerById(markerId);
      return marker == null
          ? const PublicEntityNotFound()
          : PublicEntityFound(marker);
    } catch (error) {
      return classifyPublicEntityLoadError<ArtMarker>(error);
    }
  }

  void _finishTransientFailure(MapTargetIntent intent) {
    try {
      _showFallback(intent, MapTargetResult.transientFailure);
    } catch (_) {
      // A fallback notice cannot prevent the transient failure from finishing.
    }
    _finish(intent, MapTargetResult.transientFailure, clearPin: true);
  }

  ArtMarker? _resolve(MapTargetIntent intent, Iterable<ArtMarker> markers) {
    final resolved = resolveBestMarkerCandidate(
      markers.where((marker) => marker.hasValidPosition),
      exactMarkerId: intent.exactMarkerId,
      artworkId: intent.artworkId,
      subjectId: intent.subjectId,
      subjectType: intent.subjectType,
      preferredLabel: intent.preferredLabel,
      preferredPosition: intent.preferredPosition,
    );
    // The resolver treats the exact marker id as a hint and, when it is not
    // loaded, falls back to the nearest or lowest-id marker. With no artwork or
    // subject relation to narrow the set, that fallback would select an
    // unrelated marker from whatever the viewport happens to hold (a cold
    // /map/<id> link does not start near its target). Require the exact marker
    // so the coordinator fetches it by id instead.
    final exactId = intent.markerId;
    if (resolved != null &&
        exactId.isNotEmpty &&
        resolved.id != exactId &&
        _hasNoRelation(intent)) {
      return null;
    }
    return resolved;
  }

  static bool _hasNoRelation(MapTargetIntent intent) =>
      (intent.artworkId?.trim() ?? '').isEmpty &&
      (intent.subjectId?.trim() ?? '').isEmpty;

  bool _isCurrent(MapTargetIntent intent, int generation) =>
      !_disposed && identical(_pending, intent) && _generation == generation;

  List<ArtMarker> _dedupeValidMarkers(Iterable<ArtMarker> markers) {
    final byId = <String, ArtMarker>{};
    for (final marker in markers) {
      if (marker.id.trim().isEmpty || !marker.hasValidPosition) continue;
      byId[marker.id] = marker;
    }
    return byId.values.toList(growable: false);
  }

  void _pin(String markerId) {
    if (_pinnedMarkerId == markerId) return;
    _pinnedMarkerId = markerId;
    _setPinnedMarker(markerId);
  }

  void _clearPin() {
    if (_pinnedMarkerId == null) return;
    _pinnedMarkerId = null;
    _setPinnedMarker(null);
  }

  void _finish(
    MapTargetIntent intent,
    MapTargetResult result, {
    required bool clearPin,
  }) {
    if (!identical(_pending, intent)) return;
    _pending = null;
    final completion = _completion;
    _completion = null;
    _awaitingOverlayMarkerId = null;
    _awaitingOverlaySelectionToken = null;
    _phase = MapTargetPhase.completed;
    if (clearPin) _clearPin();
    if (completion != null && !completion.isCompleted) {
      completion.complete(result);
    }
    try {
      _onTerminal(intent, result);
    } catch (_) {
      // A host terminal callback cannot block intent cleanup.
    }
  }
}
