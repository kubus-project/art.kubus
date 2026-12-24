import 'dart:convert';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';

/// The event creator keeps every field, never moves a pin on its own, and one
/// form makes at most one event.
const _token = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _institution = {
  'id': 'inst-x',
  'name': 'Kubus Gallery',
  'type': 'gallery',
  'description': 'Institution',
  'address': 'Main Street',
  'contactEmail': 'hello@example.com',
  'website': 'https://example.com',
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

const _stored = <String, Object?>{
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
  'priceAmount': 12.5,
  'priceCurrency': 'EUR',
  'isFree': false,
  'registrationUrl': 'https://example.org/sign-up',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final writes = <(String, Map<String, dynamic>)>[];

  setUp(() {
    writes.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    BackendApiService().setAuthTokenForTesting(_token);
    BackendApiService().setHttpClient(MockClient((request) async {
      Object data = {'events': <Object>[]};
      if (request.url.path == '/api/institutions') {
        return http.Response(
            jsonEncode({
              'success': true,
              'institutions': [_institution],
            }),
            200,
            headers: const {'content-type': 'application/json'});
      }
      if (request.method == 'POST' && request.url.path == '/api/events' ||
          request.method == 'PUT' &&
              request.url.path.startsWith('/api/events/')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add((request.method, body));
        data = {
          'event': {..._stored, ...body, 'id': 'event-9'}
        };
      } else if (request.url.path.endsWith('/exhibitions')) {
        data = {'exhibitions': <Object>[]};
      } else if (request.url.path.endsWith('/poap')) {
        data = {'poap': null};
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: const {'content-type': 'application/json'});
    }));
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> open(WidgetTester tester, {KubusEvent? event}) async {
    final institutions = InstitutionProvider();
    await institutions.initialize();
    final verification = await readyVerificationProvider(
        verificationState(institutionIds: ['inst-x']));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(390, 2400),
      extraProviders: [
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
            value: verification),
        ChangeNotifierProvider<EventsProvider>.value(value: EventsProvider()),
      ],
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => EventCreator(initialEvent: event))),
          child: const Text('before'),
        ),
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await tester.tap(find.text('before'));
    await settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    // A focused field may still be scrolling itself into view.
    await settle(tester);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Finder key(String name) => find.byKey(Key(name));
  Finder within(String name) =>
      find.descendant(of: key(name), matching: find.byType(EditableText));

  testWidgets('an edit keeps the pin and sends only what changed',
      (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    expect(find.text('30'), findsOneWidget);
    expect(find.text('https://example.org/sign-up'), findsOneWidget);
    await tester.enterText(within('event_capacity'), '40');
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    final (method, body) = writes.single;
    expect(method, 'PUT');
    expect(body['capacity'], 40);
    for (final untouched in [
      'lat',
      'lng',
      'startsAt',
      'eventType',
      'category',
      'priceAmount',
      'priceCurrency',
      'isFree',
      'registrationUrl',
    ]) {
      expect(body, isNot(contains(untouched)), reason: untouched);
    }
    expect(find.text('Event updated'), findsOneWidget);
  });

  testWidgets('free entry clears a stored price', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('event_free'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));

    final body = writes.single.$2;
    expect(body['isFree'], isTrue);
    expect(body, containsPair('priceAmount', null));
    expect(body, isNot(contains('priceCurrency')));
  });

  testWidgets('a link that is not https stays on its step', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await tester.enterText(within('event_link'), 'http://example.org');
    await press(tester, key('creator_next'));
    expect(find.text('Use a public link that starts with https://.'),
        findsOneWidget);
    expect(key('event_link'), findsOneWidget);
    expect(writes, isEmpty);
  });

  testWidgets('typed input is not lost without a question', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    await press(tester, key('creator_close'));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await press(tester, find.text('Leave'));
    expect(find.text('before'), findsOneWidget);
  });

  testWidgets('an untouched edit leaves without a question', (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_close'));
    expect(find.text('before'), findsOneWidget);
  });

  testWidgets('after a save the form edits that event, and another is empty',
      (tester) async {
    await open(tester, event: KubusEvent.fromJson(_stored));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    await press(tester, find.text('Edit event'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_next'));
    await press(tester, key('creator_publish'));
    expect(writes.map((w) => w.$1), ['PUT', 'PUT']);
  });

  test('the model keeps the stored facts and names them rightly', () {
    final event = KubusEvent.fromJson(_stored);
    final again = KubusEvent.fromJson(event.toJson()).copyWith(title: 'x');
    expect(again.capacity, 30);
    expect(again.priceAmount, 12.5);
    expect(again.priceCurrency, 'EUR');
    expect(again.isFree, isFalse);
    expect(again.registrationUrl, 'https://example.org/sign-up');
    final shown = Event.fromKubusEvent(event);
    expect(shown.type, EventType.talk);
    expect(shown.category, EventCategory.digital);
    expect(shown.capacity, 30);
    expect(KubusEvent.fromJson({'id': 'e'}).isFree, isNull);
  });
}
