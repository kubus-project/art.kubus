import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/utils/profile_showcase_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// The one rule that turns a stored event or exhibition time, and its possibly
/// missing zone, into the clock to show.
void main() {
  setUpAll(() async {
    tz_data.initializeTimeZones();
    await initializeDateFormatting('en');
  });
  setUp(() => EventScheduleTime.deviceZoneForTesting =
      tz.getLocation('Europe/Ljubljana'));
  tearDown(() => EventScheduleTime.deviceZoneForTesting = null);

  for (final (name, raw, zone, shown) in [
    (
      'summer instant',
      '2027-05-01T16:00:00.000Z',
      null,
      DateTime.utc(2027, 5, 1, 18)
    ),
    (
      'winter instant',
      '2027-01-15T17:00:00.000Z',
      null,
      DateTime.utc(2027, 1, 15, 18)
    ),
    (
      '00:30 local',
      '2027-05-01T22:30:00.000Z',
      null,
      DateTime.utc(2027, 5, 2, 0, 30)
    ),
    (
      'no zone on the value',
      '2027-05-01T18:00:00',
      null,
      DateTime.utc(2027, 5, 1, 18)
    ),
    ('a day', '2027-05-01', null, DateTime.utc(2027, 5, 1)),
    (
      'named zone',
      '2027-05-01T16:00:00.000Z',
      'Asia/Tokyo',
      DateTime.utc(2027, 5, 2, 1)
    ),
    (
      'unknown zone keeps the stated clock',
      '2027-05-01T16:00:00.000Z',
      'Mars/Nope',
      DateTime.utc(2027, 5, 1, 16)
    ),
  ]) {
    test(name, () {
      expect(EventScheduleTime.wall(raw, timeZone: zone), shown);
    });
  }

  for (final (stored, instant) in [
    ('2027-05-01T16:00:00.000Z', DateTime.utc(2027, 5, 1, 17, 30)),
    ('2027-05-01T16:00:00', DateTime.utc(2027, 5, 1, 17, 30)),
    ('2027-05-01T16:00:00+02:00', DateTime.utc(2027, 5, 1, 15, 30)),
    ('2027-05-01T16:00:00-0330', DateTime.utc(2027, 5, 1, 21)),
    ('2027-05-01', DateTime.utc(2027, 5, 1, 17, 30)),
  ]) {
    test('a clock chosen beside $stored in an unknown zone', () {
      expect(
          EventScheduleTime.civil(DateTime(2027, 5), hour: 17, minute: 30)
              .instantBesideStated(stored),
          instant);
    });
  }

  test('an event and an exhibition carry the same rule', () {
    final event = KubusEvent.fromJson(
        {'id': 'e', 'title': 't', 'startsAt': '2027-05-01T22:30:00.000Z'});
    expect(event.startWall, DateTime.utc(2027, 5, 2, 0, 30));
    expect(event.endWall, isNull);
    final show = Exhibition.fromJson({
      'id': 'x',
      'title': 't',
      'startsAt': '2027-05-01T16:00:00.000Z',
      'endsAt': '2027-06-01T16:00:00.000Z',
    });
    expect(show.startWall, DateTime.utc(2027, 5, 1, 18));
    expect(show.endWall, DateTime.utc(2027, 6, 1, 18));
  });

  test('a profile event card takes its day from the same rule', () {
    final card = ProfileEventShowcaseData.fromMap(
      {'id': 'e', 'startsAt': '2027-05-01T22:30:00.000Z'},
      fallbackTitle: 't',
      fallbackLocation: 'l',
    );
    expect(card.startWall, DateTime.utc(2027, 5, 2, 0, 30));
  });

  test('profile event showcase orders live events before recent past', () {
    Map<String, dynamic> event(
      String id,
      String startsAt, {
      String? endsAt,
      String wallet = 'wallet-1',
    }) =>
        <String, dynamic>{
          'id': id,
          'title': id,
          'starts_at': startsAt,
          if (endsAt != null) 'ends_at': endsAt,
          'host': <String, dynamic>{'walletAddress': wallet},
        };

    final events = profileEventShowcase(
      [
        event('later-future', '2027-05-10T09:00:00Z'),
        event('tomorrow', '2027-05-02T12:00:00Z'),
        event('soonest', '2027-05-01T13:00:00Z'),
        event('ongoing-no-end', '2027-05-01T10:00:00Z'),
        event('recent-past', '2027-04-30T09:00:00Z',
            endsAt: '2027-04-30T11:00:00Z'),
        event('older-past', '2027-04-27T18:00:00Z',
            endsAt: '2027-04-27T20:00:00Z'),
        event('oldest-past', '2027-04-20T18:00:00Z',
            endsAt: '2027-04-20T20:00:00Z'),
        event('other-host', '2027-05-01T12:30:00Z', wallet: 'wallet-2'),
      ],
      walletAddress: 'wallet-1',
      now: DateTime.utc(2027, 5, 1, 12),
    );

    expect(events.map((row) => row['id']), [
      'ongoing-no-end',
      'soonest',
      'tomorrow',
      'later-future',
      'recent-past',
      'older-past',
    ]);
  });

  test('an event with only a day ends after the hours of that day', () {
    final rows = [
      for (final (id, start, end) in [
        ('morning', '2027-04-30T07:00:00Z', '2027-04-30T08:00:00Z'),
        ('day', '2027-04-30', null),
      ])
        <String, dynamic>{
          'id': id,
          'title': id,
          'startsAt': start,
          if (end != null) 'endsAt': end,
        },
    ];
    expect(
      profileEventShowcase(rows,
              walletAddress: '',
              hostUserId: 'account',
              now: DateTime.utc(2027, 5, 2))
          .map((row) => row['id']),
      ['day', 'morning'],
    );
  });

  test('a list read for the host keeps events of a host without a wallet', () {
    final rows = [
      <String, dynamic>{
        'id': 'e',
        'title': 'e',
        'startsAt': '2027-05-02T12:00:00Z',
        'host': <String, dynamic>{'id': 'account'},
      },
    ];
    expect(profileEventShowcase(rows, walletAddress: ''), isEmpty);
    expect(
      profileEventShowcase(rows, walletAddress: '', hostUserId: 'account'),
      hasLength(1),
    );
  });

  test('profile event host scope accepts only the account UUID', () {
    const accountId = 'c0ffee00-1111-4222-8333-123456789abc';
    expect(profileEventHostUserId(' $accountId '), accountId);
    expect(profileEventHostUserId('wallet-1'), isNull);
    expect(profileEventHostUserId(null), isNull);
  });
}
