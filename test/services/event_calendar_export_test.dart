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

  test(
      'an unresolved source clock remains unresolved after unrelated edits and JSON reload',
      () {
    final previous = KubusEvent.fromJson({
      'id': 'gap',
      'title': 'Rome',
      'starts_at': '2027-03-28T02:30:00',
      'ends_at': '2027-03-28T03:30:00',
      'timeZone': 'Europe/Rome',
    });
    final edited = KubusEvent.fromJson({'id': 'gap', 'description': 'Edited'})
        .mergePublicSummary(previous);
    for (final event in [
      previous,
      edited,
      KubusEvent.fromJson(edited.toJson())
    ]) {
      expect(event.toJson()['startsAt'], '2027-03-28T02:30:00');
      expect(event.toJson()['endsAt'], '2027-03-28T03:30:00');
      expect(event.startsAt, DateTime.parse('2027-03-28T02:30:00'));
      expect(event.startInstant, isNull);
      expect(event.startSchedule!.forDisplay(event.scheduleLocation).hour, 2);
      expect(EventCalendarExport.build(event), isNull);
    }
    final corrected = KubusEvent.fromJson(
            {'id': 'gap', 'startDate': '2027-03-28T01:30:00+01:00'})
        .mergePublicSummary(edited);
    expect(EventCalendarExport.build(corrected),
        contains('DTSTART:20270328T003000Z'));
    expect(EventCalendarExport.build(corrected),
        contains('DTEND:20270328T013000Z'));
    final cleared = KubusEvent.fromJson({'id': 'gap', 'endsAt': null})
        .mergePublicSummary(corrected);
    expect(EventCalendarExport.build(cleared), isNot(contains('DTEND')));
  });

  test('venue and floating civil clocks bypass the device spring gap', () {
    for (final zone in ['Asia/Kathmandu', null]) {
      final event = KubusEvent.fromJson({
        'id': 'gap-on-device',
        'title': 'Programme',
        'startsAt': '2027-03-28T02:30:00',
        'endsAt': '2027-03-28T02:45:00',
        'timeZone': zone,
      });
      final local = event.startSchedule!.forDisplay(event.scheduleLocation);
      expect(event.startsAt, DateTime.parse('2027-03-28T02:30:00'));
      if (zone != null) {
        expect(event.startInstant, DateTime.utc(2027, 3, 27, 20, 45));
        expect(event.endInstant, DateTime.utc(2027, 3, 27, 21));
      } else {
        expect(event.startInstant, isNull);
        expect(event.endInstant, isNull);
      }
      expect([local.year, local.month, local.day, local.hour, local.minute],
          [2027, 3, 28, 2, 30]);
      final content = EventCalendarExport.build(event);
      expect(
          content,
          contains(zone == null
              ? 'DTSTART:20270328T023000\r\n'
              : 'DTSTART:20270327T204500Z\r\n'));
      expect(
          content,
          contains(zone == null
              ? 'DTEND:20270328T024500\r\n'
              : 'DTEND:20270327T210000Z\r\n'));
    }
  });

  test(
      'date-only Santiago calendar entry survives midnight transition and a partial summary',
      () {
    final event = KubusEvent.fromJson({
      'id': 'santiago',
      'title': 'Exhibition',
      'startsAt': '2027-09-05',
      'timeZone': 'America/Santiago'
    });
    final merged =
        KubusEvent.fromJson({'id': 'santiago', 'title': 'Updated exhibition'})
            .mergePublicSummary(event);
    final local = merged.startSchedule!.forDisplay(merged.scheduleLocation);
    expect(merged.startInstant, isNull);
    expect([local.year, local.month, local.day], [2027, 9, 5]);
    expect(merged.toJson()['startsAt'], '2027-09-05');
    final content = EventCalendarExport.build(merged);
    expect(content, contains('DTSTART;VALUE=DATE:20270905\r\n'));
    expect(content, isNot(contains('DTEND')));
  });

  test('preserves unrepresentable source precision through a model round trip',
      () {
    for (final suffix in ['', '+01:00']) {
      final event = KubusEvent.fromJson({
        'id': 'fraction',
        'title': 'Precise start',
        'timeZone': 'Europe/Rome',
        'startsAt': '2027-01-15T12:00:00.0000001$suffix',
      });
      final roundTrip = KubusEvent.fromJson(event.toJson());
      expect(roundTrip.startsAtRaw, event.startsAtRaw);
      expect(EventCalendarExport.build(roundTrip), isNull);
    }
  });
}
