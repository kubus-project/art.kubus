import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_post_video_slide.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/block_server.dart';
import '../../support/qa_font_loader.dart';

const _postsPath = '/api/community/posts/following';
const _eventsPath = '/api/institutions/following/events';

class _PublicStories extends HomeStories {
  _PublicStories({
    required Future<HomeEventsPage> events,
    required Future<List<CommunityPost>> posts,
  })  : _publicEvents = events,
        _publicPosts = posts,
        super(signedIn: true, wallet: '');

  final Future<HomeEventsPage> _publicEvents;
  final Future<List<CommunityPost>> _publicPosts;

  @override
  void retryEvents() {}

  @override
  void retryPeople() {}

  @override
  void retryPosts() {}

  @override
  Future<HomeEventsPage> get events => _publicEvents;

  @override
  Future<List<CommunityPost>> get posts => _publicPosts;
}

CommunityPost _post(String id, String content) => CommunityPost(
      id: id,
      authorId: 'artist-$id',
      authorName: 'Artist $id',
      content: content,
      timestamp: DateTime.utc(2026, 12, 12),
    );

KubusEvent _event(String id, String title) => KubusEvent(
      id: id,
      title: title,
      startsAt: DateTime.utc(2026, 12, 20, 10),
      status: 'published',
      scheduleStatus: 'scheduled',
      timeZone: 'Europe/Ljubljana',
    );

Map<String, Object?> _postJson(
  String id,
  String content, {
  String? wallet,
}) =>
    {
      'id': id,
      'content': content,
      'createdAt': '2026-12-12T10:00:00Z',
      'author': {
        'userId': 'artist-$id',
        'displayName': 'Artist $id',
        if (wallet != null) 'walletAddress': wallet,
      },
    };

Map<String, Object?> _eventJson(String id, String title) => {
      'id': id,
      'title': title,
      'startsAt': '2026-12-20T10:00:00Z',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'venue': {'id': 'venue', 'name': 'Venue'},
      'organizers': <Object>[],
      'followedInstitutionIds': ['venue'],
    };

