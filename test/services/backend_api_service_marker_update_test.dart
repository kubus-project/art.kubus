import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/services/telemetry/contribution_type.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingTelemetry implements TelemetryService {
  final List<ContributionType> started = <ContributionType>[];
  final List<ContributionType> published = <ContributionType>[];

  @override
  Future<void> trackContributionStarted(
      {required ContributionType type}) async {
    started.add(type);
    throw StateError('telemetry unavailable');
  }

  @override
  Future<void> trackSuccessfulContribution(ContributionType type) async {
    published.add(type);
    throw StateError('telemetry unavailable');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _markerPayload({
  String name = 'Updated',
  String description = 'desc',
  double latitude = 46.05,
  double longitude = 14.5,
  String markerType = 'artwork',
  String category = 'General',
  bool isPublic = true,
  bool isActive = true,
  bool requiresProximity = true,
  double activationRadius = 50,
  Map<String, dynamic>? metadata,
}) {
  return <String, dynamic>{
    'id': 'm1',
    'name': name,
    'description': description,
    'latitude': latitude,
    'longitude': longitude,
    'markerType': markerType,
    'type': 'geolocation',
    'category': category,
    'metadata': metadata ?? const <String, dynamic>{},
    'activationRadius': activationRadius,
    'requiresProximity': requiresProximity,
    'createdAt': DateTime.utc(2025, 1, 1).toIso8601String(),
    'createdBy': 'wallet_1',
    'isPublic': isPublic,
    'isActive': isActive,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('marker data wins for an HTTP read and meta for a socket event',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    final payload = <String, dynamic>{
      ..._markerPayload(metadata: <String, dynamic>{'subjectId': 'metadata'}),
      'meta': <String, dynamic>{'subjectId': 'meta'},
      'marker_data': <String, dynamic>{'subjectId': 'marker-data'},
    };
    api.setHttpClient(MockClient(
      (_) async =>
          http.Response(jsonEncode(<String, dynamic>{'data': payload}), 200),
    ));
    final service = MapMarkerService.createForTest(
      backendApiService: api,
      telemetryService: _RecordingTelemetry(),
    );

    final read = await api.getArtMarkerOrThrow('m1');
    final pushed = service.onMarkerCreated.first;
    service.debugHandleSocketMarker(payload);

    expect(read?.subjectId, 'marker-data');
    expect((await pushed).subjectId, 'meta');
  });

  test(
      'marker create and failure keep contribution events when analytics fails',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    final telemetry = _RecordingTelemetry();
    var createCalls = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'POST' && request.url.path == '/api/art-markers') {
        createCalls += 1;
        if (createCalls == 1) {
          return http.Response(
            jsonEncode(<String, dynamic>{'data': _markerPayload()}),
            201,
          );
        }
        return http.Response('failed', 500);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/art-markers/mine') {
        return http.Response('{"data":[]}', 200);
      }
      return http.Response('unexpected ${request.url.path}', 500);
    }));
    final service = MapMarkerService.createForTest(
      backendApiService: api,
      telemetryService: telemetry,
    );

    final created = await service.createMarker(
      location: const LatLng(46.05, 14.5),
      title: 'Wall piece',
      description: 'description',
      type: ArtMarkerType.artwork,
    );
    final failed = await service.createMarker(
      location: const LatLng(46.06, 14.51),
      title: 'Unconfirmed piece',
      description: 'description',
      type: ArtMarkerType.artwork,
    );
    await Future<void>.delayed(Duration.zero);

    expect(created?.id, 'm1');
    expect(failed, isNull);
    expect(telemetry.started, <ContributionType>[
      ContributionType.marker,
      ContributionType.marker,
    ]);
    expect(telemetry.published, <ContributionType>[ContributionType.marker]);
  });

  test('a refused conversation avatar upload is retried with the same file',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    final requests = <http.Request>[];
    const saved = <String, dynamic>{'success': true, 'avatarUrl': '/a.png'};
    const bytes = <int>[0, 13, 10, 255];

    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      return requests.length == 1
          ? http.Response('failed', 500)
          : http.Response(jsonEncode(saved), 201);
    }));

    final result = await api.uploadConversationAvatar(
      'conversation-1',
      bytes,
      'avatar.png',
      'image/png',
      compress: false,
    );

    expect(result, saved);
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/messages/conversation-1/avatar');
      expect(request.headers['Authorization'], 'Bearer token');
      final body = latin1.decode(request.bodyBytes);
      final start = body.indexOf('\r\n\r\n');
      final headers = body.substring(0, start);
      expect(headers, contains('name="file"; filename="avatar.png"'));
      expect(headers, contains('content-type: image/png'));
      expect(
        body.substring(start + 4, body.lastIndexOf('\r\n--')).codeUnits,
        bytes,
      );
    }
  });

  test('a conversation avatar answer that cannot be read is a failure',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    var requests = 0;
    api.setHttpClient(MockClient((_) async {
      requests++;
      return http.Response('not json', 201);
    }));

    final result = await api.uploadConversationAvatar(
      'conversation-1',
      const <int>[1],
      'avatar.png',
      'image/png',
      compress: false,
    );

    expect(result['success'], isFalse);
    expect(requests, 1);
  });

  test('people page reads share only within the same direction', () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    final responseGate = Completer<http.Response>();
    final bothRequests = Completer<void>();
    final requests = <http.Request>[];

    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (requests.length == 2) bothRequests.complete();
      return responseGate.future;
    }));

    final first =
        api.getFollowers(walletAddress: 'person-1', page: 2, limit: 2);
    final sameDirection =
        api.getFollowers(walletAddress: 'person-1', page: 2, limit: 2);
    final otherDirection =
        api.getFollowing(walletAddress: 'person-1', page: 2, limit: 2);
    await bothRequests.future;

    expect(requests, hasLength(2));
    expect(requests.map((request) => request.method), everyElement('GET'));
    expect(
      requests.map((request) => request.url.path).toSet(),
      <String>{
        '/api/community/followers/person-1',
        '/api/community/following/person-1',
      },
    );
    expect(requests.map((request) => request.url.queryParameters['offset']),
        everyElement('2'));

    responseGate.complete(http.Response('{"data":[]}', 200));
    await Future.wait(<Future<List<Map<String, dynamic>>>>[
      first,
      sameDirection,
      otherDirection,
    ]);
  });

  test('people page keeps the released page and limit clamps', () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');
    addTearDown(() => api.setHttpClient(http.Client()));
    Uri? requestedUri;
    api.setHttpClient(MockClient((request) async {
      requestedUri = request.url;
      return http.Response('{"data":[]}', 200);
    }));

    await api.getFollowers(walletAddress: 'person-1', page: 0, limit: 500);

    expect(requestedUri?.queryParameters['limit'], '200');
    expect(requestedUri?.queryParameters['offset'], '0');
  });

  test(
      'updateArtMarkerRecord treats 204 as success and resolves marker via GET fallback',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');

    int putCalls = 0;
    int getCalls = 0;

    api.setHttpClient(MockClient((request) async {
      if (request.method.toUpperCase() == 'PUT' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        putCalls += 1;
        return http.Response('', 204);
      }

      if (request.method.toUpperCase() == 'GET' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        getCalls += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': _markerPayload(name: 'New'),
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Unexpected request', 500);
    }));

    final updated =
        await api.updateArtMarkerRecord('m1', <String, dynamic>{'name': 'New'});

    expect(updated, isNotNull);
    expect(updated!.name, 'New');
    expect(putCalls, 1);
    expect(getCalls, 1);
  });

  test(
      'updateArtMarkerRecord falls back to GET when 200 response has no marker payload',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');

    int putCalls = 0;
    int getCalls = 0;

    api.setHttpClient(MockClient((request) async {
      if (request.method.toUpperCase() == 'PUT' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        putCalls += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'message': 'updated'}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.method.toUpperCase() == 'GET' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        getCalls += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': _markerPayload(name: 'New'),
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Unexpected request', 500);
    }));

    final updated =
        await api.updateArtMarkerRecord('m1', <String, dynamic>{'name': 'New'});

    expect(updated, isNotNull);
    expect(updated!.name, 'New');
    expect(putCalls, 1);
    expect(getCalls, 1);
  });

  test('updateArtMarkerRecord accepts full marker payload from PUT response',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');

    int putCalls = 0;
    int getCalls = 0;
    final updates = <String, dynamic>{
      'name': 'Edited marker',
      'description': 'Edited description',
      'category': 'Event',
      'latitude': 46.11,
      'longitude': 14.66,
      'markerType': 'event',
      'isPublic': false,
      'isActive': false,
      'requiresProximity': false,
      'activationRadius': 75,
      'metadata': <String, dynamic>{'subjectType': 'event'},
    };

    api.setHttpClient(MockClient((request) async {
      if (request.method.toUpperCase() == 'PUT' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        putCalls += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': _markerPayload(
              name: 'Edited marker',
              description: 'Edited description',
              latitude: 46.11,
              longitude: 14.66,
              markerType: 'event',
              category: 'Event',
              isPublic: false,
              isActive: false,
              requiresProximity: false,
              activationRadius: 75,
              metadata: <String, dynamic>{'subjectType': 'event'},
            ),
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      if (request.method.toUpperCase() == 'GET' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        getCalls += 1;
        return http.Response('Unexpected fallback', 500);
      }

      return http.Response('Unexpected request', 500);
    }));

    final updated = await api.updateArtMarkerRecord('m1', updates);

    expect(updated, isNotNull);
    expect(updated!.name, 'Edited marker');
    expect(updated.description, 'Edited description');
    expect(updated.position.latitude, 46.11);
    expect(updated.position.longitude, 14.66);
    expect(updated.category, 'Event');
    expect(updated.isPublic, isFalse);
    expect(updated.isActive, isFalse);
    expect(updated.requiresProximity, isFalse);
    expect(updated.activationRadius, 75);
    expect(updated.metadata?['subjectType'], 'event');
    expect(putCalls, 1);
    expect(getCalls, 0);
  });

  test(
      'updateArtMarkerRecord throws when authoritative read does not reflect requested updates',
      () async {
    final api = BackendApiService();
    api.setAuthTokenForTesting('token');

    int putCalls = 0;
    int getCalls = 0;

    api.setHttpClient(MockClient((request) async {
      if (request.method.toUpperCase() == 'PUT' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        putCalls += 1;
        return http.Response('', 204);
      }

      if (request.method.toUpperCase() == 'GET' &&
          request.url.path.endsWith('/api/art-markers/m1')) {
        getCalls += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': _markerPayload(name: 'StaleName'),
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }

      return http.Response('Unexpected request', 500);
    }));

    await expectLater(
      api.updateArtMarkerRecord('m1', <String, dynamic>{'name': 'New'}),
      throwsA(isA<BackendApiRequestException>()),
    );
    expect(putCalls, 1);
    expect(getCalls, 1);
  });
}
