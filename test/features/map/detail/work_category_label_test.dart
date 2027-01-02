import 'package:art_kubus/features/map/detail/work_category_label.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Artwork _artwork({required String category, Map<String, dynamic>? metadata}) =>
    Artwork(
      id: 'public-bust',
      title: 'Jakob-Reumann-Denkmal',
      artist: 'Franz Seifert',
      description: '',
      position: const LatLng(48.2099, 16.3713),
      rewards: 0,
      createdAt: DateTime.utc(2026),
      category: category,
      metadata: metadata,
    );

const _verifiedBust = <String, dynamic>{
  'source': 'wikidata',
  'sourceId': 'Q88548320',
  'wikidataId': 'Q88548320',
  'sourceUrl': 'https://www.wikidata.org/wiki/Q88548320',
  'ingestionRunId': 'test-import',
  'sourceCategory': 'public_art',
};

void main() {
  test('authored category labels start with a capital letter in both locales',
      () {
    final en = lookupAppLocalizations(const Locale('en'));
    final sl = lookupAppLocalizations(const Locale('sl'));

    expect(mapCategoryLabel(en, 'mosaic'), 'Mosaic');
    expect(mapCategoryLabel(en, 'gallery'), 'Gallery');
    expect(mapCategoryLabel(sl, 'mosaic'), sl.markerWorkMosaic);
    expect(mapCategoryLabel(sl, 'gallery'), sl.institutionDetailKindGallery);
  });

  test('a place shows the word for its kind, never the code', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final sl = lookupAppLocalizations(const Locale('sl'));
    ArtMarker of(ArtMarkerType type, [String? category]) => ArtMarker(
          id: 'm',
          name: 'Galerija Jakopič',
          description: '',
          position: const LatLng(46, 14.5),
          type: type,
          createdAt: DateTime.utc(2026),
          createdBy: 'fixture',
          metadata: {if (category != null) 'subjectCategory': category},
        );
    final place = of(ArtMarkerType.institution);

    for (final (code, english, slovene) in const [
      ('museum', 'Museum', 'Muzej'),
      ('gallery', 'Gallery', 'Galerija'),
      ('arts_centre', 'Arts centre', 'Umetniški center'),
      ('exhibition_space', 'Exhibition space', 'Razstavni prostor'),
      ('cultural_centre', 'Cultural centre', 'Kulturni center'),
      ('artist_run_space', 'Artist-run space', 'Neodvisni umetniški prostor'),
      ('foundation', 'Foundation', 'Fundacija'),
      ('archive', 'Archive', 'Arhiv'),
      ('library', 'Library', 'Knjižnica'),
      ('other', 'Other venue', 'Drug prostor'),
      ('Institution', 'Institution', 'Institucija'),
    ]) {
      expect(markerCategoryLabel(en, place, code), english);
      expect(markerCategoryLabel(sl, place, code), slovene);
    }
    // A code of a later server is another venue; words somebody wrote stay.
    final later = of(ArtMarkerType.institution, 'embassy');
    expect(markerCategoryLabel(en, later, 'embassy'), 'Other venue');
    expect(markerCategoryLabel(sl, later, 'embassy'), 'Drug prostor');
    final written = of(ArtMarkerType.institution, 'Kulturni dom');
    expect(markerCategoryLabel(en, written, 'Kulturni dom'), 'Kulturni dom');
    // A work's category stays what its maker wrote.
    expect(markerCategoryLabel(sl, of(ArtMarkerType.artwork), 'archive'),
        'Archive');
  });

  final en = lookupAppLocalizations(const Locale('en'));
  final sl = lookupAppLocalizations(const Locale('sl'));

  test(
      'direct OSM and classified Wikidata sculptures have one display category',
      () {
    for (final (source, raw) in [
      (
        {
          'source': 'OpenStreetMap',
          'sourceId': 'node/6297781799',
          'sourceCategory': 'sculpture',
          'ingestionRunId': 'fixture',
        },
        'sculpture'
      ),
      (
        {
          ..._verifiedBust,
          'sourceId': 'Q23465862',
          'wikidataId': 'Q23465862',
          'sourceUrl': 'https://www.wikidata.org/wiki/Q23465862'
        },
        'public_art'
      )
    ]) {
      final work = _artwork(category: raw);
      final marker = ArtMarker(
        id: 'legacy',
        name: work.title,
        artworkId: work.id,
        description: '',
        type: ArtMarkerType.streetArt,
        category: 'Street Art',
        position: work.position,
        createdBy: 'fixture',
        createdAt: DateTime.utc(2026),
        metadata: {
          ...source,
          'subjectCategory': 'Street Art',
          'subjectType': 'streetArt'
        },
      );
      final resolved =
          resolveWorkCategory(l10n: en, artwork: work, marker: marker);
      expect(resolved.label, 'Sculpture');
      expect(
          localizedArtworkWorkCategory(
              l10n: sl, artwork: work, cachedMarkers: [marker]),
          sl.eventCreatorCategorySculpture);
      expect(
          artworkDetailTags(
              ['public art', raw, 'street art', 'bronze'], resolved),
          ['bronze']);
      expect(MarkerModel.forMarker(marker).key, 'artwork-sculpture-1');
      expect(marker.type, ArtMarkerType.streetArt,
          reason: 'Source and claim rights are unchanged');
    }
  });

  test('verified public work medium is localized from artwork metadata', () {
    final work = _artwork(category: 'public_art', metadata: _verifiedBust);

    expect(localizedArtworkWorkCategory(l10n: en, artwork: work),
        en.eventCreatorCategorySculpture);
    expect(localizedArtworkWorkCategory(l10n: sl, artwork: work),
        sl.eventCreatorCategorySculpture);
  });

  test('known category keys localize without rewriting authored categories',
      () {
    for (final (raw, expected) in [
      ('installation', sl.eventCreatorCategoryInstallation),
      ('Street Art', sl.mapMarkerTypeStreetArt),
      ('street_art', sl.mapMarkerTypeStreetArt),
      ('Photography', sl.eventCreatorCategoryPhotography),
      ('Painting', sl.markerWorkPainting),
      ('Mural', sl.markerWorkMural),
      ('Installation_photo', 'Installation_photo'),
    ]) {
      expect(
          localizedArtworkWorkCategory(
              l10n: sl, artwork: _artwork(category: raw)),
          expected,
          reason: raw);
    }
  });

  test('an artist supplied category remains authoritative', () {
    final work = _artwork(category: 'Bronze relief', metadata: _verifiedBust);

    expect(
        localizedArtworkWorkCategory(l10n: en, artwork: work), 'Bronze relief');
  });

  test('verified marker medium outranks a marker-only generic category', () {
    final work = _artwork(category: 'General');
    final marker = ArtMarker(
      id: 'public-bust-marker',
      name: work.title,
      description: '',
      type: ArtMarkerType.streetArt,
      category: 'Street Art',
      position: work.position,
      createdBy: 'test',
      createdAt: DateTime.utc(2026),
      metadata: _verifiedBust,
    );

    expect(
        localizedArtworkWorkCategory(l10n: en, artwork: work, marker: marker),
        en.eventCreatorCategorySculpture);
  });

  test('cached marker evidence matches by artwork ID, never by title', () {
    final work = _artwork(category: 'public_art');
    final unrelated = ArtMarker(
      id: 'unrelated',
      name: work.title,
      description: '',
      type: ArtMarkerType.streetArt,
      position: work.position,
      createdBy: 'test',
      createdAt: DateTime.utc(2026),
      metadata: _verifiedBust,
    );
    final matched = unrelated.copyWith(
      id: 'matched',
      artworkId: work.id,
    );

    String? label(List<ArtMarker> markers) => localizedArtworkWorkCategory(
        l10n: en, artwork: work, cachedMarkers: markers);
    final generic =
        matched.copyWith(metadata: {'sourceCategory': 'public_art'});
    final mural = matched.copyWith(metadata: {
      ..._verifiedBust,
      'sourceId': 'Q15150145',
      'wikidataId': 'Q15150145',
      'sourceUrl': 'https://www.wikidata.org/wiki/Q15150145',
    });
    expect(label([unrelated]), en.commonArtwork);
    expect(
        label([unrelated, generic, matched]), en.eventCreatorCategorySculpture);
    expect(label([matched, generic]), en.eventCreatorCategorySculpture);
    expect(label([matched, mural]), en.commonArtwork);
    expect(label([mural, matched]), en.commonArtwork);
    expect(
        localizedArtworkWorkCategory(
            l10n: en, artwork: work, marker: matched, cachedMarkers: [mural]),
        en.commonArtwork);
    final held = _artwork(category: 'public_art', metadata: {
      ..._verifiedBust,
      'curatorialRelevance': 'under-review',
    });
    expect(
        localizedArtworkWorkCategory(l10n: en, artwork: held, marker: matched),
        en.commonArtwork);
    expect(
        localizedArtworkWorkCategory(
            l10n: en,
            artwork: _artwork(category: 'public_art', metadata: _verifiedBust),
            marker: matched.copyWith(metadata: {})),
        en.eventCreatorCategorySculpture);
    expect(
        localizedArtworkWorkCategory(
            l10n: en,
            artwork: null,
            marker: matched.copyWith(
                type: ArtMarkerType.event, category: 'opening')),
        isNull);
  });

  test('generic public art without verified medium stays generic', () {
    final work = _artwork(category: 'public_art');

    expect(localizedArtworkWorkCategory(l10n: en, artwork: work),
        en.commonArtwork);
  });

  test('only verified imports shed the obsolete generic display tags', () {
    const tags = ['public art', 'public_art', 'street art', 'bronze', 'Vienna'];
    List<String> visible(Artwork work) => artworkDetailTags(tags,
        resolveWorkCategory(l10n: en, artwork: work, cachedMarkers: const []));
    expect(visible(_artwork(category: 'public_art', metadata: _verifiedBust)),
        ['bronze', 'Vienna']);
    // One tag in two spellings is written once, without the underscore.
    const once = ['public art', 'street art', 'bronze', 'Vienna'];
    expect(visible(_artwork(category: 'public_art')), once);
    expect(
        visible(_artwork(category: 'Painting', metadata: _verifiedBust)), once);
  });
}
