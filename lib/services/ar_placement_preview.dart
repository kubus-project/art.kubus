import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ar_placement_controller.dart';
import 'spatial_tracking_adapter.dart';
import '../config/config.dart';
import 'kubus_node_service.dart';
import 'spatial_content_proxy.dart';
import '../models/kubus_node_models.dart';
import 'ar_splat_placement.dart';

/// Resolves an AR model only while its owning screen still exists. A route
/// result that arrives after disposal never starts a proxy; a proxy that wins
/// the race after disposal is closed before it can enter the owner's list.
Future<String> resolveArPlacementAsset({
  required Future<List<KubusContentCandidate>> Function() resolveCandidates,
  required Future<SpatialContentProxy> Function(
    List<KubusContentCandidate> candidates,
  ) startProxy,
  required bool Function() isAlive,
  required void Function(SpatialContentProxy proxy) retainProxy,
}) async {
  final candidates = await resolveCandidates();
  if (!isAlive()) throw StateError('AR placement owner has left.');
  if (candidates.isEmpty) {
    throw StateError('No content route is available for this artwork.');
  }
  final proxy = await startProxy(candidates);
  if (!isAlive()) {
    await proxy.close();
    throw StateError('AR placement owner has left.');
  }
  retainProxy(proxy);
  return proxy.uri.toString();
}

/// Keeps one AR scene node in step with the placement the user is composing.
///
/// Placement used to hold a transform in Dart and only add a model when the
/// user confirmed, so "adjust then confirm" asked the user to aim at something
/// invisible. This owns a single preview node, moves/rotates/scales it live as
/// the controller changes, and either commits it or removes it — so the scene
/// never keeps an orphan behind.
class ArPlacementPreview {
  ArPlacementPreview({
    required SpatialTrackingAdapter tracking,
    required Future<String> Function(String raw) resolveModel,
    Future<String> Function(SpatialVariant variant)? resolveSplat,
    void Function()? cancelSplat,
    void Function(int generation, String artworkId, bool loading)?
        onPreviewLoading,
    void Function(String artworkId, Object error)? onError,
  })  : _tracking = tracking,
        _resolveModel = resolveModel,
        _resolveSplatAsset = resolveSplat,
        _cancelSplat = cancelSplat,
        _onPreviewLoading = onPreviewLoading,
        _onError = onError;

  final SpatialTrackingAdapter _tracking;
  final Future<String> Function(String raw) _resolveModel;
  final Future<String> Function(SpatialVariant variant)? _resolveSplatAsset;

  /// Ends the fetch of a scan nobody waits for any more, so the next choice
  /// does not stand behind it.
  final void Function()? _cancelSplat;
  final void Function(int generation, String artworkId, bool loading)?
      _onPreviewLoading;
  final void Function(String artworkId, Object error)? _onError;

  /// Node name currently in the scene, or null when nothing is previewed.
  String? _nodeName;

  /// Artwork the current node was built for, so selecting a different work
  /// replaces the node instead of retargeting the wrong model.
  String? _nodeArtworkId;
  String? _nodeAssetKey;

  /// Resolved model URI, cached so repositioning does not re-resolve content.
  String? _resolvedModelPath;
  String? _resolvedFromRaw;

  /// Last transform known to be applied to the native hierarchy. This lets
  /// gestures update only their local component; scale/rotation must not even
  /// request a replacement ARCore anchor.
  ArPlacementTransform? _appliedTransform;

  /// Serializes scene mutations. Two overlapping syncs could otherwise add a
  /// second node while the first is still resolving its model.
  Future<void> _queue = Future<void>.value();
  ArPlacementController? _latestPlacement;
  Future<void>? _syncing;

  /// The model being loaded for the present choice. While it stands,
  /// [_syncing] waits for it; [_discardPendingModel] ends the wait early.
  _PendingModelPreview? _pendingModelPreview;
  int _syncGeneration = 0;
  int _latestGeneration = 0;
  String? _wantedArtworkId;
  String? _wantedAssetKey;
  bool _wantedHasTransform = false;

