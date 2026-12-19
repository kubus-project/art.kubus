import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';

const _account = '00000000-0000-4000-8000-000000000001';
const _postId = 'post-navigation';
const _eventId = 'event-navigation';

class _Observer extends NavigatorObserver {
  MaterialPageRoute<dynamic>? latest;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is MaterialPageRoute<dynamic>) latest = route;
  }
}

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  late BackendApiService api;
  late HomeFollowingProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    api = BackendApiService()..setAuthTokenForTesting(null);
  });

  tearDown(() {
    provider.dispose();
    AccountSessionFixture.end();
    api
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  Future<void> startProvider(WidgetTester tester) async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/following') {
        return _json({
          'success': true,
          'data': [
            {
              'id': _postId,
              'content': 'Post navigation fixture',
              'createdAt': '2026-12-10T10:00:00Z',
              'author': {'userId': _account, 'displayName': 'Post author'},
            }
          ],
          'pagination': {'nextCursor': null},
        });
      }
      if (request.url.path == '/api/institutions/following/events') {
        return _json({
          'success': true,
          'events': [
            {
              'id': _eventId,
              'title': 'Event navigation fixture',
              'startsAt': '2030-01-10T14:00:00Z',
              'timeZone': 'Europe/Ljubljana',
              'scheduleStatus': 'scheduled',
              'venue': {'id': 'venue', 'name': 'Venue'},
              'organizers': [],
              'followedInstitutionIds': ['venue'],
            }
          ],
          'pagination': {'nextCursor': null},
        });
      }
      if (request.url.path == '/api/community/posts/$_postId') {
        return _json({
          'success': true,
          'data': {
            'id': _postId,
            'content': 'Post navigation fixture',
            'createdAt': '2026-12-10T10:00:00Z',
            'author': {'userId': _account, 'displayName': 'Post author'},
          },
        });
      }
      return _json({'success': true, 'data': []});
    }));
    AccountSessionFixture.start(accountId: _account);
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: _account));
    provider = HomeFollowingProvider(api: api);
    var ready = false;
    void listener() {
      ready = provider.posts.status == HomeFollowingStatus.ready &&
          provider.events.status == HomeFollowingStatus.ready;
    }

    provider.addListener(listener);
    provider.initialize();
    try {
      for (var attempt = 0; attempt < 20 && !ready; attempt++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }
      expect(ready, isTrue,
          reason: 'the mock Following pages complete before row navigation');
    } finally {
      provider.removeListener(listener);
    }
  }

  Widget providers(Widget child, {required bool desktop}) => MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
          if (!desktop)
            ChangeNotifierProvider(create: (_) => MainTabProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorObservers: [_Observer()],
          home: desktop
              ? MediaQuery(
                  data: const MediaQueryData(size: Size(1440, 1000)),
                  child: DesktopShellScope(
                    pushScreen: (screen) => _pushedScreen = screen,
                    popScreen: () {},
                    navigateToRoute: (route) => _shellRoute = route,
                    openNotifications: () {},
                    openFunctionsPanel: (_, {content}) {},
                    setFunctionsPanelContent: (_) {},
                    closeFunctionsPanel: () {},
                    canPop: true,
                    child: Scaffold(body: child),
                  ),
                )
              : Scaffold(
                  body: SingleChildScrollView(child: child),
                ),
        ),
      );

  testWidgets('phone followed event and post rows open their matching details',
      (tester) async {
    await startProvider(tester);
    final observer = _Observer();
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(430, 1200),
      navigatorObservers: [observer],
      extraProviders: [
        ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
      ],
      child: Scaffold(
        body: SingleChildScrollView(
          child: HomeFollowingContent(
            posts: provider.posts,
            events: provider.events,
            onRetryPosts: () {},
            onRetryEvents: () {},
            onOpenCommunity: () {},
          ),
        ),
      ),
    );
    FlutterError.onError = previousOnError;
    expect(errors, isEmpty);
    await tester.ensureVisible(find.text('Event navigation fixture'));
    await tester.tap(find.text('Event navigation fixture'));
    await tester.pump();
    final eventContext = tester.element(find.byType(HomeFollowingContent));
    final eventScreen =
        observer.latest!.builder(eventContext) as EventDetailScreen;
    expect(eventScreen.eventId, _eventId);
    Navigator.of(eventContext).removeRoute(observer.latest!);
    await tester.pump();

    await tester.ensureVisible(find.text('Post navigation fixture'));
    await tester.tap(find.text('Post navigation fixture'));
    await tester.pump();
    final postRoute = observer.latest!;
    final postScreen = postRoute.builder(eventContext) as PostDetailScreen;
    expect(postScreen.postId, _postId);
  });

  for (final (label, event) in [
    ('event', true),
    ('post', false),
  ]) {
    testWidgets('desktop followed $label row opens inside the shell',
        (tester) async {
      await startProvider(tester);
      _pushedScreen = null;
      _shellRoute = null;
      final content = HomeFollowingContent(
        posts: provider.posts,
        events: provider.events,
        onRetryPosts: () {},
        onRetryEvents: () {},
        onOpenCommunity: () {},
      );
      await tester.pumpWidget(providers(content, desktop: true));
      final rowText =
          event ? 'Event navigation fixture' : 'Post navigation fixture';
      await tester.ensureVisible(find.text(rowText));
      await tester.tap(find.text(rowText));
      expect(_pushedScreen, isA<DesktopSubScreen>());
      final subScreen = _pushedScreen! as DesktopSubScreen;
      if (event) {
        expect(_shellRoute, '/home');
        expect((subScreen.child as EventDetailScreen).eventId, _eventId);
      } else {
        expect(_shellRoute, '/community');
        expect((subScreen.child as PostDetailScreen).postId, _postId);
      }
    });
  }

  testWidgets('phone View all opens the hosted Following list page',
      (tester) async {
    await startProvider(tester);
    final observer = _Observer();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
        ],
        child: MaterialApp(
          navigatorObservers: [observer],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeFollowingSection(onOpenCommunity: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('View all'));
    final context = tester.element(find.byType(HomeFollowingSection));
    expect(observer.latest!.builder(context), isA<HomeFollowingListScreen>());
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Following'), findsOneWidget);
  });

  testWidgets('desktop View all opens a shell hosted Following list',
      (tester) async {
    await startProvider(tester);
    _pushedScreen = null;
    _shellRoute = null;
    await tester.pumpWidget(providers(
      HomeFollowingSection(onOpenCommunity: () {}),
      desktop: true,
    ));
    await tester.tap(find.text('View all'));

    expect(_pushedScreen, isA<DesktopSubScreen>());
    final subScreen = _pushedScreen! as DesktopSubScreen;
    expect(subScreen.title, 'Following');
    expect(subScreen.child, isA<HomeFollowingListScreen>());
    expect(_shellRoute, isNull,
        reason: 'view all stacks through pushSubScreen without a new tab');

    await tester.pumpWidget(providers(
      DesktopSubScreen(title: subScreen.title, child: subScreen.child),
      desktop: true,
    ));
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(DesktopPagePresentation), findsOneWidget);
    expect(find.byType(KubusBackSquare), findsOneWidget);
  });
}

Widget? _pushedScreen;
String? _shellRoute;
