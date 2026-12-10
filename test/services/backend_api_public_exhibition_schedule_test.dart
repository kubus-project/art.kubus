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
}
