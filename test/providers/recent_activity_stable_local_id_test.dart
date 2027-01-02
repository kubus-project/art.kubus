import 'package:art_kubus/models/user_profile.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:art_kubus/services/recent_activity_read_state_store.dart';
import 'package:art_kubus/utils/app_language.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_notifications_fixture.dart';
import '../support/account_session_fixture.dart';

RecentActivityProvider _provider([String language = 'en']) {
  AppLanguage.code = language;
  AccountSessionFixture.start(accountId: syntheticNotificationAccount);
  final profile = ProfileProvider()
    ..setCurrentUser(UserProfile(
      id: 'profile-stable',
      userId: syntheticNotificationAccount,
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

void _speak(RecentActivityProvider provider, String language) {
  AppLanguage.code = language;
  provider.onLanguageChanged();
}

/// A row as an older build stored it: no id and no sender.
Map<String, dynamic> _legacyRow() => <String, dynamic>{
      'source': 'local_notification',
      'type': 'like',
      'payload': <String, dynamic>{'postId': 'post-9'},
      'timestamp': hoursAgo(1),
    };

class _Language extends ChangeNotifier {
  bool get listened => hasListeners;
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
    AppLanguage.code = 'en';
    BackendApiService().setAuthTokenForTesting(null);
    await AccountCacheStore.resetForTesting();
  });

  test('a stored row without an id maps to the same id in en and sl', () async {
    await storeInAppNotifications([_legacyRow()]);

    final english = _provider('en');
    await english.refresh(force: true);
    final slovenian = _provider('sl');
    await slovenian.refresh(force: true);

    final id = english.activities.single.id;
    expect(slovenian.activities.single.id, id);
    expect(id, isNot(contains('Someone')));
    expect(id, isNot(contains('Nekdo')));
  });

  test('read state survives a language switch without a restart', () async {
    await storeInAppNotifications([_legacyRow()]);
    final provider = _provider('en');
    await provider.refresh(force: true);
    await provider.markAllNotificationsReadLocally();
    expect(provider.activities.single.isRead, isTrue);

    _speak(provider, 'sl');
    expect(provider.activities.single.isRead, isTrue);
    _speak(provider, 'en');
    expect(provider.activities.single.isRead, isTrue);
  });

  test('read state survives a restart in the other language', () async {
    await storeInAppNotifications([_legacyRow()]);
    final first = _provider('en');
    await first.refresh(force: true);
    await first.markAllNotificationsReadLocally();

    final restarted = _provider('sl');
    await restarted.refresh(force: true);
    expect(restarted.activities.single.isRead, isTrue);
  });

  test('a stored row with a named sender keeps its id in both languages',
      () async {
    await storeInAppNotifications([
      {
        ..._legacyRow(),
        'sender': <String, dynamic>{'displayName': 'Mira'},
      },
    ]);
    final english = _provider('en');
    await english.refresh(force: true);
    final slovenian = _provider('sl');
    await slovenian.refresh(force: true);
    expect(slovenian.activities.single.id, english.activities.single.id);
  });

  test('new stored notifications get a distinct, language-free id', () async {
    AccountSessionFixture.start(accountId: syntheticNotificationAccount);
    BackendApiService().setAuthTokenForTesting(syntheticAccountToken());
    final push = PushNotificationService();
    await push.storeInAppNotificationForTesting(type: 'auction');
    await push.storeInAppNotificationForTesting(type: 'auction');

    final rows = await push.getInAppNotifications();
    expect(rows, hasLength(2));
    final ids = rows.map((row) => row['id']).toList();
    expect(ids.every((id) => id is String && id.isNotEmpty), isTrue);
    expect(ids.toSet(), hasLength(2));
    for (final id in ids) {
      expect(id as String, startsWith('local-auction-'));
    }
  });

  for (final (language, word) in <(String, String)>[
    ('en', 'Someone'),
    ('sl', 'Nekdo'),
  ]) {
    test('a row read before the update stays read ($language legacy id)',
        () async {
      final row = _legacyRow();
      await storeInAppNotifications([row]);
      // The id earlier builds gave this row, with the actor word of $language.
      final stamp =
          DateTime.parse(row['timestamp'] as String).toIso8601String();
      await RecentActivityReadStateStore().persistLocalNotificationIds(
        syntheticNotificationAccount,
        <String>{'like-$stamp-$word-post-9'},
      );

      for (final current in ['en', 'sl']) {
        final provider = _provider(current);
        await provider.refresh(force: true);
        expect(provider.activities.single.isRead, isTrue, reason: current);
        expect(provider.activities.single.id, isNot(contains(word)));
      }
    });
  }

  test('a present but unparseable timestamp never changes the id', () async {
    final provider = _provider();
    for (final bad in <Object?>['', 'not-a-time', true, <String, dynamic>{}]) {
      final row = {..._legacyRow(), 'timestamp': bad};
      final first = provider.mapRowForTesting(row)!.id;
      await Future<void>.delayed(const Duration(milliseconds: 3));
      expect(provider.mapRowForTesting(row)!.id, first, reason: '$bad');
    }
    final row = {..._legacyRow()}..remove('timestamp');
    final first = provider.mapRowForTesting(row)!.id;
    await Future<void>.delayed(const Duration(milliseconds: 3));
    expect(provider.mapRowForTesting(row)!.id, first);
  });

  test('id-less rows without a time are told apart by what they stored', () {
    final provider = _provider();
    Map<String, dynamic> row(String title) => {
          'type': 'like',
          'title': title,
          'payload': <String, dynamic>{},
        };
    expect(provider.mapRowForTesting(row('A'))!.id,
        isNot(provider.mapRowForTesting(row('B'))!.id));
  });

  test('id-less rows with the same type and time stay distinct', () async {
    final stamp = hoursAgo(1);
    await storeInAppNotifications([
      {
        'source': 'local_notification',
        'type': 'like',
        'title': 'First',
        'payload': <String, dynamic>{},
        'timestamp': stamp,
      },
      {
        'source': 'local_notification',
        'type': 'like',
        'title': 'Second',
        'payload': <String, dynamic>{},
        'timestamp': stamp,
      },
    ]);
    final provider = _provider();
    await provider.refresh(force: true);
    expect(provider.activities, hasLength(2));
    expect(provider.activities.map((a) => a.id).toSet(), hasLength(2));

    await provider.markAllNotificationsReadLocally();
    final english = provider.activities.map((a) => a.id).toSet();
    final slovenian = _provider('sl');
    await slovenian.refresh(force: true);
    expect(slovenian.activities.map((a) => a.id).toSet(), english);
  });

  test('of two rows that shared one old id only the first keeps its read mark',
      () async {
    final stamp = hoursAgo(1);
    Map<String, dynamic> row(String title) => {
          'source': 'local_notification',
          'type': 'like',
          'title': title,
          'payload': <String, dynamic>{'postId': 'post-9'},
          'timestamp': stamp,
        };
    await storeInAppNotifications([row('First'), row('Second')]);
    final iso = DateTime.parse(stamp).toIso8601String();
    await RecentActivityReadStateStore().persistLocalNotificationIds(
      syntheticNotificationAccount,
      <String>{'like-$iso-Someone-post-9'},
    );

    final provider = _provider();
    await provider.refresh(force: true);
    expect(provider.activities, hasLength(2));
    final firstId = provider.mapRowForTesting(row('First'))!.id;
    final secondId = provider.mapRowForTesting(row('Second'))!.id;
    expect(firstId, isNot(secondId));
    expect(
      {for (final a in provider.activities) a.id: a.isRead},
      {firstId: true, secondId: false},
    );
  });

  test('it listens to one language source at a time, and to none when gone',
      () {
    final first = _Language();
    final second = _Language();
    final provider = RecentActivityProvider()..bindLanguage(first);

    provider.bindLanguage(second);
    expect((first.listened, second.listened), (false, true));

    provider.dispose();
    expect(second.listened, isFalse);
  });
}
