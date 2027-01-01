import 'package:art_kubus/models/promotion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profileTargetId keeps profile ids and profile-backed institution ids',
      () {
    final profileItem = HomeRailItem.fromJson(<String, dynamic>{
      'id': 'wallet-artist-1',
      'entityType': 'profile',
      'title': 'Artist',
    });
    final institutionProfileItem = HomeRailItem.fromJson(<String, dynamic>{
      'id': 'wallet-institution-1',
      'entityType': 'institution',
      'title': 'Institution Profile',
    });

    expect(profileItem.profileTargetId, 'wallet-artist-1');
    expect(institutionProfileItem.profileTargetId, 'wallet-institution-1');
  });

  test('profileTargetId does not treat institution UUIDs as profile wallets',
      () {
    final institutionItem = HomeRailItem.fromJson(<String, dynamic>{
      'id': '108b0fff-0514-4acc-a508-465e7aa97b87',
      'entityType': 'institution',
      'title': 'Institution Entity',
    });

    expect(institutionItem.profileTargetId, isNull);
    expect(institutionItem.hasProfileTarget, isFalse);
  });

  test('artwork creator getters expose creator identity fields', () {
    final artworkItem = HomeRailItem.fromJson(<String, dynamic>{
      'id': 'art-1',
      'entityType': 'artwork',
      'title': 'Promoted Artwork',
      'subtitle': 'Ada Lovelace',
      'artistName': 'Ada Lovelace',
      'creatorDisplayName': 'Ada Lovelace',
      'creatorUsername': 'ada',
      'creatorWalletAddress': 'wallet-artist-1',
    });

    expect(artworkItem.creatorDisplayName, 'Ada Lovelace');
    expect(artworkItem.creatorArtistName, 'Ada Lovelace');
    expect(artworkItem.creatorUsername, 'ada');
    expect(artworkItem.creatorWalletAddress, 'wallet-artist-1');
    expect(artworkItem.creatorTargetId, 'wallet-artist-1');
  });

  test('home opening parses all seven public page kinds', () {
    final kinds = <String, HomeOpeningEntityType>{
      'artwork': HomeOpeningEntityType.artwork,
      'profile': HomeOpeningEntityType.profile,
      'institution': HomeOpeningEntityType.institution,
      'event': HomeOpeningEntityType.event,
      'exhibition': HomeOpeningEntityType.exhibition,
      'collection': HomeOpeningEntityType.collection,
      'post': HomeOpeningEntityType.post,
    };

    for (final entry in kinds.entries) {
      final opening = HomeOpeningRecord.tryParse(<String, Object?>{
        'entityType': entry.key,
        'id': 'public-${entry.key}',
        'title': 'A public record',
        'imageUrl': '/uploads/${entry.key}.jpg',
      });
      expect(opening?.entityType, entry.value, reason: entry.key);
      expect(opening?.id, 'public-${entry.key}', reason: entry.key);
      expect(opening?.imageUrl, '/uploads/${entry.key}.jpg', reason: entry.key);
    }
  });

  test('home opening rejects unknown or broken public record shapes', () {
    final invalid = <Object?>[
      null,
      'artwork',
      <Object?>['artwork'],
      <String, Object?>{'entityType': 'promotion'},
      <String, Object?>{
        'entityType': 'artwork',
        'title': 'No stable id',
        'imageUrl': '/uploads/art.jpg',
      },
      <String, Object?>{
        'entityType': 'artwork',
        'id': 'art-1',
        'imageUrl': '/uploads/art.jpg',
      },
      <String, Object?>{
        'entityType': 'artwork',
        'id': 'art-1',
        'title': 'No picture',
      },
      <String, Object?>{
        'entityType': 'artwork',
        'id': 'art-1',
        'title': <String, Object?>{'unexpected': 'object'},
        'imageUrl': '/uploads/art.jpg',
      },
      <String, Object?>{
        'entityType': 'artwork',
        'id': 'art-1',
        'title': 'No usable picture value',
        'imageUrl': <String, Object?>{'url': '/uploads/art.jpg'},
      },
      <String, Object?>{
        'entityType': 'profile',
        'id': 'profile-1',
        'title': '11111111111111111111111111111111',
        'imageUrl': '/uploads/profile.jpg',
      },
    ];

    for (final value in invalid) {
      expect(HomeOpeningRecord.tryParse(value), isNull, reason: '$value');
    }
  });

  test('image-only posts keep their kind fallback without inventing a title',
      () {
    final opening = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'post',
      'id': 'post-1',
      'title': '  ',
      'imageUrl': '/uploads/post.jpg',
      'authorName': 'Maja',
    });

    expect(opening, isNotNull);
    expect(opening?.title, 'Maja');
    expect(opening?.authorName, 'Maja');
  });

  test('opening keeps decoded size and only marks a supplied event clock', () {
    final event = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'event',
      'id': 'event-1',
      'title': 'A public event',
      'imageUrl': '/uploads/event.jpg',
      'imageWidth': 1200,
      'imageHeight': 900,
      'startsAt': '2026-05-02T15:00:00.000Z',
    });
    final dateOnly = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'event',
      'id': 'event-2',
      'title': 'A date only',
      'imageUrl': '/uploads/event.jpg',
      'startsAt': '2026-05-02',
    });

    expect(event?.imageWidth, 1200);
    expect(event?.imageHeight, 900);
    final clock = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'event',
      'id': 'event-3',
      'title': 'An evening in Ljubljana',
      'imageUrl': '/uploads/event.jpg',
      'startsAt': '2026-05-02T17:00:00.000Z',
      'timeZone': 'Europe/Ljubljana',
    });
    final days = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'exhibition',
      'id': 'exhibition-1',
      'title': 'Days only',
      'imageUrl': '/uploads/exhibition.jpg',
      'startsAt': '2026-05-02',
      'endsAt': '2026-06-14',
    });

    final midnight = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'event',
      'id': 'event-midnight',
      'title': 'New year on the square',
      'imageUrl': '/uploads/event.jpg',
      'startsAt': '2026-12-31T23:00:00.000Z',
      'timeZone': 'Europe/Ljubljana',
    });

    expect(event?.startsAtHasTime, isTrue);
    expect(dateOnly?.startsAtHasTime, isFalse);
    expect(midnight?.startsAt?.hour, 0);
    expect(midnight?.startsAtHasTime, isTrue);
    // The hour at the place, as on the event's own page.
    expect(clock?.startsAt?.hour, 19);
    expect(clock?.startsAtHasTime, isTrue);
    expect(days?.startsAt, DateTime.utc(2026, 5, 2));
    expect(days?.endsAt, DateTime.utc(2026, 6, 14));
    expect(days?.startsAtHasTime, isFalse);
  });

  test('post author identities are retained for the account block list', () {
    final post = HomeOpeningRecord.tryParse(<String, Object?>{
      'entityType': 'post',
      'id': 'post-1',
      'title': 'A public post',
      'imageUrl': '/uploads/post.jpg',
      'authorUserId': '108b0fff-0514-4acc-a508-465e7aa97b87',
      'walletAddress': 'wallet-public-author',
    });

    expect(post?.authorId, '108b0fff-0514-4acc-a508-465e7aa97b87');
    expect(post?.authorWallet, 'wallet-public-author');
  });

  test('a missing or null opening leaves the rails response unchanged', () {
    final missing = HomeRailsResponse.fromJson(<String, Object?>{
      'data': <String, Object?>{'locale': 'en', 'rails': <Object?>[]},
    });
    final explicitNull = HomeRailsResponse.fromJson(<String, Object?>{
      'data': <String, Object?>{
        'locale': 'en',
        'rails': <Object?>[],
        'opening': null,
      },
    });

    expect(missing.opening, isNull);
    expect(explicitNull.opening, isNull);
    expect(missing.locale, explicitNull.locale);
    expect(missing.rails, explicitNull.rails);
  });
}
