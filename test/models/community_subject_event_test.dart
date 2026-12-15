import 'package:art_kubus/models/community_subject.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> event(Map<String, dynamic> extra) => <String, dynamic>{
        'type': 'event',
        'id': 'ev-1',
        'title': 'Opening night',
        ...extra,
      };

  group('an event subject reads its start like KubusEvent does', () {
    test('a date without a time is a calendar day, never shifted', () {
      final ref =
          CommunitySubjectRef.fromJson(event({'startsAt': '2026-12-12'}));
      expect(ref.startsAt, isNotNull);
      expect(
        [ref.startsAt!.year, ref.startsAt!.month, ref.startsAt!.day],
        [2026, 12, 12],
      );
      expect(ref.startsAtHasTime, isFalse);
      final preview =
          CommunitySubjectPreview.fromMap(event({'startDate': '2026-12-12'}));
      expect(preview.startsAt!.day, 12);
      expect(preview.startsAtHasTime, isFalse);
      expect(preview.isDatedEvent, isTrue);
    });

    test('a clock time without a zone is a wall-clock time, not shifted', () {
      final ref = CommunitySubjectRef.fromJson(
          event({'startsAt': '2026-12-12T19:30:00'}));
      expect([ref.startsAt!.day, ref.startsAt!.hour, ref.startsAt!.minute],
          [12, 19, 30]);
      expect(ref.startsAtHasTime, isTrue);
    });

    test('an instant is shown in the viewer\'s zone', () {
      final ref = CommunitySubjectRef.fromJson(
          event({'starts_at': '2026-12-12T18:00:00Z'}));
      final expected = DateTime.utc(2026, 12, 12, 18).toLocal();
      expect(ref.startsAt!.hour, expected.hour);
      expect(ref.startsAt!.day, expected.day);
      expect(ref.startsAtHasTime, isTrue);
    });

    test('the venue is a name, or the name of a venue object', () {
      expect(
          CommunitySubjectRef.fromJson(event({'venue': 'MSUM'})).venue, 'MSUM');
      expect(
        CommunitySubjectRef.fromJson(event({
          'venue': {'name': 'Cukrarna', 'city': 'Ljubljana'},
        })).venue,
        'Cukrarna',
      );
      expect(
        CommunitySubjectPreview.fromMap(event({'locationName': 'Pavilion'}))
            .venue,
        'Pavilion',
      );
    });

    test('an unparseable start is no start', () {
      final ref = CommunitySubjectRef.fromJson(event({'startsAt': 'soon'}));
      expect(ref.startsAt, isNull);
    });
  });

  group('only an event subject carries a start or a venue', () {
    test('an artwork with start keys and a locationName stays plain', () {
      final json = <String, dynamic>{
        'type': 'artwork',
        'id': 'aw-1',
        'title': 'Mural',
        'startsAt': '2026-12-12T18:00:00Z',
        'startTime': '2026-12-12T18:00:00Z',
        'locationName': 'Riverside wall',
        'venue': 'Somewhere',
      };
      final ref = CommunitySubjectRef.fromJson(json);
      expect(ref.startsAt, isNull);
      expect(ref.venue, isNull);
      final preview = CommunitySubjectPreview.fromMap(json);
      expect(preview.startsAt, isNull);
      expect(preview.venue, isNull);
      expect(preview.isDatedEvent, isFalse);
    });

    test('the loose start spellings of other payloads are not read', () {
      final ref = CommunitySubjectRef.fromJson(
          event({'startTime': '2026-12-12T18:00:00Z'}));
      expect(ref.startsAt, isNull);
    });
  });
}
