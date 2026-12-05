import 'dart:convert';

import 'package:art_kubus/services/walking_directions_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _origin = LatLng(46.05000, 14.50000);
const _east = LatLng(46.05000, 14.50100);
const _destination = LatLng(46.05100, 14.50100);

final _firstParty = Uri.parse('https://first-party.test/api/walking-graph');
const _external = 'https://overpass.test/api/interpreter';

List<int> _body(String text) => utf8.encode(text);

http.Response _refusal(int status, String errorCode,
        {bool retryable = false}) =>
    http.Response(
      jsonEncode(<String, Object>{
        'errorCode': errorCode,
        'retryable': retryable,
      }),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

http.Response _graph() => http.Response(
      jsonEncode(<String, Object>{
        'elements': <Map<String, Object>>[
          <String, Object>{
            'type': 'node',
            'id': 1,
            'lat': _origin.latitude,
            'lon': _origin.longitude,
          },
          <String, Object>{
            'type': 'node',
            'id': 2,
            'lat': _east.latitude,
            'lon': _east.longitude,
          },
          <String, Object>{
            'type': 'node',
            'id': 3,
            'lat': _destination.latitude,
            'lon': _destination.longitude,
          },
          <String, Object>{
            'type': 'way',
            'id': 10,
            'nodes': <int>[1, 2, 3],
            'tags': <String, String>{'highway': 'footway'},
          },
        ],
      }),
      200,
    );

WalkingDirectionsService _service(
  http.Client client, {
  Iterable<String>? endpoints = const <String>[_external],
}) =>
    WalkingDirectionsService(
      client: client,
      firstPartyEndpoint: _firstParty,
      endpoints: endpoints,
      minimumRequestInterval: Duration.zero,
      maximumSnapDistanceMeters: 300,
    );

void main() {
  group('parseWalkingGraphErrorCode', () {
    test('reads the out-of-coverage code', () {
      expect(
        parseWalkingGraphErrorCode(_body(
          '{"errorCode":"WALKING_GRAPH_OUT_OF_COVERAGE","retryable":false}',
        )),
        WalkingGraphErrorCode.outOfCoverage,
      );
    });

    test('reads the unavailable and busy codes', () {
      expect(
        parseWalkingGraphErrorCode(_body(
          '{"errorCode":"WALKING_GRAPH_UNAVAILABLE","retryable":true,'
          '"retryAfterSeconds":15}',
        )),
        WalkingGraphErrorCode.unavailable,
      );
      expect(
        parseWalkingGraphErrorCode(
          _body('{"errorCode":"WALKING_GRAPH_BUSY"}'),
        ),
        WalkingGraphErrorCode.busy,
      );
    });

    test('an unknown code is unknown', () {
      expect(
        parseWalkingGraphErrorCode(_body('{"errorCode":"SOMETHING_NEW"}')),
        WalkingGraphErrorCode.unknown,
      );
    });

    test('a missing or non-string code is unknown', () {
      expect(parseWalkingGraphErrorCode(_body('{}')),
          WalkingGraphErrorCode.unknown);
      expect(
        parseWalkingGraphErrorCode(_body('{"errorCode":422}')),
        WalkingGraphErrorCode.unknown,
      );
    });

    test('a malformed or non-object body is unknown and never throws', () {
      expect(parseWalkingGraphErrorCode(null), WalkingGraphErrorCode.unknown);
      expect(parseWalkingGraphErrorCode(const <int>[]),
          WalkingGraphErrorCode.unknown);
      expect(parseWalkingGraphErrorCode(_body('not json {')),
          WalkingGraphErrorCode.unknown);
      expect(parseWalkingGraphErrorCode(_body('[1,2,3]')),
          WalkingGraphErrorCode.unknown);
      expect(
          parseWalkingGraphErrorCode(_body('"WALKING_GRAPH_OUT_OF_COVERAGE"')),
          WalkingGraphErrorCode.unknown);
      expect(parseWalkingGraphErrorCode(const <int>[0xff, 0xfe, 0x00]),
          WalkingGraphErrorCode.unknown);
    });
  });

  group('WalkingDirectionsService out-of-coverage refusal', () {
    test('422 WALKING_GRAPH_OUT_OF_COVERAGE is its own non-retryable failure',
        () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        return _refusal(422, 'WALKING_GRAPH_OUT_OF_COVERAGE');
      });
      final service = _service(client);
      addTearDown(service.dispose);

      await expectLater(
        service.route(origin: _origin, destination: _destination),
        throwsA(
          isA<WalkingDirectionsException>()
              .having(
                (e) => e.type,
                'type',
                WalkingDirectionsErrorType.outOfCoverage,
              )
              .having((e) => e.statusCode, 'statusCode', 422)
              .having(
                (e) => e.isRetryableSourceFailure,
                'isRetryableSourceFailure',
                false,
              ),
        ),
      );
      // One request only: no public interpreter fallback, no second attempt.
      expect(requested, <Uri>[_firstParty]);
    });

    test('503 WALKING_GRAPH_UNAVAILABLE stays the retryable transient failure',
        () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        return _refusal(503, 'WALKING_GRAPH_UNAVAILABLE', retryable: true);
      });
      final service = _service(client, endpoints: null);
      addTearDown(service.dispose);

      await expectLater(
        service.route(origin: _origin, destination: _destination),
        throwsA(
          isA<WalkingDirectionsException>()
              .having(
                (e) => e.type,
                'type',
                WalkingDirectionsErrorType.sourceHttp,
              )
              .having((e) => e.statusCode, 'statusCode', 503)
              .having(
                (e) => e.isRetryableSourceFailure,
                'isRetryableSourceFailure',
                true,
              ),
        ),
      );
      expect(requested, <Uri>[_firstParty]);
    });

    test('503 unavailable still fails over to a configured endpoint', () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        if (request.url == _firstParty) {
          return _refusal(503, 'WALKING_GRAPH_UNAVAILABLE', retryable: true);
        }
        return _graph();
      });
      final service = _service(client);
      addTearDown(service.dispose);

      final route =
          await service.route(origin: _origin, destination: _destination);

      expect(route.points, contains(_east));
      expect(requested.map((u) => u.host), <String>[
        'first-party.test',
        'overpass.test',
      ]);
    });

    test(
        'an old backend answering 422 with another body keeps generic handling',
        () async {
      for (final response in <http.Response>[
        http.Response('', 422),
        http.Response('not json', 422),
        _refusal(422, 'SOMETHING_NEW'),
        http.Response('{"error":"out_of_coverage"}', 422),
      ]) {
        final requested = <Uri>[];
        final client = MockClient((request) async {
          requested.add(request.url);
          return response;
        });
        final service = _service(client);

        await expectLater(
          service.route(origin: _origin, destination: _destination),
          throwsA(
            isA<WalkingDirectionsException>()
                .having(
                  (e) => e.type,
                  'type',
                  WalkingDirectionsErrorType.sourceHttp,
                )
                .having((e) => e.statusCode, 'statusCode', 422),
          ),
        );
        // 422 is not retryable, so the configured endpoint is not tried.
        expect(requested, <Uri>[_firstParty]);
        service.dispose();
      }
    });

    test('the out-of-coverage code is honoured only on a 422', () async {
      final client = MockClient(
        (_) async => _refusal(503, 'WALKING_GRAPH_OUT_OF_COVERAGE'),
      );
      final service = _service(client, endpoints: null);
      addTearDown(service.dispose);

      await expectLater(
        service.route(origin: _origin, destination: _destination),
        throwsA(
          isA<WalkingDirectionsException>().having(
            (e) => e.type,
            'type',
            WalkingDirectionsErrorType.sourceHttp,
          ),
        ),
      );
    });

    test('a 422 with the code from a non-first-party endpoint is not honoured',
        () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        return _refusal(422, 'WALKING_GRAPH_OUT_OF_COVERAGE');
      });
      // No first-party endpoint: only the external interpreter is configured.
      final service = WalkingDirectionsService(
        client: client,
        endpoints: const <String>[_external],
        minimumRequestInterval: Duration.zero,
        maximumSnapDistanceMeters: 300,
      );
      addTearDown(service.dispose);

      await expectLater(
        service.route(origin: _origin, destination: _destination),
        throwsA(
          isA<WalkingDirectionsException>()
              .having(
                (e) => e.type,
                'type',
                WalkingDirectionsErrorType.sourceHttp,
              )
              .having((e) => e.statusCode, 'statusCode', 422),
        ),
      );
      expect(requested, <Uri>[Uri.parse(_external)]);
    });

    test('an oversized refusal body falls back to generic handling', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"errorCode":"WALKING_GRAPH_OUT_OF_COVERAGE","pad":"${'x' * 8192}"}',
          422,
        ),
      );
      final service = _service(client, endpoints: null);
      addTearDown(service.dispose);

      await expectLater(
        service.route(origin: _origin, destination: _destination),
        throwsA(
          isA<WalkingDirectionsException>().having(
            (e) => e.type,
            'type',
            WalkingDirectionsErrorType.sourceHttp,
          ),
        ),
      );
    });
  });
}
