import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/block_server.dart';

const _postsPath = '/api/community/posts/following';
const _eventsPath = '/api/institutions/following/events';
const _accountA = '00000000-0000-4000-8000-000000000001';
const _accountB = '00000000-0000-4000-8000-000000000002';
const _venue = '00000000-0000-4000-8000-000000000003';
const _organizer = '00000000-0000-4000-8000-000000000004';

String _walletlessJwt(String account) {
  String encode(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final expiration = DateTime.now().add(const Duration(hours: 1));
  return '${encode({'alg': 'none'})}.'
      '${encode({
        'user_id': account,
        'exp': expiration.millisecondsSinceEpoch ~/ 1000
      })}.sig';
}

http.Response _json(Map<String, Object?> body, {int status = 200}) =>
    http.Response(jsonEncode(body), status);

http.Response _page(
  String collection,
  List<Map<String, Object?>> rows, {
  String? next,
}) =>
    _json({
      'success': true,
      collection: rows,
      'pagination': {'limit': 20, 'nextCursor': next},
    });

Map<String, Object?> _post(String id,
        {String createdAt = '2026-12-10T07:00:00Z'}) =>
    {
      'id': id,
      'content': 'Fixture post',
      'createdAt': createdAt,
      'walletAddress': null,
      'author': {'userId': _accountB, 'displayName': 'Fixture author'},
    };

Map<String, Object?> _event(String id,
        {String startsAt = '2030-01-10T14:00:00Z'}) =>
    {
      'id': id,
      'title': 'Fixture event',
      'startsAt': startsAt,
      'status': 'published',
      'scheduleStatus': 'postponed',
      'timeZone': 'Europe/Ljubljana',
      'venue': {'id': _venue, 'name': 'Fixture venue'},
      'organizers': [
        {'id': _organizer, 'name': 'Fixture organizer'},
      ],
      'sourceAttribution': {'label': 'Fixture source'},
      'followedInstitutionIds': [_venue, _organizer],
    };

Future<void> _when(HomeFollowingProvider provider, bool Function() condition) {
  if (condition()) return Future<void>.value();
  final done = Completer<void>();
  void listener() {
    if (!done.isCompleted && condition()) done.complete();
  }

  provider.addListener(listener);
  return done.future
      .timeout(const Duration(seconds: 3))
      .whenComplete(() => provider.removeListener(listener));
}

