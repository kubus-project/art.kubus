import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/institution.dart';
import '../../../services/map_marker_service.dart';
import '../../../utils/institution_kind_label.dart';

/// The short word for a kind where a line is narrow: the marker card's kind
/// line and the facts of a detail panel.
String shortMapKind(AppLocalizations l10n, String label) {
  if (label == l10n.markerWorkMural) return l10n.mapCardKindMural;
  if (label == l10n.gallerySectionPublicArt) return l10n.mapCardKindPublicArt;
  if (label == l10n.mapMarkerTypeStreetArt) return l10n.mapCardKindStreetArt;
  return label;
}

typedef WorkCategory = ({String? label, bool verifiedImport, String? medium});

final RegExp _code = RegExp(r'^[a-z0-9_-]+$');

/// The category of a map record in the reader's words. A place carries the
/// server's code of its kind ("arts_centre"), never a text for people; a code
/// this version does not know is another venue. Words somebody wrote stay.
String markerCategoryLabel(
    AppLocalizations l10n, ArtMarker marker, String raw) {
  if (marker.type == ArtMarkerType.institution) {
    final label = raw.trim();
    if (label.toLowerCase() == 'institution') return l10n.commonInstitution;
    final kind = InstitutionKind.ofCode(label) ??
        (label == marker.subjectCategory?.trim() && _code.hasMatch(label)
            ? InstitutionKind.other
            : null);
    if (kind != null) return institutionKindLabel(l10n, kind);
  }
  return mapCategoryLabel(l10n, raw);
}

/// Localize known category keys only. Unrecognized labels are authored text.
String mapCategoryLabel(AppLocalizations l10n, String raw) {
  final label = raw.trim();
  final normalized = label.toLowerCase().replaceAll('_', ' ');
  final localized = switch (normalized) {
    'artwork' => l10n.commonArtwork,
    'mosaic' => l10n.markerWorkMosaic,
    'gallery' => l10n.institutionDetailKindGallery,
    'public art' => l10n.gallerySectionPublicArt,
    'street art' || 'streetart' || 'street-art' => l10n.mapMarkerTypeStreetArt,
    'sculpture' => l10n.eventCreatorCategorySculpture,
    'installation' => l10n.eventCreatorCategoryInstallation,
    'photography' => l10n.eventCreatorCategoryPhotography,
    'painting' => l10n.markerWorkPainting,
    'mural' => l10n.markerWorkMural,
    _ => null,
  };
  if (localized != null) return localized;
  if (label.isEmpty) return label;
  final runes = label.runes.toList(growable: false);
  return '${String.fromCharCode(runes.first).toUpperCase()}${String.fromCharCodes(runes.skip(1))}';
}

String? localizedArtworkWorkCategory({
  required AppLocalizations l10n,
  required Artwork? artwork,
  ArtMarker? marker,
  Iterable<ArtMarker>? cachedMarkers,
}) =>
    resolveWorkCategory(
      l10n: l10n,
      artwork: artwork,
      marker: marker,
      cachedMarkers: cachedMarkers,
    ).label;

/// Generic importer tags used to determine the map symbol. Preserve source
/// data and authored tags, but don't repeat obsolete categories under the work.
///
/// "public_art" and "Public Art" are one tag, shown once (R24a).
List<String> artworkDetailTags(List<String> tags, WorkCategory category) {
  final seen = <String>{};
  final each = [
    for (final tag in tags)
      if (tag
              .trim()
              .replaceFirst(RegExp(r'^#+'), '')
              .replaceAll(RegExp(r'[\s_]+'), ' ')
          case final words
          when words.isNotEmpty && seen.add(words.toLowerCase()))
        words,
  ];
  if (!category.verifiedImport) return each;
  return each
      .where((tag) =>
          !ArtMarker.isGenericPublicArt(tag) &&
          tag.trim().toLowerCase() != 'street art' &&
          !(category.medium == 'sculpture' &&
              ArtMarker.isSculptureCategory(tag)))
      .toList(growable: false);
}

/// The public detail projection can omit import evidence. Reuse an exact
/// artwork ID from the current map session without guessing by title or place.
WorkCategory resolveWorkCategory({
  required AppLocalizations l10n,
  required Artwork? artwork,
  ArtMarker? marker,
  Iterable<ArtMarker>? cachedMarkers,
}) {
  final category = artwork?.category.trim();
  final generic = ArtMarker.isGenericPublicArt(category);
  final sculpture = ArtMarker.isSculptureCategory(category);
  if (!generic &&
      !sculpture &&
      category != null &&
      category.isNotEmpty &&
      category != 'General') {
    return (
      label: mapCategoryLabel(l10n, category),
      verifiedImport: false,
      medium: null
    );
  }
  final metadata = artwork?.metadata;
  final id = (artwork?.id ?? marker?.artworkId)?.trim();
  final unclassified =
      (label: l10n.commonArtwork, verifiedImport: false, medium: null);
  if (ArtMarker.hasPublicWorkReview(metadata)) return unclassified;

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
    if (ArtMarker.hasPublicWorkReview(item.metadata)) return unclassified;
    media.add(item.publicWorkMedium);
  }
  media.remove(null);
  final fallback = media.remove('public_art') || generic;
  if (sculpture && !media.contains('sculpture')) {
    return (
      label: l10n.eventCreatorCategorySculpture,
      verifiedImport: false,
      medium: 'sculpture'
    );
  }
  if (media.length > 1) return unclassified;
  final label = switch (media.firstOrNull) {
    'sculpture' => l10n.eventCreatorCategorySculpture,
    'painting' => l10n.markerWorkPainting,
    'mural' => l10n.markerWorkMural,
    _ => fallback ? l10n.commonArtwork : category,
  };
  return (
    label: label,
    verifiedImport: (generic || sculpture) && media.length == 1,
    medium: media.firstOrNull
  );
}
