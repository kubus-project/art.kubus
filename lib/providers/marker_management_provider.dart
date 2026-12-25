import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/art_marker.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/achievement_service.dart';
import '../services/map_marker_service.dart';
import '../services/telemetry/contribution_type.dart';
import '../services/telemetry/telemetry_service.dart';
import '../services/telemetry/telemetry_uuid.dart';

class MarkerManagementProvider extends ChangeNotifier {
  MarkerManagementProvider({
    MarkerBackendApi? api,
    MapMarkerService? mapMarkerService,
    TelemetryService? telemetry,
  })  : _api = api ?? BackendApiService(),
        _mapMarkerService = mapMarkerService ?? MapMarkerService(),
        _telemetry = telemetry ?? TelemetryService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  final MarkerBackendApi _api;
  final MapMarkerService _mapMarkerService;
  final TelemetryService _telemetry;

  String? _boundWallet;
  bool _initialized = false;
  bool _loading = false;
  String? _error;
  bool _readFailed = false;
  List<ArtMarker> _markers = const <ArtMarker>[];

  // Off the list already, while the server has not answered yet.
  final Map<String, ArtMarker> _deleting = <String, ArtMarker>{};

  // Bumped on every account change. A /mine fetch started under the previous
  // account compares against it before writing its result.
  int _identityEpoch = 0;
  String _heldAccountKey = AccountIdentity.accountKey;

  // Cache + de-dupe for /mine marker list.
  static const Duration _cacheTtl = Duration(seconds: 30);
  DateTime? _lastFetch;
  Future<void>? _inFlightRefresh;
  final Map<String, Future<ArtMarker?>> _createInFlightByNonce =
      <String, Future<ArtMarker?>>{};

  /// The marker as it stood, while its deletion waits for the server: its open
  /// editor stays, so that a refusal can be said there.
  ArtMarker? markerBeingDeleted(String? id) => _deleting[id];

  bool get initialized => _initialized;
  bool get isLoading => _loading;
  bool get hasLoaded => _lastFetch != null;
  String? get error => _error;

  /// The last read of the list failed. A failed write says so where it was
  /// asked for and leaves the list as it is.
  bool get readFailed => _readFailed;
  List<ArtMarker> get markers => List<ArtMarker>.unmodifiable(_markers);

  /// Merge a marker into the local list (used when markers are created/updated
  /// from other surfaces like the map screen).
  void ingestMarker(ArtMarker marker) {
    _markers = <ArtMarker>[marker, ..._markers.where((m) => m.id != marker.id)];
    notifyListeners();
  }

  void bindWallet(String? walletAddress) {
    final normalized = (walletAddress ?? '').trim();
    if (normalized == (_boundWallet ?? '')) return;
    _boundWallet = normalized.isEmpty ? null : normalized;

    // Ensure the API layer knows which wallet should be considered "active"
    // for ownership-gated endpoints like marker update/delete.
    final api = _api;
    if (api is BackendApiService) {
      api.setPreferredWalletAddress(_boundWallet);
    }

    _initialized = false;
    _error = null;
    _readFailed = false;
    _markers = const <ArtMarker>[];
    _lastFetch = null;
    _inFlightRefresh = null;
    // Schedule notifyListeners in microtask to avoid synchronous notification
    // during ProxyProvider update callback, which could cause infinite recursion.
    Future.microtask(notifyListeners);
  }

