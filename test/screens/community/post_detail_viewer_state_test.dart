import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

Finder _likeAction() => find.bySemanticsLabel(RegExp(r'^Like,'));

/// A signed-in viewer opens a post by its route. The owner session can affect
/// post visibility; the viewer's own like still arrives from interaction state.
class _Backend {
  _Backend({
    required this.likedForViewer,
    this.viewerState,
    this.postId = 'post-1',
    this.privateForGuests = false,
    this.postContent = 'A mural on the riverside wall.',
  });

  final bool likedForViewer;
  final Completer<http.Response>? viewerState;
  final String postId;
  final bool privateForGuests;
  final String postContent;
  final List<String?> postReaders = <String?>[];
  bool interactionStateRequested = false;

  http.Response _json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: const {'content-type': 'application/json'},
      );

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (request.method == 'GET' && path == '/api/community/posts/$postId') {
      if (request.url.queryParameters['source'] != 'orbit') {
        postReaders.add(request.headers['Authorization']);
      }
      if (privateForGuests && request.headers['Authorization'] == null) {
        return _json(<String, dynamic>{'success': false}, 404);
      }
      return _json(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'id': postId,
          'authorId': 'user-1',
          'authorName': 'Ana Umetnica',
          'content': postContent,
          'createdAt': '2026-10-01T12:00:00.000Z',
          'likeCount': 4,
          // Viewer interaction state supplies the like state separately.
          'isLiked': false,
        },
      });
    }
    if (request.method == 'GET' &&
        path == '/api/community/interactions/state') {
      interactionStateRequested = true;
      final held = viewerState;
      if (held != null) return held.future;
      return _json(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'posts': <String, dynamic>{
            postId: <String, dynamic>{
              'isLiked': likedForViewer,
              'likeCount': 4,
            },
          },
        },
      });
    }
    if (request.method == 'GET' && path.endsWith('/comments')) {
      return _json(<String, dynamic>{'success': true, 'data': <dynamic>[]});
    }
    return http.Response('{}', 404);
  }
}

class _RepostWriteApi implements BackendApiService {
  var reposts = 0;

  @override
  Future<CommunityPost> createRepost({
    required String originalPostId,
    String? content,
  }) async {
    reposts += 1;
    return CommunityPost(
      id: 'new-repost',
      authorId: 'viewer',
      authorName: 'Viewer',
      content: '',
      timestamp: DateTime.utc(2026, 12, 2),
    );
  }

  @override
  Future<void> trackAnalyticsEvent({
    required String eventType,
    String? postId,
    String? targetType,
    String? targetId,
    String? eventCategory,
    Map<String, dynamic>? metadata,
  }) async {}

