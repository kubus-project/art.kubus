import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/recent_activity_read_state_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/account_notifications_fixture.dart';
import '../support/account_session_fixture.dart';

RecentActivityProvider signedInActivityProvider({
  String accountId = syntheticNotificationAccount,
}) {
  AccountSessionFixture.start(accountId: accountId);
  final profile = ProfileProvider()
    ..setCurrentUser(UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: 'test-account',
      displayName: 'Test account',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));
  final provider = RecentActivityProvider()..bindProfileProvider(profile);
  addTearDown(() {
    provider.dispose();
    profile.dispose();
  });
  return provider;
}

Future<String> _likeDescriptionFor({
  required String selectedLanguageCode,
  required String notificationId,
  String? targetType,
}) async {
  final platformLanguageCode = selectedLanguageCode == 'en' ? 'sl' : 'en';
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.platformDispatcher.localeTestValue = ui.Locale(platformLanguageCode);
  addTearDown(binding.platformDispatcher.clearLocaleTestValue);

  await storeInAppNotifications([
    <String, dynamic>{
      'id': notificationId,
      'type': 'like',
      'sender': <String, dynamic>{'displayName': 'Mira'},
      'payload': <String, dynamic>{
        if (targetType != null) 'targetType': targetType,
      },
      'timestamp': hoursAgo(1),
    },
  ]);

  final appLocale = LocaleProvider();
  await appLocale.setLanguageCode(selectedLanguageCode);
  addTearDown(appLocale.dispose);

  final provider = signedInActivityProvider();
  await provider.refresh(force: true);
  provider.setLanguageCode(appLocale.languageCode);
  return provider.activities.single.description;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"success":true,"data":[]}',
          200,
          headers: const {'content-type': 'application/json'},
        )));
  });

  tearDown(() async {
    BackendApiService().setAuthTokenForTesting(null);
    await AccountCacheStore.resetForTesting();
  });

  test('in-app notifications default to unread when no read flags are present',
      () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'comment',
        'title': 'New comment',
        'body': 'Alice: Nice artwork!',
        'payload': <String, dynamic>{'postId': 'post-1'},
        'timestamp': hoursAgo(2),
      },
    ]);

    final provider = signedInActivityProvider();

    await provider.refresh(force: true);

    expect(provider.activities, hasLength(1));
    expect(provider.unreadActivities, hasLength(1));
    expect(provider.activities.first.isRead, isFalse);
    expect(provider.activities.first.description, 'Alice: Nice artwork!');
  });

  test('a failed notification read leaves an error with no local rows',
      () async {
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"error":"unavailable"}',
          503,
          headers: const {'content-type': 'application/json'},
        )));

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);

    expect(provider.activities, isEmpty);
    expect(provider.error, isNotNull);
  });

  test('failed notification read keeps local rows and preserves the error',
      () async {
    await storeInAppNotifications([
      {
        'id': 'cached-notice',
        'type': 'comment',
        'title': 'Cached comment',
        'body': 'A cached update',
        'payload': <String, dynamic>{},
        'timestamp': hoursAgo(1),
      },
    ]);
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"error":"unavailable"}',
          503,
          headers: const {'content-type': 'application/json'},
        )));

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);

    expect(provider.error, isNotNull);
    expect(provider.activities.map((item) => item.title), ['Cached comment']);
    expect(provider.activities.single.isRead, isFalse);
  });

  test('local notification read state survives provider recreation per account',
      () async {
    final local = <Map<String, dynamic>>[
      {
        'id': 'local-read-one',
        'type': 'comment',
        'title': 'Private local notice',
        'body': 'A local update',
        'payload': <String, dynamic>{},
        'timestamp': hoursAgo(1),
      },
    ];
    await storeInAppNotifications(local);

    final first = signedInActivityProvider();
    await first.refresh(force: true);
    expect(first.activities.single.isRead, isFalse);

    await first.markAllNotificationsReadLocally();
    expect(first.activities.single.isRead, isTrue);

    final restarted = signedInActivityProvider();
    await restarted.refresh(force: true);
    expect(restarted.activities.single.isRead, isTrue);

    final otherAccount = signedInActivityProvider(accountId: 'another-account');
    await AccountCacheStore.write(
      'in_app_notifications',
      local,
      account: AccountCacheStore.owner,
      generation: AccountCacheStore.generation,
    );
    await otherAccount.refresh(force: true);
    expect(otherAccount.activities.single.id, 'local-read-one');
    expect(otherAccount.activities.single.isRead, isFalse);
  });

  test('oversized stored read state keeps only the first 500 IDs', () async {
    signedInActivityProvider();
    final storedIds = List<String>.generate(750, (index) => 'local-$index');
    await AccountCacheStore.write(
      'recent_activity_local_notification_read_v1',
      storedIds,
      account: syntheticNotificationAccount,
      generation: AccountCacheStore.generation,
    );

    final readIds = await RecentActivityReadStateStore()
        .readLocalNotificationIds(syntheticNotificationAccount);

    expect(readIds, hasLength(500));
    expect(readIds, storedIds.take(500).toSet());
    expect(readIds, isNot(contains('local-500')));
  });

  for (final selectedLanguageCode in <String>['en', 'sl']) {
    test(
        'missing activity titles and messages use selected $selectedLanguageCode '
        'with the other platform locale', () async {
      final platformLanguageCode = selectedLanguageCode == 'en' ? 'sl' : 'en';
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.platformDispatcher.localeTestValue =
          ui.Locale(platformLanguageCode);
      addTearDown(binding.platformDispatcher.clearLocaleTestValue);

      const notificationTypes = <String>[
        'like',
        'comment',
        'discovery',
        'reward',
        'follow',
        'share',
        'mention',
        'nft',
        'ar',
        'save',
        'achievement',
        'system',
      ];
      await storeInAppNotifications([
        for (final type in notificationTypes)
          <String, dynamic>{
            'id': 'missing-copy-$type',
            'type': type,
            'sender': <String, dynamic>{'displayName': 'Mira'},
            'payload': <String, dynamic>{},
            'timestamp': hoursAgo(1),
          },
      ]);

      final appLocale = LocaleProvider();
      await appLocale.setLanguageCode(selectedLanguageCode);
      final provider = signedInActivityProvider();
      addTearDown(() {
        appLocale.dispose();
      });

      await provider.refresh(force: true);
      provider.setLanguageCode(appLocale.languageCode);

      final AppLocalizations l10n = selectedLanguageCode == 'sl'
          ? AppLocalizationsSl()
          : AppLocalizationsEn();
      final expected = <String, (String, String)>{
        'like': (
          l10n.notificationCommunityLikeTitle,
          l10n.notificationCommunityLikeBody('Mira'),
        ),
        'comment': (
          l10n.notificationCommunityCommentTitle,
          l10n.notificationCommunityCommentBody('Mira'),
        ),
        'discovery': (
          l10n.notificationArtworkDiscoveredTitle,
          l10n.recentActivityArtworkDiscoveredFallbackDescription,
        ),
        'reward': (
          l10n.recentActivityRecognitionRecordedTitle,
          l10n.recentActivityNewRecognitionDescription,
        ),
        'follow': (
          l10n.notificationFollowerTitle,
          l10n.notificationFollowerBody('Mira'),
        ),
        'share': (
          l10n.notificationCommunityShareTitle,
          l10n.notificationCommunityShareBody('Mira'),
        ),
        'mention': (
          l10n.notificationCommunityMentionTitle,
          l10n.notificationCommunityMentionBody('Mira'),
        ),
        'nft': (
          l10n.recentActivityArchiveObjectUpdateTitle,
          l10n.recentActivityArchiveObjectFallbackDescription(
            l10n.recentActivityFallbackArtworkTitle,
          ),
        ),
        'ar': (
          l10n.recentActivityArEventTitle,
          l10n.recentActivityArFallbackDescription,
        ),
        'save': (
          l10n.recentActivitySavedTitle(
            l10n.recentActivityFallbackItemTitle,
          ),
          l10n.recentActivitySavedDescription(
            'Mira',
            l10n.recentActivityFallbackItemTitle,
          ),
        ),
        'achievement': (
          l10n.recentActivityAchievementUnlockedTitle,
          l10n.recentActivityAchievementUnlockedDescription,
        ),
        'system': (
          l10n.recentActivitySystemTitle,
          l10n.recentActivitySystemFallbackDescription,
        ),
      };

      expect(provider.activities, hasLength(notificationTypes.length));
      for (final type in notificationTypes) {
        final activity = provider.activities
            .singleWhere((item) => item.id == 'missing-copy-$type');
        expect(activity.title, expected[type]!.$1, reason: 'type=$type title');
        expect(activity.description, expected[type]!.$2,
            reason: 'type=$type message');
      }
    });
  }

  for (final selectedLanguageCode in <String>['en', 'sl']) {
    group('like target copy ($selectedLanguageCode)', () {
      test('comment target uses exact localized sentence', () async {
        final description = await _likeDescriptionFor(
          selectedLanguageCode: selectedLanguageCode,
          notificationId: 'like-comment-$selectedLanguageCode',
          targetType: 'comment',
        );

        expect(
          description,
          selectedLanguageCode == 'sl'
              ? 'Mira: všeček za tvoj komentar'
              : 'Mira liked your comment',
        );
      });

      test('artwork target uses exact localized sentence', () async {
        final description = await _likeDescriptionFor(
          selectedLanguageCode: selectedLanguageCode,
          notificationId: 'like-artwork-$selectedLanguageCode',
          targetType: 'artwork',
        );

        expect(
          description,
          selectedLanguageCode == 'sl'
              ? 'Mira: všeček za tvojo umetnino'
              : 'Mira liked your artwork',
        );
      });

      test('other target types never leak a raw type label', () async {
        const unknownType = 'untranslated-target-label';
        final description = await _likeDescriptionFor(
          selectedLanguageCode: selectedLanguageCode,
          notificationId: 'like-other-$selectedLanguageCode',
          targetType: unknownType,
        );

        expect(
          description,
          selectedLanguageCode == 'sl'
              ? 'Mira: všeček za tvojo vsebino'
              : 'Mira liked something of yours',
        );
        expect(description, isNot(contains(unknownType)));
      });

      test('post and missing target type keep the existing post sentence',
          () async {
        final postDescription = await _likeDescriptionFor(
          selectedLanguageCode: selectedLanguageCode,
          notificationId: 'like-post-$selectedLanguageCode',
          targetType: 'post',
        );
        final missingTypeDescription = await _likeDescriptionFor(
          selectedLanguageCode: selectedLanguageCode,
          notificationId: 'like-missing-type-$selectedLanguageCode',
        );
        final expected = selectedLanguageCode == 'sl'
            ? 'Mira: všeček za tvojo objavo'
            : 'Mira liked your post';

        expect(postDescription, expected);
        expect(missingTypeDescription, expected);
      });
    });
  }

  test('stored AR and server events keep their own IDs through refresh',
      () async {
    await storeInAppNotifications([
      for (final (i, fields) in [
        {
          'payload': {
            'type': 'ar_event',
            'eventId': 'Event42',
            'actionUrl': 'app://ar_event/Event42'
          }
        },
        {'eventId': 'Event43'},
        {
          'artworkId': 'Other',
          'sender': {'id': 'Actor'}
        },
      ].indexed)
        {
          'id': 'notice-$i',
          'title': 'event $i',
          'body': 'message',
          'type': 'ar_event',
          'timestamp': hoursAgo(i + 1),
          ...fields,
        },
    ]);
    final provider = signedInActivityProvider();
    await provider.refresh(force: true);
    expect(provider.activities.map((item) {
      final destination = AppDestination.resolve(item);
      return (destination.kind, destination.id);
    }),
        unorderedEquals([
          (AppDestination.event, 'Event42'),
          (AppDestination.event, 'Event43'),
          (AppDestination.event, null),
        ]));
  });

  test('stored push payloads and server links use the same destinations',
      () async {
    final blocked = [
      'app://rewards',
      'app://trade/123',
      'app:///wallet',
      'app://auction/id',
      'app://staking',
      '/nfts/example'
    ];
    final allowed = ['app://wallet/availability-node', 'app://artwork/123'];
    await storeInAppNotifications([
      for (final (i, url) in [...blocked, ...allowed].indexed)
        {
          'id': 'link-$i',
          'type': 'system',
          'title': url,
          'body': 'message',
          'timestamp': hoursAgo(i + 1),
          if (i.isEven)
            'payload': {'actionUrl': url}
          else
            'data': {'action_url': url}
        },
    ]);
    final provider = signedInActivityProvider();
    await provider.refresh(force: true);
    expect(provider.activities.map((a) => a.actionUrl),
        unorderedEquals([if (AppConfig.enableWeb3) ...blocked, ...allowed]));
  });

  test('explicit read flag still takes precedence for in-app notifications',
      () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'reward',
        'title': 'Recognition recorded',
        'body': 'New recognition',
        'payload': <String, dynamic>{
          'amount': 10,
          'actionUrl': 'app://artwork/1'
        },
        'timestamp': hoursAgo(1),
        'isRead': true,
      },
    ]);

    final provider = signedInActivityProvider();

    await provider.refresh(force: true);

    expect(provider.activities, hasLength(1));
    expect(provider.unreadActivities, isEmpty);
    expect(provider.activities.first.isRead, isTrue);
  });

  test('generic reward amount is not presented as KUB8', () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'reward',
        'title': 'Recognition recorded',
        'data': <String, dynamic>{'amount': 5, 'actionUrl': 'app://artwork/1'},
        'timestamp': hoursAgo(1),
      },
    ]);

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);

    expect(provider.activities.single.description, 'You have new recognition');
    expect(provider.activities.single.description, isNot(contains('KUB8')));
  });

  test('explicit KUB8 reward and achievement remain correctly denominated',
      () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'reward',
        'data': <String, dynamic>{'amount': 5, 'currency': 'KUB8'},
        'timestamp': hoursAgo(1),
      },
      <String, dynamic>{
        'type': 'achievement',
        'data': <String, dynamic>{'title': 'Archive work', 'rewardTokens': 7},
        'timestamp': hoursAgo(2),
      },
      <String, dynamic>{
        'type': 'kub8',
        'data': <String, dynamic>{'amount': 3},
        'timestamp': hoursAgo(3),
      },
    ]);

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);

    if (!AppConfig.enableWeb3) {
      expect(provider.activities.single.description, 'Archive work');
      return;
    }
    expect(provider.activities.first.description, '+5 KUB8');
    expect(provider.activities[1].description, 'Archive work (+7 KUB8)');
    expect(provider.activities.last.description, '+3 KUB8');
  });

  test('another account never sees a signed-in account\'s notifications',
      () async {
    await storeInAppNotifications(<Map<String, dynamic>>[
      <String, dynamic>{
        'type': 'comment',
        'title': 'New comment',
        'body': 'Private to the first account',
        'timestamp': hoursAgo(1),
      },
    ]);
    BackendApiService().setAuthTokenForTesting(null);

    final provider = signedInActivityProvider(accountId: 'another-account');
    await provider.refresh(force: true);

    expect(provider.activities, isEmpty);
  });
}
