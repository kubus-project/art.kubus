import 'dart:convert';

/// FNV-1a on the public ID only. Split the multiplier to preserve the same
/// low 32 bits on JavaScript and native runtimes.
int familyPictureVariant(String? id) {
  if (id == null || id.isEmpty) return 1;
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(id)) {
    hash ^= byte;
    hash = ((hash << 24) + hash * 0x193).toUnsigned(32);
  }
  return hash % 3 + 1;
}
