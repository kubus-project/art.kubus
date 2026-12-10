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
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../support/product_surface_harness.dart';

const _title = 'Museum evening';
const _sourceUrl = 'https://museum.example/programme/evening';
const _credit = 'Data © OpenStreetMap contributors (ODbL)';
const _venue = {
  'id': 'venue-1',
  'name': 'Test Museum',
  'publicUrl': 'https://museum.example/',
  'city': null,
  'country': null,
};
const _event = {
  'id': 'event-1',
  'title': _title,
  'status': 'published',
  'scheduleStatus': 'scheduled',
  'startsAt': '2026-12-17T23:30:00.000Z',
  'endsAt': null,
  'lat': 46.0499424,
  'lng': 14.5198192,
  'timeZone': 'Europe/Ljubljana',
  'venue': _venue,
  'sourceAttribution': {'label': 'museum.example', 'sourceUrl': _sourceUrl},
  'locationProvenance': {
    'kind': 'verified_venue',
    'institutionId': 'venue-1',
    'dataSources': [
      {
        'id': 'osm',
        'attributionLine': _credit,
        'license': 'ODbL-1.0',
        'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
        'copyrightUrl': 'https://www.openstreetmap.org/copyright',
        'exportUrl': '/api/open-data/institutions-odbl.geojson',
        'fields': ['coordinates'],
      },
    ],
  },
};

class _RecordingLauncher extends UrlLauncherPlatform {
  final launches = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return true;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  test('ordinary event decoder preserves supplied metadata through copying',
      () {
    final event = KubusEvent.fromJson(_event);
    final copied = KubusEvent.fromJson(event.copyWith(title: 'New').toJson());
    expect(copied.sourceAttribution?.sourceUrl, Uri.parse(_sourceUrl));
    expect(copied.timeZone, 'Europe/Ljubljana');
    expect(copied.scheduleStatus, 'scheduled');
    expect(copied.status, 'published');
    expect(copied.lat, 46.0499424);
    expect(copied.lng, 14.5198192);
    expect(copied.venue?.publicUrl, Uri.parse('https://museum.example/'));
    expect(copied.hasVerifiedVenue, isTrue);
    expect(
        copied.locationProvenance?.dataSources.single.fields, ['coordinates']);
    expect(copied.endsAt, isNull);
  });

  test('verified venue credit does not imply a missing licence', () {
    final event = KubusEvent.fromJson({
      'venue': _venue,
      'locationProvenance': {
        'kind': 'verified_venue',
        'institutionId': 'venue-1',
        'dataSources': [
          {
            'id': 'osm',
            'attribution': '© OpenStreetMap contributors',
            'licenseUrl': 'javascript:alert(1)',
            'fields': ['coordinates'],
          },
        ],
      },
    });
    final copied = KubusEvent.fromJson(event.toJson());
    final source = copied.locationProvenance!.dataSources.single;
    expect(source.attributionLine, '© OpenStreetMap contributors');
    expect(source.license, isNull);
    expect(source.licenseUrl, isNull);
  });

  test(
      'a sparse public revision preserves omitted detail and clears supplied nulls',
      () {
    final old = KubusEvent.fromJson({
      ..._event,
      'description': 'Detail-only notes',
      'myRole': 'editor',
      'host': {'id': 'host-1', 'displayName': 'Curator'},
    });
    final changed = KubusEvent.fromJson({
      'id': old.id,
      'title': 'A different date',
      'starts_at': null,
      'scheduleStatus': 'postponed',
      'venue': null,
      'locationProvenance': null,
      'my_role': null,
    }).mergePublicSummary(old);
    expect(changed.title, 'A different date');
    expect(changed.scheduleStatus, 'postponed');
    expect(changed.startsAt, isNull);
    expect(changed.venue, isNull);
    expect(changed.locationProvenance, isNull);
    expect(changed.sourceAttribution?.sourceUrl, Uri.parse(_sourceUrl));
    expect(changed.description, 'Detail-only notes');
    expect(changed.myRole, 'editor');
    expect(changed.host?.displayName, 'Curator');
  });

  testWidgets('programme opens the singleton and links to the official source',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final requests = <String>[];
    final detailScreen = find.byType(EventDetailScreen);
    final source = find.descendant(
      of: detailScreen,
      matching: find.text('Uradni vir · Museum programme'),
    );
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add(path);
      final body = switch (path) {
        '/api/institutions/venue-1/events' => {
            'success': true,
            'institution': _venue,
            'events': [
              {..._event, 'scheduleStatus': 'postponed'}
            ],
            'pagination': {'hasMore': false},
          },
        '/api/events/event-1' => {
            'success': true,
            'data': {
              'event': {
                ..._event,
                'scheduleStatus': 'cancelled',
                'sourceAttribution': {
                  'label': 'Museum programme',
                  'sourceUrl': _sourceUrl,
                },
              },
            },
          },
        '/api/events/event-1/exhibitions' => {
            'success': true,
            'data': {'exhibitions': []},
          },
        '/api/events/event-1/poap' => {
            'success': true,
            'data': {'eventId': 'event-1', 'poap': null},
          },
        '/api/collab/events/event-1/members' => {
            'success': true,
            'data': {'members': []},
          },
        _ => {'success': true, 'data': <String, dynamic>{}},
      };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    final originalLauncher = UrlLauncherPlatform.instance;
    final launcher = _RecordingLauncher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    final priorErrorHandler = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        locale: const Locale('sl'),
        child: const Scaffold(
            body: InstitutionProgramme(institutionId: 'venue-1')),
      );
      final date = DateFormat.MMMd('sl').format(DateTime(2026, 12, 18));
      expect(find.text(date), findsOneWidget);
      expect(find.text('Test Museum'), findsOneWidget);
      expect(find.text('Prestavljen'), findsOneWidget);
      await tester.tap(find.text(_title));
      await tester.pump();

