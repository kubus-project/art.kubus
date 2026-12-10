import 'dart:convert';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/services/event_calendar_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exports supplied UTC start, zone, original source, and no invented end',
      () {
    final event = KubusEvent.fromJson({
      'id': 'event-1',
      'title': 'Night, music; circle',
      'description': 'Line one\nLine two',
      'startsAt': '2026-12-12T15:30:00.000Z',
      'timeZone': 'Europe/Rome',
      'sourceAttribution': {
        'label': 'Museum',
        'sourceUrl': 'https://museum.example/event?day=1&room=2',
      },
      'updatedAt': '2026-12-10T07:02:49.005Z',
    });

    final content = EventCalendarExport.build(
      event,
      stamp: DateTime.utc(2026, 12, 10, 8),
    )!;
    expect(content, contains('BEGIN:VCALENDAR\r\n'));
    expect(content, contains('BEGIN:VEVENT\r\n'));
    expect(content, contains('DTSTART:20261212T153000Z\r\n'));
    expect(content, contains('X-WR-TIMEZONE:Europe/Rome\r\n'));
    expect(
        content, contains('URL:https://museum.example/event?day=1&room=2\r\n'));
    expect(content, contains(r'SUMMARY:Night\, music\; circle'));
    expect(content, contains(r'DESCRIPTION:Line one\nLine two'));
    expect(content, isNot(contains('DTEND:')));
    expect(content, contains('UID:event-1@events.art.kubus\r\n'));
    expect(content, endsWith('END:VCALENDAR\r\n'));
    for (final line in content.split('\r\n').where((line) => line.isNotEmpty)) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
  });

  test('preserves date-only start and suppresses ambiguous date-only end', () {
    final oneDay = KubusEvent.fromJson({
      'id': 'date-only',
      'title': 'All day',
      'startsAt': '2026-12-12',
    });
    expect(
      EventCalendarExport.build(oneDay, stamp: DateTime.utc(2026, 12, 10)),
      contains('DTSTART;VALUE=DATE:20261212\r\n'),
    );

    final range = KubusEvent.fromJson({
      'id': 'date-range',
      'title': 'Several days',
      'startsAt': '2026-12-12',
      'endsAt': '2026-12-13',
    });
    expect(EventCalendarExport.build(range), isNull);

    final subsecond = KubusEvent.fromJson({
      'id': 'subsecond',
      'title': 'Precise start',
      'startsAt': '2026-12-12T15:30:00.123Z',
    });
    expect(EventCalendarExport.build(subsecond), isNull);
  });

  test('converts an event-local wall time through its supplied timezone', () {
    final event = KubusEvent.fromJson({
      'id': 'local-time',
      'title': 'Rome evening',
      'startsAt': '2026-12-12T16:30:00',
      'timeZone': 'Europe/Rome',
    });
    expect(
      EventCalendarExport.build(event, stamp: DateTime.utc(2026, 12, 10)),
      contains('DTSTART:20261212T153000Z\r\n'),
    );
  });

  test('suppresses nonexistent and ambiguous zoned wall times', () {
    KubusEvent eventAt(String id, String startsAt) => KubusEvent.fromJson({
          'id': id,
          'title': 'DST transition',
          'startsAt': startsAt,
          'timeZone': 'Europe/Rome',
        });

    expect(
      EventCalendarExport.build(
        eventAt('spring-gap', '2027-03-28T02:30:00'),
      ),
      isNull,
    );
    expect(
      EventCalendarExport.build(
        eventAt('autumn-fold', '2027-10-31T02:30:00'),
      ),
      isNull,
    );
    expect(
      EventCalendarExport.build(
        eventAt('unique-wall-time', '2027-10-31T03:30:00'),
      ),
      contains('DTSTART:20271031T023000Z\r\n'),
    );
  });

  test('preserves explicit UTC offsets and non-hour timezone offsets', () {
    final explicitOffset = KubusEvent.fromJson({
      'id': 'offset-time',
      'title': 'Explicit offset',
      'startsAt': '2027-03-28T02:30:00+02:00',
      'timeZone': 'Europe/Rome',
    });
    expect(
      EventCalendarExport.build(explicitOffset),
      contains('DTSTART:20270328T003000Z\r\n'),
    );

    final quarterHour = KubusEvent.fromJson({
      'id': 'quarter-hour',
      'title': 'Kathmandu',
      'startsAt': '2027-01-15T12:00:00',
      'timeZone': 'Asia/Kathmandu',
    });
    expect(
      EventCalendarExport.build(quarterHour),
      contains('DTSTART:20270115T061500Z\r\n'),
    );
  });

  test('strips invalid control characters while escaping real newlines', () {
    final event = KubusEvent.fromJson({
      'id': 'controls',
      'title': 'Keep\u0000this\u001b\u007f\u0085\ntitle',
      'startsAt': '2027-01-15T12:00:00Z',
    });
    final content = EventCalendarExport.build(event)!;
    expect(content, contains(r'SUMMARY:Keepthis\ntitle'));
    expect(content, isNot(contains('\u0000')));
    expect(content, isNot(contains('\u001b')));
    expect(content, isNot(contains('\u007f')));
    expect(content, isNot(contains('\u0085')));
  });
}
