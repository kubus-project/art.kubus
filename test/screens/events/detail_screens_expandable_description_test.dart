import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/detail/expandable_detail_text.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/widgets/common/kubus_ink_numeral.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/qa_font_loader.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeCollabApi implements CollabApi {
  @override
  String? getAuthToken() => null;

  @override
  Future<List<CollabMember>> listCollaborators(
          String entityType, String entityId) async =>
      const <CollabMember>[];

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async =>
      const <CollabInvite>[];

  @override
  Future<CollabInvite?> inviteCollaborator(String entityType, String entityId,
      String invitedIdentifier, String role) {
    throw UnimplementedError();
  }

  @override
  Future<void> acceptInvite(String inviteId) {
    throw UnimplementedError();
  }

  @override
  Future<void> declineInvite(String inviteId) {
    throw UnimplementedError();
  }

  @override
  Future<void> updateCollaboratorRole(
      String entityType, String entityId, String memberUserId, String role) {
    throw UnimplementedError();
  }

  @override
  Future<void> removeCollaborator(
      String entityType, String entityId, String memberUserId) {
    throw UnimplementedError();
  }
}

class _ShowsProvider extends ExhibitionsProvider {
  _ShowsProvider(this.myExhibitions);
  @override
  final List<Exhibition> myExhibitions;
  int loads = 0;
  bool requestedMine = false;

  @override
  Future<void> loadExhibitions({
    bool refresh = false,
    bool mine = false,
    String? eventId,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 20,
    int offset = 0,
  }) async {
    loads++;
    requestedMine = mine;
  }
}

class _PublicExhibitionProvider extends ExhibitionsProvider {
  _PublicExhibitionProvider(this.exhibition, {this.events = const []});

  final List<KubusEvent> events;

  @override
  List<KubusEvent> programEventsFor(String exhibitionId) => events;

  final Exhibition exhibition;

  @override
  List<Exhibition> get exhibitions => [exhibition];

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async =>
      exhibition;

  @override
  Future<void> recordExhibitionView(String id, {String? source}) async {}

  @override
  Future<List<KubusEvent>> listExhibitionEvents(
    String exhibitionId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async =>
      const [];

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(
    String exhibitionId, {
    bool force = false,
  }) async =>
      null;
}

class _RecordingLauncher extends UrlLauncherPlatform {
  final calls = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    calls.add((url, options.mode));
    return true;
  }
}

final String _longDescription = List.generate(
  40,
  (i) => 'Paragraph $i of a long curatorial description outlining the themes, '
      'artists, and program of this presentation in considerable depth.',
).join('\n');

Future<void> _captureShows(WidgetTester tester, String filename) async {
  const capture = String.fromEnvironment('SHOWS_CAPTURE_DIR');
  if (capture.isEmpty) return;
  final root = tester.binding.rootElement!.renderObject!;
  final layer = root.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(root.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = Directory(capture)..createSync(recursive: true);
    File('${dir.path}/$filename.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Widget _coverComparisonColumn(String label, ProgrammeCoverKind kind) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        const SizedBox(height: 12),
        SizedBox.square(
          dimension: 77,
          child: ProgrammeCoverFallback(kind: kind),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: 360,
          height: 280,
          child: ProgrammeCoverFallback(kind: kind, wide: true),
        ),
      ],
    );

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(
          create: (_) => CollabProvider(api: _FakeCollabApi())),
      ...extraProviders,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      // InkSparkle's fragment shader cannot load in the widget-test
      // environment.
      theme: ThemeData(splashFactory: InkSplash.splashFactory),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

/// Pump enough fake time for post-frame loads to run their course. Each
/// BackendApiService call chains several 800ms secure-storage timeouts in the
/// fake-async zone, so the window must cover all of them or the test fails
/// with pending timers.
Future<void> _settleNetwork(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 850));
  }
}

/// Serves the photographs these records name: a photograph that cannot be
/// read gives way to the drawing. Call the result before the test ends.
Future<VoidCallback> _serveCovers(WidgetTester tester) async {
  final previous = debugNetworkImageHttpClientProvider;
  final pictures = ProfileImageHttpFixture();
  await tester.runAsync(() async {
    final bytes = await pictures.imageBytes(width: 960, height: 540);
    for (final name in ['shared-currents.jpg', 'event-cover.jpg', 'proxy']) {
      pictures.registerImage(name, bytes);
    }
  });
  debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
  return () => debugNetworkImageHttpClientProvider = previous;
}

