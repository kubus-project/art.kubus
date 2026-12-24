// Review round 1 and the lead's pictures, event and exhibition pages.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/providers/gallery_controller.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/programme_cover.dart';
import 'package:art_kubus/widgets/common/programme_host_line.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/qa_font_loader.dart';

const _venueId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
const _eventId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
const _exhibitionId = 'b7efce55-ed20-494a-a40f-67cbe051c8c8';
const _zone = 'Europe/Ljubljana';

class _Events extends EventsProvider {
  _Events(this.record,
      {this.linked = const [],
      this.failPoap = false,
      this.failExhibitions = false});

  final KubusEvent record;
  final List<Exhibition> linked;
  final bool failPoap;
  final bool failExhibitions;

  @override
  List<KubusEvent> get events => [record];

  @override
  KubusEvent? eventById(String id) => id == record.id ? record : null;

  @override
  Future<void> recordEventView(String id, {String? source}) async {}

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      record;

  @override
  Future<EventPoapStatus?> fetchEventPoap(String id,
      {bool force = false}) async {
    if (failPoap) throw StateError('synthetic');
    return null;
  }

  @override
  List<Exhibition> exhibitionsForEvent(String id) => linked;

  @override
  Future<List<Exhibition>> loadEventExhibitions(String id,
      {bool refresh = true, int limit = 50, int offset = 0}) async {
    if (failExhibitions) throw StateError('synthetic');
    return linked;
  }
}

class _Exhibitions extends ExhibitionsProvider {
  _Exhibitions(this.record,
      {this.program = const [],
      this.failProgram = false,
      this.failPoap = false,
      this.fetchError});

  final Exhibition record;
  final List<KubusEvent> program;
  final bool failProgram;
  final bool failPoap;
  final Object? fetchError;

  @override
  List<Exhibition> get exhibitions => [record];

  @override
  Future<void> recordExhibitionView(String id, {String? source}) async {}

  @override
  List<KubusEvent> programEventsFor(String id) => program;

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async {
    if (fetchError != null) throw fetchError!;
    return record;
  }

  @override
  Future<List<KubusEvent>> listExhibitionEvents(String id,
      {bool refresh = true, int limit = 50, int offset = 0}) async {
    if (failProgram) throw StateError('synthetic');
    return program;
  }

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(String id,
      {bool force = false}) async {
    if (failPoap) throw StateError('synthetic');
    return null;
  }
}

KubusEvent _event([Map<String, Object?> extra = const {}]) =>
    KubusEvent.fromJson(<String, dynamic>{
      'id': _eventId,
      'title': 'Print evening',
      'status': 'published',
      'timeZone': _zone,
      ...extra,
    });

Exhibition _exhibition([Map<String, Object?> extra = const {}]) =>
    Exhibition.fromJson(<String, dynamic>{
      'id': _exhibitionId,
      'title': 'Quiet currents',
      'status': 'published',
      'timeZone': _zone,
      'endTimeZone': _zone,
      ...extra,
    });

UserProfile _visitorAccount() => UserProfile.fromJson(const {
      'id': 'profile-guest',
      'userId': 'account-guest',
      'displayName': 'Reader',
    });

/// The first call of each optional read waits until the test lets it fail.
class _SlowFirstEvents extends _Events {
  _SlowFirstEvents(super.record);

  final first = Completer<List<Exhibition>>();
  int calls = 0;

  @override
  Future<List<Exhibition>> loadEventExhibitions(String id,
          {bool refresh = true, int limit = 50, int offset = 0}) =>
      ++calls == 1 ? first.future : Future.value(const []);
}

class _SyncingEvents extends _Events {
  _SyncingEvents(super.record);

  @override
  bool get isRelationSyncing => true;
}

class _SyncingExhibitions extends _Exhibitions {
  _SyncingExhibitions(super.record);

  @override
  bool get isRelationSyncing => true;
}

class _SlowFirstExhibitions extends _Exhibitions {
  _SlowFirstExhibitions(super.record);

  final first = Completer<List<KubusEvent>>();
  int calls = 0;

  @override
  Future<List<KubusEvent>> listExhibitionEvents(String id,
          {bool refresh = true, int limit = 50, int offset = 0}) =>
      ++calls == 1 ? first.future : Future.value(const []);
}

