import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/collectible.dart';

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

  Future<List<CollectibleSeries>> loadSeries() async {
    final raw = (await SharedPreferences.getInstance()).getString(_seriesKey);
    if (raw == null) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Stored series is not a list');
    }
    return decoded.map((entry) {
      if (entry is! Map) {
        throw const FormatException('Stored series entry is invalid');
      }
      final series =
          CollectibleSeries.fromJson(Map<String, dynamic>.from(entry));
      if (series.id.isEmpty) {
        throw const FormatException('Stored series entry has no id');
      }
      return series;
    }).toList();
  }

  Future<List<Collectible>> loadCollectibles() async {
    final raw =
        (await SharedPreferences.getInstance()).getString(_collectiblesKey);
    if (raw == null) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Stored collectibles are not a list');
    }
    return decoded.map((entry) {
      if (entry is! Map) {
        throw const FormatException('Stored collectible entry is invalid');
      }
      final collectible =
          Collectible.fromJson(Map<String, dynamic>.from(entry));
      if (collectible.id.isEmpty) {
        throw const FormatException('Stored collectible entry has no id');
      }
      return collectible;
    }).toList();
  }

  Future<void> saveSeries(List<CollectibleSeries> series) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(series.map((e) => e.toJson()).toList());
    if (!await prefs.setString(_seriesKey, payload)) {
      throw StateError('Series were not saved');
    }
  }

  Future<void> saveCollectibles(List<Collectible> collectibles) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(collectibles.map((e) => e.toJson()).toList());
    if (!await prefs.setString(_collectiblesKey, payload)) {
      throw StateError('Collectibles were not saved');
    }
  }
}
