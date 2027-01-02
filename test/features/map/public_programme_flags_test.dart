import 'package:art_kubus/features/map/nearby/public_programme_flags.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/app_color_utils.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/map_marker_icon_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _institutionId = '0349804d-9f7c-4ed9-8089-6597d56ed972';
const _venueMarkerId = '2426988a-d8d3-46bc-a299-c5d3eeb4dab2';
const _otherInstitutionId = '5c1c2a0e-6f56-4d8e-9b6a-3a1d7c0f2b11';
const _otherMarkerId = '8d2e7b1a-4c33-4f0b-8a55-9e6f1c2d3a44';

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

/// The fixtures' "now" is local noon on 11 December 2026. Local on purpose:
/// flags are decided in the device's time zone, and the tests must not depend
/// on the machine's.
final _now = DateTime(2026, 12, 11, 12);

String _local(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute).toUtc().toIso8601String();

/// By default an event that began this morning and is still running.
Map<String, Object?> _event(int n, {String? start, String? end}) =>
    <String, Object?>{
      'id': _uuid(n),
      'type': 'event',
      'title': 'Event $n',
      'startsAt': start ?? _local(11, 10),
      'endsAt': end,
      'scheduleStatus': 'scheduled',
    };

/// By default an exhibition that opened on 20 November and runs far ahead.
Map<String, Object?> _exhibition(
  int n, {
  String startsOn = '2026-11-20',
  String endsOn = '2099-01-07',
}) =>
    <String, Object?>{
      'id': _uuid(n),
      'type': 'exhibition',
      'title': 'Exhibition $n',
      'startsOn': startsOn,
      'endsOn': endsOn,
      'scheduleStatus': 'scheduled',
    };

PublicVenueProjection _venue(
  List<Map<String, Object?>> items, {
  String markerId = _venueMarkerId,
  String institutionId = _institutionId,
}) {
  final venue = PublicVenueProjection.fromJson(
    <String, Object?>{
      'markerId': markerId,
      'institutionId': institutionId,
      'name': 'Synthetic venue',
      'lat': 47.793987,
      'lng': 13.0562463,
      'items': items,
    },
    expectedInstitutionId: institutionId,
  );
  if (venue == null) throw StateError('fixture venue was rejected');
  return venue;
}

