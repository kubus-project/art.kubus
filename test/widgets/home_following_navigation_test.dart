import 'dart:convert';

import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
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
import '../support/island_harness.dart' show islandReads;

const _account = '00000000-0000-4000-8000-000000000001';
const _postId = 'post-navigation';
const _eventId = 'event-navigation';

class _Observer extends NavigatorObserver {
  MaterialPageRoute<dynamic>? latest;
  final List<Route<dynamic>> pushed = <Route<dynamic>>[];
  final List<Route<dynamic>> removed = <Route<dynamic>>[];
  final List<Route<dynamic>> poppedRoutes = <Route<dynamic>>[];
  int popped = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
    if (route is MaterialPageRoute<dynamic>) latest = route;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popped++;
    poppedRoutes.add(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    removed.add(route);
  }
}

class _ShellEntry {
  const _ShellEntry(this.identity, this.screen);

  final Object identity;
  final Widget screen;
}

class _CountingHomeFollowingProvider extends HomeFollowingProvider {
  _CountingHomeFollowingProvider({required super.api});

  final Set<VoidCallback> _listeners = <VoidCallback>{};

  int get listenerCount => _listeners.length;

  @override
  void addListener(VoidCallback listener) {
    _listeners.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
    super.removeListener(listener);
  }
}

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json'},
    );

