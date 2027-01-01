import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/artwork.dart';
import '../models/artwork_comment.dart';
import '../models/kubus_node_models.dart';
import '../services/ar_content_service.dart';
import '../services/art_content_service.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/public_entity_load_outcome.dart';
import '../services/user_action_logger.dart';
import '../utils/artwork_author_key.dart';
import '../utils/wallet_utils.dart';
import 'saved_items_provider.dart';
import '../models/account_security.dart';
import 'account_security_provider.dart';

enum ArtworkReservationKind { publication, deletion, edition }

class ArtworkCommentEditAlreadyInFlightException implements Exception {
  const ArtworkCommentEditAlreadyInFlightException();
}

class ArtworkProvider extends ChangeNotifier {
  final List<Artwork> _artworks = [];
  final Map<String, Artwork> _artworkById = <String, Artwork>{};
  final Map<String, List<ArtworkComment>> _comments = {};
  final Map<String, String?> _commentLoadErrors = <String, String?>{};
  final Map<String, String?> _commentSubmitErrors = <String, String?>{};
  final Map<String, int> _commentOperationGenerations = <String, int>{};
  final Set<String> _commentLikesUnderWay = <String>{};
  final Map<String, bool> _loadingStates = {};
  final Map<String, int> _loadingGenerations = <String, int>{};
  final Map<String, Future<bool>> _inFlightLikeWrites =
      <String, Future<bool>>{};
  final Map<String, Completer<bool>> _likeWriteCompleters =
      <String, Completer<bool>>{};
  final Map<String, (ArtworkReservationKind, Object)> _artworkReservations =
      <String, (ArtworkReservationKind, Object)>{};
  int _loadingSequence = 0;
  final Set<String> _walletsWithPrivateArtworks = <String>{};
  final Set<String> _walletsWithPublicArtworks = <String>{};
  // Artwork ids listed for each walletless account (keyed by account id).
  final Map<String, Set<String>> _artworkIdsByAccount = <String, Set<String>>{};
  final Map<String, Set<String>> _artworkIdsByProfile = <String, Set<String>>{};
  final Map<String, String> _authorListErrors = <String, String>{};
  String? _error;
  SavedItemsProvider? _savedItemsProvider;
  final ArtworkBackendApi _backendApi;
  final BackendApiService? _spatialApi;
  final Map<String, ArtworkSpatialHistory> _spatialHistory = {};
  final Map<String, Future<ArtworkSpatialHistory>> _spatialHistoryLoads = {};
  final Map<String, String> _spatialHistoryErrors = {};
  final Map<String, Future<Artwork?>> _inFlightArtworkFetches =
      <String, Future<Artwork?>>{};
  final Map<String, Future<Artwork?>> _inFlightArtworkDetailRefreshes =
      <String, Future<Artwork?>>{};
  // Ids whose latest detail refresh was answered 404 or 410 (see
  // [detailRefreshFoundNotFound]).
  final Set<String> _detailRefreshNotFoundIds = <String>{};
  // Individual detail requests may return artwork outside the first page used
  // by the startup list. Keep those records available for the provider's
  // lifetime instead of treating an omitted first-page row as a deletion.
  final Set<String> _supplementalArtworkIds = <String>{};
  // Permission is coupled to the URLs from the current detail response. List,
  // wallet, and local upserts cannot introduce different media under that grant.
  final Map<String, Artwork> _trustedCurrentMediaDetails = <String, Artwork>{};
  // Account switches invalidate grants but keep an in-memory deny-only marker
  // until a fresh current read for that identity replaces it.
  final Set<String> _currentMediaDenyIds = <String>{};
  Future<void>? _inFlightLoadArtworks;
  DateTime? _lastArtworksLoadAt;
  // Bumped by clearAccountScopedState. A response that started under an
  // earlier account is dropped instead of merged into the next account's cache.
  int _accountEpoch = 0;
  static const Duration _artworksFreshWindow = Duration(seconds: 60);

  // Invalidate pending history operations on account changes and guest exit.
  int _historyGeneration = 0;
  final List<ViewHistoryEntry> _viewHistory = <ViewHistoryEntry>[];
  bool _historyLoaded = false;
  bool _historyUnreadable = false;
  AccountSecurityModel? _retentionAppliedFor;

