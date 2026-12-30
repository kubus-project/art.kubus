import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart'
    show KubusIslandAware;
import 'package:art_kubus/widgets/common/kubus_dropdown.dart';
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
import '../../support/island_harness.dart' show islandReads;

class _Following extends HomeFollowingProvider {
  _Following(this._posts, this._events, {bool enabled = true})
      : super(followingEnabled: enabled);
  final HomeFollowingState<CommunityPost> _posts;
  final HomeFollowingState<FollowedInstitutionEventDto> _events;

  @override
  HomeFollowingState<CommunityPost> get posts => _posts;

  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events => _events;
}

class _CountingFollowing extends _Following {
  _CountingFollowing(super.posts, super.events);
  int postReads = 0, eventReads = 0;
  @override
  Future<void> loadMorePosts() async => postReads++;
  @override
  Future<void> loadMoreEvents() async => eventReads++;
}

class _People extends HomeStories {
  _People(this._make,
      {super.wallet = 'fixture-wallet', super.signedIn = true, this.feed});
  final Future<List<CommunityPost>> Function()? feed;
  late final Future<List<CommunityPost>> _feed =
      feed?.call() ?? Future.value(const []);
  final Future<HomePage<Map<String, dynamic>>> Function() _make;
  // Made on first read, so a failure is never reported before the chapter
  // listens to it.
  late final Future<HomePage<Map<String, dynamic>>> _people = _make();

