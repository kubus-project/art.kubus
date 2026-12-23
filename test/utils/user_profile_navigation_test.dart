import 'dart:async';

import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart' as identity;
import 'package:art_kubus/providers/main_tab_provider.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../support/account_session_fixture.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

const _accountId = '11111111-1111-4111-8111-111111111111';
const _wallet = 'ArtistWallet111111111111111111111111111111111';

void main() {
  // Authenticated requests read the closure receipt from secure storage, which
  // never answers in fake time unless the channel is mocked.
  installEmptySecureStorage();
  // A signed-in surface has a live session behind its held profile.
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(accountId: _accountId, wallet: _wallet);
  });
  tearDown(AccountSessionFixture.end);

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
    expect(
        find.text('Something went wrong. Please try again.'), findsOneWidget);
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
      await AccountIdentity.notifyChanged();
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

  testWidgets('username-only entry resolves the account before owner routing',
      (tester) async {
    final profileProvider = ProfileProvider()..setCurrentUser(_ownerProfile());
    final tabProvider = MainTabProvider()..setIndex(2);
    final resolved = ProfileCriticalPackage(
      user: const identity.User(
        id: _accountId,
        name: 'Current Artist',
        username: 'current_artist',
        bio: '',
        followersCount: 0,
        followingCount: 0,
        postsCount: 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: '',
      ),
      achievementProgress: const [],
      achievementDefinitions: const [],
      publicStats: const {},
      fetchedAt: DateTime.utc(2026),
      isComplete: true,
    );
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
              onPressed: () => UserProfileNavigation.openCommunityOverlay(
                context,
                userId: '',
                username: 'current_artist',
                initialCriticalPackageFuture:
                    Future.value(PublicEntityFound(resolved)),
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
