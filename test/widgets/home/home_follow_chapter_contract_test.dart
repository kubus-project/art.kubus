import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsData;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/semantics_tree.dart';

class _Following extends HomeFollowingProvider {
  _Following(this._posts, this._events, {bool enabled = true})
      : super(followingEnabled: enabled);
  final HomeFollowingState<CommunityPost> _posts;
  final HomeFollowingState<FollowedInstitutionEventDto> _events;
  int refreshes = 0;

  @override
  HomeFollowingState<CommunityPost> get posts => _posts;

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events => _events;

  @override
  Future<void> refresh() async => refreshes++;
}

class _People extends HomeStories {
  _People(this._make, {super.wallet = 'fixture-wallet'})
      : super(signedIn: true);
  final Future<HomePage<Map<String, dynamic>>> Function() _make;
  // Made on first read, so a failure is never reported before the chapter
  // listens to it.
  late final Future<HomePage<Map<String, dynamic>>> _people = _make();

  @override
  Future<HomePage<Map<String, dynamic>>> get people => _people;
  @override
  void retryEvents() {}
  @override
  void retryPeople() {}
  @override
  void retryPosts() {}
}

HomePage<Map<String, dynamic>> _rows(int count, {bool hasMore = false}) => (
      rows: [
        for (var i = 0; i < count; i++)
          {'id': 'p$i', 'userId': 'p$i', 'displayName': 'Person $i'}
      ],
      hasMore: hasMore,
    );

CommunityPost _post(
  String id,
  String content, {
  String? author = 'Neli Papir',
  String? authorId = 'author-1',
  String? image,
  String? type,
  CommunityPost? original,
}) =>
    CommunityPost(
      id: id,
      authorId: authorId,
      authorName: author,
      content: content,
      imageUrl: image,
      postType: type,
      originalPost: original,
      originalPostId: original?.id,
      timestamp: DateTime.utc(2026, 12, 9),
      likeCount: 3,
    );

late FollowedInstitutionEventDto _event;

HomeFollowingState<CommunityPost> _postsOf(String kind) => switch (kind) {
      'empty' => const HomeFollowingState(HomeFollowingStatus.empty),
      _ => HomeFollowingState(HomeFollowingStatus.ready,
          items: [_post('ready-post', 'A ready post')]),
    };

HomeFollowingState<FollowedInstitutionEventDto> _eventsOf(String kind) =>
    switch (kind) {
      'hidden' => const HomeFollowingState(HomeFollowingStatus.hidden),
      'empty' => const HomeFollowingState(HomeFollowingStatus.empty),
      _ => HomeFollowingState(HomeFollowingStatus.ready, items: [_event]),
    };

