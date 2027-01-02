import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/institution.dart';

/// Local persistence for institutions and events.
///
/// This keeps the institution hub and AR subject picker functional when
/// backend institution/event endpoints are disabled or unavailable.
class InstitutionStorage {
  static final InstitutionStorage _instance = InstitutionStorage._internal();
  factory InstitutionStorage() => _instance;
  InstitutionStorage._internal();

  static const String legacyInstitutionsKey = 'institutions_v1';
  static const String institutionsKey = 'institutions_v2';
  static const String _eventsKey = 'institution_events_v1';

  Future<List<Institution>> loadInstitutions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(institutionsKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Institution.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('InstitutionStorage.loadInstitutions failed: $e');
      return const [];
    }
  }

  Future<List<Event>> loadEvents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_eventsKey);
      if (raw == null || raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Event.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('InstitutionStorage.loadEvents failed: $e');
      return const [];
    }
  }

  Future<void> saveInstitutions(List<Institution> institutions) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(institutions.map((e) => e.toJson()).toList());
    await prefs.setString(institutionsKey, payload);
  }

  Future<void> saveEvents(List<Event> events) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(events.map((e) => e.toJson()).toList());
    await prefs.setString(_eventsKey, payload);
  }
}
