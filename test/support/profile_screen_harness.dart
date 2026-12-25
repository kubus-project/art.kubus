import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attestation_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/screens/community/profile_screen.dart'
    as mobile_owner;
import 'package:art_kubus/screens/community/user_profile_screen.dart'
    as mobile_public;
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_owner;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_public;
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/user_profile_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'account_session_fixture.dart';
import 'profile_fixtures.dart';
import 'qa_platform_provider.dart';

/// Models a profile backend that predates the gallery routes.
MockClient legacyProfileClient([
  Future<http.Response> Function(http.Request)? handleRequest,
]) =>
    MockClient((request) async {
      if (RegExp(r'^/api/profiles/[^/]+/gallery(?:/draft)?$')
          .hasMatch(request.url.path)) {
        return http.Response(
            '{"success":false,"message":"Route not found"}', 404);
      }
      return handleRequest == null
          ? http.Response('', 400)
          : handleRequest(request);
    });

/// Which real profile surface a test or QA capture should render.
enum ProfileSurface {
  mobilePublic,
  desktopPublic,
  communityOverlay,
  mobileOwner,
  desktopOwner,

  /// The owner profile as the desktop shell pushes it: inside a poppable
  /// [DesktopShellScope], where it owns the single sub-screen header.
  desktopOwnerInShell,

  /// The public desktop profile inside a shell that really stacks what it is
  /// asked to push (and pops it on Back), like the app's desktop shell.
  desktopPublicInShellStack,

  /// The public phone profile inside the same shell stack, for profile link
  /// routing coverage without its own navigation or data fixture.
  mobilePublicInShellStack,
}

/// Renders the **actual** profile screens against deterministic fixtures.
///
/// Data reaches the screens only through their existing constructor test seams
/// (`initialCriticalPackage` / `initialExtendedPackageFuture`) and through
/// `ProfileProvider.setCurrentUser`, both of which are ordinary production
/// APIs. No authentication check is disabled, stubbed, or bypassed.
///
/// Every layout/render error fails the test. The former allow-list for the
/// shared stat tile is gone: Wave 5A sizes stat grids from the measured tile
/// extent, so a stat-card overflow is a regression again.
final List<FlutterErrorDetails> unexpectedRenderErrors =
    <FlutterErrorDetails>[];

