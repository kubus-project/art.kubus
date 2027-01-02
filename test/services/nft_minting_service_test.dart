import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/services/collectibles_storage.dart';
import 'package:art_kubus/services/nft_minting_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = CollectiblesStorage();

  Future<void> expectFirstMint(String artworkId) async {
    final result = await NFTMintingService().mintNFT(
      artworkId: artworkId,
      artworkTitle: 'Title',
      artistName: 'Artist',
      ownerAddress: 'owner',
    );
    expect(result.success, isTrue, reason: result.error);
    final series = (await storage.loadSeries())
        .singleWhere((s) => s.artworkId == artworkId);
    expect(series.id, result.seriesId);
    expect(series.mintedCount, 1);
    expect((await storage.loadCollectibles()).single.seriesId, series.id);
  }

  test('the first mint on an empty device makes the series and the copy',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await expectFirstMint('artwork-1');
  });

  test('a first mint keeps the series of other artworks', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await storage.saveSeries(<CollectibleSeries>[
      CollectibleSeries(
        id: 'series-other',
        name: 'Other',
        description: '',
        artworkId: 'artwork-other',
        creatorAddress: 'owner',
        totalSupply: 1,
        mintedCount: 0,
        rarity: CollectibleRarity.rare,
        type: CollectibleType.nft,
        mintPrice: 1,
        createdAt: DateTime(2026),
        isActive: true,
        requiresARInteraction: false,
        royaltyPercentage: 10,
        metadata: const <String, dynamic>{},
      ),
    ]);
    await expectFirstMint('artwork-1');
    expect((await storage.loadSeries()).map((s) => s.id),
        contains('series-other'));
  });
}