void main() {
  installEmptySecureStorage();
  late BackendApiService api;
  late HomeFollowingProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Signing in reads the block list too; these tests count the feed reads.
    BlockListService().setReadAccountSetOverrideForTesting((_) async => {});
    api = BackendApiService()..setAuthTokenForTesting(null);
    provider = HomeFollowingProvider(api: api)..initialize();
  });

  tearDown(() {
    provider.dispose();
    BlockListService().setReadAccountSetOverrideForTesting(null);
    api
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  test('walletless account uses independent opaque cursors and exact DTOs',
      () async {
    final token = _walletlessJwt(_accountA);
    final calls = <(String, String?)>[];
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      final cursor = request.url.queryParameters['cursor'];
      calls.add((path, cursor));
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer $token');
      expect(request.url.queryParameters['limit'], '20');
      expect(request.url.queryParameters['period'],
          path == _eventsPath ? 'thisWeek' : isNull);
      expect(request.url.queryParameters.keys,
          everyElement(isIn(['limit', 'cursor', 'period'])));
      return switch ((path, cursor)) {
        (_postsPath, null) =>
          _page('data', [_post('post-a')], next: 'Posts_1-opaque'),
        (_postsPath, 'Posts_1-opaque') =>
          _page('data', [_post('post-b', createdAt: '2026-12-09T07:00:00Z')]),
        (_eventsPath, null) => _page(
            'events',
            [
              _event('event-a'),
              _event('event-b', startsAt: '2030-01-10T15:00:00Z'),
            ],
            next: 'Events_1-opaque'),
        (_eventsPath, 'Events_1-opaque') => _page('events', [
            _event('event-a', startsAt: '2030-01-10T16:00:00Z'),
            _event('event-c', startsAt: '2030-01-10T17:00:00Z'),
          ]),
        _ => throw StateError('Unexpected Following request'),
      };
    }));

    expect(provider.posts.status, HomeFollowingStatus.guest);
    expect(provider.events.status, HomeFollowingStatus.guest);
    await provider.loadMorePosts();
    await provider.loadMoreEvents();
    expect(calls, isEmpty);
    api.setAuthTokenForTesting(token);
    expect(provider.posts.status, HomeFollowingStatus.loading);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);

    expect(provider.posts.items.single.authorUserId, _accountB);
    final event = provider.events.items.first;
    expect(event.id, 'event-a');
    expect(event.followedInstitutionIds, [_venue, _organizer]);
    expect(event.venue?['id'], _venue);
    expect(event.organizers.single['id'], _organizer);
    expect(event.timeZone, 'Europe/Ljubljana');
    expect(event.sourceAttribution?['label'], 'Fixture source');
    expect(event.scheduleStatus, 'postponed');

    await provider.loadMorePosts();
    expect(provider.posts.items.map((post) => post.id), ['post-a', 'post-b']);
    expect(provider.posts.items.map((post) => post.timestamp), [
      DateTime.utc(2026, 12, 10, 7),
      DateTime.utc(2026, 12, 9, 7),
    ]);
    expect(provider.posts.nextCursor, isNull);
    expect(provider.events.nextCursor, 'Events_1-opaque');
    await provider.loadMoreEvents();
    await provider.loadMoreEvents();
    await provider.loadMorePosts();
    expect(provider.events.items.map((event) => event.id),
        ['event-a', 'event-b', 'event-c']);
    expect(provider.events.items.map((event) => event.event.startsAt), [
      DateTime.utc(2030, 1, 10, 14),
      DateTime.utc(2030, 1, 10, 15),
      DateTime.utc(2030, 1, 10, 17),
    ]);
    expect(calls, hasLength(4));
  });

  test('period changes fence late pages and start with their own cursor',
      () async {
    final oldStarted = Completer<void>();
    final oldPage = Completer<http.Response>();
    final eventReads = <(String?, String?)>[];
    var postReads = 0;
    api.setHttpClient(MockClient((request) async {
      final cursor = request.url.queryParameters['cursor'];
      if (request.url.path == _postsPath) {
        postReads++;
        expect(request.url.queryParameters['period'], isNull);
        return _page('data', [_post('post-a')], next: 'posts-a');
      }
      final period = request.url.queryParameters['period'];
      eventReads.add((period, cursor));
      return switch ((period, cursor)) {
        ('thisWeek', null) => _page('events', [_event('week')], next: 'week'),
        ('thisWeek', 'week') => () {
            oldStarted.complete();
            return oldPage.future;
          }(),
        ('closing', null) =>
          _page('events', [_event('closing')], next: 'closing'),
        ('closing', 'closing') =>
          _page('events', [_event('closing'), _event('closing-next')]),
        ('past', null) => _page('events', []),
        _ => throw StateError('Unexpected period or cursor'),
      };
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    expect(provider.hasChosenEventPeriod, isFalse);
    await provider.selectEventPeriod(provider.eventPeriod);
    expect(provider.hasChosenEventPeriod, isTrue,
        reason: 'keeping the period that stands is a choice as well');
    expect(eventReads, [('thisWeek', null)]);
    final pending = provider.loadMoreEvents();
    await oldStarted.future;
    await provider.selectEventPeriod(HomeFollowingEventPeriod.closing);
    expect(provider.eventPeriod, HomeFollowingEventPeriod.closing);
    expect(provider.events.items.single.id, 'closing');
    expect(provider.posts.nextCursor, 'posts-a');

    oldPage.complete(_page('events', [_event('late-week')], next: 'late-week'));
    await pending;
    expect(provider.events.items.single.id, 'closing');
    expect(provider.events.nextCursor, 'closing');
    await provider.loadMoreEvents();
    expect(provider.events.items.map((row) => row.id),
        ['closing', 'closing-next']);
    await provider.selectEventPeriod(HomeFollowingEventPeriod.past);
    expect(provider.events.status, HomeFollowingStatus.empty);
    expect(provider.events.nextCursor, isNull);
    expect(provider.posts.items.single.id, 'post-a');
    expect(postReads, 1);
    expect(eventReads, [
      ('thisWeek', null),
      ('thisWeek', 'week'),
      ('closing', null),
      ('closing', 'closing'),
      ('past', null),
    ]);
  });

  test('choosing the empty displayed period notifies the Community block',
      () async {
    api.setHttpClient(MockClient((request) async {
      return request.url.path == _postsPath
          ? _page('data', [])
          : _page('events', []);
    }));
    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
      provider,
      () =>
          provider.posts.status == HomeFollowingStatus.empty &&
          provider.events.status == HomeFollowingStatus.empty,
    );
    expect(provider.hasChosenEventPeriod, isFalse);

    var notifications = 0;
    provider.addListener(() => notifications++);
    await provider.selectEventPeriod(provider.eventPeriod);

    expect(provider.hasChosenEventPeriod, isTrue);
    expect(notifications, 1,
        reason:
            'the strip rebuilds when this empty period is explicitly chosen');
    expect(provider.events.status, HomeFollowingStatus.empty);
  });

  test('Following drops malformed raw IDs and preserves cursors', () async {
    final debugLines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) debugLines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);
    final postCursors = <String?>[];
    final eventCursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      final cursor = request.url.queryParameters['cursor'];
      if (request.url.path == _postsPath) {
        postCursors.add(cursor);
        return cursor == null
            ? _page(
                'data',
                [
                  _post('')..['id'] = 42,
                  _post('')..['id'] = <String>['bad'],
                  _post('followed-post-a'),
                ],
                next: 'post-next')
            : _page('data', [_post('followed-post-b')]);
      }
      if (request.url.path == _eventsPath) {
        eventCursors.add(cursor);
        return cursor == null
            ? _page(
                'events',
                [
                  _event('')..['id'] = 42,
                  _event('')..['id'] = <String>['bad'],
                  _event('followed-event-a'),
                ],
                next: 'event-next')
            : _page('events', [
                _event('')
                  ..['id'] = '42'
                  ..['title'] = 'Canonical event 42',
                _event('followed-event-b'),
              ]);
      }
      throw StateError('Unexpected Following request: ${request.url}');
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
      provider,
      () =>
          postCursors.isNotEmpty &&
          eventCursors.isNotEmpty &&
          provider.posts.status != HomeFollowingStatus.loading &&
          provider.events.status != HomeFollowingStatus.loading,
    );
    expect(provider.posts.status, HomeFollowingStatus.ready,
        reason: 'post cursors: $postCursors; debug: $debugLines');
    expect(provider.events.status, HomeFollowingStatus.ready,
        reason: 'event cursors: $eventCursors; debug: $debugLines');
    expect(provider.posts.items.map((post) => post.id), ['followed-post-a']);
    expect(
        provider.events.items.map((event) => event.id), ['followed-event-a']);

    await provider.loadMorePosts();
    await provider.loadMoreEvents();

    expect(postCursors, [null, 'post-next']);
    expect(eventCursors, [null, 'event-next']);
    expect(provider.posts.items.map((post) => post.id),
        ['followed-post-a', 'followed-post-b']);
    expect(provider.posts.items.first.content, 'Fixture post',
        reason: 'the first copy of a real ID remains authoritative');
    expect(provider.events.items.map((event) => event.id),
        ['followed-event-a', '42', 'followed-event-b']);
    expect(provider.events.items[1].event.title, 'Canonical event 42');
    final postLogs = debugLines
        .where((line) => line.contains('BackendApiService: following posts'))
        .toList();
    expect(postLogs, hasLength(1), reason: 'page 2 is clean');
    expect(postLogs.single, contains('dropped 2'));
    final eventLogs = debugLines
        .where((line) => line.contains('BackendApiService: following events'))
        .toList();
    expect(eventLogs, hasLength(1), reason: 'page 2 is clean');
    expect(eventLogs.single, contains('dropped 2'));
    expect(
        debugLines.where((line) =>
            line.contains('BackendApiService: following') &&
            line.contains('dropped')),
        hasLength(2),
        reason: 'one helper line is emitted per page with dropped rows');
  });

  test('a previously seen cursor fails closed in the shared page provider',
      () async {
    final cursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path != _postsPath) return _page('events', []);
      final cursor = request.url.queryParameters['cursor'];
      cursors.add(cursor);
      final next = switch (cursor) {
        null => 'first',
        'first' => 'second',
        'second' => 'first',
        _ => null,
      };
      return _page('data', [_post('post-${cursors.length}')], next: next);
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider, () => provider.posts.status == HomeFollowingStatus.ready);
    await provider.loadMorePosts();
    await provider.loadMorePosts();

    expect(cursors, [null, 'first', 'second']);
    expect(provider.posts.status, HomeFollowingStatus.failure);
    expect(provider.posts.items.map((post) => post.id), ['post-1', 'post-2']);
  });

  test('clears loaded pages at switch and logout and discards both late pages',
      () async {
    final tokenA = _walletlessJwt(_accountA);
    final tokenB = _walletlessJwt(_accountB);
    final oldPostsStarted = Completer<void>();
    final oldEventsStarted = Completer<void>();
    final oldPostsPage = Completer<http.Response>();
    final oldEventsPage = Completer<http.Response>();
    final logoutPostsStarted = Completer<void>();
    final logoutEventsStarted = Completer<void>();
    final logoutPostsPage = Completer<http.Response>();
    final logoutEventsPage = Completer<http.Response>();
    final accountBCursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      final isPost = request.url.path == _postsPath;
      final cursor = request.url.queryParameters['cursor'];
      if (request.headers['authorization'] == 'Bearer $tokenA') {
        if (cursor != null) {
          expect(cursor, isPost ? 'a-post-cursor' : 'a-event-cursor');
          (isPost ? oldPostsStarted : oldEventsStarted).complete();
          return isPost ? oldPostsPage.future : oldEventsPage.future;
        }
        return isPost
            ? _page('data', [_post('a')], next: 'a-post-cursor')
            : _page('events', [_event('a')], next: 'a-event-cursor');
      }
      expect(request.headers['authorization'], 'Bearer $tokenB');
      accountBCursors.add(cursor);
      if (cursor != null) {
        expect(cursor, isPost ? 'b-post-cursor' : 'b-event-cursor');
        (isPost ? logoutPostsStarted : logoutEventsStarted).complete();
        return isPost ? logoutPostsPage.future : logoutEventsPage.future;
      }
      return isPost
          ? _page('data', [_post('b')], next: 'b-post-cursor')
          : _page('events', [_event('b')], next: 'b-event-cursor');
    }));

    api.setAuthTokenForTesting(tokenA);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    final loadPosts = provider.loadMorePosts();
    final loadEvents = provider.loadMoreEvents();
    await Future.wait([oldPostsStarted.future, oldEventsStarted.future]);
    final switchAccount = api.setAuthToken(tokenB);
    expect(provider.posts.items, isEmpty);
    expect(provider.posts.nextCursor, isNull);
    expect(provider.events.items, isEmpty);
    expect(provider.events.nextCursor, isNull);
    await switchAccount;
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    oldPostsPage.complete(_page('data', [_post('late-a')]));
    oldEventsPage.complete(_json(
        {'success': false, 'errorCode': 'ACCOUNT_INACTIVE'},
        status: 403));
    await Future.wait([loadPosts, loadEvents]);
    expect(provider.posts.items.single.id, 'b');
    expect(provider.events.items.single.id, 'b');
    expect(accountBCursors, [null, null]);

    final bPosts = provider.loadMorePosts();
    final bEvents = provider.loadMoreEvents();
    await Future.wait([logoutPostsStarted.future, logoutEventsStarted.future]);
    final signOut = api.clearAuth();
    expect(provider.posts.status, HomeFollowingStatus.guest);
    expect(provider.events.status, HomeFollowingStatus.guest);
    expect(provider.posts.items, isEmpty);
    expect(provider.events.items, isEmpty);
    expect(provider.posts.nextCursor, isNull);
    expect(provider.events.nextCursor, isNull);
    logoutPostsPage.complete(_page('data', [_post('late-b')]));
    logoutEventsPage.complete(_json({'success': false}, status: 401));
    await Future.wait([bPosts, bEvents]);
    await signOut;
    expect(provider.posts.status, HomeFollowingStatus.guest);
    expect(provider.events.status, HomeFollowingStatus.guest);
    expect(provider.posts.items, isEmpty);
    expect(provider.events.items, isEmpty);
  });

  for (final (deniedPath, status, errorCode) in [
    (_postsPath, 401, 'AUTH_REQUIRED'),
    (_eventsPath, 403, 'ACCOUNT_INACTIVE'),
  ]) {
    test('$errorCode clears both collections and ignores the other late page',
        () async {
      final otherStarted = Completer<void>();
      final otherPage = Completer<http.Response>();
      final firstPageReads = <String>[];
      api.setHttpClient(MockClient((request) async {
        final path = request.url.path;
        final cursor = request.url.queryParameters['cursor'];
        final isPost = path == _postsPath;
        if (cursor == null) {
          firstPageReads.add(path);
          return isPost
              ? _page('data', [_post('post-a')], next: 'posts-a')
              : _page('events', [_event('event-a')], next: 'events-a');
        }
        expect(cursor, isPost ? 'posts-a' : 'events-a');
        if (path == deniedPath) {
          return _json({'success': false, 'errorCode': errorCode},
              status: status);
        }
        otherStarted.complete();
        return otherPage.future;
      }));

      api.setAuthTokenForTesting(_walletlessJwt(_accountA));
      await _when(
          provider,
          () =>
              provider.posts.status == HomeFollowingStatus.ready &&
              provider.events.status == HomeFollowingStatus.ready);

      final deniesPosts = deniedPath == _postsPath;
      final otherLoad =
          deniesPosts ? provider.loadMoreEvents() : provider.loadMorePosts();
      await otherStarted.future;
      await (deniesPosts
          ? provider.loadMorePosts()
          : provider.loadMoreEvents());

      void expectCleared() {
        expect(provider.posts.status, HomeFollowingStatus.failure);
        expect(provider.events.status, HomeFollowingStatus.failure);
        expect(provider.posts.statusCode, status);
        expect(provider.events.statusCode, status);
        expect(provider.posts.items, isEmpty);
        expect(provider.events.items, isEmpty);
        expect(provider.posts.nextCursor, isNull);
        expect(provider.events.nextCursor, isNull);
      }

      expectCleared();
      otherPage.complete(deniesPosts
          ? _page('events', [_event('late-event')], next: 'late-cursor')
          : _page('data', [_post('late-post')], next: 'late-cursor'));
      await otherLoad;
      expectCleared();

      await provider.refresh();
      expect(firstPageReads.where((path) => path == _postsPath), hasLength(2));
      expect(firstPageReads.where((path) => path == _eventsPath), hasLength(2));
      expect(provider.posts.items.single.id, 'post-a');
      expect(provider.events.items.single.id, 'event-a');
    });
  }

  test('resource-specific 403 clears only the denied collection', () async {
    final eventsPage = Completer<http.Response>();
    final eventsStarted = Completer<void>();
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      final cursor = request.url.queryParameters['cursor'];
      if (path == _postsPath) {
        return cursor == null
            ? _page('data', [_post('post-a')], next: 'posts-a')
            : _json({'success': false, 'error': 'Forbidden'}, status: 403);
      }
      if (cursor == null) {
        return _page('events', [_event('event-a')], next: 'events-a');
      }
      eventsStarted.complete();
      return eventsPage.future;
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    final eventsLoad = provider.loadMoreEvents();
    await eventsStarted.future;
    await provider.loadMorePosts();
    expect(provider.posts.status, HomeFollowingStatus.failure);
    expect(provider.posts.statusCode, 403);
    expect(provider.posts.items, isEmpty);
    expect(provider.posts.nextCursor, isNull);
    expect(provider.events.items.single.id, 'event-a');
    expect(provider.events.nextCursor, 'events-a');

    eventsPage.complete(_page('events', [_event('event-b')], next: 'events-b'));
    await eventsLoad;
    expect(provider.events.status, HomeFollowingStatus.ready);
    expect(provider.events.items.map((row) => row.id), ['event-a', 'event-b']);
    expect(provider.events.nextCursor, 'events-b');
    expect(api.isSessionOfAccount(_accountA), isTrue);
  });

  test('global, Community and foreground refresh replace both first pages once',
      () async {
    final refresh = AppRefreshProvider();
    provider.bindToRefresh(refresh);
    provider.bindToRefresh(refresh);
    int posts = 0;
    int events = 0;
    api.setHttpClient(MockClient((request) async {
      expect(request.url.queryParameters.containsKey('cursor'), isFalse);
      if (request.url.path == _postsPath) {
        return _page('data', [_post('post-${++posts}')]);
      }
      expect(request.url.path, _eventsPath);
      return _page('events', [_event('event-${++events}')]);
    }));
    Future<void> check(int count) async {
      await _when(
          provider,
          () =>
              provider.posts.items.singleOrNull?.id == 'post-$count' &&
              provider.events.items.singleOrNull?.id == 'event-$count');
      expect((posts, events), (count, count));
    }

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await check(1);
    refresh.triggerAll();
    await check(2);
    refresh.triggerCommunity();
    await check(3);
    refresh.setAppForeground(false);
    refresh.setAppForeground(true);
    refresh.triggerForegroundRefresh();
    await check(4);
    refresh.triggerPortfolio();
    await Future<void>.delayed(Duration.zero);
    expect((posts, events), (4, 4));
  });

  test('institution Follow uses the private edge and refreshes both streams',
      () async {
    final methods = <String>[];
    final institutionProvider = InstitutionProvider();
    addTearDown(institutionProvider.dispose);
    var followed = false;
    var contradictWrite = false;
    final token = _walletlessJwt(_accountA);
    api.setHttpClient(MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer $token');
      final path = request.url.path;
      if (path == '/api/institutions/$_venue/follow') {
        methods.add(request.method);
        if (!contradictWrite && request.method == 'PUT') followed = true;
        if (!contradictWrite && request.method == 'DELETE') followed = false;
        return _json({
          'success': true,
          'data': {'following': followed}
        });
      }
      expect(request.url.queryParameters['cursor'], isNull);
      if (path == _postsPath) {
        return _page('data', [if (followed) _post('venue-author')]);
      }
      expect(path, _eventsPath);
      return _page('events', [if (followed) _event('venue-event')]);
    }));

    await institutionProvider.refreshVenueFollow(_accountA, _venue,
        following: true);
    expect(institutionProvider.venueFollowState(_accountA, _venue), isNull);
    expect(methods, isEmpty);
    api.setAuthTokenForTesting(token);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.empty &&
            provider.events.status == HomeFollowingStatus.empty);
    await institutionProvider.refreshVenueFollow(_accountA, _venue);
    expect(institutionProvider.venueFollowState(_accountA, _venue),
        VenueFollowState.notFollowed);
    final initialRevision =
        ProfilePackageMutationTracker.followingRevision.value;
    contradictWrite = true;
    // A change that did not arrive is reported and leaves what was known.
    expect(
        await institutionProvider.refreshVenueFollow(_accountA, _venue,
            following: true),
        isFalse);
    expect(institutionProvider.venueFollowState(_accountA, _venue),
        VenueFollowState.notFollowed);
    expect(
        ProfilePackageMutationTracker.followingRevision.value, initialRevision);
    expect(provider.posts.status, HomeFollowingStatus.empty);
    expect(provider.events.status, HomeFollowingStatus.empty);
    contradictWrite = false;
    expect(
        await institutionProvider.refreshVenueFollow(_accountA, _venue,
            following: true),
        isTrue);
    expect(institutionProvider.venueFollowState(_accountA, _venue),
        VenueFollowState.followed);
    await _when(
        provider,
        () =>
            provider.posts.items.isNotEmpty &&
            provider.events.items.isNotEmpty);
    expect(provider.posts.items.single.id, 'venue-author');
    expect(provider.events.items.single.id, 'venue-event');
    await institutionProvider.refreshVenueFollow(_accountA, _venue,
        following: false);
    expect(institutionProvider.venueFollowState(_accountA, _venue),
        VenueFollowState.notFollowed);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.empty &&
            provider.events.status == HomeFollowingStatus.empty);
    expect(methods, ['GET', 'PUT', 'PUT', 'DELETE']);
  });

  test('keeps real empty, gate, transport and auth failures distinct',
      () async {
    var postResponse = _page('data', []);
    var eventResponse = _json(
      {'success': false, 'feature': 'enableInstitutionEvents'},
      status: 503,
    );
    api.setHttpClient(MockClient((request) async =>
        request.url.path == _postsPath ? postResponse : eventResponse));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.empty &&
            provider.events.status == HomeFollowingStatus.hidden);

    postResponse = _json({'success': true, 'data': []});
    eventResponse = _json({'success': false}, status: 503);
    await provider.refresh();
    expect(provider.posts.status, HomeFollowingStatus.failure);
    expect(provider.events.status, HomeFollowingStatus.failure);
    expect(provider.events.statusCode, 503);

    postResponse = _json({'success': false}, status: 401);
    await provider.loadMorePosts();
    expect(provider.posts.status, HomeFollowingStatus.failure);
    expect(provider.posts.statusCode, 401);

    postResponse = _page('data', []);
    eventResponse = _page('events', []);
    await provider.refresh();
    expect(provider.posts.status, HomeFollowingStatus.empty);
    expect(provider.events.status, HomeFollowingStatus.empty);
  });

  test('an event feature gate clears the loaded events and leaves posts ready',
      () async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath) {
        return _page('data', [_post('post-a')], next: 'posts-a');
      }
      if (request.url.queryParameters.containsKey('cursor')) {
        return _json(
          {'success': false, 'feature': 'enableInstitutionEvents'},
          status: 503,
        );
      }
      return _page('events', [_event('event-a')], next: 'events-a');
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    await provider.loadMoreEvents();

    expect(provider.events.status, HomeFollowingStatus.hidden);
    expect(provider.events.items, isEmpty);
    expect(provider.events.nextCursor, isNull);
    expect(provider.posts.status, HomeFollowingStatus.ready);
    expect(provider.posts.items.single.id, 'post-a');
    expect(provider.posts.nextCursor, 'posts-a');
  });

  test('walletless account keeps paging venue events when posts are empty',
      () async {
    final eventCursors = <String?>[];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _postsPath) return _page('data', []);
      expect(request.url.path, _eventsPath);
      final cursor = request.url.queryParameters['cursor'];
      eventCursors.add(cursor);
      return cursor == null
          ? _page('events', [_event('venue-event-a')], next: 'venue-events-b')
          : _page('events', [_event('venue-event-b')]);
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
      provider,
      () =>
          provider.posts.status == HomeFollowingStatus.empty &&
          provider.events.status == HomeFollowingStatus.ready,
    );

    expect(provider.posts.items, isEmpty);
    expect(provider.events.items.map((row) => row.id), ['venue-event-a']);
    expect(provider.events.nextCursor, 'venue-events-b');
    await provider.loadMoreEvents();
    expect(provider.posts.status, HomeFollowingStatus.empty);
    expect(provider.posts.items, isEmpty);
    expect(provider.events.items.map((row) => row.id),
        ['venue-event-a', 'venue-event-b']);
    expect(provider.events.nextCursor, isNull);
    expect(eventCursors, [null, 'venue-events-b']);
  });

  Map<String, Object?> postBy(String id, String account) => {
        ..._post(id),
        'author': {'userId': account, 'displayName': 'Fixture author'},
      };
  void blockAuthorB() {
    BlockListService()
        .setReadAccountSetOverrideForTesting((_) async => {_accountB});
    addTearDown(
        () => BlockListService().setReadAccountSetOverrideForTesting(null));
  }

  test('a page by blocked people alone does not hide the older posts',
      () async {
    blockAuthorB();
    final cursors = <String?>[];
    var cut = true;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path == _eventsPath) return _page('events', []);
      final cursor = request.url.queryParameters['cursor'];
      cursors.add(cursor);
      if (cursor == 'posts-c' && cut) {
        cut = false;
        return _json({'success': false}, status: 404);
      }
      return switch (cursor) {
        null => _page('data', [postBy('hidden-a', _accountB)], next: 'posts-b'),
        'posts-b' => _page('data', [], next: 'posts-c'),
        'posts-c' =>
          _page('data', [postBy('shown', _organizer)], next: 'posts-d'),
        _ => _page('data', [postBy('hidden-d', _accountB)]),
      };
    }));

    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider, () => provider.posts.status == HomeFollowingStatus.failure);
    // The retry goes on where the reading was cut, not from the start.
    await provider.loadMorePosts();
    expect(provider.posts.status, HomeFollowingStatus.ready);
    expect(provider.posts.items.map((post) => post.id), ['shown']);
    expect(provider.posts.nextCursor, 'posts-d');
    expect(cursors, [null, 'posts-b', 'posts-c', 'posts-c']);

    await provider.loadMorePosts();
    expect(provider.posts.items.map((post) => post.id), ['shown']);
    expect(provider.posts.nextCursor, isNull);
  });

  test('a block that hides every post held so far reads the older ones',
      () async {
    const wallet = 'Fixture1111111111111111111111111111111111111';
    BlockListService().setReadAccountSetOverrideForTesting((_) async => {});
    addTearDown(
        () => BlockListService().setReadAccountSetOverrideForTesting(null));
    final blocks = FakeBlockServer()..know(wallet: wallet);
    api.setHttpClient(MockClient((request) async {
      final blockAnswer = blocks.answer(request);
      if (blockAnswer != null) return blockAnswer;
      if (request.url.path == _eventsPath) return _page('events', []);
      return request.url.queryParameters['cursor'] == null
          ? _page(
              'data',
              [
                {...postBy('held', _accountB), 'walletAddress': wallet}
              ],
              next: 'posts-b')
          : _page('data', [postBy('older', _organizer)]);
    }));
    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await _when(
        provider, () => provider.posts.status == HomeFollowingStatus.ready);
    expect(provider.posts.items.map((post) => post.id), ['held']);

    await BlockListService().blockWallet(wallet);
    await _when(provider,
        () => provider.posts.items.map((post) => post.id).join() == 'older');
    expect(provider.posts.nextCursor, isNull);
  });

  test('disabled Following flag sends no private feed requests', () async {
    provider.dispose();
    final paths = <String>[];
    api.setHttpClient(MockClient((request) async {
      paths.add(request.url.path);
      return request.url.path == _eventsPath
          ? _page('events', [])
          : _page('data', []);
    }));
    provider = HomeFollowingProvider(api: api, followingEnabled: false)
      ..initialize();
    api.setAuthTokenForTesting(_walletlessJwt(_accountA));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(paths, isEmpty);
    expect(provider.posts.status, HomeFollowingStatus.hidden);
    expect(provider.events.status, HomeFollowingStatus.hidden);
  });

  test('confirmed profile follow restarts both collections at page one',
      () async {
    final reads = <(String, String?)>[];
    var followed = false;
    final token = _walletlessJwt(_accountA);
    api.setHttpClient(MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer $token');
      final path = request.url.path;
      if (request.method == 'POST') {
        expect(path, '/api/community/follow/account/$_accountB');
        followed = true;
        return _json({'success': true, 'isFollowing': true, 'changed': true});
      }
      reads.add((path, request.url.queryParameters['cursor']));
      if (path == _postsPath) {
        return followed
            ? _page('data', [_post('newly-followed')])
            : _page('data', [_post('prior')], next: 'prior-post-cursor');
      }
      expect(path, _eventsPath);
      return followed
          ? _page('events', [])
          : _page('events', [_event('prior')], next: 'prior-event-cursor');
    }));

    api.setAuthTokenForTesting(token);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.events.status == HomeFollowingStatus.ready);
    await UserService.setFollowStateByUserId(_accountB, shouldFollow: true);
    await _when(
        provider,
        () =>
            provider.posts.status == HomeFollowingStatus.ready &&
            provider.posts.items.single.id == 'newly-followed' &&
            provider.events.status == HomeFollowingStatus.empty);

    expect(reads.where((read) => read.$1 == _postsPath), hasLength(2),
        reason: 'one initial read and one confirmed-follow refresh');
    expect(reads.where((read) => read.$1 == _eventsPath), hasLength(2),
        reason: 'one initial read and one confirmed-follow refresh');
  });
}