ArtMarker _marker(
  String id,
  ArtMarkerType type, {
  LatLng position = const LatLng(47.793987, 13.0562463),
}) =>
    ArtMarker(
      id: id,
      name: id,
      description: '',
      position: position,
      type: type,
      createdAt: DateTime.utc(2026, 1, 1),
      createdBy: 'test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = _now;

  setUp(() => SharedPreferences.setMockInitialValues(const <String, Object>{}));

  group('projection carries the schedule', () {
    test('instants, civil dates and the schedule status are read', () {
      final venue = _venue([
        _event(1, start: '2099-12-12T19:00:00Z')
          ..['scheduleStatus'] = 'Cancelled',
        _exhibition(2),
      ]);
      expect(venue.items[0].startsAt, DateTime.utc(2099, 12, 12, 19));
      expect(venue.items[0].scheduleStatus, 'cancelled');
      expect(venue.items[1].startsOn, DateTime.utc(2026, 11, 20));
      expect(venue.items[1].endsOn, DateTime.utc(2099, 1, 7));
    });

    test('an unreadable date is dropped without rejecting the item', () {
      final venue = _venue([
        _event(1, start: 'next tuesday'),
        _exhibition(2, endsOn: '2026-02-31'),
      ]);
      expect(venue.items, hasLength(2));
      expect(venue.items[0].startsAt, isNull);
      expect(venue.items[1].endsOn, isNull);
    });
  });

  group('flag state per venue', () {
    Map<String, ProgrammeFlags> flags(
      List<PublicVenueProjection> venues, {
      bool includeEvents = true,
      bool includeExhibitions = true,
    }) =>
        programmeFlagsByVenueMarker(
          venues,
          now: now,
          includeEvents: includeEvents,
          includeExhibitions: includeExhibitions,
        );

    test('exhibitions only, events only, both, and neither', () {
      final result = flags([
        _venue([_exhibition(1), _exhibition(2)]),
        _venue(
          [_event(3), _event(4), _event(5)],
          markerId: _otherMarkerId,
          institutionId: _otherInstitutionId,
        ),
      ]);
      expect(result[_venueMarkerId]?.key, 'x');
      expect(result[_venueMarkerId]?.exhibitions, 2);
      expect(result[_otherMarkerId]?.key, 'e');
      expect(result[_otherMarkerId]?.events, 3);

      final both = flags([
        _venue([_event(1), _exhibition(2)]),
      ]);
      expect(both[_venueMarkerId]?.key, 'xe', reason: 'exhibition first');

      expect(flags([_venue(const [])]), isEmpty);
      expect(ProgrammeFlags.none.key, '');
    });

    test('ended and cancelled items do not count', () {
      final result = flags([
        _venue([
          _event(1, start: _local(11, 8)), // over (8 + 3 h)
          _event(2)..['scheduleStatus'] = 'cancelled',
          _exhibition(3, endsOn: '2026-12-10'), // closed yesterday
        ]),
      ]);
      expect(result, isEmpty);

      final running = flags([
        _venue([
          _event(1, start: _local(11, 10)), // still running
          _exhibition(3, endsOn: '2026-12-11'), // closes today
        ]),
      ]);
      expect(running[_venueMarkerId]?.key, 'xe');
    });

    test('a switched-off feature raises no flag of its type', () {
      final venue = _venue([_event(1), _exhibition(2)]);
      expect(flags([venue], includeEvents: false)[_venueMarkerId]?.key, 'x');
      expect(
        flags([venue], includeExhibitions: false)[_venueMarkerId]?.key,
        'e',
      );
      expect(
        flags([venue], includeEvents: false, includeExhibitions: false),
        isEmpty,
      );
    });

    test('a refresh recomputes the flags from the new read', () {
      final first = flags([
        _venue([_event(1)]),
      ]);
      final second = flags([
        _venue([_event(1), _exhibition(2)]),
      ]);
      final third = flags([_venue(const [])]);
      expect(first[_venueMarkerId]?.key, 'e');
      expect(second[_venueMarkerId]?.key, 'xe');
      expect(third, isEmpty);
      expect(programmeFlagMapsEqual(first, first), isTrue);
      expect(programmeFlagMapsEqual(first, second), isFalse);
    });
  });

  group('only items that are going ahead count (status allowlist)', () {
    Map<String, ProgrammeFlags> flags(List<Map<String, Object?>> items) =>
        programmeFlagsByVenueMarker([_venue(items)], now: now);

    test('scheduled and published count', () {
      expect(flags([_event(1)..['scheduleStatus'] = 'scheduled']), isNotEmpty);
      expect(flags([_event(1)..['scheduleStatus'] = 'published']), isNotEmpty);
      expect(flags([_exhibition(2)..['scheduleStatus'] = 'Scheduled']),
          isNotEmpty);
    });

    test('everything else does not, including a status nobody knows', () {
      for (final status in const [
        'cancelled',
        'canceled',
        'withdrawn',
        'postponed',
        'draft',
        'archived',
        'hidden',
        'new_date_to_be_announced',
        'date_to_be_announced',
        'rescheduled',
        'something-new',
        '',
      ]) {
        expect(
          flags([_event(1)..['scheduleStatus'] = status]),
          isEmpty,
          reason: 'event "$status"',
        );
        expect(
          flags([_exhibition(2)..['scheduleStatus'] = status]),
          isEmpty,
          reason: 'exhibition "$status"',
        );
      }
    });

    test('an item without any status is unknown and does not count', () {
      expect(flags([_event(1)..remove('scheduleStatus')]), isEmpty);
      expect(flags([_exhibition(2)..remove('scheduleStatus')]), isEmpty);
    });
  });

  group('a flag means happening now, in the device local time', () {
    Map<String, ProgrammeFlags> flagsAt(
      DateTime at,
      List<Map<String, Object?>> items,
    ) =>
        programmeFlagsByVenueMarker([_venue(items)], now: at);

    test('an exhibition that has not opened yet gives no flag', () {
      final show = _exhibition(1, startsOn: '2026-12-12', endsOn: '2027-02-01');
      expect(flagsAt(DateTime(2026, 12, 11, 23, 59), [show]), isEmpty);
      expect(flagsAt(DateTime(2026, 12, 12), [show])[_venueMarkerId]?.key, 'x',
          reason: 'it opens at the start of its first local day');
    });

    test('an exhibition on its last day still shows until local midnight', () {
      final show = _exhibition(1, startsOn: '2026-11-01', endsOn: '2026-12-11');
      expect(
        flagsAt(DateTime(2026, 12, 11, 23, 59, 59), [show])[_venueMarkerId]
            ?.key,
        'x',
      );
      expect(flagsAt(DateTime(2026, 12, 12), [show]), isEmpty);
    });

    test('an event later today flags from the start of its day', () {
      final evening = _event(1, start: _local(11, 20));
      expect(
          flagsAt(DateTime(2026, 12, 11, 0, 30), [evening])[_venueMarkerId]
              ?.key,
          'e');
      expect(
          flagsAt(DateTime(2026, 12, 11, 12), [evening])[_venueMarkerId]?.key,
          'e');
      // ...and ends with its assumed duration after the start (20:00 + 3 h).
      expect(
          flagsAt(DateTime(2026, 12, 11, 22, 59), [evening])[_venueMarkerId]
              ?.key,
          'e');
      expect(flagsAt(DateTime(2026, 12, 11, 23), [evening]), isEmpty);
    });

    test('an event tomorrow gives no flag today', () {
      final tomorrow = _event(1, start: _local(12, 19));
      expect(flagsAt(DateTime(2026, 12, 11, 23, 59), [tomorrow]), isEmpty);
      expect(flagsAt(DateTime(2026, 12, 12), [tomorrow])[_venueMarkerId]?.key,
          'e');
    });

    test('an event with an end runs until that end', () {
      final long = _event(1, start: _local(11, 9), end: _local(11, 22, 30));
      expect(flagsAt(DateTime(2026, 12, 11, 22, 29), [long]), isNotEmpty);
      expect(flagsAt(DateTime(2026, 12, 11, 22, 30), [long]), isEmpty);
    });

    test('an item with an end but no start is not known to be happening', () {
      // An end alone, months ahead, must not flag today.
      final endOnlyEvent = _event(1, end: _local(11, 22))..['startsAt'] = null;
      final endOnlyExhibition = _exhibition(2, endsOn: '2099-01-07')
        ..remove('startsOn');
      final endAtOnlyExhibition = _exhibition(3)
        ..remove('startsOn')
        ..remove('endsOn')
        ..['endsAt'] = _local(12, 18);
      final venue = _venue([
        endOnlyEvent,
        endOnlyExhibition,
        endAtOnlyExhibition,
      ]);
      expect(venue.items[0].startsAt, isNull);
      expect(venue.items[1].startsOn, isNull);
      expect(flagsAt(DateTime(2026, 12, 11, 12), [endOnlyEvent]), isEmpty);
      expect(flagsAt(DateTime(2026, 12, 11, 12), [endOnlyExhibition]), isEmpty);
      expect(
          flagsAt(DateTime(2026, 12, 11, 12), [endAtOnlyExhibition]), isEmpty);
      expect(
        nextProgrammeBoundary([venue], now: DateTime(2026, 12, 11, 12)),
        isNull,
        reason: 'a window with no start has no boundary to wait for',
      );
    });

    test('the next boundary is the nearest start or end', () {
      final venue = _venue([
        _event(1, start: _local(11, 20)),
        _exhibition(2, startsOn: '2026-12-12', endsOn: '2027-02-01'),
        _event(3, start: _local(11, 8)), // over already
        _event(4, start: _local(11, 15))..['scheduleStatus'] = 'cancelled',
      ]);
      // From noon: the 20:00 event is flagged from the start of the day (past),
      // so what is next is its end at 23:00, before tomorrow's opening.
      expect(nextProgrammeBoundary([venue], now: DateTime(2026, 12, 11, 12)),
          DateTime(2026, 12, 11, 23));
      expect(nextProgrammeBoundary([venue], now: DateTime(2026, 12, 11, 23)),
          DateTime(2026, 12, 12));
      expect(
          nextProgrammeBoundary(
            [_venue(const [])],
            now: DateTime(2026, 12, 11, 12),
          ),
          isNull);
    });
  });

  group('the edges of happening now', () {
    bool flagged(Map<String, Object?> item, DateTime at) =>
        programmeFlagsByVenueMarker([
          _venue([item])
        ], now: at)
            .isNotEmpty;

    test('an event starts at local midnight and ends on its end', () {
      final event = _event(1, start: _local(11, 18), end: _local(11, 20));
      expect(flagged(event, DateTime(2026, 12, 10, 23, 59, 59)), isFalse);
      expect(flagged(event, DateTime(2026, 12, 11)), isTrue);
      expect(flagged(event, DateTime(2026, 12, 11, 19, 59, 59)), isTrue);
      expect(flagged(event, DateTime(2026, 12, 11, 20)), isFalse);
    });

    test('without an end an event lasts three hours from its start', () {
      final event = _event(1, start: _local(11, 22));
      expect(flagged(event, DateTime(2026, 12, 12, 0, 59)), isTrue);
      expect(flagged(event, DateTime(2026, 12, 12, 1)), isFalse);
    });

    test('a day the clocks change is still one local day', () {
      for (final day in ['2026-10-25', '2027-03-28']) {
        final item = _exhibition(2, startsOn: day, endsOn: day);
        final first = DateTime.parse(day);
        final next = DateTime(first.year, first.month, first.day + 1);
        expect(flagged(item, first), isTrue, reason: day);
        expect(flagged(item, next.subtract(const Duration(seconds: 1))), isTrue,
            reason: day);
        expect(flagged(item, next), isFalse, reason: day);
      }
    });

    test('a withdrawn or switched-off programme hides no marker', () {
      final venue = _venue([
        _event(1)..['scheduleStatus'] = 'withdrawn',
        _exhibition(2),
      ]);
      expect(
          programmeCountedItemIds([venue],
              now: _now, includeExhibitions: false),
          isEmpty);
    });
  });

  group('the markers carry the flags, and no marker is added', () {
    final institution = _marker(_venueMarkerId, ArtMarkerType.institution);
    final other = _marker(
      _otherMarkerId,
      ArtMarkerType.institution,
      position: const LatLng(46.05, 14.5),
    );
    final artwork = _marker('artwork-1', ArtMarkerType.artwork);

    test('a venue with programme adds no marker, only flags on its own', () {
      final decorator = ProgrammeFlagDecorator();
      final loaded = <ArtMarker>[institution, other, artwork];
      final flagged = decorator.apply(loaded, <String, ProgrammeFlags>{
        _venueMarkerId: const ProgrammeFlags(exhibitions: 1, events: 2),
      });
      expect(flagged.map((m) => m.id), loaded.map((m) => m.id));
      expect(flagged, hasLength(3));
      expect(flagged[0].programmeFlags.key, 'xe');
      expect(flagged[0].programmeFlags.events, 2);
      expect(flagged[0].position, institution.position,
          reason: 'the marker stays at the true venue coordinates');
      expect(flagged[1], same(other));
      expect(flagged[2], same(artwork));
    });

    test('only an institution marker takes a flag', () {
      final decorator = ProgrammeFlagDecorator();
      final loaded = <ArtMarker>[artwork];
      final result = decorator.apply(loaded, <String, ProgrammeFlags>{
        'artwork-1': const ProgrammeFlags(events: 1),
      });
      expect(result, same(loaded));
      expect(result.single.programmeFlags.key, '');
    });

    test('an unchanged marker keeps its instance across refreshes', () {
      final decorator = ProgrammeFlagDecorator();
      final flags = <String, ProgrammeFlags>{
        _venueMarkerId: const ProgrammeFlags(events: 1),
      };
      final a = decorator.apply(<ArtMarker>[institution], flags);
      final b = decorator.apply(<ArtMarker>[institution], flags);
      expect(identical(a.single, b.single), isTrue);
    });

    test('a refresh updates the flags and never leaves a stale one', () {
      final decorator = ProgrammeFlagDecorator();
      List<ArtMarker> apply(ProgrammeFlags? flags) => decorator.apply(
            <ArtMarker>[institution],
            <String, ProgrammeFlags>{
              if (flags != null) _venueMarkerId: flags,
            },
          );
      expect(
        apply(const ProgrammeFlags(events: 1)).single.programmeFlags.key,
        'e',
      );
      expect(
        apply(const ProgrammeFlags(events: 1, exhibitions: 1))
            .single
            .programmeFlags
            .key,
        'xe',
      );
      expect(
        apply(const ProgrammeFlags(exhibitions: 2)).single.programmeFlags.key,
        'x',
      );
      final cleared = apply(null);
      expect(cleared.single, same(institution));
      expect(cleared.single.programmeFlags.key, '');
    });

    test('the loaded list is never edited', () {
      final decorator = ProgrammeFlagDecorator();
      final loaded = <ArtMarker>[institution];
      decorator.apply(loaded, <String, ProgrammeFlags>{
        _venueMarkerId: const ProgrammeFlags(events: 1),
      });
      expect(loaded.single, same(institution));
      expect(institution.programmeFlags.key, '');
    });
  });

  group('a marker cannot claim a programme for itself', () {
    test('flag-looking metadata on a marker, however it arrives, is inert', () {
      const forged = <String, dynamic>{
        'programmeExhibitionCount': 3,
        'programmeEventCount': 3,
      };
      final fromMap = ArtMarker.fromMap(<String, dynamic>{
        'id': _venueMarkerId,
        'name': 'Forged',
        'description': '',
        'latitude': 47.79,
        'longitude': 13.05,
        'markerType': 'institution',
        'metadata': forged,
        'createdAt': DateTime.utc(2026, 1, 1).toIso8601String(),
        'createdBy': 'test',
      });
      expect(fromMap.programmeFlags.isEmpty, isTrue);
      final direct = ArtMarker(
        id: _venueMarkerId,
        name: 'Forged',
        description: '',
        position: const LatLng(47.79, 13.05),
        type: ArtMarkerType.institution,
        createdAt: DateTime.utc(2026, 1, 1),
        createdBy: 'test',
        metadata: forged,
      );
      expect(direct.programmeFlags.isEmpty, isTrue);
      expect(direct.programmeFlags.key, '');
    });

    test('the decorator does not take a forged marker as flagged', () {
      final forged = ArtMarker(
        id: _venueMarkerId,
        name: 'Forged',
        description: '',
        position: const LatLng(47.79, 13.05),
        type: ArtMarkerType.institution,
        createdAt: DateTime.utc(2026, 1, 1),
        createdBy: 'test',
        metadata: const <String, dynamic>{
          'programmeEventCount': 3,
          'programmeExhibitionCount': 1,
        },
      );
      final loaded = <ArtMarker>[forged];
      final result = ProgrammeFlagDecorator()
          .apply(loaded, const <String, ProgrammeFlags>{});
      expect(result, same(loaded));
      expect(result.single.programmeFlags.isEmpty, isTrue);
    });

    test('the real flags are carried by copies and survive a copy, not a map',
        () {
      final flagged = _marker(_venueMarkerId, ArtMarkerType.institution)
          .copyWith(programmeFlags: const ProgrammeFlags(events: 1));
      expect(flagged.programmeFlags.key, 'e');
      expect(flagged.copyWith(name: 'renamed').programmeFlags.key, 'e');
      expect(flagged.toMap().toString(), isNot(contains('programme')));
      expect(ArtMarker.fromMap(flagged.toMap()).programmeFlags.isEmpty, isTrue);
    });
  });

  group('the decorated list is stable when nothing changed', () {
    final institution = _marker(_venueMarkerId, ArtMarkerType.institution);
    final artwork = _marker('artwork-1', ArtMarkerType.artwork);

    test('a new input list of the same markers gives the same result list', () {
      final decorator = ProgrammeFlagDecorator();
      final flags = <String, ProgrammeFlags>{
        _venueMarkerId: const ProgrammeFlags(events: 1),
      };
      final a = decorator.apply(<ArtMarker>[institution, artwork], flags);
      final b = decorator.apply(<ArtMarker>[institution, artwork], flags);
      expect(identical(a, b), isTrue,
          reason: 'downstream identity checks see no change');
    });

    test('a changed flag, marker or list gives a new result list', () {
      final decorator = ProgrammeFlagDecorator();
      final a = decorator.apply(<ArtMarker>[
        institution,
        artwork
      ], {
        _venueMarkerId: const ProgrammeFlags(events: 1),
      });
      final changedFlag = decorator.apply(<ArtMarker>[
        institution,
        artwork
      ], {
        _venueMarkerId: const ProgrammeFlags(exhibitions: 1),
      });
      expect(identical(a, changedFlag), isFalse);
      expect(changedFlag.first.programmeFlags.key, 'x');
      final fewer = decorator.apply(<ArtMarker>[
        institution
      ], {
        _venueMarkerId: const ProgrammeFlags(exhibitions: 1),
      });
      expect(identical(changedFlag, fewer), isFalse);
      expect(fewer, hasLength(1));
    });
  });

  group('an exhibition that never says when it closes', () {
    test('keeps its flag for the day it opens, not for ever', () {
      final venue = PublicVenueProjection(
        markerId: _venueMarkerId,
        institutionId: _institutionId,
        name: 'v',
        latitude: 47.79,
        longitude: 13.05,
        items: <PublicVenueItemProjection>[
          PublicVenueItemProjection(
            id: _uuid(1),
            type: 'exhibition',
            title: 'Open ended',
            startsOn: DateTime.utc(2026, 12, 11),
            scheduleStatus: 'scheduled',
          ),
        ],
      );
      expect(
        programmeFlagsByVenueMarker([venue], now: DateTime(2026, 12, 11, 12))
            .keys,
        [_venueMarkerId],
      );
      expect(
        programmeFlagsByVenueMarker([venue], now: DateTime(2026, 12, 12, 0, 1)),
        isEmpty,
        reason: 'no end known: the flag does not outlive its opening day',
      );
      expect(
        nextProgrammeBoundary([venue], now: DateTime(2026, 12, 11, 12)),
        DateTime(2026, 12, 12),
      );
    });
  });

  group('an exhibition without official dates is timed by local days', () {
    PublicVenueProjection venueOf(DateTime? startsAt, DateTime? endsAt) =>
        PublicVenueProjection(
          markerId: _venueMarkerId,
          institutionId: _institutionId,
          name: 'v',
          latitude: 47.79,
          longitude: 13.05,
          items: <PublicVenueItemProjection>[
            PublicVenueItemProjection(
              id: _uuid(1),
              type: 'exhibition',
              title: 'Instants only',
              startsAt: startsAt?.toUtc(),
              endsAt: endsAt?.toUtc(),
              scheduleStatus: 'scheduled',
            ),
          ],
        );

    bool flagged(PublicVenueProjection venue, DateTime at) =>
        programmeFlagsByVenueMarker([venue], now: at).isNotEmpty;

    test('flags from the start of the first local day to the end of the last',
        () {
      final venue = venueOf(
        DateTime(2026, 12, 11, 18),
        DateTime(2026, 12, 20, 10),
      );
      expect(flagged(venue, DateTime(2026, 12, 10, 23, 59, 59)), isFalse);
      expect(flagged(venue, DateTime(2026, 12, 11, 9)), isTrue,
          reason: 'the first local day counts from its start');
      expect(flagged(venue, DateTime(2026, 12, 20, 11)), isTrue,
          reason: 'the last local day counts to its end');
      expect(flagged(venue, DateTime(2026, 12, 20, 23, 59, 59)), isTrue);
      expect(flagged(venue, DateTime(2026, 12, 21)), isFalse);
    });

    test('a start just after local midnight is its own local day', () {
      // 12 Dec 00:30 local is still 11 Dec in UTC in a zone ahead of it.
      final venue = venueOf(DateTime(2026, 12, 12, 0, 30), null);
      expect(flagged(venue, DateTime(2026, 12, 12, 0, 40)), isTrue,
          reason: 'the opening day is not shifted onto the day before');
      expect(flagged(venue, DateTime(2026, 12, 12, 23, 59)), isTrue);
      expect(flagged(venue, DateTime(2026, 12, 13)), isFalse);
      expect(
        nextProgrammeBoundary([venue], now: DateTime(2026, 12, 11, 12)),
        DateTime(2026, 12, 12),
      );
    });
  });

  group('a programme at an institution has no marker of its own', () {
    ArtMarker programmeMarker(String id, ArtMarkerType type, String subject) =>
        ArtMarker(
          id: id,
          name: id,
          description: '',
          position: const LatLng(47.793987, 13.0562463),
          type: type,
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: 'test',
          metadata: <String, dynamic>{'subjectId': subject},
        );

    test('counted items are listed, and only those', () {
      final venue = _venue([
        _event(1),
        _event(2, start: _local(12, 10)),
        _exhibition(3),
        _event(4)..['scheduleStatus'] = 'cancelled',
      ]);
      expect(
        programmeCountedItemIds([venue], now: now),
        {_uuid(1): _venueMarkerId, _uuid(3): _venueMarkerId},
      );
      expect(
        programmeCountedItemIds([venue], now: now, includeEvents: false),
        {_uuid(3): _venueMarkerId},
      );
    });

    test('an event or exhibition marker for a counted item is left off', () {
      final venue = _venue([_event(1), _exhibition(2)]);
      final ids = programmeCountedItemIds([venue], now: now);
      final keep = <ArtMarker>[
        _marker(_venueMarkerId, ArtMarkerType.institution),
        _marker('street', ArtMarkerType.streetArt),
        programmeMarker('elsewhere', ArtMarkerType.event, _uuid(99)),
        programmeMarker('artwork-of-it', ArtMarkerType.artwork, _uuid(1)),
      ];
      final input = <ArtMarker>[
        ...keep,
        programmeMarker('event-marker', ArtMarkerType.event, _uuid(1)),
        programmeMarker('show-marker', ArtMarkerType.exhibition, _uuid(2)),
      ];
      final result = ProgrammeFlagDecorator().apply(
        input,
        programmeFlagsByVenueMarker([venue], now: now),
        institutionProgrammeIds: ids,
      );
      expect(result.map((m) => m.id), [
        _venueMarkerId,
        'street',
        'elsewhere',
        'artwork-of-it',
      ]);
      expect(input, hasLength(6), reason: 'the loaded list is never edited');
    });

    test('a pinned programme marker stays: the open card does not close', () {
      final venue = _venue([_event(1)]);
      final ids = programmeCountedItemIds([venue], now: now);
      final input = <ArtMarker>[
        _marker(_venueMarkerId, ArtMarkerType.institution),
        programmeMarker('event-marker', ArtMarkerType.event, _uuid(1)),
      ];
      final flags = programmeFlagsByVenueMarker([venue], now: now);
      expect(
        ProgrammeFlagDecorator()
            .apply(input, flags, institutionProgrammeIds: ids)
            .map((m) => m.id),
        [_venueMarkerId],
      );
      expect(
        ProgrammeFlagDecorator().apply(
          input,
          flags,
          institutionProgrammeIds: ids,
          keepIds: {'event-marker'},
        ).map((m) => m.id),
        [_venueMarkerId, 'event-marker'],
      );
    });

    test('a programme marker stays when its institution marker is not loaded',
        () {
      final venue = _venue([_event(1)]);
      final ids = programmeCountedItemIds([venue], now: now);
      final input = <ArtMarker>[
        _marker('other-institution', ArtMarkerType.institution),
        programmeMarker('event-marker', ArtMarkerType.event, _uuid(1)),
      ];
      final result = ProgrammeFlagDecorator().apply(
        input,
        programmeFlagsByVenueMarker([venue], now: now),
        institutionProgrammeIds: ids,
      );
      expect(result.map((m) => m.id), ['other-institution', 'event-marker'],
          reason: 'with no flag to carry it the programme keeps its marker');
    });

    test('with no counted item every marker stays', () {
      final markers = <ArtMarker>[
        programmeMarker('event-marker', ArtMarkerType.event, _uuid(1)),
      ];
      expect(
        ProgrammeFlagDecorator().apply(
          markers,
          const <String, ProgrammeFlags>{},
        ),
        same(markers),
      );
    });
  });

  group('the icon changes with the flag state', () {
    String base(String flagKey, {bool dark = false}) =>
        MapMarkerIconIds.markerBase(
          typeName: 'institution',
          tierName: 'subtle',
          isDark: dark,
          flagKey: flagKey,
        );

    test('an unflagged id is what it always was', () {
      expect(base(''), 'mk_institution_subtle_l_std');
      expect(
        MapMarkerIconIds.markerSelected(
          typeName: 'institution',
          tierName: 'subtle',
          isDark: true,
        ),
        'mk_institution_subtle_sel_d_std',
      );
    });

    test('each flag state, in each theme, is its own id', () {
      final ids = <String>{
        for (final key in const ['', 'x', 'e', 'xe'])
          for (final dark in const [false, true]) base(key, dark: dark),
      };
      expect(ids, hasLength(8));
    });

    test('selected and cover ids carry the flag state too', () {
      String selected(String key) => MapMarkerIconIds.markerSelected(
            typeName: 'institution',
            tierName: 'subtle',
            isDark: false,
            flagKey: key,
          );
      String cover(String key) => MapMarkerIconIds.markerCover(
            markerId: _venueMarkerId,
            coverHash: 7,
            isDark: false,
            flagKey: key,
          );
      expect({selected(''), selected('x'), selected('e'), selected('xe')},
          hasLength(4));
      expect({cover(''), cover('x'), cover('e'), cover('xe')}, hasLength(4));
      expect(cover('xe'), startsWith('mc_'));
    });

    test('the flag state of a marker is the flag key of its icon', () {
      final decorator = ProgrammeFlagDecorator();
      final marker = decorator.apply(
        <ArtMarker>[_marker(_venueMarkerId, ArtMarkerType.institution)],
        <String, ProgrammeFlags>{
          _venueMarkerId: const ProgrammeFlags(exhibitions: 1, events: 1),
        },
      ).single;
      expect(
        MapMarkerIconIds.markerBase(
          typeName: marker.type.name,
          tierName: marker.signalTier.name,
          isDark: false,
          flagKey: marker.programmeFlags.key,
        ),
        base('xe'),
      );
    });
  });

  group('event and exhibition are told apart', () {
    ({ColorScheme scheme, KubusColorRoles roles}) theme(bool dark) {
      final themes = ThemeProvider();
      final data = dark ? themes.darkTheme : themes.lightTheme;
      return (
        scheme: data.colorScheme,
        roles: data.extension<KubusColorRoles>()!,
      );
    }

    for (final dark in const [false, true]) {
      test('colour differs and follows the roles (${dark ? 'dark' : 'light'})',
          () {
        final t = theme(dark);
        Color colorOf(String type) => AppColorUtils.markerSubjectColor(
              markerType: type,
              scheme: t.scheme,
              roles: t.roles,
            );
        expect(colorOf('event'), isNot(colorOf('exhibition')));
        expect(colorOf('event'), t.roles.statCoral);
        expect(colorOf('exhibition'), t.roles.exhibition);
      });

      test(
          'exhibition, street art and event are three different colours '
          '(${dark ? 'dark' : 'light'})', () {
        final t = theme(dark);
        Color colorOf(String type) => AppColorUtils.markerSubjectColor(
              markerType: type,
              scheme: t.scheme,
              roles: t.roles,
            );
        final exhibition = colorOf('exhibition');
        final streetArt = colorOf('streetArt');
        final event = colorOf('event');
        expect(exhibition, isNot(streetArt));
        expect(exhibition, isNot(event));
        expect(streetArt, isNot(event));
        // Owner 2026-12-11: violet, not the gold of the achievements.
        expect(
          exhibition,
          dark ? const Color(0xFFB39DDB) : const Color(0xFF673AB7),
        );
        expect(exhibition, isNot(t.roles.achievementGold));
      });
    }

    test('glyph differs', () {
      expect(
        KubusMapMarkerHelpers.resolveArtMarkerIcon(ArtMarkerType.event),
        isNot(KubusMapMarkerHelpers.resolveArtMarkerIcon(
            ArtMarkerType.exhibition)),
      );
    });
  });
}
