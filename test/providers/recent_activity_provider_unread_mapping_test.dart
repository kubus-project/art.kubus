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
import 'package:art_kubus/utils/app_language.dart';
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
  return provider.activities.single.description;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => AppLanguage.code = 'en');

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
        'sender': <String, dynamic>{'displayName': 'Alice'},
        'payload': <String, dynamic>{
          'postId': 'post-1',
          'commentPreview': 'Nice artwork!',
        },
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
    expect(provider.activities.map((item) => item.title), [
      AppLocalizationsEn().notificationCommunityCommentTitle,
    ]);
    expect(
      provider.activities.single.description,
      AppLocalizationsEn().notificationCommunityCommentBody(
        AppLocalizationsEn().notificationSomeoneFallback,
      ),
    );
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
        'known notification types use localized copy instead of server text '
        'in $selectedLanguageCode', () async {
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
            'title': 'Server title in English',
            'body': 'Server body in English',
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
          l10n.recentActivitySavedWithoutTitleTitle,
          l10n.recentActivitySavedWithoutTitleDescription,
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
    test(
        'known notification copy preserves human text inside localized copy '
        'in $selectedLanguageCode', () async {
      final l10n = selectedLanguageCode == 'sl'
          ? AppLocalizationsSl()
          : AppLocalizationsEn();
      await storeInAppNotifications([
        {
          'id': 'human-comment',
          'type': 'comment',
          'title': 'Server comment title',
          'body': 'Server comment body',
          'sender': {'displayName': 'Mira'},
          'payload': {'commentPreview': 'A post excerpt'},
          'timestamp': hoursAgo(1),
        },
        {
          'id': 'human-artwork',
          'type': 'discovery',
          'title': 'Server discovery title',
          'body': 'Server discovery body',
          'payload': {'artworkTitle': 'At dusk'},
          'timestamp': hoursAgo(2),
        },
        {
          'id': 'human-event',
          'type': 'ar_event',
          'title': 'Server event title',
          'body': 'Server event body',
          'payload': {'eventTitle': 'Night Walk'},
          'timestamp': hoursAgo(3),
        },
        {
          'id': 'human-achievement',
          'type': 'achievement',
          'title': 'Server achievement title',
          'body': 'Server achievement body',
          'payload': {
            'achievementId': 'first_discovery',
            'title': 'First steps',
          },
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'unknown-achievement',
          'type': 'achievement',
          'title': 'Server achievement title',
          'body': 'Server achievement body',
          'payload': {
            'achievementId': 'backend_milestone',
            'title': 'Backend Milestone',
          },
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'human-like-excerpt',
          'type': 'like',
          'sender': {'displayName': 'Mira'},
          'payload': {
            'targetType': 'post',
            'postExcerpt': 'Unchanged post excerpt',
          },
          'timestamp': hoursAgo(5),
        },
        {
          'id': 'human-share-excerpt',
          'type': 'share',
          'sender': {'displayName': 'Mira'},
          'payload': {'postPreview': 'Unchanged post excerpt'},
          'timestamp': hoursAgo(6),
        },
        {
          'id': 'human-repost-excerpt',
          'type': 'repost',
          'sender': {'displayName': 'Mira'},
          'payload': {'postText': 'Unchanged post excerpt'},
          'timestamp': hoursAgo(7),
        },
        {
          'id': 'human-mention-excerpt',
          'type': 'mention',
          'sender': {'displayName': 'Mira'},
          'payload': {'postContent': 'Unchanged post excerpt'},
          'timestamp': hoursAgo(8),
        },
        {
          'id': 'human-institution',
          'type': 'save',
          'title': 'Server save title',
          'body': 'Server save body',
          'sender': {'displayName': 'Mira'},
          'payload': {
            'targetType': 'institution',
            'targetTitle': 'Galerija Zeleni most',
          },
          'timestamp': hoursAgo(5),
        },
      ]);

      AppLanguage.code = selectedLanguageCode;
      final provider = signedInActivityProvider();
      await provider.refresh(force: true);

      final byId = {for (final item in provider.activities) item.id: item};
      expect(
        byId['human-comment']!.description,
        l10n.notificationCommunityCommentWithTextBody('Mira', 'A post excerpt'),
      );
      expect(
        byId['human-artwork']!.description,
        l10n.notificationArtworkDiscoveredTitleOnlyBody('At dusk'),
      );
      expect(
        byId['human-event']!.description,
        l10n.recentActivityArEventDescription('Night Walk'),
      );
      expect(
        byId['human-achievement']!.description,
        l10n.recentActivityAchievementUnlockedWithTitleDescription(
          l10n.pushAchievementFirstDiscoveryTitle,
        ),
      );
      expect(
        byId['unknown-achievement']!.description,
        l10n.recentActivityAchievementUnlockedDescription,
      );
      expect(
        byId['unknown-achievement']!.description,
        isNot(contains('Backend Milestone')),
      );
      expect(
        byId['human-like-excerpt']!.description,
        l10n.notificationCommunityLikeWithPostTextBody(
          'Mira',
          'Unchanged post excerpt',
        ),
      );
      expect(
        byId['human-share-excerpt']!.description,
        l10n.notificationCommunityShareWithPostTextBody(
          'Mira',
          'Unchanged post excerpt',
        ),
      );
      expect(
        byId['human-repost-excerpt']!.title,
        l10n.notificationCommunityRepostTitle,
      );
      expect(
        byId['human-repost-excerpt']!.description,
        l10n.notificationCommunityRepostWithPostTextBody(
          'Mira',
          'Unchanged post excerpt',
        ),
      );
      expect(
        byId['human-mention-excerpt']!.description,
        l10n.notificationCommunityMentionWithPostTextBody(
          'Mira',
          'Unchanged post excerpt',
        ),
      );
      expect(byId['human-institution']!.title,
          l10n.recentActivitySavedTitle('Galerija Zeleni most'));
      expect(
        byId['human-institution']!.description,
        l10n.recentActivitySavedDescription('Mira', 'Galerija Zeleni most'),
      );
    });
  }

  for (final selectedLanguageCode in <String>['en', 'sl']) {
    test(
        'unknown announcements use only authored or locale-matched copy in '
        '$selectedLanguageCode', () async {
      final l10n = selectedLanguageCode == 'sl'
          ? AppLocalizationsSl()
          : AppLocalizationsEn();
      final localizedTitle = selectedLanguageCode == 'sl'
          ? 'Načrtovano vzdrževanje'
          : 'Planned maintenance';
      final localizedBody = selectedLanguageCode == 'sl'
          ? 'Storitev bo ob polnoči začasno ustavljena.'
          : 'Service will pause at midnight.';
      await storeInAppNotifications([
        {
          'id': 'unlocalized-announcement',
          'type': 'maintenance_notice',
          'title': 'Planned maintenance',
          'body': 'Service will pause at midnight.',
          'timestamp': hoursAgo(1),
        },
        {
          'id': 'user-authored-announcement',
          'type': 'future_announcement',
          'title': 'Generated system heading',
          'body': 'Generated system body',
          'payload': {
            'userAuthoredTitle': 'A note from the artist',
            'postPreview': 'The artist wrote this announcement.',
          },
          'timestamp': hoursAgo(2),
        },
        {
          'id': 'title-only-authored-announcement',
          'type': 'future_announcement',
          'title': 'Generated system heading',
          'payload': {'userAuthoredTitle': 'A note from the artist'},
          'timestamp': hoursAgo(3),
        },
        {
          'id': 'body-only-authored-announcement',
          'type': 'future_announcement',
          'title': 'Generated system heading',
          'payload': {'postPreview': 'The artist wrote this announcement.'},
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'locale-matched-announcement',
          'type': 'locale_notice',
          'locale': selectedLanguageCode,
          'title': localizedTitle,
          'body': localizedBody,
          'timestamp': hoursAgo(3),
        },
        {
          'id': 'machine-labels',
          'type': 'future_notice',
          'title': 'future_notice',
          'body': 'institution',
          'payload': {'targetType': 'institution'},
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'machine-title-only',
          'type': 'another_notice',
          'title': 'pending',
          'body': 'Your application has an update.',
          'payload': {'status': 'pending'},
          'timestamp': hoursAgo(5),
        },
        {
          'id': 'empty-announcement',
          'type': 'future_announcement',
          'payload': <String, dynamic>{},
          'timestamp': hoursAgo(6),
        },
      ]);

      AppLanguage.code = selectedLanguageCode;
      final provider = signedInActivityProvider();
      await provider.refresh(force: true);
      final byId = {for (final item in provider.activities) item.id: item};

      expect(byId['unlocalized-announcement']!.title,
          l10n.recentActivitySystemTitle);
      expect(byId['unlocalized-announcement']!.description,
          l10n.recentActivitySystemFallbackDescription);
      expect(
          byId['user-authored-announcement']!.title, 'A note from the artist');
      expect(byId['user-authored-announcement']!.description,
          'The artist wrote this announcement.');
      expect(
        byId['title-only-authored-announcement']!.title,
        'A note from the artist',
      );
      expect(
        byId['title-only-authored-announcement']!.description,
        l10n.recentActivitySystemFallbackDescription,
      );
      expect(
        byId['body-only-authored-announcement']!.title,
        l10n.recentActivitySystemTitle,
      );
      expect(
        byId['body-only-authored-announcement']!.description,
        'The artist wrote this announcement.',
      );
      expect(byId['locale-matched-announcement']!.title, localizedTitle);
      expect(byId['locale-matched-announcement']!.description, localizedBody);
      expect(byId.containsKey('machine-labels'), isFalse);
      expect(byId['machine-title-only']!.title, l10n.recentActivitySystemTitle);
      expect(byId['machine-title-only']!.description,
          l10n.recentActivitySystemFallbackDescription);
      expect(byId.containsKey('empty-announcement'), isFalse);
    });
  }

  test('unusable notice placeholders do not hide real activity', () async {
    final l10n = AppLocalizationsEn();
    await storeInAppNotifications([
      for (var index = 0; index < 4; index++)
        {
          'id': 'placeholder-$index',
          'type': 'future_notice',
          if (index == 0) 'title': l10n.recentActivitySystemTitle,
          if (index == 0) 'body': l10n.recentActivitySystemFallbackDescription,
          if (index == 1) 'title': 'future_notice',
          if (index == 1) 'body': 'institution',
          if (index == 2) 'payload': <String, dynamic>{},
          'timestamp': hoursAgo(index + 1),
        },
      {
        'id': 'real-announcement',
        'type': 'future_notice',
        'locale': 'en',
        'title': 'Gallery update',
        'body': 'The gallery opens at six.',
        'timestamp': hoursAgo(1),
      },
      {
        'id': 'new-follower',
        'type': 'follow',
        'sender': {'displayName': 'Mira'},
        'timestamp': hoursAgo(5),
      },
    ]);

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);

    expect(provider.activities.map((item) => item.id).toSet(),
        {'new-follower', 'real-announcement'});
    expect(
        provider.activities
            .firstWhere((item) => item.id == 'new-follower')
            .title,
        AppLocalizationsEn().notificationFollowerTitle);
    expect(
        provider.activities
            .firstWhere((item) => item.id == 'real-announcement')
            .title,
        'Gallery update');
  });

  for (final selectedLanguageCode in <String>['en', 'sl']) {
    test('save and archive fallback copy in $selectedLanguageCode', () async {
      await storeInAppNotifications([
        {
          'id': 'save-enum-target',
          'type': 'save',
          'sender': {'displayName': 'Mira'},
          'payload': {'targetType': 'institution'},
          'timestamp': hoursAgo(1),
        },
        {
          'id': 'collab-invite-no-title',
          'type': 'collab_invite',
          'payload': {'inviterName': 'Mira'},
          'timestamp': hoursAgo(2),
        },
        {
          'id': 'archive-started',
          'type': 'nft',
          'payload': {'status': 'started', 'artworkTitle': 'Moon study'},
          'timestamp': hoursAgo(2),
        },
        {
          'id': 'archive-success',
          'type': 'nft',
          'payload': {'status': 'success', 'artworkTitle': 'Moon study'},
          'timestamp': hoursAgo(3),
        },
        {
          'id': 'archive-failed',
          'type': 'nft',
          'payload': {'status': 'failed', 'artworkTitle': 'Moon study'},
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'archive-unknown-status',
          'type': 'nft',
          'payload': {'status': 'pending', 'artworkTitle': 'Moon study'},
          'timestamp': hoursAgo(5),
        },
      ]);

      AppLanguage.code = selectedLanguageCode;
      final provider = signedInActivityProvider();
      await provider.refresh(force: true);
      final l10n = selectedLanguageCode == 'sl'
          ? AppLocalizationsSl()
          : AppLocalizationsEn();
      final byId = {for (final item in provider.activities) item.id: item};

      expect(byId['save-enum-target']!.title,
          l10n.recentActivitySavedWithoutTitleTitle);
      expect(
        byId['save-enum-target']!.description,
        l10n.recentActivitySavedWithoutTitleDescription,
      );
      expect(
        byId['save-enum-target']!.title,
        isNot(contains(l10n.recentActivityFallbackItemTitle)),
      );
      expect(
        byId['collab-invite-no-title']!.description,
        l10n.recentActivityCollaborationInvitedWithoutTitleDescription('Mira'),
      );
      expect(
        byId['collab-invite-no-title']!.description,
        isNot(contains(l10n.recentActivityFallbackItemTitle)),
      );
      expect(byId['archive-started']!.description,
          l10n.recentActivityArchiveObjectStartedDescription('Moon study'));
      expect(byId['archive-success']!.description,
          l10n.recentActivityArchiveObjectSucceededDescription('Moon study'));
      expect(byId['archive-failed']!.description,
          l10n.recentActivityArchiveObjectFailedDescription('Moon study'));
      expect(byId['archive-unknown-status']!.description,
          l10n.recentActivityArchiveObjectFallbackDescription('Moon study'));
      expect(byId['archive-unknown-status']!.description,
          isNot(contains('pending')));
      expect(byId['save-enum-target']!.title, isNot(contains('institution')));
    });
  }

  test('cached local copy is rebuilt in the current language from payload',
      () async {
    await storeInAppNotifications([
      {
        'id': 'cached-auction',
        'type': 'auction',
        'title': 'Auction Update',
        'body': 'Auction started for "Silver study"',
        'payload': {
          'type': 'auction',
          'eventType': 'started',
          'artworkTitle': 'Silver study',
        },
        'timestamp': hoursAgo(1),
      },
      {
        'id': 'cached-ar-event',
        'type': 'ar_event',
        'title': 'AR Event',
        'body': 'AR event live: Night Walk',
        'payload': {'eventTitle': 'Night Walk', 'eventType': 'live'},
        'timestamp': hoursAgo(2),
      },
      {
        'id': 'cached-collaboration',
        'type': 'collaboration',
        'title': 'Collaboration',
        'body': 'Mira invited you to collaborate on "River study"',
        'payload': {
          'type': 'collaboration',
          'eventType': 'invited',
          'projectTitle': 'River study',
          'collaboratorName': 'Mira',
        },
        'timestamp': hoursAgo(3),
      },
      {
        'id': 'cached-invite',
        'type': 'collab_invite',
        'title': 'New invite',
        'body': 'Mira invited you to help manage "Night garden"',
        'payload': {
          'type': 'collab_invite',
          'entityTitle': 'Night garden',
          'inviterName': 'Mira',
        },
        'timestamp': hoursAgo(4),
      },
      {
        'id': 'cached-challenge',
        'type': 'challenge',
        'title': 'Challenge',
        'body': 'New challenge available: Slow walk',
        'payload': {
          'type': 'challenge',
          'eventType': 'available',
          'challengeTitle': 'Slow walk',
        },
        'timestamp': hoursAgo(5),
      },
      {
        'id': 'cached-staking',
        'type': 'staking',
        'title': 'Staking Update',
        'body': 'Your staked tokens are ready to withdraw from North pool',
        'payload': {
          'type': 'staking',
          'eventType': 'unstake_ready',
          'poolName': 'North pool',
        },
        'timestamp': hoursAgo(6),
      },
      {
        'id': 'cached-comment',
        'type': 'comment',
        'title': 'New comment',
        'body': 'Mira: A short post excerpt',
        'sender': {'displayName': 'Mira'},
        'payload': {'commentPreview': 'A short post excerpt'},
        'timestamp': hoursAgo(7),
      },
      {
        'id': 'old-cache-no-payload',
        'type': 'comment',
        'title': 'Old English title',
        'body': 'Old English body',
        'sender': {'displayName': 'Mira'},
        'timestamp': hoursAgo(8),
      },
      {
        'id': 'old-cache-announcement',
        'type': 'future_notice',
        'title': 'Gallery update',
        'body': 'The gallery opens at six.',
        'timestamp': hoursAgo(9),
      },
    ]);

    final provider = signedInActivityProvider();
    await provider.refresh(force: true);
    final english = {for (final item in provider.activities) item.id: item};
    final en = AppLocalizationsEn();
    expect(english['cached-auction']!.description,
        en.recentActivityAuctionStartedDescription('Silver study'));
    expect(english['cached-ar-event']!.description,
        en.recentActivityArEventDescription('Night Walk'));
    expect(
        english['cached-collaboration']!.description,
        en.recentActivityCollaborationInvitedDescription(
            'Mira', 'River study'));
    expect(
        english['cached-invite']!.description,
        en.recentActivityCollaborationInviteDescription(
            'Mira', 'Night garden'));
    expect(english['cached-challenge']!.description,
        en.recentActivityChallengeAvailableDescription('Slow walk'));
    expect(english['cached-staking']!.description,
        en.recentActivityStakingUnstakeReadyDescription('North pool'));
    expect(
        english['cached-comment']!.description,
        en.notificationCommunityCommentWithTextBody(
          'Mira',
          'A short post excerpt',
        ));
    expect(english['old-cache-no-payload']!.title,
        en.notificationCommunityCommentTitle);
    expect(english['old-cache-no-payload']!.description,
        en.notificationCommunityCommentBody('Mira'));
    expect(
        english['old-cache-announcement']!.title, en.recentActivitySystemTitle);
    expect(english['old-cache-announcement']!.description,
        en.recentActivitySystemFallbackDescription);

    AppLanguage.code = 'sl';
    provider.onLanguageChanged();
    final slovenian = {for (final item in provider.activities) item.id: item};
    final sl = AppLocalizationsSl();
    expect(slovenian['cached-auction']!.description,
        sl.recentActivityAuctionStartedDescription('Silver study'));
    expect(slovenian['cached-ar-event']!.description,
        sl.recentActivityArEventDescription('Night Walk'));
    expect(
        slovenian['cached-collaboration']!.description,
        sl.recentActivityCollaborationInvitedDescription(
            'Mira', 'River study'));
    expect(
        slovenian['cached-invite']!.description,
        sl.recentActivityCollaborationInviteDescription(
            'Mira', 'Night garden'));
    expect(slovenian['cached-challenge']!.description,
        sl.recentActivityChallengeAvailableDescription('Slow walk'));
    expect(slovenian['cached-staking']!.description,
        sl.recentActivityStakingUnstakeReadyDescription('North pool'));
    expect(
        slovenian['cached-comment']!.description,
        sl.notificationCommunityCommentWithTextBody(
          'Mira',
          'A short post excerpt',
        ));
    expect(slovenian['old-cache-no-payload']!.title,
        sl.notificationCommunityCommentTitle);
    expect(slovenian['old-cache-no-payload']!.description,
        sl.notificationCommunityCommentBody('Mira'));
    expect(slovenian['old-cache-announcement']!.title,
        sl.recentActivitySystemTitle);
    expect(slovenian['old-cache-announcement']!.description,
        sl.recentActivitySystemFallbackDescription);
  });

  for (final selectedLanguageCode in <String>['en', 'sl']) {
    test(
        'auction, collaboration, challenge and staking omit missing details in '
        '$selectedLanguageCode', () async {
      await storeInAppNotifications([
        {
          'id': 'auction-start-no-title',
          'type': 'auction',
          'payload': {'eventType': 'started'},
          'timestamp': hoursAgo(1),
        },
        {
          'id': 'auction-bid-no-title-zero',
          'type': 'auction',
          'payload': {
            'eventType': 'bid_placed',
            'bidderName': 'Mira',
            'currentBid': 0,
          },
          'timestamp': hoursAgo(2),
        },
        {
          'id': 'auction-bid-no-amount',
          'type': 'auction',
          'payload': {
            'eventType': 'bid_placed',
            'bidderName': 'Mira',
            'artworkTitle': 'Silver study',
          },
          'timestamp': hoursAgo(3),
        },
        {
          'id': 'auction-bid-no-details',
          'type': 'auction',
          'payload': {'eventType': 'bid_placed', 'bidderName': 'Mira'},
          'timestamp': hoursAgo(4),
        },
        {
          'id': 'auction-won-no-title',
          'type': 'auction',
          'payload': {'eventType': 'won'},
          'timestamp': hoursAgo(5),
        },
        {
          'id': 'collaboration-invited-no-title',
          'type': 'collaboration',
          'payload': {'eventType': 'invited', 'collaboratorName': 'Mira'},
          'timestamp': hoursAgo(6),
        },
        {
          'id': 'collaboration-contribution-no-title',
          'type': 'collaboration',
          'payload': {
            'eventType': 'contribution',
            'collaboratorName': 'Mira',
          },
          'timestamp': hoursAgo(7),
        },
        {
          'id': 'collaboration-completed-no-title',
          'type': 'collaboration',
          'payload': {'eventType': 'completed'},
          'timestamp': hoursAgo(8),
        },
        {
          'id': 'challenge-available-no-title',
          'type': 'challenge',
          'payload': {'eventType': 'available'},
          'timestamp': hoursAgo(9),
        },
        {
          'id': 'challenge-progress-distinct-values',
          'type': 'challenge',
          'payload': {
            'eventType': 'progress',
            'challengeTitle': 'Seven Doors',
            'progress': 2,
            'total': 9,
          },
          'timestamp': hoursAgo(10),
        },
        {
          'id': 'challenge-progress-zero-is-present',
          'type': 'challenge',
          'payload': {
            'eventType': 'progress',
            'challengeTitle': 'Seven Doors',
            'progress': 0,
            'total': 9,
          },
          'timestamp': hoursAgo(11),
        },
        {
          'id': 'challenge-progress-missing-total',
          'type': 'challenge',
          'payload': {
            'eventType': 'progress',
            'challengeTitle': 'Seven Doors',
            'progress': 2,
          },
          'timestamp': hoursAgo(12),
        },
        {
          'id': 'staking-reward-no-pool-zero',
          'type': 'staking',
          'payload': {'eventType': 'reward', 'rewardAmount': 0},
          'timestamp': hoursAgo(13),
        },
        {
          'id': 'staking-reward-no-amount',
          'type': 'staking',
          'payload': {'eventType': 'reward', 'poolName': 'North pool'},
          'timestamp': hoursAgo(14),
        },
        {
          'id': 'staking-reward-no-details',
          'type': 'staking',
          'payload': {'eventType': 'reward'},
          'timestamp': hoursAgo(15),
        },
        {
          'id': 'staking-unstake-no-pool',
          'type': 'staking',
          'payload': {'eventType': 'unstake_ready'},
          'timestamp': hoursAgo(16),
        },
        {
          'id': 'staking-pool-update-no-name',
          'type': 'staking',
          'payload': {'eventType': 'pool_update'},
          'timestamp': hoursAgo(17),
        },
      ]);

      AppLanguage.code = selectedLanguageCode;
      final provider = signedInActivityProvider();
      await provider.refresh(force: true);
      final l10n = selectedLanguageCode == 'sl'
          ? AppLocalizationsSl()
          : AppLocalizationsEn();
      final byId = {for (final item in provider.activities) item.id: item};

      expect(
        byId['auction-start-no-title']!.description,
        l10n.recentActivityAuctionStartedWithoutTitleDescription,
      );
      expect(
        byId['auction-bid-no-title-zero']!.description,
        l10n.recentActivityAuctionBidPlacedWithoutTitleDescription('Mira', 0),
      );
      expect(
        byId['auction-bid-no-amount']!.description,
        l10n.recentActivityAuctionBidPlacedWithoutAmountDescription(
          'Mira',
          'Silver study',
        ),
      );
      expect(
        byId['auction-bid-no-details']!.description,
        l10n.recentActivityAuctionBidPlacedWithoutDetailsDescription('Mira'),
      );
      expect(
        byId['auction-won-no-title']!.description,
        l10n.recentActivityAuctionWonWithoutTitleDescription,
      );
      expect(
        byId['collaboration-invited-no-title']!.description,
        l10n.recentActivityCollaborationInvitedWithoutTitleDescription('Mira'),
      );
      expect(
        byId['collaboration-contribution-no-title']!.description,
        l10n.recentActivityCollaborationContributionWithoutTitleDescription(
          'Mira',
        ),
      );
      expect(
        byId['collaboration-completed-no-title']!.description,
        l10n.recentActivityCollaborationCompletedWithoutTitleDescription,
      );
      expect(
        byId['challenge-available-no-title']!.description,
        l10n.recentActivityChallengeAvailableWithoutTitleDescription,
      );
      expect(
        byId['challenge-progress-distinct-values']!.description,
        l10n.recentActivityChallengeProgressDescription('Seven Doors', 2, 9),
      );
      expect(
        byId['challenge-progress-zero-is-present']!.description,
        l10n.recentActivityChallengeProgressDescription('Seven Doors', 0, 9),
      );
      expect(
        byId['challenge-progress-missing-total']!.description,
        l10n.recentActivityChallengeProgressWithoutCountsDescription,
      );
      expect(
        byId['staking-reward-no-pool-zero']!.description,
        l10n.recentActivityStakingRewardWithoutPoolDescription(0),
      );
      expect(
        byId['staking-reward-no-amount']!.description,
        l10n.recentActivityStakingRewardWithoutAmountDescription('North pool'),
      );
      expect(
        byId['staking-reward-no-details']!.description,
        l10n.recentActivityStakingRewardWithoutDetailsDescription,
      );
      expect(
        byId['staking-unstake-no-pool']!.description,
        l10n.recentActivityStakingUnstakeReadyWithoutPoolDescription,
      );
      expect(
        byId['staking-pool-update-no-name']!.description,
        l10n.recentActivityStakingPoolUpdateWithoutNameDescription,
      );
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
        'data': <String, dynamic>{
          'achievementId': 'first_discovery',
          'title': 'Archive work',
          'rewardTokens': 7,
        },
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
    final achievementTitle =
        AppLocalizationsEn().pushAchievementFirstDiscoveryTitle;

    if (!AppConfig.enableWeb3) {
      expect(provider.activities.single.description, achievementTitle);
      return;
    }
    expect(provider.activities.first.description, '+5 KUB8');
    expect(
      provider.activities[1].description,
      AppLocalizationsEn().recentActivityAchievementKub8Description(
        achievementTitle,
        7,
      ),
    );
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
