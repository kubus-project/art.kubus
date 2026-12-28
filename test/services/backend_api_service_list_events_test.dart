import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final fallback = PublicFallbackService();
    await fallback.resetForTesting();
    fallback.bindHttpClient(MockClient((_) async => http.Response('', 404)));
  });

  tearDown(() async {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    await PublicFallbackService().resetForTesting();
  });

  test('listEvents only reads /api/events and returns served events untouched',
      () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return _json({
        'success': true,
        'data': {
          'events': [
            {'id': 'event-1', 'title': 'One', 'host_user_id': 'host-1'},
            {'id': 'event-2', 'title': 'Two', 'institution_id': 'inst-9'},
          ],
        },
      });
    }));

    final events = await BackendApiService().listEvents(limit: 20);

    expect(events.map((e) => e['id']), <Object?>['event-1', 'event-2']);
    expect(requests, isNotEmpty);
    for (final uri in requests) {
      expect(uri.path, '/api/events');
      expect(uri.queryParameters.keys, isNot(contains('institutionId')));
    }
  });

  test('listEvents never calls an institution events route', () async {
    final paths = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      paths.add(request.url.path);
      return _json({
        'success': true,
        'data': {'events': <Object>[]}
      });
    }));

    await BackendApiService().listEvents(hostUserId: 'host-1', limit: 10);

    expect(
      paths.where((p) => p.startsWith('/api/institutions')),
      isEmpty,
    );
  });

  test('profile event read sends its optional host account filter', () async {
    final requests = <Uri>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.url);
      return _json({
        'success': true,
        'data': {
          'events': [
            {'id': 'hosted-event', 'title': 'Hosted'},
          ],
        },
      });
    }));

    const hostUserId = 'c0ffee00-1111-4222-8333-123456789abc';
    final events = await BackendApiService().listEventsForProfile(
      limit: 100,
      hostUserId: hostUserId,
    );

    expect(events.single['id'], 'hosted-event');
    expect(requests, hasLength(1));
    expect(requests.single.path, '/api/events');
    expect(requests.single.queryParameters['hostUserId'], hostUserId);
  });

  test('a host with more than one page of events is read to the end', () async {
    const hostUserId = 'c0ffee00-1111-4222-8333-123456789abc';
    final offsets = <String?>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      offsets.add(request.url.queryParameters['offset']);
      final offset = int.parse(request.url.queryParameters['offset']!);
      return http.Response(
        jsonEncode({
          'data': {
            'events': [
              for (var i = offset; i < offset + 100 && i < 230; i++)
                {'id': 'e$i'},
            ],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));

    final events =
        await BackendApiService().listEventsForProfile(hostUserId: hostUserId);
    expect(events, hasLength(230));
    expect(offsets, ['0', '100', '200']);

    offsets.clear();
    await BackendApiService().listEventsForProfile();
    expect(offsets, ['0']);
  });

  test('listEvents reports an unavailable endpoint as empty, not as events',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      return _json({'success': false, 'error': 'not found'}, 404);
    }));

    final events = await BackendApiService().listEvents(limit: 10);

    expect(events, isEmpty);
  });

  test(
      'Home event read preserves endpoint failure while listEvents stays empty',
      () async {
    final api = BackendApiService();
    api.setHttpClient(MockClient(
        (_) async => _json({'success': false, 'error': 'not found'}, 404)));

    expect(await api.listEvents(limit: 10), isEmpty);
    await expectLater(
      api.listEventsForHome(limit: 10),
      throwsA(isA<BackendApiRequestException>()),
    );
  });

  test('a saved copy of exactly one page is a whole list', () async {
    const cid = 'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
    PublicFallbackService().bindHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/public-index.json')) {
        return _json({
          'version': '2027',
          'generatedAt': '2027-01-01T00:00:00Z',
          'datasets': {
            for (final key in PublicFallbackService.requiredDatasetKeys)
              key: {'cid': cid, 'generatedAt': '2027-01-01T00:00:00Z'},
          },
        });
      }
      if (request.url.path.contains('/ipfs/$cid')) {
        return _json([
          for (var i = 0; i < 100; i++) {'id': 'e$i'},
        ]);
      }
      return http.Response('', 404);
    }));
    BackendApiService()
        .setHttpClient(MockClient((_) async => _json({'error': 'down'}, 503)));

    final events =
        await BackendApiService().listEventsThrough(from: '2027-01-01');
    expect(events, hasLength(100));
  });

  test('Home outage without an events snapshot is not reported as empty',
      () async {
    final api = BackendApiService();
    const body = '{"success":false,"error":"maintenance"}';
    api.setHttpClient(MockClient((_) async => http.Response(
          body,
          503,
          headers: const <String, String>{'content-type': 'application/json'},
        )));

    expect(await api.listEvents(limit: 10), isEmpty);
    await expectLater(
      api.listEventsForHome(limit: 10),
      throwsA(isA<BackendApiRequestException>()
          .having((error) => error.statusCode, 'status', 503)
          .having((error) => error.path, 'path', '/api/events')
          .having((error) => error.body, 'body', body)),
    );
  });

  test('institution programme reads the public paged relation without auth',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/institutions/institution-1/events');
      expect(
          request.url.queryParameters, {'period': 'upcoming', 'offset': '2'});
      expect(request.headers, isNot(contains('authorization')));
      return _json({
        'success': true,
        'events': [
          {'id': 'public-event', 'title': 'Public', 'status': 'published'},
          {'id': 'draft-event', 'title': 'Draft', 'status': 'draft'},
        ],
        'pagination': {'hasMore': true},
      });
    }));

    final page = await BackendApiService().listInstitutionProgramme(
      'institution-1',
      offset: 2,
    );
    expect(page!.events.map((event) => event.id), ['public-event']);
    expect(page.nextOffset, 4);
  });

  test('institution programme distinguishes an empty list from a 404 and 502',
      () async {
    final api = BackendApiService();
    api.setHttpClient(MockClient((_) async => _json({
          'success': true,
          'events': [],
          'pagination': {'hasMore': false},
        })));
    final empty = await api.listInstitutionProgramme('institution-1');
    expect(empty!.events, isEmpty);
    expect(empty.nextOffset, isNull);

    api.setHttpClient(MockClient((_) async => _json({}, 404)));
    expect(await api.listInstitutionProgramme('institution-1'), isNull);

    api.setHttpClient(MockClient((_) async => _json({}, 502)));
    await expectLater(
        api.listInstitutionProgramme('institution-1'), throwsStateError);
  });
}