Future<void> pumpProfileSurface(
  WidgetTester tester, {
  required ProfileSurface surface,
  User? user,
  Size size = const Size(390, 844),
  double? contentWidth,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  double textScale = 1.0,
  bool publicEntityView = false,

  /// Provide what the phone's bottom menu reads, as the running app does.
  bool phoneMenu = false,

  /// Sign in as the viewed profile on a public surface (the owner opening
  /// their own canonical public profile URL).
  bool viewerIsSubject = false,

  /// Give the viewed profile one achievement, so its recognition section
  /// renders (it is hidden when empty).
  bool withAchievements = false,

  /// Posts by the viewed profile, injected through the screens' existing
  /// extended-package seam. Empty by default.
  List<CommunityPost> posts = const <CommunityPost>[],
  bool postsUnavailable = false,
  bool authoredArtworksUnavailable = false,
  bool documentedArtworksUnavailable = false,
  bool collectionsUnavailable = false,
  bool eventsUnavailable = false,
  Map<String, int>? publicStats,

  /// Authored works and public collections, injected through the same package
  /// seam. Empty by default.
  List<Map<String, dynamic>> artistArtworks = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> documentedArtworks =
      const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> artistCollections = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> artistEvents = const <Map<String, dynamic>>[],
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
  void Function(Widget screen)? onShellPush,

  /// Injected DAO state (for example an approved role review); a fresh
  /// [DAOProvider] otherwise.
  AccountVerificationProvider? accountVerification,
  ProfileProvider? injectedProfileProvider,
  EventsProvider? eventsProvider,

  /// Paint the theme ground under the screen, as the app shell does, so a
  /// screenshot of a transparent screen is not composited on white.
  bool paintGround = false,
  Key? captureBoundaryKey,

  /// Make the signed-in owner an account without a wallet: the profile keeps
  /// its id (pass a profile UUID as the fixture user id) and an empty wallet.
  bool ownerWalletless = false,
  Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>? loadOutcome,
  Future<ProfileExtendedPackage?>? initialExtendedPackageFuture,
}) async {
  final resolvedUser = user ?? ProfileFixtures.user();

  unexpectedRenderErrors.clear();
  final previousOnError = FlutterError.onError;
  FlutterError.onError = unexpectedRenderErrors.add;
  addTearDown(() {
    FlutterError.onError = previousOnError;
    // Re-assert after the widget tree is finalized so dispose-time errors can
    // never be silently swallowed by the capture hook above.
    expectNoUnexpectedRenderErrors();
  });

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final themeProvider = ThemeProvider();
  final profileProvider = injectedProfileProvider ?? ProfileProvider();
  if (surface == ProfileSurface.mobileOwner ||
      surface == ProfileSurface.desktopOwner ||
      surface == ProfileSurface.desktopOwnerInShell ||
      viewerIsSubject) {
    final owner = _ownerProfileFrom(resolvedUser, walletless: ownerWalletless);
    // The owner is signed in: a live session behind the held profile.
    AccountSessionFixture.start(
      accountId: owner.userId ?? owner.id,
      wallet: owner.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    profileProvider.setCurrentUser(owner);
  }

  final screen = _surfaceWidget(
    surface,
    resolvedUser,
    publicEntityView: publicEntityView,
    publicStats: publicStats,
    withAchievements: withAchievements,
    posts: posts,
    postsUnavailable: postsUnavailable,
    authoredArtworksUnavailable: authoredArtworksUnavailable,
    documentedArtworksUnavailable: documentedArtworksUnavailable,
    collectionsUnavailable: collectionsUnavailable,
    eventsUnavailable: eventsUnavailable,
    artistArtworks: artistArtworks,
    documentedArtworks: documentedArtworks,
    artistCollections: artistCollections,
    artistEvents: artistEvents,
    onShellPush: onShellPush,
    loadOutcome: loadOutcome,
    initialExtendedPackageFuture: initialExtendedPackageFuture,
  );
  final child = contentWidth == null
      ? screen
      : Center(
          child: SizedBox(
              width: contentWidth, height: size.height, child: screen));
  final paintedChild = paintGround
      ? Builder(
          builder: (context) => ColoredBox(
            color: KubusColorRoles.of(context).ground,
            child: child,
          ),
        )
      : child;
  final capturedChild = captureBoundaryKey == null
      ? paintedChild
      : RepaintBoundary(key: captureBoundaryKey, child: paintedChild);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<PlatformProvider>.value(
            value: qaPlatformProvider()),
        if (accountVerification != null)
          ChangeNotifierProvider<AccountVerificationProvider>.value(
              value: accountVerification)
        else
          ChangeNotifierProvider<AccountVerificationProvider>(
              create: (_) => AccountVerificationProvider()),
        ChangeNotifierProvider<DAOProvider>(create: (_) => DAOProvider()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => StatsProvider()),
        ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => WalletProvider()),
        ChangeNotifierProvider<Web3Provider>(create: (_) => Web3Provider()),
        ChangeNotifierProvider<TaskProvider>(create: (_) => TaskProvider()),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) => ArtworkProvider()),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider()),
        // Needed once the profile renders real posts: the post card's metadata
        // section resolves its subject references through this.
        ChangeNotifierProvider<CommunitySubjectProvider>(
            create: (_) => CommunitySubjectProvider()),
        ChangeNotifierProvider<AppRefreshProvider>(
            create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider<AttestationProvider>(
            create: (_) => AttestationProvider()),
        ChangeNotifierProvider<CollectiblesProvider>(
            create: (_) => CollectiblesProvider()),
        ChangeNotifierProvider<ConfigProvider>(create: (_) => ConfigProvider()),
        ChangeNotifierProvider<InstitutionProvider>(
            create: (_) => InstitutionProvider()),
        ChangeNotifierProvider<EventsProvider>(
          create: (_) => eventsProvider ?? EventsProvider(),
        ),
        ChangeNotifierProvider<ExhibitionsProvider>(
            create: (_) => ExhibitionsProvider()),
        ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider()),
        ChangeNotifierProvider<PromotionProvider>(
            create: (_) => PromotionProvider()),
        if (phoneMenu) ...[
          ChangeNotifierProvider<CollabProvider>(
              create: (_) => CollabProvider()),
          ChangeNotifierProvider<MainTabProvider>(
              create: (_) => MainTabProvider()),
        ],
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorObservers: navigatorObservers,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: brightness == Brightness.dark
            ? themeProvider.darkTheme
            : themeProvider.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: capturedChild,
        ),
      ),
    ),
  );

  // Two pumps let the injected critical package apply and the entry animation
  // settle without ever waiting on a network future.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  // The profile screens open a socket connection in `initState`, which schedules
  // an 800 ms auth-token timer. Drain it here so the fake-async zone does not
  // report a pending timer for unrelated production behaviour.
  await tester.pump(const Duration(seconds: 1));

  // Hand error reporting back to the test framework before the caller's
  // assertions run: a failing expect under the capture hook hangs the test
  // instead of failing it. Later render errors then fail the test directly.
  FlutterError.onError = previousOnError;
}

