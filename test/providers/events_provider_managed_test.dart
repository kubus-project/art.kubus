import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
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
          'event': {..._event('created'), 'title': 'Renamed'}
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
}
