import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../services/map_marker_service.dart';

/// The public detail projection can omit import evidence. Reuse an exact
/// artwork ID from the current map session without guessing by title or place.
String? localizedArtworkWorkCategory({
  required AppLocalizations l10n,
  required Artwork? artwork,
  ArtMarker? marker,
  Iterable<ArtMarker>? cachedMarkers,
}) {
  final category = artwork?.category.trim();
  final generic = ArtMarker.isGenericPublicArt(category);
  if (!generic &&
      category != null &&
      category.isNotEmpty &&
      category != 'General') {
    return category;
  }
  final metadata = artwork?.metadata;
  final id = (artwork?.id ?? marker?.artworkId)?.trim();
  if (ArtMarker.hasPublicWorkReview(metadata)) return l10n.commonArtwork;

  final media = <String?>{
    ArtMarker.classifyPublicWorkMedium(
      type: ArtMarkerType.artwork,
      category: category ?? '',
      subjectCategory: metadata?['subjectCategory']?.toString(),
      metadata: metadata,
    )
  };
  final evidence = [
    if (marker != null) marker,
    if (id != null && id.isNotEmpty)
      ...(cachedMarkers ?? MapMarkerService().cachedMarkers)
          .where((m) => m.artworkId?.trim() == id && !identical(m, marker)),
  ];
  for (final item in evidence) {
    if (item.type != ArtMarkerType.artwork &&
        item.type != ArtMarkerType.streetArt) {
      continue;
    }
    if (ArtMarker.hasPublicWorkReview(item.metadata)) return l10n.commonArtwork;
    media.add(item.publicWorkMedium);
  }
  media.remove(null);
  final fallback = media.remove('public_art') || generic;
  if (media.length > 1) return l10n.commonArtwork;
  return switch (media.firstOrNull) {
    'sculpture' => l10n.eventCreatorCategorySculpture,
    'painting' => l10n.markerWorkPainting,
    'mural' => l10n.markerWorkMural,
    _ => fallback ? l10n.commonArtwork : category,
  };
}
