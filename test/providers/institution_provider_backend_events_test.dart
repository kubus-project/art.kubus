import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('an institution read by itself stays when the general list arrives',
      () async {
    final list = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      switch (request.url.path) {
        case '/api/institutions':
          await list.future;
          return _jsonResponse({
            'institutions': [_institutionPayload(id: 'inst-1')],
          });
        case '/api/institutions/inst-far':
          return _jsonResponse(
              {'institution': _institutionPayload(id: 'inst-far')});
        default:
          return http.Response('Unexpected request ${request.url}', 500);
      }
    }));

    final provider = InstitutionProvider();
    final loading = provider.initialize();
    await pumpEventQueue();
    expect((await provider.fetchInstitution('inst-far'))?.id, 'inst-far');
    list.complete();
    await loading;

    expect(provider.getInstitutionById('inst-1'), isNotNull);
    expect(provider.getInstitutionById('inst-far'), isNotNull);
  });

  test('legacy cached institutions without dataSources are not shown offline',
      () async {
    final legacyInstitution = _institutionPayload(id: 'legacy-cached');
    expect(legacyInstitution, isNot(contains('dataSources')));
    SharedPreferences.setMockInitialValues({
      'institutions_v1': jsonEncode([legacyInstitution]),
    });
    BackendApiService().setHttpClient(MockClient((request) async {
      return http.Response('offline', 503);
    }));

    final provider = InstitutionProvider();
    await provider.initialize();

    expect(provider.getInstitutionById('legacy-cached'), isNull);
  });
}

http.Response _jsonResponse(Map<String, Object?> body) {
  return http.Response(
    jsonEncode(body),
    200,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}

Map<String, Object?> _institutionPayload({required String id}) {
  return {
    'id': id,
    'name': 'Kubus Gallery',
    'description': 'Institution',
    'type': 'gallery',
    'address': 'Main Street',
    'latitude': 46.0511,
    'longitude': 14.5051,
    'contactEmail': 'hello@example.com',
    'website': 'https://example.com',
    'imageUrls': <String>[],
    'stats': {
      'totalVisitors': 0,
      'activeEvents': 1,
      'artworkViews': 0,
      'revenue': 0,
      'visitorGrowth': 0,
      'revenueGrowth': 0,
    },
    'isVerified': true,
    'createdAt': '2026-07-01T10:00:00.000Z',
  };
}
