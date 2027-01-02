class RecordValues {
  RecordValues._();

  static Map<String, dynamic>? mapOrNull(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  static List<Map<String, dynamic>> maps(Object? raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  static DateTime? date(Object? value, {required bool trim}) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final raw = value.toString();
    final normalized = trim ? raw.trim() : raw;
    if (normalized.isEmpty) return null;
    return DateTime.tryParse(normalized);
  }
}