/// Fails when the surface produced any layout/render error.
void expectNoUnexpectedRenderErrors() {
  expect(
    unexpectedRenderErrors.map((e) => e.exceptionAsString()).toList(),
    isEmpty,
  );
}

Widget _surfaceWidget(
  ProfileSurface surface,
  User user, {
  bool publicEntityView = false,
  Map<String, int>? publicStats,
  bool withAchievements = false,
  List<CommunityPost> posts = const <CommunityPost>[],
  bool postsUnavailable = false,
  bool authoredArtworksUnavailable = false,
  bool documentedArtworksUnavailable = false,
  bool collectionsUnavailable = false,
  bool eventsUnavailable = false,
  List<Map<String, dynamic>> artistArtworks = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> documentedArtworks =
      const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> artistCollections = const <Map<String, dynamic>>[],
  List<Map<String, dynamic>> artistEvents = const <Map<String, dynamic>>[],
  void Function(Widget screen)? onShellPush,
  Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>? loadOutcome,
  Future<ProfileExtendedPackage?>? initialExtendedPackageFuture,
}) {
  final critical = ProfileFixtures.critical(
    user: user,
    withAchievements: withAchievements,
  ).copyWith(publicStats: publicStats);
  final extended = initialExtendedPackageFuture ??
      Future<ProfileExtendedPackage?>.value(
        ProfileFixtures.extended(
          initialPosts: posts,
          postsUnavailable: postsUnavailable,
          authoredArtworksUnavailable: authoredArtworksUnavailable,
          documentedArtworksUnavailable: documentedArtworksUnavailable,
          collectionsUnavailable: collectionsUnavailable,
          eventsUnavailable: eventsUnavailable,
          artistArtworks: artistArtworks,
          documentedArtworks: documentedArtworks,
          artistCollections: artistCollections,
          artistEvents: artistEvents,
        ),
      );

  switch (surface) {
    case ProfileSurface.mobilePublic:
      {
        final screen = mobile_public.UserProfileScreen(
          userId: user.id,
          initialCriticalPackage: loadOutcome == null ? critical : null,
          initialCriticalPackageFuture: loadOutcome,
          initialExtendedPackageFuture: extended,
        );
        // The canonical public entry is the same screen reached from a shared
        // link; the scope is how the screen learns that it is one.
        return publicEntityView
            ? DesktopShellScope(
                pushScreen: (_) {},
                popScreen: () {},
                navigateToRoute: (_) {},
                openNotifications: () {},
                openFunctionsPanel: (_, {content}) {},
                setFunctionsPanelContent: (_) {},
                closeFunctionsPanel: () {},
                canPop: false,
                isPublicEntityView: true,
                child: screen,
              )
            : screen;
      }
    case ProfileSurface.desktopPublic:
      {
        final screen = desktop_public.UserProfileScreen(
          userId: user.id,
          initialCriticalPackage: loadOutcome == null ? critical : null,
          initialCriticalPackageFuture: loadOutcome,
          initialExtendedPackageFuture: extended,
        );
        final publicEntryScreen = publicEntityView
            ? DesktopShellScope(
                pushScreen: (_) {},
                popScreen: () {},
                navigateToRoute: (_) {},
                openNotifications: () {},
                openFunctionsPanel: (_, {content}) {},
                setFunctionsPanelContent: (_) {},
                closeFunctionsPanel: () {},
                canPop: false,
                isPublicEntityView: true,
                child: screen,
              )
            : screen;
        return DesktopProfilePresentationScope(
          presentation: DesktopProfilePresentation.shellSubScreen,
          child: publicEntryScreen,
        );
      }
    case ProfileSurface.desktopPublicInShellStack:
      return _ShellStackHost(
        root: const SizedBox.shrink(),
        initialScreen: desktop_public.UserProfileScreen(
          userId: user.id,
          initialCriticalPackage: loadOutcome == null ? critical : null,
          initialCriticalPackageFuture: loadOutcome,
          initialExtendedPackageFuture: extended,
        ),
        onPush: onShellPush,
        railHasBack: true,
      );
    case ProfileSurface.mobilePublicInShellStack:
      return _ShellStackHost(
        root: mobile_public.UserProfileScreen(
          userId: user.id,
          initialCriticalPackage: loadOutcome == null ? critical : null,
          initialCriticalPackageFuture: loadOutcome,
          initialExtendedPackageFuture: extended,
        ),
        onPush: onShellPush,
      );
    case ProfileSurface.communityOverlay:
      return DesktopProfilePresentationScope(
        presentation: DesktopProfilePresentation.communityOverlay,
        child: desktop_public.UserProfileScreen(
          userId: user.id,
          initialCriticalPackage: loadOutcome == null ? critical : null,
          initialCriticalPackageFuture: loadOutcome,
          initialExtendedPackageFuture: extended,
        ),
      );
    case ProfileSurface.mobileOwner:
      return const mobile_owner.ProfileScreen();
    case ProfileSurface.desktopOwner:
      return const desktop_owner.ProfileScreen();
    case ProfileSurface.desktopOwnerInShell:
      return DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () {},
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        child: const Material(
          type: MaterialType.transparency,
          child: desktop_owner.ProfileScreen(),
        ),
      );
  }
}

