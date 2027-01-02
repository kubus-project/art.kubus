import 'dart:convert';

import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/services/collectibles_storage.dart';
import 'package:art_kubus/services/nft_minting_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _RefuseWriteAt extends InMemorySharedPreferencesStore {
  _RefuseWriteAt(this.refuseAt) : super.empty();

  final int refuseAt;
  int writes = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    if (key == 'flutter.collectible_series_v1' ||
        key == 'flutter.collectibles_v1' ||
        key.startsWith('flutter.nft_metadata_')) {
      writes++;
      if (writes == refuseAt) return Future<bool>.value(false);
    }
    return super.setValue(valueType, key, value);
  }
}

CollectibleSeries _series() => CollectibleSeries(
      id: 'series-existing',
      name: 'Existing',
      description: '',
      artworkId: 'artwork-1',
      creatorAddress: 'owner',
      totalSupply: 10,
      mintedCount: 0,
      rarity: CollectibleRarity.rare,
      type: CollectibleType.nft,
      mintPrice: 1,
      createdAt: DateTime(2026),
      isActive: true,
      requiresARInteraction: false,
      royaltyPercentage: 10,
      metadata: const <String, dynamic>{},
    );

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

  test('an unreadable series or collectible list is left untouched', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': '[{}]',
      'collectibles_v1': '[]',
    });
    var prefs = await SharedPreferences.getInstance();
    var seriesBefore = prefs.getString('collectible_series_v1');
    var collectiblesBefore = prefs.getString('collectibles_v1');

    var result = await NFTMintingService().mintNFT(
      artworkId: 'artwork-1',
      artworkTitle: 'Title',
      artistName: 'Artist',
      ownerAddress: 'owner',
    );

    expect(result.success, isFalse);
    expect(prefs.getString('collectible_series_v1'), seriesBefore);
    expect(prefs.getString('collectibles_v1'), collectiblesBefore);

    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': jsonEncode(<Map<String, dynamic>>[
        _series().toJson(),
      ]),
      'collectibles_v1': '[{}]',
    });
    prefs = await SharedPreferences.getInstance();
    seriesBefore = prefs.getString('collectible_series_v1');
    collectiblesBefore = prefs.getString('collectibles_v1');

    result = await NFTMintingService().mintNFT(
      artworkId: 'artwork-1',
      artworkTitle: 'Title',
      artistName: 'Artist',
      ownerAddress: 'owner',
    );

    expect(result.success, isFalse);
    expect(prefs.getString('collectible_series_v1'), seriesBefore);
    expect(prefs.getString('collectibles_v1'), collectiblesBefore);
  });

  test('an edition the series counted but the list lost keeps its number',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'collectible_series_v1': jsonEncode(<Map<String, dynamic>>[
        _series().copyWith(mintedCount: 3).toJson(),
      ]),
    });

    final result = await NFTMintingService().mintNFT(
      artworkId: 'artwork-1',
      artworkTitle: 'Title',
      artistName: 'Artist',
      ownerAddress: 'owner',
    );

    expect(result.success, isTrue, reason: result.error);
    expect((await storage.loadCollectibles()).single.tokenId, '4');
    expect((await storage.loadSeries()).single.mintedCount, 4);
  });

  for (final refuseAt in <int>[1, 2, 3, 4]) {
    test('a refused edition write $refuseAt fails and retries without a gap',
        () async {
      final store = _RefuseWriteAt(refuseAt);
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();
      var prefs = await SharedPreferences.getInstance();

      final first = await NFTMintingService().mintNFT(
        artworkId: 'artwork-1',
        artworkTitle: 'Title',
        artistName: 'Artist',
        ownerAddress: 'owner',
      );
      expect(first.success, isFalse);
      SharedPreferences.resetStatic();
      prefs = await SharedPreferences.getInstance();

      final retry = await NFTMintingService().mintNFT(
        artworkId: 'artwork-1',
        artworkTitle: 'Title',
        artistName: 'Artist',
        ownerAddress: 'owner',
      );
      expect(retry.success, isTrue, reason: retry.error);

      final series = (await storage.loadSeries())
          .singleWhere((item) => item.artworkId == 'artwork-1');
      final editions = (await storage.loadCollectibles())
          .where((item) => item.seriesId == series.id)
          .toList();
      expect(series.mintedCount, editions.length);
      expect(
        editions.map((item) => item.tokenId).toList()..sort(),
        refuseAt == 4 ? <String>['1', '2'] : <String>['1'],
      );
      expect(prefs.getString('collectibles_v1'), isNotNull);
    });
  }
}
