// The venue's programme: what is on now, what is coming up, and one line when
// nothing could be read (0.8.10 venue packet 3.1 (7), R61).

import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_programme.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_entity_semantics.dart';
import 'package:art_kubus/widgets/common/kubus_kind_square.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/common/programme_relation_row.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

const _id = '75af266c-2605-41e9-a508-49529c419116';

Map<String, Object?> _show(String id, String title, String from, String to) => {
      'id': id,
      'type': 'exhibition',
      'title': title,
      'status': 'published',
      'visibility': 'public',
      'venueInstitutionId': _id,
      'scheduleStatus': 'scheduled',
      'startsOn': from,
      'endsOn': to,
      'timeZone': 'Europe/Ljubljana',
    };

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: const {'content-type': 'application/json'});

List<Uri> _install({
  List<Map<String, Object?>> shows = const [],
  List<Map<String, Object?>> events = const [],
  bool fail = false,
  bool hasMore = false,
  bool Function()? failing,
}) {
  final requests = <Uri>[];
  BackendApiService().setHttpClient(MockClient((request) async {
    requests.add(request.url);
    final broken = failing?.call() ?? fail;
    if (request.url.path == '/api/public-map/venues') {
      if (broken) return _json({'success': false}, 503);
      return _json({
        'success': true,
        'data': {
          'venues': [
            {
              'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
              'institutionId': _id,
              'name': 'City Museum',
              'lat': 46.05,
              'lng': 14.51,
              'items': shows,
            }
          ]
        }
      });
    }
    if (broken) return _json({'success': false}, 503);
    return _json({
      'success': true,
      'events': events,
      'pagination': {'hasMore': hasMore},
    });
  }));
  return requests;
}