  ArtworkProvider({ArtworkBackendApi? backendApi})
      : _backendApi = backendApi ?? BackendApiService(),
        _spatialApi = backendApi == null
            ? BackendApiService()
            : (backendApi is BackendApiService ? backendApi : null) {
    // Every identity change (sign-out, wallet mismatch, disconnect, another
    // account's token) drops this provider's account-scoped state.
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleSessionStart);
  }

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// What a visitor is still reading answers for a visitor: an account that
  /// signs in meanwhile asks for itself instead of joining that reading.
  void _handleSessionStart() {
    _resetHistory();
    _inFlightArtworkFetches.clear();
    _inFlightArtworkDetailRefreshes.clear();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleSessionStart);
    super.dispose();
  }

  List<Artwork> get artworks => List.unmodifiable(_artworks);
  String? get error => _error;

  ArtworkSpatialHistory? spatialHistoryFor(String artworkId) =>
      _spatialHistory[artworkId];

  String? spatialHistoryErrorFor(String artworkId) =>
      _spatialHistoryErrors[artworkId];

  bool isSpatialHistoryLoading(String artworkId) =>
      _spatialHistoryLoads.containsKey(artworkId);

  /// Replaces the in-memory artwork list, order included.
  ///
  /// Exists so a test can reproduce the ordering churn that used to decide
  /// which artwork a spatial capture was filed under: surfaces must resolve
  /// each record by its own id, so reordering this list changes nothing they
  /// display.
  @visibleForTesting
  void seedArtworksForTesting(List<Artwork> artworks) {
    _artworks
      ..clear()
      ..addAll(artworks);
    _artworkById
      ..clear()
      ..addEntries(artworks.map((artwork) => MapEntry(artwork.id, artwork)));
    notifyListeners();
  }

  @visibleForTesting
  void seedSpatialHistoryForTesting(
    String artworkId,
    ArtworkSpatialHistory history,
  ) {
    _spatialHistory[artworkId] = history;
  }

  Future<ArtworkSpatialHistory> loadSpatialHistory(
    String artworkId, {
    bool refresh = false,
  }) async {
    final id = artworkId.trim();
    if (id.isEmpty) return const ArtworkSpatialHistory(history: []);
    final cached = _spatialHistory[id];
    if (!refresh && cached != null) return cached;
    final pending = _spatialHistoryLoads[id];
    if (pending != null) return pending;
    final api = _spatialApi;
    if (api == null) return const ArtworkSpatialHistory(history: []);
    final epoch = _accountEpoch;
    final future = api.getArtworkSpatialHistory(id);
    _spatialHistoryLoads[id] = future;
    _spatialHistoryErrors.remove(id);
    notifyListeners();
    try {
      final history = await future;
      if (epoch == _accountEpoch) _spatialHistory[id] = history;
      return history;
    } catch (error) {
      _spatialHistoryErrors[id] = error.toString();
      rethrow;
    } finally {
      _spatialHistoryLoads.remove(id);
      notifyListeners();
    }
  }

  bool isLoading(String operation) => _loadingStates[operation] ?? false;

  /// Bind the saved-items provider.
  void bindSavedItemsProvider(SavedItemsProvider provider) {
    if (identical(_savedItemsProvider, provider)) return;
    _savedItemsProvider = provider;
    _reconcileSavedBookmarkState();
  }

  /// Drops what this provider holds about the account that just signed out.
  ///
  /// Public artwork data stays. What goes is anything the ending session could
  /// see only as itself: private artworks, artworks listed for a wallet, the
  /// viewer's like, bookmark and discovery state, cached comments, spatial
  /// history, view history, and the optimistic like/save markers. Responses
  /// still in flight for the ending session are discarded when they land.
  void clearAccountScopedState() {
    _accountEpoch += 1;
    _artworksReadFailed = false;
    _walletsReadFailed.clear();

    final ownedWallets = <String>{
      ..._walletsWithPrivateArtworks,
      ..._walletsWithPublicArtworks,
    };
    final ownedAccountArtworkIds =
        _artworkIdsByAccount.values.expand((ids) => ids).toSet();
    bool ownedByEndingSession(Artwork artwork) {
      if (!artwork.isPublic) return true;
      if (ownedAccountArtworkIds.contains(artwork.id)) return true;
      final wallet = artwork.walletAddress?.trim() ?? '';
      return wallet.isNotEmpty &&
          ownedWallets.contains(WalletUtils.canonical(wallet));
    }

    final dropped = _artworks
        .where(ownedByEndingSession)
        .map((artwork) => artwork.id)
        .toSet();
    _artworks.removeWhere((artwork) => dropped.contains(artwork.id));
    _artworkById.removeWhere(
      (id, artwork) => dropped.contains(id) || ownedByEndingSession(artwork),
    );

    _supplementalArtworkIds.clear();
    _currentMediaDenyIds.addAll(_trustedCurrentMediaDetails.keys);
    _trustedCurrentMediaDetails.clear();
    _walletsWithPrivateArtworks.clear();
    _walletsWithPublicArtworks.clear();
    _artworkIdsByAccount.clear();
    _artworkIdsByProfile.clear();
    _authorListErrors.clear();
    _lastArtworksLoadAt = null;
    _inFlightLoadArtworks = null;
    _inFlightArtworkFetches.clear();
    _likeWriteCompleters.forEach((_, completer) {
      // Wake confirmed actions that were waiting on a request from the ending
      // account. The old network request may still finish, but its epoch check
      // prevents it from changing the current account's artwork state.
      if (!completer.isCompleted) completer.complete(false);
    });
    _likeWriteCompleters.clear();
    _inFlightLikeWrites.clear();
    _artworkReservations.removeWhere(
      (_, reservation) => reservation.$1 != ArtworkReservationKind.edition,
    );

    _spatialHistory.clear();
    _spatialHistoryLoads.clear();
    _spatialHistoryErrors.clear();

    _resetHistory();

    _comments.clear();
    _commentLoadErrors.clear();
    _commentSubmitErrors.clear();
    _commentOperationGenerations.clear();
    _commentLikesUnderWay.clear();

    for (final id in _artworkById.keys.toList(growable: false)) {
      final artwork = _artworkById[id]!;
      if (artwork.currentPublicMediaAllowed != null ||
          artwork.viewerIsOwner != null ||
          artwork.mediaPreview != null) {
        _currentMediaDenyIds.add(id);
        _artworkById[id] = artwork.copyWith(
          currentPublicMediaAllowed: false,
          clearViewerIsOwner: true,
          clearMediaPreview: true,
          mediaPreviewProvided: true,
        );
      }
    }
    for (final id in _artworkById.keys.toList(growable: false)) {
      final artwork = _artworkById[id]!;
      final viewerScoped = artwork.isLikedByCurrentUser ||
          artwork.isFavoriteByCurrentUser ||
          artwork.isDiscovered ||
          artwork.discoveredAt != null ||
          artwork.discoveryUserId != null;
      if (!viewerScoped) continue;
      // discoveryCount is a public total and stays; the status, the time and
      // the discoverer are the viewer's own discovery state.
      _artworkById[id] = artwork.copyWith(
        isLikedByCurrentUser: false,
        isFavoriteByCurrentUser: false,
        status: ArtworkStatus.undiscovered,
        clearDiscoveredAt: true,
        clearDiscoveryUserId: true,
      );
    }
    for (var i = 0; i < _artworks.length; i++) {
      final current = _artworkById[_artworks[i].id];
      if (current != null) _artworks[i] = current;
    }

    // Every run still in flight belongs to the ending identity. Its flags go
    // now, and its finish is ignored because its generation is gone.
    _loadingStates.clear();
    _loadingGenerations.clear();
    notifyListeners();
  }

  /// Get artwork by ID
  Artwork? getArtworkById(String id) => _artworkById[id];

  /// Takes one artwork action reservation across every detail page.
  ///
  /// The identity token makes a late release harmless after an account reset
  /// has allowed a newer action to take the same reservation.
  Object? takeArtworkReservation(
      String artworkId, ArtworkReservationKind kind) {
    final id = artworkId.trim();
    if (id.isEmpty) return null;
    if (_artworkReservations.containsKey(id)) return null;
    final token = Object();
    _artworkReservations[id] = (kind, token);
    notifyListeners();
    return token;
  }

  bool isArtworkReserved(String artworkId) =>
      _artworkReservations.containsKey(artworkId.trim());

  void releaseArtworkReservation(
    String artworkId,
    ArtworkReservationKind kind,
    Object token,
  ) {
    final id = artworkId.trim();
    final reservation = _artworkReservations[id];
    if (reservation == null ||
        reservation.$1 != kind ||
        !identical(reservation.$2, token)) {
      return;
    }
    _artworkReservations.remove(id);
    notifyListeners();
  }

  Future<T> releaseArtworkReservationWhenSettled<T>(
    String artworkId,
    ArtworkReservationKind kind,
    Object reservation,
    Future<T> submittedOperation,
  ) async {
    try {
      return await submittedOperation;
    } finally {
      releaseArtworkReservation(artworkId, kind, reservation);
    }
  }

  /// Seeds the normal detail cache from the server's public presentation.
  /// The caller revalidates this value in the background; private/account
  /// fields are intentionally not part of this conversion.
  void seedPublicPresentation(Map<String, dynamic> presentation) {
    final isCollectible = presentation['type'] == 'collectible';
    final backingId = isCollectible
        ? presentation['backingArtworkId']?.toString().trim()
        : presentation['id']?.toString().trim();
    // A public collectible identity is not implicitly an artwork API ID.
    // Older payloads without the explicit relationship fall back to fetching.
    if (backingId == null || backingId.isEmpty) return;
    final media = presentation['primaryMedia'];
    final primaryMedia = media is Map
        ? Map<String, dynamic>.from(media)
        : const <String, dynamic>{};
    final authorship = presentation['authorship'];
    final artist =
        authorship is Map ? (authorship['name']?.toString() ?? '') : '';
    final place = presentation['place'];
    final placeData = place is Map
        ? Map<String, dynamic>.from(place)
        : const <String, dynamic>{};
    final provenance = presentation['provenance'];
    final provenanceData = provenance is Map
        ? Map<String, dynamic>.from(provenance)
        : const <String, dynamic>{};
    final isLegacyPresentation = presentation['version'] == 1;
    final legacyImageCredit = provenanceData['imageCredit'];
    final legacyImageCreditData = legacyImageCredit is Map
        ? Map<String, dynamic>.from(legacyImageCredit)
        : const <String, dynamic>{};
    final source = provenanceData['recordSource'] ??
        (isLegacyPresentation ? provenanceData['source'] : null);
    final sourceData = source is Map
        ? Map<String, dynamic>.from(source)
        : const <String, dynamic>{};
    final imageCreator = primaryMedia['creator'] ??
        (isLegacyPresentation ? legacyImageCreditData['credit'] : null);
    final imageCreditText = primaryMedia['creditText'];
    final imageLicense = primaryMedia['license'] ??
        (isLegacyPresentation ? legacyImageCreditData['license'] : null);
    final imageSourceUrl = primaryMedia['sourceUrl'] ??
        (isLegacyPresentation ? legacyImageCreditData['sourceUrl'] : null);
    final latitude = placeData['latitude'];
    final longitude = placeData['longitude'];
    final artwork = Artwork.fromMap(<String, dynamic>{
      'id': backingId,
      'title': presentation['title']?.toString() ?? '',
      'artist': artist,
      'description': presentation['description']?.toString() ?? '',
      'imageUrl': primaryMedia['url'],
      'latitude': latitude is num ? latitude.toDouble() : 0.0,
      'longitude': longitude is num ? longitude.toDouble() : 0.0,
      'isPublic': true,
      'isActive': true,
      'isNft': presentation['type'] == 'collectible',
      'category': presentation['type'] == 'collectible'
          ? 'Public collectible'
          : 'Public artwork',
      if (presentation['createdAt'] != null ||
          presentation['created_at'] != null)
        'createdAt': presentation['createdAt'] ?? presentation['created_at'],
      'metadata': <String, dynamic>{
        if (imageCreator != null) 'imageAuthor': imageCreator,
        if (imageCreditText != null) 'imageAttribution': imageCreditText,
        if (imageLicense != null) 'imageLicense': imageLicense,
        if (imageSourceUrl != null) 'imageSourceUrl': imageSourceUrl,
        if (sourceData['name'] != null) 'sourceName': sourceData['name'],
        if (sourceData['id'] != null) 'sourceId': sourceData['id'],
        if (sourceData['url'] != null) 'sourceUrl': sourceData['url'],
      },
    });
    if (artwork.id.trim().isNotEmpty && artwork.title.trim().isNotEmpty) {
      addOrUpdateArtwork(artwork, retainWhenListRefresh: true);
    }
  }

  /// Ensure artwork exists locally by fetching from backend if needed
  Future<Artwork?> fetchArtworkIfNeeded(String artworkId) async {
    final key = artworkId.trim();
    if (key.isEmpty) return null;
    final existing = getArtworkById(key);
    if (existing != null) {
      _supplementalArtworkIds.add(key);
      return existing;
    }
    final inflight = _inFlightArtworkFetches[key];
    if (inflight != null) {
      return inflight;
    }

    late final Future<Artwork?> future;
    try {
      final epoch = _accountEpoch;
      future = (() async {
        final api = _backendApi;
        return _getCurrentMediaArtwork(api, key);
      })()
          .then((current) {
        if (epoch != _accountEpoch) return null;
        final fetched = _storeCurrentMediaDetail(current);
        addOrUpdateArtwork(fetched, retainWhenListRefresh: true);
        return fetched;
      });
      _inFlightArtworkFetches[key] = future;
      return await future;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ArtworkProvider: fetchArtworkIfNeeded error: $e');
      }
      rethrow;
    } finally {
      if (identical(_inFlightArtworkFetches[key], future)) {
        _inFlightArtworkFetches.remove(key);
      }
    }
  }

  static bool _isSessionRejection(Object error) =>
      error is BackendApiRequestException &&
      (error.statusCode == 401 || error.statusCode == 403);

  Future<ArtworkCurrentMediaDetail> _getCurrentMediaArtwork(
    ArtworkBackendApi api,
    String identifier,
  ) async {
    if (api is! ArtworkCurrentMediaApi) {
      throw StateError('Current artwork media detail unavailable');
    }
    final currentApi = api as ArtworkCurrentMediaApi;
    late final ArtworkCurrentMediaDetail current;
    try {
      current = await currentApi.getArtworkCurrentMediaDetail(
        identifier,
        includeAuth: true,
      );
    } catch (error) {
      // A rejected session gets exactly one guest current-row read. Other
      // errors remain fail-closed and never fall back to snapshots or Orbit.
      if (!_isSessionRejection(error)) rethrow;
      final guest = await currentApi.getArtworkCurrentMediaDetail(
        identifier,
        includeAuth: false,
      );
      if (!guest.publicMediaAllowed) {
        throw BackendApiRequestException(
          statusCode: 404,
          path: '/api/artworks/$identifier?currentMedia=true',
        );
      }
      return guest;
    }
    return current;
  }

  /// Refreshes detail visibility and media authority for the current screen
  /// entry, even when an older detail response already supplied a descriptor.
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async {
    final id = artworkId.trim();
    final current = getArtworkById(id);
    if (id.isEmpty || current == null) return current;

    final epoch = _accountEpoch;
    final requestKey = '$epoch-$id';
    final pending = _inFlightArtworkDetailRefreshes[requestKey];
    if (pending != null) return pending;

    final future = _fetchArtworkDetailMetadata(id, epoch);
    _inFlightArtworkDetailRefreshes[requestKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightArtworkDetailRefreshes[requestKey], future)) {
        _inFlightArtworkDetailRefreshes.remove(requestKey);
      }
    }
  }

  /// Whether the last detail refresh of [artworkId] got the API's own 404 or
  /// 410: the artwork is gone or no longer public. A screen shows that as not
  /// found, not as a failed load. False after any other outcome.
  bool detailRefreshFoundNotFound(String artworkId) =>
      _detailRefreshNotFoundIds.contains(artworkId.trim());

  Future<Artwork?> _fetchArtworkDetailMetadata(String id, int epoch) async {
    final api = _backendApi;
    _detailRefreshNotFoundIds.remove(id);
    try {
      final current = await _getCurrentMediaArtwork(api, id);
      final fetched = current.artwork;
      final exactId = fetched.id.toLowerCase() == id.toLowerCase();
      final exactMintAlias =
          fetched.isNft && fetched.nftMintAddress?.trim() == id;
      if (epoch != _accountEpoch || (!exactId && !exactMintAlias)) return null;
      final stored = _storeCurrentMediaDetail(current);
      _supplementalArtworkIds.add(stored.id);
      notifyListeners();
      return getArtworkById(stored.id);
    } catch (error) {
      if (isEntityNotFoundError(error)) _detailRefreshNotFoundIds.add(id);
      // A cached detail is not proof that media remains public. Callers keep
      // the loading/error surface instead of displaying stale URLs.
      return null;
    }
  }

  /// Fetch several artworks in one request and merge them into the cache.
  ///
  /// Returns the ids that are still missing afterwards (not returned by the
  /// backend — e.g. deleted, private, or an older backend without `ids`
  /// support). Callers may fall back to per-id fetches for those.
  ///
  /// [onReadFailure] is called when some are missing because the read failed,
  /// not because the server answered without them.
  Future<Set<String>> fetchArtworksByIds(
    Iterable<String> artworkIds, {
    void Function()? onReadFailure,
  }) async {
    final wanted = artworkIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && getArtworkById(id) == null)
        .toSet();
    if (wanted.isEmpty) return const <String>{};

    var fromSnapshot = false;
    var failed = false;
    try {
      final epoch = _accountEpoch;
      final fetched = await BackendApiService.notingSnapshotAnswers(
        () => _backendApi.getArtworks(ids: wanted.toList(growable: false)),
        () => fromSnapshot = true,
      );
      if (epoch != _accountEpoch) return wanted;
      var updated = false;
      for (final artwork in fetched) {
        if (!wanted.contains(artwork.id)) continue;
        final merged = _mergeSavedBookmarkState(artwork);
        _upsertArtwork(merged);
        _supplementalArtworkIds.add(merged.id);
        updated = true;
      }
      if (updated) notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ArtworkProvider: fetchArtworksByIds failed: $e');
      }
      failed = true;
    }
    final missing = wanted.where((id) => getArtworkById(id) == null).toSet();
    if (missing.isNotEmpty && (failed || fromSnapshot)) onReadFailure?.call();
    return missing;
  }

  /// Force-refresh a single artwork from the backend and update local cache.
  Future<Artwork?> refreshArtwork(String artworkId) async {
    final key = artworkId.trim();
    if (key.isEmpty) return null;

    final operation = 'refresh_artwork_$key';
    if (isLoading(operation)) return getArtworkById(key);

    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final fetched = await _backendApi.getArtwork(key);
      // A refresh that lands after the account changed is not this account's
      // to cache or return.
      if (epoch != _accountEpoch) return null;
      addOrUpdateArtwork(fetched, retainWhenListRefresh: true);
      return fetched;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ArtworkProvider: refreshArtwork failed: $e');
      }
      rethrow;
    } finally {
      _endLoading(operation, loadingGeneration);
    }
  }

  /// Get artworks near a location
  List<Artwork> getArtworksNear(LatLng location, {double radiusMeters = 1000}) {
    return _artworks.where((artwork) {
      final distance = artwork.getDistanceFrom(location);
      return distance <= radiusMeters;
    }).toList();
  }

  /// Get discovered artworks
  List<Artwork> get discoveredArtworks {
    return _artworks.where((artwork) => artwork.isDiscovered).toList();
  }

  /// Get favorite artworks
  List<Artwork> get favoriteArtworks {
    return _artworks
        .where(
          (artwork) => artwork.isFavoriteByCurrentUser || artwork.isFavorite,
        )
        .toList();
  }

  /// Get user's own artworks (created by current user)
  List<Artwork> get userArtworks {
    if (_walletsWithPrivateArtworks.isNotEmpty) {
      return artworksForWallet(_walletsWithPrivateArtworks.last);
    }
    if (_walletsWithPublicArtworks.isNotEmpty) {
      return artworksForWallet(_walletsWithPublicArtworks.last);
    }
    return const <Artwork>[];
  }

  List<Artwork> artworksForWallet(String walletAddress) {
    final normalizedWallet = WalletUtils.normalize(walletAddress);
    if (normalizedWallet.isEmpty) {
      return const <Artwork>[];
    }

    final matches = _artworks.where((artwork) {
      final artworkWallet = WalletUtils.normalize(artwork.walletAddress);
      return artworkWallet == normalizedWallet;
    }).toList(growable: false);

    matches.sort(_compareArtworkCreationDate);
    return matches;
  }

  static int _compareArtworkCreationDate(Artwork a, Artwork b) {
    if (a.hasCreatedAt != b.hasCreatedAt) return a.hasCreatedAt ? -1 : 1;
    final byDate = a.hasCreatedAt ? b.createdAt.compareTo(a.createdAt) : 0;
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  }

  /// Artwork library visible for [key]. Wallet behavior stays legacy-compatible;
  /// walletless owners combine their authorized own list and the public works
  /// attributed to their canonical profile.
  List<Artwork> artworksForAuthor(ArtworkAuthorKey key) {
    final wallet = key.wallet;
    if (wallet != null) {
      return artworksForWallet(wallet);
    }
    final ids = <String>{
      if (key.accountId != null) ...?_artworkIdsByAccount[key.accountId],
      if (key.profileId != null) ...?_artworkIdsByProfile[key.profileId],
    };
    if (ids.isEmpty) {
      return const <Artwork>[];
    }
    final matches = _artworks
        .where((artwork) => ids.contains(artwork.id))
        .toList(growable: false);
    matches.sort(_compareArtworkCreationDate);
    return matches;
  }

  /// Public authored works for a profile surface.
  ///
  /// Walletless creator libraries may combine private account-owned works
  /// with public authorship. A profile sheet is a public authorship surface,
  /// so it must use only the canonical profile scope. Keep legacy wallet
  /// profile behavior unchanged.
  List<Artwork> publicArtworksForAuthor(ArtworkAuthorKey key) {
    final wallet = key.wallet;
    if (wallet != null) {
      return artworksForWallet(wallet)
          .where((artwork) => artwork.isPublic)
          .toList(growable: false);
    }
    final profileId = key.profileId;
    if (profileId == null) return const <Artwork>[];
    final ids = _artworkIdsByProfile[profileId];
    if (ids == null || ids.isEmpty) return const <Artwork>[];

    final matches = _artworks
        .where((artwork) => ids.contains(artwork.id) && artwork.isPublic)
        .toList(growable: false);
    matches.sort(_compareArtworkCreationDate);
    return matches;
  }

  String? authorListErrorFor(ArtworkAuthorKey key) =>
      _authorListErrors[key.cacheKey];

  /// Get artworks by category
  List<Artwork> getArtworksByCategory(String category) {
    return _artworks.where((artwork) => artwork.category == category).toList();
  }

  /// Add or update artwork
  void addOrUpdateArtwork(
    Artwork artwork, {
    bool retainWhenListRefresh = false,
  }) {
    final nextArtwork = _mergeSavedBookmarkState(artwork);
    _upsertArtwork(nextArtwork);
    if (retainWhenListRefresh) {
      _supplementalArtworkIds.add(nextArtwork.id);
    }
    notifyListeners();
  }

  void _upsertArtwork(Artwork artwork, {bool currentMediaDetail = false}) {
    final nextArtwork =
        currentMediaDetail ? artwork : _bindCurrentMediaToTrustedUrls(artwork);
    if (currentMediaDetail) {
      _trustedCurrentMediaDetails[nextArtwork.id] = nextArtwork;
    }
    final index = _artworks.indexWhere((a) => a.id == nextArtwork.id);
    if (index >= 0) {
      _artworks[index] = nextArtwork;
    } else {
      _artworks.add(nextArtwork);
    }
    _artworkById[nextArtwork.id] = nextArtwork;
  }

  Artwork _bindCurrentMediaToTrustedUrls(Artwork incoming) {
    final trusted = _trustedCurrentMediaDetails[incoming.id];
    if (trusted == null) {
      // A runtime grant copied from an old model is not a new current read.
      if (_currentMediaDenyIds.contains(incoming.id) ||
          incoming.currentPublicMediaAllowed != null ||
          incoming.viewerIsOwner != null) {
        _currentMediaDenyIds.add(incoming.id);
        return incoming.copyWith(
          currentPublicMediaAllowed: false,
          clearViewerIsOwner: true,
          clearMediaPreview: true,
          mediaPreviewProvided: true,
        );
      }
      return incoming;
    }
    return incoming.copyWith(
      imageUrl: trusted.imageUrl,
      clearImageUrl: trusted.imageUrl == null,
      galleryUrls: trusted.galleryUrls,
      galleryMeta: trusted.galleryMeta,
      model3DURL: trusted.model3DURL,
      clearModel3DURL: trusted.model3DURL == null,
      poapImageUrl: trusted.poapImageUrl,
      clearPoapImageUrl: trusted.poapImageUrl == null,
      mediaPreview: trusted.mediaPreview,
      clearMediaPreview: trusted.mediaPreview == null,
      mediaPreviewProvided: trusted.mediaPreviewProvided,
      currentPublicMediaAllowed: trusted.currentPublicMediaAllowed,
      viewerIsOwner: trusted.viewerIsOwner,
    );
  }

  Artwork _storeCurrentMediaDetail(ArtworkCurrentMediaDetail current) {
    final artwork = _mergeSavedBookmarkState(current.artwork.copyWith(
      currentPublicMediaAllowed: current.publicMediaAllowed,
    ));
    _currentMediaDenyIds.remove(artwork.id);
    _upsertArtwork(artwork, currentMediaDetail: true);
    return artwork;
  }

  void _invalidateShowcaseForArtwork(Artwork artwork) {
    final wallet = artwork.walletAddress;
    if (wallet != null && wallet.trim().isNotEmpty) {
      ProfilePackageMutationTracker.showcaseChanged(wallet);
    }
  }

  /// Create a brand-new artwork with optional AR assets
  Future<Artwork?> createArtwork({
    required String title,
    required String description,
    required LatLng position,
    required String artistName,
    required int rewards,
    required Uint8List coverImageBytes,
    required String coverImageFilename,
    List<String> tags = const [],
    String category = 'General',
    bool isPublic = true,
    bool arEnabled = true,
    Uint8List? modelBytes,
    String? modelFilename,
    double modelScale = 1.0,
    Map<String, dynamic>? metadata,
  }) async {
    if (arEnabled && (modelBytes == null || modelFilename == null)) {
      throw ArgumentError('AR-enabled artworks require a 3D asset.');
    }

    const operation = 'create_artwork';
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final coverUrl = await ArtContentService.uploadMedia(
        coverImageBytes,
        coverImageFilename,
        metadata: {'type': 'artwork_cover', 'title': title},
      );

      String? modelCid;
      String? modelUrl;
      if (arEnabled) {
        final uploadResult = await ARContentService.uploadContent(
          modelBytes!,
          modelFilename!,
          metadata: {'type': 'ar_model', 'title': title, 'artist': artistName},
        );
        modelCid = uploadResult['cid'];
        modelUrl = uploadResult['url'];
      }

      final artwork = Artwork(
        id: 'artwork_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        artist: artistName,
        description: description,
        imageUrl: coverUrl,
        position: position,
        status: ArtworkStatus.undiscovered,
        arEnabled: arEnabled && (modelCid != null || modelUrl != null),
        rewards: rewards,
        createdAt: DateTime.now(),
        arScale: arEnabled ? modelScale : null,
        model3DCID: modelCid,
        model3DURL: modelUrl,
        tags: tags,
        category: category,
        metadata: {
          'isPublic': isPublic,
          'createdFrom': 'artist_studio',
          if (metadata != null) ...metadata,
        },
      );

      // A created artwork that arrives after a sign-out is not cached for the
      // next account.
      if (epoch != _accountEpoch) return null;
      addOrUpdateArtwork(artwork);
      final wallet = artwork.walletAddress;
      if (wallet != null && wallet.trim().isNotEmpty) {
        ProfilePackageMutationTracker.artworkChanged(
          artwork,
          kind: ProfilePackageMutationKind.artworkCreated,
        );
      }
      return artwork;
    } catch (e) {
      if (epoch == _accountEpoch) _setError('Failed to create artwork: $e');
      return null;
    } finally {
      _endLoading(operation, loadingGeneration);
    }
  }

  /// Remove artwork
  void removeArtwork(String artworkId) {
    _artworks.removeWhere((artwork) => artwork.id == artworkId);
    _artworkById.remove(artworkId);
    _trustedCurrentMediaDetails.remove(artworkId);
    _currentMediaDenyIds.remove(artworkId);
    _comments.remove(artworkId);
    notifyListeners();
  }

  /// Caches [artwork] only while [epoch] is still the account in use. Returns
  /// whether it was cached: a result that arrives after a sign-out is not
  /// written back into the next account's cache.
  bool _cacheForAccount(int epoch, Artwork artwork) {
    if (epoch != _accountEpoch) return false;
    addOrUpdateArtwork(artwork);
    _invalidateShowcaseForArtwork(artwork);
    return true;
  }

  Future<Artwork?> publishArtwork(String artworkId) async {
    final operation = 'publish_artwork_$artworkId';
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final updated = await _backendApi.publishArtwork(artworkId);
      if (updated != null) {
        return _cacheForAccount(epoch, updated) ? updated : null;
      }

      // Backend returned null even though request succeeded (sparse/empty response).
      // Try to refresh the artwork to verify the publish worked.
      try {
        final refreshed = await _backendApi.getArtwork(artworkId);
        return _cacheForAccount(epoch, refreshed) ? refreshed : null;
      } catch (_) {
        // Refresh failed. Check if we have a cached artwork and update it optimistically.
        final cached = getArtworkById(artworkId);
        if (cached != null) {
          // Return optimistically updated artwork (marked as public)
          final optimistic = cached.copyWith(isPublic: true);
          return _cacheForAccount(epoch, optimistic) ? optimistic : null;
        }
        // No cached artwork; backend likely succeeded but we can't verify
        return null;
      }
    } on ArtworkEditorialHoldException {
      // An editor's hold is a decision the caller explains to the owner, not
      // a generic failure, and it is never retried.
      rethrow;
    } catch (e) {
      if (epoch == _accountEpoch) _setError('Failed to publish artwork: $e');
      return null;
    } finally {
      _endLoading(operation, loadingGeneration);
    }
  }

  Future<Artwork?> unpublishArtwork(String artworkId) async {
    final operation = 'unpublish_artwork_$artworkId';
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final updated = await _backendApi.unpublishArtwork(artworkId);
      if (updated != null) {
        return _cacheForAccount(epoch, updated) ? updated : null;
      }

      // Backend returned null even though request succeeded (sparse/empty response).
      // Try to refresh the artwork to verify the unpublish worked.
      try {
        final refreshed = await _backendApi.getArtwork(artworkId);
        return _cacheForAccount(epoch, refreshed) ? refreshed : null;
      } catch (_) {
        // Refresh failed. Check if we have a cached artwork and update it optimistically.
        final cached = getArtworkById(artworkId);
        if (cached != null) {
          // Return optimistically updated artwork (marked as not public)
          final optimistic = cached.copyWith(isPublic: false);
          return _cacheForAccount(epoch, optimistic) ? optimistic : null;
        }
        // No cached artwork; backend likely succeeded but we can't verify
        return null;
      }
    } catch (e) {
      if (epoch == _accountEpoch) _setError('Failed to unpublish artwork: $e');
      return null;
    } finally {
      _endLoading(operation, loadingGeneration);
    }
  }

  /// Saves [updates] to an artwork and says precisely what happened.
  ///
  /// The result separates a confirmed write, a write the backend acknowledged
  /// without a usable payload, a failed write and a duplicate request, so a
  /// caller never has to guess success from "did I get an artwork back".
  /// A failed write never falls back to re-reading the old record: that read
  /// would succeed and be mistaken for a save.
  Future<ArtworkUpdateResult> saveArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  ) async {
    final id = artworkId.trim();
    if (id.isEmpty) {
      return const ArtworkUpdateResult.failed(ArtworkUpdateFailure.rejected);
    }
    final operation = 'update_artwork_$id';
    if (isLoading(operation)) {
      return const ArtworkUpdateResult.alreadyInFlight();
    }
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final updated = await _backendApi.updateArtwork(id, updates);
      // The write may have reached the server, but its result belongs to an
      // account that has since signed out: nothing is cached for the next one.
      if (epoch != _accountEpoch) {
        return ArtworkUpdateResult.acknowledged(null);
      }
      if (updated != null) {
        _commitSavedArtwork(updated);
        return ArtworkUpdateResult.confirmed(updated);
      }
      // HTTP 200 with no usable artwork and no read-back: the write happened
      // but its result is unknown. Keep the user's edits visible locally; the
      // portfolio refresh that follows fetches the authoritative record.
      final cached = getArtworkById(id);
      final patched =
          cached == null ? null : _applyUpdatesLocally(cached, updates);
      if (patched != null) _commitSavedArtwork(patched);
      return ArtworkUpdateResult.acknowledged(patched);
    } catch (e) {
      final failure = classifyArtworkUpdateFailure(e);
      if (epoch == _accountEpoch) _setError('Failed to update artwork: $e');
      return ArtworkUpdateResult.failed(
        failure,
        hold: e is ArtworkEditorialHoldException ? e : null,
      );
    } finally {
      _endLoading(operation, loadingGeneration);
    }
  }

  /// Legacy shape of [saveArtwork]: the saved artwork, or null on any failure.
  Future<Artwork?> updateArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  ) async {
    final result = await saveArtwork(artworkId, updates);
    return result.succeeded ? result.artwork : null;
  }

  void _commitSavedArtwork(Artwork artwork) {
    addOrUpdateArtwork(artwork);
    final wallet = artwork.walletAddress;
    if (wallet != null && wallet.trim().isNotEmpty) {
      ProfilePackageMutationTracker.artworkChanged(artwork);
    }
  }

  Artwork _applyUpdatesLocally(Artwork base, Map<String, dynamic> updates) {
    double? number(Object? v) => v is num ? v.toDouble() : null;
    final lat = number(updates['latitude']);
    final lng = number(updates['longitude']);
    final tags = updates['tags'];
    return base.copyWith(
      title: updates['title'] as String?,
      artist: updates['artistName'] as String?,
      description: updates['description'] as String?,
      category: updates['category'] as String?,
      tags: tags is List ? tags.map((e) => e.toString()).toList() : null,
      imageUrl: updates['imageUrl'] as String?,
      model3DURL: updates['model3DURL'] as String?,
      model3DCID: updates['model3DCID'] as String?,
      arEnabled: updates['isAREnabled'] as bool?,
      price: number(updates['price']),
      arScale: number(updates['arScale']),
      clearPrice: updates.containsKey('price') && updates['price'] == null,
      clearArScale:
          updates.containsKey('arScale') && updates['arScale'] == null,
      position: (lat != null || lng != null)
          ? LatLng(
              lat ?? base.position.latitude,
              lng ?? base.position.longitude,
            )
          : null,
    );
  }

  /// Like/Unlike artwork.
  Future<void> toggleLike(String artworkId) async {
    final id = artworkId.trim();
    if (id.isEmpty || _inFlightLikeWrites.containsKey(id)) return;
    final artwork = getArtworkById(id);
    if (artwork == null) return;
    await setLiked(id, !artwork.isLikedByCurrentUser);
  }

  /// Drives the like state to [liked] and reports whether it now holds.
  ///
  /// A normal duplicate tap is ignored while a write is in flight. A confirmed
  /// pending action waits for that write, then sends its own server request.
  /// Failed writes restore only the like flag and the known count on the latest
  /// artwork record, preserving unrelated fields refreshed in the meantime.
  Future<bool> setLiked(
    String artworkId,
    bool liked, {
    bool confirmOnServer = false,
  }) async {
    final id = artworkId.trim();
    if (id.isEmpty) return false;

    final pending = _inFlightLikeWrites[id];
    if (pending != null) {
      if (!confirmOnServer) return false;
      final epoch = _accountEpoch;
      await pending;
      if (epoch != _accountEpoch) return false;
      return setLiked(id, liked, confirmOnServer: true);
    }

    final artwork = getArtworkById(id);
    if (artwork == null) return false;
    if (!confirmOnServer && artwork.isLikedByCurrentUser == liked) return true;

    final alreadyInState = artwork.isLikedByCurrentUser == liked;
    final epoch = _accountEpoch;
    final request = Completer<bool>();
    final requestFuture = request.future;
    _inFlightLikeWrites[id] = requestFuture;
    _likeWriteCompleters[id] = request;
    final loadingGeneration = _beginLoading('like_$id');
    final originalLiked = artwork.isLikedByCurrentUser;
    final originalLikesCount = artwork.reportedLikesCount;
    final optimisticLikesCount = originalLikesCount == null
        ? null
        : alreadyInState
            ? originalLikesCount
            : (liked ? originalLikesCount + 1 : originalLikesCount - 1);

    void rollbackLatestLike() {
      if (epoch != _accountEpoch) return;
      final latest = getArtworkById(id);
      if (latest == null) return;
      addOrUpdateArtwork(
        latest.copyWith(
          isLikedByCurrentUser: originalLiked,
          // A count that arrived meanwhile is newer than the one before the tap.
          likesCount: latest.reportedLikesCount == optimisticLikesCount
              ? originalLikesCount
              : latest.reportedLikesCount,
        ),
      );
    }

    var succeeded = false;
    try {
      addOrUpdateArtwork(
        artwork.copyWith(
          isLikedByCurrentUser: liked,
          likesCount: optimisticLikesCount,
        ),
      );

      if (liked) {
        UserActionLogger.logArtworkLike(
          artworkId: artwork.id,
          artworkTitle: artwork.title,
          artistName: artwork.artist,
        );
      }

      try {
        final updatedCount = liked
            ? await _backendApi.likeArtwork(id)
            : await _backendApi.unlikeArtwork(id);

        if (confirmOnServer && liked && updatedCount == null) {
          rollbackLatestLike();
          return false;
        }

        if (updatedCount != null && epoch == _accountEpoch) {
          final latest = getArtworkById(id);
          if (latest != null) {
            addOrUpdateArtwork(latest.copyWith(likesCount: updatedCount));
          }
        }
        succeeded = true;
      } catch (e) {
        rollbackLatestLike();
        rethrow;
      }
    } catch (e) {
      if (epoch == _accountEpoch) {
        _setError('Failed to update like: $e');
      }
    } finally {
      _endLoading('like_$id', loadingGeneration);
      if (identical(_inFlightLikeWrites[id], requestFuture)) {
        _inFlightLikeWrites.remove(id);
      }
      if (identical(_likeWriteCompleters[id], request)) {
        _likeWriteCompleters.remove(id);
      }
      if (!request.isCompleted) request.complete(succeeded);
    }
    return succeeded;
  }

  /// Toggle artwork bookmark state.
  Future<void> toggleArtworkSaved(String artworkId) async {
    final id = artworkId.trim();
    if (id.isEmpty) return;
    final previousSaved = _savedItemsProvider?.isArtworkSaved(id) ?? false;
    await setArtworkSavedState(id, !previousSaved);
  }

  /// Drives the bookmark state to [saved] and reports whether it now holds.
  ///
  /// Idempotent for the same reason as [setLiked]: confirming a pending save
  /// must not un-save an artwork the visitor saved in the meantime.
  Future<bool> setArtworkSavedState(String artworkId, bool saved) async {
    final id = artworkId.trim();
    if (id.isEmpty) return false;

    final savedProvider = _savedItemsProvider;
    if (savedProvider != null && savedProvider.isArtworkSaved(id) == saved) {
      return true;
    }

    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading('save_$id');
    final artwork = getArtworkById(id);
    final nextTimestamp = DateTime.now();

    try {
      if (savedProvider != null) {
        await savedProvider.setArtworkSaved(
          id,
          saved,
          timestamp: saved ? nextTimestamp : null,
        );
      }

      if (artwork != null && epoch == _accountEpoch) {
        addOrUpdateArtwork(artwork.copyWith(isFavoriteByCurrentUser: saved));
      }

      if (saved) {
        UserActionLogger.logArtworkSave(
          artworkId: id,
          artworkTitle: artwork?.title ?? id,
          artistName: artwork?.artist,
        );
      }
      return true;
    } on SavedItemsAuthenticationRequired {
      // Surface the reason rather than flattening it to a generic failure —
      // callers (the pending-action executor) distinguish "not allowed" from
      // "try again", and report different copy for each.
      rethrow;
    } catch (e) {
      _setError('Failed to update artwork saved state: $e');
      return false;
    } finally {
      _endLoading('save_$id', loadingGeneration);
    }
  }

  /// Mark artwork as discovered
  Future<void> discoverArtwork(String artworkId) async {
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading('discover_$artworkId');
    try {
      final artwork = getArtworkById(artworkId);
      if (artwork != null && !artwork.isDiscovered) {
        final updatedArtwork = artwork.copyWith(
          status: ArtworkStatus.discovered,
          discoveredAt: DateTime.now(),
          discoveryCount: artwork.reportedDiscoveryCount == null
              ? null
              : artwork.discoveryCount + 1,
        );
        addOrUpdateArtwork(updatedArtwork);

        // Auto-save discovered artwork
        if (_savedItemsProvider != null &&
            !_savedItemsProvider!.isArtworkSaved(artworkId)) {
          await _savedItemsProvider!.setArtworkSaved(
            artworkId,
            true,
            timestamp: DateTime.now(),
          );
          if (epoch == _accountEpoch) {
            addOrUpdateArtwork(
              updatedArtwork.copyWith(isFavoriteByCurrentUser: true),
            );
          }
        }

        // Sync with backend and reconcile server discovery count.
        try {
          final serverCount = await _backendApi.discoverArtworkWithCount(
            artworkId,
          );
          if (serverCount != null && epoch == _accountEpoch) {
            final latest = getArtworkById(artworkId);
            if (latest != null) {
              addOrUpdateArtwork(latest.copyWith(discoveryCount: serverCount));
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('ArtworkProvider: discoverArtwork sync failed: $e');
          }
        }
      }
    } catch (e) {
      _setError('Failed to discover artwork: $e');
    } finally {
      _endLoading('discover_$artworkId', loadingGeneration);
    }
  }

  /// Increment view count
  Future<void> incrementViewCount(String artworkId) async {
    try {
      final artwork = getArtworkById(artworkId);
      if (artwork != null) {
        final epoch = _accountEpoch;
        final key = AccountIdentity.viewHistoryKey;
        bool current() =>
            epoch == _accountEpoch && key == AccountIdentity.viewHistoryKey;
        final updatedArtwork = artwork.copyWith(
          viewsCount: artwork.reportedViewsCount == null
              ? null
              : artwork.viewsCount + 1,
        );
        addOrUpdateArtwork(updatedArtwork);
        if (!current()) return;
        await _recordViewHistory(updatedArtwork);
        if (!current()) return;

        // Sync with backend and reconcile server count (deduplicates per day for authed users).
        final serverViews = await _backendApi.recordArtworkView(artworkId);
        if (current() && serverViews != null) {
          final latest = getArtworkById(artworkId);
          if (latest != null && latest.reportedViewsCount != serverViews) {
            addOrUpdateArtwork(latest.copyWith(viewsCount: serverViews));
          }
        }
      }
    } catch (e) {
      // Silent fail for view counting
      if (kDebugMode) {
        debugPrint(
            'ArtworkProvider: incrementViewCount failed: ${e.runtimeType}');
      }
    }
  }

  /// Fetch comments from backend and store them locally.
  Future<void> loadComments(String artworkId, {bool force = false}) async {
    final operation = 'load_comments_$artworkId';
    if (!force && isLoading(operation)) return;
    final requestGeneration = _advanceCommentOperationGeneration(artworkId);
    _commentLoadErrors[artworkId] = null;
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading(operation);
    try {
      final fetched = await _backendApi.getArtworkComments(
        artworkId: artworkId,
        page: 1,
        limit: 100,
      );
      // Comments fetched for an account that has since changed are dropped.
      if (epoch != _accountEpoch ||
          _commentOperationGenerations[artworkId] != requestGeneration) {
        return;
      }
      // Keep ordering consistent with Community comments: oldest-first so threads read naturally.
      // Backend provides an ORDER BY, but sort defensively to keep behavior stable.
      final sorted = [...fetched]
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final nested = _nestArtworkComments(sorted);
      _comments[artworkId] = nested;

      // Keep the artwork's cached commentsCount consistent with what the UI is showing.
      final total = _countArtworkComments(nested);
      final artwork = getArtworkById(artworkId);
      if (artwork != null &&
          fetched.length < 100 &&
          artwork.reportedCommentsCount != total) {
        addOrUpdateArtwork(artwork.copyWith(commentsCount: total));
      }
      notifyListeners();
    } catch (e) {
      if (epoch == _accountEpoch &&
          _commentOperationGenerations[artworkId] == requestGeneration) {
        _commentLoadErrors[artworkId] = 'Failed to load comments: $e';
        _setError(_commentLoadErrors[artworkId]!);
      }
    } finally {
      if (epoch == _accountEpoch) {
        _endLoading(operation, loadingGeneration);
      }
    }
  }

  /// Get comments for artwork
  List<ArtworkComment> getComments(String artworkId) {
    return _comments[artworkId] ?? [];
  }

  /// Whether the thread was read for this account, so an empty one is empty.
  bool commentsKnown(String artworkId) => _comments.containsKey(artworkId);

  String? commentLoadError(String artworkId) => _commentLoadErrors[artworkId];
  String? commentSubmitError(String artworkId) =>
      _commentSubmitErrors[artworkId];

  int _advanceCommentOperationGeneration(String artworkId) {
    final generation = (_commentOperationGenerations[artworkId] ?? 0) + 1;
    _commentOperationGenerations[artworkId] = generation;
    return generation;
  }

  /// Add a comment to an artwork.
  ///
  /// Mirrors Community comments semantics: POST, then refresh the thread.
  Future<void> addComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  }) async {
    final epoch = _accountEpoch;
    final loadingGeneration = _beginLoading('comment_$artworkId');
    _commentSubmitErrors[artworkId] = null;
    try {
      await _backendApi.createArtworkComment(
        artworkId: artworkId,
        content: content,
        parentCommentId: parentCommentId,
      );
      if (epoch != _accountEpoch) return;
      await loadComments(artworkId, force: true);
    } catch (e) {
      if (epoch == _accountEpoch) {
        _commentSubmitErrors[artworkId] = 'Failed to add comment: $e';
        _setError(_commentSubmitErrors[artworkId]!);
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) {
        _endLoading('comment_$artworkId', loadingGeneration);
      }
    }
  }

  /// Like/Unlike comment. As with an artwork, a second press is ignored until
  /// the first has its answer, so answers can never arrive out of order.
  Future<void> toggleCommentLike(String artworkId, String commentId) async {
    final epoch = _accountEpoch;
    final roots = _comments[artworkId];
    if (roots == null || roots.isEmpty) return;

    final target = _findArtworkCommentById(roots, commentId);
    if (target == null || !_commentLikesUnderWay.add(commentId)) return;
    final originalLiked = target.isLikedByCurrentUser;
    final likeDelta = originalLiked ? -1 : 1;
    final optimistic = target.copyWith(
      isLikedByCurrentUser: !originalLiked,
      likesCount: target.likesCount + likeDelta,
    );

    _comments[artworkId] = _updateArtworkCommentById(
      roots,
      commentId,
      (current) => optimistic.copyWith(replies: current.replies),
    );
    notifyListeners();

    try {
      final updatedCount = optimistic.isLikedByCurrentUser
          ? await _backendApi.likeComment(commentId)
          : await _backendApi.unlikeComment(commentId);
      if (epoch != _accountEpoch) return;

      _patchHeldComment(
        artworkId,
        commentId,
        (comment) => comment.copyWith(
          isLikedByCurrentUser: optimistic.isLikedByCurrentUser,
          likesCount: updatedCount ?? comment.likesCount,
        ),
      );
      notifyListeners();

      if (isLoading('load_comments_$artworkId')) {
        unawaited(loadComments(artworkId, force: true));
      }
    } catch (e) {
      if (epoch == _accountEpoch) {
        _patchHeldComment(
          artworkId,
          commentId,
          (comment) =>
              comment.isLikedByCurrentUser == optimistic.isLikedByCurrentUser
                  ? comment.copyWith(
                      isLikedByCurrentUser: originalLiked,
                      likesCount: comment.likesCount - likeDelta,
                    )
                  : comment,
        );
        notifyListeners();
        _setError('Failed to toggle comment like: $e');
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _commentLikesUnderWay.remove(commentId);
    }
  }

  /// Edit an existing artwork comment.
  ///
  /// This refreshes the comment thread from the backend to ensure edited/original
  /// fields are consistent and nested replies remain correct.
  Future<void> editArtworkComment({
    required String artworkId,
    required String commentId,
    required String content,
  }) async {
    final operation = 'edit_comment_${artworkId}_$commentId';
    if (isLoading(operation)) {
      throw const ArtworkCommentEditAlreadyInFlightException();
    }
    final epoch = _accountEpoch;
    _commentSubmitErrors[artworkId] = null;
    final loadingGeneration = _beginLoading(operation);
    try {
      await _backendApi.editArtworkComment(
        commentId: commentId,
        content: content,
      );
      if (epoch != _accountEpoch) return;
      await loadComments(artworkId, force: true);
    } catch (e) {
      if (epoch == _accountEpoch) {
        _commentSubmitErrors[artworkId] = 'Failed to edit comment: $e';
        _setError(_commentSubmitErrors[artworkId]!);
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _endLoading(operation, loadingGeneration);
    }
  }

  /// Delete an artwork comment (and its replies, server-side).
  ///
  /// Updates the artwork commentsCount when the backend returns the new value.
  Future<bool> deleteArtworkComment({
    required String artworkId,
    required String commentId,
  }) async {
    final operation = 'delete_comment_${artworkId}_$commentId';
    if (isLoading(operation)) return false;
    final epoch = _accountEpoch;
    _commentSubmitErrors[artworkId] = null;
    final loadingGeneration = _beginLoading(operation);
    try {
      final updatedCount = await _backendApi.deleteArtworkComment(commentId);
      if (epoch != _accountEpoch) return true;
      if (updatedCount != null) {
        final artwork = getArtworkById(artworkId);
        if (artwork != null && artwork.reportedCommentsCount != updatedCount) {
          addOrUpdateArtwork(artwork.copyWith(commentsCount: updatedCount));
        }
      }
      if (epoch != _accountEpoch) return true;
      await loadComments(artworkId, force: true);
      return true;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _commentSubmitErrors[artworkId] = 'Failed to delete comment: $e';
        _setError(_commentSubmitErrors[artworkId]!);
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _endLoading(operation, loadingGeneration);
    }
  }

  /// Load initial artworks
  Future<void> loadArtworks({bool refresh = false}) async {
    // Home + map both request this on startup; share one in-flight load so we
    // don't issue duplicate `/api/artworks` page-1 fetches.
    final inflight = _inFlightLoadArtworks;
    if (inflight != null) {
      return inflight;
    }
    // Non-refresh callers arriving moments after a successful load reuse it.
    final lastLoadAt = _lastArtworksLoadAt;
    if (!refresh &&
        _artworks.isNotEmpty &&
        lastLoadAt != null &&
        DateTime.now().difference(lastLoadAt) < _artworksFreshWindow) {
      return;
    }
    final future = _loadArtworksInternal(refresh: refresh);
    _inFlightLoadArtworks = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightLoadArtworks, future)) {
        _inFlightLoadArtworks = null;
      }
    }
  }

  /// The last read of the public list failed. Another action's [error] says
  /// nothing about it.
  bool get artworksReadFailed => _artworksReadFailed;

  /// Whether this account has received a successful public artwork list.
  bool get hasLoadedArtworks => _lastArtworksLoadAt != null;

  @visibleForTesting
  void debugSetArtworkReadStateForTesting({
    required bool hasLoaded,
    bool failed = false,
  }) {
    _lastArtworksLoadAt = hasLoaded ? DateTime.now() : null;
    _artworksReadFailed = failed;
    notifyListeners();
  }

  bool _artworksReadFailed = false;

  /// The last read of this wallet's own works failed.
  bool walletArtworksReadFailed(String? walletAddress) =>
      _walletsReadFailed.contains(WalletUtils.canonical(walletAddress));
  final Set<String> _walletsReadFailed = <String>{};

  Future<void> _loadArtworksInternal({bool refresh = false}) async {
    _artworksReadFailed = false;
    final loadingGeneration = _beginLoading('load_artworks');
    final epoch = _accountEpoch;

    try {
      if (refresh) {
        _walletsWithPrivateArtworks.clear();
        _walletsWithPublicArtworks.clear();
        _artworkIdsByAccount.clear();
      }
      final artworks = await _backendApi.getArtworks(limit: 100);
      if (epoch != _accountEpoch) return;
      final merged = artworks
          .map(_mergeSavedBookmarkState)
          .map(_bindCurrentMediaToTrustedUrls)
          .toList();
      final listedArtworkIds = merged.map((artwork) => artwork.id).toSet();
      final supplementalArtworks = _supplementalArtworkIds
          .where((artworkId) => !listedArtworkIds.contains(artworkId))
          .map((artworkId) => _artworkById[artworkId])
          .whereType<Artwork>()
          .map(_mergeSavedBookmarkState)
          .map(_bindCurrentMediaToTrustedUrls)
          .toList(growable: false);
      final heldComments = {
        for (final id in _comments.keys)
          id: _artworkById[id]?.reportedCommentsCount,
      };
      _artworks
        ..clear()
        ..addAll(merged);
      _artworkById
        ..clear()
        ..addEntries(merged.map((a) => MapEntry(a.id, a)));
      for (final artwork in supplementalArtworks) {
        _upsertArtwork(artwork);
      }
      _supplementalArtworkIds.removeWhere(
        (artworkId) => !_artworkById.containsKey(artworkId),
      );
      // The threads already read stay, unless the list now counts another
      // number: someone wrote or removed a comment, so the page reads again.
      _comments.removeWhere((artworkId, _) {
        final artwork = _artworkById[artworkId];
        if (artwork == null) {
          _advanceCommentOperationGeneration(artworkId);
          return true;
        }
        final counted = artwork.reportedCommentsCount;
        final countChanged =
            counted != null && counted != heldComments[artworkId];
        if (countChanged) _advanceCommentOperationGeneration(artworkId);
        return countChanged;
      });
      _lastArtworksLoadAt = DateTime.now();

      notifyListeners();
    } catch (e) {
      if (epoch == _accountEpoch) _artworksReadFailed = true;
      _setError('Failed to load artworks: $e');
    } finally {
      _endLoading('load_artworks', loadingGeneration);
    }
  }

  /// One person's works to the last page: a full page may hide more behind it.
  /// A page that brings nothing new ends the reading, and so does the bound.
  Future<List<Artwork>> _everyArtworkPage(
    int limit,
    Future<List<Artwork>> Function(int page) read,
  ) async {
    final byId = <String, Artwork>{};
    for (var page = 1; page <= 20; page++) {
      final items = await read(page);
      final before = byId.length;
      for (final item in items) {
        byId.putIfAbsent(item.id, () => item);
      }
      if (items.length < limit || byId.length == before) break;
    }
    return byId.values.toList(growable: false);
  }

  Future<void> loadArtworksForWallet(
    String walletAddress, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {
    if (walletAddress.isEmpty) return;
    final cacheKey = WalletUtils.canonical(walletAddress);
    final cacheSet = includePrivateForWallet
        ? _walletsWithPrivateArtworks
        : _walletsWithPublicArtworks;

    if (!force && cacheSet.contains(cacheKey)) {
      return;
    }

    final operationKey = 'load_artworks_wallet_$cacheKey';
    final loadingGeneration = _beginLoading(operationKey);
    final epoch = _accountEpoch;
    try {
      final walletArtworks = await _everyArtworkPage(
        100,
        (page) => _backendApi.getArtworks(
          walletAddress: walletAddress,
          includePrivateForWallet: includePrivateForWallet,
          page: page,
          limit: 100,
        ),
      );
      if (epoch != _accountEpoch) return;
      bool updated = false;
      for (final artwork in walletArtworks) {
        final merged = _bindCurrentMediaToTrustedUrls(
          _mergeSavedBookmarkState(artwork),
        );
        final index = _artworks.indexWhere((a) => a.id == artwork.id);
        if (index >= 0) {
          _artworks[index] = merged;
        } else {
          _artworks.add(merged);
        }
        _artworkById[merged.id] = merged;
        updated = true;
      }
      cacheSet.add(cacheKey);
      _walletsReadFailed.remove(cacheKey);
      if (updated) {
        notifyListeners();
      }
    } catch (e) {
      if (epoch == _accountEpoch) _walletsReadFailed.add(cacheKey);
      _setError('Failed to load wallet artworks: $e');
    } finally {
      _endLoading(operationKey, loadingGeneration);
    }
  }

  /// Loads the artworks authored by [key].
  ///
  /// Wallet reads remain unchanged. Walletless own libraries combine the
  /// caller's private/owned `mine=true` list with public authorship filtered by
  /// canonical `profiles.id`; foreign profiles request only the public scope.
  Future<void> loadArtworksForAuthor(
    ArtworkAuthorKey key, {
    bool force = false,
    bool includePrivateForWallet = true,
  }) async {
    final wallet = key.wallet;
    if (wallet != null) {
      return loadArtworksForWallet(
        wallet,
        force: force,
        includePrivateForWallet: includePrivateForWallet,
      );
    }
    final accountId = key.accountId;
    final profileId = key.profileId;
    if ((accountId == null || accountId.isEmpty) &&
        (profileId == null || profileId.isEmpty)) {
      return;
    }
    if (!force &&
        profileId == null &&
        accountId != null &&
        _artworkIdsByAccount.containsKey(accountId)) {
      return;
    }

    final operationKey = key.loadOperationKey;
    final loadingGeneration = _beginLoading(operationKey);
    final epoch = _accountEpoch;
    _authorListErrors.remove(key.cacheKey);
    if (profileId != null) _artworkIdsByProfile.remove(profileId);
    try {
      var accountArtworks = const <Artwork>[];
      var authoredArtworks = const <Artwork>[];
      Object? accountFailure;
      Object? authorshipFailure;
      await Future.wait<void>([
        if (accountId != null && accountId.isNotEmpty)
          _everyArtworkPage(
            100,
            (page) =>
                _backendApi.getArtworks(mine: true, page: page, limit: 100),
          ).then<void>(
            (items) => accountArtworks = items,
            onError: (Object error, StackTrace _) => accountFailure = error,
          ),
        if (profileId != null && profileId.isNotEmpty)
          _backendApi
              .getArtworks(authorProfileId: profileId, limit: 200)
              .then<void>(
                (items) => authoredArtworks = items,
                onError: (Object error, StackTrace _) =>
                    authorshipFailure = error,
              ),
      ]);
      if (epoch != _accountEpoch) return;
      if (authorshipFailure != null) {
        _authorListErrors[key.cacheKey] = authorshipFailure.toString();
      }
      if (accountFailure != null && authorshipFailure == null) {
        _authorListErrors[key.cacheKey] = accountFailure.toString();
      }
      final accountIds = <String>{};
      final profileIds = <String>{};
      for (final artwork in <Artwork>[
        ...accountArtworks,
        ...authoredArtworks
      ]) {
        final merged = _mergeSavedBookmarkState(artwork);
        _upsertArtwork(merged);
        _supplementalArtworkIds.add(merged.id);
      }
      for (final artwork in accountArtworks) {
        accountIds.add(artwork.id);
      }
      for (final artwork in authoredArtworks) {
        profileIds.add(artwork.id);
      }
      if (accountId != null) {
        _artworkIdsByAccount[accountId] = accountIds;
      }
      if (profileId != null) {
        _artworkIdsByProfile[profileId] = profileIds;
      }
      if (accountFailure != null || authorshipFailure != null) {
        _setError('Failed to load authored artworks: '
            '${authorshipFailure ?? accountFailure}');
      } else {
        notifyListeners();
      }
    } catch (e) {
      if (epoch == _accountEpoch) {
        _authorListErrors[key.cacheKey] = e.toString();
        _setError('Failed to load authored artworks: $e');
      }
    } finally {
      _endLoading(operationKey, loadingGeneration);
    }
  }

  /// Clear error
  void clearError() {
    _error = null;
    notifyListeners();
  }

  void _resetHistory() {
    _historyGeneration++;
    _viewHistory.clear();
    _historyLoaded = false;
    _historyUnreadable = false;
    _retentionAppliedFor = null;
  }

  Future<void> ensureHistoryLoaded() async {
    if (_historyLoaded) return;
    final generation = _historyGeneration;
    final key = AccountIdentity.viewHistoryKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      // History read for an account that has since changed is not loaded.
      if (generation != _historyGeneration) return;
      final raw = prefs.getStringList(key) ?? <String>[];
      _historyUnreadable = false;
      _viewHistory
        ..clear()
        ..addAll(
          raw.map((item) {
            try {
              final map = jsonDecode(item);
              if (map is Map<String, dynamic>) {
                return ViewHistoryEntry.fromJson(map);
              }
            } catch (_) {}
            return null;
          }).whereType<ViewHistoryEntry>(),
        );
      if (raw.isNotEmpty && _viewHistory.isEmpty) {
        throw const FormatException('no readable view history entry');
      }
      _historyLoaded = true;
      notifyListeners();
    } catch (e) {
      if (generation != _historyGeneration) return;
      if (kDebugMode) {
        debugPrint('ArtworkProvider: ensureHistoryLoaded error: $e');
      }
      // Stays unloaded, so it can be read again and is never written over.
      _historyUnreadable = true;
      notifyListeners();
    }
  }

  bool get historyLoaded => _historyLoaded;

  /// The stored list could not be read. It is left as it is on the device.
  bool get historyUnreadable => _historyUnreadable;

  List<ViewHistoryEntry> get viewHistoryEntries =>
      List.unmodifiable(_viewHistory);

  List<Artwork> getViewHistoryArtworks() {
    return _viewHistory
        .map((entry) => getArtworkById(entry.artworkId))
        .whereType<Artwork>()
        .toList();
  }

  /// Removes what was opened before [cutoff] from this device's history.
  Future<void> pruneViewHistoryOlderThan(DateTime cutoff) async {
    final generation = _historyGeneration;
    final key = AccountIdentity.viewHistoryKey;
    await ensureHistoryLoaded();
    if (generation != _historyGeneration) return;
    final before = _viewHistory.length;
    _viewHistory.removeWhere((entry) => entry.viewedAt.isBefore(cutoff));
    if (_viewHistory.length == before) return;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != _historyGeneration) return;
      await prefs.setStringList(
        key,
        _viewHistory.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {}
  }

  /// Applies the account's activity history choice to this device, once for
  /// every answer the server gives. Without an answer nothing is pruned.
  void bindAccountSecurity(AccountSecurityProvider security) {
    final cutoff = security.retentionCutoffInForce;
    final answer = security.model;
    if (cutoff == null || identical(answer, _retentionAppliedFor)) return;
    _retentionAppliedFor = answer;
    unawaited(pruneViewHistoryOlderThan(cutoff));
  }

  Future<void> clearViewHistory() async {
    final generation = _historyGeneration;
    final key = AccountIdentity.viewHistoryKey;
    await ensureHistoryLoaded();
    if (generation != _historyGeneration) return;
    _viewHistory.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation == _historyGeneration) await prefs.remove(key);
    } catch (_) {}
  }

  Future<void> _recordViewHistory(Artwork artwork) async {
    final generation = _historyGeneration;
    final key = AccountIdentity.viewHistoryKey;
    await ensureHistoryLoaded();
    if (generation != _historyGeneration || _historyUnreadable) return;
    _viewHistory.removeWhere((entry) => entry.artworkId == artwork.id);
    _viewHistory.insert(
      0,
      ViewHistoryEntry(
        artworkId: artwork.id,
        viewedAt: DateTime.now(),
        markerId: artwork.arMarkerId,
      ),
    );
    if (_viewHistory.length > 60) {
      _viewHistory.removeRange(60, _viewHistory.length);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != _historyGeneration) return;
      await prefs.setStringList(
        key,
        _viewHistory.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {}

    if (generation != _historyGeneration) return;
    try {
      await UserActionLogger.logArtworkView(
        artworkId: artwork.id,
        artworkTitle: artwork.title,
        markerId: artwork.arMarkerId,
      );
    } catch (_) {}

    notifyListeners();
  }

  void _setLoading(String operation, bool loading) {
    _loadingStates[operation] = loading;
    notifyListeners();
  }

  /// Marks [operation] as running. The returned generation must be handed to
  /// [_endLoading], so only the run that started a flag can clear it.
  int _beginLoading(String operation) {
    final generation = ++_loadingSequence;
    _loadingGenerations[operation] = generation;
    _setLoading(operation, true);
    return generation;
  }

  /// Clears [operation] only while [generation] is still the latest run of it.
  /// A run that finishes after an account switch, or after a newer run of the
  /// same operation started, must not clear that newer run's flag.
  void _endLoading(String operation, int generation) {
    if (_loadingGenerations[operation] != generation) return;
    _loadingGenerations.remove(operation);
    _setLoading(operation, false);
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }

  List<ArtworkComment> _nestArtworkComments(List<ArtworkComment> flat) {
    if (flat.isEmpty) return const <ArtworkComment>[];

    final Map<String, ArtworkComment> byId = {
      for (final c in flat) c.id: c.copyWith(replies: const []),
    };
    final List<ArtworkComment> roots = [];

    for (final c in byId.values) {
      final parentId = c.parentCommentId;
      if (parentId != null &&
          parentId.isNotEmpty &&
          byId.containsKey(parentId)) {
        final parent = byId[parentId]!;
        byId[parentId] = parent.copyWith(replies: [...parent.replies, c]);
      } else {
        roots.add(c);
      }
    }

    return roots;
  }

  int _countArtworkComments(List<ArtworkComment> roots) {
    int countNode(ArtworkComment c) {
      var total = 1;
      for (final r in c.replies) {
        total += countNode(r);
      }
      return total;
    }

    var total = 0;
    for (final c in roots) {
      total += countNode(c);
    }
    return total;
  }

  ArtworkComment? _findArtworkCommentById(
    List<ArtworkComment> roots,
    String commentId,
  ) {
    for (final c in roots) {
      if (c.id == commentId) return c;
      final hit = _findArtworkCommentById(c.replies, commentId);
      if (hit != null) return hit;
    }
    return null;
  }

  /// Changes one comment in the thread that is held. A thread dropped
  /// meanwhile stays unread, so its next opening reads it again.
  void _patchHeldComment(
    String artworkId,
    String commentId,
    ArtworkComment Function(ArtworkComment current) updater,
  ) {
    final held = _comments[artworkId];
    if (held == null) return;
    _comments[artworkId] = _updateArtworkCommentById(held, commentId, updater);
  }

  List<ArtworkComment> _updateArtworkCommentById(
    List<ArtworkComment> roots,
    String commentId,
    ArtworkComment Function(ArtworkComment current) updater,
  ) {
    return roots.map((c) {
      final updatedReplies = c.replies.isEmpty
          ? c.replies
          : _updateArtworkCommentById(c.replies, commentId, updater);
      final withReplies = (updatedReplies == c.replies)
          ? c
          : c.copyWith(replies: updatedReplies);
      if (withReplies.id == commentId) {
        return updater(withReplies);
      }
      return withReplies;
    }).toList();
  }

  Artwork _mergeSavedBookmarkState(Artwork artwork) {
    final savedProvider = _savedItemsProvider;
    if (savedProvider == null) return artwork;
    final isSaved = savedProvider.isArtworkSaved(artwork.id);
    if (artwork.isFavoriteByCurrentUser == isSaved) {
      return artwork;
    }
    return artwork.copyWith(isFavoriteByCurrentUser: isSaved);
  }

  void _reconcileSavedBookmarkState() {
    final savedProvider = _savedItemsProvider;
    if (savedProvider == null || _artworks.isEmpty) return;

    var changed = false;
    for (var i = 0; i < _artworks.length; i++) {
      final artwork = _artworks[i];
      final merged = _mergeSavedBookmarkState(artwork);
      if (identical(merged, artwork)) continue;
      _artworks[i] = merged;
      _artworkById[merged.id] = merged;
      changed = true;
    }

    if (changed) {
      notifyListeners();
    }
  }
}

