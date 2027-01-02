import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/models/profile_package.dart' show ProfilePackageJson;
import 'package:art_kubus/models/user_presence.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/utils/map_viewport_utils.dart';
import 'package:art_kubus/utils/record_values.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('RecordValues', () {
    test('mapOrNull retains typed maps and copies plain maps', () {
      final typed = <String, dynamic>{'id': 'typed'};
      final untyped = <Object, Object>{'id': 'plain'};
      final converted = RecordValues.mapOrNull(untyped);

      expect(RecordValues.mapOrNull(typed), same(typed));
      expect(converted, <String, dynamic>{'id': 'plain'});
      expect(identical(converted, untyped), isFalse);
      expect(
        () => RecordValues.mapOrNull(<Object, Object>{1: 'bad'}),
        throwsA(isA<TypeError>()),
      );
      expect(RecordValues.mapOrNull(null), isNull);
    });

    test('maps filters rows and copies retained maps into a fixed list', () {
      final source = <String, dynamic>{'id': 'first'};
      final values = RecordValues.maps(<Object?>[source, 'skip', null]);

      source['id'] = 'changed';
      expect(values, <Map<String, dynamic>>[
        <String, dynamic>{'id': 'first'},
      ]);
      expect(() => values.add(<String, dynamic>{}), throwsUnsupportedError);
      expect(RecordValues.maps('skip'), isEmpty);
      expect(
        () => RecordValues.maps(<Object?>[
          <Object, Object>{1: 'bad'}
        ]),
        throwsA(isA<TypeError>()),
      );
    });

    test('date trim modes preserve the model decoder results', () {
      final date = DateTime.utc(2026, 3, 17);

      expect(RecordValues.date(date, trim: false), same(date));
      expect(
        RecordValues.date('2026-03-17T00:00:00Z', trim: false),
        date,
      );
      expect(RecordValues.date(' 2026-03-17T00:00:00Z ', trim: false), isNull);
      expect(
        RecordValues.date(' 2026-03-17T00:00:00Z ', trim: true),
        date,
      );
      expect(RecordValues.date('bad date', trim: true), isNull);
      expect(RecordValues.date(null, trim: true), isNull);
    });
  });

  test('achievement result decodes mixed rows through the public model', () {
    final result = AchievementEventResult.fromJson(<String, dynamic>{
      'progress': <Object?>[
        <String, dynamic>{'achievementCode': 'one'},
        'skip',
        null,
      ],
    });

    expect(result.progress, hasLength(1));
    expect(result.progress.single.achievementId, 'one');
  });

  test('invite, event and exhibition keep their untrimmed date parsing', () {
    final padded = ' 2026-03-17T00:00:00Z ';

    expect(
      CollabInvite.fromJson(<String, dynamic>{'createdAt': padded}).createdAt,
      isNull,
    );
    expect(
      KubusEvent.fromJson(<String, dynamic>{'createdAt': padded}).createdAt,
      isNull,
    );
    expect(
      Exhibition.fromJson(<String, dynamic>{'createdAt': padded}).createdAt,
      isNull,
    );
  });

  test('presence trims a padded date in the public decoder', () {
    final entry = UserPresenceEntry.fromJson(<String, dynamic>{
      'lastSeenAt': ' 2026-03-17T00:00:00Z ',
    });

    expect(entry.lastSeenAt, DateTime.utc(2026, 3, 17));
  });

  test('institution event projection trims backend date fields', () {
    final event = Event.fromBackendJson(<String, dynamic>{
      'id': 'institution-event',
      'title': 'A public programme',
      'startDate': ' 2026-03-17T00:00:00Z ',
      'endDate': ' 2026-03-18T00:00:00Z ',
      'createdAt': ' 2026-03-16T00:00:00Z ',
    });

    expect(event.startDate, DateTime.utc(2026, 3, 17));
    expect(event.endDate, DateTime.utc(2026, 3, 18));
    expect(event.createdAt, DateTime.utc(2026, 3, 16));
  });

  test('promotion and collectible values keep their individual coercion', () {
    expect(promotionBool(false, fallback: true), isFalse);
    expect(promotionBool(null, fallback: true), isTrue);
    expect(promotionBool('yes'), isTrue);
    expect(promotionBool('no'), isFalse);
    expect(promotionBool('unknown'), isFalse);
    expect(collectibleDouble('12.5'), 12.5);
    expect(collectibleDouble(null), isNull);
    expect(collectibleDouble('bad'), isNull);
    expect(
      CollectibleSeries.fromJson(<String, dynamic>{
        'royaltyPercentage': '8.5',
      }).royaltyPercentage,
      8.5,
    );
    expect(
      Collectible.fromJson(<String, dynamic>{'lastSalePrice': 'bad'})
          .lastSalePrice,
      isNull,
    );
  });

  test('profile achievement JSON keeps its exact saved field set', () {
    final progress = AchievementProgress(
      achievementId: 'find-art',
      currentProgress: 2,
      isCompleted: true,
      completedDate: DateTime.utc(2026, 3, 17),
    );
    const definition = AchievementDefinition(
      code: 'find-art',
      title: 'Find art',
      description: 'Find a work.',
      category: 'discovery',
      rarity: 'common',
    );

    expect(progress.toSaved(), <String, dynamic>{
      'achievementId': 'find-art',
      'currentProgress': 2,
      'isCompleted': true,
      'completedDate': progress.completedDate!.toIso8601String(),
    });
    expect(ProfilePackageJson.definitionToJson(definition), <String, dynamic>{
      'code': 'find-art',
      'title': 'Find art',
      'description': 'Find a work.',
      'category': 'discovery',
      'rarity': 'common',
      'iconKey': null,
      'isPoap': false,
      'isActive': true,
      'seasonId': 'default',
      'requiredCount': 1,
      'eventType': null,
      'metricKey': null,
      'kub8Reward': 0,
    });
  });

  test('marker readers keep the released flag, number and CID forms', () {
    expect(ArtMarker.communityFlag(true), isTrue);
    expect(ArtMarker.communityFlag(' community '), isTrue);
    expect(ArtMarker.communityFlag(0), isFalse);
    expect(ArtMarker.communityFlag(null), isFalse);
    expect(ArtMarker.number('1.25', 0), 1.25);
    expect(ArtMarker.number('bad', 4), 4);
    expect(ArtMarker.normalizedModelCid(' Qm${'a' * 44} '), 'Qm${'a' * 44}');
    expect(ArtMarker.normalizedModelCid('bafybeigdyr'), isNull);
  });

  test('a nested subject spelling is kept and read as it was written', () {
    final metadata = ArtMarker.subjectMetadata(<String, dynamic>{
      'subjectId': null
    }, [
      <String, dynamic>{'subject_id': 'nested'},
    ]);

    expect(metadata, <String, dynamic>{'subject_id': 'nested'});
    final marker = ArtMarker.fromMap(<String, dynamic>{
      'id': 'm',
      'latitude': 46.05,
      'longitude': 14.5,
      'metadata': metadata,
    });
    expect(marker.subjectId, 'nested');
  });

  test('position and bounds comparison keeps the existing tolerances', () {
    const position = LatLng(46.1, 14.5);
    expect(MapViewportUtils.matchesPosition(position, '46.1', null), isTrue);
    expect(
      MapViewportUtils.matchesPosition(position, 46.1000005, 14.5000005),
      isTrue,
    );
    expect(
      MapViewportUtils.matchesPosition(position, 46.1000011, 14.5),
      isFalse,
    );
    expect(MapViewportUtils.matchesPosition(position, 'bad', null), isTrue);

    final bounds = GeoBounds(south: 40, north: 50, west: 170, east: -170);
    expect(
      MapViewportUtils.containsPoint(bounds, const LatLng(45, 179)),
      isTrue,
    );
    expect(
      MapViewportUtils.containsPoint(bounds, const LatLng(45, -179)),
      isTrue,
    );
    expect(
      MapViewportUtils.containsPoint(bounds, const LatLng(45, 0)),
      isFalse,
    );
  });

  test('depicted works use ordered value equality', () {
    // Built at run time, so that identity alone cannot make them equal.
    InstitutionDepictedWork work(String type, String author) =>
        InstitutionDepictedWork(type: type, author: author);
    InstitutionImageAttribution credit(List<String> types) =>
        InstitutionImageAttribution(
          depictedWorks: [for (final type in types) work(type, 'A. Artist')],
        );
    final first = credit(['sculpture', 'mural']);
    final same = credit(['sculpture', 'mural']);

    expect(identical(first, same), isFalse);
    expect(
      identical(first.depictedWorks.first, same.depictedWorks.first),
      isFalse,
    );
    expect(first.depictedWorks.first, same.depictedWorks.first);
    expect(
        first.depictedWorks.first.hashCode, same.depictedWorks.first.hashCode);
    expect(first, same);
    expect(first.hashCode, same.hashCode);
    expect(first, isNot(credit(['mural', 'sculpture'])));
  });
}