  /// The work and scan whose file is being fetched now.
  (String, String?)? _fetchingSplat;

  bool _disposed = false;

  /// The node name a preview for [artworkId] uses.
  static String nodeNameFor(String artworkId) => 'placement-preview-$artworkId';

  @visibleForTesting
  String? get nodeName => _nodeName;

  /// Whether a preview node is currently in the scene.
  bool get hasPreview => _nodeName != null;

  /// Brings the scene in line with [placement].
  ///
  /// Adds the node on the first hit-tested pose, updates it in place for every
  /// later change, and removes it when the placement is cancelled.
  Future<void> sync(ArPlacementController placement) {
    if (_disposed) return Future<void>.value();
    _wantedArtworkId = placement.artworkId;
    _wantedAssetKey = _assetKey(placement);
    _wantedHasTransform = placement.transform != null;
    _latestPlacement = placement;
    _latestGeneration = ++_syncGeneration;
    final fetching = _fetchingSplat;
    if (fetching != null && !_isWanted(fetching.$1, fetching.$2)) {
      _fetchingSplat = null;
      _cancelSplat?.call();
    }
    final loading = _pendingModelPreview;
    if (loading != null) {
      final transform = placement.transform;
      if (transform != null && _isWanted(loading.artworkId, loading.assetKey)) {
        // Still the model being loaded: it appears at the newest pose.
        loading.transform = transform;
      } else {
        // Nobody waits for this model any more, so the next choice must not
        // stand behind it either.
        unawaited(_discardPendingModel());
      }
    }
    // Gesture updates can arrive every frame. If native work is still in
    // flight, retain just the newest transform and apply it next; replaying
    // every intermediate scale/yaw creates a visible backlog.
    return _syncing ??= _drainLatestSync();
  }

  Future<void> _drainLatestSync() async {
    try {
      while (!_disposed && _latestPlacement != null) {
        final placement = _latestPlacement!;
        final generation = _latestGeneration;
        _latestPlacement = null;
        await _sync(placement, generation);
      }
    } finally {
      _syncing = null;
    }
  }

