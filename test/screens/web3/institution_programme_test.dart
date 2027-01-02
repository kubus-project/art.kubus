import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_programme.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app() => ChangeNotifierProvider(
    create: (_) => EventsProvider(),
    child: const MaterialApp(
      locale: Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home:
          Scaffold(body: VenueProgramme(institutionId: 'venue', shows: false)),
    ));

class _EditingApi extends Fake implements BackendApiService {
  @override
  Future<({List<KubusEvent> events, int? nextOffset})?>
      listInstitutionProgramme(String institutionId, {int offset = 0}) async =>
          (
            events: [
              KubusEvent.fromJson({
                'id': 'e1',
                'title': 'First programme',
                'status': 'published',
              })
            ],
            nextOffset: null
          );

  @override
  Future<KubusEvent?> getEvent(String id) async => KubusEvent.fromJson({
        'id': id,
        'title': 'Full event',
        'status': 'published',
        'scheduleStatus': 'postponed',
        'sourceAttribution': {
          'label': 'Museum',
          'sourceUrl': 'https://museum.example/event'
        },
      });

  @override
  Future<KubusEvent?> updateEvent(
          String id, Map<String, dynamic> updates) async =>
      KubusEvent.fromJson({'id': id, ...updates});
}

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  test(
      'an editor mutation updates the relation and preserves omitted singleton facts',
      () async {
    final provider = EventsProvider(api: _EditingApi());
    addTearDown(provider.dispose);
    await provider.loadInstitutionProgramme('venue');
    await provider.fetchEvent('e1');
    await provider.updateEvent('e1', {'title': 'Edited event'});
    final row = provider.institutionProgramme('venue')!.events.single;
    expect(row, same(provider.eventById('e1')));
    expect(row.title, 'Edited event');
    expect(row.scheduleStatus, 'postponed');
    expect(row.sourceAttribution?.label, 'Museum');
    await provider.updateEvent('e1', {'status': 'draft'});
    expect(provider.institutionProgramme('venue')!.events, isEmpty);
  });

  testWidgets(
      'desktop shell owns programme event detail and preserves its presentation',
      (tester) async {
    Widget? pushed;
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => EventsProvider(api: _EditingApi()),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DesktopShellScope(
          pushScreen: (screen) => pushed = screen,
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          child: const Scaffold(
              body: VenueProgramme(institutionId: 'venue', shows: false)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('First programme'));
    expect(pushed, isA<DesktopSubScreen>());
    final detail = (pushed as DesktopSubScreen).child as EventDetailScreen;
    expect(detail.programmePresentation, isTrue);
    expect(detail.eventId, 'e1');
    expect(detail.initialEvent?.title, 'First programme');
  });

  testWidgets('loads the next public page and retains the first',
      (tester) async {
    final offsets = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final offset = request.url.queryParameters['offset']!;
      offsets.add(offset);
      return http.Response(
        jsonEncode({
          'success': true,
          'events': [
            {
              'id': 'event-$offset',
              'title': 'Museum event $offset',
              'status': 'published',
              'startsAt': '2099-12-12T19:00:00Z',
              'locationName': 'Cukrarna, Ljubljana',
            },
          ],
          'pagination': {'hasMore': offset == '0'},
        }),
        200,
      );
    }));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Museum event 0'), findsOneWidget);
    expect(find.textContaining('Cukrarna, Ljubljana'), findsOneWidget);
    expect(find.text('Published'), findsNothing);
    expect(find.text('Scheduled'), findsNothing);
    expect(find.textContaining(RegExp(r'^Sat\b')), findsOneWidget);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(offsets, ['0', '1']);
    expect(find.text('Museum event 0'), findsOneWidget);
    expect(find.text('Museum event 1'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets(
      'a singleton update reaches the programme and stale pagination preserves it',
      (tester) async {
    final api = BackendApiService();
    const first = {
      'id': 'e1',
      'title': 'First listing',
      'status': 'published',
      'scheduleStatus': 'scheduled',
      'startsAt': '2099-12-11T12:00:00Z',
      'locationName': 'First room'
    };
    final offsets = <String>[];
    var status = 'published';
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      final offset = request.url.queryParameters['offset'];
      Map<String, dynamic> body;
      if (path == '/api/institutions/venue/events') {
        offsets.add(offset!);
        body = {
          'success': true,
          'events': [
            first,
            if (offset != '0')
              {
                'id': 'e2',
                'title': 'Second listing',
                'status': 'published',
                'scheduleStatus': 'postponed'
              },
          ],
          'pagination': {'hasMore': offset == '0'}
        };
      } else if (path == '/api/events/e1') {
        body = {
          'success': true,
          'data': {
            'event': {
              ...first,
              'title': 'Updated listing',
              'status': status,
              'locationName': 'New room',
              'startsAt': '2099-12-14T12:00:00Z',
              'scheduleStatus': 'cancelled',
              'myRole': 'editor',
              'description': 'Full detail'
            }
          }
        };
      } else {
        throw StateError('Unexpected fixture request: $path');
      }
      return http.Response(jsonEncode(body), 200,
          headers: {'content-type': 'application/json'});
    }));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    // R48.5: nothing is written for an ordinary future event.
    expect(find.text('Scheduled'), findsNothing);
    final provider =
        tester.element(find.byType(VenueProgramme)).read<EventsProvider>();
    expect(provider.events, isEmpty,
        reason: 'Opening a venue must not populate the ordinary search result');
    final full = await provider.fetchEvent('e1', force: true);
    await tester.pump();
    expect(find.text('Updated listing'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Mon\b')), findsOneWidget);
    expect(find.textContaining('New room'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('First listing'), findsNothing);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(offsets, ['0', '1']);
    final rows = provider.institutionProgramme('venue')!.events;
    expect(rows.map((e) => e.id), ['e1', 'e2']);
    expect(rows.first, same(full));
    expect(rows.first.myRole, 'editor');
    expect(rows.first.description, 'Full detail');
    expect(provider.isEventDetailHydrated('e1'), isTrue);
    expect(find.text('Postponed'), findsOneWidget);
    status = 'draft';
    await provider.fetchEvent('e1', force: true);
    await tester.pump();
    expect(find.text('Updated listing'), findsNothing);
    expect(find.text('Second listing'), findsOneWidget);
  });
}
