import 'dart:convert';

/// [value] with the keys of every map in order, so that equal content is
/// written, and signed, the same way.
Object? stableJson(Object? value) {
  if (value is Map) {
    final entries = <String, Object?>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
    return <String, dynamic>{
      for (final key in entries.keys.toList()..sort())
        key: stableJson(entries[key]),
    };
  }
  if (value is List) return value.map(stableJson).toList(growable: false);
  return value;
}

String stableJsonEncode(Object? value) => jsonEncode(stableJson(value));