http.Response _json(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

Future<void> _pumpHome(
  WidgetTester tester, {
  required HomeFollowingProvider provider,
  required HomeStories stories,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                HomeProgrammeChapter(stories, const [], () {}, (_) {},
                    now: DateTime.utc(2026, 12, 19, 10)),
                HomeFeed(stories, () {}, () {}),
                HomeFollow(stories, () {}, () {}),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  // The block list is read before any post is shown.
  await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  late BackendApiService api;
  late HomeFollowingProvider provider;

  // Once per process and kept: started inside a widget test's own clock it
  // could stay unfinished and hold every later read of a block list.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AccountIdentity.adoptLegacyRecords('first-account');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    api = BackendApiService()..setAuthTokenForTesting(null);
  });

  tearDown(() {
    BlockListService().setReadAccountSetOverrideForTesting(null);
    provider.dispose();
    AccountSessionFixture.end();
    api
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  _PublicStories stories() => _PublicStories(
        events: Future.value(
            (rows: [_event('public-event', 'Public event')], hasMore: false)),
        posts: Future.value([_post('public-post', 'Public post')]),
      );

  void signInProvider() {
    AccountSessionFixture.start(accountId: 'viewer');
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'viewer'));
    provider = HomeFollowingProvider(api: api)..initialize();
  }

  testWidgets('a followed event without a zone still says its day and hour',
      (tester) async {
    api.setHttpClient(MockClient((request) async => _json({
          'success': true,
          if (request.url.path == _eventsPath)
            'events': [
              {
                ..._eventJson('venue', 'Open studio'),
                'startsAt': '${DateTime.now().year}-12-20T10:00:00Z',
                'timeZone': null,
              },
            ]
          else
            'data': [_postJson('print', 'Print')],
          'pagination': {'nextCursor': null},
        })));
    signInProvider();
    await _pumpHome(tester, provider: provider, stories: stories());
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    final section = find.byType(HomeFollowingSection);
    expect(find.descendant(of: section, matching: find.text('Open studio')),
        findsOneWidget);
    expect(
        find.descendant(
            of: section, matching: find.textContaining('Not available')),
        findsNothing);
    expect(find.descendant(of: section, matching: find.text('20')),
        findsOneWidget);
  });

  testWidgets(
      'a posterless following post shows a film glyph, not a film image',
      (tester) async {
    api.setHttpClient(MockClient((request) async => _json({
          'success': true,
          if (request.url.path == _eventsPath)
            'events': <Object>[]
          else
            'data': [
              {
                ..._postJson('film', 'Short film'),
                'mediaUrls': ['https://example.test/clip.mp4'],
              },
            ],
          'pagination': {'nextCursor': null},
        })));
    signInProvider();
    await _pumpHome(tester, provider: provider, stories: stories());

    final section = find.byType(HomeFollowingSection);
    expect(
      find.descendant(
        of: section,
        matching: find.byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.video,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: section,
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Image) return false;
          final image = widget.image;
          return image is NetworkImage && image.url.endsWith('.mp4');
        }),
      ),
      findsNothing,
    );
  });

  testWidgets('a mixed following post shows its still and media count',
      (tester) async {
    api.setHttpClient(MockClient((request) async => _json({
          'success': true,
          if (request.url.path == _eventsPath)
            'events': <Object>[]
          else
            'data': [
              {
                ..._postJson('mixed', 'A mixed post'),
                'mediaUrls': [
                  'https://example.test/clip.mp4',
                  'https://example.test/frame.jpg',
                ],
              },
            ],
          'pagination': {'nextCursor': null},
        })));
    signInProvider();
    await _pumpHome(tester, provider: provider, stories: stories());

    final section = find.byType(HomeFollowingSection);
    expect(
        find.descendant(of: section, matching: find.text('+1')),
        AppConfig.isFeatureEnabled('communityMultiMedia')
            ? findsOneWidget
            : findsNothing);
    expect(
      find.descendant(
        of: section,
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Image) return false;
          final image = widget.image;
          return image is NetworkImage && image.url.endsWith('/frame.jpg');
        }),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: section,
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Image) return false;
          final image = widget.image;
          return image is NetworkImage && image.url.endsWith('.mp4');
        }),
      ),
      findsNothing,
    );
  });

  for (final width in [320.0, 390.0, 1440.0]) {
    testWidgets('Following uses Home reading edges and visible type at $width',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      api.setHttpClient(MockClient((request) async => _json({
            'success': true,
            if (request.url.path == _eventsPath)
              'events': [
                {
                  ..._eventJson('venue', 'Open studio'),
                  'startsAt': '${DateTime.now().year}-12-20T10:00:00Z'
                },
              ]
            else
              'data': [_postJson('print', 'Print')],
            'pagination': {'nextCursor': null},
          })));
      signInProvider();
      await _pumpHome(tester, provider: provider, stories: stories());
      await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
      await tester.pump();

      final section = find.byType(HomeFollowingSection);
      final context = tester.element(section);
      final l = AppLocalizations.of(context)!;
      final grid = KubusGrid.forWidth(width);
      final all =
          find.descendant(of: section, matching: find.text(l.mapFilterAll));
      final text = tester.widget<Text>(all);
      expect(text.style?.color, KubusFamilyColors.light.active);
      expect(text.style?.fontSize, 15);
      expect(tester.getTopLeft(section).dx, closeTo(grid.readingX, .01));
      final headings =
          find.descendant(of: section, matching: find.byType(HomeHeading));
      expect(headings, findsNWidgets(2));
      expect(tester.getTopLeft(headings.first).dx, closeTo(grid.readingX, .01));
      expect(tester.getTopLeft(headings.last).dx,
          closeTo(grid.isDesktop ? grid.x(8) : grid.readingX, .01));
      expect(
          find.descendant(of: headings.first, matching: all), findsOneWidget);
      expect(
          find.descendant(
              of: headings.last,
              matching: find.byKey(const ValueKey('following-event-period'))),
          findsOneWidget);
      expect(tester.getSize(headings.first).height, 44);
      expect(tester.getSize(headings.last).height, 44);
      final stair = find.descendant(
          of: find.byType(HomeFollow), matching: find.text('Artist print'));
      expect(
          tester.getTopLeft(section).dy,
          closeTo(
              grid.isDesktop
                  ? tester.getTopLeft(find.byType(HomeFollow)).dy
                  : tester.getBottomLeft(stair.first).dy + KubusSpace.s34,
              .01));
      final row = tester.widget<HomeRow>(
          find.descendant(of: section, matching: find.byType(HomeRow)));
      expect(row.programme?.day, '20');
      // Large letters take the date on one line: day first, as everywhere.
      expect(row.programme?.line, matches(RegExp(r'^20 [A-Z][a-z]+$')));
      expect(row.programme?.year, isNull);
      expect(row.programme?.detail, contains('Venue'));
      final caption = find.ancestor(
        of: find.text('Print'),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(caption.first).height, greaterThanOrEqualTo(44));
      expect(tester.widget<Text>(find.text('Print')).maxLines, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'public Home rows render while private Following reads are pending',
      (tester) async {
    final postsReply = Completer<http.Response>();
    final eventsReply = Completer<http.Response>();
    api.setHttpClient(MockClient((request) {
      if (request.url.path == _postsPath) return postsReply.future;
      if (request.url.path == _eventsPath) return eventsReply.future;
      return Future.value(_json({'success': true, 'data': []}));
    }));
    signInProvider();
    await _pumpHome(tester, provider: provider, stories: stories());

    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeProgrammeChapter)))!;
    expect(find.text(l10n.homeBoardNoEvents), findsNothing);
    expect(find.text(l10n.userProfileNoPostsTitle), findsNothing);

    postsReply.complete(_json({'success': true, 'data': []}));
    eventsReply.complete(_json({'success': true, 'events': []}));
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
  });

  testWidgets('private Following failures leave public Home rows visible',
      (tester) async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath || request.url.path == _eventsPath) {
        return _json({'success': false}, status: 503);
      }
      return _json({'success': true, 'data': []});
    }));
    signInProvider();
    await _pumpHome(tester, provider: provider, stories: stories());
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);
  });

  testWidgets(
      'late Following IDs move duplicates and preserve other public rows',
      (tester) async {
    final postsReply = Completer<http.Response>();
    final eventsReply = Completer<http.Response>();
    api.setHttpClient(MockClient((request) {
      if (request.url.path == _postsPath) return postsReply.future;
      if (request.url.path == _eventsPath) return eventsReply.future;
      return Future.value(_json({'success': true, 'data': []}));
    }));
    signInProvider();
    final publicStories = _PublicStories(
      events: Future.value((
        rows: [
          _event('shared-event', 'Shared event'),
          _event('public-event', 'Public event'),
        ],
        hasMore: false,
      )),
      posts: Future.value([
        _post('shared-post', 'Shared post'),
        _post('public-post', 'Public post'),
      ]),
    );
    await _pumpHome(tester, provider: provider, stories: publicStories);

    expect(find.text('Shared event'), findsOneWidget);
    expect(find.text('Shared post'), findsOneWidget);
    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);

    postsReply.complete(_json({
      'success': true,
      'data': [_postJson('shared-post', 'Shared post')],
      'pagination': {'nextCursor': null},
    }));
    eventsReply.complete(_json({
      'success': true,
      'events': [_eventJson('shared-event', 'Shared event')],
      'pagination': {'nextCursor': null},
    }));
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('Shared event'), findsOneWidget);
    expect(find.text('Shared post'), findsOneWidget);
    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);
    expect(
      find.descendant(
          of: find.byType(HomeFollowingSection),
          matching: find.text('Shared post')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: find.byType(HomeFeed), matching: find.text('Shared post')),
      findsNothing,
    );
    expect(
      find.descendant(
          of: find.byType(HomeFollowingSection),
          matching: find.text('Shared event')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: find.byType(HomeProgramme), matching: find.text('Shared event')),
      findsNothing,
    );
  });

  testWidgets(
      'what also stands under Follow never makes Home say that there is nothing',
      (tester) async {
    final postsReply = Completer<http.Response>();
    final eventsReply = Completer<http.Response>();
    api.setHttpClient(MockClient((request) {
      if (request.url.path == _postsPath) return postsReply.future;
      if (request.url.path == _eventsPath) return eventsReply.future;
      return Future.value(_json({'success': true, 'data': []}));
    }));
    signInProvider();
    final publicStories = _PublicStories(
      events: Future.value((
        rows: [_event('shared-event', 'Shared event')],
        hasMore: false,
      )),
      posts: Future.value([_post('shared-post', 'Shared post')]),
    );
    await _pumpHome(tester, provider: provider, stories: publicStories);

    expect(find.text('Shared event'), findsOneWidget);
    expect(find.text('Shared post'), findsOneWidget);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeProgrammeChapter)))!;
    expect(find.text(l10n.homeBoardNoEvents), findsNothing);
    expect(find.text(l10n.userProfileNoPostsTitle), findsNothing);

    postsReply.complete(_json({
      'success': true,
      'data': [_postJson('shared-post', 'Shared post')],
      'pagination': {'nextCursor': null},
    }));
    eventsReply.complete(_json({
      'success': true,
      'events': [_eventJson('shared-event', 'Shared event')],
      'pagination': {'nextCursor': null},
    }));
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(
        find.descendant(
            of: find.byType(HomeFollowingSection),
            matching: find.text('Shared event')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(HomeProgramme),
            matching: find.text('Shared event')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(HomeFollowingSection),
            matching: find.text('Shared post')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(HomeFeed), matching: find.text('Shared post')),
        findsNothing);
    expect(find.text(l10n.homeBoardNoEvents), findsNothing);
    expect(find.text(l10n.userProfileNoPostsTitle), findsNothing);
  });

  testWidgets(
      'a followed creator event appears exactly once on Home in the programme',
      (tester) async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath) {
        return _json({
          'success': true,
          'data': [
            {
              'id': 'creator-post',
              'content': 'Creator post',
              'createdAt': '2026-12-12T10:00:00Z',
              'author': {
                'userId': '11111111-2222-4333-8444-555555555555',
                'displayName': 'Followed creator',
              },
            }
          ],
          'pagination': {'nextCursor': null},
        });
      }
      if (request.url.path == _eventsPath) {
        return _json({
          'success': true,
          'events': [],
          'pagination': {'nextCursor': null},
        });
      }
      return _json({'success': true, 'data': []});
    }));
    signInProvider();
    final publicStories = _PublicStories(
      events: Future.value((
        rows: [
          KubusEvent(
            id: 'creator-event',
            title: 'Creator event',
            startsAt: DateTime.utc(2026, 12, 20, 10),
            status: 'published',
            scheduleStatus: 'scheduled',
            timeZone: 'Europe/Ljubljana',
            host: const UserSummaryDto(
                id: '11111111-2222-4333-8444-555555555555',
                displayName: 'Followed creator'),
          ),
        ],
        hasMore: false,
      )),
      posts: Future.value(const <CommunityPost>[]),
    );
    await _pumpHome(tester, provider: provider, stories: publicStories);
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(provider.posts.items.single.authorUserId,
        '11111111-2222-4333-8444-555555555555');
    expect(
        find.descendant(
            of: find.byType(HomeProgramme),
            matching: find.text('Creator event')),
        findsOneWidget,
        reason:
            'R16 keeps followed creators’ events once in the public programme');
    expect(
        find.descendant(
            of: find.byType(HomeFollowingSection),
            matching: find.text('Creator event')),
        findsNothing);
    expect(find.text('Creator event'), findsOneWidget);
  });

  testWidgets('followed posts respond to account scoped blocks immediately',
      (tester) async {
    const wallet = '0x1111111111111111111111111111111111111111';
    final server = FakeBlockServer()..know(wallet: wallet);
    api.setHttpClient(MockClient((request) async =>
        server.answer(request) ??
        _json({
          'success': true,
          if (request.url.path == _eventsPath)
            'events': <Object>[]
          else
            'data': [
              _postJson('blocked', 'Blocked post', wallet: wallet),
              _postJson('visible', 'Visible post'),
            ],
          'pagination': {'nextCursor': null},
        })));

    final blocks = BlockListService();
    await tester.runAsync(() async {
      AccountSessionFixture.start(accountId: 'viewer-a');
      await blocks.blockWallet(wallet);
    });
    provider = HomeFollowingProvider(api: api)..initialize();
    await _pumpHome(tester, provider: provider, stories: stories());
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(provider.posts.items.map((post) => post.id), ['visible']);
    expect(find.text('Blocked post'), findsNothing);

    await tester.runAsync(() => blocks.unblockWallet(wallet));
    await tester.pump();
    expect(provider.posts.items.map((post) => post.id), ['blocked', 'visible']);
    expect(find.text('Blocked post'), findsOneWidget);
  });

  testWidgets('a public post shows its author, its film and its words',
      (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.setHttpClient(MockClient(
        (request) async => _json({'success': true, 'data': <Object>[]})));
    provider = HomeFollowingProvider(api: api)..initialize();
    const film = 'https://example.invalid/uploads/film-1080x1920.mp4';
    const words = 'art has an address.';
    await _pumpHome(
      tester,
      provider: provider,
      stories: _PublicStories(
        events: Future.value((rows: <KubusEvent>[], hasMore: false)),
        posts: Future.value([
          _post('film', words)
              .copyWith(imageUrl: film, mediaUrls: const [film]),
          _post('words', 'Only words'),
        ]),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    Finder inFeed(Finder inner) =>
        find.descendant(of: find.byType(HomeFeed), matching: inner);
    expect(inFeed(find.byType(CommunityPostVideoSlide)), findsOneWidget,
        reason: 'a film is played, never asked for as a photograph');
    expect(inFeed(find.byType(HomePhoto)), findsNothing);
    expect(inFeed(find.byType(HomeIdentityPortrait)), findsNWidgets(2),
        reason: 'each post shows who wrote it');
    expect(
        inFeed(find.textContaining(words, findRichText: true)), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HomeFeed drops id-less posts before assigning row keys',
      (tester) async {
    var publicPostReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') {
        publicPostReads++;
        final page = request.url.queryParameters['page'];
        final posts = page == '1'
            ? List<Map<String, Object?>>.generate(
                100,
                (index) =>
                    _postJson('widget-post-$index', 'Widget post $index'),
              )
            : [
                _postJson('widget-post-1', 'Repeated public post'),
                _postJson('widget-post-100', 'Final public post'),
              ];
        if (page == '1') {
          posts[0] = {...posts[0], 'id': '', 'content': 'First malformed'};
          posts[2] = {...posts[2], 'id': '', 'content': 'Second malformed'};
        }
        return _json({
          'success': true,
          'data': posts,
          'pagination': {'limit': 100, 'nextCursor': null},
        });
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': []},
        });
      }
      return _json({'success': true, 'data': []});
    }));
    provider = HomeFollowingProvider(api: api)..initialize();
    final stories = HomeStories(
      signedIn: false,
      wallet: '',
      backendApiService: api,
    );

    await _pumpHome(tester, provider: provider, stories: stories);
    await tester.pumpAndSettle();

    expect(publicPostReads, 1);
    expect(find.byType(HomeFeed), findsOneWidget);
    expect(find.text('Widget post 1'), findsOneWidget);
    expect(find.text('Widget post 99'), findsNothing);
    expect(find.text('Final public post'), findsNothing);
    expect(find.text('Repeated public post'), findsNothing);
    expect(find.text('First malformed'), findsNothing);
    expect(find.text('Second malformed'), findsNothing);
    expect(find.byKey(const ValueKey<String>('post:')), findsNothing);
    expect(tester.takeException(), isNull,
        reason: 'HomeFeed has no duplicate or empty post keys');
  });

  testWidgets('Home keeps its first page and retries the failed next page',
      (tester) async {
    tester.view.physicalSize = const Size(390, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var pageTwoReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts') {
        final page = request.url.queryParameters['page'];
        if (page == '2') {
          pageTwoReads++;
          if (pageTwoReads == 1) {
            return _json({'success': false, 'error': 'unavailable'},
                status: 404);
          }
          return _json({
            'success': true,
            'data': [_postJson('page-two-post', 'Retried second page')],
          });
        }
        return _json({
          'success': true,
          'data': [
            for (var index = 0; index < 100; index++)
              _postJson('page-one-$index', 'First page post $index'),
          ],
          'pagination': {'limit': 100, 'nextCursor': null},
        });
      }
      if (request.url.path == '/api/events') {
        return _json({
          'success': true,
          'data': {'events': <Object>[]}
        });
      }
      return _json({'success': true, 'data': []});
    }));
    provider = HomeFollowingProvider(api: api);
    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 500),
                HomePageDemand(
                  threshold: 0,
                  onNearEnd: () async {
                    await stories.loadMorePosts();
                    setState(() {});
                  },
                  child: HomeFeed(stories, () {}, stories.retryPosts),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('First page post 0'), findsOneWidget);

    for (var attempt = 0; attempt < 4 && pageTwoReads == 0; attempt++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
    }
    expect(pageTwoReads, 1);
    expect(find.text('First page post 0'), findsOneWidget);
    final l10n = AppLocalizations.of(tester.element(find.byType(HomeFeed)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('Retried second page'), findsNothing);

    // The message stands below all hundred loaded posts, which are revealed
    // while scrolling. Reaching it does not ask again by itself.
    for (var attempt = 0;
        attempt < 80 &&
            tester.getCenter(find.text(l10n.commonRetry)).dy >
                tester.view.physicalSize.height / tester.view.devicePixelRatio -
                    40;
        attempt++) {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -280),
      );
      await tester.pumpAndSettle();
    }
    expect(pageTwoReads, 1);
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(pageTwoReads, 2, reason: 'Retry repeats page two');
    expect(find.text('First page post 0'), findsOneWidget);
    expect(find.text('Retried second page'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });

  testWidgets(
      'guest sees public Home without private requests or empty Following',
      (tester) async {
    var privateRequests = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath || request.url.path == _eventsPath) {
        privateRequests++;
      }
      return _json({'success': true, 'data': []});
    }));
    provider = HomeFollowingProvider(api: api)..initialize();
    await _pumpHome(tester, provider: provider, stories: stories());

    expect(privateRequests, 0);
    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);
    expect(find.byType(HomeFollowingSection), findsOneWidget);
    expect(find.text('Following'), findsNothing);
  });

  testWidgets(
      'disabled Following leaves public Home visible without its section',
      (tester) async {
    var privateRequests = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath || request.url.path == _eventsPath) {
        privateRequests++;
      }
      return _json({'success': true, 'data': []});
    }));
    AccountSessionFixture.start(accountId: 'viewer');
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'viewer'));
    provider = HomeFollowingProvider(api: api, followingEnabled: false)
      ..initialize();
    await _pumpHome(tester, provider: provider, stories: stories());
    // The stored block list of a signed-in account is read first.
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(privateRequests, 0);
    expect(find.text('Public event'), findsOneWidget);
    expect(find.text('Public post'), findsOneWidget);
    expect(find.text('Following'), findsNothing);
  });

  testWidgets('Following withholds posts until its block-list Retry succeeds',
      (tester) async {
    AccountSessionFixture.start(accountId: 'home-following-block-read');
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'home-following-block-read'));
    var blockReads = 0;
    BlockListService().setReadAccountSetOverrideForTesting((_) async {
      blockReads++;
      if (blockReads == 1) throw StateError('store unavailable');
      return <String>{};
    });
    var postReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath) {
        postReads++;
        return _json({
          'success': true,
          'data': [_postJson('retry-following', 'Visible after retry')],
          'pagination': {'nextCursor': null},
        });
      }
      if (request.url.path == _eventsPath) {
        return _json({
          'success': true,
          'events': <Object>[],
          'pagination': {'nextCursor': null},
        });
      }
      return _json({'success': true, 'data': []});
    }));
    provider = HomeFollowingProvider(api: api)..initialize();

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
          body: HomeFollowingSection(
            onOpenCommunity: _noop,
            panelInvites: false,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeFollowingSection)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('Visible after retry'), findsNothing);
    expect(postReads, 0,
        reason: 'Following posts are not fetched before the safety read');

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(blockReads, 2);
    expect(postReads, 1);
    expect(find.text('Visible after retry'), findsOneWidget);
  });
}

void _noop() {}
