import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/island_harness.dart' show islandReads;

class _FollowingNavigatorObserver extends NavigatorObserver {
  MaterialPageRoute<dynamic>? latest;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is MaterialPageRoute<dynamic>) latest = route;
  }
}

class _ListProvider extends HomeFollowingProvider {
  _ListProvider(this.post);
  final CommunityPost post;

  @override
  HomeFollowingState<CommunityPost> get posts =>
      HomeFollowingState(HomeFollowingStatus.ready, items: [post]);

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events =>
      const HomeFollowingState(HomeFollowingStatus.empty);
}

class _StatusProvider extends HomeFollowingProvider {
  _StatusProvider(this.postStatus, this.eventStatus, this.onRetry);
  final HomeFollowingStatus postStatus;
  final HomeFollowingStatus eventStatus;
  final VoidCallback onRetry;

  @override
  bool get isFollowingEnabled => true;

  @override
  HomeFollowingState<CommunityPost> get posts => HomeFollowingState(postStatus);

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events =>
      HomeFollowingState(eventStatus);

  @override
  Future<void> loadMorePosts() async => onRetry();

  @override
  Future<void> loadMoreEvents() async => onRetry();
}

void _noop() {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  Future<void> pumpFollowing(
    WidgetTester tester, {
    required HomeFollowingStatus postStatus,
    required HomeFollowingStatus eventStatus,
    required VoidCallback onCommunity,
    required VoidCallback onRetry,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(ChangeNotifierProvider<HomeFollowingProvider>(
      create: (_) => _StatusProvider(postStatus, eventStatus, onRetry),
      child: MaterialApp(
        locale: locale,
        theme: ThemeData.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routes: {
          '/sign-in': (context) => const Scaffold(body: Text('Sign-in route')),
        },
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeFollowingSection(onOpenCommunity: onCommunity),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets(
      'each Following list post control opens its corresponding detail action',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final post = CommunityPost(
        id: 'test-post',
        content: 'Fixture post',
        timestamp: DateTime.utc(2026, 12, 9));
    final observer = _FollowingNavigatorObserver();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeFollowingProvider>(
            create: (_) => _ListProvider(post)),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
        ...islandReads(person: true),
      ],
      child: MaterialApp(
        navigatorObservers: [observer],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const HomeFollowingListScreen(onOpenCommunity: _noop),
      ),
    ));
    await tester.pump();
    final finder = find.byType(CommunityPostCard);
    final card = tester.widget<CommunityPostCard>(finder);
    final context = tester.element(finder);
    for (final (callback, action) in [
      (card.onToggleLike, PostDetailInitialAction.like),
      (card.onOpenComments, PostDetailInitialAction.comment),
      (card.onRepost, PostDetailInitialAction.repost),
      (card.onShare, PostDetailInitialAction.share),
      (card.onToggleBookmark, PostDetailInitialAction.bookmark),
    ]) {
      expect(callback, isNotNull, reason: action.name);
      callback!();
      final route = observer.latest!;
      final detail = route.builder(context) as PostDetailScreen;
      expect(detail.post, same(post));
      expect(detail.initialAction, action);
      Navigator.of(context).removeRoute(route);
    }
    await tester.pumpAndSettle();
  });

  for (final (language, size) in [
    ('en', const Size(1440, 900)),
    ('sl', const Size(390, 844)),
  ]) {
    testWidgets('guest receives no Following shell in $language',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpFollowing(
        tester,
        postStatus: HomeFollowingStatus.guest,
        eventStatus: HomeFollowingStatus.guest,
        onCommunity: () {},
        onRetry: () {},
        locale: Locale(language),
      );

      expect(find.byType(HomeMessage), findsNothing);
      expect(find.byType(CommunityPostCard), findsNothing);
      expect(find.text('Sign-in route'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty lists stay distinct from hidden and retryable failures',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retries = 0;
    await pumpFollowing(
      tester,
      postStatus: HomeFollowingStatus.empty,
      eventStatus: HomeFollowingStatus.failure,
      onCommunity: () {},
      onRetry: () => retries++,
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeFollowingSection)))!;
    expect(find.text(l10n.desktopCommunityEmptyFollowingTitle), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonSomethingWentWrong), findsNothing);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    expect(retries, 1);
  });

  testWidgets('disabled event feed is represented without a retry action',
      (tester) async {
    await pumpFollowing(
      tester,
      postStatus: HomeFollowingStatus.empty,
      eventStatus: HomeFollowingStatus.hidden,
      onCommunity: () {},
      onRetry: () {},
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeFollowingSection)))!;
    expect(find.text(l10n.desktopCommunityEmptyFollowingTitle), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Sign in'), findsNothing);
  });

  testWidgets('Home opens the Following view and continues the event cursor',
      (tester) async {
    // The loading marks move for as long as nothing has answered.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    final api = BackendApiService();
    final provider = HomeFollowingProvider(api: api);
    addTearDown(() {
      provider.dispose();
      api
        ..setAuthTokenForTesting(null)
        ..setHttpClient(http.Client());
    });
    final eventCursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      final isEvent = request.url.path == '/api/institutions/following/events';
      final cursor = request.url.queryParameters['cursor'];
      if (isEvent) {
        expect(request.url.queryParameters['period'], 'thisWeek');
        eventCursors.add(cursor);
      }
      return http.Response(
        jsonEncode({
          'success': true,
          if (isEvent)
            'events': [
              {
                'id': cursor == null ? 'opening' : 'talk',
                'title': cursor == null ? 'Opening' : 'Gallery talk',
                'startsAt': '2030-01-10T14:00:00Z',
                'timeZone': 'Europe/Ljubljana',
                'scheduleStatus': 'scheduled',
                'venue': {'id': 'venue', 'name': 'Gallery venue'},
                'organizers': [],
                'followedInstitutionIds': ['venue'],
              },
            ]
          else
            'data': [],
          'pagination': {
            'nextCursor': isEvent && cursor == null ? 'next' : null
          },
        }),
        200,
      );
    }));

    await tester.runAsync(() async {
      final ready = Completer<void>();
      void listener() {
        if (!ready.isCompleted &&
            provider.events.status == HomeFollowingStatus.ready) {
          ready.complete();
        }
      }

      provider.addListener(listener);
      api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'viewer'));
      provider.initialize();
      try {
        await ready.future.timeout(const Duration(seconds: 3));
      } finally {
        provider.removeListener(listener);
      }
    });
    var communityOpens = 0;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
        ...islandReads(person: true),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeFollowingSection(
              onOpenCommunity: () => communityOpens++,
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
        'Following');
    expect(find.textContaining('Gallery venue'), findsOneWidget);
    final more = find.text('Show more');
    await tester.ensureVisible(more);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(more);
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(find.text('Gallery talk'), findsOneWidget);
    expect(eventCursors, [null, 'next']);
    expect(communityOpens, 0);
  });

  testWidgets('account revocation removes both rendered private feeds',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = BackendApiService();
    final provider = HomeFollowingProvider(api: api);
    addTearDown(() {
      provider.dispose();
      api
        ..setAuthTokenForTesting(null)
        ..setHttpClient(http.Client());
    });
    var postCursorReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/blocks') {
        return http.Response('{"success":true,"data":[]}', 200);
      }
      if (request.url.path == '/api/community/posts/following') {
        if (request.url.queryParameters['cursor'] == null) {
          return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'id': 'private-post',
                    'content': 'Revoked private post',
                    'createdAt': '2026-12-10T07:00:00Z',
                    'author': {
                      'userId': 'viewer',
                      'displayName': 'Private author',
                    },
                  }
                ],
                'pagination': {'nextCursor': 'posts-next'},
              }),
              200);
        }
        postCursorReads++;
        return http.Response(
            '{"success":false,"errorCode":"ACCOUNT_INACTIVE"}', 403);
      }
      return http.Response(
          jsonEncode({
            'success': true,
            'events': [
              {
                'id': 'private-event',
                'title': 'Revoked private event',
                'startsAt': '2030-01-10T14:00:00Z',
                'timeZone': 'Europe/Ljubljana',
                'scheduleStatus': 'scheduled',
                'venue': {'id': 'venue', 'name': 'Private venue'},
                'organizers': [],
                'followedInstitutionIds': ['venue'],
              }
            ],
            'pagination': {'nextCursor': null},
          }),
          200);
    }));

    await tester.runAsync(() async {
      final ready = Completer<void>();
      void listener() {
        if (!ready.isCompleted &&
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready) {
          ready.complete();
        }
      }

      provider.addListener(listener);
      api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'viewer'));
      provider.initialize();
      try {
        await ready.future.timeout(const Duration(seconds: 3));
      } finally {
        provider.removeListener(listener);
      }
    });

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
            body: SingleChildScrollView(
                child: HomeFollowingSection(onOpenCommunity: _noop))),
      ),
    ));
    await tester.pump();
    expect(find.text('Revoked private post'), findsOneWidget);
    expect(find.text('Revoked private event'), findsOneWidget);

    await tester.runAsync(provider.loadMorePosts);
    await tester.pump();

    expect(postCursorReads, 1);
    expect(provider.posts.items, isEmpty);
    expect(provider.events.items, isEmpty);
    expect(provider.posts.status, HomeFollowingStatus.failure);
    expect(provider.events.status, HomeFollowingStatus.failure);
    expect(find.text('Revoked private post'), findsNothing);
    expect(find.text('Revoked private event'), findsNothing);
  });

  for (final (width, community) in [(390.0, false), (1440.0, true)]) {
    testWidgets('a $width Following surface selects a real calendar group',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // The loading marks move for as long as nothing has answered.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      SharedPreferences.setMockInitialValues({});
      final api = BackendApiService();
      final provider = HomeFollowingProvider(api: api);
      addTearDown(() {
        provider.dispose();
        api
          ..setAuthTokenForTesting(null)
          ..setHttpClient(http.Client());
      });

      final reads = <String?>[];
      Map<String, Object?> event(String id, String title, String start) => {
            'id': id,
            'title': title,
            'startsAt': start,
            'timeZone': 'Europe/Ljubljana',
            'scheduleStatus': 'scheduled',
            'venue': {'id': 'venue', 'name': 'Gallery venue'},
            'organizers': [],
            'followedInstitutionIds': ['venue'],
          };
      api.setHttpClient(MockClient((request) async {
        final isEvent =
            request.url.path == '/api/institutions/following/events';
        final period = request.url.queryParameters['period'];
        if (isEvent) reads.add(period);
        return http.Response(
          jsonEncode({
            'success': true,
            if (isEvent)
              'events': [
                if (period == 'thisWeek')
                  event('week', 'Weekly event', '2030-12-17T23:30:00Z'),
                if (period == 'closing') ...[
                  event('midnight', 'Local midnight', '2030-12-17T23:30:00Z'),
                  event('date-only', 'Date without time', '2030-12-19'),
                ],
                if (period == 'ongoing')
                  event(
                      'ongoing', 'Ongoing exhibition', '2030-12-17T23:30:00Z'),
                if (period == 'past')
                  event('past', 'Past exhibition', '2030-12-01T10:00:00Z'),
              ]
            else
              'data': [],
            'pagination': {'nextCursor': null},
          }),
          200,
        );
      }));
      await tester.runAsync(() async {
        final ready = Completer<void>();
        void whenReady() {
          if (!ready.isCompleted &&
              provider.events.status == HomeFollowingStatus.ready) {
            ready.complete();
          }
        }

        provider.addListener(whenReady);
        api.setAuthTokenForTesting(
            AccountSessionFixture.jwt(accountId: 'viewer'));
        provider.initialize();
        try {
          await ready.future.timeout(const Duration(seconds: 3));
        } finally {
          provider.removeListener(whenReady);
        }
      });
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: community
                  ? const FollowedInstitutionEventsFeed()
                  : HomeFollowingSection(onOpenCommunity: () {}),
            ),
          ),
        ),
      ));

      expect(find.text('Weekly event'), findsOneWidget);
      final selector =
          find.byKey(const ValueKey<String>('following-event-period'));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Closing').last);
      await tester.pumpAndSettle();
      expect(reads, ['thisWeek', 'closing']);
      expect(find.text('Weekly event'), findsNothing);
      expect(find.text('Local midnight'), findsOneWidget);
      final context = tester.element(find.text('Local midnight'));
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
          const TimeOfDay(hour: 0, minute: 30),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
      final midnightRow = tester.widget<HomeRow>(find.ancestor(
          of: find.byKey(const ValueKey<String>('entry:midnight')),
          matching: find.byType(HomeRow)));
      expect(
          midnightRow.entry.detail,
          contains(MaterialLocalizations.of(context)
              .formatShortDate(DateTime(2030, 12, 18))));
      expect(midnightRow.entry.detail, contains(time));
      expect(midnightRow.entry.detail, contains('Gallery venue'));
      expect(find.text('Date without time'), findsOneWidget);
      final dateOnlyRow = tester.widget<HomeRow>(find.ancestor(
          of: find.byKey(const ValueKey<String>('entry:date-only')),
          matching: find.byType(HomeRow)));
      expect(dateOnlyRow.entry.detail, contains('Gallery venue'));
      expect(dateOnlyRow.entry.detail, isNot(contains('AM')));
      final l10n = AppLocalizations.of(tester.element(community
          ? find.byType(FollowedInstitutionEventsFeed)
          : find.byType(HomeFollowingSection)))!;

      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.homeBoardNow).last);
      await tester.pumpAndSettle();
      expect(reads, ['thisWeek', 'closing', 'ongoing']);
      expect(find.text('Ongoing exhibition'), findsOneWidget);
      expect(find.text('Local midnight'), findsNothing);

      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.homeBoardPast).last);
      await tester.pumpAndSettle();
      expect(reads, ['thisWeek', 'closing', 'ongoing', 'past']);
      expect(find.text('Past exhibition'), findsOneWidget);
      expect(find.text('Ongoing exhibition'), findsNothing);
    });
  }
}