  Future<void> _sync(
    ArPlacementController placement,
    int generation,
  ) async {
    if (_disposed) return;
    final artworkId = placement.artworkId;
    final transform = placement.transform;
    final assetKey = _assetKey(placement);

    // A confirmed placement is no longer a preview: the node has been handed to
    // the scene by commit(). Rebuilding one here would add a second node under
    // the same name, on top of the placed artwork.
    if (placement.state == ArPlacementState.confirmed) return;

    // Nothing to show: no artwork, or an artwork with no chosen pose yet.
    if (artworkId == null || transform == null) {
      await _removeNode();
      return;
    }

    // A different artwork means a different model; the old node must go first.
    if (_nodeArtworkId != null &&
        (_nodeArtworkId != artworkId || _nodeAssetKey != assetKey)) {
      await _removeNode();
    }
    if (!_isWanted(artworkId, assetKey)) return;

    if (_nodeName == null) {
      final splatVariant = placement.splatVariant;
      if (splatVariant != null) {
        final metadata = placement.splatMetadata;
        final resolve = _resolveSplatAsset;
        if (metadata == null || resolve == null) return;
        _onPreviewLoading?.call(generation, artworkId, true);
        try {
          _fetchingSplat = (artworkId, assetKey);
          final splatPath = await _resolveSplat(splatVariant, resolve);
          _fetchingSplat = null;
          if (!_isWanted(artworkId, assetKey)) return;
          final name = nodeNameFor(artworkId);
          await _tracking.addAnchoredSplat(
            splatPath: splatPath,
            format: ArSplatPlacementRules.formatOf(splatVariant)!,
            metadata: metadata,
            anchor: transform.anchor,
            localYawRadians: transform.localYawRadians,
            localScale: transform.localScale,
            name: name,
          );
          if (!_isWanted(artworkId, assetKey)) {
            await _removeNamedNode(name);
            return;
          }
          _nodeName = name;
          _nodeArtworkId = artworkId;
          _nodeAssetKey = assetKey;
          _appliedTransform = transform;
        } on ArSplatLoadCancelled {
          // Somebody ended this fetch on purpose. The same scan may already be
          // wanted again, so the names alone cannot tell; it is never a fault.
        } catch (error) {
          if (_isWanted(artworkId, assetKey)) _onError?.call(artworkId, error);
        } finally {
          _fetchingSplat = null;
          _onPreviewLoading?.call(generation, artworkId, false);
        }
        return;
      }
      final raw = placement.modelPath ?? '';
      if (raw.trim().isEmpty) return;
      _onPreviewLoading?.call(generation, artworkId, true);
      final pending = _PendingModelPreview(
        name: nodeNameFor(artworkId),
        artworkId: artworkId,
        assetKey: assetKey,
        generation: generation,
        transform: transform,
      );
      _pendingModelPreview = pending;
      unawaited(_loadModelPreview(pending, raw));
      await pending.completed.future;
      return;
    }

    final previous = _appliedTransform;
    try {
      final updated = await _tracking.updateAnchoredNode(
        name: _nodeName!,
        anchor:
            previous == null || !_sameAnchor(previous.anchor, transform.anchor)
                ? transform.anchor
                : null,
        localYawRadians: previous == null ||
                previous.localYawRadians != transform.localYawRadians
            ? transform.localYawRadians
            : null,
        localScale:
            previous == null || previous.localScale != transform.localScale
                ? transform.localScale
                : null,
      );
      if (!updated) {
        // The session dropped the node underneath us (a re-created scene, for
        // instance). Rebuild from the stored anchor pose and local transform;
        // the anchor world position is never reused as a child-local offset.
        _nodeName = null;
        _nodeArtworkId = null;
        _nodeAssetKey = null;
        _appliedTransform = null;
        await _sync(placement, generation);
      } else {
        _appliedTransform = transform;
      }
    } catch (error) {
      if (_isWanted(artworkId, assetKey)) _onError?.call(artworkId, error);
    }
  }

  /// Promotes the preview to the confirmed placement.
  ///
  /// The preview node already sits at the chosen pose, so it becomes the placed
  /// node rather than being torn down and rebuilt — which would make the
  /// artwork blink at the moment the user commits.
  Future<String?> commit() async {
    while (_syncing != null) {
      final syncing = _syncing!;
      await syncing;
    }
    return _enqueue(() async {
      final name = _nodeName;
      _nodeName = null;
      _nodeArtworkId = null;
      _nodeAssetKey = null;
      return name;
    });
  }

  /// Removes the preview node, leaving nothing in the scene.
  Future<void> clear() {
    // A pose kept for later belongs to the preview that ends here.
    _latestPlacement = null;
    return _enqueue(_removeNode);
  }

  /// Ends a model load nobody waits for any more. The scene drops the node
  /// first, so that a new node of the same name can never be the one removed.
  Future<void> _discardPendingModel() async {
    final pending = _pendingModelPreview;
    if (pending == null) return;
    _pendingModelPreview = null;
    await _removeNamedNode(pending.name);
    _finishModelLoad(pending);
  }

  void _finishModelLoad(_PendingModelPreview pending) {
    if (identical(_pendingModelPreview, pending)) _pendingModelPreview = null;
    if (pending.completed.isCompleted) return;
    pending.completed.complete();
    _onPreviewLoading?.call(pending.generation, pending.artworkId, false);
  }

  Future<void> _removeNode() async {
    await _discardPendingModel();
    final name = _nodeName;
    _nodeName = null;
    _nodeArtworkId = null;
    _nodeAssetKey = null;
    _appliedTransform = null;
    if (name != null) await _removeNamedNode(name);
  }

  Future<String> _resolve(String raw) async {
    if (_resolvedFromRaw == raw && _resolvedModelPath != null) {
      return _resolvedModelPath!;
    }
    final resolved = await _resolveModel(raw);
    _resolvedFromRaw = raw;
    _resolvedModelPath = resolved;
    return resolved;
  }