void _installBackend({Map<String, Object?>? venue}) {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  BackendApiService().setHttpClient(MockClient((request) async {
    final body = request.url.path == '/api/public-map/venues'
        ? {
            'data': {
              'venues': [if (venue != null) venue],
            },
          }
        : {'success': true, 'data': <String, Object?>{}};
    return http.Response(jsonEncode(body), 200);
  }));
}

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 24; frame++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<AppLocalizations> _pump(
  WidgetTester tester,
  Widget page, {
  EventsProvider? events,
  ExhibitionsProvider? exhibitions,
  Size size = const Size(390, 2400),
  UserProfile? profile,
  Locale locale = const Locale('en'),
  VoidCallback? before,
}) async {
  tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
  addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
  before?.call();
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    signedInProfile: profile,
    extraProviders: [
      if (events != null)
        ChangeNotifierProvider<EventsProvider>.value(value: events),
      if (exhibitions != null)
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size, alwaysUse24HourFormat: true),
      child: page,
    ),
  );
  await _settle(tester);
  FlutterError.onError = handler;
  expect(errors, isEmpty);
  return AppLocalizations.of(tester.element(find.byWidget(page)))!;
}

Future<AppLocalizations> _pumpEvent(WidgetTester tester, KubusEvent record,
        {_Events? events,
        _Exhibitions? exhibitions,
        Size size = const Size(390, 2400),
        UserProfile? profile}) =>
    _pump(
      tester,
      EventDetailScreen(eventId: record.id, initialEvent: record),
      events: events ?? _Events(record),
      exhibitions: exhibitions,
      size: size,
      profile: profile,
    );

Future<AppLocalizations> _pumpExhibition(WidgetTester tester, Exhibition record,
        {_Exhibitions? exhibitions,
        Size size = const Size(390, 2400),
        UserProfile? profile,
        VoidCallback? before}) =>
    _pump(
      tester,
      ExhibitionDetailScreen(
          exhibitionId: record.id, initialExhibition: record),
      exhibitions: exhibitions ?? _Exhibitions(record),
      size: size,
      profile: profile,
      before: before,
    );

Finder _key(String value) => find.byKey(ValueKey<String>(value));

Rect _rect(WidgetTester tester, Finder finder) => tester.getRect(finder.first);