void _desktopWindow(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1440, 1000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _phoneWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _waitForFollowingPost(
  WidgetTester tester,
  HomeFollowingProvider provider, {
  required String postId,
  required String accountId,
}) async {
  bool hasExpectedPost() =>
      provider.posts.items.any((post) => post.id == postId);
  if (hasExpectedPost()) return;

  // The posts arrive in real time, this account's block list in the test's.
  for (var attempt = 0; attempt < 40 && !hasExpectedPost(); attempt++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump();
  }
  expect(
    hasExpectedPost(),
    isTrue,
    reason: 'HomeFollowingProvider did not load post $postId for account '
        '$accountId after the app account transition.',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  late BackendApiService api;
  late HomeFollowingProvider provider;

  // The one clean-up of old records runs outside the fake clock, or every
  // later read of the block list would wait for it.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountIdentity.adoptLegacyRecords(_account);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    _pushedScreen = null;
    _shellRoute = null;
    _shellIdentity = null;
    _shellEntries.clear();
    _removedShellIdentities.clear();
    api = BackendApiService()..setAuthTokenForTesting(null);
  });

  tearDown(() {
    provider.dispose();
    AccountSessionFixture.end();
    api
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  Future<void> startProvider(
    WidgetTester tester, {
    String? eventCoverUrl,
    bool withPicture = false,
    bool countListeners = false,
  }) async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/following') {
        return _json({
          'success': true,
          'data': [
            {
              'id': _postId,
              'content': 'Post navigation fixture',
              if (withPicture)
                'mediaUrls': ['https://fixture.invalid/post.png'],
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
              'startsAt': '${DateTime.now().year + 1}-01-10T14:00:00Z',
              if (eventCoverUrl != null) 'coverUrl': eventCoverUrl,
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
    provider = countListeners
        ? _CountingHomeFollowingProvider(api: api)
        : HomeFollowingProvider(api: api);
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

  Widget providers(
    Widget child, {
    required bool desktop,
    bool phoneScroll = true,
    NavigatorObserver? observer,
  }) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
          if (!desktop) ...islandReads(person: true),
        ],
        child: Consumer<HomeFollowingProvider>(
          builder: (_, __, child) => child!,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            navigatorObservers: [observer ?? _Observer()],
            home: desktop
                ? MediaQuery(
                    data: const MediaQueryData(size: Size(1440, 1000)),
                    child: DesktopShellScope(
                      pushScreen: _pushShellScreen,
                      currentScreenIdentity: _shellIdentity,
                      removeScreen: _removeShellScreen,
                      popScreen: () {
                        if (_shellEntries.isNotEmpty) {
                          _removeShellScreen(_shellEntries.last.identity);
                        }
                      },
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
                    body: phoneScroll
                        ? SingleChildScrollView(child: child)
                        : child,
                  ),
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
        expect((subScreen.child as EventDetailScreen).eventId, _eventId);
      } else {
        expect((subScreen.child as PostDetailScreen).postId, _postId);
      }
      expect(_shellRoute, isNull,
          reason: 'the page stands on Home, so Back returns to it');
    });
  }

  for (final coverUrl in [
    'https://api.kubus.site/storage/followed-event-cover.jpg',
    null,
  ]) {
    testWidgets(
        'followed event row uses HomePhoto ${coverUrl == null ? 'fallback' : 'cover'}',
        (tester) async {
      await startProvider(tester, eventCoverUrl: coverUrl);
      final content = HomeFollowingContent(
        posts: provider.posts,
        events: provider.events,
        onRetryPosts: () {},
        onRetryEvents: () {},
        onOpenCommunity: () {},
      );
      await tester.pumpWidget(providers(content, desktop: false));

      final photos = tester.widgetList<HomePhoto>(find.byType(HomePhoto));
      expect(photos, hasLength(1));
      expect(photos.single.url, coverUrl);
      expect(photos.single.programme, ProgrammeCoverKind.event);
      expect(tester.getSize(find.byType(HomePhoto)), const Size.square(55));
      if (coverUrl == null) {
        expect(
            find.byKey(const ValueKey(
                'assets/programme_covers/event-small-light.svg')),
            findsOneWidget);
      }
      expect(tester.widget<HomeRow>(find.byType(HomeRow)).programme?.year,
          '${DateTime.now().year + 1}');
    });
  }

  testWidgets(
      'Home opens the author from portrait and name, the post elsewhere',
      (tester) async {
    await startProvider(tester, withPicture: true);
    await tester.pumpWidget(providers(
      HomeFollowingSection(onOpenCommunity: () {}),
      desktop: true,
    ));
    final entry = find.byKey(const ValueKey('home_following_post_$_postId'));
    expect(find.byType(CommunityPostCard), findsNothing);
    for (final target in [
      find.descendant(of: entry, matching: find.byType(HomeIdentityPortrait)),
      find.text('Post author'),
    ]) {
      _pushedScreen = null;
      await tester.tap(target);
      expect((_pushedScreen! as desktop.UserProfileScreen).userId, _account);
    }
    final picture = find.descendant(
        of: entry, matching: find.byType(CommunityPostMediaCarousel));
    expect(tester.getSize(picture), const Size.square(55));
    for (final point in [
      tester.getCenter(picture),
      tester.getBottomRight(entry) - const Offset(2, 2),
    ]) {
      _pushedScreen = null;
      await tester.tapAt(point);
      final screen = _pushedScreen! as DesktopSubScreen;
      expect((screen.child as PostDetailScreen).postId, _postId);
      expect((screen.child as PostDetailScreen).initialAction, isNull);
    }
  });

  testWidgets('desktop Following list card actions stay in the shell',
      (tester) async {
    _desktopWindow(tester);
    await startProvider(tester);
    _pushedScreen = null;
    await tester.pumpWidget(providers(
      DesktopSubScreen(
        title: 'Following',
        child: HomeFollowingListScreen(onOpenCommunity: () {}),
      ),
      desktop: true,
    ));
    for (final (glyph, action) in [
      (KubusGlyph.like, PostDetailInitialAction.like),
      (KubusGlyph.comment, PostDetailInitialAction.comment),
      (KubusGlyph.repost, PostDetailInitialAction.repost),
      (KubusGlyph.share, PostDetailInitialAction.share),
      (KubusGlyph.save, PostDetailInitialAction.bookmark),
    ]) {
      _pushedScreen = null;
      await tester.tap(find.descendant(
        of: find.byType(CommunityPostCard),
        matching:
            find.byWidgetPredicate((w) => w is KubusIcon && w.glyph == glyph),
      ));
      expect(_pushedScreen, isA<DesktopSubScreen>(), reason: action.name);
      final child = (_pushedScreen! as DesktopSubScreen).child;
      expect(child, isA<PostDetailScreen>(), reason: action.name);
      expect((child as PostDetailScreen).initialAction, action);
    }
    // The list mixes many people: a head opens its author, the words the post.
    _pushedScreen = null;
    await tester.tap(find.text('Post author'));
    expect((_pushedScreen! as desktop.UserProfileScreen).userId, _account);
    _pushedScreen = null;
    await tester.tap(find.text('Post navigation fixture'));
    expect((_pushedScreen! as DesktopSubScreen).child, isA<PostDetailScreen>());
    expect(_shellRoute, isNull,
        reason: 'post actions add shell subscreens without changing routes');
    // The author's page is read ahead a moment after the row shows.
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('phone All opens the hosted Following list page', (tester) async {
    _phoneWindow(tester);
    await startProvider(tester);
    final observer = _Observer();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
          ...islandReads(person: true),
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
    await tester.tap(find.text('All'));
    final context = tester.element(find.byType(HomeFollowingSection));
    expect(observer.latest!.builder(context), isA<HomeFollowingListScreen>());
    await tester.pumpAndSettle();
    // The page every list has: the slanted word, one Back and the island.
    expect(find.byType(AppBar), findsNothing);
    final word = tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle));
    expect(word.title, 'Following');
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    final margin = tester.getRect(find.text('Posts')).left;
    expect(margin, KubusSpace.s21);
    // A post's name and its first icon stand on that margin too.
    final card = find.byType(CommunityPostCard);
    for (final part in [
      find.descendant(of: card, matching: find.byType(KubusIdentityAvatar)),
      find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.like)),
    ]) {
      expect(tester.getRect(part.first).left, closeTo(margin, 1));
    }
  });

  testWidgets('desktop All opens a shell hosted Following list',
      (tester) async {
    _desktopWindow(tester);
    await startProvider(tester);
    _pushedScreen = null;
    _shellRoute = null;
    await tester.pumpWidget(providers(
      HomeFollowingSection(onOpenCommunity: () {}),
      desktop: true,
    ));
    await tester.tap(find.text('All'));

    expect(_pushedScreen, isA<DesktopSubScreen>());
    final subScreen = _pushedScreen! as DesktopSubScreen;
    expect(subScreen.title, 'Following');
    expect(subScreen.child, isA<HomeFollowingListScreen>());
    expect(_shellRoute, isNull,
        reason: 'All stacks through pushSubScreen without a new tab');

    await tester.pumpWidget(providers(
      DesktopSubScreen(title: subScreen.title, child: subScreen.child),
      desktop: true,
    ));
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(DesktopPagePresentation), findsOneWidget);
    expect(find.byType(KubusBackSquare), findsOneWidget);
  });

  for (final desktop in [false, true]) {
    final form = desktop ? 'desktop' : 'phone';
    testWidgets('$form All closes when the account signs out', (tester) async {
      await startProvider(tester);
      final observer = _Observer();
      final child = Column(
        children: [
          const Text('Home origin'),
          HomeFollowingSection(onOpenCommunity: () {}),
        ],
      );
      await tester.pumpWidget(providers(
        child,
        desktop: desktop,
        observer: observer,
      ));
      await tester.ensureVisible(find.text('All'));
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      final listRoute = desktop ? null : observer.latest!;
      final listShellIdentity = desktop ? _shellIdentity : null;
      if (desktop) {
        final pushed = _pushedScreen! as DesktopSubScreen;
        await tester.pumpWidget(
          providers(
            pushed,
            desktop: true,
          ),
        );
      }
      expect(find.byType(HomeFollowingListScreen), findsOneWidget);

      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      expect(provider.posts.status, HomeFollowingStatus.guest);
      await tester.pump();
      await tester.pumpAndSettle();

      if (desktop) {
        expect(
          _removedShellIdentities
              .where((id) => identical(id, listShellIdentity)),
          hasLength(1),
        );
        await tester.pumpWidget(providers(child, desktop: true));
        expect(find.text('Home origin'), findsOneWidget);
      } else {
        expect(
          observer.removed.where((route) => identical(route, listRoute)),
          hasLength(1),
        );
        expect(find.byType(HomeFollowingListScreen), findsNothing);
        expect(find.text('Home origin'), findsOneWidget);
      }
    });

    testWidgets('$form address-open Following shows Home guest action',
        (tester) async {
      desktop ? _desktopWindow(tester) : _phoneWindow(tester);
      await startProvider(tester);
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      var communityOpens = 0;
      final child = desktop
          ? DesktopSubScreen(
              title: 'Following',
              child: HomeFollowingListScreen(
                onOpenCommunity: () => communityOpens++,
              ),
            )
          : HomeFollowingListScreen(
              onOpenCommunity: () => communityOpens++,
            );
      await tester.pumpWidget(providers(
        child,
        desktop: desktop,
        phoneScroll: false,
      ));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(tester.element(find.byType(
        HomeFollowingListScreen,
      )))!;
      expect(find.text(l10n.homeFollowGuest), findsOneWidget);
      expect(find.text(l10n.homeExploreCommunity), findsOneWidget);
      final word =
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle));
      expect(word.title, l10n.homeBoardFollow);
      expect(find.text(l10n.userProfileFollowingStatLabel, findRichText: true),
          findsNothing);
      if (desktop) {
        expect(find.byType(KubusBackSquare), findsOneWidget);
      } else {
        expect(find.byType(KubusPhoneIsland), findsOneWidget);
      }
      await tester.ensureVisible(find.text(l10n.homeExploreCommunity));
      await tester.tap(find.text(l10n.homeExploreCommunity));
      expect(communityOpens, 1);
    });

    testWidgets('$form All closes after ACCOUNT_INACTIVE', (tester) async {
      await startProvider(tester);
      final observer = _Observer();
      final child = Column(
        children: [
          const Text('Home origin'),
          HomeFollowingSection(onOpenCommunity: () {}),
        ],
      );
      await tester.pumpWidget(providers(
        child,
        desktop: desktop,
        observer: observer,
      ));
      await tester.ensureVisible(find.text('All'));
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      final listRoute = desktop ? null : observer.latest!;
      final listShellIdentity = desktop ? _shellIdentity : null;
      if (desktop) {
        await tester.pumpWidget(
          providers(
            _pushedScreen! as DesktopSubScreen,
            desktop: true,
          ),
        );
      }

      api.setHttpClient(MockClient((_) async => http.Response(
            '{"success":false,"code":"ACCOUNT_INACTIVE"}',
            401,
            headers: const {'content-type': 'application/json'},
          )));
      await provider.refresh();
      await tester.pump();
      await tester.pumpAndSettle();

      if (desktop) {
        expect(
          _removedShellIdentities
              .where((id) => identical(id, listShellIdentity)),
          hasLength(1),
        );
        await tester.pumpWidget(providers(child, desktop: true));
      } else {
        expect(
          observer.removed.where((route) => identical(route, listRoute)),
          hasLength(1),
        );
        expect(find.byType(HomeFollowingListScreen), findsNothing);
      }
      expect(find.text('Home origin'), findsOneWidget);
    });
  }

  Future<({String accountA, String accountB, String tokenA, String tokenB})>
      pumpFollowingAccountFixture(
    WidgetTester tester, {
    bool initiallySignedInAsA = false,
  }) async {
    const accountA = 'account-following-a';
    const accountB = 'account-following-b';
    final tokenA = AccountSessionFixture.jwt(accountId: accountA);
    final tokenB = AccountSessionFixture.jwt(accountId: accountB);
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/following') {
        final account = request.headers['authorization'] == 'Bearer $tokenA'
            ? accountA
            : accountB;
        return _json({
          'success': true,
          'data': [
            {
              'id': 'post-$account',
              'content': 'Following post for $account',
              'createdAt': '2026-12-10T10:00:00Z',
              'author': {'userId': account, 'displayName': account},
            }
          ],
          'pagination': {'nextCursor': null},
        });
      }
      if (request.url.path == '/api/institutions/following/events') {
        return _json({
          'success': true,
          'events': [],
          'pagination': {'nextCursor': null},
        });
      }
      return _json({'success': true, 'data': []});
    }));

    AccountSessionFixture.end();
    api.setAuthTokenForTesting(initiallySignedInAsA ? tokenA : null);
    provider = HomeFollowingProvider(api: api)..initialize();
    await tester.pumpWidget(providers(
      HomeFollowingListScreen(onOpenCommunity: () {}),
      desktop: false,
      phoneScroll: false,
    ));
    return (
      accountA: accountA,
      accountB: accountB,
      tokenA: tokenA,
      tokenB: tokenB,
    );
  }

  testWidgets('phone Following loads on sign-in and account change',
      (tester) async {
    final accounts = await pumpFollowingAccountFixture(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeFollowingListScreen)),
    )!;
    expect(find.text(l10n.homeFollowGuest), findsOneWidget);

    final accountAReady = _waitForFollowingPost(
      tester,
      provider,
      postId: 'post-${accounts.accountA}',
      accountId: accounts.accountA,
    );
    api.setAuthTokenForTesting(accounts.tokenA);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await accountAReady;
    await tester.pumpAndSettle();
    expect(
      find.text('Following post for ${accounts.accountA}'),
      findsOneWidget,
    );
    expect(find.text(l10n.homeFollowGuest), findsNothing);

    final accountBReady = _waitForFollowingPost(
      tester,
      provider,
      postId: 'post-${accounts.accountB}',
      accountId: accounts.accountB,
    );
    api.setAuthTokenForTesting(accounts.tokenB);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await accountBReady;
    await tester.pumpAndSettle();

    expect(
      find.text('Following post for ${accounts.accountB}'),
      findsOneWidget,
    );
    expect(
      find.text('Following post for ${accounts.accountA}'),
      findsNothing,
    );
  });

  testWidgets('phone Following clears on sign-out before another account',
      (tester) async {
    final accounts = await pumpFollowingAccountFixture(
      tester,
      initiallySignedInAsA: true,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(HomeFollowingListScreen)),
    )!;
    await _waitForFollowingPost(
      tester,
      provider,
      postId: 'post-${accounts.accountA}',
      accountId: accounts.accountA,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Following post for ${accounts.accountA}'),
      findsOneWidget,
    );
    expect(find.text(l10n.homeFollowGuest), findsNothing);

    api.setAuthTokenForTesting(null);
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();

    expect(find.text(l10n.homeFollowGuest), findsOneWidget);
    expect(
      find.text('Following post for ${accounts.accountA}'),
      findsNothing,
    );

    final accountBReady = _waitForFollowingPost(
      tester,
      provider,
      postId: 'post-${accounts.accountB}',
      accountId: accounts.accountB,
    );
    api.setAuthTokenForTesting(accounts.tokenB);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await accountBReady;
    await tester.pumpAndSettle();

    expect(
      find.text('Following post for ${accounts.accountB}'),
      findsOneWidget,
    );
    expect(
      find.text('Following post for ${accounts.accountA}'),
      findsNothing,
    );
    expect(find.text(l10n.homeFollowGuest), findsNothing);
  });

  testWidgets('phone leaves an unrelated dialog above Following in place',
      (tester) async {
    await startProvider(tester);
    final observer = _Observer();
    final home = Column(
      children: [
        const Text('Home origin'),
        HomeFollowingSection(onOpenCommunity: () {}),
      ],
    );
    await tester
        .pumpWidget(providers(home, desktop: false, observer: observer));
    final originContext = tester.element(find.text('Home origin'));
    await tester.ensureVisible(find.text('All'));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    final listRoute = observer.latest!;
    final listContext = tester.element(find.byType(HomeFollowingListScreen));
    final navigator = Navigator.of(listContext);
    final dialogFuture = showDialog<void>(
      context: originContext,
      builder: (_) => const AlertDialog(title: Text('Unrelated dialog')),
    );
    await tester.pumpAndSettle();
    final dialogRoute = observer.pushed.last;

    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();

    expect(find.text('Unrelated dialog'), findsOneWidget);
    expect(find.byType(HomeFollowingListScreen), findsNothing);
    expect(
      observer.removed.where((route) => identical(route, listRoute)),
      hasLength(1),
    );
    expect(observer.removed.where((route) => identical(route, dialogRoute)),
        isEmpty);

    navigator.pop();
    await tester.pumpAndSettle();
    await dialogFuture;
    expect(find.text('Home origin'), findsOneWidget);
  });

  testWidgets('phone closes the Following period menu with its list',
      (tester) async {
    _phoneWindow(tester);
    await startProvider(tester);
    final observer = _Observer();
    final home = Column(
      children: [
        const Text('Home origin'),
        HomeFollowingSection(onOpenCommunity: () {}),
      ],
    );
    await tester
        .pumpWidget(providers(home, desktop: false, observer: observer));
    await tester.ensureVisible(find.text('All'));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('following-event-period')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('following-event-period')));
    await tester.pumpAndSettle();
    final menuRoute = observer.pushed.last;
    expect(menuRoute, isA<PopupRoute<dynamic>>());

    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();

    expect(
      [
        ...observer.poppedRoutes,
        ...observer.removed,
      ].where((route) => identical(route, menuRoute)),
      hasLength(1),
    );
    expect(find.byType(HomeFollowingListScreen), findsNothing);
    expect(find.text('Home origin'), findsOneWidget);
  });

  testWidgets(
      'phone removes Following under a pushed page and leaves that page',
      (tester) async {
    await startProvider(tester);
    final observer = _Observer();
    final home = Column(
      children: [
        const Text('Home origin'),
        HomeFollowingSection(onOpenCommunity: () {}),
      ],
    );
    await tester
        .pumpWidget(providers(home, desktop: false, observer: observer));
    await tester.ensureVisible(find.text('All'));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    final listRoute = observer.latest!;
    final navigator = Navigator.of(
      tester.element(find.byType(HomeFollowingListScreen)),
    );
    final pageFuture = navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) =>
          const Scaffold(body: Center(child: Text('Unrelated page'))),
    ));
    await tester.pumpAndSettle();
    final pageRoute = observer.latest!;

    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();

    expect(find.text('Unrelated page'), findsOneWidget);
    expect(find.byType(HomeFollowingListScreen), findsNothing);
    expect(
      observer.removed.where((route) => identical(route, listRoute)),
      hasLength(1),
    );
    expect(observer.removed.where((route) => identical(route, pageRoute)),
        isEmpty);

    navigator.pop();
    await tester.pumpAndSettle();
    await pageFuture;
    expect(find.text('Home origin'), findsOneWidget);
  });

  testWidgets('desktop removes Following by identity below another sub-screen',
      (tester) async {
    await startProvider(tester, countListeners: true);
    final countingProvider = provider as _CountingHomeFollowingProvider;
    const home = Text('Home origin');
    await tester.pumpWidget(providers(home, desktop: true));
    final shellListenerCount = countingProvider.listenerCount;
    final listScreen = DesktopSubScreen(
      title: 'Following',
      child: HomeFollowingListScreen(onOpenCommunity: () {}),
    );
    _pushShellScreen(listScreen);
    final listIdentity = _shellIdentity!;
    await tester.pumpWidget(providers(listScreen, desktop: true));
    final mountedListenerCount = countingProvider.listenerCount;
    expect(mountedListenerCount, greaterThan(shellListenerCount));

    for (var cycle = 0; cycle < 3; cycle++) {
      final covered = DesktopSubScreen(
        title: 'Covered $cycle',
        child: Text('Covered $cycle'),
      );
      _pushShellScreen(covered);
      final coveredIdentity = _shellIdentity!;
      await tester.pumpWidget(providers(covered, desktop: true));
      await tester.pumpAndSettle();
      expect(find.byType(HomeFollowingListScreen), findsNothing);
      expect(countingProvider.listenerCount, shellListenerCount,
          reason: 'the covered list State detached in cycle $cycle');

      expect(_removeShellScreen(coveredIdentity), isTrue);
      await tester.pumpWidget(providers(listScreen, desktop: true));
      await tester.pumpAndSettle();
      expect(countingProvider.listenerCount, mountedListenerCount,
          reason: 'exactly the remounted list State listens in cycle $cycle');
    }

    final upperScreen = DesktopSubScreen(
      title: 'Unrelated shell page',
      child: const Center(child: Text('Shell page above')),
    );
    _pushShellScreen(upperScreen);
    final upperIdentity = _shellIdentity!;
    await tester.pumpWidget(providers(upperScreen, desktop: true));
    await tester.pumpAndSettle();
    expect(find.byType(HomeFollowingListScreen), findsNothing);
    expect(countingProvider.listenerCount, shellListenerCount);

    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    expect(provider.posts.status, HomeFollowingStatus.guest);
    expect(_removedShellIdentities.where((id) => identical(id, listIdentity)),
        isEmpty,
        reason: 'a disposed list State cannot listen while covered');
    expect(_shellIdentity, same(upperIdentity));

    expect(_removeShellScreen(upperIdentity), isTrue); // Back to Following.
    await tester.pumpWidget(providers(listScreen, desktop: true));
    await tester.pumpAndSettle();
    expect(_removedShellIdentities.where((id) => identical(id, listIdentity)),
        hasLength(1));
    await tester.pumpWidget(providers(home, desktop: true));

    expect(find.text('Home origin'), findsOneWidget);
    expect(countingProvider.listenerCount, shellListenerCount,
        reason: 'both the covered and remounted States are disposed');
  });

  testWidgets('simultaneous sign-out and ACCOUNT_INACTIVE removes one route',
      (tester) async {
    await startProvider(tester);
    final observer = _Observer();
    final home = Column(
      children: [
        const Text('Home origin'),
        HomeFollowingSection(onOpenCommunity: () {}),
      ],
    );
    await tester
        .pumpWidget(providers(home, desktop: false, observer: observer));
    await tester.ensureVisible(find.text('All'));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    final listRoute = observer.latest!;
    var sawRejectedSession = false;
    var signedOut = false;
    void signOutOnRejection() {
      if (provider.isSessionRejected && !signedOut) {
        sawRejectedSession = true;
        signedOut = true;
        AccountSessionFixture.end();
        AccountIdentity.notifyListenersChanged();
      }
    }

    provider.addListener(signOutOnRejection);
    api.setHttpClient(MockClient((_) async => http.Response(
          '{"success":false,"code":"ACCOUNT_INACTIVE"}',
          401,
          headers: const {'content-type': 'application/json'},
        )));
    await provider.refresh();
    await tester.pumpAndSettle();
    provider.removeListener(signOutOnRejection);

    expect(sawRejectedSession, isTrue);
    expect(
      observer.removed.where((route) => identical(route, listRoute)),
      hasLength(1),
    );
    expect(find.text('Home origin'), findsOneWidget);
  });
}

Widget? _pushedScreen;
String? _shellRoute;
Object? _shellIdentity;
final List<_ShellEntry> _shellEntries = <_ShellEntry>[];
final List<Object> _removedShellIdentities = <Object>[];

void _pushShellScreen(Widget screen) {
  final identity = Object();
  _shellEntries.add(_ShellEntry(identity, screen));
  _shellIdentity = identity;
  _pushedScreen = screen;
}

bool _removeShellScreen(Object identity) {
  final index =
      _shellEntries.indexWhere((entry) => identical(entry.identity, identity));
  if (index < 0) return false;
  _shellEntries.removeAt(index);
  _removedShellIdentities.add(identity);
  _shellIdentity = _shellEntries.isEmpty ? null : _shellEntries.last.identity;
  return true;
}
