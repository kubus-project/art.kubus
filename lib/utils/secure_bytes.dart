import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// [length] bytes from the platform's secure source.
Uint8List secureRandomBytes(int length) {
  final source = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(length, (_) => source.nextInt(256)),
  );
}

/// The same bytes as lower-case hexadecimal, two digits a byte.
String secureRandomHex(int length) => hexOf(secureRandomBytes(length));

String hexOf(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

/// base64url without the padding.
String encodeBase64Url(List<int> bytes) =>
    base64UrlEncode(bytes).replaceAll('=', '');

/// Reads base64url with or without padding; throws a [FormatException].
Uint8List decodeBase64Url(String value) =>
    Uint8List.fromList(base64Url.decode(base64Url.normalize(value)));

/// What a session token says about itself, null when it cannot be read.
/// Nothing is verified here: only the server decides what a token is worth.
Map<String, dynamic>? tokenPayload(String token) {
  final parts = token.trim().split('.');
  if (parts.length < 2) return null;
  try {
    final payload = jsonDecode(utf8.decode(decodeBase64Url(parts[1])));
    return payload is Map<String, dynamic> ? payload : null;
  } catch (_) {
    return null;
  }
}