class ViewHistoryEntry {
  final String artworkId;
  final DateTime viewedAt;
  final String? markerId;

  const ViewHistoryEntry({
    required this.artworkId,
    required this.viewedAt,
    this.markerId,
  });

  Map<String, dynamic> toJson() {
    return {
      'artworkId': artworkId,
      'viewedAt': viewedAt.toIso8601String(),
      if (markerId != null) 'markerId': markerId,
    };
  }

  factory ViewHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ViewHistoryEntry(
      artworkId: json['artworkId']?.toString() ?? '',
      viewedAt: DateTime.tryParse(json['viewedAt']?.toString() ?? '') ??
          DateTime.now(),
      markerId: json['markerId']?.toString(),
    );
  }
}

/// What an artwork save did. See [ArtworkProvider.saveArtwork].
enum ArtworkUpdateStatus {
  /// The backend returned the updated artwork.
  confirmed,

  /// The backend acknowledged the write (HTTP 200) but returned no usable
  /// artwork and the read-back failed. The write happened.
  acknowledged,

  /// The write did not happen.
  failed,

  /// Another save for the same artwork is still running; nothing was sent.
  alreadyInFlight,
}

/// Why a save failed, for choosing a contextual message.
enum ArtworkUpdateFailure {
  /// Transport failure: offline, DNS, connection reset.
  network,
  timeout,

