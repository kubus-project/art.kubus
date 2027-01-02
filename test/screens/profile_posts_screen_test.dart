import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/restoring_scroll_controller.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/profile/profile_gone_body.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/island_harness.dart' show islandReads;
import '../support/product_surface_harness.dart' show letSessionReadsAnswer;
import '../support/product_v5_qa_fixtures.dart' show qaOwner;
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

http.Response _json(Object payload) => http.Response(
      jsonEncode(payload),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Map<String, Object?> _postPayload(int index, {bool withVideo = false}) =>
    <String, Object?>{
      'id': '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
      'content': 'History post number $index',
      if (withVideo) 'imageUrl': '/uploads/viewport.mp4#kubus-aspect=0.250000',
      if (withVideo)
        'mediaUrls': <String>['/uploads/viewport.mp4#kubus-aspect=0.250000'],
      'createdAt': '2026-06-14T12:00:00.000Z',
      'author': <String, Object?>{
        'userId': '55555555-5555-4555-8555-555555555555',
        'walletAddress': ProfileFixtures.wallet,
        'displayName': 'Ana Kovac',
        'username': 'ana',
        'avatarUrl': null,
        'roles': <String, bool>{'artist': false, 'institution': false},
      },
      'stats': <String, int>{
        'likes': 0,
        'comments': 0,
        'shares': 0,
        'views': 0,
      },
    };

/// Page 1 is a full page (so more are expected); [failSecondPage] makes page 2
/// fail with a server error.
void _mockHistory(
    {bool failSecondPage = false,
    bool withVideo = false,
    int secondPageCount = 1,
    List<int>? pagesAsked,
    Completer<void>? refreshedPageGate,
    Completer<void>? secondPageGate,
    bool profileGone = false,
    List<Uri>? profileReads}) {
  var pageOneRequestCount = 0;
  var secondPageHeld = false;
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.url.path.startsWith('/api/profiles/')) {
      profileReads?.add(request.url);
      if (profileGone) return http.Response('{}', 404);
    }
    if (request.url.path == '/api/profiles/${ProfileFixtures.wallet}') {
      return _json(<String, Object?>{
        'data': <String, Object?>{
          'walletAddress': null,
          'username': ProfileFixtures.generatedServerUsername,
          'displayName': 'Ana Kovač',
          'bio': 'Street muralist working across Ljubljana and Trieste.',
        },
      });
    }
    if (request.url.path.contains('/api/achievements/')) {
      return _json(<String, Object?>{
        'success': true,
        'definitions': <Object?>[],
        'progress': <Object?>[],
      });
    }
    if (request.url.path.contains('/api/stats/user/')) {
      return _json(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'counters': <String, int>{
            'posts': 47,
            'followers': 1284,
            'following': 312,
          },
        },
      });
    }
    if (request.url.path == '/api/community/posts') {
      final page = int.parse(request.url.queryParameters['page'] ?? '1');
      pagesAsked?.add(page);
      if (page == 1) {
        pageOneRequestCount++;
        if (pageOneRequestCount > 1 && refreshedPageGate != null) {
          await refreshedPageGate.future;
        }
        return _json(<String, Object?>{
          'data': List<Object?>.generate(
              20, (i) => _postPayload(i + 1, withVideo: withVideo && i == 0)),
        });
      }
      if (failSecondPage) return http.Response('boom', 500);
      // Only the first page two is held; it answers with a row of its own.
      if (secondPageGate != null && !secondPageHeld) {
        secondPageHeld = true;
        await secondPageGate.future;
        return _json(<String, Object?>{
          'data': <Object?>[_postPayload(99)],
        });
      }
      return _json(<String, Object?>{
        'data': List<Object?>.generate(
          secondPageCount,
          (index) => _postPayload(21 + index),
        ),
      });
    }
    return http.Response('{}', 400);
  }));
}