  @override
  Future<HomePage<Map<String, dynamic>>> get people => _people;
  @override
  Future<List<CommunityPost>> get posts => _feed;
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
  String? originalPostId,
}) =>
    CommunityPost(
      id: id,
      authorId: authorId,
      authorName: author,
      content: content,
      imageUrl: image,
      postType: type,
      originalPost: original,
      originalPostId: originalPostId ?? original?.id,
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

/// The drawn mark that stands for the word Loading; the word is its label.
Finder _loadingLine(AppLocalizations l10n) => find.byWidgetPredicate(
    (widget) => widget is HomeMessage && widget.text == l10n.commonLoading);

enum _PeopleRead { loading, failed, empty, some, emptyWithMore }

enum _TestLayout { phone, desktop }

class _PanelCase {
  const _PanelCase(this.status, this.hasItems);

  final HomeFollowingStatus status;
  final bool hasItems;

  String get label => '${status.name}-${hasItems ? 'items' : 'no-items'}';
}

class _PairwiseCandidate {
  const _PairwiseCandidate(this.values, this.pairs);

  final List<int> values;
  final Set<String> pairs;
}

List<_PanelCase> _panelCases() => [
      for (final status in HomeFollowingStatus.values)
        for (final hasItems in switch (status) {
          HomeFollowingStatus.loading ||
          HomeFollowingStatus.ready ||
          HomeFollowingStatus.failure =>
            const [false, true],
          _ => const [false],
        })
          _PanelCase(status, hasItems),
    ];

String _pairKey(int first, int firstValue, int second, int secondValue) =>
    '$first:$firstValue:$second:$secondValue';

List<List<int>> _pairwiseCases(List<int> axisLengths) {
  final requiredPairs = <String>{};
  for (var first = 0; first < axisLengths.length; first++) {
    for (var second = first + 1; second < axisLengths.length; second++) {
      for (var firstValue = 0; firstValue < axisLengths[first]; firstValue++) {
        for (var secondValue = 0;
            secondValue < axisLengths[second];
            secondValue++) {
          requiredPairs.add(_pairKey(first, firstValue, second, secondValue));
        }
      }
    }
  }

  final candidates = <_PairwiseCandidate>[];
  final prefix = <int>[];
  void build(int axis) {
    if (axis == axisLengths.length) {
      final values = List<int>.unmodifiable(prefix);
      final pairs = <String>{};
      for (var first = 0; first < values.length; first++) {
        for (var second = first + 1; second < values.length; second++) {
          pairs.add(_pairKey(first, values[first], second, values[second]));
        }
      }
      candidates.add(_PairwiseCandidate(values, pairs));
      return;
    }
    for (var value = 0; value < axisLengths[axis]; value++) {
      prefix.add(value);
      build(axis + 1);
      prefix.removeLast();
    }
  }

  build(0);
  final selected = <List<int>>[];
  while (requiredPairs.isNotEmpty) {
    var bestIndex = -1;
    var bestScore = 0;
    for (var index = 0; index < candidates.length; index++) {
      final score =
          candidates[index].pairs.where(requiredPairs.contains).length;
      if (score > bestScore) {
        bestIndex = index;
        bestScore = score;
      }
    }
    if (bestIndex < 0) {
      throw StateError('The pairwise axes have an uncovered value pair.');
    }
    final chosen = candidates.removeAt(bestIndex);
    selected.add(chosen.values);
    requiredPairs.removeAll(chosen.pairs);
  }
  return selected;
}

enum _ExpectedCommunityControl {
  none,
  filledInvitation,
  findMore,
  all,
  panelInvitation,
}

_ExpectedCommunityControl _expectedCommunityControl({
  required _PeopleRead people,
  required _PanelCase posts,
  required _PanelCase events,
  required bool followingEnabled,
  required bool walletPresent,
}) {
  if (people == _PeopleRead.failed) {
    if (!followingEnabled) return _ExpectedCommunityControl.none;
    if (posts.status == HomeFollowingStatus.empty ||
        events.status == HomeFollowingStatus.empty) {
      return _ExpectedCommunityControl.panelInvitation;
    }
    return _ExpectedCommunityControl.none;
  }
  if (people == _PeopleRead.loading) {
    return !walletPresent && posts.hasItems
        ? _ExpectedCommunityControl.findMore
        : _ExpectedCommunityControl.none;
  }
  final stairHasPeople =
      people == _PeopleRead.some || (!walletPresent && posts.hasItems);
  if (stairHasPeople) return _ExpectedCommunityControl.findMore;
  if (people == _PeopleRead.emptyWithMore) return _ExpectedCommunityControl.all;
  if (posts.hasItems || events.hasItems) {
    return _ExpectedCommunityControl.findMore;
  }
  // R69, review 3: no invitation while a followed read is loading or failed.
  final followed = followingEnabled
      ? [posts.status, events.status]
      : const <HomeFollowingStatus>[];
  final answeredEmpty = followed.every((status) =>
      status == HomeFollowingStatus.empty ||
      status == HomeFollowingStatus.hidden);
  return answeredEmpty
      ? _ExpectedCommunityControl.filledInvitation
      : _ExpectedCommunityControl.none;
}

bool _expectedSectionDraws({
  required bool followingEnabled,
  required HomeFollowingStatus posts,
  required HomeFollowingStatus events,
}) =>
    followingEnabled &&
    (posts != HomeFollowingStatus.hidden &&
            posts != HomeFollowingStatus.guest ||
        events != HomeFollowingStatus.hidden &&
            events != HomeFollowingStatus.guest);

Widget _app(Widget child, HomeFollowingProvider? provider) => MultiProvider(
      providers: [
        if (provider != null)
          ChangeNotifierProvider<HomeFollowingProvider>.value(value: provider),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
        ...islandReads(person: true),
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

List<HomeLink> _linksIn(Widget? widget) {
  if (widget is HomeLink) return [widget];
  if (widget is Padding) return _linksIn(widget.child);
  if (widget is Column) {
    return [for (final child in widget.children) ..._linksIn(child)];
  }
  return const [];
}

int _communityOpeners(WidgetTester tester, Type of) {
  final l = _l10n(tester, of);
  final chapterLink = tester.widget<HomeChapter>(find.byType(HomeChapter)).link;
  return find
          .text(l.homeExploreCommunity, findRichText: true)
          .evaluate()
          .length +
      find.text(l.homeBoardFind, findRichText: true).evaluate().length +
      _linksIn(chapterLink)
          .where((link) => link.label == l.mapFilterAll)
          .length;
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
    testWidgets('covers every pair of chapter and panel contract states',
        (tester) async {
      final panelCases = _panelCases();
      final axes = [
        _PeopleRead.values.length,
        panelCases.length,
        panelCases.length,
        2, // Following feature flag.
        2, // Wallet present or absent.
        _TestLayout.values.length,
      ];
      final cases = _pairwiseCases(axes);
      expect(cases.length, lessThan(200),
          reason: 'complete pairwise coverage keeps this matrix bounded');
      final providers = <_Following>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        for (final provider in providers) {
          provider.dispose();
        }
        tester.view.reset();
      });

      for (final (caseIndex, row) in cases.indexed) {
        final people = _PeopleRead.values[row[0]];
        final posts = panelCases[row[1]];
        final events = panelCases[row[2]];
        final followingEnabled = row[3] == 1;
        final walletPresent = row[4] == 1;
        final layout = _TestLayout.values[row[5]];
        final postState = HomeFollowingState<CommunityPost>(
          posts.status,
          items: posts.hasItems ? [_post('matrix-post', 'Matrix post')] : [],
        );
        final eventState = HomeFollowingState<FollowedInstitutionEventDto>(
          events.status,
          items: events.hasItems ? [_event] : [],
        );
        final provider =
            _Following(postState, eventState, enabled: followingEnabled);
        providers.add(provider);
        final stories = _People(
          switch (people) {
            _PeopleRead.loading => () =>
                Completer<HomePage<Map<String, dynamic>>>().future,
            _PeopleRead.failed => () =>
                Future.error(StateError('people unavailable')),
            _PeopleRead.empty => () => Future.value(_rows(0)),
            _PeopleRead.some => () => Future.value(_rows(2)),
            _PeopleRead.emptyWithMore => () =>
                Future.value(_rows(0, hasMore: true)),
          },
          wallet: walletPresent ? 'fixture-wallet' : '',
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = layout == _TestLayout.phone
            ? const Size(390, 844)
            : const Size(1440, 1000);
        await tester.pumpWidget(_app(
            HomeFollow(stories, () {}, () {},
                key: ValueKey('matrix-$caseIndex')),
            provider));
        await tester.pump();
        await tester.pump();

        final description =
            'case $caseIndex: people=${people.name}, posts=${posts.label}, '
            'events=${events.label}, following=$followingEnabled, '
            'wallet=$walletPresent, layout=${layout.name}';
        final l10n = _l10n(tester, HomeFollow);
        final expectedControl = _expectedCommunityControl(
          people: people,
          posts: posts,
          events: events,
          followingEnabled: followingEnabled,
          walletPresent: walletPresent,
        );
        expect(_communityOpeners(tester, HomeFollow),
            expectedControl == _ExpectedCommunityControl.none ? 0 : 1,
            reason: '$description: '
                'HomeLinks=${tester.widgetList<HomeLink>(find.byType(HomeLink)).map((link) => link.label).join('|')}, '
                'chapterLinks=${_linksIn(tester.widget<HomeChapter>(find.byType(HomeChapter)).link).map((link) => link.label).join('|')}');
        final chapter = tester.widget<HomeChapter>(find.byType(HomeChapter));
        final chapterLinks = _linksIn(chapter.link);
        final chapterFindMore = chapterLinks
            .where((link) => link.label == l10n.homeBoardFind)
            .length;
        final chapterAll = chapterLinks
            .where((link) => link.label == l10n.mapFilterAll)
            .length;
        final exploreActions = tester
            .widgetList<HomeMessage>(find.byType(HomeMessage))
            .map((message) => message.action)
            .whereType<HomeLink>()
            .where((link) => link.label == l10n.homeExploreCommunity)
            .toList();
        expect(chapterFindMore,
            expectedControl == _ExpectedCommunityControl.findMore ? 1 : 0,
            reason: description);
        expect(chapterAll,
            expectedControl == _ExpectedCommunityControl.all ? 1 : 0,
            reason: description);
        expect(
            exploreActions,
            hasLength(switch (expectedControl) {
              _ExpectedCommunityControl.filledInvitation ||
              _ExpectedCommunityControl.panelInvitation =>
                1,
              _ => 0,
            }),
            reason: description);
        if (expectedControl == _ExpectedCommunityControl.filledInvitation) {
          // The desktop page has one filled action, on its opening picture;
          // only the phone fills the invitation.
          expect(exploreActions.single.ink, layout == _TestLayout.phone,
              reason: description);
        } else if (expectedControl ==
            _ExpectedCommunityControl.panelInvitation) {
          expect(exploreActions.single.ink, isFalse, reason: description);
        }

        final anyPanelItems = posts.hasItems || events.hasItems;
        expect(
          find.text(l10n.homeFollowGuest, findRichText: true),
          expectedControl == _ExpectedCommunityControl.filledInvitation
              ? findsOneWidget
              : findsNothing,
          reason: description,
        );
        if (anyPanelItems) {
          expect(
              find.text(l10n.homeFollowGuest, findRichText: true), findsNothing,
              reason: '$description: no invitation above panel items');
        }
        if (people == _PeopleRead.failed) {
          final error = find.ancestor(
            of: find.text(l10n.commonDidNotLoad, findRichText: true),
            matching: find.byType(HomeMessage),
          );
          // R61.3, review 2 finding 5: two or more failed reads share one line
          // and one Retry.
          expect(error, findsOneWidget, reason: description);
          for (final message in tester.widgetList<HomeMessage>(error)) {
            expect(message.retry, isNotNull,
                reason: '$description: Retry answers the failed read');
          }
        }

        final expectedPanelDraws = _expectedSectionDraws(
          followingEnabled: followingEnabled,
          posts: posts.status,
          events: events.status,
        );
        expect(
          HomeFollowingSection.drawsAnything(
              enabled: followingEnabled, posts: postState, events: eventState),
          expectedPanelDraws,
          reason: description,
        );
        final section = find.byType(HomeFollowingSection);
        expect(section, followingEnabled ? findsOneWidget : findsNothing,
            reason: '$description: mounted exactly when the flag is on');
        if (followingEnabled) {
          final size = tester.getSize(section);
          expect(size.height, expectedPanelDraws ? greaterThan(0) : 0,
              reason: '$description: rendered section height');
        }

        final drawnLoadingPanels = followingEnabled
            ? [posts.status, events.status]
                .where((status) => status == HomeFollowingStatus.loading)
                .length
            : 0;
        final expectedLoadingLines = drawnLoadingPanels +
            (people == _PeopleRead.loading && drawnLoadingPanels == 0 ? 1 : 0);
        expect(
          _loadingLine(l10n),
          findsNWidgets(expectedLoadingLines),
          reason: '$description: one loading mark per drawn panel and no '
              'chapter mark while a panel loads',
        );
        if (people == _PeopleRead.loading &&
            followingEnabled &&
            posts.hasItems &&
            !walletPresent) {
          final chapterLink =
              tester.widget<HomeChapter>(find.byType(HomeChapter)).link;
          expect(_linksIn(chapterLink).single.label, l10n.homeBoardFind,
              reason: '$description: walletless feed rows fill the stair');
        }
      }
    });

    testWidgets('a guest sees one filled invitation and no panels',
        (tester) async {
      final provider = _Following(_postsOf('some'), _eventsOf('some'));
      addTearDown(provider.dispose);
      await tester.pumpWidget(_app(
          HomeFollow(_People(() => Future.value(_rows(0)), signedIn: false),
              () {}, () {}),
          provider));
      await tester.pumpAndSettle();
      final l10n = _l10n(tester, HomeFollow);
      // Lead, review 1: the guest's one way to the community ends the feed.
      expect(_communityOpeners(tester, HomeFollow), 0);
      expect(find.byType(HomeFollowingSection), findsNothing);
      expect(
          find.text(l10n.homeFollowGuest, findRichText: true), findsOneWidget);
      final invitation = tester.widget<HomeLink>(find.byType(HomeLink));
      expect(invitation.label, l10n.commonSignIn);
      expect(invitation.ink, isTrue);
    });

    testWidgets('failed people read invites only the first drawn empty panel',
        (tester) async {
      Future<void> check({
        required HomeFollowingState<CommunityPost> posts,
        required HomeFollowingState<FollowedInstitutionEventDto> events,
      }) async {
        final provider = _Following(posts, events);
        await tester.pumpWidget(_app(
            HomeFollow(
                _People(() => Future.error(StateError('people unavailable'))),
                () {},
                () {}),
            provider));
        await tester.pump();
        // A loading panel's mark never comes to rest.
        await tester.pump(const Duration(milliseconds: 600));
        final l10n = _l10n(tester, HomeFollow);
        final expectedEmptyPanel = posts.status == HomeFollowingStatus.empty
            ? l10n.desktopCommunityEmptyFollowingTitle
            : l10n.homeBoardNoEvents;
        final emptyMessages = tester
            .widgetList<HomeMessage>(find.byType(HomeMessage))
            .where((message) => {
                  l10n.desktopCommunityEmptyFollowingTitle,
                  l10n.homeBoardNoEvents,
                }.contains(message.text))
            .toList();
        expect(
            emptyMessages,
            hasLength((posts.status == HomeFollowingStatus.empty ? 1 : 0) +
                (events.status == HomeFollowingStatus.empty ? 1 : 0)));
        final firstEmpty = emptyMessages
            .singleWhere((message) => message.text == expectedEmptyPanel);
        expect(firstEmpty.action?.label, l10n.homeExploreCommunity);
        expect(firstEmpty.action?.ink, isFalse);
        expect(
            emptyMessages
                .where((message) => message.text != expectedEmptyPanel)
                .every((message) => message.action == null),
            isTrue);
        provider.dispose();
      }

      await check(
        posts: const HomeFollowingState(HomeFollowingStatus.empty),
        events: const HomeFollowingState(HomeFollowingStatus.empty),
      );
      await check(
        posts: const HomeFollowingState(HomeFollowingStatus.loading),
        events: const HomeFollowingState(HomeFollowingStatus.empty),
      );
    });

    testWidgets('Retry stands in the chapter despite walletless feed rows',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final provider = _Following(
        HomeFollowingState(HomeFollowingStatus.ready,
            items: [_post('failed-people-post', 'A feed row')]),
        const HomeFollowingState(HomeFollowingStatus.hidden),
      );
      addTearDown(provider.dispose);
      await tester.pumpWidget(_app(
        HomeFollow(
          _People(() => Future.error(StateError('people unavailable')),
              wallet: ''),
          () {},
          () {},
        ),
        provider,
      ));
      await tester.pumpAndSettle();

      final l10n = _l10n(tester, HomeFollow);
      expect(_communityOpeners(tester, HomeFollow), 0);
      expect(find.text(l10n.homeBoardFind, findRichText: true), findsNothing);
      expect(find.text(l10n.homeExploreCommunity, findRichText: true),
          findsNothing);
      final retry = find.ancestor(
        of: find.text(l10n.commonDidNotLoad, findRichText: true),
        matching: find.byType(HomeMessage),
      );
      expect(tester.widget<HomeMessage>(retry).retry, isNotNull);
    });

    for (final failedSource in ['posts', 'events']) {
      testWidgets(
          'the full list keeps results and retries only failed $failedSource',
          (tester) async {
        final retainedPost = _post('retained-$failedSource', 'Retained post');
        final provider = _CountingFollowing(
          HomeFollowingState(
            failedSource == 'posts'
                ? HomeFollowingStatus.failure
                : HomeFollowingStatus.ready,
            items: [retainedPost],
          ),
          HomeFollowingState(
            failedSource == 'events'
                ? HomeFollowingStatus.failure
                : HomeFollowingStatus.ready,
            items: [_event],
          ),
        );
        addTearDown(provider.dispose);
        await tester.pumpWidget(MultiProvider(
            providers: [
              ChangeNotifierProvider<HomeFollowingProvider>.value(
                  value: provider),
              ChangeNotifierProvider(create: (_) => ThemeProvider()),
              ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
              ...islandReads(person: true),
            ],
            child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: HomeFollowingListScreen(onOpenCommunity: () {}))));
        await tester.pumpAndSettle();
        final l10n = _l10n(tester, HomeFollowingListScreen);

        expect(find.text('Retained post'), findsOneWidget);
        expect(find.text(_event.event.title), findsOneWidget);
        expect(find.text(l10n.commonDidNotLoad, findRichText: true),
            findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);

        await tester.tap(find.text(l10n.commonRetry));
        expect(provider.postReads, failedSource == 'posts' ? 1 : 0);
        expect(provider.eventReads, failedSource == 'events' ? 1 : 0);
      });
    }

    testWidgets('the full list, both reads failed: one sentence, one Retry',
        (tester) async {
      final provider = _CountingFollowing(
        const HomeFollowingState(HomeFollowingStatus.failure),
        const HomeFollowingState(HomeFollowingStatus.failure),
      );
      addTearDown(provider.dispose);
      await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: provider),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ...islandReads(person: true),
          ],
          child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomeFollowingListScreen(onOpenCommunity: () {}))));
      await tester.pumpAndSettle();
      final l10n = _l10n(tester, HomeFollowingListScreen);
      expect(
          find.text(l10n.commonDidNotLoad, findRichText: true), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      await tester.tap(find.text(l10n.commonRetry));
      expect(provider.postReads, 1);
      expect(provider.eventReads, 1);
    });

    for (final (width, failed) in [
      (390.0, true),
      (768.0, true),
      (1100.0, false),
      (1440.0, false),
      (1440.0, true),
    ]) {
      testWidgets(
          'the full list starts on the reading edge at $width, failed: $failed',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final status =
            failed ? HomeFollowingStatus.failure : HomeFollowingStatus.ready;
        final provider = _CountingFollowing(
          HomeFollowingState(status, items: [_post('edge', 'A post')]),
          HomeFollowingState(status, items: [_event]),
        );
        addTearDown(provider.dispose);
        final list = HomeFollowingListScreen(onOpenCommunity: () {});
        // Without this the shell pushes the page aside for its menu, on top of
        // the room the page already leaves.
        expect(list, isA<KubusIslandAware>());
        await tester.pumpWidget(MultiProvider(
            providers: [
              ChangeNotifierProvider<HomeFollowingProvider>.value(
                  value: provider),
              ChangeNotifierProvider(create: (_) => ThemeProvider()),
              ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
              ...islandReads(person: true),
            ],
            child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: width < 1024
                    ? list
                    : Scaffold(
                        body: DesktopSubScreen(title: '', child: list)))));
        await tester.pumpAndSettle();
        final l10n = _l10n(tester, HomeFollowingListScreen);
        final edge = KubusGrid.forWidth(width).readingX;
        double left(Finder part) => tester.getTopLeft(part).dx;

        expect(left(find.text('A post')), closeTo(edge, 1));
        if (failed) {
          expect(left(find.text(l10n.commonDidNotLoad, findRichText: true)),
              closeTo(edge, 1));
        }
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        // Two headings side by side stand on one line.
        if (width >= 1024) {
          expect(
              tester
                  .getTopLeft(
                      find.text(l10n.userProfilePostsTitle, findRichText: true))
                  .dy,
              tester
                  .getTopLeft(
                      find.text(l10n.homeFollowEventsTitle, findRichText: true))
                  .dy);
        }
      });
    }

    testWidgets(
        'the full list keeps failed rows and shares one sentence and Retry',
        (tester) async {
      final retainedPost = _post('retained-after-failure', 'Retained post row');
      final provider = _CountingFollowing(
        HomeFollowingState(HomeFollowingStatus.failure, items: [retainedPost]),
        HomeFollowingState(HomeFollowingStatus.failure, items: [_event]),
      );
      addTearDown(provider.dispose);
      await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: provider),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
            ...islandReads(person: true),
          ],
          child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomeFollowingListScreen(onOpenCommunity: () {}))));
      await tester.pumpAndSettle();
      final l10n = _l10n(tester, HomeFollowingListScreen);
      expect(find.text('Retained post row'), findsOneWidget);
      expect(find.text(_event.event.title), findsOneWidget);
      expect(
          find.text(l10n.commonDidNotLoad, findRichText: true), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);

      await tester.tap(find.text(l10n.commonRetry));
      expect(provider.postReads, 1);
      expect(provider.eventReads, 1);
    });

    testWidgets('the full list keeps one failure line beside a good read',
        (tester) async {
      final retainedPost = _post('retained-after-failure', 'Retained post row');
      final provider = _CountingFollowing(
        HomeFollowingState(HomeFollowingStatus.failure, items: [retainedPost]),
        HomeFollowingState(HomeFollowingStatus.ready, items: [_event]),
      );
      addTearDown(provider.dispose);
      await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: provider),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => CommunitySubjectProvider()),
            ...islandReads(person: true),
          ],
          child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: HomeFollowingListScreen(onOpenCommunity: () {}))));
      await tester.pumpAndSettle();
      final l10n = _l10n(tester, HomeFollowingListScreen);
      expect(find.text('Retained post row'), findsOneWidget);
      expect(find.text(_event.event.title), findsOneWidget);
      expect(
          find.text(l10n.commonDidNotLoad, findRichText: true), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);

      await tester.tap(find.text(l10n.commonRetry));
      expect(provider.postReads, 1);
      expect(provider.eventReads, 0);
    });

    for (final (name, people, posts, events) in const [
      ('all three', true, true, true),
      ('people and posts', true, true, false),
      ('posts and events', false, true, true),
      ('people and events', true, false, true),
    ]) {
      testWidgets('$name failed: one sentence, one Retry', (tester) async {
        const failed = HomeFollowingStatus.failure;
        const empty = HomeFollowingStatus.empty;
        final provider = _CountingFollowing(
          HomeFollowingState(posts ? failed : empty),
          HomeFollowingState(events ? failed : empty),
        );
        addTearDown(provider.dispose);
        var peopleReads = 0;
        await tester.pumpWidget(_app(
          HomeFollow(
            _People(() => people
                ? Future.error(StateError('people unavailable'))
                : Future.value(_rows(1))),
            () {},
            () => peopleReads++,
          ),
          provider,
        ));
        await tester.pumpAndSettle();
        final l10n = _l10n(tester, HomeFollow);
        expect(find.text(l10n.commonDidNotLoad, findRichText: true),
            findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        await tester.ensureVisible(find.text(l10n.commonRetry));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.commonRetry));
        expect(peopleReads, people ? 1 : 0);
        expect(provider.postReads, posts ? 1 : 0);
        expect(provider.eventReads, events ? 1 : 0);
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

    // Review 3, finding 1, and R69: only an answered, empty read invites.
    for (final (name, wallet, enabled, posts, events, invited) in const [
      ('walletless, both reads loading', '', true, 'loading', 'loading', false),
      ('walletless, both reads failed', '', true, 'failure', 'failure', false),
      ('walletless, one read failed', '', true, 'empty', 'failure', false),
      ('walletless, one read loading', '', true, 'loading', 'empty', false),
      ('walletless, both reads empty', '', true, 'empty', 'empty', true),
      ('walletless, empty and hidden', '', true, 'empty', 'hidden', true),
      ('walletless, following off', '', false, 'failure', 'failure', true),
      ('wallet, both reads loading', 'w', true, 'loading', 'loading', false),
      ('wallet, both reads failed', 'w', true, 'failure', 'failure', false),
      ('wallet, one read failed', 'w', true, 'failure', 'empty', false),
      ('wallet, both reads empty', 'w', true, 'empty', 'empty', true),
      ('wallet, following off', 'w', false, 'failure', 'failure', true),
    ]) {
      testWidgets('invitation: $name', (tester) async {
        HomeFollowingStatus status(String kind) =>
            HomeFollowingStatus.values.byName(kind);
        final provider = _Following(HomeFollowingState(status(posts)),
            HomeFollowingState(status(events)),
            enabled: enabled);
        addTearDown(provider.dispose);
        await tester.pumpWidget(_app(
            HomeFollow(_People(() => Future.value(_rows(0)), wallet: wallet),
                () {}, () {}),
            provider));
        await tester.pump();
        await tester.pump();
        final l = _l10n(tester, HomeFollow);
        expect(find.text(l.homeFollowGuest, findRichText: true),
            invited ? findsOneWidget : findsNothing);
        // Under "This did not load." stands Retry and nothing else.
        if (posts == 'failure' && events == 'failure' && enabled) {
          expect(find.text(l.commonDidNotLoad, findRichText: true),
              findsOneWidget);
          expect(find.text(l.commonRetry), findsOneWidget);
          expect(find.text(l.homeExploreCommunity, findRichText: true),
              findsNothing);
          expect(find.text(l.homeFollowsPartialNotice, findRichText: true),
              findsNothing);
        }
      });
    }

    // Review 7, finding 2: beside Loading or Retry stands nothing else.
    for (final (name, invited) in const [
      ('loading', false),
      ('failed', false),
      ('empty', true),
    ]) {
      testWidgets('the feed, $name: the way into the community',
          (tester) async {
        final provider = _Following(_postsOf('empty'), _eventsOf('empty'));
        addTearDown(provider.dispose);
        final answer = Completer<List<CommunityPost>>();
        await tester.pumpWidget(_app(
            HomeFeed(
                _People(() => Future.value(_rows(0)),
                    feed: () => answer.future),
                () {},
                () {}),
            provider));
        if (name == 'failed') answer.completeError(StateError('offline'));
        if (name == 'empty') answer.complete(const []);
        await tester.pump();
        await tester.pump();
        final l = _l10n(tester, HomeFeed);
        expect(find.text(l.homeExploreCommunity, findRichText: true),
            invited ? findsOneWidget : findsNothing);
      });
    }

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
        final count = _loadingLine(l).evaluate().length;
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

  testWidgets('a loading HomeMessage is a spoken square with no written text',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: HomeMessage('Loading')),
    ));
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(HomeMessage)))!;
    expect(find.byType(InlineLoading), findsOneWidget);
    expect(find.text(l10n.commonLoading, findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(l10n.commonLoading), findsOneWidget);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('rendered no-gap contract', () {
    testWidgets('a zero-height section adds no gap between chapter content',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      Future<double> headingToNoticeDistance(bool enabled) async {
        const guestState = HomeFollowingState<Never>(HomeFollowingStatus.guest);
        final provider = _Following(guestState, guestState, enabled: enabled);
        final stories = _People(() => Future.value(_rows(2)), wallet: '');
        await tester
            .pumpWidget(_app(HomeFollow(stories, () {}, () {}), provider));
        await tester.pumpAndSettle();
        final l10n = _l10n(tester, HomeFollow);
        final word = tester.getRect(find.byType(KubusSquareTitle).first);
        final notice = find.ancestor(
          of: find.text(l10n.homeFollowsPartialNotice, findRichText: true),
          matching: find.byType(HomeMessage),
        );
        final distance = tester.getTopLeft(notice).dy - word.bottom;
        if (enabled) {
          expect(tester.getSize(find.byType(HomeFollowingSection)).height, 0);
        } else {
          expect(find.byType(HomeFollowingSection), findsNothing);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        provider.dispose();
        return distance;
      }

      final withEmptySection = await headingToNoticeDistance(true);
      final withoutSection = await headingToNoticeDistance(false);
      expect(withEmptySection, closeTo(withoutSection, .001));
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
      final photo = tester.widget<CommunityPostMediaCarousel>(
          find.byType(CommunityPostMediaCarousel));
      expect(photo.mediaUrls, ['https://fixture.invalid/original.png']);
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
      final photo = tester.widget<CommunityPostMediaCarousel>(
          find.byType(CommunityPostMediaCarousel));
      expect(photo.mediaUrls, ['https://fixture.invalid/own.png']);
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

    testWidgets(
        'an unavailable original has a generic Repost line without words',
        (tester) async {
      final repost = _post('missing-1', '',
          type: 'repost', originalPostId: 'deleted-original');
      expect(repost.originalPostId, 'deleted-original');
      expect(repost.originalPost, isNull);
      await pump(tester, repost);
      expect(find.text(_l10n(tester, HomeFollowingSection).homeFollowRepost),
          findsOneWidget);
    });

    testWidgets('an unavailable original keeps the reposter words and marker',
        (tester) async {
      final repost = _post('missing-2', 'My words',
          type: 'repost', originalPostId: 'hidden-original');
      expect(repost.originalPostId, 'hidden-original');
      expect(repost.originalPost, isNull);
      await pump(tester, repost);
      final l10n = _l10n(tester, HomeFollowingSection);
      expect(find.text(l10n.homeFollowRepost), findsOneWidget);
      expect(find.text('My words'), findsOneWidget);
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
      final post = _post('h2', '');
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready, items: [post]),
          const HomeFollowingState(HomeFollowingStatus.hidden));
      addTearDown(provider.dispose);
      await tester.pumpWidget(
          _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
      await tester.pumpAndSettle();
      final author = tester
          .getRect(find.byKey(ValueKey('home-follow-post-author-${post.id}')));
      final counts = tester
          .getRect(find.byKey(ValueKey('home-follow-post-counts-${post.id}')));
      expect(counts.top - author.bottom, KubusSpace.s8);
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
      expect(provider.refreshCount, 0,
          reason: 'nothing is refreshed while the post page is open');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.refreshCount, 1);
    });

    testWidgets('return skips refresh when detail already refreshed it',
        (tester) async {
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready,
              items: [_post('back-2', 'Words to refresh')]),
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
      await tester.tap(find.text('Words to refresh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PostDetailScreen), findsOneWidget);
      expect(provider.refreshCount, 0);

      await provider.refresh();
      expect(provider.refreshCount, 1,
          reason: 'models the detail action refreshing through app state');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(provider.refreshCount, 1,
          reason: 'return must not issue a second refresh');
    });
  });

  group('events-only Following panel', () {
    testWidgets(
        'keeps only the period control in its heading and closes with All',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final provider = _Following(
          const HomeFollowingState<Never>(HomeFollowingStatus.hidden),
          HomeFollowingState(HomeFollowingStatus.ready, items: [_event]));
      addTearDown(provider.dispose);
      await tester.pumpWidget(
          _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
      await tester.pumpAndSettle();

      final l10n = _l10n(tester, HomeFollowingSection);
      final heading = tester.widget<HomeHeading>(find.byType(HomeHeading));
      expect(heading.title, l10n.homeFollowEventsTitle);
      expect(heading.press, isNull);
      expect(heading.trailing, isA<KubusDropdown<HomeFollowingEventPeriod>>());
      expect(
          find.byType(KubusDropdown<HomeFollowingEventPeriod>), findsOneWidget);

      final all = find.byType(HomeLink);
      expect(all, findsOneWidget);
      expect(tester.widget<HomeLink>(all).label, l10n.mapFilterAll);
      final allRect = tester.getRect(all);
      final eventRect = tester.getRect(find.byKey(ValueKey(_event.id)));
      final headingRect = tester.getRect(find.byType(HomeHeading));
      expect(allRect.top - eventRect.bottom, KubusSpace.s21);
      expect(allRect.left, headingRect.left);
      // The words, not only the 44 px target, stand on the panel's left edge.
      final allWords = tester.getRect(
          find.descendant(of: all, matching: find.text(l10n.mapFilterAll)));
      final headingWords =
          tester.getRect(find.text(l10n.homeFollowEventsTitle).first);
      expect(allWords.left, closeTo(headingWords.left, 0.5));

      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byType(HomeFollowingListScreen), findsOneWidget);
    });

    testWidgets('both panels keep All in Posts and the Events period control',
        (tester) async {
      final provider = _Following(
          HomeFollowingState(HomeFollowingStatus.ready,
              items: [_post('both-panels-post', 'Post')]),
          HomeFollowingState(HomeFollowingStatus.ready, items: [_event]));
      addTearDown(provider.dispose);
      await tester.pumpWidget(
          _app(HomeFollowingSection(onOpenCommunity: () {}), provider));
      await tester.pumpAndSettle();

      final headings = tester.widgetList<HomeHeading>(find.byType(HomeHeading));
      expect(headings, hasLength(2));
      expect(headings.first.press, isNotNull);
      expect(headings.last.press, isNull);
      expect(headings.last.trailing,
          isA<KubusDropdown<HomeFollowingEventPeriod>>());
      expect(
          find.byType(KubusDropdown<HomeFollowingEventPeriod>), findsOneWidget);
      expect(find.byType(HomeLink), findsOneWidget);
      expect(
          find.text(_l10n(tester, HomeFollowingSection).mapFilterAll,
              findRichText: true),
          findsOneWidget);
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