  /// 401: the session is missing or expired.
  unauthorized,

  /// 403: signed in, but not allowed to edit this artwork.
  forbidden,

  /// 409: the record changed underneath the edit.
  conflict,

  /// 409 ARTWORK_EDITORIAL_HOLD: an editor holds the artwork; publishing it is
  /// an editorial decision.
  editorialHold,

  /// 429
  rateLimited,

  /// 400/404/422: the backend refused these values.
  rejected,

  /// 5xx
  server,
  unknown,
}

ArtworkUpdateFailure classifyArtworkUpdateFailure(Object error) {
  if (error is TimeoutException) return ArtworkUpdateFailure.timeout;
  if (error is BackendApiRequestException) {
    final code = error.statusCode;
    if (code == 0) return ArtworkUpdateFailure.network;
    if (code == 504 || code == 408 || code == 524) {
      return ArtworkUpdateFailure.timeout;
    }
    if (code == 401) return ArtworkUpdateFailure.unauthorized;
    if (code == 403) return ArtworkUpdateFailure.forbidden;
    if (error is ArtworkEditorialHoldException) {
      return ArtworkUpdateFailure.editorialHold;
    }
    if (code == 409) return ArtworkUpdateFailure.conflict;
    if (code == 429) return ArtworkUpdateFailure.rateLimited;
    if (code == 400 || code == 404 || code == 422) {
      return ArtworkUpdateFailure.rejected;
    }
    if (code >= 500) return ArtworkUpdateFailure.server;
  }
  return ArtworkUpdateFailure.unknown;
}

