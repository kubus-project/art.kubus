import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_programme.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _venue = '98cd5f6f-7a0a-4306-a25e-08e292d647a1';
const _other = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
const _first = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
const _second = 'a6efce55-ed20-494a-a40f-67cbe051c8c9';
const _name = 'Galerie Lisa Kandlhofer';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {
      'content-type': 'application/json',
      'cache-control': 'private, no-store'
    });

Map<String, Object> _show(String id, String title) => {
      'id': id,
      'title': title,
      'type': 'exhibition',
      'startsOn': '2020-06-10',
      'endsOn': '2099-12-17',
      'scheduleStatus': 'scheduled',
    };

http.Response _programme(String id, List<Object> items) => _json({
      'success': true,
      'data': {
        'venues': [
          {
            'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
            'institutionId': id,
            'name': _name,
            'lat': 48.2,
            'lng': 16.37,
            'items': items,
          },
        ],
      },
    });

final _requests = <http.Request>[];

Future<void> _pump(
  WidgetTester tester,
  Future<http.Response> Function(String) programme, {
  String locale = 'en',
  Widget? child,
  http.Response? venueEvents,
  http.Response? gallery,
}) async {
  _requests.clear();
  BackendApiService().setHttpClient(MockClient((request) async {
    _requests.add(request);
    final path = request.url.path;
    if (path == '/api/public-map/venues') {
      return programme(request.url.queryParameters['institutionId']!);
    }
    if (path == '/api/institutions') {
      return _json({
        'success': true,
        'institutions': [
          for (final id in [_venue, _other])
            {
              'id': id,
              'name': id == _venue ? _name : 'Other gallery',
              'type': 'gallery',
              'kind': 'gallery',
              'address': 'Vienna',
              'description': 'Venue description',
              'contactEmail': '',
              'website': '',
              'stats': {
                'totalVisitors': 0,
                'activeEvents': 0,
                'artworkViews': 0,
                'revenue': 0,
                'visitorGrowth': 0,
                'revenueGrowth': 0
              },
              'latitude': 48.2,
              'longitude': 16.37,
              'createdAt': '2026-07-01T10:00:00Z'
            },
        ]
      });
    }
    if (path == '/api/institutions/$_venue/gallery') {
      return gallery ??
          _json({
            'success': true,
            'data': {
              'source': 'postgresql',
              'automatic': true,
              'layout': {
                'schemaVersion': 1,
                'mode': 'wall',
                'artworkOrder': [],
                'artworkSizes': {},
                'sectionOrder': ['visit', 'artworks'],
                'hiddenSections': [],
              },
              'items': [],
            },
          });
    }
    if (path == '/api/institutions/$_venue/events' && venueEvents != null) {
      return venueEvents;
    }
    if (path.endsWith('/events')) {
      return _json({
        'success': true,
        'events': [],
        'pagination': {'hasMore': false}
      });
    }
    return _json({'success': false}, 404);
  }));
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(tester,
      size: const Size(350, 800),
      locale: Locale(locale),
      child: child ?? const InstitutionDetailScreen(institutionId: _venue));
  await tester.pump();
  await tester.pump();
  if (child == null) {
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -600));
  }
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  await tester.pump();
  FlutterError.onError = prior;
  expect(errors, isEmpty);
}

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setAuthTokenForTesting(null);
  });
  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets(
      'a venue with zero events opens the selected active exhibition by id',
      (tester) async {
    await _pump(
        tester,
        (id) async => _programme(id, [
              _show(_first, 'First room'),
              _show(_second, 'Second room'),
            ]));
    expect(
        _requests.any((r) => r.url.path == '/api/institutions/$_venue/events'),
        isTrue);
    // Packet 3.1: the programme reads "On now" and "Coming up".
    expect(find.text('On now'), findsOneWidget);
    expect(find.text('No upcoming events'), findsNothing);
    expect(find.text('Coming up'), findsNothing);
    expect(find.text('No artworks to display.'), findsNothing);
    expect(find.text('Gallery unavailable.'), findsNothing);
    expect(find.text('Gallery'), findsOneWidget,
        reason: 'Only the venue kind remains');
    expect(find.text('First room'), findsOneWidget);
    expect(find.text('Second room'), findsOneWidget);
    final venue =
        _requests.singleWhere((r) => r.url.path == '/api/public-map/venues');
    expect(venue.url.queryParameters, {'institutionId': _venue});
    expect(venue.headers['authorization'], isNull);
    expect(_requests.any((r) => r.url.path == '/api/exhibitions'), isFalse);
    await tester.ensureVisible(find.text('Second room'));
    await tester.pump();
    await tester.tap(find.text('Second room'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
        tester
            .widget<ExhibitionDetailScreen>(find.byType(ExhibitionDetailScreen))
            .exhibitionId,
        _second);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DesktopSubScreen), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(find.byType(KubusBackSquare), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);

    tester.view.physicalSize = const Size(350, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DesktopSubScreen), findsNothing);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    // The detail's collaborators panel probes credential storage for one second.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ExhibitionDetailScreen), findsNothing);
    expect(find.byType(InstitutionDetailScreen), findsOneWidget);
  });

  testWidgets(
      'only public current and upcoming shows at this venue appear in Slovenian',
      (tester) async {
    await _pump(
        tester,
        (id) async => _programme(id, [
              {..._show(_first, 'Future room'), 'startsOn': '2099-12-10'},
              {..._show(_second, 'Past'), 'endsOn': '2020-06-11'},
              {
                ..._show(_second, 'Private'),
                'type': ' Exhibition ',
                'visibility': 'private'
              },
              {..._show(_second, 'Draft'), 'status': 'draft'},
              {..._show(_second, 'Unlinked'), 'venueInstitutionId': null},
              {..._show(_second, 'Elsewhere'), 'venueInstitutionId': _other},
              {..._show(_second, 'Cancelled'), 'scheduleStatus': 'cancelled'},
              {..._show(_second, 'Event'), 'type': 'event'},
            ]),
        locale: 'sl');
    // With nothing on now the page's word says what is coming (R77).
    expect(
        find.byWidgetPredicate(
            (w) => w is KubusSquareTitle && w.title.startsWith('Kmalu')),
        findsOneWidget);
    expect(find.text('Kmalu'), findsNothing);
    expect(find.text('Future room'), findsOneWidget);
    for (final title in [
      'Past',
      'Private',
      'Draft',
      'Unlinked',
      'Elsewhere',
      'Cancelled',
      'Event'
    ]) {
      expect(find.text(title), findsNothing);
    }
  });

  testWidgets('empty public venue response has no exhibition section or retry',
      (tester) async {
    await _pump(
        tester,
        (id) async => _json({
              'success': true,
              'data': {'venues': []}
            }));
    expect(
        _requests
            .where((r) => r.url.path == '/api/institutions/$_venue/events'),
        hasLength(1));
    expect(find.text('No upcoming events'), findsNothing);
    expect(find.text('On now'), findsNothing);
    expect(find.text('Coming up'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('both venue programmes follow the description', (tester) async {
    await _pump(
        tester, (id) async => _programme(id, [_show(_first, 'Show title')]),
        venueEvents: _json({
          'success': true,
          'events': [
            {
              'id': 'e1',
              'status': 'published',
              'title': 'Artist talk',
              'startsAt': '2099-12-10T12:00:00Z'
            }
          ],
          'pagination': {'hasMore': false}
        }));
    // Packet 3.1: the description is read before the programme.
    final description = tester.getBottomLeft(find.text('Venue description')).dy;
    expect(tester.getTopLeft(find.text('Show title')).dy,
        greaterThan(description));
    expect(tester.getTopLeft(find.text('Artist talk')).dy,
        greaterThan(description));
  });

  testWidgets('failed programme reads remain visible with retry',
      (tester) async {
    await _pump(tester, (id) async => _programme(id, []),
        gallery: _json({'success': false}, 503),
        venueEvents: _json({'success': false}, 503));
    // R61: one failure line and one Retry for the programme; it names what did
    // not load. The exhibitions answered with none.
    expect(find.text('Events did not load.'), findsOneWidget);
    // R69: the works that did not load say so, with their own Retry.
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Coming up'), findsNothing);
    expect(find.text('Retry'), findsNWidgets(2));
    expect(find.text('Gallery unavailable.'), findsNothing);
  });

  testWidgets('a failed read retries only shows and rejects a different venue',
      (tester) async {
    var reads = 0;
    await _pump(
        tester,
        (id) async => switch (++reads) {
              1 => _json({'success': false}, 502),
              2 => _programme(_other, [_show(_first, 'Wrong venue')]),
              _ => _programme(id, [_show(_second, 'Recovered')]),
            });
    for (var i = 0; i < 2; i++) {
      expect(find.text('Exhibitions did not load.'), findsOneWidget);
      expect(find.text('Wrong venue'), findsNothing);
      await tester.ensureVisible(find.text('Retry'));
      await tester.pump();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
    }
    expect(find.text('Recovered'), findsOneWidget);
    expect(
        _requests
            .where((r) => r.url.path == '/api/institutions/$_venue/events'),
        hasLength(1));
  });

  testWidgets('a late response cannot replace the next venue programme',
      (tester) async {
    final old = Completer<http.Response>();
    final selected = ValueNotifier(_venue);
    addTearDown(selected.dispose);
    await _pump(
        tester,
        (id) async => id == _venue
            ? old.future
            : _programme(id, [_show(_second, 'New room')]),
        child: Scaffold(
            body: ValueListenableBuilder<String>(
          valueListenable: selected,
          builder: (context, id, _) =>
              VenueProgramme(institutionId: id, events: false),
        )));
    selected.value = _other;
    await tester.pump();
    await tester.pump();
    old.complete(_programme(_venue, [_show(_first, 'Stale')]));
    await tester.pump();
    await tester.pump();
    expect(find.text('New room'), findsOneWidget);
    expect(find.text('Stale'), findsNothing);
  });
}