Future<List<String>> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 1600),
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    textScale: textScale,
    child: const Scaffold(
      body: SingleChildScrollView(
        child: VenueProgramme(institutionId: _id),
      ),
    ),
  );
  FlutterError.onError = prior;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return errors;
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('programme kind square centres on its first line at 1x and 2x',
      (tester) async {
    const size = Size(390, 700);
    for (final scale in <double>[1, 2]) {
      final errors = await pumpProductSurface(
        tester,
        size: size,
        textScale: scale,
        settle: const Duration(milliseconds: 100),
        child: Scaffold(
          body: ProgrammeRelationRow(
            leading: const SizedBox.shrink(),
            title: 'Artist talk',
            kind: KubusEntityKind.event,
            lines: const ['18:00'],
            onOpen: () {},
          ),
        ),
      );
      expect(errors, isEmpty);
      final square = tester.getRect(find.byType(KubusKindSquare));
      final firstLine = tester.getRect(find.text('18:00'));
      expect(
          (square.center.dy - firstLine.center.dy).abs(), lessThanOrEqualTo(1),
          reason: 'text scale $scale');
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });
  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('running shows are on now, later ones and events come up',
      (tester) async {
    _install(shows: [
      _show('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Running room',
          '2020-01-01', '2099-12-31'),
      _show('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'Later room', '2098-01-01',
          '2099-01-01'),
    ], events: [
      {
        'id': 'e1',
        'status': 'published',
        'title': 'Artist talk',
        'startsAt': '2099-12-10T12:00:00Z',
      }
    ]);
    expect(await _pump(tester), isEmpty);
    expect(find.text('On now'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
    expect(_top(tester, 'On now'), lessThan(_top(tester, 'Running room')));
    expect(_top(tester, 'Running room'), lessThan(_top(tester, 'Coming up')));
    expect(_top(tester, 'Coming up'), lessThan(_top(tester, 'Later room')));
    expect(_top(tester, 'Coming up'), lessThan(_top(tester, 'Artist talk')));
  });

  testWidgets('an empty group and an empty programme take no room',
      (tester) async {
    _install(shows: [
      _show('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Running room',
          '2020-01-01', '2099-12-31'),
    ]);
    expect(await _pump(tester), isEmpty);
    expect(find.text('On now'), findsOneWidget);
    expect(find.text('Coming up'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    _install();
    expect(await _pump(tester), isEmpty);
    expect(find.text('On now'), findsNothing);
    expect(find.text('Coming up'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('both reads fail: one line, one Retry, which reads both again',
      (tester) async {
    var broken = true;
    final requests = _install(failing: () => broken, events: [
      {'id': 'e1', 'status': 'published', 'title': 'Artist talk'}
    ]);
    expect(await _pump(tester), isEmpty);
    final programmeTitle = tester.widget<KubusSquareTitle>(
      find.byType(KubusSquareTitle),
    );
    expect(
      programmeTitle.title,
      AppLocalizations.of(tester.element(find.byType(KubusSquareTitle)))!
          .institutionNotionProgramme,
    );
    expect(find.text('Exhibitions and events did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    broken = false;
    requests.clear();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Artist talk'), findsOneWidget);
    expect(find.text('Exhibitions and events did not load.'), findsNothing);
    expect(requests.map((u) => u.path), contains('/api/public-map/venues'));
    expect(
        requests.map((u) => u.path), contains('/api/institutions/$_id/events'));
  });

  testWidgets('an empty first page with more still offers the next',
      (tester) async {
    // Nothing public on the first page, but more behind it.
    _install(hasMore: true, events: [
      {'id': 'e0', 'status': 'draft', 'title': 'Not yet public'}
    ]);
    expect(await _pump(tester), isEmpty);
    expect(find.text('Load more'), findsOneWidget);
    expect(
        tester
            .element(find.text('Load more'))
            .read<EventsProvider>()
            .institutionProgramme(_id)
            ?.nextOffset,
        isNotNull);
  });

  Map<String, Object?> event(String id, String title, DateTime start,
          {DateTime? end,
          String? status,
          String? timeZone,
          String? locationName}) =>
      {
        'id': id,
        'status': 'published',
        'title': title,
        'startsAt': start.toUtc().toIso8601String(),
        if (end != null) 'endsAt': end.toUtc().toIso8601String(),
        if (status != null) 'scheduleStatus': status,
        if (timeZone != null) 'timeZone': timeZone,
        if (locationName != null) 'locationName': locationName,
      };

  testWidgets('a started, unfinished event is on now; an over one is gone',
      (tester) async {
    final now = DateTime.now();
    const hour = Duration(hours: 1);
    _install(events: [
      event('a', 'Started, no end', now.subtract(hour)),
      event('b', 'Long festival', now.subtract(const Duration(days: 2)),
          end: now.add(const Duration(days: 2))),
      event('c', 'Over, no end', now.subtract(const Duration(hours: 4))),
      event('d', 'Over, with end', now.subtract(hour * 5),
          end: now.subtract(hour)),
      event('e', 'Still to come', now.add(hour)),
      event('f', 'Called off', now.subtract(hour), status: 'cancelled'),
    ]);
    expect(await _pump(tester), isEmpty);
    double top(String text) => _top(tester, text);
    expect(top('Started, no end'), greaterThan(top('On now')));
    expect(top('Started, no end'), lessThan(top('Coming up')));
    expect(top('Long festival'), lessThan(top('Coming up')));
    expect(top('Still to come'), greaterThan(top('Coming up')));
    expect(top('Called off'), greaterThan(top('Coming up')));
    expect(find.text('Over, no end'), findsNothing);
    expect(find.text('Over, with end'), findsNothing);
  });

  testWidgets('a row does not repeat the venue whose page this is',
      (tester) async {
    _install(events: [
      {
        ...event('own', 'In the house', DateTime.utc(2099, 12, 10, 12),
            timeZone: 'Europe/Ljubljana', locationName: 'Great hall'),
        'venue': {'id': _id, 'name': 'Moderna galerija'},
      },
      {
        ...event('own2', 'Also in the house', DateTime.utc(2099, 12, 10, 12),
            timeZone: 'Europe/Ljubljana', locationName: 'Moderna galerija'),
        'venue': {'id': _id, 'name': 'Moderna galerija'},
      },
    ]);
    expect(await _pump(tester), isEmpty);
    expect(find.textContaining('Moderna galerija'), findsNothing);
    expect(find.textContaining('\u00b7 Great hall'), findsOneWidget);
  });

  testWidgets('a day-only event speaks its date once, after the title',
      (tester) async {
    _install(events: [
      {
        'id': 'e1',
        'status': 'published',
        'title': 'Artist talk',
        'startsAt': '2099-12-10',
        'scheduleStatus': 'scheduled',
      }
    ]);
    expect(await _pump(tester), isEmpty);
    final row = tester.widget<KubusPressable>(find.ancestor(
        of: find.text('Artist talk'), matching: find.byType(KubusPressable)));
    // R48.5: nothing is written or said for an ordinary future event.
    expect(row.label, 'Artist talk, Event, Thu 10 Dec');
    expect(find.text('Scheduled'), findsNothing);
  });

  for (final locale in [const Locale('en'), const Locale('sl')]) {
    testWidgets(
        'a timed event shows its venue-local day and hour in ${locale.languageCode} at 320 and 2x text',
        (tester) async {
      final now = DateTime.now().toUtc();
      _install(events: [
        event('midnight', 'Midnight event', DateTime.utc(2099, 12, 31, 23, 30),
            status: 'scheduled',
            timeZone: 'Europe/Ljubljana',
            locationName: 'City Gallery'),
        {
          'id': 'day-only',
          'status': 'published',
          'title': 'Day-only event',
          'startsAt': '2100-01-03',
          'timeZone': 'Europe/Ljubljana',
        },
        event('live', 'Live event', now.subtract(const Duration(minutes: 30)),
            timeZone: 'Europe/Ljubljana'),
      ]);
      expect(
        await _pump(
          tester,
          size: const Size(320, 900),
          locale: locale,
          textScale: 2,
        ),
        isEmpty,
      );

      final midnightRow = find.ancestor(
        of: find.text('Midnight event'),
        matching: find.byType(KubusPressable),
      );
      final eventContext = tester.element(find.text('Midnight event'));
      final localDay = DateTime(2100, 1, 1);
      final weekday = DateFormat.E(locale.toString()).format(localDay);
      final monthDay = KubusDateFormat.dMMM(locale.toString()).format(localDay);
      final month = DateFormat.MMM(locale.toString()).format(localDay);
      final time = MaterialLocalizations.of(eventContext).formatTimeOfDay(
        const TimeOfDay(hour: 0, minute: 30),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(eventContext),
      );
      final eventKind =
          AppLocalizations.of(eventContext)!.mapMarkerSubjectTypeEvent;
      expect(
        find.descendant(
          of: midnightRow,
          matching: find.text('$weekday $time · City Gallery'),
        ),
        findsOneWidget,
      );
      // The number stands large over its month.
      expect(
        find.descendant(
            of: midnightRow,
            matching: find.text(locale.languageCode == 'sl' ? '1.' : '1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: midnightRow, matching: find.text(month)),
        findsOneWidget,
      );
      expect(
        tester.widget<KubusPressable>(midnightRow).label,
        'Midnight event, $eventKind, $weekday $monthDay, $time · City Gallery',
      );

      final dayOnlyRow = find.ancestor(
        of: find.text('Day-only event'),
        matching: find.byType(KubusPressable),
      );
      final dayOnlyLabel = tester.widget<KubusPressable>(dayOnlyRow).label;
      expect(dayOnlyLabel, isNot(contains(':')));
      expect(dayOnlyLabel, isNot(contains('00:00')));

      expect(
        find.text(AppLocalizations.of(eventContext)!.homeBoardNow),
        findsOneWidget,
      );
      final liveRow = find.ancestor(
        of: find.text('Live event'),
        matching: find.byType(KubusPressable),
      );
      expect(
          tester.widget<KubusPressable>(liveRow).label, isNot(contains(':')));
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in [const Locale('en'), const Locale('sl')]) {
    testWidgets(
        'mixed programme rows name their kind in ${locale.languageCode}',
        (tester) async {
      _install(shows: [
        _show('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'Later room',
            '2098-01-01', '2099-01-01'),
      ], events: [
        event('e1', 'Artist talk', DateTime.utc(2099, 12, 10, 12),
            status: 'scheduled'),
      ]);
      expect(await _pump(tester, locale: locale), isEmpty);
      final l10n =
          AppLocalizations.of(tester.element(find.text('Later room')))!;
      final exhibitionKind = l10n.mapMarkerSubjectTypeExhibition;
      final eventKind = l10n.mapMarkerSubjectTypeEvent;
      final exhibitionRow = find.ancestor(
        of: find.text('Later room'),
        matching: find.byType(KubusPressable),
      );
      final eventRow = find.ancestor(
        of: find.text('Artist talk'),
        matching: find.byType(KubusPressable),
      );
      expect(
        tester.widget<KubusPressable>(exhibitionRow).label,
        startsWith('Later room, $exhibitionKind,'),
      );
      expect(
        find.descendant(
          of: exhibitionRow,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Text &&
                (widget.data ?? '').startsWith('$exhibitionKind '),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<KubusPressable>(eventRow).label,
        startsWith('Artist talk, $eventKind,'),
      );
      expect(
        find.descendant(of: eventRow, matching: find.text(eventKind)),
        findsOneWidget,
      );
    });
  }

  testWidgets('Load more is set in 15', (tester) async {
    _install(hasMore: true, events: [
      {'id': 'e0', 'status': 'draft', 'title': 'Not yet public'}
    ]);
    expect(await _pump(tester), isEmpty);
    final text = tester.widget<RichText>(find.descendant(
        of: find.text('Load more'), matching: find.byType(RichText)));
    expect(text.text.style!.fontSize, 15);
    expect(text.text.style!.decoration, TextDecoration.underline);
  });

  testWidgets('on the desktop the two groups stand side by side',
      (tester) async {
    _install(shows: [
      _show('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Running room',
          '2020-01-01', '2099-12-31'),
    ], events: [
      {'id': 'e1', 'status': 'published', 'title': 'Artist talk'}
    ]);
    expect(await _pump(tester, size: const Size(1440, 900)), isEmpty);
    final on = tester.getTopLeft(find.text('On now'));
    final up = tester.getTopLeft(find.text('Coming up'));
    expect(up.dy, on.dy);
    expect(up.dx, greaterThan(on.dx + 300));
  });
}
