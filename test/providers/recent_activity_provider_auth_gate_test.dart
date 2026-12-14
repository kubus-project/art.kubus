import 'dart:async';

import 'package:art_kubus/providers/recent_activity_provider.dart';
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
    final provider = RecentActivityProvider(backendApiService: api);
    addTearDown(() {
      provider.dispose();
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
}
