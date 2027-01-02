import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/services/collectibles_storage.dart';

/// Editions as the app keeps them on the device: written to its storage and
/// read from there by the provider.
extension StoredEditions on CollectiblesProvider {
  Future<CollectibleSeries> createNFTSeries({
    required String artworkId,
    required String name,
    required String description,
    required String creatorAddress,
    required int totalSupply,
    required CollectibleRarity rarity,
    required double mintPrice,
    String? imageUrl,
    bool requiresARInteraction = false,
  }) async {
    final storage = CollectiblesStorage();
    final stored = await storage.loadSeries();
    final series = CollectibleSeries(
      id: 'series_${artworkId}_${stored.length + 1}',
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
      createdAt: DateTime.now(),
      requiresARInteraction: requiresARInteraction,
    );
    await storage.saveSeries([...stored, series]);
    await initialize();
    return series;
  }

  Future<Collectible> mintCollectible({
    required String seriesId,
    required String ownerAddress,
    required String transactionHash,
    Map<String, dynamic> properties = const {},
  }) async {
    final storage = CollectiblesStorage();
    final storedSeries = await storage.loadSeries();
    final index = storedSeries.indexWhere((item) => item.id == seriesId);
    final series = storedSeries[index];
    final number = series.mintedCount + 1;
    final edition = Collectible(
      id: 'edition_${seriesId}_$number',
      seriesId: seriesId,
      tokenId: '$number',
      ownerAddress: ownerAddress,
      status: CollectibleStatus.minted,
      mintedAt: DateTime.now(),
      properties: {'artwork_id': series.artworkId, ...properties},
      transactionHash: transactionHash,
    );
    storedSeries[index] = series.copyWith(mintedCount: number);
    await storage.saveSeries(storedSeries);
    await storage
        .saveCollectibles([...await storage.loadCollectibles(), edition]);
    await initialize();
    return edition;
  }

  Future<void> purchaseCollectible({
    required String collectibleId,
    required String buyerAddress,
    required double salePrice,
    required String transactionHash,
  }) async {
    final storage = CollectiblesStorage();
    final stored = await storage.loadCollectibles();
    final index = stored.indexWhere((item) => item.id == collectibleId);
    stored[index] = stored[index].copyWith(
      ownerAddress: buyerAddress,
      status: CollectibleStatus.sold,
      transactionHash: transactionHash,
      lastSalePrice: salePrice,
      lastSaleAt: DateTime.now(),
    );
    await storage.saveCollectibles(stored);
    await initialize();
  }
}