  Future<String> _resolveSplat(
    SpatialVariant variant,
    Future<String> Function(SpatialVariant variant) resolve,
  ) async {
    // The loader owns path validation and cache reclamation. Temporary paths
    // must be checked again after Android reclaims cache files.
    return resolve(variant);
  }

  bool _isWanted(String artworkId, String? assetKey) =>
      !_disposed &&
      _wantedHasTransform &&
      _wantedArtworkId == artworkId &&
      _wantedAssetKey == assetKey;

  String? _assetKey(ArPlacementController placement) {
    final variant = placement.splatVariant;
    if (variant != null) {
      return 'splat:${variant.cid}:${ArSplatPlacementRules.formatOf(variant)}';
    }
    return 'model:${placement.modelPath ?? ''}';
  }

  Future<void> _removeNamedNode(String name) async {
    try {
      await _tracking.removeNode(name);
    } catch (error) {
      // A node that is already gone is not a failure worth surfacing.
      if (kDebugMode) {
        AppConfig.debugPrint('ArPlacementPreview: remove failed: $error');
      }
    }
  }

  static bool _sameAnchor(
    ArPlacementAnchorPose first,
    ArPlacementAnchorPose second,
  ) =>
      first.position.x == second.position.x &&
      first.position.y == second.position.y &&
      first.position.z == second.position.z &&
      first.rotation.x == second.rotation.x &&
      first.rotation.y == second.rotation.y &&
      first.rotation.z == second.rotation.z &&
      first.rotation.w == second.rotation.w;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return next;
  }

  void dispose() {
    _disposed = true;
    _latestPlacement = null;
    _wantedHasTransform = false;
    _wantedArtworkId = null;
    _wantedAssetKey = null;
    _nodeName = null;
    _nodeArtworkId = null;
    _nodeAssetKey = null;
    final pending = _pendingModelPreview;
    _pendingModelPreview = null;
    // The load itself ends the wait, once what it had opened is closed again.
    if (pending != null) unawaited(_removeNamedNode(pending.name));
  }

  Future<void> _loadModelPreview(
    _PendingModelPreview pending,
    String raw,
  ) async {
    // [sync], [clear] and [dispose] take the entry away when the model is no
    // longer wanted, so holding it is the only question to ask.
    bool wanted() => identical(_pendingModelPreview, pending);
    try {
      final modelPath = await _resolve(raw);
      if (!wanted()) return;
      final transform = pending.transform;
      await _tracking.addAnchoredModel(
        modelPath: modelPath,
        anchor: transform.anchor,
        localYawRadians: transform.localYawRadians,
        localScale: transform.localScale,
        name: pending.name,
      );
      if (!wanted()) {
        // It arrived after all. The same work may already stand here again
        // under this name; that one stays.
        if (_nodeName != pending.name &&
            _pendingModelPreview?.name != pending.name) {
          await _removeNamedNode(pending.name);
        }
        return;
      }
      _nodeName = pending.name;
      _nodeArtworkId = pending.artworkId;
      _nodeAssetKey = pending.assetKey;
      // A pose chosen since then is applied by the next round of [_syncing].
      _appliedTransform = transform;
    } catch (error) {
      if (wanted() && !_isModelLoadCancelled(error)) {
        _onError?.call(pending.artworkId, error);
      }
    } finally {
      _finishModelLoad(pending);
    }
  }

  static bool _isModelLoadCancelled(Object error) {
    if (error is! PlatformException || error.code != 'model_load_failed') {
      return false;
    }
    final details = error.details;
    return details is Map && details['type'] == 'cancelled';
  }
}

class _PendingModelPreview {
  _PendingModelPreview({
    required this.name,
    required this.artworkId,
    required this.assetKey,
    required this.generation,
    required this.transform,
  });

  final String name;
  final String artworkId;
  final String? assetKey;
  final int generation;
  final Completer<void> completed = Completer<void>();
  ArPlacementTransform transform;
}
