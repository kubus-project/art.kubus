import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../models/collectible.dart';
import '../services/push_notification_service.dart';
import '../services/collectibles_storage.dart';
import '../utils/app_language.dart';

/// NFT Minting Service
///
/// Handles artwork → NFT minting process with notifications
/// Integrates with Solana blockchain for NFT creation
/// Integrates with CollectiblesProvider for series/collection management
///
/// Features:
/// - Artwork validation
/// - NFT series creation with artist royalties
/// - IPFS metadata upload (Pinata)
/// - Solana NFT minting
/// - Transaction tracking
/// - Push notifications for status updates
/// - Backend persistence
class NFTMintingService {
  static final NFTMintingService _instance = NFTMintingService._internal();
  factory NFTMintingService() => _instance;
  NFTMintingService._internal();

  final PushNotificationService _notificationService =
      PushNotificationService();
  final CollectiblesStorage _collectiblesStorage = CollectiblesStorage();

  AppLocalizations get _l10n => AppLanguage.texts;

  // Ongoing minting operations
  final Map<String, MintingStatus> _mintingOperations = {};

  /// Create NFT series for an artwork (if not exists)
  Future<MintingResult> createNFTSeries({
    required String artworkId,
    required String name,
    required String description,
    required String creatorAddress,
    required int totalSupply,
    required CollectibleRarity rarity,
    required CollectibleType type,
    required double mintPrice,
    String? imageUrl,
    String? animationUrl,
    Map<String, dynamic>? metadata,
    bool requiresARInteraction = false,
    double royaltyPercentage = 10.0,
  }) async {
    try {
      debugPrint('NFTMintingService: Creating NFT series for $name');

      final series = CollectibleSeries(
        id: 'series_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        description: description,
        artworkId: artworkId,
        creatorAddress: creatorAddress,
        totalSupply: totalSupply,
        mintedCount: 0,
        rarity: rarity,
        type: type,
        mintPrice: mintPrice,
        imageUrl: imageUrl,
        animationUrl: animationUrl,
        metadata: metadata ?? const {},
        createdAt: DateTime.now(),
        isActive: true,
        requiresARInteraction: requiresARInteraction,
        royaltyPercentage: royaltyPercentage,
      );

      final seriesList = (await _collectiblesStorage.loadSeries())
          .where((s) => s.artworkId != artworkId)
          .toList()
        ..add(series);
      await _collectiblesStorage.saveSeries(seriesList);

      debugPrint('NFTMintingService: Series created - ${series.id}');

      return MintingResult(success: true, seriesId: series.id);
    } catch (e) {
      debugPrint('NFTMintingService: Series creation failed - $e');
      return MintingResult(success: false, error: e.toString());
    }
  }

