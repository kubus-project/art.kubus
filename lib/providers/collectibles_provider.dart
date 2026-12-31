import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_sl.dart';
import '../models/artwork.dart';
import '../models/collectible.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/collectibles_storage.dart';
import '../utils/artwork_media_resolver.dart';
import '../utils/wallet_utils.dart';
import 'artwork_provider.dart';

class CollectiblesProvider with ChangeNotifier {
  CollectiblesProvider({BackendApiService? backendApiService})
      : _backendApiService = backendApiService ?? BackendApiService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  // Bumped on every identity change, so a read that started under an earlier
  // account is discarded when it lands.
  int _accountEpoch = 0;

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// Drops the collectibles held in memory for the account that just signed
  /// out: the legacy series and collectibles (their device storage is purged on
  /// the same change) and the per-wallet index fetched from the backend.
  void clearAccountScopedState() {
    _accountEpoch += 1;
    _legacySeries.clear();
    _legacyCollectibles.clear();
    _walletCollectibleIndex.clear();
    _walletCollectiblesUnread.clear();
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  final List<CollectibleSeries> _legacySeries = [];
  final List<Collectible> _legacyCollectibles = [];
  final CollectiblesStorage _storage = CollectiblesStorage();
  final BackendApiService _backendApiService;
  ArtworkProvider? _artworkProvider;
  final Map<String, List<Map<String, dynamic>>> _walletCollectibleIndex = {};

  /// Wallets whose latest index read failed.
  final Set<String> _walletCollectiblesUnread = <String>{};

  /// What [walletAddress] owns has been read; until then none is not "none".
  bool hasReadCollectiblesOf(String walletAddress) =>
      _walletCollectibleIndex.containsKey(_canonicalWallet(walletAddress));

  bool collectiblesReadFailedFor(String walletAddress) =>
      _walletCollectiblesUnread.contains(_canonicalWallet(walletAddress));

  AppLocalizations get _l10n {
    final languageCode =
        ui.PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return languageCode == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();
  }

  bool _isLoading = false;
  String? _error;

  // Getters
  List<CollectibleSeries> get allSeries =>
      List.unmodifiable(_buildCanonicalSeries());
  List<Collectible> get allCollectibles => List.unmodifiable(
      _applyWalletCollectibleIndex(_buildCanonicalCollectibles()));
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<MarketplaceArtworkEntry> get marketplaceEntries =>
      _buildMarketplaceEntries();

  void bindArtworkProvider(ArtworkProvider? artworkProvider) {
    if (identical(_artworkProvider, artworkProvider)) return;
    _artworkProvider?.removeListener(_handleArtworkProviderChanged);
    _artworkProvider = artworkProvider;
    _artworkProvider?.addListener(_handleArtworkProviderChanged);
    notifyListeners();
  }

  void _handleArtworkProviderChanged() {
    notifyListeners();
  }

  static const String _ownershipStatusCreatorIndexedUnverified =
      'creator_wallet_indexed_unverified_transfer_history';

  String _seriesIdForArtwork(String artworkId) => 'artwork_series_$artworkId';

  String _collectibleIdForArtwork(String artworkId) =>
      'artwork_collectible_$artworkId';

  // An address tells capital letters from small ones, here and on the server.
  String _canonicalWallet(String raw) => WalletUtils.canonical(raw);

  Future<void> initialize({bool loadMockIfEmpty = false}) async {
    final epoch = _accountEpoch;
    _setLoading(true);

    try {
      final loadedSeries = await _storage.loadSeries();
      final loadedCollectibles = await _storage.loadCollectibles();
      // Read for an account that has since signed out: nothing is kept.
      if (epoch != _accountEpoch) return;

      _legacySeries
        ..clear()
        ..addAll(loadedSeries);
      _legacyCollectibles
        ..clear()
        ..addAll(loadedCollectibles);

      if (loadMockIfEmpty && kDebugMode) {
        debugPrint(
          'CollectiblesProvider: mock collectible mode is disabled; using canonical indexed artwork truth only.',
        );
      }

      notifyListeners();
    } catch (e) {
      _setError(_l10n.collectiblesLoadFailed(e));
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refreshWalletCollectibleIndex(
    String walletAddress, {
    bool force = false,
  }) async {
    final normalized = _canonicalWallet(walletAddress);
    if (normalized.isEmpty) return;
    if (!force && _walletCollectibleIndex.containsKey(normalized)) return;

    final epoch = _accountEpoch;
    try {
      final response = await _backendApiService.getWalletCollectibleIndex(
        normalized,
      );
      final payload = response['data'];
      final rawCollectibles = payload is Map<String, dynamic>
          ? payload['collectibles']
          : response['collectibles'];
      if (rawCollectibles is! List) {
        throw const FormatException('No list of collectibles');
      }
      final records = _normalizeBackendCollectibleRecords(rawCollectibles);
      // An index read for an account that has since signed out is not kept. An
      // open page is told, so that it reads for the account now signed in.
      if (epoch != _accountEpoch) return notifyListeners();
      _walletCollectibleIndex[normalized] = records;
      _walletCollectiblesUnread.remove(normalized);
      notifyListeners();
    } catch (_) {
      // The provider must keep working when the dedicated index is unavailable.
      if (epoch != _accountEpoch) return notifyListeners();
      _walletCollectiblesUnread.add(normalized);
      notifyListeners();
    }
  }

  // Get series by artwork ID
  CollectibleSeries? getSeriesByArtworkId(String artworkId) {
    for (final series in allSeries) {
      if (series.artworkId == artworkId) {
        return series;
      }
    }
    return null;
  }

  // Get all series for AR-enabled artworks
  List<CollectibleSeries> getARSeries() {
    return allSeries.where((series) => series.requiresARInteraction).toList();
  }

  List<MarketplaceArtworkEntry> getFeaturedMarketplaceEntries({int limit = 6}) {
    final featured = marketplaceEntries.where((entry) {
      final series = entry.series;
      return entry.requiresArInteraction ||
          entry.isListed ||
          (series?.isLimitedEdition ?? false) ||
          entry.rarity == CollectibleRarity.legendary ||
          entry.rarity == CollectibleRarity.mythic;
    }).toList();

    featured.sort((a, b) {
      final listedCompare = (b.isListed ? 1 : 0).compareTo(a.isListed ? 1 : 0);
      if (listedCompare != 0) return listedCompare;
      final soldOutCompare =
          (a.isSoldOut ? 1 : 0).compareTo(b.isSoldOut ? 1 : 0);
      if (soldOutCompare != 0) return soldOutCompare;
      return compareCollectibleDatesNewestFirst(
          a.sortTimestamp, b.sortTimestamp);
    });
    return featured.take(limit).toList(growable: false);
  }

  List<MarketplaceArtworkEntry> getTrendingMarketplaceEntries(
      {int limit = 10}) {
    final trending = marketplaceEntries.toList();
    trending.sort((a, b) =>
        compareCollectibleDatesNewestFirst(a.sortTimestamp, b.sortTimestamp));
    return trending.take(limit).toList(growable: false);
  }

  MarketplaceArtworkEntry? getMarketplaceEntryForCollectible(
      Collectible collectible) {
    final artworkId = _resolveArtworkIdForCollectible(collectible);
    if (artworkId == null || artworkId.isEmpty) return null;
    final series = _seriesForCollectible(collectible);
    final artwork = _artworkProvider?.getArtworkById(artworkId) ??
        (series == null ? null : _synthesizedArtworkForSeries(series));
    if (artwork == null) return null;

    final linkedCollectibles = allCollectibles.where((candidate) {
      final candidateArtworkId = _resolveArtworkIdForCollectible(candidate);
      return candidateArtworkId == artworkId &&
          candidate.status != CollectibleStatus.burned;
    }).toList(growable: false);

    final hasMintedProof =
        _hasBackendMintedProof(artwork) || linkedCollectibles.isNotEmpty;
    if (!hasMintedProof) return null;

    return _createMarketplaceEntry(
      artwork: artwork,
      series: series,
      linkedCollectibles: linkedCollectibles,
      hasMintedProof: hasMintedProof,
    );
  }

  MarketplaceDisplayValue? getDisplayValueForCollectible(
    Collectible collectible,
  ) {
    var resolvedCollectible = collectible;
    for (final candidate in allCollectibles) {
      final sameIdentity = candidate.id == collectible.id ||
          (candidate.seriesId == collectible.seriesId &&
              candidate.tokenId == collectible.tokenId);
      if (sameIdentity) {
        resolvedCollectible = candidate;
        break;
      }
    }

    CollectibleSeries? series;
    for (final candidate in allSeries) {
      if (candidate.id == resolvedCollectible.seriesId) {
        series = candidate;
        break;
      }
    }

    final artwork = series == null
        ? null
        : _artworkProvider?.getArtworkById(series.artworkId);

    return _resolveDisplayValue(
      artwork: artwork,
      series: series,
      collectibles: const <Collectible>[],
      preferredCollectible: resolvedCollectible,
    );
  }

  // Get collectibles by owner
  List<Collectible> getCollectiblesByOwner(String ownerAddress) {
    final normalized = _canonicalWallet(ownerAddress);
    if (normalized.isEmpty) return const <Collectible>[];
    return allCollectibles
        .where((collectible) =>
            _canonicalWallet(collectible.ownerAddress) == normalized)
        .toList(growable: false);
  }

  // Get collectibles for sale
  List<Collectible> getCollectiblesForSale() {
    return allCollectibles
        .where((collectible) => collectible.isForSale)
        .toList(growable: false);
  }

  // Get trending series (most recent activity)
  List<CollectibleSeries> getTrendingSeries({int limit = 10}) {
    final sortedSeries = List<CollectibleSeries>.from(allSeries);
    sortedSeries.sort(
        (a, b) => compareCollectibleDatesNewestFirst(a.createdAt, b.createdAt));
    return sortedSeries.take(limit).toList();
  }

  // Get featured series (high activity, limited edition, etc.)
  List<CollectibleSeries> getFeaturedSeries({int limit = 6}) {
    final featuredSeries = allSeries
        .where((series) =>
            series.isLimitedEdition ||
            series.rarity == CollectibleRarity.legendary ||
            series.rarity == CollectibleRarity.mythic ||
            series.requiresARInteraction)
        .toList();

    featuredSeries.sort((a, b) => b.mintProgress.compareTo(a.mintProgress));
    return featuredSeries.take(limit).toList();
  }

  // Create a new NFT series for an artwork
  Future<CollectibleSeries> createNFTSeries({
    required String artworkId,
    required String name,
    required String description,
    required String creatorAddress,
    required int totalSupply,
    required CollectibleRarity rarity,
    required double mintPrice,
    String? imageUrl,
    String? animationUrl,
    Map<String, dynamic> metadata = const {},
    bool requiresARInteraction = false,
    double? royaltyPercentage,
  }) async {
    // Allow local test/dev seeding when running in debug mode to support
    // widget tests that need mock series/collectibles. Production/canonical
    // mode still throws to enforce on-chain flows.
    if (!kDebugMode) {
      throw UnsupportedError(
        'Create series is disabled in canonical mode. Minting must happen through wallet-native on-chain flow and backend indexing.',
      );
    }

    final id =
        'legacy_series_${artworkId}_${DateTime.now().microsecondsSinceEpoch}';
    final createdAt = DateTime.now();
    final series = CollectibleSeries(
      id: id,
      name: name,
      description: description,
      artworkId: artworkId,
      creatorAddress: creatorAddress,
      totalSupply: totalSupply,
      mintedCount: 0,
      rarity: rarity,
      type: CollectibleType.nft,
      mintPrice: mintPrice,
      imageUrl: imageUrl,
      animationUrl: animationUrl,
      metadata: metadata,
      createdAt: createdAt,
      requiresARInteraction: requiresARInteraction,
    );

    _legacySeries.add(series);
    notifyListeners();
    return series;
  }

  // Mint a new collectible from a series
  Future<Collectible> mintCollectible({
    required String seriesId,
    required String ownerAddress,
    required String transactionHash,
    Map<String, dynamic> properties = const {},
  }) async {
    if (!kDebugMode) {
      throw UnsupportedError(
        'Local mint simulation is disabled in canonical mode. Use wallet-native minting and wait for backend-indexed mint proof.',
      );
    }

    final series = _legacySeries.firstWhere(
      (s) => s.id == seriesId,
      orElse: () => throw StateError('Series not found'),
    );

    final tokenId = (series.mintedCount + 1).toString();
    final collectible = Collectible(
      id: 'legacy_collectible_${seriesId}_$tokenId',
      seriesId: seriesId,
      tokenId: tokenId,
      ownerAddress: ownerAddress,
      status: CollectibleStatus.minted,
      mintedAt: DateTime.now(),
      currentListingPrice: null,
      listedAt: null,
      properties: {
        'artwork_id': series.artworkId,
        ...properties,
      },
      transactionHash: transactionHash,
    );

    _legacyCollectibles.add(collectible);
    // update minted count on the legacy series
    final idx = _legacySeries.indexWhere((s) => s.id == seriesId);
    if (idx != -1) {
      final updated = _legacySeries[idx]
          .copyWith(mintedCount: _legacySeries[idx].mintedCount + 1);
      _legacySeries[idx] = updated;
    }

    notifyListeners();
    return collectible;
  }

  // List collectible for sale
  Future<void> listCollectibleForSale({
    required String collectibleId,
    required String price,
  }) async {
    final actingAccountKey = AccountIdentity.accountKey;
    final actingAccountEpoch = _accountEpoch;
    _setLoading(true);

    try {
      final collectible = allCollectibles.firstWhere(
        (c) => c.id == collectibleId,
        orElse: () => throw StateError(_l10n.collectiblesItemNotFound),
      );

      final artworkId = _resolveArtworkIdForCollectible(collectible);
      if (artworkId == null || artworkId.isEmpty) {
        throw Exception(_l10n.collectiblesItemNotFound);
      }

      final parsed = double.tryParse(price.trim());
      if (parsed == null || parsed <= 0) {
        throw Exception(_l10n.collectiblesInvalidListingPrice);
      }

      final legacyIndex =
          _legacyCollectibles.indexWhere((item) => item.id == collectibleId);
      if (legacyIndex != -1) {
        _legacyCollectibles[legacyIndex] =
            _legacyCollectibles[legacyIndex].copyWith(
          status: CollectibleStatus.listed,
          currentListingPrice: parsed.toString(),
          listedAt: DateTime.now(),
        );
        notifyListeners();
        return;
      }

      final artworkProvider = _artworkProvider;
      if (artworkProvider == null) {
        throw Exception(_l10n.collectiblesArtworkProviderUnavailable);
      }

      final updated = await artworkProvider.updateArtwork(artworkId, {
        'price': parsed,
        'currency': 'KUB8',
      });

      if (updated == null) {
        throw Exception(_l10n.collectiblesListingUpdateFailed);
      }

      if (actingAccountEpoch != _accountEpoch ||
          actingAccountKey != AccountIdentity.accountKey) {
        return;
      }

      final ownerWallet = collectible.ownerAddress;
      _patchWalletCollectibleListing(
        ownerWallet,
        collectibleId,
        listed: true,
        price: parsed.toString(),
      );

      notifyListeners();
      await refreshWalletCollectibleIndex(ownerWallet, force: true);
    } catch (e) {
      _setError(_l10n.collectiblesListFailed(e));
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> removeCollectibleFromSale({
    required String collectibleId,
  }) async {
    final actingAccountKey = AccountIdentity.accountKey;
    final actingAccountEpoch = _accountEpoch;
    _setLoading(true);

    try {
      final collectible = allCollectibles.firstWhere(
        (c) => c.id == collectibleId,
        orElse: () => throw StateError(_l10n.collectiblesItemNotFound),
      );

      final artworkId = _resolveArtworkIdForCollectible(collectible);
      if (artworkId == null || artworkId.isEmpty) {
        throw Exception(_l10n.collectiblesItemNotFound);
      }

      final artworkProvider = _artworkProvider;
      if (artworkProvider == null) {
        throw Exception(_l10n.collectiblesArtworkProviderUnavailable);
      }

      final updated = await artworkProvider.updateArtwork(artworkId, {
        'price': null,
      });

      if (updated == null) {
        throw Exception(_l10n.collectiblesListingUpdateFailed);
      }

      if (actingAccountEpoch != _accountEpoch ||
          actingAccountKey != AccountIdentity.accountKey) {
        return;
      }

      final ownerWallet = collectible.ownerAddress;
      _patchWalletCollectibleListing(
        ownerWallet,
        collectibleId,
        listed: false,
      );

      notifyListeners();
      await refreshWalletCollectibleIndex(ownerWallet, force: true);
    } catch (e) {
      _setError(_l10n.collectiblesRemoveListingFailed(e));
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  void _patchWalletCollectibleListing(
    String walletAddress,
    String collectibleId, {
    required bool listed,
    String? price,
  }) {
    final normalizedWallet = _canonicalWallet(walletAddress);
    final records = _walletCollectibleIndex[normalizedWallet];
    if (normalizedWallet.isEmpty || records == null) return;

    final listedAt = listed ? DateTime.now().toUtc().toIso8601String() : null;
    _walletCollectibleIndex[normalizedWallet] = records.map((record) {
      if (_resolveCollectibleIdFromIndexRecord(record) != collectibleId) {
        return record;
      }
      return <String, dynamic>{
        ...record,
        'status': listed ? 'listed' : 'minted',
        'currentListingPrice': price,
        'current_listing_price': price,
        'listedAt': listedAt,
        'listed_at': listedAt,
      };
    }).toList(growable: false);
  }

  // Purchase collectible
  Future<void> purchaseCollectible({
    required String collectibleId,
    required String buyerAddress,
    required double salePrice,
    required String transactionHash,
  }) async {
    if (!kDebugMode) {
      throw UnsupportedError(
        'Purchase transfer simulation is disabled in canonical mode. Ownership transfer must come from indexed on-chain settlement.',
      );
    }

    final idx = _legacyCollectibles.indexWhere((c) => c.id == collectibleId);
    if (idx == -1) throw StateError(_l10n.collectiblesItemNotFound);

    final existing = _legacyCollectibles[idx];
    final updated = existing.copyWith(
      ownerAddress: buyerAddress,
      status: CollectibleStatus.sold,
      transactionHash: transactionHash,
      lastSalePrice: salePrice,
      lastSaleAt: DateTime.now(),
    );

    _legacyCollectibles[idx] = updated;
    notifyListeners();
  }

  // Initialize with mock data
  Future<void> initializeMockData() async {
    if (!kDebugMode) {
      _setError(_l10n.collectiblesMockDataDisabled);
      return;
    }

    // populate legacy lists from bundled fixtures or keep empty for tests to seed
    _legacySeries.clear();
    _legacyCollectibles.clear();
    notifyListeners();
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    _artworkProvider?.removeListener(_handleArtworkProviderChanged);
    super.dispose();
  }

  List<MarketplaceArtworkEntry> _buildMarketplaceEntries() {
    final artworkProvider = _artworkProvider;
    if (artworkProvider == null) return const <MarketplaceArtworkEntry>[];

    final canonicalCollectibles = _buildCanonicalCollectibles();
    final entries = <MarketplaceArtworkEntry>[];
    for (final artwork in artworkProvider.artworks) {
      if (!artwork.isActive || !artwork.isPublic) {
        continue;
      }

      final localMintedSeries = _legacySeries.where((series) {
        if (series.artworkId != artwork.id) return false;
        return _legacyCollectibles.any((collectible) =>
            collectible.seriesId == series.id &&
            collectible.status != CollectibleStatus.burned);
      }).toList(growable: false);

      if (localMintedSeries.isNotEmpty) {
        for (final series in localMintedSeries) {
          final linkedCollectibles = canonicalCollectibles.where((candidate) {
            return candidate.seriesId == series.id &&
                candidate.status != CollectibleStatus.burned;
          }).toList(growable: false);
          entries.add(
            _createMarketplaceEntry(
              artwork: artwork,
              series: series,
              linkedCollectibles: linkedCollectibles,
              hasMintedProof: true,
            ),
          );
        }
        continue;
      }

      if (!_hasBackendMintedProof(artwork)) continue;

      entries.add(
        _createMarketplaceEntry(
          artwork: artwork,
          series: getSeriesByArtworkId(artwork.id),
          linkedCollectibles: canonicalCollectibles.where((candidate) {
            final candidateArtworkId =
                _resolveArtworkIdForCollectible(candidate);
            return candidateArtworkId == artwork.id;
          }).toList(growable: false),
          hasMintedProof: true,
        ),
      );
    }

    entries.sort((a, b) =>
        compareCollectibleDatesNewestFirst(a.sortTimestamp, b.sortTimestamp));
    return List<MarketplaceArtworkEntry>.unmodifiable(entries);
  }

  MarketplaceArtworkEntry _createMarketplaceEntry({
    required Artwork artwork,
    required CollectibleSeries? series,
    required List<Collectible> linkedCollectibles,
    required bool hasMintedProof,
  }) {
    return MarketplaceArtworkEntry(
      artwork: artwork,
      series: series,
      collectibles: linkedCollectibles,
      coverUrl: ArtworkMediaResolver.resolveCover(
        artwork: artwork,
        metadata: series?.metadata,
        fallbackUrl: series?.imageUrl,
      ),
      displayValue: _resolveDisplayValue(
        artwork: artwork,
        series: series,
        collectibles: linkedCollectibles,
      ),
      hasMintedProof: hasMintedProof,
      isListed: linkedCollectibles.any((candidate) => candidate.isForSale),
      requiresArInteraction:
          (series?.requiresARInteraction ?? false) || artwork.arEnabled,
    );
  }

  bool _hasBackendMintedProof(Artwork artwork) {
    final mintAddress = artwork.nftMintAddress?.trim() ?? '';
    return mintAddress.isNotEmpty;
  }

  List<CollectibleSeries> _buildCanonicalSeries() {
    final series = <CollectibleSeries>[];
    for (final artwork in _artworkProvider?.artworks ?? const <Artwork>[]) {
      if (!artwork.isActive || !_hasBackendMintedProof(artwork)) continue;
      final walletAddress = (artwork.walletAddress ?? '').trim();
      final mintedAt = artwork.mediaVersionDate;
      series.add(
        CollectibleSeries(
          id: _seriesIdForArtwork(artwork.id),
          name: artwork.title,
          description: artwork.description,
          artworkId: artwork.id,
          creatorAddress: walletAddress,
          totalSupply: 1,
          mintedCount: 1,
          rarity: _inferRarity(artwork),
          type: CollectibleType.nft,
          mintPrice: artwork.price ?? 0,
          imageUrl: artwork.imageUrl,
          animationUrl: artwork.model3DURL,
          metadata: {
            'mintAddress': artwork.nftMintAddress,
            'metadataUri': artwork.nftMetadataUri,
            'ownershipStatus': _ownershipStatusCreatorIndexedUnverified,
            'supplyKnown': false,
            'collectionIds': _extractStringListFromMetadata(
              artwork,
              const ['collectionIds', 'collection_ids'],
            ),
            'exhibitionIds': _extractStringListFromMetadata(
              artwork,
              const ['exhibitionIds', 'exhibition_ids'],
            ),
            'eventIds': _extractStringListFromMetadata(
              artwork,
              const ['eventIds', 'event_ids'],
            ),
          },
          createdAt: mintedAt,
          requiresARInteraction: artwork.arEnabled,
        ),
      );
    }
    for (final legacy in _legacySeries) {
      if (series.any((candidate) => candidate.id == legacy.id)) continue;
      series.add(legacy);
    }
    final known = {for (final item in series) item.id};
    for (final record in _indexRecords) {
      final indexed = _seriesFromIndexRecord(record);
      if (indexed != null && known.add(indexed.id)) series.add(indexed);
    }
    return series;
  }

  List<Collectible> _buildCanonicalCollectibles() {
    final artworkProvider = _artworkProvider;
    if (artworkProvider == null) return const <Collectible>[];

    final collectibles = <Collectible>[];
    for (final artwork in artworkProvider.artworks) {
      if (!artwork.isActive || !_hasBackendMintedProof(artwork)) continue;
      final walletAddress = (artwork.walletAddress ?? '').trim();
      final mintedAt = artwork.mediaVersionDate;
      collectibles.add(
        Collectible(
          id: _collectibleIdForArtwork(artwork.id),
          seriesId: _seriesIdForArtwork(artwork.id),
          tokenId: '1',
          ownerAddress: walletAddress,
          status: artwork.isForSale
              ? CollectibleStatus.listed
              : CollectibleStatus.minted,
          mintedAt: mintedAt,
          currentListingPrice: artwork.isForSale && artwork.price != null
              ? '${artwork.price}'
              : null,
          listedAt: artwork.isForSale ? mintedAt : null,
          properties: {
            'artwork_id': artwork.id,
            'mint_address': artwork.nftMintAddress,
            'metadata_uri': artwork.nftMetadataUri,
            'ownership_status': _ownershipStatusCreatorIndexedUnverified,
            'collection_ids': _extractStringListFromMetadata(
              artwork,
              const ['collectionIds', 'collection_ids'],
            ),
            'exhibition_ids': _extractStringListFromMetadata(
              artwork,
              const ['exhibitionIds', 'exhibition_ids'],
            ),
            'event_ids': _extractStringListFromMetadata(
              artwork,
              const ['eventIds', 'event_ids'],
            ),
          },
          transactionHash: null,
        ),
      );
    }

    for (final legacy in _legacyCollectibles) {
      if (collectibles.any((candidate) => candidate.id == legacy.id)) continue;
      collectibles.add(legacy);
    }

    collectibles.sort(
        (a, b) => compareCollectibleDatesNewestFirst(a.mintedAt, b.mintedAt));
    return collectibles;
  }

  CollectibleSeries? _seriesForCollectible(Collectible collectible) {
    for (final series in allSeries) {
      if (series.id == collectible.seriesId) return series;
    }
    return null;
  }

  Artwork _synthesizedArtworkForSeries(CollectibleSeries series) {
    return Artwork(
      id: series.artworkId,
      title: series.name,
      artist: series.creatorAddress,
      description: series.description,
      imageUrl: series.imageUrl,
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: series.createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      hasCreatedAt: series.createdAt != null,
      isNft: true,
      isPublic: true,
      isActive: true,
      price: series.mintPrice,
      currency: 'KUB8',
    );
  }

  List<Collectible> _applyWalletCollectibleIndex(
      List<Collectible> collectibles) {
    if (_walletCollectibleIndex.isEmpty) return collectibles;

    final overrides = <String, Map<String, dynamic>>{};
    for (final record in _indexRecords) {
      final collectibleId = _resolveCollectibleIdFromIndexRecord(record);
      if (collectibleId == null || collectibleId.isEmpty) continue;
      overrides[collectibleId] = record;
    }

    if (overrides.isEmpty) return collectibles;

    final shown = <Collectible>[
      for (final collectible in collectibles)
        switch (overrides.remove(collectible.id)) {
          final record? => _overlayCollectibleWithIndex(collectible, record),
          null => collectible,
        },
    ];
    if (overrides.isEmpty) return shown;
    // The artworks read so far are only a part of all artworks: an edition the
    // server knows is shown although its artwork is not among them.
    for (final MapEntry(key: id, value: record) in overrides.entries) {
      final series = _seriesFromIndexRecord(record);
      if (series == null) continue;
      shown.add(_overlayCollectibleWithIndex(
        Collectible(
          id: id,
          seriesId: series.id,
          tokenId: _textOf(record, 'tokenId', 'token_id') ?? '1',
          ownerAddress: '',
          status: CollectibleStatus.minted,
          mintedAt: null,
          properties: {'artwork_id': series.artworkId},
        ),
        record,
      ));
    }
    return shown
      ..sort(
          (a, b) => compareCollectibleDatesNewestFirst(a.mintedAt, b.mintedAt));
  }

  Iterable<Map<String, dynamic>> get _indexRecords =>
      _walletCollectibleIndex.values.expand((records) => records);

  String? _textOf(Map<String, dynamic> record, String key, String other) {
    final text = (record[key] ?? record[other])?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  CollectibleSeries? _seriesFromIndexRecord(Map<String, dynamic> record) {
    final artworkId = _textOf(record, 'artworkId', 'artwork_id');
    if (artworkId == null) return null;
    final mintedAt = _parseDateTime(record['mintedAt'] ?? record['minted_at']);
    return CollectibleSeries(
      id: _textOf(record, 'seriesId', 'series_id') ??
          _seriesIdForArtwork(artworkId),
      name: _textOf(record, 'title', 'name') ?? '',
      description: record['description']?.toString() ?? '',
      artworkId: artworkId,
      creatorAddress:
          _textOf(record, 'creatorAddress', 'creator_address') ?? '',
      totalSupply: 1,
      mintedCount: 1,
      rarity: null,
      type: CollectibleType.nft,
      mintPrice: _parseNullableDouble(record['price']) ?? 0,
      imageUrl: ArtworkMediaResolver.resolveCover(metadata: record),
      metadata: {
        'mintAddress': _textOf(record, 'mintAddress', 'mint_address'),
        'metadataUri': _textOf(record, 'metadataUri', 'metadata_uri'),
        'ownershipStatus': _ownershipStatusCreatorIndexedUnverified,
        'supplyKnown': false,
      },
      createdAt: mintedAt,
    );
  }

  Collectible _overlayCollectibleWithIndex(
    Collectible collectible,
    Map<String, dynamic> record,
  ) {
    final ownershipState = _normalizeOwnershipState(
      record['ownershipState'] ?? record['ownership_state'],
    );
    final ownershipEvidence = _mapOrNull(record['ownershipEvidence']) ??
        _mapOrNull(record['ownership_evidence']);
    final provenance = _mapOrNull(record['provenance']) ??
        _mapOrNull(record['provenanceContext']);

    final mergedProperties = Map<String, dynamic>.from(collectible.properties)
      ..addAll({
        if (record['artworkId'] != null) 'artwork_id': record['artworkId'],
        if (record['artwork_id'] != null) 'artwork_id': record['artwork_id'],
        if (record['mintAddress'] != null)
          'mint_address': record['mintAddress'],
        if (record['mint_address'] != null)
          'mint_address': record['mint_address'],
        if (record['metadataUri'] != null)
          'metadata_uri': record['metadataUri'],
        if (record['metadata_uri'] != null)
          'metadata_uri': record['metadata_uri'],
        if (ownershipState != null) 'ownership_state': ownershipState,
        if (ownershipEvidence != null) 'ownership_evidence': ownershipEvidence,
        if (provenance != null) 'provenance': provenance,
      });

    final status =
        _parseCollectibleStatus(record['status']) ?? collectible.status;
    final mintedAt = _parseDateTime(record['mintedAt']) ??
        _parseDateTime(record['minted_at']) ??
        collectible.mintedAt;
    final listedAt = _parseDateTime(record['listedAt']) ??
        _parseDateTime(record['listed_at']) ??
        collectible.listedAt;
    final lastSaleAt = _parseDateTime(record['lastSaleAt']) ??
        _parseDateTime(record['last_sale_at']) ??
        collectible.lastSaleAt;
    final lastTransferAt = _parseDateTime(record['lastTransferAt']) ??
        _parseDateTime(record['last_transfer_at']) ??
        collectible.lastTransferAt;
    final currentListingPrice = (record['currentListingPrice'] ??
            record['current_listing_price'] ??
            collectible.currentListingPrice)
        ?.toString();

    return collectible.copyWith(
      ownerAddress: (record['ownerAddress'] ??
              record['owner_address'] ??
              collectible.ownerAddress)
          .toString(),
      status: status,
      mintedAt: mintedAt,
      currentListingPrice: currentListingPrice,
      listedAt: listedAt,
      properties: mergedProperties,
      transactionHash: (record['transactionHash'] ??
              record['transaction_hash'] ??
              collectible.transactionHash)
          ?.toString(),
      lastSalePrice: _parseNullableDouble(
              record['lastSalePrice'] ?? record['last_sale_price']) ??
          collectible.lastSalePrice,
      lastSaleAt: lastSaleAt,
      lastTransferAt: lastTransferAt,
    );
  }

  List<Map<String, dynamic>> _normalizeBackendCollectibleRecords(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList(growable: false);
  }

  Map<String, dynamic>? _mapOrNull(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  Map<String, dynamic>? _normalizeOwnershipState(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    final status = value?.toString().trim();
    if (status == null || status.isEmpty) return null;
    return {
      'status': status,
      'currentOwnerVerified': status == 'verified_onchain_owner',
      'transferHistoryIndexed': status == 'verified_onchain_owner' ||
          status == 'indexed_owner_unverified_transfer_history',
    };
  }

  String? _resolveCollectibleIdFromIndexRecord(Map<String, dynamic> record) {
    final collectibleId =
        (record['collectibleId'] ?? record['collectible_id'] ?? '')
            .toString()
            .trim();
    if (collectibleId.isNotEmpty) return collectibleId;

    final artworkId =
        (record['artworkId'] ?? record['artwork_id'] ?? '').toString().trim();
    if (artworkId.isNotEmpty) {
      return _collectibleIdForArtwork(artworkId);
    }

    return null;
  }

  CollectibleStatus? _parseCollectibleStatus(dynamic raw) {
    if (raw == null) return null;
    final normalized = raw.toString().trim().toLowerCase();
    switch (normalized) {
      case 'listed':
        return CollectibleStatus.listed;
      case 'sold':
        return CollectibleStatus.sold;
      case 'burned':
        return CollectibleStatus.burned;
      case 'minted':
      default:
        return CollectibleStatus.minted;
    }
  }

  DateTime? _parseDateTime(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return null;
  }

  double? _parseNullableDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }

  CollectibleRarity? _inferRarity(Artwork artwork) {
    final likes = artwork.reportedLikesCount;
    if (likes == null) return null;
    if (likes >= 200) return CollectibleRarity.legendary;
    if (likes >= 100) return CollectibleRarity.epic;
    if (likes >= 50) return CollectibleRarity.rare;
    if (likes >= 20) return CollectibleRarity.uncommon;
    return CollectibleRarity.common;
  }

  String? _resolveArtworkIdForCollectible(Collectible collectible) {
    final rawFromProps =
        collectible.properties['artwork_id']?.toString().trim();
    if (rawFromProps != null && rawFromProps.isNotEmpty) {
      return rawFromProps;
    }

    const seriesPrefix = 'artwork_series_';
    if (collectible.seriesId.startsWith(seriesPrefix)) {
      final artworkId = collectible.seriesId.substring(seriesPrefix.length);
      if (artworkId.trim().isNotEmpty) {
        return artworkId;
      }
    }

    const collectiblePrefix = 'artwork_collectible_';
    if (collectible.id.startsWith(collectiblePrefix)) {
      final artworkId = collectible.id.substring(collectiblePrefix.length);
      if (artworkId.trim().isNotEmpty) {
        return artworkId;
      }
    }

    return null;
  }

  List<String> _extractStringListFromMetadata(
    Artwork artwork,
    List<String> keys,
  ) {
    final metadata = artwork.metadata;
    if (metadata == null) return const <String>[];

    for (final key in keys) {
      final raw = metadata[key];
      if (raw is List) {
        return raw
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
      }
      if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.isNotEmpty) {
          return trimmed
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList(growable: false);
        }
      }
    }
    return const <String>[];
  }

  MarketplaceDisplayValue? _resolveDisplayValue({
    Artwork? artwork,
    required CollectibleSeries? series,
    required List<Collectible> collectibles,
    Collectible? preferredCollectible,
  }) {
    final fallbackCurrency = _normalizeCurrency(artwork?.currency);
    if (preferredCollectible != null && preferredCollectible.isForSale) {
      final price =
          _parseNumericPrice(preferredCollectible.currentListingPrice);
      if (price != null) {
        return MarketplaceDisplayValue(
          source: MarketplaceValueSource.listing,
          label: 'Listed for',
          amount: price,
          currency: fallbackCurrency,
        );
      }
    }

    final listedCollectibles = collectibles
        .where((candidate) => candidate.isForSale)
        .toList(growable: false)
      ..sort((a, b) {
        final aListedAt = a.listedAt ?? a.mintedAt;
        final bListedAt = b.listedAt ?? b.mintedAt;
        return compareCollectibleDatesNewestFirst(aListedAt, bListedAt);
      });

    if (listedCollectibles.isNotEmpty) {
      final price =
          _parseNumericPrice(listedCollectibles.first.currentListingPrice);
      if (price != null) {
        return MarketplaceDisplayValue(
          source: MarketplaceValueSource.listing,
          label: 'Listed for',
          amount: price,
          currency: fallbackCurrency,
        );
      }
    }

    if (artwork != null && artwork.isForSale && artwork.price != null) {
      return MarketplaceDisplayValue(
        source: MarketplaceValueSource.artworkListing,
        label: 'Listed for',
        amount: artwork.price,
        currency: fallbackCurrency,
      );
    }

    if (preferredCollectible?.lastSalePrice != null) {
      return MarketplaceDisplayValue(
        source: MarketplaceValueSource.lastSale,
        label: 'Last sale',
        amount: preferredCollectible!.lastSalePrice,
        currency: fallbackCurrency,
      );
    }

    final soldCollectibles = collectibles
        .where((candidate) => candidate.lastSalePrice != null)
        .toList(growable: false)
      ..sort((a, b) {
        final aSoldAt = a.lastSaleAt ?? a.mintedAt;
        final bSoldAt = b.lastSaleAt ?? b.mintedAt;
        return compareCollectibleDatesNewestFirst(aSoldAt, bSoldAt);
      });
    if (soldCollectibles.isNotEmpty) {
      return MarketplaceDisplayValue(
        source: MarketplaceValueSource.lastSale,
        label: 'Last sale',
        amount: soldCollectibles.first.lastSalePrice,
        currency: fallbackCurrency,
      );
    }

    if (series != null) {
      return MarketplaceDisplayValue(
        source: MarketplaceValueSource.mint,
        label: 'Mint price',
        amount: series.mintPrice,
        currency: fallbackCurrency,
      );
    }

    return null;
  }

  double? _parseNumericPrice(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }

  String _normalizeCurrency(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return 'KUB8';
    return trimmed;
  }
}
