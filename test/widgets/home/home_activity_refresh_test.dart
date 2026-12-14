import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/home_day_clock.dart';
import 'package:art_kubus/widgets/home/home_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../support/account_session_fixture.dart';

UserProfile _profile() => UserProfile(
      id: 'home-refresh-account',
      userId: 'home-refresh-account',
      walletAddress: '',
      username: 'home_refresh',
      displayName: 'Home refresh',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

class _CountingRecentActivityProvider extends RecentActivityProvider {
  int forcedRefreshes = 0;

  @override
  Future<void> refresh({bool force = false}) async {
    if (force) forcedRefreshes++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountCacheStore.resetForTesting();
    AccountSessionFixture.start(accountId: 'home-refresh-account');
    api = BackendApiService();
    api.setHttpClient(MockClient((_) async => http.Response(
          '{"success":true,"data":[]}',
          200,
          headers: const {'content-type': 'application/json'},
        )));
  });

  tearDown(() async {
    AccountSessionFixture.end();
    await AccountCacheStore.resetForTesting();
    api.setHttpClient(createPlatformHttpClient());
  });

  testWidgets('opening the full Lately list forces a refresh', (tester) async {
    var notificationReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/notifications') notificationReads++;
      return http.Response(
        '{"success":true,"data":[]}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    final profile = ProfileProvider()..setCurrentUser(_profile());
    expect(profile.isSignedIn, isTrue);
    final activity = RecentActivityProvider(backendApiService: api)
      ..bindProfileProvider(profile);
    addTearDown(() {
      activity.dispose();
      profile.dispose();
    });

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<RecentActivityProvider>.value(value: activity),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ActivityScreen(),
      ),
    ));
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();

    expect(notificationReads, 1);
  });

  testWidgets('opening embedded desktop Lately forces a refresh',
      (tester) async {
    final activity = _CountingRecentActivityProvider();
    addTearDown(activity.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<RecentActivityProvider>.value(
        value: activity,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ActivityScreen(embedded: true),
        ),
      ),
    );
    await tester.pump();

    expect(activity.forcedRefreshes, 1);
  });

  test('activity date text changes from same-day to yesterday across midnight',
      () {
    final l10n = AppLocalizationsEn();
    final stamp = DateTime(2026, 12, 12, 23, 15);

    expect(homeTime(l10n, stamp, DateTime(2026, 12, 12, 23, 50)),
        l10n.commonTimeAgoMinutes(35));
    expect(homeTime(l10n, stamp, DateTime(2026, 12, 13, 0, 20)),
        l10n.homeBoardYesterday);
  });

  test('day clock schedules the next local midnight and responds on resume',
      () {
    final now = DateTime(2026, 12, 31, 23, 59);
    final clock = HomeDayClock(now: () => now);
    var changed = 0;
    clock.addListener(() => changed++);

    expect(clock.scheduledBoundaryForTesting, DateTime(2027, 1, 1));
    clock.didResumeForTesting();
    expect(changed, 1);
    clock.dispose();
  });

  test('day clock includes an event zone midnight when it comes first', () {
    tz_data.initializeTimeZones();
    final zone = tz.getLocation('Asia/Tokyo');
    final now = DateTime.utc(2026, 1, 1, 10);
    final clock = HomeDayClock(now: () => now, eventZones: [zone]);

    expect(clock.scheduledBoundaryForTesting, tz.TZDateTime(zone, 2026, 1, 2));
    clock.dispose();
  });
}