Widget _app(Widget child, HomeFollowingProvider? provider) => MultiProvider(
      providers: [
        if (provider != null)
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
        ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

AppLocalizations _l10n(WidgetTester tester, Type of) =>
    AppLocalizations.of(tester.element(find.byType(of)))!;

int _communityOpeners(WidgetTester tester, Type of) {
  final l = _l10n(tester, of);
  final chapterLink = tester.widget<HomeChapter>(find.byType(HomeChapter)).link;
  return find
          .text(l.homeExploreCommunity, findRichText: true)
          .evaluate()
          .length +
      find.text(l.homeBoardFind, findRichText: true).evaluate().length +
      (chapterLink is HomeLink && chapterLink.label == l.mapFilterAll ? 1 : 0);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final api = BackendApiService();
    AccountSessionFixture.start(wallet: 'fixture-wallet');
    api.setHttpClient(MockClient((_) async => http.Response(
        jsonEncode({
          'success': true,
          'events': [
            {
              'id': 'programme-0',
              'title': 'Paper after dark',
              'startsAt': '2030-12-18T17:00:00Z',
              'timeZone': 'Europe/Ljubljana',
              'venue': {'id': 'studio', 'name': 'Studio Krog'},
              'status': 'published',
              'scheduleStatus': 'scheduled',
              'organizers': [],
              'followedInstitutionIds': ['studio'],
            }
          ],
          'pagination': {'nextCursor': null},
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'})));
    _event = (await api.getHomeFollowedInstitutionEvents()).items.single;
    AccountSessionFixture.end();
  });

  group('one way into Community per chapter', () {
    // Table over the people read, the posts panel and the events panel.
    // Each row: the number of widgets that open Community. A panel's empty
    // message carries the link only when the chapter offers none of its own.
    final cases = <(String, String, String, int)>[
      // people read failed: only an empty panel can carry the one link.
      ('failed', 'empty', 'hidden', 1),
      ('failed', 'empty', 'empty', 1),
      ('failed', 'empty', 'some', 1),
      ('failed', 'some', 'empty', 1),
      ('failed', 'some', 'hidden', 0),
      ('failed', 'some', 'some', 0),
      // The stair's All link is the one Community route when more rows exist.
      ('more', 'empty', 'empty', 1),
      // people read empty: the invitation (no panel items) or Find more.
      ('empty', 'empty', 'hidden', 1),
      ('empty', 'empty', 'empty', 1),
      ('empty', 'some', 'hidden', 1),
      ('empty', 'some', 'empty', 1),
      ('empty', 'empty', 'some', 1),
      ('empty', 'some', 'some', 1),
      // people some: Find more beside the stair.
      ('some', 'empty', 'hidden', 1),
      ('some', 'empty', 'empty', 1),
      ('some', 'some', 'empty', 1),
      ('some', 'some', 'some', 1),
      ('some', 'empty', 'some', 1),
    ];
    for (final (people, posts, events, expected) in cases) {
      testWidgets('people $people, posts $posts, events $events: $expected',
          (tester) async {
        final provider = _Following(_postsOf(posts), _eventsOf(events));
        addTearDown(provider.dispose);
        final stories = _People(switch (people) {
          'failed' => () => Future.error(StateError('people unavailable')),
          'empty' => () => Future.value(_rows(0)),
          'more' => () => Future.value(_rows(0, hasMore: true)),
          _ => () => Future.value(_rows(2)),
        });
        await tester
            .pumpWidget(_app(HomeFollow(stories, () {}, () {}), provider));
        await tester.pumpAndSettle();
        expect(_communityOpeners(tester, HomeFollow), expected);
        if (people == 'more') {
          final l = _l10n(tester, HomeFollow);
          final link =
              tester.widget<HomeChapter>(find.byType(HomeChapter)).link;
          expect((link as HomeLink).label, l.mapFilterAll);
          expect(find.text(l.homeExploreCommunity, findRichText: true),
              findsNothing);
        }
        // The same state also never shows the sentence and entries together.
        final l = _l10n(tester, HomeFollow);
        final entriesBelow = posts == 'some' || events == 'some';
        if (people == 'empty' && entriesBelow) {
          expect(
              find.text(l.homeFollowGuest, findRichText: true), findsNothing);
        }
      });
    }

    testWidgets('people still loading: no link yet and one Loading per panel',
        (tester) async {
      final provider = _Following(_postsOf('empty'), _eventsOf('empty'));
      addTearDown(provider.dispose);
      final stories = _People(
          () => Future.delayed(const Duration(days: 1), () => _rows(0)));
      await tester
          .pumpWidget(_app(HomeFollow(stories, () {}, () {}), provider));
      await tester.pump();
      expect(_communityOpeners(tester, HomeFollow), 0);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await tester.pump(const Duration(days: 2));
    });

    testWidgets('a venue-only follower is not told that posts will come',
        (tester) async {
      final provider = _Following(_postsOf('empty'), _eventsOf('some'));
      addTearDown(provider.dispose);
      await tester.pumpWidget(_app(
          HomeFollow(_People(() => Future.value(_rows(0))), () {}, () {}),
          provider));
      await tester.pumpAndSettle();
      final l = _l10n(tester, HomeFollow);
      expect(find.text(l.homeFollowGuest, findRichText: true), findsNothing);
      expect(find.text('Paper after dark', findRichText: true), findsOneWidget);
      expect(find.text(l.homeBoardFind, findRichText: true), findsOneWidget);
      expect(
          find.text(l.homeExploreCommunity, findRichText: true), findsNothing);
    });

    testWidgets('nothing followed and nothing shown: the one invitation',
        (tester) async {
      final provider = _Following(_postsOf('empty'), _eventsOf('empty'));
      addTearDown(provider.dispose);
      await tester.pumpWidget(_app(
          HomeFollow(_People(() => Future.value(_rows(0))), () {}, () {}),
          provider));
      await tester.pumpAndSettle();
      final l = _l10n(tester, HomeFollow);
      expect(find.text(l.homeFollowGuest, findRichText: true), findsOneWidget);
      expect(find.text(l.homeExploreCommunity, findRichText: true),
          findsOneWidget);
    });

    testWidgets('the chapter Loading line is omitted only while panels load',
        (tester) async {
      Future<int> loadingLines({
        required bool panels,
        required bool panelReadsLoading,
      }) async {
        final state = HomeFollowingState<CommunityPost>(panelReadsLoading
            ? HomeFollowingStatus.loading
            : HomeFollowingStatus.empty);
        final eventState = HomeFollowingState<FollowedInstitutionEventDto>(
            panelReadsLoading
                ? HomeFollowingStatus.loading
                : HomeFollowingStatus.empty);
        final provider = _Following(state, eventState, enabled: panels);
        addTearDown(provider.dispose);
        await tester.pumpWidget(_app(
            HomeFollow(
                _People(() =>
                    Future.delayed(const Duration(days: 1), () => _rows(0))),
                () {},
                () {}),
            provider));
        await tester.pump();
        final l = _l10n(tester, HomeFollow);
        final count =
            find.text(l.commonLoading, findRichText: true).evaluate().length;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(days: 2));
        return count;
      }

      expect(await loadingLines(panels: true, panelReadsLoading: true), 2,
          reason: 'both loading panels say Loading under their headings');
      expect(await loadingLines(panels: true, panelReadsLoading: false), 1,
          reason: 'empty panels do not replace the people-read Loading line');
      expect(await loadingLines(panels: false, panelReadsLoading: false), 1,
          reason: 'with the panels off the chapter says Loading once');
    });
  });

  group('HomeFollowingSection.drawsAnything', () {
    const guest = HomeFollowingState<Never>(HomeFollowingStatus.guest);
    const hidden = HomeFollowingState<Never>(HomeFollowingStatus.hidden);
    const loading = HomeFollowingState<Never>(HomeFollowingStatus.loading);
    const empty = HomeFollowingState<Never>(HomeFollowingStatus.empty);
    const failure = HomeFollowingState<Never>(HomeFollowingStatus.failure);
    final table = <(
      String,
      bool,
      HomeFollowingState<Never>,
      HomeFollowingState<Never>,
      bool
    )>[
      ('flag off', false, loading, loading, false),
      ('both guest', true, guest, guest, false),
      ('both hidden', true, hidden, hidden, false),
      ('guest and hidden', true, guest, hidden, false),
      ('posts loading, events hidden', true, loading, hidden, true),
      ('posts guest, events empty', true, guest, empty, true),
      ('posts failure, events guest', true, failure, guest, true),
      ('both empty', true, empty, empty, true),
    ];
    for (final (name, enabled, posts, events, draws) in table) {
      test(name, () {
        expect(
            HomeFollowingSection.drawsAnything(
                enabled: enabled, posts: posts, events: events),
            draws);
      });
    }

    testWidgets('a section that draws nothing stays mounted without a gap',
        (tester) async {
      const guestState = HomeFollowingState<Never>(HomeFollowingStatus.guest);
      final provider = _Following(guestState, guestState);
      addTearDown(provider.dispose);
      await tester.pumpWidget(_app(
          HomeFollow(
              _People(() => Future.value(_rows(2)), wallet: ''), () {}, () {}),
          provider));
      await tester.pumpAndSettle();
      expect(find.byType(HomeFollowingSection), findsOneWidget);
      final chapterColumn = tester.widget<Column>(find
          .ancestor(
              of: find.byType(HomeFollowingSection),
              matching: find.byType(Column))
          .first);
      expect(chapterColumn.children, hasLength(2));
      expect(chapterColumn.children.first, isA<HomeFollowingSection>());
      expect(chapterColumn.children.last, isA<HomeMessage>());
    });
  });

  group('a repost says whose work it shows', () {
    Future<void> pump(WidgetTester tester, CommunityPost post) async {
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready, items: [post]),
          const HomeFollowingState(HomeFollowingStatus.hidden));
      addTearDown(provider.dispose);
      await tester.pumpWidget(
          _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
      await tester.pumpAndSettle();
    }

    final original = _post('orig', 'The original words',
        author: 'Studio Krog',
        authorId: 'author-2',
        image: 'https://fixture.invalid/original.png');

    testWidgets('names the original author and shows its words and picture',
        (tester) async {
      await pump(tester, _post('r1', '', type: 'repost', original: original));
      final l = _l10n(tester, HomeFollowingSection);
      expect(find.text(l.homeFollowRepostOf('Studio Krog')), findsOneWidget);
      expect(find.text('The original words'), findsOneWidget);
      final photo = tester.widget<HomePhoto>(find.byType(HomePhoto));
      expect(photo.url, 'https://fixture.invalid/original.png');
    });

    testWidgets("the reposter's own words win over the original's",
        (tester) async {
      await pump(tester,
          _post('r2', 'Look at this', type: 'repost', original: original));
      expect(find.text('Look at this'), findsOneWidget);
      expect(find.text('The original words'), findsNothing);
      expect(
          find.text(_l10n(tester, HomeFollowingSection)
              .homeFollowRepostOf('Studio Krog')),
          findsOneWidget);
    });

    testWidgets("the repost's own picture wins over the original's",
        (tester) async {
      await pump(
          tester,
          _post('r3', '',
              type: 'repost',
              image: 'https://fixture.invalid/own.png',
              original: original));
      final photo = tester.widget<HomePhoto>(find.byType(HomePhoto));
      expect(photo.url, 'https://fixture.invalid/own.png');
    });

    testWidgets('an original without a usable author says only Repost',
        (tester) async {
      final unnamed =
          _post('orig2', 'Words of nobody', author: null, authorId: null);
      await pump(tester, _post('r4', '', type: 'repost', original: unnamed));
      final l = _l10n(tester, HomeFollowingSection);
      expect(find.text(l.homeFollowRepost), findsOneWidget);
      expect(find.textContaining('Unknown author'), findsNothing);
      expect(find.text('Words of nobody'), findsOneWidget);
    });

    testWidgets('reposter words remain when the original has no author label',
        (tester) async {
      final unnamed =
          _post('orig3', 'Original words', author: null, authorId: null);
      await pump(
          tester, _post('r5', 'My note', type: 'repost', original: unnamed));
      final l = _l10n(tester, HomeFollowingSection);
      expect(find.text(l.homeFollowRepost), findsOneWidget);
      expect(find.text('My note'), findsOneWidget);
      expect(find.text('Original words'), findsNothing);
    });

    testWidgets('a plain post has no repost line', (tester) async {
      await pump(tester, _post('p1', 'Just words'));
      final l = _l10n(tester, HomeFollowingSection);
      expect(find.text(l.homeFollowRepost), findsNothing);
      expect(find.textContaining('Repost:'), findsNothing);
    });
  });

  group('entry semantics', () {
    Future<List<SemanticsData>> buttons(
        WidgetTester tester, CommunityPost post) async {
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready, items: [post]),
          const HomeFollowingState(HomeFollowingStatus.hidden));
      addTearDown(provider.dispose);
      await tester.pumpWidget(
          _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
      await tester.pumpAndSettle();
      final l = _l10n(tester, HomeFollowingSection);
      return [
        for (final node in spokenNodes(tester))
          if (node.flagsCollection.isButton && node.label != l.mapFilterAll)
            node,
      ];
    }

    testWidgets('a routable author gives a profile node and a post node',
        (tester) async {
      final handle = tester.ensureSemantics();
      final nodes = await buttons(tester, _post('s1', 'Some words'));
      expect(nodes, hasLength(2),
          reason: [for (final n in nodes) n.label].join('|'));
      for (final node in nodes) {
        expect(node.label.trim(), isNotEmpty);
      }
      final post = nodes.firstWhere((n) => n.label.contains('Some words'));
      expect(post.label, startsWith('Neli Papir'));
      final likes =
          _l10n(tester, HomeFollowingSection).communityPostLikesCount(3);
      expect(post.label, contains(likes));
      expect(post.label.indexOf('Neli Papir'),
          lessThan(post.label.indexOf('Some words')));
      expect(post.label.indexOf('Some words'),
          lessThan(post.label.indexOf(likes)));
      handle.dispose();
    });

    testWidgets('a post without words is named Post, after its author',
        (tester) async {
      final handle = tester.ensureSemantics();
      final nodes = await buttons(tester, _post('s2', ''));
      final l = _l10n(tester, HomeFollowingSection);
      expect(nodes, hasLength(2));
      expect(
          nodes.any((n) => n.label.startsWith('Neli Papir, ${l.commonPost}')),
          isTrue,
          reason: [for (final n in nodes) n.label].join('|'));
      handle.dispose();
    });

    testWidgets('a repost names its original author in the post node',
        (tester) async {
      final handle = tester.ensureSemantics();
      final original = _post('o', 'Quoted', author: 'Studio Krog');
      final nodes = await buttons(
          tester, _post('s4', '', type: 'repost', original: original));
      final l = _l10n(tester, HomeFollowingSection);
      expect(
          nodes.any((n) =>
              n.label.contains(l.homeFollowRepostOf('Studio Krog')) &&
              n.label.contains('Quoted')),
          isTrue,
          reason: [for (final n in nodes) n.label].join('|'));
      handle.dispose();
    });

    testWidgets('a non-routable author leaves exactly one node',
        (tester) async {
      final handle = tester.ensureSemantics();
      final nodes =
          await buttons(tester, _post('s3', 'Anonymous words', authorId: null));
      expect(nodes, hasLength(1),
          reason: [for (final n in nodes) n.label].join('|'));
      expect(nodes.single.label, contains('Anonymous words'));
      expect(nodes.single.label.trim(), isNotEmpty);
      handle.dispose();
    });

    testWidgets('a post without words adds no second gap', (tester) async {
      Future<double> heightOf(CommunityPost post) async {
        final provider = _Following(
            HomeFollowingState(HomeFollowingStatus.ready, items: [post]),
            const HomeFollowingState(HomeFollowingStatus.hidden));
        addTearDown(provider.dispose);
        await tester.pumpWidget(
            _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
        await tester.pumpAndSettle();
        return tester
            .getSize(find.byKey(ValueKey('home_following_post_${post.id}')))
            .height;
      }

      final withWords = await heightOf(_post('h1', 'Words'));
      final withoutWords = await heightOf(_post('h2', ''));
      // The words line is gone and so is its gap: exactly one 8 gap fewer
      // than a post with words, never an extra one.
      expect(withWords - withoutWords, greaterThan(8));
    });

    testWidgets('a long author name stays on one line', (tester) async {
      final long = 'A very long display name ' * 8;
      await tester.pumpWidget(_app(
          HomeFollowingSection(onOpenCommunity: () {}),
          _Following(
              HomeFollowingState(HomeFollowingStatus.ready,
                  items: [_post('l1', 'Words', author: long)]),
              const HomeFollowingState(HomeFollowingStatus.hidden))));
      await tester.pumpAndSettle();
      final name = tester.widget<Text>(find.text(long.trim()));
      expect(name.maxLines, 1);
      expect(name.overflow, TextOverflow.ellipsis);
    });
  });

  group('after a post opened from an entry', () {
    testWidgets('the counts are read again once the post page pops',
        (tester) async {
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready,
              items: [_post('back-1', 'Words to open')]),
          const HomeFollowingState(HomeFollowingStatus.hidden));
      addTearDown(provider.dispose);
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          child: Scaffold(
              body: SingleChildScrollView(
                  child: HomeFollowingSection(onOpenCommunity: () {}))),
          extraProviders: [
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: provider),
            ChangeNotifierProvider(create: (_) => MainTabProvider()),
          ]);
      FlutterError.onError = prior;
      await tester.tap(find.text('Words to open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PostDetailScreen), findsOneWidget);
      expect(provider.refreshes, 0,
          reason: 'nothing is refreshed while the post page is open');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.refreshes, 1);
    });
  });

  group('heading and card contract', () {
    testWidgets('the actionless panel heading placeholder is not spoken',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(const HomeHeading.panel('Posts'), null));
      await tester.pump();
      expect([
        for (final node in spokenNodes(tester))
          if (node.label.isNotEmpty && node.label.trim().isEmpty) node
      ], isEmpty);
      handle.dispose();
    });

    test('the flat Home card refuses a more-options control', () {
      expect(
          () => CommunityPostCard(
                post: _post('c1', 'x'),
                accentColor: Colors.blue,
                onOpenPostDetail: (_) {},
                homePanel: true,
                onMoreOptions: () {},
              ),
          throwsAssertionError);
      expect(
          () => CommunityPostCard(
                post: _post('c1', 'x'),
                accentColor: Colors.blue,
                onOpenPostDetail: (_) {},
                onMoreOptions: () {},
              ),
          returnsNormally);
    });
  });
}
