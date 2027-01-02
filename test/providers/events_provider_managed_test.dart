import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/institution_storage.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

String _segment(Map<String, Object> value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

final _token = '${_segment({'alg': 'HS256', 'typ': 'JWT'})}.'
    '${_segment({'exp': 4733856000, 'id': _me})}.signature';

Map<String, Object> _event(String id, {String status = 'draft'}) => {
      'id': id,
      'title': id,
      'status': status,
      'myRole': 'owner',
    };

http.Response _json(Map<String, Object?> data, [int status = 200]) =>
    http.Response(jsonEncode({'success': true, 'data': data}), status,
        headers: const {'content-type': 'application/json'});

http.Response _page(List<Map<String, Object>> events, {bool mine = true}) =>
    _json({
      'events': events,
      'count': events.length,
      if (mine) 'mine': true,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendApiService api;
  late List<http.Request> reads;
  late FutureOr<http.Response> Function(http.Request) answer;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService()..setAuthTokenForTesting(_token);
    reads = [];
    answer = (_) => _page([_event('draft-1')]);
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/events') {
        reads.add(request);
        return answer(request);
      }
      if (request.method == 'POST' && request.url.path == '/api/events') {
        return _json({'event': _event('created')}, 201);
      }
      if (request.method == 'PUT') {
        return _json({
          'event': {..._event('created'), ...jsonDecode(request.body) as Map}
        });
      }
      if (request.method == 'DELETE') return _json({});
      return http.Response('Not Found', 404);
    }));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  EventsProvider provider() {
    final events = EventsProvider(api: api);
    addTearDown(events.dispose);
    return events;
  }

  List<String> ids(EventsProvider events) =>
      [for (final event in events.managedEvents) event.id];

  test('reads with the session and mine=true, so own drafts come back',
      () async {
    final events = provider();
    expect(events.managedState, ManagedEventsState.idle);

    await events.loadManaged(accountId: _me);

    final request = reads.single;
    expect(request.headers['authorization'], 'Bearer $_token');
    expect(request.url.queryParameters,
        {'mine': 'true', 'limit': '100', 'offset': '0'});
    expect(events.managedState, ManagedEventsState.ready);
    expect(ids(events), ['draft-1']);
    expect(events.managedEvents.single.status, 'draft');
    expect(events.managedEvents.single.myRole, 'owner');
    expect(events.events, isEmpty, reason: 'the public list is untouched');
  });

  test('a server that does not confirm mine is asked for the hosted events',
      () async {
    answer = (request) => request.url.queryParameters.containsKey('mine')
        ? _page([_event('a-stranger', status: 'published')], mine: false)
        : _page([_event('hosted')], mine: false);
    final events = provider();

    await events.loadManaged(accountId: _me);

    expect(reads.last.url.queryParameters,
        {'hostUserId': _me, 'limit': '100', 'offset': '0'});
    expect(reads.last.headers['authorization'], 'Bearer $_token');
    expect(events.managedState, ManagedEventsState.ready);
    expect(ids(events), ['hosted']);
    expect(events.eventById('a-stranger'), isNull);
  });

  test('without the filter and without an account id nothing is shown',
      () async {
    answer = (_) => _page([_event('a-stranger')], mine: false);
    final events = provider();

    await events.loadManaged(accountId: null);

    expect(reads, hasLength(1));
    expect(events.managedState, ManagedEventsState.failed);
    expect(ids(events), isEmpty);
  });

  test('reads every page', () async {
    answer = (request) {
      final offset = int.parse(request.url.queryParameters['offset']!);
      return _page([
        for (var i = offset; i < (offset == 0 ? 100 : 103); i++) _event('e$i'),
      ]);
    };
    final events = provider();

    await events.loadManaged(accountId: _me);

    expect(
        [for (final r in reads) r.url.queryParameters['offset']], ['0', '100']);
    expect(ids(events), hasLength(103));
  });

  test('a failed read is failed, not empty, and keeps the earlier rows',
      () async {
    final events = provider();
    await events.loadManaged(accountId: _me);
    answer = (_) => http.Response('broken', 500);

    await events.loadManaged(accountId: _me);

    expect(events.managedState, ManagedEventsState.failed);
    expect(events.managedError, isNotNull);
    expect(ids(events), ['draft-1']);
  });

  test('a refused session is told apart and no anonymous read is made',
      () async {
    api.setAuthTokenForTesting(null);
    final events = provider();

    await events.loadManaged(accountId: _me);

    expect(reads, isEmpty);
    expect(events.managedState, ManagedEventsState.failed);
    expect(
        events.managedError,
        isA<BackendApiRequestException>()
            .having((e) => e.statusCode, 'status', 401));
  });

  test('an account change clears the list and drops the late answer', () async {
    final events = provider();
    await events.loadManaged(accountId: _me);
    final late_ = Completer<http.Response>();
    answer = (_) => late_.future;
    final pending = events.loadManaged(accountId: _me);
    await pumpEventQueue();

    AccountIdentity.notifyListenersChanged();
    expect(events.managedState, ManagedEventsState.idle);
    expect(ids(events), isEmpty);

    late_.complete(_page([_event('old-account')]));
    await pending;

    expect(events.managedState, ManagedEventsState.idle);
    expect(ids(events), isEmpty);
    expect(events.eventById('old-account'), isNull);
  });

  test('a create appears and a delete removes without a new read', () async {
    final events = provider();
    await events.loadManaged(accountId: _me);

    await events.createEvent({'title': 'created'});
    expect(ids(events), ['draft-1', 'created']);

    await events.updateEvent('created', {'title': 'Renamed'});
    expect(events.managedEvents.last.title, 'Renamed');

    await events.deleteEvent('draft-1');
    expect(ids(events), ['created']);
    expect(reads, hasLength(1));
  });

  test('a read already on its way does not lose a newer create', () async {
    final late_ = Completer<http.Response>();
    answer = (_) => late_.future;
    final events = provider();
    final pending = events.loadManaged(accountId: _me);
    await pumpEventQueue();

    await events.createEvent({'title': 'created'});
    late_.complete(_page([_event('draft-1')]));
    await pending;

    expect(ids(events), ['draft-1', 'created']);
  });

  group('what search can find', () {
    Map<String, Object> open(String id, [String startsAt = '2099-01-01']) =>
        {..._event(id, status: 'published'), 'startsAt': startsAt};

    /// Suggestions are not served here, so only the events held are found.
    Future<List<String?>> found(EventsProvider events, String query) =>
        SearchService(backendApi: api)
            .fetchResults(
              snapshot: SearchContextSnapshot(events: events.searchableEvents),
              query: query,
              config: const KubusSearchConfig(scope: KubusSearchScope.map),
            )
            .then((_) => throw StateError('The suggestions were served'),
                onError: (Object failure) => [
                      for (final result
                          in (failure as MapSearchFailure).localResults)
                        result.label,
                    ]);

    test('reaches beyond the first page and into the past', () async {
      answer = (request) {
        final query = request.url.queryParameters;
        final offset = int.parse(query['offset']!);
        return _page([
          if (query['from'] == null)
            open('past', '2020-01-01')
          else
            for (var i = offset; i < offset + 100 && i < 130; i++)
              open('now-$i'),
        ]);
      };
      final events = provider();

      final before = DateTime.now();
      await events.ensureSearchableLoaded();
      await events.ensureSearchableLoaded();
      final after = DateTime.now();

      expect(events.searchableEvents.map((event) => event.id),
          [for (var i = 0; i < 130; i++) 'now-$i', 'past']);
      expect(await found(events, 'now-129'), ['now-129']);
      expect(await found(events, 'past'), ['past']);
      expect(events.events, isEmpty, reason: 'the short list is untouched');
      expect(reads, hasLength(3));
      final from = reads
          .map((request) => request.url.queryParameters['from'])
          .nonNulls
          .toSet()
          .single;
      expect([
        for (final at in [before, after])
          DateTime(at.year, at.month, at.day - 1).toUtc(),
      ], contains(DateTime.parse(from)));
    });

    test('follows an edit and a deletion, also at a start without a network',
        () async {
      answer = (_) => _page([open('created'), open('gone'), open('stays')]);
      final events = provider();
      await events.ensureSearchableLoaded();
      expect(await found(events, 'created'), ['created']);
      answer = (_) => http.Response('offline', 503);
      Future<List<String>> atNextStart() async {
        await pumpEventQueue();
        final next = provider();
        await next.ensureSearchableLoaded();
        return [for (final event in next.searchableEvents) event.title];
      }

      await events
          .updateEvent('created', {'title': 'Renamed', 'status': 'published'});
      expect(await found(events, 'renamed'), ['Renamed']);
      expect(await found(events, 'created'), isEmpty);
      expect(await atNextStart(), ['Renamed', 'gone', 'stays']);

      await events.deleteEvent('gone');
      expect(await found(events, 'gone'), isEmpty);
      expect(await atNextStart(), ['Renamed', 'stays']);

      await events.updateEvent('created', {'status': 'draft'});
      expect(events.eventById('created')?.isDraft, isTrue);
      expect(events.searchableEvents.map((event) => event.id), ['stays']);
    });

    test('a read that did not arrive whole leaves the events held', () async {
      answer = (request) => _page([
            open(request.url.queryParameters['from'] == null ? 'past' : 'now'),
          ]);
      final first = provider();
      await first.ensureSearchableLoaded();
      expect(first.searchableEvents.map((event) => event.id), ['now', 'past']);

      answer = (request) => request.url.queryParameters['from'] == null
          ? http.Response('{}', 400)
          : _page([open('other')]);
      final second = provider();
      await second.ensureSearchableLoaded();
      expect(second.searchableEvents.map((event) => event.id), ['now', 'past']);
      expect(second.isSearchableLoading, isFalse);
    });

    test('a failed read is asked again, and a refreshed list asks again',
        () async {
      answer = (_) => http.Response('offline', 503);
      final events = provider();
      await events.ensureSearchableLoaded();
      expect(events.searchableEvents, isEmpty);

      answer = (_) => _page([open('first')]);
      await events.ensureSearchableLoaded();
      expect(events.searchableEvents.map((event) => event.id), ['first']);

      answer = (_) => _page([open('first'), open('published-since')]);
      await events.initialize(refresh: true);
      await events.ensureSearchableLoaded();
      expect(events.searchableEvents.map((event) => event.id),
          ['first', 'published-since']);
    });

    test('an account change drops drafts and reads the public events again',
        () async {
      answer = (_) => _page([open('created'), open('stays')]);
      final events = provider();
      await events.ensureSearchableLoaded();
      await events.updateEvent('created', {'title': 'Mine alone'});
      final next = Completer<http.Response>();
      answer = (_) => next.future;

      AccountIdentity.notifyListenersChanged();

      expect(events.searchableEvents, isEmpty);
      expect(events.events, isEmpty);
      expect(events.eventById('created'), isNull);
      expect(events.isSearchableLoading, isTrue);

      var told = 0;
      events.addListener(() => told++);
      next.complete(_page([open('created'), open('stays')]));
      await pumpEventQueue();

      expect(events.searchableEvents.map((event) => event.title),
          ['created', 'stays']);
      expect(told, 1);
    });

    test('a copy stored by an older app or a broken one is not read', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        InstitutionStorage.legacyEventsKey: jsonEncode([
          {
            'id': 'old',
            'title': 'Old',
            'type': 'exhibition',
            'category': 'art',
            'startDate': '2026-08-01T18:00:00.000Z',
            'endDate': '2026-08-01T21:00:00.000Z',
          }
        ]),
        InstitutionStorage.eventsKey: '[{"id":',
      });
      answer = (_) => http.Response('offline', 503);
      final events = provider();

      await events.ensureSearchableLoaded();
      expect(events.searchableEvents, isEmpty);

      AccountIdentity.notifyListenersChanged();
      await AccountIdentity.runCleanup(
        AccountCleanupKind.records,
        AccountIdentity.purgeChangedAccount,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(InstitutionStorage.legacyEventsKey), isFalse);
      expect(prefs.containsKey(InstitutionStorage.eventsKey), isFalse);
    });
  });
}
