import 'dart:convert';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('saved pages preserve the server row count before id filtering',
      () async {
    final service = BackendApiService();
    service.setHttpClient(MockClient((request) async {
      expect(request.url.path, '/api/saved');
      return http.Response(
        jsonEncode(<String, Object?>{
          'items': <Map<String, Object?>>[
            <String, Object?>{
              'type': 'artwork',
              'id': 'work-1',
              'savedAt': '2026-12-01T00:00:00.000Z',
            },
            <String, Object?>{
              'type': 'artwork',
              'id': '',
              'savedAt': '2026-12-01T00:00:00.000Z',
            },
          ],
          'nextCursor': 'next-page',
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));

    final page = await service.getSavedItems(
      type: SavedItemType.artwork,
      limit: 50,
    );

    expect(page.items, hasLength(1));
    expect(page.returnedCount, 2);
    expect(page.nextCursor, 'next-page');
  });
}
