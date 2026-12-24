/// Shared icon ID generation for MapLibre `addImage(...)` marker assets.
class MapMarkerIconIds {
  const MapMarkerIconIds._();

  /// Suffix that distinguishes a badge drawn with programme flags (see
  /// `public_programme_flags.dart`) from the plain one. Empty for no flags, so
  /// every id of an unflagged marker is what it always was; otherwise
  /// `_fl<key>`, so a venue that gains or loses programme gets a different id
  /// and MapLibre can never keep showing the old image.
  static String _flagSuffix(String flagKey) =>
      flagKey.isEmpty ? '' : '_fl$flagKey';

  static String markerBase({
    required String typeName,
    required String tierName,
    required bool isDark,
    bool promoted = false,
    String flagKey = '',
    bool streetSize = false,
  }) {
    return 'mk_${typeName}_${tierName}_${isDark ? 'd' : 'l'}_${promoted ? 'pro' : 'std'}${streetSize ? '_street' : ''}${_flagSuffix(flagKey)}';
  }

  static String markerSelected({
    required String typeName,
    required String tierName,
    required bool isDark,
    bool promoted = false,
    String flagKey = '',
    bool streetSize = false,
  }) {
    return 'mk_${typeName}_${tierName}_sel_${isDark ? 'd' : 'l'}_${promoted ? 'pro' : 'std'}${streetSize ? '_street' : ''}${_flagSuffix(flagKey)}';
  }

  /// Visual renderer version for combined cluster badges.
  ///
  /// Bumping this invalidates every cached cluster icon id so MapLibre cannot
  /// reuse a stale image (e.g. the old generic count circle) after the cluster
  /// renderer changes. Bump whenever [renderClusterPng]'s visual output changes.
  static const String clusterRendererVersion = 'v6';

  /// Cluster icon id.
  ///
  /// [categorySignature] encodes the dominant marker categories contained in
  /// the cluster (e.g. `artwork-streetArt-event`) so that mixed clusters with
  /// a different category composition get their own cached combined badge.
  ///
  /// The [clusterRendererVersion] prefix guarantees that when the cluster
  /// renderer changes shape (e.g. from generic circles to category-shaped
  /// badges with glyphs) the previously generated images are not reused.
  static String cluster({
    required String categorySignature,
    required String label,
    required bool isDark,
  }) {
    final sig = categorySignature.isEmpty ? 'mixed' : categorySignature;
    return 'cl_${clusterRendererVersion}_${sig}_${label}_${isDark ? 'd' : 'l'}';
  }

  /// Icon id for a marker whose artwork cover is drawn inside the canonical
  /// badge. The URL hash makes a replaced cover a different image, so MapLibre
  /// can never keep showing a stale one.
  static String markerCover({
    required String markerId,
    required int coverHash,
    required bool isDark,
    required bool selected,
    String flagKey = '',
  }) {
    return 'mc_${markerId}_${coverHash.toRadixString(36)}'
        '_${selected ? 'sel_' : ''}${isDark ? 'd' : 'l'}${_flagSuffix(flagKey)}';
  }

  /// True for ids produced by [markerCover].
  static bool isCover(String iconId) => iconId.startsWith('mc_');
}
