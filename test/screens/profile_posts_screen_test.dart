import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      if (withVideo) 'imageUrl': '/uploads/viewport.mp4',
      if (withVideo) 'mediaUrls': <String>['/uploads/viewport.mp4'],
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
    Completer<void>? refreshedPageGate}) {
  var pageOneRequestCount = 0;
  BackendApiService().setHttpClient(MockClient((request) async {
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
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final screen = ProfilePostsScreen(
    userId: ProfileFixtures.wallet,
    displayName: 'Ana Kovac',
    initialCriticalPackage: ProfileFixtures.critical(),
    embedded: embedded,
    publicOnly: publicOnly,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _ScreenSavedItemsProvider()),
        ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider()),
        ChangeNotifierProvider<CommunitySubjectProvider>(
            create: (_) => CommunitySubjectProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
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
      await _pumpPostsScreen(tester, embedded: false, publicOnly: publicOnly);
      final seen = <String>{};
      for (var step = 0; step < 40; step++) {
        for (var i = 1; i <= 22; i++) {
          if (find.text('History post number $i').evaluate().isNotEmpty) {
            seen.add('$i');
          }
        }
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(seen, {
        for (var i = 1; i <= 22; i++)
          if (!publicOnly || (i != 2 && i != 22)) '$i',
      });
    });
  }

  testWidgets('a failed later page keeps the posts and offers Retry',
      (tester) async {
    final pages = <int>[];
    _mockHistory(failSecondPage: true, pagesAsked: pages);
    await _pumpPostsScreen(tester, embedded: false);

    expect(find.textContaining('History post number 1'), findsWidgets);

    // Scroll to the foot to trigger page 2.
    await tester.drag(find.byType(ListView), const Offset(0, -20000));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.drag(find.byType(ListView), const Offset(0, -20000));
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
    expect(pages, <int>[2]);
    expect(find.text('This did not load.'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -20000));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('History post number 21'), findsOneWidget);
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

    await tester.drag(find.byType(ListView), const Offset(0, -20000));
    await tester.pump();
    expect(pages, <int>[1, 1]);

    refreshedPageGate.complete();
    for (var attempt = 0; attempt < 30 && !refreshCompleted; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(refreshCompleted, isTrue);
    expect(pages.take(3), <int>[1, 1, 2]);
    // Loaded without a scroll; the taller rows put it below the fold.
    await tester.drag(find.byType(ListView), const Offset(0, -300));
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
    expect(find.text('Posts'), findsOneWidget,
        reason: 'the section under the name, not a title of its own');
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

  testWidgets('standalone screen keeps its own app bar', (tester) async {
    _mockHistory();
    await _pumpPostsScreen(tester, embedded: false);
    expect(find.byType(AppBar), findsOneWidget);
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
    final usableHeight = 844 - tester.getSize(find.byType(AppBar)).height - 34;
    final frameSize = tester.getSize(frame);
    expect(frameSize.height, closeTo(frameSize.width / (16 / 9), 0.6));
    expect(frameSize.height, lessThanOrEqualTo(usableHeight));
    expect(tester.takeException(), isNull);
  });
}

class _ScreenSavedItemsProvider extends SavedItemsProvider {
  @override
  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {}
}