  /// The /mine list belongs to the account it was fetched for. A walletless
  /// switch leaves the wallet empty on both sides, so [bindWallet] cannot see
  /// it. The identity change clears the list, and any fetch still in flight
  /// for the previous account is dropped when it returns.
  void _handleAccountIdentityChanged() {
    final key = AccountIdentity.accountKey;
    // A wallet linked to the signed-in account announces a change too, and
    // that account's in-flight create/update/delete is still its own.
    if (key.isNotEmpty && key == _heldAccountKey) return;
    _heldAccountKey = key;
    _identityEpoch += 1;
    _initialized = false;
    _loading = false;
    _error = null;
    _readFailed = false;
    _markers = const <ArtMarker>[];
    _deleting.clear();
    _lastFetch = null;
    _inFlightRefresh = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  Future<void> initialize({bool force = false}) async {
    if (_loading) return;

    final token = (_api.getAuthToken() ?? '').trim();
    if (token.isEmpty) {
      // Important: do NOT permanently mark initialized when auth isn't ready yet.
      // This provider is wired via ProxyProvider update() and will be called
      // again once auth is loaded.
      _initialized = false;
      return;
    }

    if (_initialized && !force) return;
    _initialized = true;
    await refresh(force: true);
  }

  Future<void> refresh({bool force = false}) async {
    // If a refresh is already running, await it so callers don't race / return early.
    final inflight = _inFlightRefresh;
    if (inflight != null) {
      await inflight;
      return;
    }

    final token = (_api.getAuthToken() ?? '').trim();
    if (token.isEmpty) {
      // Auth not ready (or user signed out). Keep provider re-initializable.
      _initialized = false;
      if (_markers.isNotEmpty || _error != null) {
        _markers = const <ArtMarker>[];
        _error = null;
        _readFailed = false;
        notifyListeners();
      }
      return;
    }

    _initialized = true;

    if (!force && _markers.isNotEmpty && _lastFetch != null) {
      final age = DateTime.now().difference(_lastFetch!);
      if (age <= _cacheTtl) {
        return;
      }
    }

    Future<void> run() async {
      final epoch = _identityEpoch;
      _loading = true;
      _error = null;
      _readFailed = false;
      notifyListeners();
      try {
        final results = await _api.getMyArtMarkers().timeout(
              const Duration(seconds: 20),
            );
        // A list fetched under a previous account must not reach this one.
        if (epoch != _identityEpoch) return;
        _markers = results;
        _lastFetch = DateTime.now();
      } catch (e) {
        if (epoch == _identityEpoch) {
          _error = e.toString();
          _readFailed = true;
        }
        if (kDebugMode) {
          debugPrint('MarkerManagementProvider: refresh failed: $e');
        }
      } finally {
        // A stale run must not clear the loading flag of the newer account's fetch.
        if (epoch == _identityEpoch) {
          _loading = false;
          notifyListeners();
        }
      }
    }

    final future = run();
    _inFlightRefresh = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightRefresh, future)) _inFlightRefresh = null;
    }
  }

  ArtMarker _applyUpdatesToMarker(
    ArtMarker base,
    Map<String, dynamic> updates,
  ) {
    String? name;
    String? description;
    String? category;

    if (updates.containsKey('name')) name = updates['name']?.toString();
    if (updates.containsKey('description')) {
      description = updates['description']?.toString();
    }
    if (updates.containsKey('category')) {
      category = updates['category']?.toString();
    }

    // Coordinate updates can arrive in a few shapes.
    final latRaw =
        updates['latitude'] ?? updates['lat'] ?? updates['position']?['lat'];
    final lngRaw =
        updates['longitude'] ?? updates['lng'] ?? updates['position']?['lng'];
    final lat = latRaw is num
        ? latRaw.toDouble()
        : double.tryParse(latRaw?.toString() ?? '');
    final lng = lngRaw is num
        ? lngRaw.toDouble()
        : double.tryParse(lngRaw?.toString() ?? '');
    final hasNewPos = lat != null && lng != null;

    final isPublic =
        updates.containsKey('isPublic') ? updates['isPublic'] == true : null;
    final isActive =
        updates.containsKey('isActive') ? updates['isActive'] == true : null;
    final requiresProximity = updates.containsKey('requiresProximity')
        ? updates['requiresProximity'] == true
        : null;
    final activationRadiusRaw = updates['activationRadius'];
    final activationRadius = activationRadiusRaw is num
        ? activationRadiusRaw.toDouble()
        : double.tryParse(activationRadiusRaw?.toString() ?? '');

    final metadata = updates.containsKey('metadata') &&
            updates['metadata'] is Map<String, dynamic>
        ? <String, dynamic>{
            ...(base.metadata ?? const {}),
            ...(updates['metadata'] as Map<String, dynamic>),
          }
        : base.metadata;

    return base.copyWith(
      name: name,
      description: description,
      category: category,
      position: hasNewPos ? LatLng(lat, lng) : null,
      isPublic: isPublic,
      isActive: isActive,
      requiresProximity: requiresProximity,
      activationRadius: activationRadius,
      metadata: metadata,
      updatedAt: DateTime.now(),
    );
  }

  bool _markerReflectsRequestedUpdates(
    ArtMarker marker,
    Map<String, dynamic> updates,
  ) {
    final requestedName = updates['name'] ?? updates['title'];
    if (requestedName != null && marker.name != requestedName.toString()) {
      return false;
    }

    if (updates.containsKey('description')) {
      final expected = (updates['description'] ?? '').toString();
      if (marker.description != expected) return false;
    }

    if (updates.containsKey('category')) {
      final expected = (updates['category'] ?? '').toString();
      if (expected.isNotEmpty && marker.category != expected) return false;
    }

    if (updates.containsKey('isPublic') &&
        marker.isPublic != (updates['isPublic'] == true)) {
      return false;
    }

    if (updates.containsKey('isActive') &&
        marker.isActive != (updates['isActive'] == true)) {
      return false;
    }

    if (updates.containsKey('requiresProximity') &&
        marker.requiresProximity != (updates['requiresProximity'] == true)) {
      return false;
    }

    if (updates.containsKey('activationRadius')) {
      final raw = updates['activationRadius'];
      final expected =
          raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
      if (expected != null &&
          (marker.activationRadius - expected).abs() > 0.0001) {
        return false;
      }
    }

    final latRaw =
        updates['latitude'] ?? updates['lat'] ?? updates['position']?['lat'];
    final lngRaw =
        updates['longitude'] ?? updates['lng'] ?? updates['position']?['lng'];
    final expectedLat = latRaw is num
        ? latRaw.toDouble()
        : double.tryParse(latRaw?.toString() ?? '');
    final expectedLng = lngRaw is num
        ? lngRaw.toDouble()
        : double.tryParse(lngRaw?.toString() ?? '');
    if (expectedLat != null &&
        (marker.position.latitude - expectedLat).abs() > 0.000001) {
      return false;
    }
    if (expectedLng != null &&
        (marker.position.longitude - expectedLng).abs() > 0.000001) {
      return false;
    }

    final requestedMetadata = updates['metadata'];
    if (requestedMetadata is Map<String, dynamic>) {
      final markerMeta = marker.metadata ?? const <String, dynamic>{};
      for (final entry in requestedMetadata.entries) {
        if (markerMeta[entry.key] != entry.value) return false;
      }
    }

    return true;
  }

  Future<ArtMarker?> createMarker(Map<String, dynamic> payload) async {
    String? clientNonce;
    final normalizedPayload = Map<String, dynamic>.from(payload);
    try {
      final rawMeta = normalizedPayload['metadata'];
      final meta = rawMeta is Map
          ? Map<String, dynamic>.from(
              rawMeta.map((key, value) => MapEntry(key.toString(), value)),
            )
          : <String, dynamic>{};

      clientNonce = meta['clientNonce']?.toString().trim();
      if (clientNonce != null && clientNonce.isEmpty) clientNonce = null;
      clientNonce ??= TelemetryUuid.v4();

      meta['clientNonce'] = clientNonce;
      meta.putIfAbsent(
        'clientCreatedAtMs',
        () => DateTime.now().millisecondsSinceEpoch,
      );
      normalizedPayload['metadata'] = meta;
    } catch (_) {
      // Best-effort; keep original payload and disable nonce recovery.
      clientNonce = null;
    }

    final nonceKey = clientNonce?.trim();
    if (nonceKey != null && nonceKey.isNotEmpty) {
      final existing = _createInFlightByNonce[nonceKey];
      if (existing != null) return existing;

      final future = _createMarkerInternal(normalizedPayload, nonceKey);
      _createInFlightByNonce[nonceKey] = future;
      future.whenComplete(() {
        _createInFlightByNonce.remove(nonceKey);
      });
      return future;
    }

    return _createMarkerInternal(normalizedPayload, clientNonce);
  }

  Future<ArtMarker?> _createMarkerInternal(
    Map<String, dynamic> normalizedPayload,
    String? clientNonce,
  ) async {
    final epoch = _identityEpoch;
    _noteContributionStarted();
    try {
      final created = await _api
          .createArtMarkerRecord(normalizedPayload)
          .timeout(const Duration(seconds: 20));
      if (epoch != _identityEpoch) {
        // Submitted under a previous account: the marker stays out of the
        // current account's list and map. The publish is still counted.
        if (created != null) _noteContributionPublished();
        return created;
      }
      if (created == null) {
        if (clientNonce != null && clientNonce.isNotEmpty) {
          await refresh(force: true);
          if (epoch != _identityEpoch) return null;
          for (final marker in _markers) {
            if ((marker.metadata?['clientNonce'] ?? '').toString() ==
                clientNonce) {
              _mapMarkerService.notifyMarkerUpserted(marker);
              _noteContributionPublished();
              return marker;
            }
          }
        }
        return null;
      }
      _markers = <ArtMarker>[
        created,
        ..._markers.where((m) => m.id != created.id),
      ];
      _mapMarkerService.notifyMarkerUpserted(created);
      _trackStreetArtAchievements(created);
      _noteContributionPublished();
      notifyListeners();
      return created;
    } catch (e) {
      if (epoch != _identityEpoch) return null;
      _error = e.toString();
      if (kDebugMode) {
        debugPrint('MarkerManagementProvider: create failed: $e');
      }
      if (clientNonce != null && clientNonce.isNotEmpty) {
        try {
          await refresh(force: true);
          if (epoch != _identityEpoch) return null;
          for (final marker in _markers) {
            if ((marker.metadata?['clientNonce'] ?? '').toString() ==
                clientNonce) {
              _mapMarkerService.notifyMarkerUpserted(marker);
              _trackStreetArtAchievements(marker);
              _noteContributionPublished();
              return marker;
            }
          }
        } catch (_) {
          // Ignore recovery failures.
        }
      }
      if (epoch != _identityEpoch) return null;
      notifyListeners();
      return null;
    }
  }

  /// Record that a marker was published.
  ///
  /// Publishing a marker is the platform's meaningful contribution, and it is
  /// what "activated" means for paid acquisition reporting. The event type
  /// already existed but had no call site, so activation was unmeasurable.
  ///
  /// Called from every path that returns a published marker, including the two
  /// nonce-recovery branches. Those recover submissions where the request timed
  /// out or returned null *after* the backend committed — precisely the slow
  /// ones, which would otherwise be the submissions missing from activation
  /// reporting.
  ///
  /// This provider owns its own telemetry because it is a real production entry
  /// point in its own right: `marker_editor_view` calls it directly and it
  /// talks to `BackendApiService` itself rather than delegating to
  /// [MapMarkerService]. The map screens use the other path. Since neither
  /// wraps the other, one submission can only ever traverse one of them, so
  /// both instrumenting themselves produces one event per marker rather than
  /// two.
  ///
  /// The recovery branches are guarded per submission by [_createInFlightByNonce]
  /// and are mutually exclusive with the direct-success branch, so a recovered
  /// creation emits exactly one submitted event, never zero and never two.
  void _noteContributionStarted() {
    unawaited(
      _telemetry
          .trackContributionStarted(type: ContributionType.marker)
          .catchError((_) {}),
    );
  }

  void _noteContributionPublished() {
    unawaited(
      _telemetry
          .trackSuccessfulContribution(ContributionType.marker)
          .catchError((_) {}),
    );
  }

  Future<ArtMarker?> updateMarker(
    String markerId,
    Map<String, dynamic> updates,
  ) async {
    final id = markerId.trim();
    if (id.isEmpty) return null;
    final epoch = _identityEpoch;
    final index = _markers.indexWhere((m) => m.id == id);
    final before = index >= 0 ? _markers[index] : null;
    ArtMarker? optimistic;
    if (before != null) {
      optimistic = _applyUpdatesToMarker(before, updates);
      _markers = _markers
          .map((m) => m.id == id ? optimistic! : m)
          .toList(growable: false);
      _mapMarkerService.notifyMarkerUpserted(optimistic);
      notifyListeners();
    }

    try {
      final updated = await _api
          .updateArtMarkerRecord(id, updates)
          .timeout(const Duration(seconds: 20));
      if (epoch != _identityEpoch) return updated;
      if (updated == null) {
        if (before != null) {
          _markers = _markers
              .map((m) => m.id == id ? before : m)
              .toList(growable: false);
          _mapMarkerService.notifyMarkerUpserted(before);
          notifyListeners();
        }
        return null;
      }

      if (!_markerReflectsRequestedUpdates(updated, updates)) {
        if (before != null) {
          _markers = _markers
              .map((m) => m.id == id ? before : m)
              .toList(growable: false);
          _mapMarkerService.notifyMarkerUpserted(before);
          notifyListeners();
        }
        _error = 'Marker update was not persisted';
        return null;
      }

      final updatedIndex = _markers.indexWhere((m) => m.id == id);
      if (updatedIndex >= 0) {
        _markers = _markers
            .map((m) => m.id == id ? updated : m)
            .toList(growable: false);
      } else {
        _markers = <ArtMarker>[updated, ..._markers];
      }
      _mapMarkerService.notifyMarkerUpserted(updated);
      _lastFetch = DateTime.now();
      notifyListeners();
      return updated;
    } catch (e) {
      if (epoch != _identityEpoch) return null;
      _error = e.toString();
      if (kDebugMode) {
        debugPrint(
          'MarkerManagementProvider.updateMarker: update failed for $id: $e',
        );
      }

      if (before != null) {
        _markers = _markers
            .map((m) => m.id == id ? before : m)
            .toList(growable: false);
        _mapMarkerService.notifyMarkerUpserted(before);
      }
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteMarker(String markerId) async {
    final id = markerId.trim();
    if (id.isEmpty) return false;
    final epoch = _identityEpoch;
    final before = _markers;
    if (!_markers.any((m) => m.id == id)) return false;

    // Optimistic removal.
    _deleting[id] = _markers.firstWhere((m) => m.id == id);
    _markers = _markers.where((m) => m.id != id).toList(growable: false);
    _mapMarkerService.notifyMarkerDeleted(id);
    notifyListeners();

    try {
      final ok = await _api
          .deleteArtMarkerRecord(id)
          .timeout(const Duration(seconds: 20));
      if (epoch != _identityEpoch) return ok;
      _deleting.remove(id);
      if (!ok) {
        _markers = before;
        _mapMarkerService.notifyMarkerUpserted(
          before.firstWhere((m) => m.id == id),
        );
        notifyListeners();
        return false;
      }
      _lastFetch = DateTime.now();
      notifyListeners();
      return true;
    } catch (e) {
      if (epoch != _identityEpoch) return false;
      _deleting.remove(id);
      _error = e.toString();
      _markers = before;
      try {
        _mapMarkerService.notifyMarkerUpserted(
          before.firstWhere((m) => m.id == id),
        );
      } catch (_) {}
      notifyListeners();
      return false;
    }
  }

  void _trackStreetArtAchievements(ArtMarker marker) {
    Future<void>(() async {
      try {
        final backendApi = _api is BackendApiService ? _api : null;
        await AchievementService().trackPublicStreetArtMarkerAdded(
          marker: marker,
          loadMyMarkers: _api.getMyArtMarkers,
          userId: backendApi?.getCurrentAuthWalletAddress() ?? marker.createdBy,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            'MarkerManagementProvider: street-art achievement tracking failed: $e',
          );
        }
      }
    });
  }
}
