import 'secure_bytes.dart';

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

/// A new random UUID (version 4).
String randomUuid() {
  final bytes = secureRandomBytes(16);
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant (10xx)
  final hex = hexOf(bytes);
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}
