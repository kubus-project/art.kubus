import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:flutter_test/flutter_test.dart';

const _dateOnlyPayload = <String, dynamic>{
  'id': 'exhibition-1',
  'title': 'Synthetic public exhibition',
  'status': 'published',
  'startsAt': null,
  'endsAt': null,
  'startsOn': '2026-11-20',
  'endsOn': '2027-01-07',
  'timeZone': 'Europe/Vienna',
  'endTimeZone': 'Europe/Vienna',
  'startPrecision': 'date',
  'endPrecision': 'date',
  'sourceUrl': 'https://museum.example/exhibitions/synthetic',
  'venueInstitution': {
    'id': '6ef10b33-6d94-4547-b047-044c5ef1e56e',
    'name': 'Bildraum 07',
  },
};

void main() {
  group('Exhibition public schedule adapter', () {
    test('keeps API civil dates unchanged across display time zones', () {
      final exhibition = Exhibition.fromJson(_dateOnlyPayload);
      final start = exhibition.startSchedule!;
      final end = exhibition.endSchedule!;

      expect(start.hasTime, isFalse);
      expect(end.hasTime, isFalse);
      expect(
          start.forDisplay(EventScheduleTime.location('America/Los_Angeles')),
          DateTime.utc(2026, 11, 20));
      expect(end.forDisplay(EventScheduleTime.location('Pacific/Auckland')),
          DateTime.utc(2027, 1, 7));
      expect(exhibition.startsAt, isNull);
      expect(exhibition.endsAt, isNull);
    });

    test('keeps timed spans as instants and converts them to the venue zone',
        () {
      final exhibition = Exhibition.fromJson(<String, dynamic>{
        'id': 'exhibition-2',
        'title': 'Synthetic timed exhibition',
        'startsAt': '2026-12-10T23:30:00.000Z',
        'endsAt': '2026-12-11T01:15:00.000Z',
        'timeZone': 'Europe/Vienna',
        'endTimeZone': 'Europe/Vienna',
      });
      final start = exhibition.startSchedule!;
      final end = exhibition.endSchedule!;

      expect(start.hasTime, isTrue);
      expect(end.hasTime, isTrue);
      final localStart = start.forDisplay(exhibition.startScheduleLocation);
      final localEnd = end.forDisplay(exhibition.endScheduleLocation);
      expect(
        [
          localStart.year,
          localStart.month,
          localStart.day,
          localStart.hour,
          localStart.minute
        ],
        [2026, 12, 11, 0, 30],
      );
      expect(
        [
          localEnd.year,
          localEnd.month,
          localEnd.day,
          localEnd.hour,
          localEnd.minute
        ],
        [2026, 12, 11, 2, 15],
      );
    });

    test('round trips public schedule fields and vets official source URLs',
        () {
      final exhibition = Exhibition.fromJson(_dateOnlyPayload);
      final restored = Exhibition.fromJson(exhibition.toJson());

      expect(restored.startsOn, '2026-11-20');
      expect(restored.endsOn, '2027-01-07');
      expect(restored.timeZone, 'Europe/Vienna');
      expect(restored.startPrecision, 'date');
      expect(restored.sourceAttribution?.sourceUrl,
          Uri.parse('https://museum.example/exhibitions/synthetic'));
      expect(
          restored.venueInstitutionId, '6ef10b33-6d94-4547-b047-044c5ef1e56e');

      final unsafe = Exhibition.fromJson(<String, dynamic>{
        'id': 'exhibition-3',
        'title': 'Synthetic malformed exhibition',
        'startsOn': '2026-02-31',
        'sourceUrl': 'javascript:alert(1)',
      });
      expect(unsafe.startSchedule, isNull);
      expect(unsafe.sourceAttribution, isNull);
    });

    test('preserves date-only legacy startsAt fields when cached', () {
      final exhibition = Exhibition.fromJson(const <String, dynamic>{
        'id': 'exhibition-4',
        'title': 'Synthetic legacy civil date',
        'startsAt': '2026-03-17',
      });
      final restored = Exhibition.fromJson(exhibition.toJson());

      expect(exhibition.startSchedule?.hasTime, isFalse);
      expect(restored.startSchedule?.hasTime, isFalse);
      expect(restored.startSchedule?.value, DateTime.utc(2026, 3, 17));
    });
  });
}
