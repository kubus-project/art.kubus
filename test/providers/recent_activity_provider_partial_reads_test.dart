import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

const _accountToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsImlkIjoiYWNjb3VudC1hIn0.signature';

UserProfile _profile() => UserProfile(
      id: 'profile-account-a',
      userId: 'account-a',
      walletAddress: '',
      username: 'account-a',
      displayName: 'Account A',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    AccountSessionFixture.start(accountId: 'account-a');
    BackendApiService().setAuthTokenForTesting(_accountToken);
  });

  tearDown(() async {
    BackendApiService().setAuthTokenForTesting(null);
    AccountSessionFixture.end();
    await AccountCacheStore.resetForTesting();
  });

  for (final failedSource in RecentActivityReadSource.values) {
    test('keeps merged activity and retries only failed $failedSource',
        () async {
      var fail = true;
      var notificationReads = 0;
      final reads = <RecentActivityReadSource, int>{
        for (final source in RecentActivityReadSource.values) source: 0,
      };
      final api = BackendApiService();
      api.setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/notifications') {
          notificationReads++;
          reads[RecentActivityReadSource.notifications] = notificationReads;
          if (failedSource == RecentActivityReadSource.notifications && fail) {
            return http.Response(
              '{"error":"unavailable"}',
              503,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{"success":true,"data":[{"id":"remote-row","type":"comment","sender":{"displayName":"Mira"},"payload":{"commentPreview":"Remote result"},"timestamp":"2026-12-24T10:00:00Z"}]}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }));

      Future<List<Map<String, dynamic>>> readLocalNotifications() async {
        reads[RecentActivityReadSource.localNotifications] =
            reads[RecentActivityReadSource.localNotifications]! + 1;
        if (failedSource == RecentActivityReadSource.localNotifications &&
            fail) {
          throw StateError('local notifications unavailable');
        }
        return <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'local-row',
            'type': 'comment',
            'sender': <String, dynamic>{'displayName': 'Mira'},
            'payload': <String, dynamic>{'commentPreview': 'Local result'},
            'timestamp': '2026-12-24T09:00:00Z',
          },
        ];
      }

      Future<Set<String>> readState(String _) async {
        reads[RecentActivityReadSource.readState] =
            reads[RecentActivityReadSource.readState]! + 1;
        if (failedSource == RecentActivityReadSource.readState && fail) {
          throw StateError('read state unavailable');
        }
        return <String>{};
      }

      Future<List<Map<String, dynamic>>> readActions(String _) async {
        reads[RecentActivityReadSource.actions] =
            reads[RecentActivityReadSource.actions]! + 1;
        if (failedSource == RecentActivityReadSource.actions && fail) {
          throw StateError('actions unavailable');
        }
        return <Map<String, dynamic>>[];
      }

      final profile = ProfileProvider()..setCurrentUser(_profile());
      final provider = RecentActivityProvider(
        backendApiService: api,
        localNotificationsReader: readLocalNotifications,
        localReadStateReader: readState,
        recentActionsReader: readActions,
      )..bindProfileProvider(profile);
      addTearDown(() {
        provider.dispose();
        profile.dispose();
      });

      await provider.refresh(force: true);

      expect(
          provider.failedReadSources, <RecentActivityReadSource>{failedSource});
      expect(provider.error, isNotNull);
      expect(provider.activities, isNotEmpty,
          reason: 'successful activity sources remain visible');
      final beforeRetry = Map<RecentActivityReadSource, int>.of(reads);

      fail = false;
      await provider.retryFailedReads();

      expect(provider.failedReadSources, isEmpty);
      expect(provider.error, isNull);
      expect(provider.activities, isNotEmpty);
      for (final source in RecentActivityReadSource.values) {
        expect(
          reads[source],
          beforeRetry[source]! + (source == failedSource ? 1 : 0),
          reason: 'Retry must read only $failedSource',
        );
      }
    });
  }
}
