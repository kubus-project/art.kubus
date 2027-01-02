import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The list stored under [key]; empty when nothing is stored. Throws when what
/// is stored cannot be read, so that no save writes over it unseen.
Future<List<T>> loadJsonList<T>(
  String key,
  T Function(Map<String, dynamic> json) fromJson,
  String Function(T item) idOf,
) async {
  final raw = (await SharedPreferences.getInstance()).getString(key);
  if (raw == null) return <T>[];
  final decoded = jsonDecode(raw);
  if (decoded is! List) throw FormatException('$key is not a list');
  return decoded.map((entry) {
    if (entry is! Map) throw FormatException('$key has an invalid entry');
    final item = fromJson(Map<String, dynamic>.from(entry));
    if (idOf(item).isEmpty) {
      throw FormatException('$key has an entry without an id');
    }
    return item;
  }).toList();
}

/// Throws when the device refuses it. [jsonEncode] asks every item for its
/// `toJson`.
Future<void> saveJsonList(String key, List<Object> items) async {
  final prefs = await SharedPreferences.getInstance();
  if (!await prefs.setString(key, jsonEncode(items))) {
    throw StateError('$key was not saved');
  }
}