Future<void> _pumpPostsScreen(
  WidgetTester tester, {
  required bool embedded,
  bool publicOnly = false,
  Size size = const Size(900, 1400),
  String userId = ProfileFixtures.wallet,
  String? username,
  bool initialCritical = true,
  SavedItemsProvider? savedItemsProvider,
  ProfileProvider? profileProvider,
  PageStorageBucket? visit,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final screen = ProfilePostsScreen(
    userId: userId,
    username: username,
    displayName: 'Ana Kovac',
    initialCriticalPackage: initialCritical ? ProfileFixtures.critical() : null,
    embedded: embedded,
    publicOnly: publicOnly,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        if (savedItemsProvider == null)
          ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _ScreenSavedItemsProvider(),
          )
        else
          ChangeNotifierProvider<SavedItemsProvider>.value(
            value: savedItemsProvider,
          ),
        if (profileProvider == null)
          ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider(),
          )
        else
          ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider()),
        ChangeNotifierProvider<CommunitySubjectProvider>(
            create: (_) => CommunitySubjectProvider()),
        ...islandReads(),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home:
            visit == null ? screen : PageStorage(bucket: visit, child: screen),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ProfilePackageService.clearMemoryCacheForTesting();
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  for (final publicOnly in [true, false]) {
    testWidgets(
        'private and draft posts on every page: '
        '${publicOnly ? 'hidden from others' : 'the owner keeps them'}',
        (tester) async {
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.url.path != '/api/community/posts') {
          return http.Response('{}', 400);
        }
        final page = int.parse(request.url.queryParameters['page'] ?? '1');
        return _json(<String, Object?>{
          'data': page == 1
              ? [
                  for (var i = 1; i <= 20; i++)
                    {
                      ..._postPayload(i),
                      if (i == 2) 'visibility': 'private',
                    }
                ]
              : [
                  _postPayload(21),
                  {..._postPayload(22), 'isPublic': 'no'},
                ],
        });
      }));
      // The list is the owner's only for the person signed in as them.
      AccountSessionFixture.start(
        accountId: 'owner-account',
        wallet: ProfileFixtures.wallet,
      );
      addTearDown(AccountSessionFixture.end);
      final profile = ProfileProvider()..setCurrentUser(qaOwner());
      addTearDown(profile.dispose);
      await _pumpPostsScreen(
        tester,
        embedded: false,
        publicOnly: publicOnly,
        profileProvider: profile,
      );
      await letSessionReadsAnswer(tester);
      final seen = <String>{};
      for (var step = 0; step < 40; step++) {
        for (var i = 1; i <= 22; i++) {
          if (find.text('History post number $i').evaluate().isNotEmpty) {
            seen.add('$i');
          }
        }
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(seen, {
        for (var i = 1; i <= 22; i++)
          if (!publicOnly || (i != 2 && i != 22)) '$i',
      });
    });
  }

  testWidgets('a list returned to below its first page reads on by itself',
      (tester) async {
    final pages = <int>[];
    _mockHistory(secondPageCount: 20, pagesAsked: pages);
    final visit = PageVisitBucket();
    ScrollPosition position() => tester
        .state<ScrollableState>(find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first)
        .position;
    await _pumpPostsScreen(tester, embedded: false, visit: visit);
    final firstPage = position().maxScrollExtent;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final left = position().pixels;
    expect(left, greaterThan(firstPage));

    await tester.pumpWidget(const SizedBox.shrink());
    pages.clear();
    await _pumpPostsScreen(tester, embedded: false, visit: visit);
    await tester.pump(const Duration(seconds: 1));

    expect(pages.take(2), <int>[1, 2], reason: 'nobody touched the page');
    expect(position().pixels, closeTo(left, 1));
  });

  testWidgets('posts that do not fill the window ask for the next page',
      (tester) async {
    final pages = <int>[];
    _mockHistory(pagesAsked: pages);
    await _pumpPostsScreen(tester,
        embedded: false, size: const Size(900, 9000));

    expect(pages.take(2), <int>[1, 2]);
    expect(find.textContaining('History post number 21'), findsOneWidget);
  });

  testWidgets('a failed later page keeps the posts and offers Retry',
      (tester) async {
    final pages = <int>[];
    _mockHistory(failSecondPage: true, pagesAsked: pages);
    await _pumpPostsScreen(tester, embedded: false);

    expect(find.textContaining('History post number 1'), findsWidgets);

    // Scroll to the foot to trigger page 2.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();

    expect(pages, contains(2));
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    // The posts that were already loaded stay on screen.
    expect(find.textContaining('History post number 20'), findsOneWidget);
    // This is the compact footer, not the full initial error state.
    expect(find.byIcon(Icons.cloud_off), findsNothing);

    // Retry asks for page 2 again (and only page 2), and succeeds.
    pages.clear();
    _mockHistory(pagesAsked: pages);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    // Page three follows: the reader still stands at the end of the list.
    expect(pages, <int>[2, 3]);
    expect(find.text('This did not load.'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('History post number 21'), findsOneWidget);
  });

  testWidgets(
      'a visited profile\'s list drops the reader\'s saved marks with the session',
      (tester) async {
    final secondPageGate = Completer<void>();
    final guestListGate = Completer<void>();
    final pages = <int>[];
    addTearDown(SocketService().disconnect);
    _mockHistory(
      secondPageGate: secondPageGate,
      refreshedPageGate: guestListGate,
      pagesAsked: pages,
    );
    AccountSessionFixture.start(accountId: 'reader-account');
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()..setCurrentUser(_reader());
    addTearDown(profile.dispose);
    String id(int n) =>
        '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';
    // Every row is one the reader saved, so whichever stands on screen shows it.
    final saved = _ScreenSavedItemsProvider(
      markedPostIds: {for (var i = 1; i <= 99; i++) id(i)},
    );
    addTearDown(saved.dispose);
    await _pumpPostsScreen(
      tester,
      embedded: false,
      publicOnly: true,
      savedItemsProvider: saved,
      profileProvider: profile,
    );
    await letSessionReadsAnswer(tester);

    Iterable<CommunityPostCard> cards() =>
        tester.widgetList<CommunityPostCard>(find.byType(CommunityPostCard));
    expect(cards().first.post.id, id(1));
    expect(cards().first.post.isBookmarked, isTrue);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();
    await letSessionReadsAnswer(tester);
    expect(pages, <int>[1, 2], reason: 'page two is held');
    expect(cards(), isNotEmpty);
    expect(cards().every((card) => card.post.isBookmarked), isTrue);

    AccountSessionFixture.end();
    profile.signOut();
    await tester.pump();
    await letSessionReadsAnswer(tester);
    expect(pages, <int>[1, 2, 1], reason: 'the guest list is read again');
    expect(cards().where((card) => card.post.isBookmarked), isEmpty,
        reason: 'no mark stands while the guest list is on its way');

    guestListGate.complete();
    await letSessionReadsAnswer(tester);
    expect(cards(), isNotEmpty);
    expect(cards().where((card) => card.post.isBookmarked), isEmpty);

    secondPageGate.complete();
    await letSessionReadsAnswer(tester);
    expect(cards().where((card) => card.post.isBookmarked), isEmpty);
    for (var step = 0; step < 3; step++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
      await tester.pump();
      await letSessionReadsAnswer(tester);
    }
    expect(find.text('History post number 99'), findsNothing,
        reason: 'the signed-in page two is not added to the guest list');
    expect(cards().where((card) => card.post.isBookmarked), isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
    await tester.pump(const Duration(seconds: 21));
  });

  for (final surface in <ProfileSurface>[
    ProfileSurface.mobileOwner,
    ProfileSurface.desktopOwner,
  ]) {
    testWidgets(
        'a private owner reads every page of their posts from '
        '${surface.name}', (tester) async {
      final pages = <int>[];
      final profileReads = <Uri>[];
      addTearDown(SocketService().disconnect);
      _mockHistory(
        profileGone: true,
        pagesAsked: pages,
        profileReads: profileReads,
      );
      await pumpProfileSurface(
        tester,
        surface: surface,
        size: surface == ProfileSurface.mobileOwner
            ? const Size(390, 844)
            : const Size(1440, 900),
      );
      await letSessionReadsAnswer(tester);

      final viewAll = find.text('View all posts');
      await tester.scrollUntilVisible(
        viewAll,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(viewAll);
      await tester.pump();
      profileReads.clear();
      pages.clear();
      await tester.tap(viewAll);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await letSessionReadsAnswer(tester);

      final screen = find.byType(ProfilePostsScreen);
      expect(screen, findsOneWidget);
      expect(find.byType(ProfileGoneBody), findsNothing);
      expect(profileReads, isEmpty,
          reason: 'the owner list asks for no public profile');
      final list =
          find.descendant(of: screen, matching: find.byType(CustomScrollView));
      for (var step = 0; step < 3; step++) {
        await tester.drag(list, const Offset(0, -20000));
        await tester.pump();
        await letSessionReadsAnswer(tester);
      }
      expect(pages.take(2), <int>[1, 2]);
      expect(find.text('History post number 21'), findsOneWidget);
      expectNoUnexpectedRenderErrors();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 7));
      SocketService().disconnect();
      await tester.pump(const Duration(seconds: 21));
    });
  }

  testWidgets('Public view of a private profile stays gone', (tester) async {
    final pages = <int>[];
    addTearDown(SocketService().disconnect);
    _mockHistory(profileGone: true, pagesAsked: pages);
    AccountSessionFixture.start(
      accountId: 'owner-account',
      wallet: ProfileFixtures.wallet,
    );
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()..setCurrentUser(qaOwner());
    addTearDown(profile.dispose);
    await _pumpPostsScreen(
      tester,
      embedded: false,
      publicOnly: true,
      initialCritical: false,
      profileProvider: profile,
    );
    await letSessionReadsAnswer(tester);

    expect(find.byType(ProfileGoneBody), findsOneWidget);
    expect(pages, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets('an empty full posts page shows one plain sentence',
      (tester) async {
    BackendApiService().setHttpClient(
      MockClient((_) async => _json(<String, Object?>{'data': <Object?>[]})),
    );
    await _pumpPostsScreen(tester, embedded: false);

    expect(find.text('No posts yet.'), findsOneWidget);
    expect(find.byIcon(Icons.article), findsNothing);
    expect(find.textContaining("Ana hasn't shared any posts"), findsNothing);
  });

  testWidgets(
      'scrolling to the end during refresh loads page two without another scroll',
      (tester) async {
    final refreshedPageGate = Completer<void>();
    final pages = <int>[];
    addTearDown(SocketService().disconnect);
    _mockHistory(
      pagesAsked: pages,
      refreshedPageGate: refreshedPageGate,
      secondPageCount: 20,
    );
    await _pumpPostsScreen(
      tester,
      embedded: false,
      size: const Size(390, 680),
    );
    expect(pages, <int>[1]);

    final refreshIndicator =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    final refresh = refreshIndicator.onRefresh();
    var refreshCompleted = false;
    unawaited(refresh.then((_) => refreshCompleted = true));
    await tester.pump();
    expect(pages, <int>[1, 1]);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
    await tester.pump();
    expect(pages, <int>[1, 1]);

    refreshedPageGate.complete();
    for (var attempt = 0; attempt < 30 && !refreshCompleted; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(refreshCompleted, isTrue);
    expect(pages.take(3), <int>[1, 1, 2]);
    // Loaded without a scroll; the taller rows put it below the fold.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump();
    expect(find.textContaining('History post number 21'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets(
      'View all posts in the desktop shell: one title, one Back, shell pop',
      (tester) async {
    _mockHistory();
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      posts: ProfileFixtures.posts(),
    );

    final viewAll = find.text('View all posts');
    await tester.ensureVisible(viewAll);
    await tester.pump();
    await tester.tap(viewAll);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(DesktopSubScreen), findsOneWidget);
    expect(find.byType(AppBar), findsNothing,
        reason: 'the list must not add a second app bar');
    expect(
      tester
          .widget<KubusSquareTitle>(find.descendant(
            of: find.byType(ProfilePostsScreen),
            matching: find.byType(KubusSquareTitle),
          ))
          .title,
      'Posts',
    );
    expect(find.text('Ana Kovač'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget,
        reason: 'exactly one Back affordance');

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(DesktopSubScreen), findsNothing);
    expect(find.text('View all posts'), findsOneWidget,
        reason: 'back on the profile, via the shell');
    expectNoUnexpectedRenderErrors();

    // The profile opens a socket in initState; stop it and let the auth and
    // reconnect timers run out so no timer outlives the test.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets('standalone screen keeps its own Back and title', (tester) async {
    _mockHistory();
    await _pumpPostsScreen(tester, embedded: false);
    final context = tester.element(find.byType(ProfilePostsScreen));
    final l10n = AppLocalizations.of(context)!;
    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip(l10n.commonBack), findsOneWidget);
    final word = tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle));
    expect(word.title, l10n.userProfilePostsTitle);
  });

  for (final width in <double>[390, 768]) {
    testWidgets('All posts is the page every list has at $width',
        (tester) async {
      _mockHistory(withVideo: true);
      await _pumpPostsScreen(tester, embedded: false, size: Size(width, 844));
      final grid = KubusGrid.forWidth(width);
      expect(find.byType(KubusPhoneIsland), findsOneWidget);
      // The arrow stands on the margin, 12 px inside its target.
      final back = find.byKey(const Key('page_back'));
      expect(tester.getRect(back).left, closeTo(grid.gutter - 12, .6));
      // The name, a post's words and its first icon on the reading edge.
      final card = find.byType(CommunityPostCard).first;
      for (final part in [
        find.text('Ana Kovac', findRichText: true).first,
        find.descendant(
            of: card, matching: find.textContaining('History post')),
        find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.like)),
      ]) {
        expect(tester.getRect(part.first).left, closeTo(grid.readingX, 1),
            reason: '$part');
      }
      if (width == 390) {
        final media = tester.getRect(find
            .descendant(
                of: card, matching: find.byType(CommunityPostMediaCarousel))
            .first);
        expect(media.left, closeTo(grid.readingX, 1));
        expect(width - media.right, closeTo(grid.gutter, 1));
      }
    });
  }

  testWidgets('standalone Posts Back stays below both top insets',
      (tester) async {
    _mockHistory();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigatorKey = GlobalKey<NavigatorState>();
    final observer = _PopCounter();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<ProfileProvider>(
              create: (_) => ProfileProvider()),
          ChangeNotifierProvider<SavedItemsProvider>(
              create: (_) => _ScreenSavedItemsProvider()),
          ChangeNotifierProvider<CommunityInteractionsProvider>(
              create: (_) => CommunityInteractionsProvider()),
          ChangeNotifierProvider<CommunitySubjectProvider>(
              create: (_) => CommunitySubjectProvider()),
          ...islandReads(),
        ],
        child: MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [observer],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('origin')),
        ),
      ),
    );

    for (final topInset in <double>[24, 48]) {
      tester.view.padding = FakeViewPadding(top: topInset);
      final beforePops = observer.pops;
      navigatorKey.currentState!.push<void>(MaterialPageRoute<void>(
        builder: (_) => ProfilePostsScreen(
          userId: ProfileFixtures.wallet,
          displayName: 'Ana Kovac',
          initialCriticalPackage: ProfileFixtures.critical(),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));

      final context = tester.element(find.byType(ProfilePostsScreen));
      final back = find.byTooltip(AppLocalizations.of(context)!.commonBack);
      expect(back, findsOneWidget);
      expect(tester.getRect(back).top, greaterThanOrEqualTo(topInset),
          reason: 'top inset $topInset');
      await tester.tap(back);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(observer.pops, beforePops + 1,
          reason: 'top inset $topInset pops exactly once');
      expect(find.text('origin'), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
  });

  testWidgets('a cold Posts page retries its full failed profile load',
      (tester) async {
    const profileId = '22222222-2222-4222-8222-222222222222';
    const accountId = '33333333-3333-4333-8333-333333333333';
    var searchReads = 0;
    var searchFails = true;
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/search') {
        searchReads++;
        if (searchFails) return http.Response('{}', 503);
        return _json(<String, Object?>{
          'success': true,
          'results': <String, Object?>{
            'profiles': <Object?>[
              <String, Object?>{
                'profileId': profileId,
                'username': 'ana',
              },
            ],
          },
        });
      }
      if (request.url.path == '/api/profiles/$profileId') {
        return _json(<String, Object?>{
          'data': <String, Object?>{
            'profileId': profileId,
            'userId': accountId,
            'username': 'ana',
            'displayName': 'Ana',
            'walletAddress': null,
            'createdAt': '2026-12-01T00:00:00.000Z',
          },
        });
      }
      if (request.url.path.contains('/api/achievements/')) {
        return _json(<String, Object?>{
          'success': true,
          'definitions': <Object?>[],
          'progress': <Object?>[],
        });
      }
      if (request.url.path.contains('/api/stats/user/')) {
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{
            'counters': <String, int>{
              'posts': 1,
              'followers': 0,
              'following': 0,
            },
          },
        });
      }
      if (request.url.path == '/api/community/posts') {
        requests.add(request.url);
        return _json(<String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              ..._postPayload(1),
              'author': <String, Object?>{
                'userId': accountId,
                'displayName': 'Ana',
                'username': 'ana',
              },
            },
          ],
        });
      }
      return http.Response('{}', 404);
    }));

    await _pumpPostsScreen(
      tester,
      embedded: false,
      userId: '',
      username: 'ana',
      initialCritical: false,
      size: const Size(390, 844),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ProfilePostsScreen)),
    )!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.byType(InlineLoading), findsNothing);
    expect(requests, isEmpty);

    searchFails = false;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));

    expect(searchReads, 2);
    // One read of the list; the next page follows because one post does not
    // fill the window.
    expect(requests.map((read) => read.queryParameters['page']), ['1', '2']);
    for (final read in requests) {
      expect(read.queryParameters['authorUserId'], accountId);
      expect(read.queryParameters.containsKey('authorWallet'), isFalse);
    }
    expect(find.text('History post number 1'), findsOneWidget);
    expect(find.byType(InlineLoading), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
  });

  testWidgets('a cold Posts page with confirmed absence ends its spinner',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/search') {
        return _json(<String, Object?>{
          'success': true,
          'results': <String, Object?>{
            'profiles': <Object?>[
              <String, Object?>{
                'profileId': '44444444-4444-4444-8444-444444444444',
                'username': 'ana_studio',
              },
            ],
          },
        });
      }
      return http.Response('{}', 404);
    }));

    await _pumpPostsScreen(
      tester,
      embedded: false,
      userId: '',
      username: 'ana',
      initialCritical: false,
      size: const Size(390, 844),
    );

    expect(find.byType(ProfileGoneBody), findsOneWidget);
    expect(find.byType(InlineLoading), findsNothing);
    expect(find.text('Posts'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
  });

  testWidgets('populated standalone posts scroll from both wide margins',
      (tester) async {
    _mockHistory();
    await _pumpPostsScreen(
      tester,
      embedded: false,
      size: const Size(2560, 800),
    );
    final list = find.byType(CustomScrollView);
    expect(list, findsOneWidget);
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.maxScrollExtent, greaterThan(360));

    Future<void> wheel(double x) async {
      await tester.sendEventToBinding(PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(x, 400),
        scrollDelta: const Offset(0, 180),
      ));
      await tester.pump();
    }

    await wheel(4);
    expect(scroll.position.pixels, 180);
    await wheel(2556);
    expect(scroll.position.pixels, 360);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 7));
    SocketService().disconnect();
    await tester.pump(const Duration(seconds: 21));
  });

  testWidgets('mobile history video fits width inside its usable viewport',
      (tester) async {
    CommunityVideoAutoplay.enabledOverride = false;
    addTearDown(() => CommunityVideoAutoplay.enabledOverride = null);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
    _mockHistory(withVideo: true);
    await _pumpPostsScreen(tester, embedded: false, size: const Size(390, 844));
    final frame = find.byType(CommunityPostMediaCarousel);
    expect(frame, findsOneWidget);
    // Under the clock and over the phone's own bar.
    expect(tester.getSize(frame).height, closeTo(844 - 24 - 34, 0.6));
    expect(tester.takeException(), isNull);
  });
}

UserProfile _reader() => UserProfile(
      id: 'reader-account',
      userId: 'reader-account',
      walletAddress: '',
      username: 'vid',
      displayName: 'Vid',
      bio: '',
      avatar: '',
      createdAt: ProfileFixtures.fetchedAt,
      updatedAt: ProfileFixtures.fetchedAt,
    );

class _PopCounter extends NavigatorObserver {
  int pops = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pops++;
    super.didPop(route, previousRoute);
  }
}

class _ScreenSavedItemsProvider extends SavedItemsProvider {
  _ScreenSavedItemsProvider({this.markedPostIds = const <String>{}});

  final Set<String> markedPostIds;

  // Saved items belong to a session, as in the real provider.
  @override
  bool isPostSaved(String postId) =>
      BackendApiService().authAccountKey.isNotEmpty &&
      markedPostIds.contains(postId);

  @override
  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {}
}
