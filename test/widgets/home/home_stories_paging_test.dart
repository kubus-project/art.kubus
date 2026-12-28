import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

Map<String, dynamic> event(int index) => {
      'id': 'event-$index',
      'title': 'Event $index',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'timeZone': 'Europe/Ljubljana',
      'startsAt': '2099-01-01T10:00',
    };

/// Home's second read: the week before this one, for the Past tab.
bool _weekBefore(http.Request request) =>
    request.url.queryParameters.containsKey('to');

http.Response _noEvents() => jsonResponse({
      'success': true,
      'data': {'events': <Object>[]}
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BackendApiService api;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    api = BackendApiService();
  });

  tearDown(() {
    AccountSessionFixture.end();
    api.setHttpClient(createPlatformHttpClient());
  });

  test('this week is on the first page however long the past is', () async {
    final queries = <Map<String, String>>[];
    // As the server: oldest first, `from` drops what had ended by then.
    final all = [
      for (var day = 1; day <= 40; day++)
        for (var n = 0; n < 20; n++)
          {
            ...event(day * 100 + n),
            'startsAt': DateTime.utc(2026, 11, 20 + day, 10).toIso8601String(),
          }
    ];
    api.setHttpClient(MockClient((request) async {
      final query = request.url.queryParameters;
      if (request.url.path != '/api/events') {
        return jsonResponse({'success': true, 'data': []});
      }
      queries.add(query);
      final rows = all.where((row) {
        final start = DateTime.parse(row['startsAt']! as String);
        final from = query['from'], to = query['to'];
        return (from == null || !start.isBefore(DateTime.parse(from))) &&
            (to == null || !start.isAfter(DateTime.parse(to)));
      });
      return jsonResponse({
        'success': true,
        'data': {
          'events': rows
              .skip(int.parse(query['offset'] ?? '0'))
              .take(int.parse(query['limit']!))
              .toList()
        }
      });
    }));

    final now = DateTime(2026, 12, 26, 12);
    final stories = HomeStories(
        signedIn: false, wallet: '', backendApiService: api, now: () => now);
    final page = await stories.events;

    expect(homeEventsFor(page.rows, HomeGroup.week, now), isNotEmpty);
    final past = homeEventsFor(page.rows, HomeGroup.past, now);
    expect(
        past.map((e) => e.startsAt!.toUtc().day), containsAll([18, 21, 24, 25]),
        reason: 'Past keeps the seven days before, however full');
    expect(page.rows.map((e) => e.id).toSet(), hasLength(page.rows.length));
    expect(queries, hasLength(3));
  });

  test('Home reads the first event page and continues on demand', () async {
    final eventOffsets = <String>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        if (_weekBefore(request)) return _noEvents();
        final offset = request.url.queryParameters['offset']!;
        eventOffsets.add(offset);
        final rows = offset == '0' ? List.generate(100, event) : [event(100)];
        return jsonResponse({
          'success': true,
          'data': {'events': rows}
        });
      }
      if (request.url.path == '/api/community/posts') {
        return jsonResponse({'success': true, 'data': []});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    final page = await stories.events;

    expect(page.rows, hasLength(100));
    expect(page.hasMore, isTrue);
    expect(eventOffsets, ['0'],
        reason: 'Home must show its first event page without walking the rest');

    await stories.loadMoreEvents();

    expect((await stories.events).rows, hasLength(101));
    expect((await stories.events).hasMore, isFalse);
    expect(eventOffsets, ['0', '100']);
  });

  testWidgets('Home page continuation waits until scrolling near its end',
      (tester) async {
    var continuations = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            const SizedBox(height: 1000),
            HomePageDemand(
              threshold: 100,
              onNearEnd: () async {
                continuations++;
              },
              child: const SizedBox(height: 500),
            ),
          ],
        ),
      ),
    ));
    await tester.pump();

    expect(continuations, 0);
    await tester.drag(find.byType(ListView), const Offset(0, -850));
    await tester.pumpAndSettle();

    expect(continuations, 1);
  });

  test('public Home keeps the first id across event and post pages', () async {
    final eventOffsets = <String>[];
    final postPages = <String>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        if (_weekBefore(request)) return _noEvents();
        final offset = request.url.queryParameters['offset']!;
        eventOffsets.add(offset);
        final rows = offset == '0'
            ? List.generate(100, event)
            : [
                {...event(0), 'title': 'Later duplicate event'},
                event(100),
              ];
        return jsonResponse({
          'success': true,
          'data': {'events': rows}
        });
      }
      if (request.url.path == '/api/community/posts') {
        final page = request.url.queryParameters['page']!;
        postPages.add(page);
        final rows = page == '1'
            ? List.generate(100, (index) => _publicPost('post-$index'))
            : [
                _publicPost('post-0')..['content'] = 'Later duplicate post',
                _publicPost('post-100'),
              ];
        return jsonResponse({'success': true, 'data': rows});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    final firstEvents = await stories.events;
    final firstPosts = await stories.posts;

    expect(firstEvents.rows, hasLength(100));
    expect(firstPosts, hasLength(100));
    expect(eventOffsets, ['0']);
    expect(postPages, ['1']);

    await stories.loadMoreEvents();
    await stories.loadMorePosts();
    final events = await stories.events;
    final posts = await stories.posts;

    expect(eventOffsets, ['0', '100']);
    expect(events.rows.map((row) => row.id), hasLength(101));
    expect(events.rows.map((row) => row.id).toSet(), hasLength(101));
    expect(events.rows.first.id, 'event-0');
    expect(events.rows.first.title, 'Event 0');
    expect(events.rows.last.id, 'event-100');
    expect(postPages, ['1', '2']);
    expect(posts.map((row) => row.id), hasLength(101));
    expect(posts.map((row) => row.id).toSet(), hasLength(101));
    expect(posts.first.id, 'post-0');
    expect(posts.first.content, 'Content post-0');
    expect(posts.last.id, 'post-100');
  });

  test('public Home filters raw IDs and keeps first real IDs across pages',
      () async {
    final eventOffsets = <String>[];
    final postPages = <String>[];
    final debugLines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) debugLines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        if (_weekBefore(request)) return _noEvents();
        final offset = request.url.queryParameters['offset']!;
        eventOffsets.add(offset);
        final rows = offset == '0'
            ? List<Map<String, dynamic>>.generate(100, event)
            : [
                event(1),
                {
                  ...event(102),
                  'title': 'Later duplicate after cancelled event',
                },
                event(100),
              ];
        if (offset == '0') {
          rows[0] = {...rows[0], 'id': 42, 'title': 'Numeric event ID'};
          rows[2] = {
            ...rows[2],
            'id': <String>['bad'],
            'title': 'List event ID',
          };
          rows[3] = {
            ...rows[3],
            'id': 'event-102',
            'scheduleStatus': 'cancelled',
          };
        } else {
          rows[0] = {...rows[0], 'title': 'Repeated event'};
          rows.add({...event(42), 'id': '42', 'title': 'Canonical event 42'});
        }
        return jsonResponse({
          'success': true,
          'data': {'events': rows}
        });
      }
      if (request.url.path == '/api/community/posts') {
        final page = request.url.queryParameters['page']!;
        postPages.add(page);
        final rows = page == '1'
            ? List<Map<String, dynamic>>.generate(
                100, (index) => _publicPost('post-$index'))
            : [
                _publicPost('post-1')..['content'] = 'Repeated post',
                _publicPost('post-100'),
              ];
        if (page == '1') {
          rows[0] = {...rows[0], 'id': '', 'content': 'First malformed post'};
          rows[2] = {...rows[2], 'id': '', 'content': 'Second malformed post'};
          rows[4].remove('id');
          rows[4]['content'] = 'Missing id post';
        }
        return jsonResponse({'success': true, 'data': rows});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    final firstEvents = await stories.events;
    final firstPosts = await stories.posts;
    expect(firstEvents.rows, hasLength(97));
    expect(firstEvents.hasMore, isTrue);
    expect(firstPosts, hasLength(97));
    expect(eventOffsets, ['0']);
    expect(postPages, ['1']);

    await stories.loadMoreEvents();
    await stories.loadMorePosts();
    final events = await stories.events;
    final posts = await stories.posts;

    expect(eventOffsets, ['0', '100']);
    expect(events.rows, hasLength(99));
    expect(events.rows.every((row) => row.id.trim().isNotEmpty), isTrue);
    final eventIds = events.rows.map((row) => row.id.trim());
    expect(eventIds.toSet(), hasLength(99));
    expect(events.rows.first.id, 'event-1');
    expect(events.rows.first.title, 'Event 1');
    expect(events.rows.any((row) => row.title == 'Repeated event'), isFalse);
    expect(events.rows.where((row) => row.id == '42'), hasLength(1));
    expect(events.rows.last.title, 'Canonical event 42');
    expect(events.rows.any((row) => row.id == 'event-102'), isFalse,
        reason: 'the first, cancelled copy reserves its real id');

    expect(postPages, ['1', '2']);
    expect(posts, hasLength(98));
    expect(posts.every((row) => row.id.trim().isNotEmpty), isTrue);
    final postIds = posts.map((row) => row.id.trim());
    expect(postIds.toSet(), hasLength(98));
    expect(posts.first.id, 'post-1');
    expect(posts.first.content, 'Content post-1');
    expect(posts.any((row) => row.content == 'Missing id post'), isFalse);
    expect(posts.any((row) => row.content == 'Repeated post'), isFalse);
    expect(posts.last.id, 'post-100');

    final publicPostLogs = debugLines
        .where((line) =>
            line.contains('BackendApiService: community posts page 1'))
        .toList();
    expect(publicPostLogs, hasLength(1), reason: 'page 2 is clean');
    expect(publicPostLogs.single, contains('dropped 3'));
    final publicEventLogs = debugLines
        .where((line) => line.contains('BackendApiService: Home events page 1'))
        .toList();
    expect(publicEventLogs, hasLength(1), reason: 'page 2 is clean');
    expect(publicEventLogs.single, contains('dropped 2'));
    expect(
      debugLines.where((line) =>
          line.contains('BackendApiService:') && line.contains('dropped')),
      hasLength(2),
      reason: 'each malformed page logs once and clean pages log nothing',
    );
  });

  test(
      'HomeStories keeps people pages and leaves private following feeds to their owner',
      () async {
    final followOffsets = <String>[];
    final privateFeedRequests = <http.Request>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/following/wallet-a') {
        followOffsets.add(request.url.queryParameters['offset']!);
        final start = request.url.queryParameters['offset'] == '0' ? 0 : 200;
        final count = start == 0 ? 200 : 1;
        return jsonResponse({
          'success': true,
          'data': List.generate(
              count,
              (index) => {
                    'userId': 'followed-${start + index}',
                    'displayName': 'Followed ${start + index}',
                  }),
        });
      }
      if (request.url.path == '/api/community/posts/following') {
        privateFeedRequests.add(request);
        return jsonResponse({'success': true, 'data': []});
      }
      if (request.url.path == '/api/institutions/following/events') {
        privateFeedRequests.add(request);
        return jsonResponse({'success': true, 'events': []});
      }
      if (request.url.path == '/api/community/posts') {
        return jsonResponse({'success': true, 'data': []});
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    AccountSessionFixture.start(accountId: 'account-a', wallet: 'wallet-a');
    final walletStories =
        HomeStories(signedIn: true, wallet: 'wallet-a', backendApiService: api);
    final walletPage = await walletStories.people;
    expect(walletPage.rows, hasLength(200));
    expect(walletPage.hasMore, isTrue);
    expect(followOffsets, ['0']);

    await walletStories.loadMorePeople();
    expect((await walletStories.people).rows, hasLength(201));
    expect((await walletStories.people).hasMore, isFalse);
    expect(followOffsets, ['0', '200']);

    AccountSessionFixture.start(accountId: 'walletless-account');
    final walletlessStories =
        HomeStories(signedIn: true, wallet: '', backendApiService: api);
    expect((await walletlessStories.people).rows, isEmpty);

    expect(privateFeedRequests, isEmpty);
  });

  test('walletless Home follow rows still derive followed author identities',
      () {
    const followedAccountId = '11111111-2222-4333-8444-555555555555';
    final post = CommunityPost(
      id: 'followed-post',
      authorId: followedAccountId,
      authorWallet: '',
      authorName: 'Followed account',
      content: 'A post',
      timestamp: DateTime.utc(2026, 12, 12),
    );

    final rows = homeWalletlessFollowRows([post]);

    expect(rows.single['userId'], followedAccountId);
    expect(rows.single['displayName'], 'Followed account');
  });

  testWidgets('Home requests image decodes at the drawn physical size',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2),
        child: const Scaffold(
          body: SizedBox(
            width: 200,
            height: 200,
            child: HomePhoto('https://example.invalid/photo.jpg'),
          ),
        ),
      ),
    ));

    final image = tester.widget<Image>(find.byType(Image));
    final sized = image.image as ResizeImage;
    expect(sized.width, 600);
    expect(sized.height, isNull,
        reason: 'both sides together would squash the photograph');
  });

  test('the public programme omits events delegated to Following', () async {
    AccountSessionFixture.start(accountId: 'viewer');
    var privateEventReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions/following/events') {
        privateEventReads++;
        return jsonResponse({'success': true, 'events': []});
      }
      if (request.url.path == '/api/events') {
        return jsonResponse({
          'success': true,
          'data': {
            'events': [event(1), event(3)]
          }
        });
      }
      return jsonResponse({
        'success': true,
        'data': [],
        'pagination': {'nextCursor': null}
      });
    }));
    final stories =
        HomeStories(signedIn: true, wallet: '', backendApiService: api);
    final page = await stories.events;
    expect(page.rows.map((e) => e.id), ['event-1', 'event-3']);
    expect(privateEventReads, 0);
  });

  test('a public event error never falls back to private Following reads',
      () async {
    AccountSessionFixture.start(accountId: 'viewer');
    var privateEventReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/institutions/following/events') {
        privateEventReads++;
        return jsonResponse({'success': true, 'events': []});
      }
      if (request.url.path == '/api/events') {
        return jsonResponse({'success': false}, 404);
      }
      return jsonResponse({
        'success': true,
        'data': [],
        'pagination': {'nextCursor': null}
      });
    }));
    final stories =
        HomeStories(signedIn: true, wallet: '', backendApiService: api);
    await expectLater(stories.events, throwsA(anything));
    expect(privateEventReads, 0);
  });

  testWidgets('a failed Home programme read shows a part retry',
      (tester) async {
    var eventReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/events') {
        if (_weekBefore(request)) return _noEvents();
        eventReads++;
        if (eventReads == 1) {
          return jsonResponse({'success': false, 'error': 'unavailable'}, 404);
        }
        return jsonResponse({
          'success': true,
          'data': {
            'events': [
              {
                'id': 'retried-event',
                'title': 'Retried event',
                'status': 'published',
                'scheduleStatus': 'scheduled',
                'timeZone': 'Europe/Ljubljana',
                'startsAt': '2026-12-20T10:00:00Z',
              }
            ]
          }
        });
      }
      return jsonResponse({'success': true, 'data': []});
    }));

    final stories =
        HomeStories(signedIn: false, wallet: '', backendApiService: api);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => HomeProgrammeChapter(
              stories,
              const [],
              () {
                stories.retryEvents();
                setState(() {});
              },
              (_) {},
              now: DateTime.utc(2026, 12, 19, 10),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(HomeProgrammeChapter)))!;

    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(eventReads, 1);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(eventReads, 2);
    expect(find.text('Retried event'), findsOneWidget);
  });
}

Map<String, dynamic> _publicPost(String id) => {
      'id': id,
      'content': 'Content $id',
      'createdAt': '2026-12-10T07:00:00Z',
      'author': {
        'userId': '11111111-2222-4333-8444-555555555555',
        'displayName': 'Fixture author',
      },
    };
