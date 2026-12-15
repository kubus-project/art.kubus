import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json'},
    );

UserProfile _profile(String accountId) => UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: '',
      username: accountId,
      displayName: accountId,
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

Map<String, dynamic> _notice(String id, String title) => {
      'id': id,
      'type': 'comment',
      'title': title,
      'message': title,
      'payload': {'commentPreview': title},
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'isRead': false,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    AccountSessionFixture.end();
    api = BackendApiService();
  });

  tearDown(() async {
    AccountSessionFixture.end();
    await AccountCacheStore.resetForTesting();
    api.setHttpClient(createPlatformHttpClient());
  });

  test('activity is cleared at sign-out and a late previous read is dropped',
      () async {
    final pendingA = Completer<http.Response>();
    final aRequestStarted = Completer<void>();
    String? tokenA;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/notifications') return _json({'data': []});
      if (request.headers['authorization'] == 'Bearer $tokenA') {
        if (!aRequestStarted.isCompleted) aRequestStarted.complete();
        return pendingA.future;
      }
      return _json({
        'data': [_notice('notice-b', 'Account B')]
      });
    }));

    AccountSessionFixture.start(accountId: 'account-a');
    tokenA = api.getAuthToken();
    final profile = ProfileProvider()..setCurrentUser(_profile('account-a'));
    final activity = RecentActivityProvider(backendApiService: api)
      ..bindProfileProvider(profile);
    addTearDown(() {
      activity.dispose();
      profile.dispose();
    });

    final readA = activity.refresh(force: true);
    await aRequestStarted.future;

    AccountSessionFixture.end();
    expect(profile.isSignedIn, isFalse);
    expect(activity.activities, isEmpty);

    AccountSessionFixture.start(accountId: 'account-b');
    profile.setCurrentUser(_profile('account-b'));
    expect(activity.activities, isEmpty);

    pendingA.complete(_json({
      'data': [_notice('notice-a', 'Account A')]
    }));
    await readA;
    await activity.refresh(force: true);

    final l10n = AppLocalizationsEn();
    expect(activity.activities.single.title,
        l10n.notificationCommunityCommentTitle);
    expect(
      activity.activities.single.description,
      l10n.notificationCommunityCommentWithTextBody(
        l10n.notificationSomeoneFallback,
        'Account B',
      ),
    );
  });
}
