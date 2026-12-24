/// A UI placement/marker id is never an artwork id for social actions.
class ArArtworkIdentity {
  const ArArtworkIdentity._();

  static String? idFor(Map<String, dynamic> artwork) {
    final artworkId = artwork['artworkId']?.toString().trim();
    return artworkId == null || artworkId.isEmpty ? null : artworkId;
  }

  /// What a scanned code says about the work it belongs to. Its generic `id`
  /// may be a marker, so only a named artwork id is kept.
  static Map<String, dynamic> scanned(Map<String, dynamic> code) {
    final artworkId = idFor(code);
    return <String, dynamic>{if (artworkId != null) 'artworkId': artworkId};
  }
}
