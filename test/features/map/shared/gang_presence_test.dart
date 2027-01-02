import 'package:art_kubus/features/map/shared/gang_presence.dart';
import 'package:art_kubus/features/map/shared/gang_tip_dismissal_store.dart';
import 'package:art_kubus/features/map/shared/marker_overlay_card_metrics.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'dart:ui';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('gang presence', () {
    test(
        'the share table gives seven Billy, six Rolli, three pairs, one each rare slot',
        () {
      final slots = <List<GangAnimal>>[
        for (var index = 0; index < 20; index++) gangAnimalsForShareSlot(index),
      ];

      expect(
          slots.where((animals) =>
              animals.length == 1 && animals.single == GangAnimal.billy),
          hasLength(7));
      expect(
          slots.where((animals) =>
              animals.length == 1 && animals.single == GangAnimal.rolli),
          hasLength(6));
      expect(slots.where((animals) => animals.length == 2), hasLength(3));
      expect(slots.skip(16), everyElement(isEmpty));
    });

    test('a venue and local date resolve to the same visit on every pass', () {
      final first = gangAnimalsForVenue(
        venueName: 'Galerija',
        venueId: 'venue-museum-1',
        localDay: DateTime(2026, 12, 25),
        recordedKind: 'museum',
        markerModelKey: 'museum-1',
      );
      final second = gangAnimalsForVenue(
        venueName: 'Galerija',
        venueId: 'venue-museum-1',
        localDay: DateTime(2026, 12, 25, 23, 59),
        recordedKind: 'museum',
        markerModelKey: 'museum-1',
      );

      expect(first, isNotEmpty);
      expect(second, first);
    });

    test('memorials and places of worship never get an animal by name', () {
      for (final name in <String>[
        'Judovski kulturni center',
        'Museo della Risiera di San Sabba',
        'Taborišče Ljubelj',
        'Stari pisker, zapor',
        'Diözesanmuseum',
        'Zsinagóga Galéria',
        'Memorijalna zbirka',
        'Kunst in der Kirche St. Andrä',
        'Vojni muzej',
      ]) {
        expect(gangVenueNameIsGrave(name), isTrue, reason: name);
      }
      for (final name in <String>[
        'Moderna galerija',
        'Mestni muzej Ljubljana',
        'Galerie nächst St. Stephan',
        'Narodni muzej Slovenije - Muzejska',
        'Galerija Božidar Jakac',
        'Plečnikova hiša',
        'Palazzo Diedo',
        'Kunsthaus Graz',
        'Museum der Moderne, Rupertinum',
        'Galerija Klovićevi dvori',
        'Muzej moderne i suvremene umjetnosti',
        'Chiostro del Bramante',
      ]) {
        expect(gangVenueNameIsGrave(name), isFalse, reason: name);
      }
    });

    test('sensitive recorded kinds and named exclusions never get an animal',
        () {
      expect(gangVenueKindMayCarry('museum'), isTrue);
      expect(gangVenueKindMayCarry('gallery'), isTrue);
      expect(gangVenueKindMayCarry('arts_centre'), isTrue);
      expect(gangVenueKindMayCarry('memorial'), isFalse);
      expect(gangVenueKindMayCarry('place_of_worship'), isFalse);
      expect(gangVenueKindMayCarry('cultural_centre'), isFalse);
      expect(
        gangExcludedVenueReasons,
        isNotEmpty,
        reason:
            'S5 requires a person-checked venue ID and reason per exclusion',
      );

      for (final kind in <String>[
        'memorial',
        'place_of_worship',
        'worship',
        'artwork_about_tragedy',
      ]) {
        expect(
          gangAnimalsForVenue(
            venueName: 'Galerija',
            venueId: 'sensitive-$kind',
            localDay: DateTime(2026, 12, 25),
            recordedKind: kind,
            markerModelKey: 'museum-1',
          ),
          isEmpty,
          reason: '$kind is not an eligible recorded venue kind',
        );
      }

      for (final entry in gangExcludedVenueReasons.entries) {
        expect(entry.key.trim(), isNotEmpty);
        expect(entry.value.trim(), isNotEmpty);
        expect(
          gangAnimalsForVenue(
            venueName: 'Galerija',
            venueId: entry.key,
            localDay: DateTime(2026, 12, 25),
            recordedKind: 'museum',
            markerModelKey: 'museum-1',
          ),
          isEmpty,
          reason: entry.value,
        );
      }
    });

    test('only models with checked step positions and no photo cover are used',
        () {
      expect(
        gangAnimalsForVenue(
          venueName: 'Galerija',
          venueId: 'museum-1',
          localDay: DateTime(2026, 12, 25),
          recordedKind: 'museum',
          markerModelKey: 'institution-1',
        ),
        isEmpty,
      );
      expect(
        gangStepOffsetsForModel('gallery-1'),
        const <(double, double)>[(-0.02, -0.235)],
      );
      expect(
        gangPresenceFeatureCollection(
          venueId: 'gallery-1',
          longitude: 14.5,
          latitude: 46.0,
          markerModelKey: 'gallery-1',
          animals: const <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
          pitchScale: 1,
        )['features'],
        isEmpty,
        reason: 'the open gallery has one reviewed position',
      );
      expect(
        gangAnimalsForVenue(
          venueName: 'Galerija',
          venueId: 'museum-1',
          localDay: DateTime(2026, 12, 25),
          recordedKind: 'museum',
          markerModelKey: 'museum-1',
          hasPhotoCover: true,
        ),
        isEmpty,
      );
    });

    test('MapLibre step offsets account for icon-size scaling', () {
      const markerWidth = 95.0;
      const iconScale = 0.24;
      const stepFromMarkerPoint = -0.215;
      final iconOffset = gangStepOffsetInIconUnits(stepFromMarkerPoint);

      expect(
        iconOffset * iconScale,
        closeTo(stepFromMarkerPoint * markerWidth, 0.0001),
      );
    });

    test('reduced motion keeps the same still presence', () {
      final still = gangAnimalsForVenue(
        venueName: 'Galerija',
        venueId: 'venue-museum-1',
        localDay: DateTime(2026, 12, 25),
        recordedKind: 'museum',
        markerModelKey: 'museum-1',
      );

      expect(
        gangAnimalsForVenue(
          venueName: 'Galerija',
          venueId: 'venue-museum-1',
          localDay: DateTime(2026, 12, 25),
          recordedKind: 'museum',
          markerModelKey: 'museum-1',
          reduceMotion: true,
        ),
        still,
      );
    });

    test('a tip needs a matching fact and speaks the reader\'s language', () {
      final english = gangTipContentFor(
        animals: const <GangAnimal>[GangAnimal.billy],
        fact: GangVenueFact.noHours,
        plainFact: 'Opening hours are not recorded.',
        l10n: lookupAppLocalizations(const Locale('en')),
      );
      final slovene = gangTipContentFor(
        animals: const <GangAnimal>[GangAnimal.billy],
        fact: GangVenueFact.noHours,
        plainFact: 'Odpiralni čas ni naveden.',
        l10n: lookupAppLocalizations(const Locale('sl')),
      );
      final mismatched = gangTipContentFor(
        animals: const <GangAnimal>[GangAnimal.billy],
        fact: GangVenueFact.paidEntry,
        plainFact: 'Paid',
        l10n: lookupAppLocalizations(const Locale('en')),
      );

      expect(
          english?.text, "No opening hours yet. I'm closed most days myself.");
      expect(slovene?.text,
          'Odpiralni čas ni naveden. Vstanem, ko zašumi vrečka.');
      expect(slovene?.hasJoke, isTrue);
      expect(mismatched, isNull);
    });

    test('a name that starts with a Slovene victim word is grave', () {
      expect(gangVenueNameIsGrave('Žrtvam v spomenik'), isTrue);
      expect(gangVenueNameIsGrave('Dom žrtev'), isFalse,
          reason: 'the rule names the stem žrtv and žrtr only');
      expect(gangVenueNameIsGrave('Park žrtvam'), isTrue);
    });

    test('the day share is the 32-bit FNV-1a, the same on every platform', () {
      // Worked out with whole-number arithmetic outside Dart.
      for (final (id, slot) in <(String, int)>[
        ('b4a627c3-8b57-4964-9528-bfcc153b935f', 12),
        ('855108c0-9a2f-47f5-87fc-548986204f51', 3),
        ('e5e2d4d8-8730-4957-9a86-38b62484d90f', 15)
      ]) {
        expect(gangShareSlotForVenue(id, DateTime(2026, 12, 25)), slot,
            reason: id);
      }
    });

    test('a venue with nothing recorded has no plain line, only the line', () {
      final venue = Institution.fromJson(<String, dynamic>{
        'id': 'v1',
        'name': 'Galerija',
        'kind': 'gallery',
        'description': '',
        'type': 'gallery',
        'address': '',
        'latitude': 46.0,
        'longitude': 14.5,
        'contactEmail': '',
        'website': '',
        'stats': <String, dynamic>{
          'totalVisitors': 0,
          'activeEvents': 0,
          'artworkViews': 0,
          'revenue': 0,
          'visitorGrowth': 0,
          'revenueGrowth': 0,
        },
        'isVerified': false,
        'createdAt': '2026-12-25T00:00:00Z',
      });
      expect(gangVenueFactForInstitution(venue), GangVenueFact.noHours);
      expect(gangVenueFactForInstitution(null), isNull);
      expect(
        gangPlainFactForVisitorAccess(
          admission: null,
          openingHoursText: null,
          admissionLabel: 'Vstopnina',
          freeLabel: 'Brezplačno',
          paidLabel: 'Plačljivo',
          mixedLabel: 'Brezplačno in plačljivo',
          openingHoursLabel: 'Odpiralni čas',
        ),
        isEmpty,
      );
      expect(
        gangTipContentFor(
          animals: const <GangAnimal>[GangAnimal.billy],
          fact: GangVenueFact.noHours,
          plainFact: '',
          l10n: lookupAppLocalizations(const Locale('sl')),
        ),
        isA<GangTipContent>()
            .having((tip) => tip.text, 'text', startsWith('Odpiralni čas ni'))
            .having((tip) => tip.hasJoke, 'hasJoke', isTrue),
      );
    });

    test('the foot cell lands on the step, on whole pixels, never mirrored',
        () {
      for (final animal in GangAnimal.values) {
        for (final (width, dpr) in <(double, double)>[(155, 3), (258, 1)]) {
          final cell = gangCellDevicePx(width, dpr);
          final (imageWidth, imageHeight) = gangSpriteDeviceSize(cell);
          final offset = gangIconOffset(
            animal: animal,
            step: (-0.215, -0.185),
            markerWidthPx: width,
            devicePixelRatio: dpr,
          );
          final (footX, footY) = gangSpriteFootCell(animal);
          final left = offset[0] - imageWidth / 2;
          final top = offset[1] - imageHeight;
          expect(left, left.roundToDouble());
          expect(top, top.roundToDouble());
          expect(left + footX * cell, closeTo(-0.215 * width * dpr, 0.51));
          expect(top + footY * cell, closeTo(-0.185 * width * dpr, 0.51));
        }
      }
      expect(gangCellDevicePx(155, 3), 1);
      expect(gangSpriteFootCell(GangAnimal.billy),
          isNot(gangSpriteFootCell(GangAnimal.rolli)));
    });

    test('turning the gang off removes animals and tips, not the venue fact',
        () {
      final plainFact = gangPlainFactForVisitorAccess(
        admission: 'free',
        openingHoursText: null,
        admissionLabel: 'Vstopnina',
        freeLabel: 'Brezplačno',
        paidLabel: 'Plačljivo',
        mixedLabel: 'Brezplačno in plačljivo',
        openingHoursLabel: 'Odpiralni čas',
      );

      expect(
        gangAnimalsForVenue(
          venueName: 'Galerija',
          venueId: 'venue-museum-1',
          localDay: DateTime(2026, 12, 25),
          recordedKind: 'museum',
          markerModelKey: 'museum-1',
          showGang: false,
        ),
        isEmpty,
      );
      expect(
        gangTipContentFor(
          animals: const <GangAnimal>[GangAnimal.rolli],
          fact: GangVenueFact.freeEntry,
          plainFact: plainFact,
          l10n: lookupAppLocalizations(const Locale('en')),
          showGang: false,
        ),
        isNull,
      );
      expect(plainFact, 'Brezplačno');

      final marker = ArtMarker(
        id: 'venue-1',
        name: 'Museum',
        description: '',
        position: const LatLng(46, 14),
        type: ArtMarkerType.institution,
        createdAt: DateTime(2026, 12, 25),
        createdBy: 'test',
      );
      final cardSpec = MarkerOverlayCardMetrics.resolveContentSpec(
        marker: marker,
        venueFactText: plainFact,
      );
      expect(cardSpec.hasPlace, isTrue);
    });
  });

  test(
      'closing a tip stays closed for that venue for the rest of the local day',
      () async {
    final firstStore = GangTipDismissalStore();
    final reopenedStore = GangTipDismissalStore();
    final today = DateTime(2026, 12, 25);

    expect(await firstStore.isDismissed('venue-1', today), isFalse);
    await firstStore.dismiss('venue-1', today);

    expect(await reopenedStore.isDismissed('venue-1', today), isTrue);
    expect(await reopenedStore.isDismissed('venue-1', DateTime(2026, 12, 26)),
        isFalse);
  });

  test('dismissal survives visiting another local day before returning',
      () async {
    final store = GangTipDismissalStore();
    final firstDay = DateTime(2026, 12, 25);
    final nextDay = DateTime(2026, 12, 26);

    await store.dismiss('venue-1', firstDay);
    await store.dismiss('venue-2', nextDay);

    expect(await store.isDismissed('venue-1', firstDay), isTrue);
    expect(await store.isDismissed('venue-2', nextDay), isTrue);
    expect(await store.isDismissed('venue-1', nextDay), isFalse);
  });
}