/// The test view keeps the clock it started with until its metrics change.
void _use24HourClock(WidgetTester tester) {
  tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
  tester.binding.handleMetricsChanged();
  addTearDown(() {
    tester.platformDispatcher.clearAlwaysUse24HourTestValue();
    tester.binding.handleMetricsChanged();
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
  });

  for (final (locale, localeName) in [
    (const Locale('en'), 'English'),
    (const Locale('sl'), 'Slovenian'),
  ]) {
    testWidgets('$localeName public exhibition shows civil dates and source',
        (tester) async {
      // The months are judged in their real letters.
      await tester.runAsync(QaFontLoader.ensureLoaded);
      _use24HourClock(tester);
      // The source stands below the opening.
      tester.view.physicalSize = const Size(2400, 7200);
      addTearDown(tester.view.reset);
      final exhibition = Exhibition.fromJson(const <String, dynamic>{
        'id': 'public-exhibition-fixture',
        'title': 'Synthetic public exhibition',
        'status': 'published',
        'startsAt': '2026-11-20T10:15:00+01:00',
        'endsAt': '2027-01-07T18:45:00+01:00',
        'timeZone': 'Europe/Vienna',
        'endTimeZone': 'Europe/Vienna',
        'sourceUrl': 'https://museum.example/exhibitions/synthetic',
        'locationName': 'Bildraum 07',
        'venueInstitution': {
          'id': '6ef10b33-6d94-4547-b047-044c5ef1e56e',
          'name': 'Bildraum 07',
        },
      });
      final provider = _PublicExhibitionProvider(exhibition);
      addTearDown(provider.dispose);
      final launcher = _RecordingLauncher();
      final originalLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

      await tester.pumpWidget(_wrap(
        locale: locale,
        extraProviders: [
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
        ],
        child: ExhibitionDetailScreen(
          exhibitionId: exhibition.id,
          initialExhibition: exhibition,
          embedded: true,
        ),
      ));
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('programme-schedule-head')),
          findsOneWidget);
      final startEndpoint =
          find.byKey(const ValueKey<String>('programme-schedule-start'));
      final endEndpoint =
          find.byKey(const ValueKey<String>('programme-schedule-end'));
      expect(startEndpoint, findsOneWidget);
      expect(endEndpoint, findsOneWidget);
      // R77: a thin rule at the middle of the digits, with the same room on
      // either side.
      final between =
          find.byKey(const ValueKey<String>('programme-schedule-between'));
      final dash = tester.getRect(
          find.descendant(of: between, matching: find.byType(ColoredBox)));
      final dashColumn = tester.getRect(between);
      final firstDay = tester.getRect(find.byKey(
          const ValueKey<String>('programme-schedule-start-day-number')));
      final lastDay = tester.getRect(find
          .byKey(const ValueKey<String>('programme-schedule-end-day-number')));
      expect(dash.center.dy, closeTo(firstDay.center.dy, 1));
      expect(dash.height, lessThan(2.5));
      expect(dash.width, lessThan(32));
      expect(lastDay.center.dy, closeTo(firstDay.center.dy, .01));
      expect(dashColumn.left - tester.getRect(startEndpoint).right,
          closeTo(tester.getRect(endEndpoint).left - dashColumn.right, .01));
      final schedule = find.byKey(
        const ValueKey<String>('programme-schedule-head'),
      );
      final localeName = locale.languageCode;
      for (final (prefix, date) in [
        (
          'programme-schedule-start',
          DateTime(2026, 11, 20),
        ),
        (
          'programme-schedule-end',
          DateTime(2027, 1, 7),
        ),
      ]) {
        final dayNumber = find.descendant(
          of: schedule,
          matching: find.byKey(ValueKey<String>('$prefix-day-number')),
        );
        expect(dayNumber, findsOneWidget);
        final day = DateFormat.d(localeName).format(date);
        expect(tester.widget<KubusInkNumeral>(dayNumber).text,
            localeName == 'sl' && !day.endsWith('.') ? '$day.' : day);
        expect(
            find.text(DateFormat.EEEE(localeName).format(date)), findsNothing);
        expect(find.text(DateFormat.MMMM(localeName).format(date)),
            findsOneWidget);
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('programme-schedule-head')),
          matching: find.textContaining(RegExp(r'\d{1,2}:\d{2}')),
        ),
        findsNothing,
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionDetailScreen)),
      )!;
      final sourceLabel = l10n.eventDetailOfficialSource('museum.example');
      final source = find.byKey(
        const ValueKey<String>('exhibition-official-source'),
      );
      expect(find.text(sourceLabel), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('exhibition-open-venue')),
          findsOneWidget);
      expect(find.text(l10n.commonPublished), findsNothing);
      // R77: without a photograph the dates take the large place.
      expect(find.byKey(const ValueKey<String>('record-opening-picture')),
          findsNothing);
      final large = tester
          .getSize(find.byKey(const ValueKey<String>('record-opening-square')));
      expect(large.width, large.height);
      // Its size is the room beside the column. This window has no upright
      // menu to keep clear of.
      expect(large.width, closeTo(188.86, .01));
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -420),
      );
      await tester.pumpAndSettle();
      await tester.tap(source);
      await tester.pump();
      expect(launcher.calls, [
        (
          'https://museum.example/exhibitions/synthetic',
          PreferredLaunchMode.externalApplication,
        ),
      ]);
    });
  }

  for (final (localeName, locale) in <(String, Locale)>[
    ('English', Locale('en')),
    ('Slovenian', Locale('sl')),
  ]) {
    testWidgets('$localeName date-only exhibition shows civil dates, no time',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final exhibition = Exhibition.fromJson(const <String, dynamic>{
        'id': 'date-only-exhibition-fixture',
        'title': 'Synthetic date-only exhibition',
        'status': 'published',
        'startsAt': null,
        'endsAt': null,
        'startsOn': '2026-11-20',
        'endsOn': '2027-01-07',
        'timeZone': 'Europe/Vienna',
        'endTimeZone': 'Europe/Vienna',
        'startPrecision': 'date',
        'endPrecision': 'date',
      });
      final provider = _PublicExhibitionProvider(exhibition);
      addTearDown(provider.dispose);
      await tester.pumpWidget(_wrap(
        locale: locale,
        extraProviders: [
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
        ],
        child: ExhibitionDetailScreen(
          exhibitionId: exhibition.id,
          initialExhibition: exhibition,
          embedded: true,
        ),
      ));
      await tester.pump();

      final code = locale.languageCode;
      for (final (prefix, date) in [
        ('programme-schedule-start', DateTime(2026, 11, 20)),
        ('programme-schedule-end', DateTime(2027, 1, 7)),
      ]) {
        final dayNumber = find.byKey(ValueKey<String>('$prefix-day-number'));
        expect(dayNumber, findsOneWidget);
        final day = DateFormat.d(code).format(date);
        expect(tester.widget<KubusInkNumeral>(dayNumber).text,
            code == 'sl' && !day.endsWith('.') ? '$day.' : day);
        expect(find.text(DateFormat.EEEE(code).format(date)), findsNothing);
        expect(find.text(DateFormat.MMMM(code).format(date)), findsOneWidget);
      }
      expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('programme-schedule-head')),
            matching: find.textContaining(RegExp(r'\d{1,2}:\d{2}')),
          ),
          findsNothing);
    });
  }

  testWidgets('exhibition endpoints stay beside each other at 200 percent',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final exhibition = Exhibition.fromJson(const <String, dynamic>{
      'id': 'large-type-exhibition',
      'title': 'Long exhibition title',
      'startsAt': '2026-11-20T10:15:00+01:00',
      'endsAt': '2027-01-07T18:45:00+01:00',
      'timeZone': 'Europe/Vienna',
      'endTimeZone': 'Europe/Vienna',
    });
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);
    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
      ],
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(2),
          ),
          child: ExhibitionDetailScreen(
            exhibitionId: exhibition.id,
            initialExhibition: exhibition,
            embedded: true,
          ),
        ),
      ),
    ));
    await tester.pump();

    final start = find.byKey(
      const ValueKey<String>('programme-schedule-start'),
    );
    final end = find.byKey(const ValueKey<String>('programme-schedule-end'));
    expect(
        tester.getTopLeft(end).dy, closeTo(tester.getTopLeft(start).dy, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('same-day exhibition endpoints use one date and both times',
      (tester) async {
    _use24HourClock(tester);
    final exhibition = Exhibition.fromJson(const <String, dynamic>{
      'id': 'same-day-exhibition',
      'title': 'Same day exhibition',
      'startsAt': '2027-04-12T10:15:00+02:00',
      'endsAt': '2027-04-12T18:45:00+02:00',
      'timeZone': 'Europe/Vienna',
      'endTimeZone': 'Europe/Vienna',
    });
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);
    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
      ],
      child: ExhibitionDetailScreen(
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
        embedded: true,
      ),
    ));
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('programme-schedule-start')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('programme-schedule-end')),
        findsNothing);
    // R77: at this width the hours are the facts beside the picture's place.
    expect(find.text('10:15'), findsOneWidget);
    expect(find.text('18:45'), findsOneWidget);
    expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('programme-schedule-head')),
          matching: find.textContaining(RegExp(r'\d{1,2}:\d{2}')),
        ),
        findsNothing);
    // R77: one day is drawn as an event is, and the hours stand beside it.
    expect(find.byKey(const ValueKey<String>('public-event-day-number')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'exhibition detail places map action after matching public venue projection',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(QaFontLoader.ensureLoaded);
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    const exhibitionId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/public-map/venues') {
        return http.Response('{}', 404);
      }
      return http.Response(
        jsonEncode({
          'data': {
            'venues': [
              {
                'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
                'institutionId': institutionId,
                'name': 'Bildraum 07',
                'lat': 48.207,
                'lng': 16.371,
                'items': [
                  {
                    'id': exhibitionId,
                    'type': 'exhibition',
                    'title': 'Bildraum show'
                  },
                ],
              },
            ],
          },
        }),
        200,
      );
    }));
    final exhibition = Exhibition.fromJson(const <String, dynamic>{
      'id': exhibitionId,
      'title': 'Bildraum show',
      'status': 'published',
      'venueInstitution': {'id': institutionId, 'name': 'Bildraum 07'},
      'locationName': 'Bildraum 07',
    });
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);
    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
      ],
      child: ExhibitionDetailScreen(
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
        embedded: true,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('exhibition-open-venue')),
    );
    await tester.pumpAndSettle();
    await _captureShows(tester, 'exhibition-detail-map-action-phone');
    expect(find.byKey(const ValueKey<String>('exhibition-open-venue')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('public-venue-map-exhibition')),
        findsOneWidget);
  });

  testWidgets('event detail uses the exact projected venue marker',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const institutionId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
    const eventId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
    final requests = <http.Request>[];
    final event = <String, Object?>{
      'id': eventId,
      'title': 'Synthetic public opening',
      'status': 'published',
      'venue': {'id': institutionId, 'name': 'Bildraum 07'},
      'locationProvenance': {
        'kind': 'verified_venue',
        'institutionId': institutionId,
      },
    };
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/public-map/venues') {
        return http.Response(
          jsonEncode({
            'data': {
              'venues': [
                {
                  'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
                  'institutionId': institutionId,
                  'name': 'Bildraum 07',
                  'lat': 48.207,
                  'lng': 16.371,
                  'items': [
                    {
                      'id': eventId,
                      'type': 'event',
                      'title': 'Synthetic public opening'
                    },
                  ],
                },
              ],
            },
          }),
          200,
        );
      }
      final body = switch (request.url.path) {
        '/api/events/$eventId' => {
            'success': true,
            'data': {'event': event}
          },
        '/api/events/$eventId/poap' => {
            'success': true,
            'data': {'eventId': eventId, 'poap': null},
          },
        '/api/events/$eventId/exhibitions' => {
            'success': true,
            'data': {'exhibitions': []},
          },
        '/api/collab/events/$eventId/members' => {
            'success': true,
            'data': {'members': []},
          },
        _ => {'success': true, 'data': <String, Object?>{}},
      };
      return http.Response(jsonEncode(body), 200);
    }));
    final initial = KubusEvent.fromJson(event);
    await tester.pumpWidget(_wrap(
      child: EventDetailScreen(
        eventId: eventId,
        initialEvent: initial,
        programmePresentation: true,
      ),
    ));
    await _settleNetwork(tester);
    final institutionAction =
        find.byKey(const ValueKey<String>('event-open-venue'));
    final mapAction =
        find.byKey(const ValueKey<String>('public-venue-map-event'));
    expect(institutionAction, findsOneWidget);
    expect(mapAction, findsOneWidget);
    final request = requests.singleWhere(
      (entry) => entry.url.path == '/api/public-map/venues',
    );
    expect(request.url.queryParameters['institutionId'], institutionId);
    expect(request.headers['authorization'], isNull);
  });

  testWidgets('timed public exhibition formats venue-local date and time',
      (tester) async {
    _use24HourClock(tester);
    final exhibition = Exhibition.fromJson(const <String, dynamic>{
      'id': 'timed-public-exhibition-fixture',
      'title': 'Synthetic timed exhibition',
      'status': 'published',
      'startsAt': '2027-12-10T23:30:00.000Z',
      'endsAt': '2027-12-11T01:15:00.000Z',
      'timeZone': 'Europe/Vienna',
      'endTimeZone': 'Europe/Vienna',
    });
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider),
      ],
      child: ExhibitionDetailScreen(
        exhibitionId: exhibition.id,
        initialExhibition: exhibition,
        embedded: true,
      ),
    ));
    await tester.pump();

    final schedule = find.byKey(
      const ValueKey<String>('programme-schedule-head'),
    );
    final day = find.byKey(
      const ValueKey<String>('public-event-day-number'),
    );
    expect(tester.widget<KubusInkNumeral>(day).text,
        DateFormat.d('en').format(DateTime(2027, 12, 11)));
    // R77: one exhibition day names its weekday, as an event does.
    expect(find.text(DateFormat.EEEE('en').format(DateTime(2027, 12, 11))),
        findsOneWidget);
    expect(find.text(DateFormat.MMMM('en').format(DateTime(2027, 12, 11))),
        findsOneWidget);
    expect(find.descendant(of: schedule, matching: find.text('2027')),
        findsNothing);
    expect(find.text('00:30–02:15'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('programme-schedule-end-day-number')),
      findsNothing,
    );
  });

  testWidgets(
      'event and exhibition geometric covers remain distinct at list and detail sizes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(QaFontLoader.ensureLoaded);
    await tester.pumpWidget(_wrap(
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _coverComparisonColumn('Event', ProgrammeCoverKind.event),
              const SizedBox(width: 48),
              _coverComparisonColumn(
                'Exhibition',
                ProgrammeCoverKind.exhibition,
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await _captureShows(tester, 'programme-cover-fallbacks-side-by-side');
    expect(find.byType(ProgrammeCoverFallback), findsNWidgets(4));
  });

  testWidgets('ExhibitionDetailScreen clamps a long description and expands it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final exhibition = Exhibition(
      id: 'ex-1',
      title: 'Long Form Exhibition',
      description: _longDescription,
    );

    await tester.pumpWidget(
      _wrap(
        child: ExhibitionDetailScreen(
          exhibitionId: 'ex-1',
          initialExhibition: exhibition,
          embedded: true,
        ),
      ),
    );
    await _settleNetwork(tester);

    final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionDetailScreen)))!;

    expect(find.byType(ExpandableDetailText), findsOneWidget);

    final more = find.text(l10n.detailShowMore);
    await Scrollable.ensureVisible(tester.element(more), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(more.hitTestable(), findsOneWidget);
    await tester.tap(more);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.detailShowLess), findsOneWidget);
    await _settleNetwork(tester);
  });

  final backGlyph = find.byWidgetPredicate(
    (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.back,
  );

  testWidgets('pushed exhibition phone page owns one island and returns once',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final exhibition = Exhibition(id: 'phone-page', title: 'Tihi tokovi');
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);
    await tester.pumpWidget(_wrap(
      locale: const Locale('sl'),
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider)
      ],
      child: Builder(
          builder: (context) => Scaffold(
                  body: TextButton(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ExhibitionDetailScreen(
                      exhibitionId: exhibition.id,
                      initialExhibition: exhibition),
                )),
                child: const Text('Razstave'),
              ))),
    ));
    await tester.tap(find.text('Razstave'));
    await _settleNetwork(tester);
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byType(KubusIsland), findsOneWidget);
    expect(backGlyph, findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.text(exhibition.title), findsOneWidget);
    await tester.tap(backGlyph);
    await tester.pumpAndSettle();
    expect(find.text('Razstave'), findsOneWidget);
    expect(find.byType(ExhibitionDetailScreen), findsNothing);
  });

  testWidgets('wide exhibition page delegates Back to the upright shell',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final exhibition = Exhibition(id: 'shell-page', title: 'Shared currents');
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);
    var pops = 0;
    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider)
      ],
      child: Stack(children: [
        KubusIslandScope(
          uprightInset: KubusIslandMetrics.uprightInset(1440),
          openPlaces: () {},
          child: ExhibitionDetailScreen(
              exhibitionId: exhibition.id,
              initialExhibition: exhibition,
              embedded: true),
        ),
        Positioned(
            left: KubusIslandMetrics.uprightRailLeft(1440),
            width: KubusIslandMetrics.thickness,
            top: 0,
            bottom: 0,
            child: KubusUprightIslands(
              selected: const {KubusPlace.home},
              onPressed: (_) {},
              onOpen: () {},
              onBack: () => pops++,
            )),
      ]),
    ));
    await _settleNetwork(tester);
    expect(find.byType(KubusPage), findsOneWidget);
    expect(tester.widget(find.byType(ExhibitionDetailScreen)),
        isA<KubusIslandAware>());
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(backGlyph, findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    final media = find.byKey(const ValueKey<String>('record-opening-square'));
    expect(tester.getTopRight(media).dx,
        lessThan(tester.getTopLeft(find.text(exhibition.title)).dx));
    await tester.tap(backGlyph);
    await tester.pump();
    expect(pops, 1);
  });

  testWidgets(
      'compact canonical exhibition leads with its media before identity',
      (tester) async {
    final restoreImages = await _serveCovers(tester);
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const title = 'Shared Currents';
    const location = 'City Gallery';
    const description =
        'An exhibition about water, memory and collective cultural infrastructure.';
    final exhibition = Exhibition(
      id: 'ex-public',
      title: title,
      description: description,
      locationName: location,
      coverUrl: 'https://example.test/shared-currents.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isPublicEntityView: true,
          child: ExhibitionDetailScreen(
            exhibitionId: exhibition.id,
            initialExhibition: exhibition,
            embedded: true,
          ),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('record-opening-picture'));
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(backGlyph, findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(find.text(title), findsOneWidget);
    // R77: beside the square and under the name.
    expect(find.text(location), findsNWidgets(2));
    expect(find.text(description), findsOneWidget);
    // R77: the old action row is the equal pair under the name.
    final save = tester
        .getRect(find.byKey(const ValueKey<String>('exhibition-save-action')));
    final invite = tester.getRect(
        find.byKey(const ValueKey<String>('exhibition-invite-action')));
    expect(save.left, 21);
    expect(invite.right, 369);
    expect(invite.top, greaterThanOrEqualTo(save.top));
    expect(
        find.byTooltip(AppLocalizations.of(
          tester.element(find.byType(ExhibitionDetailScreen)),
        )!
            .commonActions),
        findsOneWidget);
    expect(media, findsOneWidget);
    expect(tester.getTopLeft(media).dy,
        lessThan(tester.getTopLeft(find.text(title)).dy));
    expect(tester.getTopLeft(media).dy,
        lessThan(tester.getTopLeft(find.text(description)).dy));
    expect(tester.widget<Text>(find.text(title)).style?.fontSize,
        greaterThanOrEqualTo(32));
    restoreImages();
  });

  testWidgets('public exhibition keeps the ordinary phone page frame',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final exhibition = Exhibition(id: 'shared-frame', title: 'Shared currents');
    final provider = _PublicExhibitionProvider(exhibition);
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider)
      ],
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DesktopShellScope(
                  pushScreen: (_) {},
                  popScreen: () {},
                  navigateToRoute: (_) {},
                  openNotifications: () {},
                  openFunctionsPanel: (_, {content}) {},
                  setFunctionsPanelContent: (_) {},
                  closeFunctionsPanel: () {},
                  canPop: true,
                  isPublicEntityView: true,
                  child: ExhibitionDetailScreen(
                    exhibitionId: exhibition.id,
                    initialExhibition: exhibition,
                  ),
                ),
              ),
            ),
            child: const Text('Open exhibition'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open exhibition'));
    await _settleNetwork(tester);

    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byType(SafeArea), findsWidgets);
    expect(find.text(exhibition.title), findsOneWidget);
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(find.text('Open exhibition'), findsOneWidget);
  });

  for (final wide in [false, true]) {
    testWidgets(
        'exhibition wraps title and preserves programme rights wide=$wide',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(wide ? 1440 : 320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final exhibition = Exhibition(
        id: 'exhibition-layout',
        title: 'Razstava o vodi, gibanju in spominu na življenje ob reki',
        myRole: wide ? 'curator' : 'viewer',
      );
      final provider = _PublicExhibitionProvider(exhibition, events: [
        KubusEvent(
            id: 'opening',
            title: 'Opening',
            startsAt: DateTime.utc(2027, 1, 5, 14)),
        KubusEvent(id: 'talk', title: 'Talk'),
      ]);
      addTearDown(provider.dispose);
      await tester.pumpWidget(_wrap(
        locale: Locale(wide ? 'en' : 'sl'),
        extraProviders: [
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: provider)
        ],
        child: Builder(
            builder: (context) => Theme(
                  data: wide ? Theme.of(context) : ThemeData.dark(),
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(wide ? 1 : 1.3)),
                    child: ExhibitionDetailScreen(
                        exhibitionId: exhibition.id,
                        initialExhibition: exhibition),
                  ),
                )),
      ));
      await _settleNetwork(tester);
      final title = find.text(exhibition.title);
      expect(title, findsOneWidget);
      expect(tester.widget<Text>(title).maxLines, isNull);
      final l10n = AppLocalizations.of(tester.element(title))!;
      final square = tester
          .getSize(find.byKey(const ValueKey<String>('record-opening-square')));
      expect(square.aspectRatio, closeTo(1, .01));
      expect(find.text(l10n.venueProgrammeEventsCount(2)), findsOneWidget);
      final sections =
          tester.widgetList<KubusSquareTitle>(find.byType(KubusSquareTitle));
      expect(sections.map((s) => s.title), [
        l10n.exhibitionDetailProgramTitle,
        if (wide) l10n.exhibitionCreatorWorksStep,
      ]);
      // Without works a visitor sees no empty section; the curator does, after
      // the programme.
      final first = tester.getTopLeft(find.text('Opening'));
      final next = tester.getTopLeft(find.text('Talk'));
      if (wide) {
        expect(first.dx, lessThan(next.dx));
      } else {
        expect(first.dy, lessThan(next.dy));
      }
      expect(find.text(l10n.exhibitionDetailProgramCreateEvent),
          wide ? findsOneWidget : findsNothing);
      expect(find.byTooltip(l10n.exhibitionDetailProgramRemoveEvent),
          wide ? findsNWidgets(2) : findsNothing);
      expect(find.text(l10n.commonPublish), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop canonical exhibition leads with media left of identity',
      (tester) async {
    final restoreImages = await _serveCovers(tester);
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final exhibition = Exhibition(
      id: 'ex-desktop-public',
      title: 'Shared Currents',
      coverUrl: 'https://example.test/shared-currents.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isPublicEntityView: true,
          child: ExhibitionDetailScreen(
            exhibitionId: exhibition.id,
            initialExhibition: exhibition,
            embedded: true,
          ),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('record-opening-picture'));
    final title = find.text('Shared Currents');
    expect(media, findsOneWidget);
    expect(tester.getTopRight(media).dx, lessThan(tester.getTopLeft(title).dx));
    expect(tester.getTopLeft(media).dy,
        lessThanOrEqualTo(tester.getTopLeft(title).dy));
    restoreImages();
  });

  testWidgets('EventDetailScreen clamps a long description and expands it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-1',
      title: 'Long Form Event',
      description: _longDescription,
    );

    await tester.pumpWidget(
      _wrap(
        child: EventDetailScreen(eventId: 'ev-1', initialEvent: event),
      ),
    );
    await _settleNetwork(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!;

    expect(find.byType(ExpandableDetailText), findsOneWidget);

    final showMore = find.text(l10n.detailShowMore);
    for (var attempt = 0;
        attempt < 8 && tester.getTopLeft(showMore).dy > 860;
        attempt++) {
      await tester.dragFrom(const Offset(200, 820), const Offset(0, -450));
      await tester.pumpAndSettle();
    }
    await tester.tap(showMore);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.detailShowLess), findsOneWidget);
    await _settleNetwork(tester);
  });

  testWidgets('compact canonical event leads with its media before identity',
      (tester) async {
    final restoreImages = await _serveCovers(tester);
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const title = 'Art by the River';
    const description =
        'A public walk connecting artworks, artists and river landscapes.';
    final event = KubusEvent(
      id: 'ev-public',
      title: title,
      description: description,
      coverUrl: 'https://example.test/event-cover.jpg',
      locationName: 'Špica',
      city: 'Ljubljana',
      lat: 46.05,
      lng: 14.5,
      startsAt: DateTime.utc(2026, 9, 12),
      status: 'published',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isPublicEntityView: true,
          child: EventDetailScreen(eventId: event.id, initialEvent: event),
        ),
      ),
    );
    await _settleNetwork(tester);

    final cover = find.byKey(const ValueKey<String>('record-opening-picture'));
    expect(find.text(title), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    // R77: the old action row is the equal pair under the name.
    final save =
        tester.getRect(find.byKey(const ValueKey<String>('event-save-action')));
    final invite = tester
        .getRect(find.byKey(const ValueKey<String>('event-invite-action')));
    expect(save.left, 21);
    expect(invite.right, 369);
    expect(invite.top, greaterThanOrEqualTo(save.top));
    expect(
        find.byTooltip(AppLocalizations.of(
          tester.element(find.byType(EventDetailScreen)),
        )!
            .commonMore),
        findsOneWidget);
    expect(tester.widget<Text>(find.text(title)).style?.fontSize,
        greaterThanOrEqualTo(32));
    expect(cover, findsOneWidget);
    final mapAction = find.text(
      AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!
          .commonOpenOnMap,
    );
    expect(mapAction, findsNothing);
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.text(title)).dy));
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.text(description)).dy));
    restoreImages();
  });

  testWidgets('ordinary compact event retains its existing media-first order',
      (tester) async {
    final restoreImages = await _serveCovers(tester);
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-in-app',
      title: 'In-app Event',
      coverUrl: 'https://example.test/event-cover.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: EventDetailScreen(eventId: event.id, initialEvent: event),
      ),
    );
    await _settleNetwork(tester);

    final cover = find.byKey(const ValueKey<String>('record-opening-picture'));
    expect(cover, findsOneWidget);
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.text(event.title)).dy));
    expect(find.byType(KubusPage), findsOneWidget);
    expect(find.byType(KubusPhoneIsland), findsOneWidget);
    restoreImages();
  });

  testWidgets('desktop canonical event keeps media beside identity',
      (tester) async {
    final restoreImages = await _serveCovers(tester);
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-desktop-public',
      title: 'Art by the River',
      coverUrl: 'https://example.test/event-cover.jpg',
      status: 'published',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isPublicEntityView: true,
          child: EventDetailScreen(eventId: event.id, initialEvent: event),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('record-opening-picture'));
    final title = find.text('Art by the River');
    expect(media, findsOneWidget);
    expect(tester.getTopLeft(media).dx, lessThan(tester.getTopLeft(title).dx));
    expect(tester.getTopLeft(media).dy,
        lessThanOrEqualTo(tester.getTopLeft(title).dy));
    restoreImages();
  });

  testWidgets(
      'Exhibitions uses one role-filtered list and the board 025 phone grid',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shows = _ShowsProvider(const [
      Exhibition(id: 'a', title: 'Water studies', status: 'draft'),
      Exhibition(id: 'b', title: 'Rooms for listening', myRole: 'owner'),
      Exhibition(id: 'c', title: 'With the studio', myRole: 'viewer'),
      Exhibition(id: 'd', title: 'Unrecognized role', myRole: 'unsupported'),
    ]);
    String? selected;
    int creates = 0;
    await tester.pumpWidget(_wrap(
      extraProviders: [
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: shows)
      ],
      child: Scaffold(
          body: ExhibitionListScreen(
        embedded: true,
        onCreateExhibition: () => creates++,
        onOpenExhibition: (show) => selected = show.id,
      )),
    ));
    await tester.pumpAndSettle();
    expect(shows.requestedMine, isTrue);
    expect(find.text('2 yours · 1 with others'), findsOneWidget);
    expect(find.byType(HomeChoices), findsOneWidget);
    expect(find.byType(LiquidGlassCard), findsNothing);
    final first = find.byKey(const ValueKey('show-cover-a'));
    final second = find.byKey(const ValueKey('show-cover-b'));
    // The list starts on the page's margin, one step under the two choices.
    expect(
        tester.getRect(first),
        Rect.fromLTWH(
            21, tester.getRect(find.byType(HomeChoices)).bottom + 34, 77, 77));
    expect(tester.getTopLeft(second).dy - tester.getTopLeft(first).dy, 98);
    expect(tester.getTopLeft(find.text('Water studies')).dx, 111);
    await tester.tap(find.text('Water studies'));
    expect(selected, 'a');
    await tester.tap(find.byTooltip('Create exhibition'));
    expect(creates, 1);
    await tester.tap(find.text('With others'));
    await tester.pumpAndSettle();
    expect(find.text('Water studies'), findsNothing);
    await tester.tap(find.text('With the studio'));
    expect(selected, 'c');
    // The line under the list is gone; a screen reader still hears the actions.
    expect(find.text('More: View details, Share.'), findsNothing);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics &&
            widget.properties.hint == 'More: View details, Share.'),
        findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (width, columns) in [(1440.0, 2), (2000.0, 2)]) {
    for (final locale in ['en', 'sl']) {
      for (final scale in [1.0, 1.2]) {
        testWidgets(
            'Exhibitions fits wrapped rows at ${width}px, $locale, scale $scale',
            (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.runAsync(QaFontLoader.ensureLoaded);
          final themes = ThemeProvider();
          final (title, location) = locale == 'sl'
              ? (
                  'Kjer se reka razcepi: zbirka risb, posnetkov in spominov o mestu',
                  'Center za sodobno umetnost in raziskovanje prostora pri starem mestnem parku',
                )
              : (
                  'Where the River Divides: Drawings, Recordings and Memories of a City',
                  'Centre for Contemporary Art and Spatial Research beside the old city park',
                );
          final shows = _ShowsProvider([
            Exhibition(
              id: 'wrapped',
              title: title,
              locationName: location,
              status: 'published',
            ),
            for (var index = 1; index <= columns * 2; index++)
              Exhibition(id: '$index', title: 'Water $index', status: 'draft'),
          ]);
          String? selected;
          await tester
              .pumpWidget(ChangeNotifierProvider<ExhibitionsProvider>.value(
            value: shows,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: themes.lightTheme
                  .copyWith(splashFactory: InkSplash.splashFactory),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: TextScaler.linear(scale),
                ),
                child: child!,
              ),
              home: Material(
                child: ExhibitionListScreen(
                  embedded: true,
                  onOpenExhibition: (show) => selected = show.id,
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          Finder coverFor(String id) => find.byKey(ValueKey('show-cover-$id'));
          Rect cover(String id) => tester.getRect(coverFor(id));
          Finder cellFor(String id) => find
              .ancestor(
                of: coverFor(id),
                matching: find.byType(IndexedSemantics),
              )
              .first;
          final heading = tester.getRect(find.text(title));
          final caption = tester.getRect(find.textContaining(location));
          final wrapped = cover('wrapped');
          final nextRow = cover('$columns');
          final lastRow = cover('${columns * 2}');
          expect(heading.bottom - caption.top, greaterThan(77));
          expect(wrapped.width, closeTo(77, .01));
          expect(wrapped.height, closeTo(77, .01));
          expect(cover('1').left, greaterThan(wrapped.right));
          expect(cover('${columns - 1}').top, wrapped.top);
          expect(nextRow.left, wrapped.left);
          expect(nextRow.top - heading.bottom, closeTo(21, 0.01));
          expect(lastRow.left, nextRow.left);
          expect(lastRow.top - nextRow.top, 98);
          expect(tester.getSize(cellFor('${columns * 2}')).width,
              tester.getSize(cellFor('$columns')).width);

          for (final (index, show) in shows.myExhibitions.indexed) {
            expect(
                tester.widget<IndexedSemantics>(cellFor(show.id)).index, index);
          }
          await _captureShows(
              tester, 'shows-wrap-${width.toInt()}-$locale-$scale');

          FocusNode focusOf(Finder finder) => Focus.of(tester.element(finder));
          final firstTitle = focusOf(find.text(title));
          final firstMore = focusOf(find
              .descendant(
                  of: find.byTooltip(
                      AppLocalizations.of(tester.element(find.text(title)))!
                          .commonMore),
                  matching: find.byType(KubusIcon))
              .first);
          final secondTitle = focusOf(find.text('Water 1'));
          firstTitle.requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(firstMore.hasPrimaryFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(secondTitle.hasPrimaryFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          expect(selected, '1');
          await tester.tap(find.text('Water ${columns * 2}'));
          expect(selected, '${columns * 2}');
          expect(tester.takeException(), isNull);
        }, skip: kIsWeb);
      }
    }
  }

  for (final (width, locale, dark) in [
    (390.0, 'en', false),
    (390.0, 'en', true),
    (320.0, 'sl', true),
    (1440.0, 'sl', false),
  ]) {
    testWidgets(
        'Exhibitions renders and navigates at ${width}px, $locale, dark=$dark',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final themes = ThemeProvider();
      final shows = _ShowsProvider([
        Exhibition(
            id: 'a',
            title: 'Rooms for listening',
            myRole: 'owner',
            status: 'published',
            locationName: 'Cukrarna',
            startsAt: DateTime(2020),
            endsAt: DateTime(2099)),
        const Exhibition(id: 'b', title: 'Water studies', status: 'draft'),
        Exhibition(
            id: 'c',
            title: 'Night walks',
            myRole: 'host',
            status: 'published',
            endsAt: DateTime(2020, 11, 30)),
        const Exhibition(
            id: 'd', title: 'Fixture collaboration', myRole: 'viewer'),
      ]);
      await tester.pumpWidget(ChangeNotifierProvider<ExhibitionsProvider>.value(
        value: shows,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: (dark ? themes.darkTheme : themes.lightTheme)
              .copyWith(splashFactory: InkSplash.splashFactory),
          home: DesktopShellScope(
            pushScreen: (_) {},
            popScreen: () {},
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: true,
            child: Scaffold(
                body: MediaQuery.withClampedTextScaling(
              minScaleFactor: width == 320 ? 1.5 : 1,
              maxScaleFactor: width == 320 ? 1.5 : 1,
              child: const ExhibitionListScreen(embedded: true),
            )),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final screen = tester.element(find.byType(ExhibitionListScreen));
      final l10n = AppLocalizations.of(screen)!;
      expect(find.text(l10n.exhibitionListCounts(3, 1)), findsOneWidget);
      final a = tester.getRect(find.byKey(const ValueKey('show-cover-a')));
      final b = tester.getRect(find.byKey(const ValueKey('show-cover-b')));
      if (width == 390) {
        expect(
            a,
            Rect.fromLTWH(21,
                tester.getRect(find.byType(HomeChoices)).bottom + 34, 77, 77));
        expect(b.top - a.top, 98);
      } else if (width == 1440) {
        expect(b.top, a.top);
        expect(b.left, greaterThan(a.right));
      }
      await _captureShows(
          tester, 'shows-${width.toInt()}-$locale-${dark ? 'dark' : 'light'}');
      // Inside the app its menu carries the one Back.
      expect(find.byTooltip(l10n.commonBack), findsNothing);
      expect(tester.takeException(), isNull);
    }, skip: kIsWeb);
  }
}
