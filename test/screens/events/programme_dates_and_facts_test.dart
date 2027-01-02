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
import 'package:art_kubus/widgets/common/programme_host_line.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart'
    show KubusIslandMetrics;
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
  double letters = 1,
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
      data: MediaQueryData(
        size: size,
        alwaysUse24HourFormat: true,
        textScaler: TextScaler.linear(letters),
      ),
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
        VoidCallback? before,
        double letters = 1}) =>
    _pump(
      tester,
      ExhibitionDetailScreen(
          exhibitionId: record.id, initialExhibition: record),
      exhibitions: exhibitions ?? _Exhibitions(record),
      size: size,
      profile: profile,
      before: before,
      letters: letters,
    );

Finder _key(String value) => find.byKey(ValueKey<String>(value));

Rect _rect(WidgetTester tester, Finder finder) => tester.getRect(finder.first);

/// The year is written only when it is not the running one.
final _nextYear = DateTime.now().year + 1;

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
          'startsAt': '$_nextYear-03-10T19:00:00+01:00',
          'endsAt': '$_nextYear-03-11T01:00:00+01:00',
        }));
    expect(_key('public-event-day-number'), findsOneWidget);
    expect(find.text('19:00\u201301:00'), findsOneWidget);
    expect(find.text('ends 11 Mar $_nextYear'), findsOneWidget);
    expect(_key('programme-schedule-end'), findsNothing);
    expect(find.textContaining(_zone), findsOneWidget);
  });

  for (final (name, start, end, startTime, ending) in [
    (
      'over three days',
      '$_nextYear-03-10T10:00:00+01:00',
      '$_nextYear-03-12T18:00:00+01:00',
      '10:00',
      'ends 12 Mar $_nextYear, 18:00'
    ),
    (
      'overnight for 14 hours',
      '$_nextYear-03-10T19:00:00+01:00',
      '$_nextYear-03-11T09:00:00+01:00',
      '19:00',
      'ends 11 Mar $_nextYear, 09:00'
    ),
  ]) {
    testWidgets('1b an event $name shows two endpoints', (tester) async {
      await _pumpEvent(tester, _event({'startsAt': start, 'endsAt': end}));
      expect(_key('public-event-day-number'), findsOneWidget);
      expect(_key('programme-schedule-start'), findsNothing);
      expect(_key('programme-schedule-end'), findsNothing);
      // R77: the square draws one day; the hours and the last day stand
      // beside it, in that order.
      expect(
          tester.widget<Text>(_key('public-event-time-range')).data, startTime);
      expect(
          _rect(tester, find.text(ending)).top,
          greaterThanOrEqualTo(
              _rect(tester, _key('public-event-time-range')).bottom));
      expect(find.textContaining(_zone), findsOneWidget);
    });
  }

  testWidgets('2 a date without a time shows only the large date',
      (tester) async {
    await _pumpEvent(tester, _event({'startsAt': '$_nextYear-03-10'}));
    expect(_key('public-event-day-number'), findsOneWidget);
    // R77: next year is not written, and the date is not written again.
    expect(find.textContaining('$_nextYear'), findsNothing);
  });

  testWidgets('2 several days without times show two endpoints',
      (tester) async {
    await _pumpEvent(tester,
        _event({'startsAt': '$_nextYear-03-10', 'endsAt': '$_nextYear-03-12'}));
    expect(_key('public-event-day-number'), findsOneWidget);
    expect(_key('programme-schedule-start'), findsNothing);
    expect(_key('programme-schedule-end'), findsNothing);
    expect(find.text('ends 12 Mar $_nextYear'), findsOneWidget);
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

  testWidgets('4 larger letters put the way to the map under the place',
      (tester) async {
    await _pumpExhibition(tester, _exhibition(atVenue),
        size: const Size(1180, 2400), letters: 2);
    expect(_rect(tester, find.text('Open on map')).top,
        greaterThanOrEqualTo(_rect(tester, find.text('Bildraum 07')).bottom));
  });

  testWidgets('4 a phone says the way to the map once', (tester) async {
    await _pumpExhibition(tester, _exhibition(atVenue));
    expect(find.text('Open on map'), findsOneWidget);
  });

  testWidgets('5 event host stays under its title and before the actions',
      (tester) async {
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
    final title = _rect(tester, _key('public-event-title'));
    final actions = _rect(tester, _key('programme-actions'));
    expect(host.top - title.bottom, 8, reason: 'under the title');
    expect(actions.top - host.bottom, 21, reason: 'below the host');
    final linked =
        _rect(tester, find.text(l10n.eventDetailLinkedExhibitionsTitle));
    expect(linked.top, greaterThan(actions.bottom),
        reason: 'linked exhibitions follow the opening');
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

  testWidgets('5 event source remains after the opening', (tester) async {
    final record = _event({
      'sourceAttribution': {'label': 'museum.example'},
    });
    await _pumpEvent(tester, record);
    final sources = _rect(tester, _key('programme-event-sources'));
    expect(sources.top,
        greaterThan(_rect(tester, _key('programme-actions')).bottom));
  });

  testWidgets('5 exhibition host is a fact and its source stays present',
      (tester) async {
    await _pumpExhibition(
        tester,
        _exhibition({
          'host': {'id': 'x', 'displayName': 'Reader'},
          'sourceUrl': 'https://museum.example/a',
        }));
    expect(find.byType(ProgrammeHostLine), findsOneWidget);
    expect(find.text('Hosted by'), findsOneWidget);
    final host = _rect(tester, find.byType(ProgrammeHostLine));
    final sources = _rect(tester, _key('programme-exhibition-sources'));
    // R77: the host is the last fact of the opening; the page body starts
    // 55 under it (21 of sliver and 34 above the sources).
    expect(sources.top - host.bottom, 89);
  });

  // The panel is there and reads the team; with nobody on it a reader is told
  // nothing.
  void expectQuietPanel(WidgetTester tester) {
    final panel = find.byType(CollaborationPanel, skipOffstage: false);
    expect(panel, findsOneWidget);
    expect(tester.getSize(panel).height, 0);
  }

  testWidgets('7 a signed-in reader gets the panel on both pages',
      (tester) async {
    await _pumpEvent(tester, _event(), profile: _visitorAccount());
    expectQuietPanel(tester);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('7 a signed-in reader gets the exhibition panel', (tester) async {
    await _pumpExhibition(tester, _exhibition(), profile: _visitorAccount());
    expectQuietPanel(tester);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('7 a visitor never sees the panel', (tester) async {
    await _pumpExhibition(tester, _exhibition());
    expect(find.byType(CollaborationPanel), findsNothing);
  });

  for (final manages in [false, true]) {
    final role = {if (manages) 'myRole': 'owner'};
    testWidgets('More offers a report to readers only (manages: $manages)',
        (tester) async {
      final offered = manages ? findsNothing : findsOneWidget;
      final l10n = await _pumpEvent(tester, _event(role));
      await tester.tap(find.byTooltip(l10n.commonMore));
      await tester.pumpAndSettle();
      expect(find.text(l10n.commonRefresh), findsOneWidget);
      expect(find.text(l10n.reportContentTitle), offered);

      await _pumpExhibition(tester, _exhibition(role));
      await tester.tap(_key('exhibition-more'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.commonShare), findsOneWidget);
      expect(find.text(l10n.reportContentTitle), offered);
    });
  }

  testWidgets('11 a venue id without a name is an Institution link',
      (tester) async {
    await _pumpExhibition(
        tester,
        _exhibition({
          'venueInstitution': {'id': _venueId},
        }));
    // Without a photograph the place stands once, as a link under the name.
    expect(find.text('Institution'), findsOneWidget);
    expect(_key('exhibition-open-venue'), findsOneWidget);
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
    // The square says its day; the words beside it say the hours and the zone.
    final node = tester.getSemantics(_key('programme-schedule-head'));
    expect(node.label, '10 Mar 2027');
    expect(node.childrenCount, 0);
    final spoken = <String>[];
    void read(SemanticsNode part) {
      spoken.add(part.label);
      part.visitChildren((child) {
        read(child);
        return true;
      });
    }

    read(tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
        tester.getSemantics(find.byType(EventDetailScreen)));
    final page = spoken.join('\n');
    for (final said in ['10 Mar 2027', '19:00', '21:00', _zone]) {
      expect(said.allMatches(page).length, 1, reason: '$said in\n$page');
    }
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
    expect(find.text('The programme could not be loaded.'), findsOneWidget);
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

  testWidgets('what is over is shared, nobody is invited to it',
      (tester) async {
    for (final exhibition in [false, true]) {
      for (final (at, over) in [
        (
          {
            'startsAt': '2020-03-10T19:00:00+01:00',
            'endsAt': '2020-03-10T21:00:00+01:00'
          },
          true
        ),
        (
          {
            'startsAt': '2099-03-10T19:00:00+01:00',
            'endsAt': '2099-03-12T21:00:00+01:00'
          },
          false
        ),
        if (!exhibition)
          (
            {
              'startsAt': '2099-03-10T19:00:00+01:00',
              'scheduleStatus': 'cancelled'
            },
            true
          ),
      ]) {
        if (exhibition) {
          await _pumpExhibition(tester, _exhibition(at),
              size: const Size(390, 2400));
        } else {
          await _pumpEvent(tester, _event(at), size: const Size(390, 2400));
        }
        final action = _key(
            exhibition ? 'exhibition-invite-action' : 'event-invite-action');
        Finder on(String text) =>
            find.descendant(of: action, matching: find.text(text));
        expect(on('Share'), over ? findsOneWidget : findsNothing);
        expect(on('Invite'), over ? findsNothing : findsOneWidget);
        // The window that opens carries the word of the button.
        await tester.tap(action);
        await _settle(tester);
        final head = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(over ? 'Share' : 'Invite'));
        expect(head, findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  for (final size in const [Size(390, 2400), Size(1440, 1600)]) {
    // R77: the two actions stand 21 under the words above them, and on the
    // phone the hours start 13 under the square.
    testWidgets('22/23 opening rows keep their gaps at $size', (tester) async {
      const at = {
        'startsAt': '2027-03-10T19:00:00+01:00',
        'endsAt': '2027-03-12T21:00:00+01:00',
      };
      for (final exhibition in [false, true]) {
        if (exhibition) {
          await _pumpExhibition(
              tester, _exhibition({...at, 'locationName': 'Old mill'}),
              size: size);
        } else {
          await _pumpEvent(tester, _event({...at, 'locationName': 'Old mill'}),
              size: size);
        }
        final actions = _rect(tester, _key('programme-actions'));
        final above = _rect(
            tester,
            _key(exhibition
                ? 'exhibition-under-name-place'
                : 'public-event-title-heading'));
        expect(actions.top - above.bottom, closeTo(21, .01));
        if (size.width < 760) {
          final square = _rect(tester, _key('record-opening-square'));
          final time = _rect(tester, _key('public-event-time-range'));
          expect(time.top - square.bottom, closeTo(13, .01));
        }
        await tester.pumpWidget(const SizedBox());
      }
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
      testWidgets(
          'r2-1 a pending photo reserves space; failure restores the drawing at $width',
          (tester) async {
        final previousImageClient = debugNetworkImageHttpClientProvider;
        addTearDown(() {
          debugNetworkImageHttpClientProvider = previousImageClient;
        });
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
          if (name == 'pending.png' || name == 'wide.png') {
            expect(_key('record-opening-picture'), findsOneWidget);
          } else {
            expect(_key('record-opening-picture'), findsNothing);
            rects.add((
              _rect(tester, _key('record-opening-square')),
              _rect(tester, _key('public-event-title')),
            ));
            if (name == 'failure.png') {
              // R77: under the drawing on the phone, in the side column on a
              // wide window; nothing above it moves.
              final retry = _rect(tester, find.text('Retry'));
              if (width < 760) {
                expect(retry.top, greaterThanOrEqualTo(rects.last.$1.bottom));
              } else {
                expect(retry.left, greaterThan(rects.last.$1.right));
              }
            }
          }
          expect(find.text('Retry'),
              name == 'failure.png' ? findsOneWidget : findsNothing);
          await tester.pumpWidget(const SizedBox());
        }
        expect(rects[1].$1, rects[0].$1);
        // R77: Retry joins the lower group; where more than 120 is free, half
        // of that room stands above the name, so at 1440 the name rises 24.
        expect(
            rects[1].$2, rects[0].$2.shift(Offset(0, width == 1440 ? -24 : 0)));
        // Painting variables are checked before tear-downs run.
        debugNetworkImageHttpClientProvider = previousImageClient;
      });
    }

    for (final exhibition in [false, true]) {
      for (final picture in ['none', 'wide.png', 'failure.png']) {
        final photo = picture == 'wide.png';
        testWidgets(
            'r7 phone More and Back: a block only over a photograph '
            '(exhibition: $exhibition, photo: $picture)', (tester) async {
          final previousImageClient = debugNetworkImageHttpClientProvider;
          addTearDown(() {
            debugNetworkImageHttpClientProvider = previousImageClient;
          });
          await tester.runAsync(() async {
            pictures.registerImage(
                'wide.png', await pictures.imageBytes(width: 960, height: 360));
          });
          debugNetworkImageHttpClientProvider =
              () => pictures.createHttpClient(null);
          final extra = {
            ...atVenue,
            if (picture != 'none')
              'coverUrl': 'https://pictures.example.test/$picture',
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
          expect(tester.getTopLeft(back), const Offset(21, 34));
          expect(tester.getTopLeft(more).dy, 34);
          // A photograph that failed is like none: the place and the way to the
          // map are there once.
          if (exhibition) {
            expect(find.text('Open on map'), findsOneWidget);
            expect(find.text('Bildraum 07'),
                photo ? findsNWidgets(2) : findsOneWidget);
            final title = _rect(tester, find.text('Quiet currents'));
            final map = _rect(tester, find.text('Open on map'));
            expect(map.top > title.bottom, !photo);
          }
          // Painting variables are checked before tear-downs run.
          debugNetworkImageHttpClientProvider = previousImageClient;
        });
      }
    }

    for (final width in const [1440.0, 2400.0]) {
      for (final exhibition in [false, true]) {
        testWidgets(
            'r77 under the opening: two left edges '
            '(exhibition: $exhibition) at ${width.toInt()}', (tester) async {
          final previousImageClient = debugNetworkImageHttpClientProvider;
          addTearDown(() {
            debugNetworkImageHttpClientProvider = previousImageClient;
          });
          await tester.runAsync(() async {
            pictures.registerImage(
                'wide.png', await pictures.imageBytes(width: 960, height: 540));
          });
          debugNetworkImageHttpClientProvider =
              () => pictures.createHttpClient(null);
          const extra = {
            'coverUrl': 'https://pictures.example.test/wide.png',
            'myRole': 'owner',
            'startsAt': '2027-03-10T19:00:00+01:00',
          };
          final l10n = exhibition
              ? await _pumpExhibition(tester, _exhibition(extra),
                  exhibitions:
                      _Exhibitions(_exhibition(extra), program: [_event()]),
                  size: Size(width, 2400),
                  profile: _visitorAccount())
              : await _pumpEvent(tester, _event(extra),
                  size: Size(width, 2400), profile: _visitorAccount());
          await photoSettle(tester);
          // The page stops at 1440 and stands in the middle.
          final page = (width - 1440) / 2;
          final square = _rect(tester, _key('record-opening-square'));
          expect(square.left, closeTo(page + 144, .01));
          if (exhibition) {
            final word = _rect(
                tester,
                find.byWidgetPredicate((w) =>
                    w is KubusSquareTitle &&
                    w.title == l10n.exhibitionDetailProgramTitle));
            expect(word.left, closeTo(square.left, .01));
            expect(word.top, greaterThanOrEqualTo(square.bottom));
            expect(_rect(tester, find.text('Print evening')).left,
                closeTo(page + 419, .01));
            expect(
                _rect(
                        tester,
                        find.text(l10n.exhibitionDetailStatusRowLabel(
                            l10n.commonPublished)))
                    .left,
                closeTo(page + 419, .01));
          } else {
            expect(
                _rect(tester, find.text(l10n.eventDetailLinkedExhibitionsTitle))
                    .left,
                closeTo(page + 419, .01));
            expect(_rect(tester, _key('programme-event-tools')).left,
                closeTo(page + 419, .01));
          }
          await tester.pumpWidget(const SizedBox());
          // Painting variables are checked before tear-downs run.
          debugNetworkImageHttpClientProvider = previousImageClient;
        });
      }
    }

    testWidgets('r2-2 the time stays on one line at 320, text 2.0',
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
      expect(time, findsOneWidget);
      final bounds = _rect(tester, time);
      final square = _rect(tester, _key('record-opening-square'));
      expect(bounds.left, greaterThanOrEqualTo(21));
      expect(bounds.right, lessThanOrEqualTo(320 - 21));
      expect(bounds.top, greaterThanOrEqualTo(0));
      // Beside the date square or under it, never on it.
      expect(bounds.overlaps(square), isFalse);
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
          expect(
              name.style!.decoration,
              id.isEmpty
                  ? isNot(TextDecoration.underline)
                  : TextDecoration.underline);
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
          '10 Mar 2027 \u00b7 Published'
        ),
        (
          {
            'startsAt': '2027-03-10T19:00:00+01:00',
            'endsAt': '2027-05-30T18:00:00+02:00',
          },
          '10 Mar 2027 \u2013 30 May 2027 \u00b7 Published'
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
      expect(find.textContaining('Program\u00a0\u00b7'), findsNothing);
      expect(find.textContaining('Opening\u00a0\u00b7'), findsOneWidget);
      expect(
          find.textContaining('Mar 2027\u00a0\u00b7 19:00'), findsNWidgets(2));
    });

    for (final size in const [Size(390, 2400), Size(1440, 1600)]) {
      testWidgets('r2-8 equal actions stand under the name at $size',
          (tester) async {
        for (final exhibition in [false, true]) {
          const at = {'startsAt': '2027-03-10T19:00:00+01:00'};
          if (exhibition) {
            await _pumpExhibition(tester, _exhibition(at), size: size);
          } else {
            await _pumpEvent(tester, _event(at), size: size);
          }
          final first = _rect(
              tester,
              _key(
                  exhibition ? 'exhibition-save-action' : 'event-save-action'));
          final second = _rect(
              tester,
              _key(exhibition
                  ? 'exhibition-invite-action'
                  : 'event-invite-action'));
          expect(first.width, closeTo(second.width, .01));
          // The shared form button: 55 and its 2 px side, 60 measured.
          expect(first.height, closeTo(60, .01));
          expect(second.height, closeTo(60, .01));
          // R77 drawing: the two stand side by side, on the phone too.
          expect(second.top, closeTo(first.top, .01));
          expect(second.left - first.right, closeTo(13, .01));
          expect(
              first.left,
              closeTo(
                  _rect(
                          tester,
                          _key(exhibition
                              ? 'public-exhibition-title'
                              : 'public-event-title'))
                      .left,
                  .01));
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
        // R77: the sections stand in the opening's inner column; beside the
        // picture the title stands in the side column.
        final edge = size.width < 760
            ? _rect(tester, _key('public-event-title')).left
            : 419.0;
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
    final square = _rect(tester, _key('record-opening-square'));
    final first = _rect(tester, _key('programme-schedule-start-day-number'));
    final last = _rect(tester, _key('programme-schedule-end-day-number'));
    expect(first.left, greaterThanOrEqualTo(square.left));
    expect(last.right, lessThanOrEqualTo(square.right));
    expect(first.center.dy, closeTo(last.center.dy, .01));
  });

  testWidgets(
      '4 the way to the map stands beside a place it fits beside, else under it',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    const long = 'Oberes Belvedere, Prinz-Eugen-Straße 27, Österreichische '
        'Galerie, Landstraße, Wien';
    for (final width in [360.0, 834.0, 1100.0, 1440.0]) {
      for (final name in ['Bildraum 07', long]) {
        await _pumpExhibition(
            tester,
            _exhibition({
              ...atVenue,
              'venueInstitution': {'id': _venueId, 'name': name},
            }),
            size: Size(width, 1600));
        final reason = '$width $name';
        expect(find.text('Open on map'), findsOneWidget, reason: reason);
        final title = _rect(tester, find.text('Quiet currents'));
        final place = _rect(tester, find.text(name));
        final map = _rect(tester, find.text('Open on map'));
        expect(place.top, greaterThanOrEqualTo(title.bottom), reason: reason);
        if (name == long) {
          expect(map.left, closeTo(place.left, .5), reason: reason);
          expect(map.top, greaterThanOrEqualTo(place.bottom), reason: reason);
        } else {
          expect(map.left - place.right, closeTo(21, 1), reason: reason);
          expect(map.center.dy, closeTo(place.center.dy, 3), reason: reason);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('in the facts a short place has its link on the line of "Where"',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    const long = 'Muzej sodobne umetnosti Metelkova, Ljubljana';
    double baseline(Finder text) {
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)));
      return paragraph.localToGlobal(Offset.zero).dy +
          paragraph.getDryBaseline(
              paragraph.constraints, TextBaseline.alphabetic)!;
    }

    for (final width in [800.0, 1440.0]) {
      for (final name in ['Test Museum', long]) {
        final record = _event({
          'startsAt': '2026-12-11T10:00:00.000Z',
          'locationName': name,
          'venue': {'id': _venueId, 'name': name},
          'locationProvenance': {
            'kind': 'verified_venue',
            'institutionId': _venueId,
            'dataSources': <Object?>[],
          },
          'lat': 46.05,
          'lng': 14.5,
        });
        await _pumpEvent(tester, record, size: Size(width, 1600));
        final reason = '$width $name';
        final place = _rect(tester, find.text(name));
        final map = _rect(tester, find.text('Open on map'));
        expect(baseline(find.text(name)),
            closeTo(baseline(find.text('Where')), .5),
            reason: reason);
        if (name == long) {
          expect(map.left, closeTo(place.left, .5), reason: reason);
          expect(map.top, greaterThanOrEqualTo(place.bottom), reason: reason);
        } else {
          expect(map.left - place.right, closeTo(21, 1), reason: reason);
          expect(baseline(find.text('Open on map')),
              closeTo(baseline(find.text(name)), .5),
              reason: reason);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  for (final locale in const ['en', 'sl']) {
    for (final (exhibition, size) in const [
      (false, Size(390, 844)),
      (true, Size(390, 844)),
      (false, Size(360, 740)),
      (true, Size(360, 740)),
    ]) {
      testWidgets(
          'without a photograph the actions stand whole above the island '
          '(${exhibition ? 'exhibition' : 'event'}, $locale, $size)',
          (tester) async {
        // Last in this file: from here on its words have their real widths.
        await tester.runAsync(QaFontLoader.ensureLoaded);
        // As the public programme has them: an exhibition with its two days, an
        // event with its beginning.
        if (exhibition) {
          final record = _exhibition(const {
            'startsOn': '2026-11-19',
            'endsOn': '2027-01-10',
            'startPrecision': 'date',
            'endPrecision': 'date',
            'title':
                'DAMIR FABIJANIĆ Trilogía - Brijuoni / Haludizam / T - Galeb',
            'locationName': 'Galerija umjetnina',
            'lat': 43.51,
            'lng': 16.44,
          });
          await _pump(
            tester,
            ExhibitionDetailScreen(
                exhibitionId: record.id, initialExhibition: record),
            exhibitions: _Exhibitions(record),
            size: size,
            locale: Locale(locale),
          );
        } else {
          final record = _event(const {
            'title': 'Podelitev nagrad za kuratorske prakse 2026',
            'startsAt': '2026-12-11T10:00:00.000Z',
            'locationName': 'Moderna galerija',
            'city': 'Ljubljana',
            'venue': {'id': _venueId, 'name': 'Moderna galerija'},
            'locationProvenance': {
              'kind': 'verified_venue',
              'institutionId': _venueId,
              'dataSources': <Object?>[],
            },
            'lat': 46.05,
            'lng': 14.5,
          });
          await _pump(
            tester,
            EventDetailScreen(eventId: record.id, initialEvent: record),
            events: _Events(record),
            size: size,
            locale: Locale(locale),
          );
        }
        final actions = _key('programme-actions');
        final map = find.text(
            AppLocalizations.of(tester.element(actions))!.commonOpenOnMap);
        expect(map, findsOneWidget);
        expect(_rect(tester, map).bottom,
            lessThanOrEqualTo(_rect(tester, actions).top));
        expect(
          _rect(tester, actions).bottom,
          lessThanOrEqualTo(
              size.height - KubusIslandMetrics.slot(tester.element(actions))),
        );
        expect(_rect(tester, _key('record-opening-square')).width,
            greaterThanOrEqualTo(200));
      });
    }
  }

  // The photograph's credits stand on the reading edge of the page.
  for (final (width, edge) in const [(390.0, 21.0), (1440.0, 419.0)]) {
    for (final kind in ['event', 'exhibition']) {
      testWidgets('the $kind photo credits stand on the edge at $width',
          (tester) async {
        const photo = <String, Object?>{
          'coverUrl': 'https://pictures.example.test/wide.png',
          'sourceAttribution': {
            'label': 'museum.example',
            'sourceUrl': 'https://museum.example/programme',
            'license': 'CC BY 4.0',
          },
        };
        final size = Size(width, 900);
        if (kind == 'event') {
          await _pumpEvent(tester, _event(photo), size: size);
        } else {
          await _pumpExhibition(tester, _exhibition(photo), size: size);
        }
        final credits = _rect(tester, _key('$kind-photo-credits'));
        expect(credits.left, closeTo(edge, .01));
        expect(credits.right, lessThanOrEqualTo(width - 21));
      });
    }
  }
}
