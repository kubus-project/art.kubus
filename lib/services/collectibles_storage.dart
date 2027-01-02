import '../models/collectible.dart';
import 'json_list_storage.dart';

/// Local persistence for NFT series and collectibles.
///
/// This keeps marketplace/minting functional even when backend NFT endpoints
/// are disabled or unavailable. Backend sync can be layered on later.
class CollectiblesStorage {
  static final CollectiblesStorage _instance = CollectiblesStorage._internal();
  factory CollectiblesStorage() => _instance;
  CollectiblesStorage._internal();

  static const String _seriesKey = 'collectible_series_v1';
  static const String _collectiblesKey = 'collectibles_v1';

  Future<List<CollectibleSeries>> loadSeries() =>
      loadJsonList(_seriesKey, CollectibleSeries.fromJson, (e) => e.id);

  Future<List<Collectible>> loadCollectibles() =>
      loadJsonList(_collectiblesKey, Collectible.fromJson, (e) => e.id);

  Future<void> saveSeries(List<CollectibleSeries> series) =>
      saveJsonList(_seriesKey, series);

  Future<void> saveCollectibles(List<Collectible> collectibles) =>
      saveJsonList(_collectiblesKey, collectibles);
}
