// What follows the venue page's opening: visit, programme, the works wall and
// the footer (0.8.10 venue packet 3.1, S2).

import 'dart:convert';

import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

const _id = '75af266c-2605-41e9-a508-49529c419116';
const _work = '22222222-2222-4222-8222-222222222222';

const _visit = ValueKey('institution-visit-section');
const _programme = ValueKey('venue-programme');
const _works = ValueKey('venue-works');
const _address = ValueKey('institution-address');

Map<String, Object?> _venue({
  bool visitor = true,
  String name = 'City Museum',
}) =>
    {
      'id': _id,
      'name': name,
      'description': 'A synthetic venue.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': 'https://example.test',
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 1204,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': false,
      'createdAt': '2026-07-01T10:00:00.000Z',
      'dataSources': [
        {
          'id': 'osm',
          'attributionLine': 'Data © OpenStreetMap contributors (ODbL)',
          'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
          'fields': ['name'],
        }
      ],
      if (visitor)
        'visitorAccess': {
          'status': 'approved',
          'sourceUrl': 'https://example.test/visit',
          'verifiedAt': '2026-11-02T12:00:00.000Z',
          'visitorInfo': {
            'openingHoursText': 'Tue-Sun 10:00-18:00',
            'admission': 'mixed',
            'accessibilityNote': 'Step-free entrance.',
          },
          'bookingUrl': 'https://example.test/book',
        },
    };

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: const {
      'content-type': 'application/json',
      'cache-control': 'private, no-store',
    });

void _install({
  required Map<String, Object?> venue,
  List<String> order = const ['visit', 'artworks'],
  List<String> hidden = const [],
  bool automatic = true,
}) {
  BackendApiService().setHttpClient(MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/institutions') {
      return _json({
        'success': true,
        'institutions': [venue],
      });
    }
    if (path == '/api/institutions/$_id/gallery') {
      return _json({
        'success': true,
        'data': {
          'source': 'postgresql',
          'automatic': automatic,
          if (!automatic) 'publishedRevision': 2,
          'layout': {
            'schemaVersion': 1,
            'mode': 'wall',
            'artworkOrder': <String>[],
            'artworkSizes': <String, String>{},
            'sectionOrder': order,
            'hiddenSections': hidden,
          },
          'items': [
            {'type': 'artwork', 'id': _work}
          ],
        },
      });
    }
    if (path == '/api/artworks/$_work') {
      return _json({
        'success': true,
        'source': 'postgresql',
        'mode': 'current-media',
        'current': true,
        'publicMediaAllowed': true,
        'data': {
          'id': _work,
          'title': 'A shown work',
          'artist': 'Synthetic artist',
          'latitude': 46.0,
          'longitude': 14.0,
        },
      });
    }
    if (path == '/api/public-map/venues') {
      return _json({
        'success': true,
        'data': {'venues': <Object>[]},
      });
    }
    return _json({
      'success': true,
      'events': [
        {
          'id': 'e1',
          'status': 'published',
          'title': 'Artist talk',
          'startsAt': '2099-12-10T12:00:00Z',
        }
      ],
      'data': {'events': <Object>[]},
      'pagination': {'hasMore': false},
    });
  }));
}

Future<List<String>> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 6000),
  double textScale = 1,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    textScale: textScale,
    child: const InstitutionDetailScreen(institutionId: _id),
  );
  FlutterError.onError = prior;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return errors;
}

double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

Finder _word(String title) =>
    find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });
  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('visit, then the programme, then the works wall', (tester) async {
    _install(venue: _venue());
    expect(await _pump(tester), isEmpty);
    expect(_top(tester, _visit), lessThan(_top(tester, _programme)));
    expect(_top(tester, _programme), lessThan(_top(tester, _works)));
    expect(_word('Visit'), findsOneWidget);
    expect(_word('Works'), findsOneWidget);
    expect(find.byType(ArtworkWall), findsOneWidget);
    expect(find.text('A shown work'), findsOneWidget);
    expect(find.text('Tue-Sun 10:00-18:00'), findsOneWidget);
    // Zeroes are left out.
    expect(find.text('1,204'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('a manager\'s reorder is honoured', (tester) async {
    _install(venue: _venue(), order: ['artworks', 'visit'], automatic: false);
    expect(await _pump(tester), isEmpty);
    expect(_top(tester, _works), lessThan(_top(tester, _visit)));
  });

  testWidgets('hidden sections leave the address and the credits',
      (tester) async {
    _install(venue: _venue(), hidden: ['visit', 'artworks'], automatic: false);
    expect(await _pump(tester), isEmpty);
    expect(find.byKey(_visit), findsNothing);
    expect(find.byType(ArtworkWall), findsNothing);
    expect(find.byKey(_address), findsOneWidget);
    expect(
        find.byKey(const ValueKey('institution-open-on-map')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('institution-data-sources')), findsOneWidget);
  });

  testWidgets('with nothing to visit the word is dropped, the place stays',
      (tester) async {
    _install(venue: _venue(visitor: false));
    expect(await _pump(tester), isEmpty);
    expect(_word('Visit'), findsNothing);
    expect(find.byKey(_address), findsOneWidget);
    expect(
        find.byKey(const ValueKey('institution-website-link')), findsOneWidget);
  });

  testWidgets('no mono caption anywhere on the page', (tester) async {
    _install(venue: _venue());
    expect(await _pump(tester), isEmpty);
    final mono = tester
        .widgetList<RichText>(find.byType(RichText))
        .where((w) => (w.text.style?.fontFamily ?? '').contains('Mono'))
        .map((w) => w.text.toPlainText())
        .toList();
    expect(mono, isEmpty);
  });

  testWidgets('320 wide at twice the text size overflows nothing',
      (tester) async {
    _install(
        venue: _venue(
            name: 'Moderna galerija in Muzej sodobne umetnosti Metelkova'));
    expect(await _pump(tester, size: const Size(320, 9000), textScale: 2),
        isEmpty);
  });
}
