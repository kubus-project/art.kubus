import 'dart:typed_data';

/// Compares without an early exit on the first differing byte, so that the
/// time taken does not tell how much of a secret matched.
bool constantTimeEquals(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}
