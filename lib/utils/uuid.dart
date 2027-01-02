final RegExp _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final RegExp _rfcUuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// Whether [value] has the shape of a UUID, of any version.
bool looksLikeUuid(String value) => _uuid.hasMatch(value);

/// Whether [value] is a UUID of version 1 to 5 with the RFC 4122 variant.
bool looksLikeRfcUuid(String value) => _rfcUuid.hasMatch(value);