  @override
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
    Iterable<String> artworkIds = const <String>[],
  }) async =>
      const CommunityInteractionStateBatch();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SilentChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // Failed reads count towards the shared service's outage mode, which
    // would answer a later test from the snapshot instead of the server.
    await PublicFallbackService().resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Unmocked, the store's platform channel answers only in real time.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().setAuthTokenForTesting('test-token');
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(http.Client());
  });

  testWidgets('a quick repost goes through the shared interactions',
      (tester) async {
    BackendApiService().setHttpClient(
      MockClient(_Backend(likedForViewer: false).handle),
    );
    final api = _RepostWriteApi();
    final interactions = CommunityInteractionsProvider(api: api);
    addTearDown(interactions.dispose);
    final collab = CollabProvider();
    final chat = _SilentChat();
    final previousOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: PostDetailScreen(postId: 'post-1'),
      size: const Size(390, 844),
      signedInProfile: qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ChangeNotifierProvider<CommunityInteractionsProvider>.value(
          value: interactions,
        ),
      ],
      settle: Duration.zero,
    );
    FlutterError.onError = previousOnError;
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final l10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;

    final repost = find.byTooltip(l10n.communityRepostButtonLabel);
    await tester.ensureVisible(repost);
    await tester.pump();
    await tester.tap(repost);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text(l10n.communityQuickRepostAction));
    await tester.pump(const Duration(milliseconds: 500));

    expect(api.reposts, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a reopened post shows the viewer’s own like as filled',
      (tester) async {
    final viewerState = Completer<http.Response>();
    final backend = _Backend(
      likedForViewer: true,
      viewerState: viewerState,
    );
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final collab = CollabProvider();
    final chat = _SilentChat();
    try {
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: PostDetailScreen(postId: 'post-1'),
        size: const Size(390, 844),
        signedInProfile: qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: Duration.zero,
      );
      FlutterError.onError = previousOnError;
      expect(errors, isEmpty);
      await tester.pump();
      for (var frame = 0;
          frame < 20 && !backend.interactionStateRequested;
          frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(backend.interactionStateRequested, isTrue);
      viewerState.complete(http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'posts': <String, dynamic>{
              'post-1': <String, dynamic>{
                'isLiked': true,
                'likeCount': 4,
              },
            },
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final like = find.descendant(
        of: find.byType(CommunityPostCard),
        matching: _likeAction(),
      );
      expect(like, findsOneWidget);
      expect(tester.widget<Semantics>(like).properties.toggled, isTrue);
      final card =
          tester.widget<CommunityPostCard>(find.byType(CommunityPostCard));
      expect(card.post.isLiked, isTrue);
      expect(errors, isEmpty);
    } finally {
      if (!viewerState.isCompleted) {
        viewerState.complete(http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'posts': <String, dynamic>{
                'post-1': <String, dynamic>{
                  'isLiked': false,
                  'likeCount': 4,
                },
              },
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        ));
      }
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets(
      'a private by-ID post disappears when its signed-in reader leaves in place',
      (tester) async {
    final backend = _Backend(
      likedForViewer: false,
      postId: 'private-group-post',
      privateForGuests: true,
      postContent: 'Words from the bound post.',
    );
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final collab = CollabProvider();
    final chat = _SilentChat();
    try {
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: const PostDetailScreen(postId: 'private-group-post'),
        signedInProfile: qaOwner(),
        profileProvider: profile,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: Duration.zero,
      );
      FlutterError.onError = previousOnError;
      expect(errors, isEmpty);
      for (var frame = 0; frame < 20 && backend.postReaders.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(backend.postReaders, hasLength(1));
      expect(backend.postReaders.single, startsWith('Bearer '));
      expect(find.text('Words from the bound post.'), findsOneWidget);

      AccountSessionFixture.end();
      profile.signOut();
      for (var frame = 0;
          frame < 20 && backend.postReaders.length < 2;
          frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // The answer reaches the page.
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final l10n = AppLocalizations.of(
        tester.element(find.byType(PostDetailScreen)),
      )!;
      expect(backend.postReaders, hasLength(2));
      expect(backend.postReaders.last, isNull);
      expect(find.text('Words from the bound post.'), findsNothing);
      expect(
        find.text(l10n.publicEntityGoneReason),
        findsOneWidget,
      );
      expect(errors, isEmpty);
    } finally {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets('a supplied owner-list post is dropped for a guest reader',
      (tester) async {
    final backend = _Backend(
      likedForViewer: false,
      postId: 'owner-list-post',
      privateForGuests: true,
      postContent: 'Words handed over from the owner list.',
    );
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final collab = CollabProvider();
    final chat = _SilentChat();
    try {
      final errors = await pumpProductSurface(
        tester,
        child: PostDetailScreen(
          post: CommunityPost(
            id: 'owner-list-post',
            authorName: 'Ana Umetnica',
            content: 'Words handed over from the owner list.',
            timestamp: DateTime.utc(2026, 10, 1),
          ),
        ),
        signedInProfile: qaOwner(),
        profileProvider: profile,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: Duration.zero,
      );
      await letSessionReadsAnswer(tester);
      expect(errors, isEmpty);
      expect(
          find.text('Words handed over from the owner list.'), findsOneWidget);
      expect(backend.postReaders, isEmpty,
          reason: 'the supplied owner row is rendered without a by-ID read');

      AccountSessionFixture.end();
      profile.signOut();
      for (var frame = 0; frame < 20 && backend.postReaders.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(backend.postReaders, <String?>[null]);
      expect(find.text('Words handed over from the owner list.'), findsNothing);
      expect(errors, isEmpty);
    } finally {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets('a public by-ID post is read again for the guest after sign-out',
      (tester) async {
    final backend = _Backend(
      likedForViewer: false,
      postId: 'public-post',
      privateForGuests: false,
      postContent: 'Words from the bound post.',
    );
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final collab = CollabProvider();
    final chat = _SilentChat();
    try {
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: const PostDetailScreen(postId: 'public-post'),
        signedInProfile: qaOwner(),
        profileProvider: profile,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: Duration.zero,
      );
      FlutterError.onError = previousOnError;
      expect(errors, isEmpty);
      for (var frame = 0; frame < 20 && backend.postReaders.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(backend.postReaders, hasLength(1));
      expect(backend.postReaders.single, startsWith('Bearer '));
      expect(find.text('Words from the bound post.'), findsOneWidget);

      AccountSessionFixture.end();
      profile.signOut();
      for (var frame = 0;
          frame < 20 && backend.postReaders.length < 2;
          frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // The answer reaches the page.
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(backend.postReaders, hasLength(2));
      expect(backend.postReaders.last, isNull);
      expect(find.text('Words from the bound post.'), findsOneWidget);
      expect(errors, isEmpty);
    } finally {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets('a guest first sign-in does not reload a by-ID public post',
      (tester) async {
    AccountSessionFixture.end();
    final backend = _Backend(
      likedForViewer: false,
      postId: 'guest-post',
      privateForGuests: false,
      postContent: 'Words from the bound post.',
    );
    BackendApiService().setHttpClient(MockClient(backend.handle));
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final collab = CollabProvider();
    final chat = _SilentChat();
    try {
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: const PostDetailScreen(postId: 'guest-post'),
        profileProvider: profile,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: Duration.zero,
      );
      FlutterError.onError = previousOnError;
      expect(errors, isEmpty);
      for (var frame = 0; frame < 20 && backend.postReaders.isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(backend.postReaders, <String?>[null]);
      expect(find.text('Words from the bound post.'), findsOneWidget);

      final owner = qaOwner();
      AccountSessionFixture.start(
        accountId: owner.userId ?? owner.id,
        wallet: owner.walletAddress,
      );
      profile.setCurrentUser(owner);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(backend.postReaders, <String?>[null]);
      expect(find.text('Words from the bound post.'), findsOneWidget);
      expect(errors, isEmpty);
    } finally {
      AccountSessionFixture.end();
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  testWidgets('the original of a repost opens through the desktop shell',
      (tester) async {
    BackendApiService()
        .setHttpClient(MockClient(_Backend(likedForViewer: false).handle));
    final collab = CollabProvider();
    final chat = _SilentChat();
    final original = CommunityPost(
      id: 'original-1',
      authorName: 'Ana Umetnica',
      content: 'The original painting.',
      timestamp: DateTime.utc(2026, 9, 1),
    );
    final repost = CommunityPost(
      id: 'post-1',
      authorName: 'Maja Novak',
      content: 'A line about the work.',
      timestamp: DateTime.utc(2026, 10, 1),
      postType: 'repost',
      originalPostId: original.id,
      originalPost: original,
    );
    final pushed = <Widget>[];
    try {
      final previousOnError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: DesktopShellScope(
          pushScreen: pushed.add,
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          child: PostDetailScreen(post: repost),
        ),
        size: const Size(1440, 1000),
        signedInProfile: qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<CollabProvider>.value(value: collab),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 500),
      );
      FlutterError.onError = previousOnError;
      expect(errors, isEmpty);
      await tester.tap(find.text(original.content));
      expect(pushed, hasLength(1));
      expect(pushed.single, isA<PostDetailScreen>());
      expect((pushed.single as PostDetailScreen).post?.id, original.id);
      // The viewer's own state still answers after two seconds.
      await tester.pump(const Duration(seconds: 2));
      expect(errors, isEmpty);
    } finally {
      collab.stopInvitePolling();
      chat.dispose();
      SocketService().disconnect();
    }
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    for (final (label, size) in const <(String, Size)>[
      ('320 square', Size(320, 320)),
      ('390 phone', Size(390, 320)),
      ('1440 short desktop', Size(1440, 400)),
    ]) {
      for (final status in const <int>[404, 503]) {
        testWidgets(
            'a missing or failed post keeps its action scrollable at '
            '$label, ${locale.languageCode}, $status, large text',
            (tester) async {
          var reads = 0;
          BackendApiService().setHttpClient(MockClient((request) async {
            if (request.method == 'GET' &&
                request.url.path == '/api/community/posts/missing') {
              if (request.url.queryParameters['source'] != 'orbit') {
                reads += 1;
              }
              return http.Response('{}', status);
            }
            return http.Response('{}', 200,
                headers: const {'content-type': 'application/json'});
          }));
          final places = <KubusPlace>[];
          final l10n = lookupAppLocalizations(locale);
          DesktopShellScope routeScope(Widget child) => DesktopShellScope(
                pushScreen: (_) {},
                popScreen: () {},
                navigateToRoute: (_) {},
                openPlace: places.add,
                openNotifications: () {},
                openFunctionsPanel: (_, {content}) {},
                setFunctionsPanelContent: (_) {},
                closeFunctionsPanel: () {},
                canPop: true,
                child: child,
              );
          final previousOnError = FlutterError.onError;
          final errors = await pumpProductSurface(
            tester,
            size: size,
            locale: locale,
            textScale: 2,
            child: routeScope(
              Builder(
                  builder: (context) => Scaffold(
                        body: Center(
                          child: TextButton(
                            key: const ValueKey<String>('open-missing-post'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => routeScope(
                                  const PostDetailScreen(postId: 'missing'),
                                ),
                              ),
                            ),
                            child: const Text('Open'),
                          ),
                        ),
                      )),
            ),
            settle: Duration.zero,
          );
          FlutterError.onError = previousOnError;
          expect(errors, isEmpty);
          await tester
              .tap(find.byKey(const ValueKey<String>('open-missing-post')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          for (var frame = 0; frame < 12; frame += 1) {
            await tester.pump();
          }

          final action = find.text(
            status == 404 ? l10n.commonOpenMap : l10n.commonRetry,
            // Under the title of a low window: reached by scrolling.
            skipOffstage: false,
          );
          expect(action, findsOneWidget);
          expect(find.byTooltip(l10n.commonBack), findsOneWidget);
          final initialReads = reads;
          if (status == 503) {
            // A plain 503 is asked once; only the restriction reply is asked
            // again by the read itself. The page's Retry adds exactly one.
            expect(initialReads, 1);
          }
          final scrollable = find
              .ancestor(of: action, matching: find.byType(Scrollable))
              .first;
          await tester.dragUntilVisible(
            action,
            scrollable,
            const Offset(0, -80),
          );
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          await tester.tap(action);
          for (var frame = 0; frame < 12; frame += 1) {
            await tester.pump();
          }
          if (status == 404) {
            expect(places, <KubusPlace>[KubusPlace.map]);
          } else {
            expect(reads - initialReads, 1);
            expect(find.text(l10n.commonRetry), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          expect(errors, isEmpty);
        });
      }
    }
  }
}
