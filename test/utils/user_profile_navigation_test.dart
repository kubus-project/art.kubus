import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart'
    as visitor;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_owner;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_visitor;
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/utils/share_deep_link_navigation.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import '../support/account_session_fixture.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/product_surface_harness.dart';
import '../support/wide_page.dart';

const _accountId = '11111111-1111-4111-8111-111111111111';
const _wallet = 'ArtistWallet111111111111111111111111111111111';

class _SignInPushCounter extends NavigatorObserver {
  _SignInPushCounter(this.pushes);

  final List<String> pushes;
  int totalPushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    totalPushes++;
    final name = route.settings.name;
    if (name == '/sign-in') pushes.add(name!);
    super.didPush(route, previousRoute);
  }
}

void main() {
  // Authenticated requests read the closure receipt from secure storage, which
  // never answers in fake time unless the channel is mocked.
  installEmptySecureStorage();
  // A signed-in surface has a live session behind its held profile.
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A profile's menu asks the shared block list, which outlives one test.
    BlockListService()
        .setReadAccountSetOverrideForTesting((_) async => <String>{});
    AccountSessionFixture.start(accountId: _accountId, wallet: _wallet);
  });
  tearDown(() {
    AccountSessionFixture.end();
    BlockListService().setReadAccountSetOverrideForTesting(null);
  });

  test('username lookup requires an exact match and keeps walletless IDs',
      () async {
    const profileId = '22222222-2222-4222-8222-222222222222';
    const accountId = '33333333-3333-4333-8333-333333333333';
    var mode = 'partial';
    var searchReads = 0;
    await UserService.clearCache();
    ProfilePackageService.clearMemoryCacheForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/search') {
        searchReads++;
        if (mode == 'failed') return http.Response('{}', 503);
        final profiles = <Map<String, dynamic>>[
          <String, dynamic>{
            'profileId': '44444444-4444-4444-8444-444444444444',
            'username': 'ana_studio',
            'walletAddress': 'ArtistWallet111111111111111111111111111111111',
          },
          if (mode == 'exact')
            <String, dynamic>{'profileId': profileId, 'username': '@ANA'},
        ];
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'results': <String, dynamic>{'profiles': profiles},
          }),
          200,
        );
      }
      if (request.url.path == '/api/profiles/$profileId') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'data': <String, dynamic>{
              'profileId': profileId,
              'userId': accountId,
              'username': 'ana',
              'displayName': 'Ana',
              'walletAddress': null,
              'createdAt': '2026-12-01T00:00:00.000Z',
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    }));
    addTearDown(() async {
      BackendApiService().setHttpClient(createPlatformHttpClient());
      await UserService.clearCache();
      ProfilePackageService.clearMemoryCacheForTesting();
    });

    expect(await BackendApiService().findProfileByUsername('@ana'), isNull);
    mode = 'exact';
    final loaded =
        await ProfilePackageService.prefetchPublicProfileCriticalOutcome('',
            username: 'ana');
    expect(loaded, isA<PublicEntityFound<ProfileCriticalPackage>>());
    final user = loaded.valueOrNull!.user;
    expect(user.username, 'ana');
    expect(user.walletAddress, isNull);
    expect(user.profileId, profileId);
    expect(user.userId, accountId);
    expect(user.supportsMessaging, isTrue);
    expect(user.messageTargetId, accountId);
    expect(user.followTargetId, accountId);
    expect(ProfilePackageService.getCachedCriticalPackage(profileId)?.user.id,
        profileId);
    expect(
        ProfilePackageService.getCachedCriticalPackage('username:ana'), isNull);

    mode = 'partial';
    final missing =
        await ProfilePackageService.prefetchPublicProfileCriticalOutcome('',
            username: 'ana', forceRefresh: true);
    expect(missing, isA<PublicEntityNotFound<ProfileCriticalPackage>>());
    expect(missing.valueOrNull, isNull,
        reason: 'a partial result cannot reopen the exact profile');
    expect(
        ProfilePackageService.getCachedCriticalPackage('username:ana'), isNull);

    final ordinary =
        await ProfilePackageService.prefetchPublicProfileCriticalOutcome('',
            username: 'ana');
    expect(ordinary, isA<PublicEntityNotFound<ProfileCriticalPackage>>());
    expect(ordinary.valueOrNull, isNull,
        reason: 'the ordinary TTL lookup cannot return the old profile');
    expect(searchReads, 4,
        reason: 'both misses reach the exact-name search after the old hit');

    mode = 'failed';
    final unavailable =
        await ProfilePackageService.prefetchPublicProfileCriticalOutcome('',
            username: 'ana', forceRefresh: true);
    expect(unavailable,
        isA<PublicEntityTransientFailure<ProfileCriticalPackage>>());
    mode = 'exact';
    final retried =
        await ProfilePackageService.prefetchPublicProfileCriticalOutcome('',
            username: 'ana', forceRefresh: true);
    expect(retried, isA<PublicEntityFound<ProfileCriticalPackage>>());
  });

  testWidgets('profile event link uses the shell opener when one is present',
      (tester) async {
    const eventTitle = 'Shell event from profile navigation';
    for (final size in <Size>[const Size(390, 844), const Size(1024, 900)]) {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.mobilePublicInShellStack,
        size: size,
        user: ProfileFixtures.user(isArtist: true),
        artistEvents: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'profile-nav-event', 'title': eventTitle},
        ],
      );

      await tester.ensureVisible(find.text(eventTitle));
      await tester.tap(find.text(eventTitle));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(EventDetailScreen), findsOneWidget,
          reason: '$size profile event is mounted in shell history');
      await tester.tap(find.byKey(const Key('page_back')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(EventDetailScreen), findsNothing);
      expect(find.text(eventTitle), findsOneWidget,
          reason: '$size shell Back returns to the profile');
    }
  });

  testWidgets('Copy link writes the public profile address, then says so',
      (tester) async {
    final copied = <String>[];
    _mockClipboard(tester, (text) => copied.add(text));
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      size: const Size(1280, 900),
      user: ProfileFixtures.user()
          .copyWith(walletAddress: ProfileFixtures.wallet),
    );

    await _chooseCopyLink(tester);

    expect(copied.single, contains(ProfileFixtures.wallet));
    expect(find.text('Profile link copied to clipboard'), findsOneWidget);
  });

  testWidgets('a clipboard failure is said, never reported as copied',
      (tester) async {
    _mockClipboard(tester, (_) => throw PlatformException(code: 'denied'));
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublic,
      size: const Size(1280, 900),
      user: ProfileFixtures.user()
          .copyWith(walletAddress: ProfileFixtures.wallet),
    );

    await _chooseCopyLink(tester);

    expect(find.text('Profile link copied to clipboard'), findsNothing);
    // The address is offered to be copied by hand.
    expect(find.text('Could not copy. Select the text to copy it.'),
        findsOneWidget);
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
        contains(ProfileFixtures.wallet));
  });

  testWidgets('Back returns a profile to the same scroll offset',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1024, 500),
      user: ProfileFixtures.user(isArtist: true),
    );
    Finder scrollable() => find
        .descendant(
          of: find.byType(desktop_visitor.UserProfileScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    ScrollPosition position() =>
        tester.state<ScrollableState>(scrollable()).position;

    position().jumpTo(120);
    await tester.pump();
    DesktopShellScope.of(tester.element(scrollable()))!
        .pushScreen(const Text('detail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(desktop_visitor.UserProfileScreen), findsNothing);
    DesktopShellScope.of(tester.element(find.text('detail')))!.popScreen();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(position().pixels, 120);
  });

  for (final surface in <ProfileSurface>[
    ProfileSurface.mobilePublic,
    ProfileSurface.desktopPublic,
  ]) {
    testWidgets('$surface Message prepares one conversation and says a failure',
        (tester) async {
      final response = Completer<http.Response>();
      final posts = <String>[];
      BackendApiService().setHttpClient(legacyProfileClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/messages') {
          posts.add(request.url.path);
          return response.future;
        }
        return http.Response('', 400);
      }));
      await _pumpMessaging(tester, surface);

      await tester.tap(find.text('Message'));
      await _drive(tester);
      await tester.tap(find.text('Message'));
      await _drive(tester);
      expect(posts, hasLength(1));

      response.complete(http.Response('{"success":false}', 500));
      await _drive(tester);
      expect(find.text('Message'), findsOneWidget, reason: 'the page is kept');
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await _drive(tester);
    });

    testWidgets('$surface says nothing about a message after sign-out',
        (tester) async {
      final response = Completer<http.Response>();
      var posts = 0;
      BackendApiService().setHttpClient(legacyProfileClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/messages') {
          posts++;
          return response.future;
        }
        return http.Response('', 400);
      }));
      await _pumpMessaging(tester, surface);

      await tester.tap(find.text('Message'));
      await _drive(tester);
      expect(posts, 1);
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      response.complete(http.Response('{"success":false}', 500));
      await _drive(tester);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await _drive(tester);
    });
  }

  testWidgets('the owner profile as a tab root has no Back', (tester) async {
    for (final surface in <ProfileSurface>[
      ProfileSurface.mobileOwner,
      ProfileSurface.desktopOwner,
    ]) {
      await pumpProfileSurface(tester,
          surface: surface,
          size: surface == ProfileSurface.mobileOwner
              ? const Size(390, 844)
              : const Size(1280, 900));
      expect(find.byTooltip('Back'), findsNothing, reason: '$surface');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the own username opens the owner profile without waiting',
      (tester) async {
    final profileProvider = ProfileProvider()..setCurrentUser(_ownerProfile());
    final tabProvider = MainTabProvider()..setIndex(2);
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<MainTabProvider>.value(value: tabProvider),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844)),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => UserProfileNavigation.open(
                context,
                userId: '',
                username: '@CURRENT_ARTIST',
                initialCriticalPackageFuture: pending.future,
              ),
              child: const Text('Open resolved profile'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open resolved profile'));
    await tester.pump();
    expect(tabProvider.index, 4);
    expect(find.byType(visitor.UserProfileScreen), findsNothing);
  });

  testWidgets('a username-only profile opens once before its lookup finishes',
      (tester) async {
    final profile = ProfileProvider()..setCurrentUser(_ownerProfile());
    addTearDown(profile.dispose);
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      profileProvider: profile,
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => UserProfileNavigation.open(
              context,
              userId: '',
              username: 'another_artist',
              initialCriticalPackageFuture: pending.future,
            ),
            child: const Text('Open unresolved profile'),
          ),
        ),
      ),
    );

    final trigger = find.text('Open unresolved profile');
    final location = tester.getCenter(trigger);
    await tester.tap(trigger);
    await tester.pump();
    await tester.tapAt(location);
    await tester.pump();
    expect(find.byType(visitor.UserProfileScreen), findsOneWidget);

    pending.complete(const PublicEntityNotFound());
    await tester.pump();
  });

  testWidgets('a resolved username profile keeps its identity through sign-in',
      (tester) async {
    AccountSessionFixture.end();
    final critical = ProfileFixtures.critical(
      user: ProfileFixtures.user(
        id: '7d1f4c52-2a77-4c3e-9b7e-0c4a6f3d8e21',
        username: 'resolved_artist',
      ).copyWith(userId: '88888888-8888-4888-8888-888888888888'),
    );
    final resolved = critical.user;
    final id = resolved.id;
    final path = '/en/profiles/${Uri.encodeComponent(id)}';
    final takeover = PublicEntityTakeoverProvider();
    addTearDown(takeover.dispose);
    takeover.seed(
      initialUri: Uri.parse(path),
      target: ShareDeepLinkTarget(
        type: ShareEntityType.profile,
        id: id,
        localeCode: 'en',
      ),
    );
    final pushes = <String>[];
    final observer = _SignInPushCounter(pushes);
    Object? signInArguments;

    final previous = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
      ],
      navigatorObservers: <NavigatorObserver>[observer],
      routes: <String, WidgetBuilder>{
        '/sign-in': (context) {
          signInArguments = ModalRoute.of(context)?.settings.arguments;
          return const Scaffold(body: Text('resolved sign-in'));
        },
      },
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => UserProfileNavigation.open(
              context,
              userId: '',
              username: resolved.username,
              initialCriticalPackageFuture:
                  Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
                PublicEntityFound(critical),
              ),
            ),
            child: const Text('Open resolved profile'),
          ),
        ),
      ),
    );
    FlutterError.onError = previous;
    final initialPushCount = observer.totalPushes;

    Future<void> pumpRouteTransition() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.tap(find.text('Open resolved profile'));
    await pumpRouteTransition();
    expect(find.byType(visitor.UserProfileScreen), findsOneWidget);
    expect(saidOnPage(resolved.name), findsWidgets);
    expect(observer.totalPushes, initialPushCount + 1);
    await tester.tap(find.text('Follow'));
    await pumpRouteTransition();
    final pending = tester
        .element(find.byType(visitor.UserProfileScreen))
        .read<PendingActionProvider>()
        .pending;
    expect(pending?.targetId, '88888888-8888-4888-8888-888888888888');
    await tester.tap(find.text('Already have an account? Sign in'));
    await pumpRouteTransition();

    expect(pushes, ['/sign-in']);
    // The profile, the question that offers an account, and the sign-in page.
    expect(observer.totalPushes, initialPushCount + 3);
    expect(find.text('resolved sign-in'), findsOneWidget);
    expect((signInArguments as Map?)?['redirectRoute'], path);
    expect(
      takeover.matchesCanonicalPath(
        type: 'profile',
        id: id,
        pathname: path,
      ),
      isTrue,
    );
    // The sign-in page of this test has no Back of its own.
    Navigator.of(tester.element(find.text('resolved sign-in'))).pop();
    await pumpRouteTransition();
    expect(find.byType(visitor.UserProfileScreen), findsOneWidget);
    expect(pushes, ['/sign-in']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('follow reconciliation stops before stats after profile disposal',
      (tester) async {
    const profileId = '22222222-2222-4222-8222-222222222222';
    const accountId = '33333333-3333-4333-8333-333333333333';
    final target = ProfileFixtures.user(id: profileId).copyWith(
      profileId: profileId,
      userId: accountId,
      walletAddress: ProfileFixtures.wallet,
    );

    for (final surface in const <ProfileSurface>[
      ProfileSurface.mobilePublic,
      ProfileSurface.desktopPublicInShellStack,
    ]) {
      await UserService.clearCache();
      ProfilePackageService.clearMemoryCacheForTesting();
      final heldStatus = Completer<http.Response>();
      final heldStatusStarted = Completer<void>();
      var profileReads = 0;
      var profileGone = false;
      var statusReadsAfterMutation = 0;
      var mutationStarted = false;
      var statsReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/profiles/$profileId') {
          profileReads++;
          if (profileGone) return http.Response('{}', 404);
          return http.Response(
            jsonEncode(<String, Object?>{
              'data': <String, Object?>{
                'profileId': profileId,
                'userId': accountId,
                'walletAddress': ProfileFixtures.wallet,
                'username': 'ana',
                'displayName': 'Ana',
                'isFollowing': false,
              },
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        if (path.contains('/api/community/follow/') &&
            path.endsWith('/status')) {
          if (!mutationStarted) {
            return http.Response('{"success":true,"isFollowing":false}', 200);
          }
          statusReadsAfterMutation++;
          if (statusReadsAfterMutation == 1) {
            return http.Response('{"success":true,"isFollowing":true}', 200);
          }
          if (!heldStatusStarted.isCompleted) heldStatusStarted.complete();
          return heldStatus.future;
        }
        if (path.startsWith('/api/community/follow/account/')) {
          mutationStarted = true;
          return http.Response('{"success":true,"isFollowing":true}', 200);
        }
        if (path.contains('/api/stats/user/')) {
          statsReads++;
          return http.Response(
            '{"success":true,"data":{"counters":{"posts":4,'
            '"followers":12,"following":5}}}',
            200,
          );
        }
        if (path.contains('/api/achievements/')) {
          return http.Response(
            '{"success":true,"definitions":[],"progress":[]}',
            200,
          );
        }
        if (path == '/api/community/posts') {
          return http.Response('{"success":true,"data":[]}', 200);
        }
        return http.Response('{}', 404);
      }));

      final viewer = ProfileProvider()..setCurrentUser(_ownerProfile());
      addTearDown(viewer.dispose);
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobilePublic
            ? const Size(390, 844)
            : const Size(1280, 900),
        user: target,
        injectedProfileProvider: viewer,
        shellRoot: const Scaffold(body: Text('profile-under')),
      );
      for (var frame = 0; frame < 20 && profileReads == 0; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(profileReads, greaterThan(0));
      expect(find.text('Follow'), findsOneWidget);
      final statsBeforeFollow = statsReads;

      await tester.tap(find.text('Follow'));
      await tester.pump();
      for (var frame = 0;
          frame < 20 && !heldStatusStarted.isCompleted;
          frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(heldStatusStarted.isCompleted, isTrue);

      final readsBeforeRefresh = profileReads;
      profileGone = true;
      final refresh = tester
          .widget<RefreshIndicator>(
            find.byType(RefreshIndicator),
          )
          .onRefresh();
      await tester.pump();
      await refresh;
      await tester.pump();
      expect(profileReads, greaterThan(readsBeforeRefresh));
      expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);

      if (surface == ProfileSurface.desktopPublicInShellStack) {
        await tester.tap(find.byKey(const Key('page_back')));
        await tester.pump();
        await tester.pump();
        expect(find.text('profile-under'), findsOneWidget);
      } else {
        await tester.pumpWidget(const SizedBox.shrink());
      }
      heldStatus.complete(
        http.Response('{"success":true,"isFollowing":true}', 200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      expect(statsReads, statsBeforeFollow,
          reason: 'a stale result cannot prefetch the removed profile');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('current account wallet opens the mobile Profile tab',
      (tester) async {
    final profileProvider = ProfileProvider();
    profileProvider.setCurrentUser(_ownerProfile());
    final tabProvider = MainTabProvider()..setIndex(2);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
          ChangeNotifierProvider<MainTabProvider>.value(value: tabProvider),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => UserProfileNavigation.open(
                    context,
                    userId: _wallet,
                  ),
                  child: const Text('Open own profile'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open own profile'));
    await tester.pump();

    expect(tabProvider.index, 4);
    expect(find.byType(visitor.UserProfileScreen), findsNothing);
  });

  testWidgets('your own name on a phone page opens over it, with a way back',
      (tester) async {
    final profile = ProfileProvider()..setCurrentUser(_ownerProfile());
    addTearDown(profile.dispose);
    final tabs = MainTabProvider()..setIndex(2);
    addTearDown(tabs.dispose);
    late BuildContext shell;
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      profileProvider: profile,
      extraProviders: [
        ChangeNotifierProvider<MainTabProvider>.value(value: tabs),
      ],
      child: Builder(builder: (context) {
        shell = context;
        MobileShellRegistry.instance.register(context);
        return const Scaffold(body: Text('the place'));
      }),
    );
    addTearDown(() => MobileShellRegistry.instance.unregister(shell));
    unawaited(Navigator.of(shell).push(MaterialPageRoute<void>(
      builder: (_) => Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => UserProfileNavigation.open(
              context,
              userId: _accountId,
              initialCriticalPackageFuture: pending.future,
            ),
            child: const Text('Your name under a post'),
          ),
        ),
      ),
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Your name under a post'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tabs.index, 2);
    expect(find.byType(visitor.UserProfileScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(visitor.UserProfileScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Your name under a post'), findsOneWidget);
    pending.complete(const PublicEntityNotFound());
    await tester.pump();
  });

  testWidgets('current account ID opens the desktop shell owner profile',
      (tester) async {
    final profileProvider = ProfileProvider();
    profileProvider.setCurrentUser(_ownerProfile());
    Widget? pushedScreen;

    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileProvider>.value(
        value: profileProvider,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1440, 900)),
            child: DesktopShellScope(
              pushScreen: (screen) => pushedScreen = screen,
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => UserProfileNavigation.open(
                      context,
                      userId: _accountId,
                    ),
                    child: const Text('Open own profile'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open own profile'));
    await tester.pump();

    expect(pushedScreen, isA<desktop_owner.ProfileScreen>());
    expect(pushedScreen, isNot(isA<desktop_visitor.UserProfileScreen>()));
  });

  testWidgets('display name matching never grants owner navigation',
      (tester) async {
    final profileProvider = ProfileProvider();
    profileProvider.setCurrentUser(_ownerProfile());
    Widget? pushedScreen;

    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileProvider>.value(
        value: profileProvider,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1280, 800)),
            child: DesktopShellScope(
              pushScreen: (screen) => pushedScreen = screen,
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => UserProfileNavigation.open(
                      context,
                      userId: 'Current Artist',
                    ),
                    child: const Text('Open visitor profile'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open visitor profile'));
    await tester.pump();

    expect(pushedScreen, isA<desktop_visitor.UserProfileScreen>());
    expect(pushedScreen, isNot(isA<desktop_owner.ProfileScreen>()));
  });

  Future<Widget?> openSharedProfileOnDesktop(
    WidgetTester tester, {
    required PublicEntityTakeoverProvider takeover,
  }) async {
    final profileProvider = ProfileProvider()..setCurrentUser(_ownerProfile());
    Widget? pushedScreen;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
          ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
            value: takeover,
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1440, 900)),
            child: DesktopShellScope(
              pushScreen: (screen) => pushedScreen = screen,
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => ShareDeepLinkNavigation.open(
                      context,
                      const ShareDeepLinkTarget(
                        type: ShareEntityType.profile,
                        id: _accountId,
                        localeCode: 'sl',
                      ),
                    ),
                    child: const Text('Open shared profile'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open shared profile'));
    await tester.pump();
    return pushedScreen;
  }

  testWidgets(
      'canonical public entry of the signed-in account opens the public profile',
      (tester) async {
    final takeover = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse('/sl/profili/$_accountId'),
        target: const ShareDeepLinkTarget(
          type: ShareEntityType.profile,
          id: _accountId,
          localeCode: 'sl',
        ),
      );
    expect(takeover.target?.path, '/sl/profili/$_accountId');

    final pushedScreen =
        await openSharedProfileOnDesktop(tester, takeover: takeover);

    // Only the public screen wraps the loaded profile in
    // PublicEntityTakeoverReady, so only it can retire the SSR frame.
    expect(pushedScreen, isA<desktop_visitor.UserProfileScreen>());
    expect(
      (pushedScreen! as desktop_visitor.UserProfileScreen).userId,
      _accountId,
    );
  });

  testWidgets('shared own-profile link without a public entry keeps owner view',
      (tester) async {
    final pushedScreen = await openSharedProfileOnDesktop(
      tester,
      takeover: PublicEntityTakeoverProvider(),
    );

    expect(pushedScreen, isA<desktop_owner.ProfileScreen>());
  });

  testWidgets('an upper-case UUID still reaches the owner profile',
      (tester) async {
    const lowerId = 'abcdef12-3456-4abc-8def-0123456789ab';
    AccountSessionFixture.start(accountId: lowerId, wallet: _wallet);
    final owner = _ownerProfile(userId: lowerId);
    final screen = await _openDesktop(tester, owner, lowerId.toUpperCase());

    expect(screen, isA<desktop_owner.ProfileScreen>());
  });

  testWidgets('wallet addresses stay case-sensitive for ownership',
      (tester) async {
    final screen =
        await _openDesktop(tester, _ownerProfile(), _wallet.toLowerCase());

    expect(screen, isA<desktop_visitor.UserProfileScreen>());
  });
}

Future<Widget?> _openDesktop(
  WidgetTester tester,
  UserProfile owner,
  String targetId,
) async {
  final profileProvider = ProfileProvider()..setCurrentUser(owner);
  Widget? pushedScreen;
  await tester.pumpWidget(
    ChangeNotifierProvider<ProfileProvider>.value(
      value: profileProvider,
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(1440, 900)),
          child: DesktopShellScope(
            pushScreen: (screen) => pushedScreen = screen,
            popScreen: () {},
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: false,
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      UserProfileNavigation.open(context, userId: targetId),
                  child: const Text('Open profile'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open profile'));
  await tester.pump();
  return pushedScreen;
}

UserProfile _ownerProfile({String userId = _accountId}) => UserProfile(
      id: _wallet,
      userId: userId,
      walletAddress: _wallet,
      publicActorId: 'public:$_wallet',
      username: 'current_artist',
      displayName: 'Current Artist',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void _mockClipboard(WidgetTester tester, void Function(String text) onCopy) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        onCopy((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
}

Future<void> _chooseCopyLink(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.text('Copy profile link'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pumpMessaging(WidgetTester tester, ProfileSurface surface) async {
  BackendApiService().setAuthTokenForTesting(_messagingToken);
  addTearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
  final provider = ProfileProvider()..setCurrentUser(_ownerProfile());
  await pumpProfileSurface(
    tester,
    surface: surface,
    size: surface == ProfileSurface.mobilePublic
        ? const Size(390, 844)
        : const Size(1280, 900),
    injectedProfileProvider: provider,
  );
}

/// The messaging flow awaits real I/O and timeout timers.
Future<void> _drive(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _messagingToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';