      bool detailIsReady() {
        final detail = detailScreen.evaluate().singleOrNull;
        if (detail == null) return false;
        final route = ModalRoute.of(detail);
        final events = detail.read<EventsProvider>();
        return route?.isCurrent == true &&
            route?.animation?.isCompleted == true &&
            events.isEventDetailHydrated('event-1') &&
            source.evaluate().length == 1;
      }

      // The routed detail paints a continuously animated background. Wait for
      // the finite route transition and the singleton's distinct source label.
      for (var frame = 0; frame < 40 && !detailIsReady(); frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(detailIsReady(), isTrue,
          reason: 'Event detail did not open and render its API source label '
              'within 2 seconds. Requests: $requests');
    } finally {
      FlutterError.onError = priorErrorHandler;
    }
    expect(errors, isEmpty);
    expect(
      requests,
      containsAllInOrder(
          ['/api/institutions/venue-1/events', '/api/events/event-1']),
    );
    expect(
        requests.where((path) => path == '/api/events/event-1'), hasLength(1));
    final detail = tester.element(detailScreen);
    final material = MaterialLocalizations.of(detail);
    final date = material.formatMediumDate(DateTime(2026, 12, 18));
    final time = material.formatTimeOfDay(
      const TimeOfDay(hour: 0, minute: 30),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(detail),
    );
    expect(find.text('$date · $time'), findsOneWidget);
    expect(find.text('Časovni pas dogodka · Europe/Ljubljana'), findsOneWidget);
    expect(find.text('Odpovedan'), findsOneWidget);
    expect(find.text('Preverjeno prizorišče · Test Museum'), findsOneWidget);
    expect(find.text(_credit), findsOneWidget);
    expect(find.text('ODbL-1.0'), findsOneWidget);
    expect(
      find.ancestor(
        of: source,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.link == true,
        ),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(source);
    await tester.tap(source);
    await tester.pump();
    expect(launcher.launches,
        [(_sourceUrl, PreferredLaunchMode.externalApplication)]);
    Navigator.of(detail).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EventDetailScreen), findsNothing);
    expect(find.text('Odpovedan'), findsOneWidget);
    expect(find.text('Prestavljen'), findsNothing);
  });

  testWidgets('desktop hosted detail reads the singleton and keeps actions',
      (tester) async {
    final requests = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add(path);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': path == '/api/events/event-1'
              ? {
                  'event': {..._event, 'myRole': 'admin'},
                }
              : <String, dynamic>{},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));

    final priorErrorHandler = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: true,
          child: const DesktopSubScreen(
            title: _title,
            child: EventDetailScreen(eventId: 'event-1'),
          ),
        ),
      );
    } finally {
      FlutterError.onError = priorErrorHandler;
    }
    expect(errors, isEmpty);
    expect(requests, contains('/api/events/event-1'));
    expect(find.byType(AppBar), findsNothing);
    final detail = tester.element(find.byType(EventDetailScreen));
    final material = MaterialLocalizations.of(detail);
    final date = material.formatMediumDate(DateTime(2026, 12, 18));
    final time = material.formatTimeOfDay(
      const TimeOfDay(hour: 0, minute: 30),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(detail),
    );
    final l10n = AppLocalizations.of(detail)!;
    expect(find.text('$date · $time'), findsOneWidget);
    expect(find.text('Official source · museum.example'), findsOneWidget);
    expect(find.text('Verified venue · Test Museum'), findsOneWidget);
    expect(find.text(_credit), findsOneWidget);
    expect(find.byTooltip(l10n.eventDetailPromoteTooltip), findsOneWidget);
    expect(find.byTooltip(l10n.eventDetailInvitesTooltip), findsOneWidget);
    expect(find.byTooltip(l10n.commonOpenOnMap), findsOneWidget);
  });

  for (final (label, metadata) in [
    ('manual event', <String, dynamic>{}),
    (
      'malformed metadata',
      <String, dynamic>{
        'startsAt': '2026-12-17',
        'sourceAttribution': {'label': ' ', 'sourceUrl': 'javascript:alert(1)'},
        'timeZone': 'Europe/Invalid',
        'venue': {'id': 'venue-2', 'name': 123},
        'locationProvenance': _event['locationProvenance'],
      },
    ),
  ]) {
    testWidgets('$label keeps manual location and omits unsupported metadata',
        (tester) async {
      final event = KubusEvent.fromJson({
        'id': 'manual-1',
        'title': 'Manual event',
        'locationName': 'Riverside steps',
        ...metadata,
      });
      final priorErrorHandler = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: EventDetailScreen(eventId: event.id, initialEvent: event),
      );
      FlutterError.onError = priorErrorHandler;
      expect(errors, isEmpty);
      expect(find.text('Riverside steps'), findsOneWidget);
      expect(find.byTooltip('Share'), findsOneWidget);
      expect(find.textContaining('Official source'), findsNothing);
      expect(find.textContaining('Schedule time zone'), findsNothing);
      expect(find.textContaining('Verified venue'), findsNothing);
      expect(find.text(_credit), findsNothing);
      expect(find.text('ODbL-1.0'), findsNothing);
      if (metadata.isNotEmpty) {
        expect(find.text('2026-12-17'), findsOneWidget);
        expect(find.textContaining('2026-12-17 ·'), findsNothing);
      }
      expect(event.endsAt, isNull);
    });
  }
}