class ArtworkUpdateResult {
  const ArtworkUpdateResult._(this.status, this.artwork, this.failure,
      [this.hold]);

  const ArtworkUpdateResult.confirmed(Artwork artwork)
      : this._(ArtworkUpdateStatus.confirmed, artwork, null);

  const ArtworkUpdateResult.acknowledged(Artwork? artwork)
      : this._(ArtworkUpdateStatus.acknowledged, artwork, null);

  const ArtworkUpdateResult.failed(ArtworkUpdateFailure failure,
      {ArtworkEditorialHoldException? hold})
      : this._(ArtworkUpdateStatus.failed, null, failure, hold);

  const ArtworkUpdateResult.alreadyInFlight()
      : this._(ArtworkUpdateStatus.alreadyInFlight, null, null);

  final ArtworkUpdateStatus status;

  /// The saved record. Always set when [status] is confirmed; for an
  /// acknowledged write it is the local cache with the edits applied.
  final Artwork? artwork;

  final ArtworkUpdateFailure? failure;

  /// The editorial hold behind an [ArtworkUpdateFailure.editorialHold].
  final ArtworkEditorialHoldException? hold;

  /// True when the backend accepted the write.
  bool get succeeded =>
      status == ArtworkUpdateStatus.confirmed ||
      status == ArtworkUpdateStatus.acknowledged;
}
