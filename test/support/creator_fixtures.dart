import 'dart:convert';

import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The server the creator tests talk to: one institution, one stored event.
const creatorToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const creatorInstitution = <String, Object?>{
  'id': 'inst-x',
  'name': 'Kubus Gallery',
  'type': 'gallery',
  'description': 'A gallery.',
  'address': 'Main Street',
  'contactEmail': 'hello@example.org',
  'website': 'https://example.org',
  'imageUrls': <String>[],
  'stats': {
    'totalVisitors': 0,
    'activeEvents': 0,
    'artworkViews': 0,
    'revenue': 0,
    'visitorGrowth': 0,
    'revenueGrowth': 0,
  },
  'latitude': 46.0511,
  'longitude': 14.5051,
  'isVerified': true,
  'createdAt': '2026-07-01T10:00:00.000Z',
};

const creatorStoredEvent = <String, Object?>{
  'id': 'event-9',
  'title': 'Sound walk',
  'description': 'Outside',
  'locationName': 'Tivoli',
  'lat': 46.06,
  'lng': 14.49,
  'status': 'published',
  'myRole': 'owner',
  'startsAt': '2027-05-01T10:00:00.000Z',
  'endsAt': '2027-05-01T12:00:00.000Z',
  'eventType': 'talk',
  'category': 'digital_art',
  'capacity': 30,
};

/// Installs the server for one test; [writes] collects what was sent.
void installCreatorServer({List<Map<String, dynamic>>? writes}) {
  BackendApiService()
      .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
  BackendApiService().setAuthTokenForTesting(creatorToken);
  BackendApiService().setHttpClient(MockClient((request) async {
    const json = {'content-type': 'application/json'};
    final path = request.url.path;
    if (path == '/api/institutions') {
      return http.Response(
          jsonEncode({
            'success': true,
            'institutions': [creatorInstitution],
          }),
          200,
          headers: json);
    }
    Object data = {'events': <Object>[], 'exhibitions': <Object>[]};
    if (request.method == 'POST' && path == '/api/upload') {
      data = {'relativeUrl': '/uploads/artworks/cover.png'};
    } else if (request.method == 'POST' && path == '/api/artworks') {
      data = {'id': 'made-1', 'title': 'Field', 'isPublic': true};
    } else if (request.method == 'POST' && path == '/api/exhibitions') {
      data = {
        'exhibition': {
          ...jsonDecode(request.body) as Map<String, dynamic>,
          'id': 'show-1',
          'myRole': 'owner',
        }
      };
    } else if (request.method == 'POST' && path == '/api/events' ||
        request.method == 'PUT' && path.startsWith('/api/events/')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      writes?.add(body);
      data = {
        'event': {...creatorStoredEvent, ...body, 'id': 'event-9'}
      };
    } else if (path == '/api/events/event-9') {
      data = {'event': creatorStoredEvent};
    } else if (path.endsWith('/poap')) {
      data = {'poap': null};
    }
    return http.Response(jsonEncode({'success': true, 'data': data}), 200,
        headers: json);
  }));
  addTearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
}

/// A loading drawing may stand, so the pumps are counted.
Future<void> settleCreator(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> pressInCreator(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  // A focused field may still be scrolling itself into view.
  await settleCreator(tester);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleCreator(tester);
}
