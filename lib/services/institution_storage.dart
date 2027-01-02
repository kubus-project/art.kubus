import 'package:flutter/foundation.dart';

import '../models/event.dart';
import '../models/institution.dart';
import 'json_list_storage.dart';

/// Local persistence for institutions and events.
///
/// This keeps the institution hub and search functional when backend
/// institution/event endpoints are disabled or unavailable.
class InstitutionStorage {
  static final InstitutionStorage _instance = InstitutionStorage._internal();
  factory InstitutionStorage() => _instance;
  InstitutionStorage._internal();

  static const String legacyInstitutionsKey = 'institutions_v1';
  static const String institutionsKey = 'institutions_v2';
  static const String legacyEventsKey = 'institution_events_v1';
  static const String eventsKey = 'institution_events_v2';

  Future<List<Institution>> loadInstitutions() =>
      _copy(institutionsKey, Institution.fromJson, (e) => e.id);

  Future<List<KubusEvent>> loadEvents() =>
      _copy(eventsKey, KubusEvent.fromJson, (e) => e.id);

  Future<void> saveInstitutions(List<Institution> institutions) =>
      _keep(institutionsKey, institutions);

  Future<void> saveEvents(List<KubusEvent> events) => _keep(eventsKey, events);

  // Copies of what the server holds: one that cannot be written is not missed,
  // one that cannot be read counts as none.
  Future<void> _keep(String key, List<Object> items) async {
    try {
      await saveJsonList(key, items);
    } catch (e) {
      debugPrint('InstitutionStorage: $e');
    }
  }

  Future<List<T>> _copy<T>(
    String key,
    T Function(Map<String, dynamic> json) fromJson,
    String Function(T item) idOf,
  ) async {
    try {
      return await loadJsonList(key, fromJson, idOf);
    } catch (e) {
      debugPrint('InstitutionStorage: $e');
      return <T>[];
    }
  }
}