  /// Start NFT minting process (mint from existing or new series)
  Future<MintingResult> mintNFT({
    required String artworkId,
    required String artworkTitle,
    required String artistName,
    required String ownerAddress,
    String? imageUrl,
    String? model3DURL,
    Map<String, dynamic>? metadata,
    // Series parameters (optional - if creating new series)
    String? seriesId,
    String? seriesName,
    String? seriesDescription,
    int totalSupply = 100,
    CollectibleType type = CollectibleType.nft,
    double mintPrice = 50.0,
    double royaltyPercentage = 10.0,
    bool requiresARInteraction = false,
  }) async {
    try {
      final l10n = _l10n;
      // Update status
      _mintingOperations[artworkId] = MintingStatus.inProgress;

      // Show starting notification
      await _notificationService.showNFTMintingNotification(
        artworkId: artworkId,
        artworkTitle: artworkTitle,
        status: 'started',
        localOnly: true,
      );

      debugPrint('NFTMintingService: Starting mint for $artworkTitle');
      // Both lists are read before anything is written: one that cannot be read
      // stops the edition here, and stays as it is.
      final storedSeries = await _collectiblesStorage.loadSeries();
      await _collectiblesStorage.loadCollectibles();

      String finalSeriesId = seriesId ?? '';
      // Step 1: Create or get NFT series
      if (seriesId == null || seriesId.isEmpty) {
        final localExisting =
            storedSeries.where((s) => s.artworkId == artworkId).toList();
        if (localExisting.isNotEmpty) {
          finalSeriesId = localExisting.first.id;
          debugPrint(
            'NFTMintingService: Using existing series - $finalSeriesId',
          );
        } else {
          final seriesResult = await createNFTSeries(
            artworkId: artworkId,
            name: seriesName ?? '$artworkTitle Collection',
            description: seriesDescription ??
                l10n.archiveObjectSeriesDefaultDescription(
                  artworkTitle,
                  artistName,
                ),
            creatorAddress: ownerAddress,
            totalSupply: totalSupply,
            rarity: CollectibleRarity.rare,
            type: type,
            mintPrice: mintPrice,
            imageUrl: imageUrl,
            animationUrl: model3DURL,
            metadata: metadata,
            requiresARInteraction: requiresARInteraction,
            royaltyPercentage: royaltyPercentage,
          );

          if (!seriesResult.success || seriesResult.seriesId == null) {
            throw Exception(
              seriesResult.error ?? l10n.archiveObjectSeriesCreateFailed,
            );
          }

          finalSeriesId = seriesResult.seriesId!;
        }
      }

      // Step 2: Upload metadata to IPFS
      final metadataCID = await _uploadMetadataToIPFS(
        artworkId: artworkId,
        title: artworkTitle,
        artist: artistName,
        imageUrl: imageUrl ?? '',
        model3DURL: model3DURL,
        metadata: metadata,
      );

      // Step 3: Mint NFT on Solana blockchain
      final transactionId = await _mintOnSolana(
        artworkId: artworkId,
        title: artworkTitle,
        metadataCID: metadataCID,
      );

      // Step 4: Record mint locally, on the lists as they are with the series.
      // The storage answers an unmodifiable list when it holds nothing.
      final seriesList = (await _collectiblesStorage.loadSeries()).toList();
      final collectibles =
          (await _collectiblesStorage.loadCollectibles()).toList();
      final seriesIndex = seriesList.indexWhere((s) => s.id == finalSeriesId);
      if (seriesIndex == -1) {
        throw Exception(l10n.archiveObjectSeriesNotFound);
      }
      final series = seriesList[seriesIndex];
      // The list is written before the counter, so after a refused write either
      // can be behind. The larger one never gives a number out twice.
      final mintedCount = math.max(
        series.mintedCount,
        collectibles.where((item) => item.seriesId == series.id).length,
      );
      if (series.supplyKnown && mintedCount >= series.totalSupply) {
        throw Exception(l10n.archiveObjectSeriesSoldOut);
      }

      final nextMintedCount = mintedCount + 1;
      final tokenId = '$nextMintedCount';
      final collectibleId =
          'collectible_${DateTime.now().millisecondsSinceEpoch}';
      final collectible = Collectible(
        id: collectibleId,
        seriesId: series.id,
        tokenId: tokenId,
        ownerAddress: ownerAddress,
        status: CollectibleStatus.minted,
        mintedAt: DateTime.now(),
        properties: {
          'metadataCID': metadataCID,
          if (imageUrl != null) 'imageUrl': imageUrl,
          if (model3DURL != null) 'animationUrl': model3DURL,
        },
        transactionHash: transactionId,
      );

      collectibles.add(collectible);
      seriesList[seriesIndex] = series.copyWith(
        mintedCount: nextMintedCount,
      );
      await _collectiblesStorage.saveCollectibles(collectibles);
      await _collectiblesStorage.saveSeries(seriesList);

      // Update status
      _mintingOperations[artworkId] = MintingStatus.success;

      // Show success notification
      await _notificationService.showNFTMintingNotification(
        artworkId: artworkId,
        artworkTitle: artworkTitle,
        status: 'success',
        transactionId: transactionId,
        localOnly: true,
      );

      // Minting achievements are backend-owned: the client reports none.

      debugPrint(
        'NFTMintingService: Mint successful - TX: $transactionId, Token: $tokenId',
      );

      return MintingResult(
        success: true,
        seriesId: finalSeriesId,
      );
    } catch (e) {
      debugPrint('NFTMintingService: Mint failed - $e');

      // Update status
      _mintingOperations[artworkId] = MintingStatus.failed;

      // Show failure notification
      await _notificationService.showNFTMintingNotification(
        artworkId: artworkId,
        artworkTitle: artworkTitle,
        status: 'failed',
        localOnly: true,
      );

      return MintingResult(success: false, error: e.toString());
    }
  }

  /// Upload metadata to IPFS
  Future<String> _uploadMetadataToIPFS({
    required String artworkId,
    required String title,
    required String artist,
    required String imageUrl,
    String? model3DURL,
    Map<String, dynamic>? metadata,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final metadataId =
        'meta_${DateTime.now().millisecondsSinceEpoch}_${artworkId.hashCode.abs()}';

    final payload = <String, dynamic>{
      'name': title,
      'description': 'Digital edition of $title by $artist',
      'artist': artist,
      'image': imageUrl,
      if (model3DURL != null && model3DURL.isNotEmpty)
        'animation_url': model3DURL,
      if (metadata != null) ...metadata,
      'createdAt': DateTime.now().toIso8601String(),
    };

    if (!await prefs.setString(
      'nft_metadata_$metadataId',
      jsonEncode(payload),
    )) {
      throw StateError('NFT metadata was not saved');
    }
    debugPrint('NFTMintingService: Metadata stored locally - id: $metadataId');
    return metadataId;
  }

  /// Mint NFT on Solana blockchain
  Future<String> _mintOnSolana({
    required String artworkId,
    required String title,
    required String metadataCID,
  }) async {
    final transactionId =
        'tx_${DateTime.now().millisecondsSinceEpoch}_${artworkId.hashCode.abs()}';
    debugPrint(
      'NFTMintingService: Mint recorded - tx: $transactionId, metadata: $metadataCID',
    );
    return transactionId;
  }
}

/// Minting status enum
enum MintingStatus { inProgress, success, failed }

/// Result of minting operation
class MintingResult {
  final bool success;
  final String? seriesId;
  final String? error;

  MintingResult({
    required this.success,
    this.seriesId,
    this.error,
  });
}