UserProfile _ownerProfileFrom(User user, {bool walletless = false}) {
  return UserProfile(
    id: user.id,
    userId: user.userId ?? user.id,
    walletAddress: walletless ? '' : user.id,
    username: user.username,
    displayName: user.name,
    bio: user.bio,
    avatar: user.profileImageUrl ?? '',
    coverImage: user.coverImageUrl,
    isArtist: user.isArtist,
    isInstitution: user.isInstitution,
    createdAt: ProfileFixtures.fetchedAt,
    updatedAt: ProfileFixtures.fetchedAt,
  );
}

/// A minimal stand-in for the desktop shell: pushScreen stacks the screen,
/// popScreen removes it. There is deliberately no Navigator involvement.
class _ShellStackHost extends StatefulWidget {
  const _ShellStackHost({
    required this.root,
    this.initialScreen,
    this.onPush,
    this.railHasBack = false,
  });

  final Widget root;
  final Widget? initialScreen;
  final void Function(Widget screen)? onPush;
  final bool railHasBack;

  @override
  State<_ShellStackHost> createState() => _ShellStackHostState();
}

class _ShellStackHostState extends State<_ShellStackHost> {
  final List<Widget> _stack = <Widget>[];

  @override
  void initState() {
    super.initState();
    final initialScreen = widget.initialScreen;
    if (initialScreen != null) _stack.add(initialScreen);
  }

  @override
  Widget build(BuildContext context) {
    final railHasBack = widget.railHasBack && _stack.isNotEmpty;
    return DesktopShellScope(
      pushScreen: (screen) {
        widget.onPush?.call(screen);
        if (widget.onPush == null) setState(() => _stack.add(screen));
      },
      popScreen: () => setState(() => _stack.removeLast()),
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: _stack.isNotEmpty,
      child: KubusIslandScope(
        uprightInset: railHasBack ? 40 : 0,
        railHasBack: railHasBack,
        openPlaces: () {},
        child: Stack(
          fit: StackFit.expand,
          children: [
            Material(
              type: MaterialType.transparency,
              child: _stack.isEmpty ? widget.root : _stack.last,
            ),
            if (railHasBack)
              Positioned(
                left: 40,
                top: 8,
                child: Builder(
                  builder: (context) => HomeSquare(
                    KubusGlyph.back,
                    AppLocalizations.of(context)!.commonBack,
                    () {
                      if (_stack.isNotEmpty) {
                        setState(() => _stack.removeLast());
                      }
                    },
                    key: const Key('page_back'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