void main() {
  setUp(() {
    ProgrammeScheduleProjection.deviceOffsetAtForTesting = (_) => Duration.zero;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _installBackend();
  });
  tearDown(() {
    ProgrammeScheduleProjection.deviceOffsetAtForTesting = null;
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('1a an overnight event up to 12 hours is one evening',
      (tester) async {
    await _pumpEvent(
        tester,
        _event({
          'startsAt': '2027-03-10T19:00:00+01:00',
          'endsAt': '2027-03-11T01:00:00+01:00',
        }));
    expect(_key('public-event-day-number'), findsOneWidget);
    expect(find.text('19:00\u201301:00'), findsOneWidget);
    expect(find.text('ends Mar 11, 2027'), findsOneWidget);
    expect(_key('programme-schedule-end'), findsNothing);
    expect(find.textContaining(_zone), findsOneWidget);
  });

  for (final (name, start, end, startTime, endTime) in [
    (
      'over three days',
      '2027-03-10T10:00:00+01:00',
      '2027-03-12T18:00:00+01:00',
      '10:00',
      '18:00'
    ),
    (
      'overnight for 14 hours',
      '2027-03-10T19:00:00+01:00',
      '2027-03-11T09:00:00+01:00',
      '19:00',
      '09:00'
    ),
  ]) {
    testWidgets('1b an event $name shows two endpoints', (tester) async {
      await _pumpEvent(tester, _event({'startsAt': start, 'endsAt': end}));
      expect(_key('programme-schedule-start'), findsOneWidget);
      expect(_key('programme-schedule-end'), findsOneWidget);
      expect(tester.widget<Text>(_key('programme-schedule-start-time')).data,
          startTime);
      expect(tester.widget<Text>(_key('programme-schedule-end-time')).data,
          endTime);
      expect(find.textContaining(_zone), findsOneWidget);
    });
  }

  testWidgets('2 a date without a time shows only the large date',
      (tester) async {
    await _pumpEvent(tester, _event({'startsAt': '2027-03-10'}));
    expect(_key('public-event-day-number'), findsOneWidget);
    expect(find.textContaining('2027'), findsOneWidget,
        reason: 'the year of the large date, not the date written again');
  });

  testWidgets('2 several days without times show two endpoints',
      (tester) async {
    await _pumpEvent(
        tester, _event({'startsAt': '2027-03-10', 'endsAt': '2027-03-12'}));
    expect(_key('programme-schedule-start'), findsOneWidget);
    expect(_key('programme-schedule-end'), findsOneWidget);
    expect(_key('programme-schedule-start-time'), findsNothing);
  });

  testWidgets('3 a lone start of an exhibition is the word alone',
      (tester) async {
    await _pumpExhibition(tester,
        _exhibition({'startsOn': '2027-03-10', 'startPrecision': 'date'}));
    expect(find.text('From'), findsOneWidget);
    expect(find.textContaining('\u00b7'), findsNothing);
  });

  testWidgets('3 a lone end is the word alone on both pages', (tester) async {
    await _pumpExhibition(
        tester, _exhibition({'endsOn': '2027-03-10', 'endPrecision': 'date'}));
    expect(find.text('Until'), findsOneWidget);
    expect(find.textContaining('\u00b7'), findsNothing);
  });

  testWidgets('3 one exhibition day with only an end time says Until',
      (tester) async {
    await _pumpExhibition(
        tester,
        _exhibition({
          'startsOn': '2027-03-10',
          'startPrecision': 'date',
          'endsAt': '2027-03-10T18:00:00+01:00',
        }));
    expect(find.text('Until 18:00'), findsOneWidget);
  });

  testWidgets('3 one event day with only an end time says Until',
      (tester) async {
    await _pumpEvent(
        tester,
        _event({
          'startsAt': '2027-03-10',
          'endsAt': '2027-03-10T18:00:00+01:00',
        }));
    expect(find.text('Until 18:00'), findsOneWidget);
  });

  const venueItem = {
    'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
    'institutionId': _venueId,
    'name': 'Bildraum 07',
    'lat': 48.207,
    'lng': 16.371,
    'items': [
      {'id': _exhibitionId, 'type': 'exhibition', 'title': 'Quiet currents'},
    ],
  };
  const atVenue = {
    'venueInstitution': {'id': _venueId, 'name': 'Bildraum 07'},
    'lat': 48.2,
    'lng': 16.3,
  };

  testWidgets('4 the venue projection comes before raw coordinates',
      (tester) async {
    _installBackend(venue: venueItem);
    await _pumpExhibition(tester, _exhibition(atVenue));
    expect(_key('public-venue-map-exhibition'), findsOneWidget);
    expect(_key('exhibition-open-map'), findsNothing);
  });

  testWidgets('4 raw coordinates stay when there is no projection',
      (tester) async {
    await _pumpExhibition(tester, _exhibition(atVenue));
    expect(_key('public-venue-map-exhibition'), findsNothing);
    expect(_key('exhibition-open-map'), findsOneWidget);
  });

  testWidgets('5 event sections stand 34 px apart', (tester) async {
    final record = _event({
      'startsAt': '2027-03-10T19:00:00+01:00',
      'host': {'id': 'account-guest', 'displayName': 'Reader'},
      'sourceAttribution': {
        'label': 'museum.example',
        'sourceUrl': 'https://museum.example/a',
      },
    });
    await _pumpEvent(
      tester,
      record,
      events: _Events(record, linked: [_exhibition()], failExhibitions: false),
      profile: _visitorAccount(),
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!;
    final host = _rect(tester, find.byType(ProgrammeHostLine));
    final before = _rect(tester, _key('programme-action-row'));
    expect(host.top - before.bottom, 34, reason: 'above the host');
    final linked =
        _rect(tester, find.text(l10n.eventDetailLinkedExhibitionsTitle));
    expect(linked.top - host.bottom, 34, reason: 'above linked exhibitions');
    final tools = _rect(tester, _key('programme-event-tools'));
    final card = _rect(tester, _key('programme-linked-exhibitions'));
    expect(tools.top - card.bottom, 34, reason: 'above the tools');
    final sources = _rect(tester, _key('programme-event-sources'));
    expect(sources.top - tools.bottom, 34, reason: 'above the sources');
  });

  testWidgets('5 a failed linked badge keeps 34 px before the tools',
      (tester) async {
    final record = _event({
      'startsAt': '2027-03-10T19:00:00+01:00',
      'host': {'id': 'account-guest', 'displayName': 'Reader'},
      'sourceAttribution': {
        'label': 'museum.example',
        'sourceUrl': 'https://museum.example/a',
      },
    });
    final l10n = await _pumpEvent(
      tester,
      record,
      events: _Events(record, linked: [_exhibition()]),
      exhibitions: _Exhibitions(_exhibition(), failPoap: true),
      profile: _visitorAccount(),
    );

    expect(find.text(l10n.programmeBadgeLoadFailed), findsOneWidget);
    final tools = _rect(tester, _key('programme-event-tools'));
    final card = _rect(tester, _key('programme-linked-exhibitions'));
    expect(
      tools.top - card.bottom,
      34,
      reason: 'above the tools after failure',
    );
  });

  testWidgets('5 absent event sections take no room', (tester) async {
    final record = _event({
      'sourceAttribution': {'label': 'museum.example'},
    });
    await _pumpEvent(tester, record);
    final before = _rect(tester, _key('programme-action-row'));
    final sources = _rect(tester, _key('programme-event-sources'));
    expect(sources.top - before.bottom, 34);
  });

  testWidgets('5 exhibition host and sources stand 34 px apart',
      (tester) async {
    await _pumpExhibition(
        tester,
        _exhibition({
          'host': {'id': 'x', 'displayName': 'Reader'},
          'sourceUrl': 'https://museum.example/a',
        }));
    final host = _rect(tester, find.byType(ProgrammeHostLine));
    final row = _rect(tester, _key('programme-action-row'));
    expect(host.top - row.bottom, 34);
    final sources = _rect(tester, _key('programme-exhibition-sources'));
    expect(sources.top - host.bottom, 34);
  });

  testWidgets('7 a signed-in reader gets the panel on both pages',
      (tester) async {
    await _pumpEvent(tester, _event(), profile: _visitorAccount());
    expect(find.byType(CollaborationPanel), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('7 a signed-in reader gets the exhibition panel', (tester) async {
    await _pumpExhibition(tester, _exhibition(), profile: _visitorAccount());
    expect(find.byType(CollaborationPanel), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('7 a visitor never sees the panel', (tester) async {
    await _pumpExhibition(tester, _exhibition());
    expect(find.byType(CollaborationPanel), findsNothing);
  });

  testWidgets('11 a venue id without a name is an Institution link',
      (tester) async {
    await _pumpExhibition(
        tester,
        _exhibition({
          'venueInstitution': {'id': _venueId},
        }));
    expect(find.text('Institution'), findsOneWidget);
    expect(_key('exhibition-open-venue'), findsOneWidget);
  });

  testWidgets('11 the event row also exists for an id alone', (tester) async {
    await _pumpEvent(
        tester,
        _event({
          'venue': {'id': _venueId},
        }));
    expect(find.text('Institution'), findsOneWidget);
    expect(_key('event-open-venue'), findsOneWidget);
  });

  testWidgets('12 the schedule is read out once, with times and zone',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpEvent(
        tester,
        _event({
          'startsAt': '2027-03-10T19:00:00+01:00',
          'endsAt': '2027-03-10T21:00:00+01:00',
        }));
    final node = tester.getSemantics(_key('programme-schedule-head'));
    expect(node.label, contains('19:00'));
    expect(node.label, contains('21:00'));
    expect(node.label, contains(_zone));
    expect(node.label.split('19:00').length, 2, reason: node.label);
    expect(node.childrenCount, 0);
    semantics.dispose();
  });

  testWidgets('14 failed event parts name themselves; no badge for a visitor',
      (tester) async {
    final record = _event();
    await _pumpEvent(tester, record,
        events: _Events(record, failPoap: true, failExhibitions: true));
    expect(
        find.text('Linked exhibitions could not be loaded.'), findsOneWidget);
    expect(find.textContaining('badge'), findsNothing);
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
  });

  testWidgets('14 a signed-in reader is told the badge failed', (tester) async {
    final record = _event();
    await _pumpEvent(tester, record,
        events: _Events(record, failPoap: true), profile: _visitorAccount());
    expect(find.text('The badge could not be loaded.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('14 a failed programme names itself', (tester) async {
    final record = _exhibition();
    await _pumpExhibition(tester, record,
        exhibitions: _Exhibitions(record, failProgram: true, failPoap: true));
    expect(find.text('The program could not be loaded.'), findsOneWidget);
    expect(find.textContaining('badge'), findsNothing);
  });

  test('19 one rule for ended: a date without a zone ends everywhere first',
      () {
    final record = KubusEvent.fromJson(const <String, dynamic>{
      'id': 'x',
      'title': 'x',
      'endsAt': '2027-03-10',
    });
    expect(
        ProgrammeScheduleProjection.eventHasEnded(record,
            now: DateTime.utc(2027, 3, 11, 6)),
        isFalse);
    expect(
        ProgrammeScheduleProjection.eventHasEnded(record,
            now: DateTime.utc(2027, 3, 11, 13)),
        isTrue);
  });

  test('19 an event without an end is over three hours after its start', () {
    KubusEvent event(String startsAt) => KubusEvent.fromJson(<String, dynamic>{
          'id': 'x',
          'title': 'x',
          'startsAt': startsAt,
        });
    bool ended(String startsAt, DateTime now) =>
        ProgrammeScheduleProjection.eventHasEnded(event(startsAt), now: now);
    const evening = '2027-03-10T18:00:00.000Z';
    expect(ended(evening, DateTime.utc(2027, 3, 10, 17)), isFalse);
    expect(ended(evening, DateTime.utc(2027, 3, 10, 20, 59)), isFalse);
    expect(ended(evening, DateTime.utc(2027, 3, 10, 21)), isTrue);
    // A day without a time lasts the whole day.
    expect(ended('2027-03-10', DateTime.utc(2027, 3, 10, 12)), isFalse);
    expect(ended('2027-03-10', DateTime.utc(2027, 3, 11, 13)), isTrue);
  });

  testWidgets('20 a confirmed 404 removes a stale exhibition preview',
      (tester) async {
    final record = _exhibition();
    await _pumpExhibition(tester, record,
        exhibitions: _Exhibitions(record,
            fetchError: const BackendApiRequestException(
                statusCode: 404, path: '/api/exhibitions/x')));
    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
  });

  testWidgets('21 an embedded exhibition without a shell has Back',
      (tester) async {
    final record = _exhibition();
    final page = ExhibitionDetailScreen(
        exhibitionId: record.id, initialExhibition: record, embedded: true);
    final handler = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(
            value: _Exhibitions(record)),
      ],
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page)),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    FlutterError.onError = handler;
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('page_back')));
    await _settle(tester);
    expect(find.byType(ExhibitionDetailScreen), findsNothing);
  });

  for (final size in const [Size(390, 2400), Size(1440, 1600)]) {
    // Round 2, point 7: both rows are 48 px targets, so 8 px box to box is what
    // the eye reads as 34 px between the venue text and the icons.
    testWidgets('22/23 place and action rows stand 21 and 8 px apart at $size',
        (tester) async {
      const at = {
        'startsAt': '2027-03-10T19:00:00+01:00',
        'endsAt': '2027-03-12T21:00:00+01:00',
      };
      final gaps = <(double, double)>[];
      for (final exhibition in [false, true]) {
        if (exhibition) {
          await _pumpExhibition(
              tester, _exhibition({...at, 'locationName': 'Old mill'}),
              size: size);
        } else {
          await _pumpEvent(tester, _event({...at, 'locationName': 'Old mill'}),
              size: size);
        }
        final schedule = _rect(tester, _key('programme-schedule-head'));
        final place = _rect(tester,
            _key(exhibition ? 'exhibition-place' : 'public-event-place'));
        final actions = _rect(tester, _key('programme-actions'));
        gaps.add((place.top - schedule.bottom, actions.top - place.bottom));
        await tester.pumpWidget(const SizedBox());
      }
      expect(gaps, const [(21.0, 8.0), (21.0, 8.0)]);
    });
  }

  testWidgets('r5 two failed badges are one line that loads both again',
      (tester) async {
    final record = _event();
    final events = _Events(record, linked: [_exhibition()], failPoap: true);
    final l10n = await _pump(
      tester,
      EventDetailScreen(eventId: record.id, initialEvent: record),
      events: events,
      exhibitions: _Exhibitions(_exhibition(), failPoap: true),
      profile: _visitorAccount(),
    );
    expect(find.text(l10n.programmeBadgeLoadFailed), findsOneWidget);
  });

  for (final account in [false, true]) {
    testWidgets('r6 a late event failure is void (account changed: $account)',
        (tester) async {
      final record = _event();
      final events = _SlowFirstEvents(record);
      final l10n = await _pumpEvent(tester, record,
          events: events, profile: _visitorAccount());
      final element = tester.element(find.byType(EventDetailScreen));
      if (account) {
        element.read<ProfileProvider>().setCurrentUser(UserProfile.fromJson(
            const {'id': 'other', 'userId': 'other', 'displayName': 'Other'}));
      } else {
        await tester.tap(find.byTooltip(l10n.commonMore));
        await _settle(tester);
        await tester.tap(find.text(l10n.commonRefresh));
      }
      await _settle(tester);
      events.first.completeError(StateError('late'));
      await _settle(tester);
      expect(
          find.text(l10n.programmeLinkedExhibitionsLoadFailed), findsNothing);
    });

    testWidgets(
        'r6 a late exhibition failure is void (account changed: $account)',
        (tester) async {
      final record = _exhibition();
      final exhibitions = _SlowFirstExhibitions(record);
      final l10n = await _pumpExhibition(tester, record,
          exhibitions: exhibitions, profile: _visitorAccount());
      final element = tester.element(find.byType(ExhibitionDetailScreen));
      if (account) {
        element.read<ProfileProvider>().setCurrentUser(UserProfile.fromJson(
            const {'id': 'other', 'userId': 'other', 'displayName': 'Other'}));
      } else {
        await tester.tap(find.byTooltip(l10n.commonActions));
        await _settle(tester);
        await tester.tap(find.text(l10n.commonRefresh));
      }
      await _settle(tester);
      exhibitions.first.completeError(StateError('late'));
      await _settle(tester);
      expect(find.text(l10n.programmeProgramLoadFailed), findsNothing);
    });
  }

  testWidgets('r8-4 a sync alone shows a visitor no linked exhibitions heading',
      (tester) async {
    final l10n =
        await _pumpEvent(tester, _event(), events: _SyncingEvents(_event()));
    expect(find.text(l10n.eventDetailLinkedExhibitionsTitle), findsNothing);
  });

  testWidgets('r8-4 a sync alone shows a visitor no programme heading',
      (tester) async {
    final l10n = await _pumpExhibition(tester, _exhibition(),
        exhibitions: _SyncingExhibitions(_exhibition()));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is KubusSquareTitle &&
            widget.title == l10n.exhibitionDetailProgramTitle),
        findsNothing);
  });

  group('r8-3 More, Refresh and the gallery', () {
    const artwork = '22222222-2222-4222-8222-222222222222';
    final layout = const GalleryLayout(
      mode: GalleryMode.wall,
      artworkOrder: [artwork],
      artworkSizes: {},
      leadArtworkId: artwork,
      sectionOrder: ['program', 'artworks'],
      hiddenSections: [],
    ).toJson();

    Future<(AppLocalizations, List<String>)> open(WidgetTester tester,
        {UserProfile? profile}) async {
      final reads = <String>[];
      final record = _exhibition({
        'artworkIds': [artwork],
      });
      final l10n =
          await _pumpExhibition(tester, record, profile: profile, before: () {
        BackendApiService().setHttpClient(MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/gallery') || path.endsWith('/gallery/draft')) {
            reads.add(path);
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'source': 'postgresql',
                    'revision': 1,
                    'publishedRevision': 1,
                    'canPublish': true,
                    'hasUnpublishedChanges': false,
                    'artworkIds': [artwork],
                    'unavailableArtworkIds': <String>[],
                    'layout': layout,
                    'draft': null,
                    'defaultLayout': layout,
                    'items': <Object>[],
                  },
                }),
                200,
                headers: {
                  'content-type': 'application/json',
                  'cache-control': 'private, no-store',
                });
          }
          return http.Response('{"success":true,"data":{}}', 200);
        }));
      });
      return (l10n, reads);
    }

    Future<void> refresh(WidgetTester tester, AppLocalizations l10n) async {
      await tester.tap(find.byTooltip(l10n.commonActions));
      await _settle(tester);
      await tester.tap(find.text(l10n.exhibitionDetailRefreshTooltip));
      await _settle(tester);
    }

    testWidgets('reads the gallery behind Works again', (tester) async {
      final (l10n, reads) = await open(tester);
      final before = reads.length;
      expect(before, greaterThan(0));
      await refresh(tester, l10n);
      expect(reads.length, before + 1);
    });

    testWidgets('keeps an unsaved curator draft', (tester) async {
      final (l10n, reads) = await open(tester, profile: _visitorAccount());
      GalleryController controller() => GalleryHostScope.maybeOf(
          tester.element(find.byType(GalleryPanel).first))!;
      controller().edit(null);
      await tester.pump();
      expect(controller().dirty, isTrue);
      final before = reads.length;
      await refresh(tester, l10n);
      expect(controller().dirty, isTrue);
      expect(reads.length, before);
    });
  });

  group('round 2', () {
    final pictures = ProfileImageHttpFixture();

    Future<void> photoSettle(WidgetTester tester) async {
      for (var frame = 0; frame < 8; frame++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    for (final width in const [390.0, 900.0, 1440.0]) {
      testWidgets('r2-1 pending and failed photos draw as no photo at $width',
          (tester) async {
        pictures.keepPending('pending.png');
        debugNetworkImageHttpClientProvider =
            () => pictures.createHttpClient(null);
        await tester.runAsync(() async {
          pictures.registerImage(
              'wide.png', await pictures.imageBytes(width: 960, height: 360));
        });
        final rects = <(Rect, Rect)>[];
        for (final name in [null, 'pending.png', 'failure.png', 'wide.png']) {
          final record = _event({
            if (name != null) 'coverUrl': 'https://pictures.example.test/$name',
          });
          await _pumpEvent(tester, record, size: Size(width, 1600));
          await photoSettle(tester);
          if (name == 'wide.png') {
            expect(find.byType(ProgrammePhotoFrame), findsOneWidget);
          } else {
            expect(find.byType(ProgrammePhotoFrame), findsNothing);
            rects.add((
              _rect(tester, _key('public-event-cover')),
              _rect(tester, _key('public-event-title')),
            ));
            if (name == 'failure.png') {
              // Retry stands under the drawing and nothing above it moves.
              expect(_rect(tester, find.text('Retry')).top,
                  greaterThanOrEqualTo(rects.last.$1.bottom));
            }
          }
          expect(find.text('Retry'),
              name == 'failure.png' ? findsOneWidget : findsNothing);
          await tester.pumpWidget(const SizedBox());
        }
        expect(rects[1], rects[0]);
        expect(rects[2].$1, rects[0].$1);
        if (width > 700) expect(rects[2].$2, rects[0].$2);
        debugNetworkImageHttpClientProvider = null;
      });
    }

    for (final exhibition in [false, true]) {
      for (final photo in [false, true]) {
        testWidgets(
            'r7 phone More and Back: a block only over a photograph '
            '(exhibition: $exhibition, photo: $photo)', (tester) async {
          await tester.runAsync(() async {
            pictures.registerImage(
                'wide.png', await pictures.imageBytes(width: 960, height: 360));
          });
          debugNetworkImageHttpClientProvider =
              () => pictures.createHttpClient(null);
          final extra = {
            if (photo) 'coverUrl': 'https://pictures.example.test/wide.png',
          };
          final events = _event(extra);
          final shows = _exhibition(extra);
          final Widget page = exhibition
              ? ExhibitionDetailScreen(
                  exhibitionId: shows.id, initialExhibition: shows)
              : EventDetailScreen(eventId: events.id, initialEvent: events);
          final handler = FlutterError.onError;
          await pumpProductSurface(
            tester,
            size: const Size(390, 844),
            extraProviders: [
              ChangeNotifierProvider<EventsProvider>.value(
                  value: _Events(events)),
              ChangeNotifierProvider<ExhibitionsProvider>.value(
                  value: _Exhibitions(shows)),
            ],
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('open'),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await photoSettle(tester);
          FlutterError.onError = handler;
          debugNetworkImageHttpClientProvider = null;
          final back = find.byKey(const Key('page_back'));
          final more = exhibition
              ? find.byTooltip(
                  AppLocalizations.of(tester.element(back))!.commonActions)
              : find.byTooltip(
                  AppLocalizations.of(tester.element(back))!.commonMore);
          final blocks = photo ? findsOneWidget : findsNothing;
          expect(
              find.ancestor(of: more, matching: find.byType(KubusOffsetBlock)),
              blocks);
          expect(
              find.descendant(
                  of: back, matching: find.byType(KubusOffsetBlock)),
              blocks);
          for (final control in [back, more]) {
            expect(
                tester.getSize(control).shortestSide, greaterThanOrEqualTo(44));
          }
          expect(tester.getTopLeft(back), const Offset(21, 21));
        });
      }
    }

    testWidgets('r2-2 the time stands under the date at 320, text 2.0',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final record = _event({
        'startsAt': '2027-03-10T19:00:00+01:00',
        'endsAt': '2027-03-10T21:00:00+01:00',
      });
      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: EventDetailScreen(eventId: record.id, initialEvent: record),
          ),
        ),
        events: _Events(record),
        size: const Size(320, 2600),
      );
      final time = _key('public-event-time-range');
      expect(
          _rect(tester, time).top,
          greaterThanOrEqualTo(
              _rect(tester, _key('public-event-year')).bottom));
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: time, matching: find.byType(RichText)));
      final boxes = paragraph.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 11));
      expect({for (final box in boxes) box.top}, hasLength(1));
    });

    testWidgets('r2-3 the exhibition head names its time zone as events do',
        (tester) async {
      for (final extra in [
        {'startsAt': '2027-03-10T19:00:00+01:00'},
        {
          'startsAt': '2027-03-10T19:00:00+01:00',
          'endsAt': '2027-05-30T18:00:00+02:00',
        },
      ]) {
        final l10n = await _pumpExhibition(
            tester, _exhibition({...extra, 'timeZone': 'Europe/Ljubljana'}));
        expect(find.text(l10n.eventDetailScheduleTimeZone('Europe/Ljubljana')),
            findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      await _pumpExhibition(
          tester,
          _exhibition({
            'startsOn': '2027-03-10',
            'startPrecision': 'date',
            'timeZone': 'Europe/Ljubljana',
          }));
      expect(find.textContaining('Europe/Ljubljana'), findsNothing);
    });

    for (final exhibition in [false, true]) {
      testWidgets(
          'r2-4 the host is regular and a link (exhibition: $exhibition)',
          (tester) async {
        for (final id in ['host', '']) {
          final extra = {
            'host': {'id': id, 'displayName': 'Reader'},
          };
          if (exhibition) {
            await _pumpExhibition(tester, _exhibition(extra));
          } else {
            await _pumpEvent(tester, _event(extra));
          }
          final word = tester.widget<Text>(find.text('Hosted by'));
          expect(word.style!.fontWeight, FontWeight.w400);
          final name = tester.widget<Text>(find.text('Reader'));
          expect(name.style!.fontWeight, FontWeight.w400);
          final colors =
              KubusFamilyColors.of(tester.element(find.text('Reader')));
          expect(name.style!.color, id.isEmpty ? colors.ink : colors.active);
          expect(_key('programme-host-link'),
              id.isEmpty ? findsNothing : findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('r2-5 a linked exhibition reads title, then dates and state',
        (tester) async {
      for (final (extra, line) in [
        (
          {
            'startsAt': '2027-03-10T19:00:00+01:00',
            'endsAt': '2027-03-10T21:00:00+01:00',
          },
          'Mar 10, 2027 \u00b7 Published'
        ),
        (
          {
            'startsAt': '2027-03-10T19:00:00+01:00',
            'endsAt': '2027-05-30T18:00:00+02:00',
          },
          'Mar 10, 2027 \u2013 May 30, 2027 \u00b7 Published'
        ),
      ]) {
        final record = _event({'myRole': 'owner'});
        await _pumpEvent(tester, record,
            events: _Events(record, linked: [
              _exhibition({
                ...extra,
                'title': 'Linked show',
                'timeZone': 'Europe/Ljubljana',
              })
            ]),
            profile: _visitorAccount());
        expect(find.text(line), findsOneWidget);
        expect(_rect(tester, find.text('Linked show')).bottom,
            lessThanOrEqualTo(_rect(tester, find.text(line)).top));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('r2-6 programme rows do not repeat Program', (tester) async {
      final record = _exhibition();
      await _pumpExhibition(tester, record,
          exhibitions: _Exhibitions(record, program: [
            _event({
              'title': 'Walk',
              'startsAt': '2027-03-10T19:00:00+01:00',
            }),
            _event({
              'id': 'second',
              'title': 'First night',
              'startsAt': '2027-03-11T19:00:00+01:00',
              'relationType': 'opening',
            }),
          ]));
      expect(find.textContaining('Program \u00b7'), findsNothing);
      expect(find.textContaining('Opening \u00b7'), findsOneWidget);
      expect(find.textContaining('Mar 2027 \u00b7 19:00'), findsNWidgets(2));
    });

    for (final size in const [Size(390, 2400), Size(1440, 1600)]) {
      testWidgets('r2-8 action icons stand evenly, on the text edge at $size',
          (tester) async {
        for (final exhibition in [false, true]) {
          const at = {'startsAt': '2027-03-10T19:00:00+01:00'};
          if (exhibition) {
            await _pumpExhibition(tester, _exhibition(at), size: size);
          } else {
            await _pumpEvent(tester, _event(at), size: size);
          }
          final icons = find.descendant(
              of: _key('programme-action-row'),
              matching: find.byType(KubusIcon));
          expect(icons, findsNWidgets(3));
          final rects = [
            for (var i = 0; i < 3; i++) tester.getRect(icons.at(i))
          ];
          expect(rects[1].left - rects[0].left, closeTo(48, .01));
          expect(rects[2].left - rects[1].left, closeTo(48, .01));
          final glyph = tester.widget<KubusIcon>(icons.at(0)).glyph;
          final margin =
              (24 - (glyph.ink.right + 1 - glyph.ink.left) * 24 / glyph.cells) /
                  2;
          expect(
              rects[0].left + margin,
              closeTo(
                  _rect(tester, _key('programme-schedule-head')).left, .01));
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('r2-9 manager links start on the text edge at $size',
          (tester) async {
        final record = _event({
          'startsAt': '2027-03-10T19:00:00+01:00',
          'myRole': 'owner',
        });
        final l10n = await _pumpEvent(tester, record,
            size: size, profile: _visitorAccount());
        final edge = _rect(tester, _key('programme-schedule-head')).left;
        final buttons = find.descendant(
            of: _key('programme-event-tools'),
            matching: find.bySubtype<TextButton>());
        final edit = find.ancestor(
            of: find.text(l10n.eventCreatorShellEditTitle),
            matching: find.bySubtype<TextButton>());
        expect(buttons, findsWidgets);
        expect(edit, findsOneWidget);
        expect(tester.getSize(edit).height, greaterThanOrEqualTo(48));
        expect(
            tester
                .getRect(
                    find.descendant(of: edit, matching: find.byType(KubusIcon)))
                .left,
            edge);
      });
    }

    testWidgets('r2-10 the status stands 21 px above the manager buttons',
        (tester) async {
      final l10n = await _pumpExhibition(
          tester, _exhibition({'myRole': 'owner', 'status': 'published'}),
          profile: _visitorAccount());
      final status = _rect(tester,
          find.text(l10n.exhibitionDetailStatusRowLabel(l10n.commonPublished)));
      final buttons = _rect(tester, _key('programme-manage-actions'));
      expect(buttons.top - status.bottom, 21);
    });
  });

  testWidgets('r1 a several-day head fits 320 at text 2.0, 12-hour',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final record = _exhibition({
      'startsAt': '2027-03-05T10:00:00+01:00',
      'endsAt': '2027-05-08T11:00:00+02:00',
    });
    final handler = FlutterError.onError;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final page = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            alwaysUse24HourFormat: false),
        child: ExhibitionDetailScreen(
            exhibitionId: record.id, initialExhibition: record),
      ),
    );
    final errors = await pumpProductSurface(
      tester,
      size: const Size(320, 2600),
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(
            value: _Exhibitions(record)),
      ],
      child: page,
    );
    await _settle(tester);
    FlutterError.onError = handler;
    expect(errors.map((e) => e.toString()).toList(), isEmpty);
    final end = _rect(tester, _key('programme-schedule-start-time').last);
    expect(end.right, lessThanOrEqualTo(320));
  });
}
