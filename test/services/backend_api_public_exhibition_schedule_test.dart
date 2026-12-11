import 'dart:convert';

import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _id = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
  });

  test('public detail adapter retains civil schedule and official source',
      () async {
    late http.Request observed;
    BackendApiService().setHttpClient(MockClient((request) async {
      observed = request;
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': {
            'exhibition': {
              'id': _id,
              'title': 'Synthetic public exhibition',
              'status': 'published',
              'startsAt': null,
              'endsAt': null,
              'startsOn': '2026-11-20',
              'endsOn': '2027-01-07',
              'timeZone': 'Europe/Vienna',
              'endTimeZone': 'Europe/Vienna',
              'startPrecision': 'date',
              'endPrecision': 'date',
              'sourceUrl': 'https://museum.example/exhibitions/synthetic',
              'venueInstitution': {
                'id': 'venue-fixture',
                'name': 'Synthetic museum',
              },
            },
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }));

    final exhibition = await BackendApiService().getExhibition(_id);

    expect(observed.method, 'GET');
    expect(observed.url.path, '/api/exhibitions/$_id');
    expect(observed.headers['authorization'], isNull);
    expect(exhibition, isA<Exhibition>());
    expect(exhibition!.startSchedule?.value, DateTime.utc(2026, 11, 20));
    expect(exhibition.endSchedule?.value, DateTime.utc(2027, 1, 7));
    expect(exhibition.sourceAttribution?.sourceUrl,
        Uri.parse('https://museum.example/exhibitions/synthetic'));
  });

  test('public venue projection is anonymous and keeps exact item roster',
      () async {
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    late http.Request observed;
    BackendApiService().setHttpClient(MockClient((request) async {
      observed = request;
      return http.Response(
        jsonEncode({
          'data': {
            'venues': [
              {
                'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
                'institutionId': institutionId,
                'name': 'Bildraum 07',
                'lat': 48.207,
                'lng': 16.371,
                'items': [
                  {'id': _id, 'type': 'exhibition', 'title': 'Synthetic show'},
                ],
              },
            ],
          },
        }),
        200,
      );
    }));

    final projection =
        await BackendApiService().getPublicVenueProjection(institutionId);
    expect(observed.url.path, '/api/public-map/venues');
    expect(observed.url.queryParameters['institutionId'], institutionId);
    expect(observed.headers['authorization'], isNull);
    expect(projection?.markerId, 'a8de5833-288e-4d5a-8d0a-328b54aa218d');
    expect(projection?.items.single.id, _id);
    expect(projection?.items.single.type, 'exhibition');
  });

  test('viewport venue read is bounded and anonymous; world view is skipped',
      () async {
    late http.Request observed;
    BackendApiService().setHttpClient(MockClient((request) async {
      observed = request;
      return http.Response(
          jsonEncode({
            'data': {'venues': []}
          }),
          200);
    }));
    final result = await BackendApiService().getPublicVenueProjectionsInBounds(
      const GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7),
    );
    expect(result, isEmpty);
    expect(observed.url.queryParameters['minLat'], '45.9');
    expect(observed.url.queryParameters['limit'], '200');
    expect(observed.headers['authorization'], isNull);
    await BackendApiService()
        .getPublicVenueProjectionsInBounds(GeoBounds.world);
    expect(observed.url.queryParameters['limit'], '200');
  });

  test('a span that is the limit up to rounding is read; a real excess is not',
      () async {
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((_) async {
      requests += 1;
      return http.Response(
          jsonEncode({
            'data': {'venues': []}
          }),
          200);
    }));
    // 20.000000000000004 degrees of latitude: the limit, as floating point
    // computes it.
    await BackendApiService().getPublicVenueProjectionsInBounds(
      const GeoBounds(
          south: -33.37, west: 0, north: -33.37 + 20.000000000000004, east: 30),
    );
    expect(requests, 1, reason: 'rounding alone must not skip the read');
    await BackendApiService().getPublicVenueProjectionsInBounds(
      const GeoBounds(south: 30, west: 0, north: 50.01, east: 30),
    );
    await BackendApiService().getPublicVenueProjectionsInBounds(
      const GeoBounds(south: 30, west: 0, north: 50, east: 30.01),
    );
    expect(requests, 1, reason: 'a real excess is still world scale');
  });

  test('viewport read surfaces temporary HTTP failures for caller retry',
      () async {
    BackendApiService().setHttpClient(MockClient((_) async =>
        http.Response('{"error":"temporarily unavailable"}', 503)));
    await expectLater(
      BackendApiService().getPublicVenueProjectionsInBounds(
        const GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7),
      ),
      throwsA(isA<BackendApiRequestException>()),
    );
  });

  group('viewport venue read follows the pages', () {
    const area = GeoBounds(south: 45.9, west: 14.3, north: 46.2, east: 14.7);

    String uuid(int n) =>
        '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

    List<Map<String, Object?>> venues(int from, int count) => [
          for (var i = from; i < from + count; i++)
            {
              'markerId': uuid(i),
              'institutionId': uuid(100000 + i),
              'name': 'Venue $i',
              'lat': 46.0,
              'lng': 14.5,
              'items': <Object?>[],
            },
        ];

    test('a dense viewport is read page by page until it is exhausted',
        () async {
      final offsets = <String?>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        offsets.add(request.url.queryParameters['offset']);
        expect(request.url.queryParameters['limit'], '200');
        final last = offset >= 400;
        return http.Response(
          jsonEncode({
            'data': {
              'venues': venues(offset, last ? 7 : 200),
              'pagination': {
                'limit': 200,
                'offset': offset,
                'hasMore': !last,
                'nextOffset': last ? null : offset + 200,
              },
            },
          }),
          200,
        );
      }));
      final result =
          await BackendApiService().getPublicVenueProjectionsInBounds(area);
      expect(offsets, ['0', '200', '400']);
      expect(result, hasLength(407), reason: 'no venue is dropped');
    });

    test('the ceiling stops at five pages and is counted, not silent',
        () async {
      var requests = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        requests += 1;
        final offset = int.parse(request.url.queryParameters['offset']!);
        return http.Response(
          jsonEncode({
            'data': {
              'venues': venues(offset, 200),
              'pagination': {
                'limit': 200,
                'offset': offset,
                'hasMore': true,
                'nextOffset': offset + 200,
              },
            },
          }),
          200,
        );
      }));
      final before = BackendApiService().debugPublicVenueCeilingHits;
      var truncated = 0;
      final result =
          await BackendApiService().getPublicVenueProjectionsInBounds(
        area,
        onTruncated: () => truncated += 1,
      );
      expect(requests, BackendApiService.publicVenueMaxPages);
      expect(result, hasLength(1000));
      expect(BackendApiService().debugPublicVenueCeilingHits, before + 1);
      expect(truncated, 1, reason: 'the caller is told the read stopped short');
    });

    test('a read that ends by itself is not reported as truncated', () async {
      BackendApiService().setHttpClient(MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': {
              'venues': venues(0, 3),
              'pagination': {'hasMore': false, 'nextOffset': null},
            },
          }),
          200,
        );
      }));
      var truncated = 0;
      final result =
          await BackendApiService().getPublicVenueProjectionsInBounds(
        area,
        onTruncated: () => truncated += 1,
      );
      expect(result, hasLength(3));
      expect(truncated, 0);
    });

    test('a superseded viewport stops asking for further pages', () async {
      var requests = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        requests += 1;
        final offset = int.parse(request.url.queryParameters['offset']!);
        return http.Response(
          jsonEncode({
            'data': {
              'venues': venues(offset, 200),
              'pagination': {
                'limit': 200,
                'offset': offset,
                'hasMore': true,
                'nextOffset': offset + 200,
              },
            },
          }),
          200,
        );
      }));
      await BackendApiService().getPublicVenueProjectionsInBounds(
        area,
        isSuperseded: () => requests >= 2,
      );
      expect(requests, 2);
    });

    test('a response without pagination pages only while a page is full',
        () async {
      var requests = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        requests += 1;
        final offset = int.parse(request.url.queryParameters['offset']!);
        return http.Response(
          jsonEncode({
            'data': {'venues': venues(offset, offset == 0 ? 200 : 3)},
          }),
          200,
        );
      }));
      final result =
          await BackendApiService().getPublicVenueProjectionsInBounds(area);
      expect(requests, 2);
      expect(result, hasLength(203));
    });
  });
}
