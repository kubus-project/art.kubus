import 'dart:async';

import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountAToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsImlkIjoiYWNjb3VudC1hIn0.signature';
const _accountBToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsImlkIjoiYWNjb3VudC1iIn0.signature';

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

class _AlwaysNewNotifications extends NotificationProvider {
  @override
  bool get hasNew => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  test(
      'refresh keeps local activity flow without hitting backend notifications when signed out',
      () async {
    final requestPaths = <String>[];
    final api = BackendApiService();
    api.setHttpClient(
      MockClient((request) async {
        requestPaths.add(request.url.path);
        return http.Response('Unauthorized', 401);
      }),
    );

    final provider = RecentActivityProvider(
      backendApiService: api,
    );

    await provider.refresh(force: true);

    expect(requestPaths, isEmpty);
    expect(provider.error, isNull);
    expect(provider.activities, isEmpty);
  });

  test('late activity response cannot repopulate state after account reset',
      () async {
    final notificationsStarted = Completer<void>();
    final notifications = Completer<http.Response>();
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/notifications') {
        if (!notificationsStarted.isCompleted) notificationsStarted.complete();
        return notifications.future;
      }
      return http.Response('{}', 404);
    }));
    api.setAuthTokenForTesting(_accountAToken);
    final profile = ProfileProvider()..setCurrentUser(_profile('account-a'));
    final provider = RecentActivityProvider(backendApiService: api)
      ..bindProfileProvider(profile);
    addTearDown(() {
      provider.dispose();
      profile.dispose();
      api.setAuthTokenForTesting(null);
    });

    final pendingRefresh = provider.refresh(force: true);
    await notificationsStarted.future;

    api.setAuthTokenForTesting(_accountBToken);
    AccountIdentity.notifyListenersChanged();
    expect(provider.activities, isEmpty);

    notifications.complete(http.Response(
      '{"data":[{"id":"account-a-notice","type":"comment",'
      '"title":"A only","body":"A activity",'
      '"timestamp":"2026-12-14T00:00:00.000Z"}]}',
      200,
    ));
    await pendingRefresh;

    expect(provider.activities, isEmpty);
    expect(provider.error, isNull);
    expect(provider.isLoading, isFalse);
  });

  test('an identity change without a profile leaves the empty state settled',
      () async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response('{}', 404)));
    final provider = RecentActivityProvider(backendApiService: api);
    addTearDown(() {
      provider.dispose();
      AccountIdentity.resetForTesting();
    });

    await provider.initialize();
    expect(provider.initialized, isTrue);

    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();

    expect(provider.initialized, isTrue);
    expect(provider.activities, isEmpty);
  });

  test('an identity change under a bound profile reloads its activity',
      () async {
    var notificationReads = 0;
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/notifications') {
        notificationReads++;
        return http.Response('{"data":[]}', 200);
      }
      return http.Response('{}', 404);
    }));
    api.setAuthTokenForTesting(_accountAToken);
    AccountIdentity.setAccountKey('account-a');
    final profile = ProfileProvider()..setCurrentUser(_profile('account-a'));
    final provider = RecentActivityProvider(backendApiService: api)
      ..bindProfileProvider(profile);
    addTearDown(() {
      provider.dispose();
      profile.dispose();
      api.setAuthTokenForTesting(null);
      AccountIdentity.resetForTesting();
    });

    await provider.initialize(force: true);
    expect(provider.initialized, isTrue);
    final readsBefore = notificationReads;

    // The session changes while the profile is still the bound one.
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    expect(provider.initialized, isFalse);

    for (var i = 0; i < 50 && !provider.initialized; i++) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(provider.initialized, isTrue);
    expect(notificationReads, greaterThan(readsBefore));
  });

  test('dispose invalidates activity refresh and blocks later requests',
      () async {
    final requestStarted = Completer<void>();
    final responseGate = Completer<http.Response>();
    final requestPaths = <String>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requestPaths.add(request.url.path);
      if (request.url.path == '/api/notifications') {
        if (!requestStarted.isCompleted) requestStarted.complete();
        return responseGate.future;
      }
      return http.Response('{}', 404);
    }));
    api.setAuthTokenForTesting(_accountAToken);
    final profile = ProfileProvider()..setCurrentUser(_profile('account-a'));
    final provider = RecentActivityProvider(backendApiService: api)
      ..bindProfileProvider(profile);
    final pending = provider.refresh(force: true);
    await requestStarted.future;
    var notifications = 0;
    provider.addListener(() => notifications++);
    provider.dispose();
    final notificationsAtDispose = notifications;
    final activitiesAtDispose = provider.activities;
    final loadingAtDispose = provider.isLoading;
    final requestCountAtDispose = requestPaths.length;

    await provider.refresh(force: true);
    responseGate.complete(http.Response(
      '{"data":[{"id":"late-disposed-notice","type":"comment",'
      '"title":"Late","body":"Late activity",'
      '"timestamp":"2026-12-14T00:00:00.000Z"}]}',
      200,
    ));
    await pending;
    await Future<void>.delayed(Duration.zero);

    expect(provider.activities, equals(activitiesAtDispose));
    expect(provider.isLoading, loadingAtDispose);
    expect(notifications, notificationsAtDispose);
    expect(requestPaths, hasLength(requestCountAtDispose));
    profile.dispose();
    api.setAuthTokenForTesting(null);
  });

  test('a scheduled notification refresh does not dispatch after disposal',
      () async {
    final requestPaths = <String>[];
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      requestPaths.add(request.url.path);
      return http.Response('{}', 200);
    }));
    api.setAuthTokenForTesting(_accountAToken);
    final provider = RecentActivityProvider(backendApiService: api);
    final notifications = _AlwaysNewNotifications();
    provider.bindNotificationProvider(notifications);
    provider.dispose();

    await Future<void>.delayed(Duration.zero);
    expect(requestPaths, isEmpty);

    notifications.dispose();
    api.setAuthTokenForTesting(null);
  });
}
