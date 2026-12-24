import 'dart:convert';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../support/creator_fixtures.dart';
import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';

/// Third review of the creators: the clock a person chose is the clock every
/// page shows, nothing unchosen is saved, refusals are said in our own words
/// and boxes take what the server stores.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();

  final writes = <Map<String, dynamic>>[];
  Map<String, Object?> stored = {};
  (int, String)? refusal;

  /// What a timestamptz column in a UTC session gives back.
  String asStored(String sent) =>
      DateTime.parse(sent.endsWith('Z') ? sent : '${sent}Z')
          .toUtc()
          .toIso8601String();

  setUp(() {
    EventScheduleTime.deviceZoneForTesting = tz.getLocation('Europe/Ljubljana');
    writes.clear();
    refusal = null;
    stored = {...creatorStoredEvent};
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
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
      if (request.method == 'POST' && path == '/api/events' ||
          request.method == 'PUT' && path.startsWith('/api/events/')) {
        final refused = refusal;
        if (refused != null) {
          return http.Response(refused.$2, refused.$1, headers: json);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add(body);
        if (request.method == 'POST') {
          stored = {'id': 'event-9', 'myRole': 'owner'};
        }
        stored = {
          ...stored,
          ...body,
          for (final key in ['startsAt', 'endsAt'])
            if (body[key] != null) key: asStored(body[key] as String),
        };
        data = {'event': stored};
      } else if (path == '/api/events/event-9') {
        data = {'event': stored};
      } else if (path.endsWith('/poap')) {
        data = {'poap': null};
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: json);
    }));
  });

  tearDown(() {
    EventScheduleTime.deviceZoneForTesting = null;
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  Finder key(String name) => find.byKey(Key(name));

  Future<void> open(WidgetTester tester, Widget page) async {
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
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page)),
          child: const Text('before'),
        ),
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await tester.tap(find.text('before'));
    await settleCreator(tester);
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> next(WidgetTester tester) =>
      pressInCreator(tester, key('creator_next'));

  Future<void> publish(WidgetTester tester) =>
      pressInCreator(tester, key('creator_publish'));

  Future<void> choose<T>(WidgetTester tester, int index, T value) async {
    final box = tester
        .widgetList<CreatorPickBox<T>>(find.byType(CreatorPickBox<T>))
        .elementAt(index);
    box.onPick();
    await settleCreator(tester);
    final picker = T == DateTime
        ? find.byType(DatePickerDialog)
        : find.byType(TimePickerDialog);
    Navigator.of(tester.element(picker)).pop(value);
    await settleCreator(tester);
  }

  Finder box(String label) => find.byWidgetPredicate(
      (widget) => widget is CreatorTextBox && widget.label == label);

  Future<void> type(WidgetTester tester, String label, String text) =>
      tester.enterText(
          find.descendant(of: box(label), matching: find.byType(EditableText)),
          text);

  /// A new event up to the schedule step, with a title and a place.
  Future<void> toSchedule(WidgetTester tester) async {
    await open(tester, const EventCreator());
    await type(tester, 'Title', 'Night walk');
    await type(tester, 'Description', 'Outside.');
    await next(tester);
    await type(tester, 'Where', 'Tivoli');
  }

  String clock(WidgetTester tester, int index) => tester
      .widgetList<CreatorPickBox<TimeOfDay>>(
          find.byType(CreatorPickBox<TimeOfDay>))
      .elementAt(index)
      .text;

  Future<void> expectPublicPage(WidgetTester tester, String range) async {
    final visitor = {...stored}..remove('myRole');
    await end(tester);
    await open(
        tester,
        EventDetailScreen(
            eventId: 'event-9',
            initialEvent: KubusEvent.fromJson(visitor),
            programmePresentation: true));
    expect(find.text(range), findsOneWidget);
    await end(tester);
  }

  for (final (season, day, utcStart, utcEnd) in [
    ('summer', DateTime(2027, 5, 1), '16:00', '18:00'),
    ('winter', DateTime(2027, 1, 15), '17:00', '19:00'),
  ]) {
    testWidgets('$season: 18:00 to 20:00 reads so on every page',
        (tester) async {
      await toSchedule(tester);
      await choose<DateTime>(tester, 0, day);
      await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 18, minute: 0));
      await choose<DateTime>(tester, 1, day);
      await choose<TimeOfDay>(tester, 1, const TimeOfDay(hour: 20, minute: 0));
      await next(tester);
      await next(tester);
      // The review.
      expect(find.textContaining('6:00 PM'), findsOneWidget);
      expect(find.textContaining('8:00 PM'), findsOneWidget);
      await publish(tester);
      final date = day.toIso8601String().split('T').first;
      expect(asStored(writes.single['startsAt'] as String),
          '${date}T$utcStart:00.000Z');
      expect(asStored(writes.single['endsAt'] as String),
          '${date}T$utcEnd:00.000Z');
      // The saved page names the start.
      expect(find.textContaining('6:00 PM'), findsOneWidget);
      await expectPublicPage(tester, '6:00 PM\u20138:00 PM');

      // The editor, opened again and saved without touching the time.
      writes.clear();
      await open(
          tester, EventCreator(initialEvent: KubusEvent.fromJson(stored)));
      await next(tester);
      expect(clock(tester, 0), '6:00 PM');
      expect(clock(tester, 1), '8:00 PM');
      await next(tester);
      await tester.enterText(
          find.descendant(
              of: key('event_capacity'), matching: find.byType(EditableText)),
          '40');
      await next(tester);
      await publish(tester);
      expect(writes.single, isNot(contains('startsAt')));
      expect(writes.single, isNot(contains('endsAt')));
      await end(tester);
    });
  }

  testWidgets('an event saved the old way reads as its page does, and stays',
      (tester) async {
    // 18:00 chosen in Ljubljana was stored as 18:00 UTC.
    stored = {
      ...creatorStoredEvent,
      'startsAt': '2027-05-01T18:00:00.000Z',
      'endsAt': '2027-05-01T20:00:00.000Z',
    };
    await open(tester, EventCreator(initialEvent: KubusEvent.fromJson(stored)));
    await next(tester);
    expect(clock(tester, 0), '8:00 PM');
    await next(tester);
    await next(tester);
    await publish(tester);
    expect(writes.single, isNot(contains('startsAt')));
    expect(writes.single, isNot(contains('endsAt')));
    await expectPublicPage(tester, '8:00 PM\u201310:00 PM');
  });

  testWidgets('the maker can put an old event right', (tester) async {
    stored = {
      ...creatorStoredEvent,
      'startsAt': '2027-05-01T18:00:00.000Z',
      'endsAt': '2027-05-01T20:00:00.000Z',
    };
    await open(tester, EventCreator(initialEvent: KubusEvent.fromJson(stored)));
    await next(tester);
    await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 18, minute: 0));
    await choose<TimeOfDay>(tester, 1, const TimeOfDay(hour: 20, minute: 0));
    await next(tester);
    await next(tester);
    await publish(tester);
    await expectPublicPage(tester, '6:00 PM\u20138:00 PM');
  });

  testWidgets('a zone unknown here: form and page show the same clock',
      (tester) async {
    stored = {
      ...creatorStoredEvent,
      'startsAt': '2027-05-01T16:00:00.000Z',
      'endsAt': '2027-05-01T18:00:00.000Z',
      'timeZone': 'Europe/Nowhere',
    };
    await open(tester, EventCreator(initialEvent: KubusEvent.fromJson(stored)));
    await next(tester);
    expect(clock(tester, 0), '4:00 PM');
    expect(clock(tester, 1), '6:00 PM');
    await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 17, minute: 30));
    await next(tester);
    await next(tester);
    await publish(tester);
    expect(writes.single['startsAt'], '2027-05-01T17:30:00.000Z');
    expect(writes.single, isNot(contains('endsAt')));
    await expectPublicPage(tester, '5:30 PM\u20136:00 PM');
  });

  testWidgets('a missing time is named, and none is filled in', (tester) async {
    await toSchedule(tester);
    await next(tester);
    expect(find.text('Choose the start date.'), findsOneWidget);
    await choose<DateTime>(tester, 0, DateTime(2027, 5, 1));
    await next(tester);
    expect(find.text('Choose the start time.'), findsOneWidget);
    await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 14, minute: 0));
    await choose<DateTime>(tester, 1, DateTime(2027, 5, 1));
    await next(tester);
    expect(find.text('Choose the end time.'), findsOneWidget);
    await choose<TimeOfDay>(tester, 1, const TimeOfDay(hour: 15, minute: 0));
    // The end may be taken away again, both halves of it.
    await pressInCreator(tester, find.text('Clear').last);
    await pressInCreator(tester, find.text('Clear').last);
    await next(tester);
    expect(key('event_capacity'), findsOneWidget);
    await end(tester);
  });

  testWidgets('an event may end at no stated time', (tester) async {
    await toSchedule(tester);
    await choose<DateTime>(tester, 0, DateTime(2027, 5, 1));
    await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 14, minute: 0));
    await next(tester);
    await next(tester);
    await publish(tester);
    expect(writes.single, isNot(contains('endsAt')));
    expect(writes.single['startsAt'], '2027-05-01T12:00:00.000Z');
    await end(tester);
  });

  for (final (name, status, body, words) in [
    (
      'a refused value',
      400,
      '{"success":false,"error":"Validation failed","details":"xyzzy"}',
      'Failed to save event. Please try again.',
    ),
    (
      'an expired sign-in',
      401,
      '{"success":false,"error":"Invalid token"}',
      'Your sign-in has expired. Sign in again, then save.',
    ),
    (
      'no permission',
      403,
      '{"success":false,"error":"Insufficient permissions"}',
      'This account is not allowed to save this event.',
    ),
    (
      'too many requests',
      429,
      '{"success":false,"error":"Too many requests"}',
      'Failed to save event. Please try again.',
    ),
  ]) {
    testWidgets('$name is said in our words', (tester) async {
      refusal = (status, body);
      await open(
          tester, EventCreator(initialEvent: KubusEvent.fromJson(stored)));
      await next(tester);
      await next(tester);
      await next(tester);
      await publish(tester);
      expect(find.text(words), findsOneWidget);
      expect(find.textContaining('success'), findsNothing);
      await end(tester);
    });
  }

  testWidgets('the event boxes take what the server stores', (tester) async {
    int? limit(String label) =>
        tester.widget<CreatorTextBox>(box(label)).maxLength;
    await open(tester, const EventCreator());
    expect(limit('Title'), 255);
    await type(tester, 'Title', 'Night walk');
    await type(tester, 'Description', 'Outside.');
    await next(tester);
    expect(limit('Where'), 255);
    await type(tester, 'Where', 'Tivoli');
    await choose<DateTime>(tester, 0, DateTime(2027, 5, 1));
    await choose<TimeOfDay>(tester, 0, const TimeOfDay(hour: 14, minute: 0));
    await next(tester);
    expect(
        tester
            .widget<CreatorTextBox>(find.byKey(const Key('event_link')))
            .maxLength,
        2048);
    await pressInCreator(tester, key('event_badge'));
    expect(limit('Badge title'), 100);
    expect(limit('Badge description'), 10000);
    await end(tester);
  });
}
