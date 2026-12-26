// The picture test of the event and exhibition pages (opus-04 step C). It
// writes frames only when KUBUS_VISUAL_OUT names a folder.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

const _eventId = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';
const _exhibitionId = 'b7efce55-ed20-494a-a40f-67cbe051c8c8';
const _venueId = '6ef10b33-6d94-4547-b047-044c5ef1e56e';
const _capture = Key('programme-capture');

class _Events extends EventsProvider {
  _Events(this.record, {this.linked = const [], this.fail = false});
  final KubusEvent record;
  final List<Exhibition> linked;
  final bool fail;

  @override
  List<KubusEvent> get events => [record];
  @override
  KubusEvent? eventById(String id) => record;
  @override
  Future<void> recordEventView(String id, {String? source}) async {}
  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      record;
  @override
  Future<EventPoapStatus?> fetchEventPoap(String id,
      {bool force = false}) async {
    if (fail) throw StateError('synthetic');
    return null;
  }

  @override
  List<Exhibition> exhibitionsForEvent(String id) => linked;
  @override
  Future<List<Exhibition>> loadEventExhibitions(String id,
      {bool refresh = true, int limit = 50, int offset = 0}) async {
    if (fail) throw StateError('synthetic');
    return linked;
  }
}

class _Exhibitions extends ExhibitionsProvider {
  _Exhibitions(this.record, {this.program = const [], this.fail = false});
  final Exhibition record;
  final List<KubusEvent> program;
  final bool fail;

  @override
  List<Exhibition> get exhibitions => [record];
  @override
  Future<void> recordExhibitionView(String id, {String? source}) async {}
  @override
  List<KubusEvent> programEventsFor(String id) => program;
  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async =>
      record;
  @override
  Future<List<KubusEvent>> listExhibitionEvents(String id,
      {bool refresh = true, int limit = 50, int offset = 0}) async {
    if (fail) throw StateError('synthetic');
    return program;
  }

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(String id,
          {bool force = false}) async =>
      null;
}

String _url(String name) => 'https://pictures.example.test/$name';

const _common = <String, Object?>{
  'title': 'Printmaking after dark: an open studio',
  'status': 'published',
  'timeZone': 'Europe/Ljubljana',
  'endTimeZone': 'Europe/Ljubljana',
  'description': 'Bring paper and stay for the first pull. The presses run '
      'until the last sheet is dry.',
  'host': {'id': 'host', 'displayName': 'Grafični atelje'},
  'venueInstitution': {'id': _venueId, 'name': 'Old mill'},
  'venue': {'id': _venueId, 'name': 'Old mill', 'city': 'Ljubljana'},
  'locationName': 'Ljubljana',
  'lat': 46.05,
  'lng': 14.51,
};

const _source = <String, Object?>{
  'sourceAttribution': {
    'label': 'museum.example',
    'sourceUrl': 'https://museum.example/programme',
    'license': 'CC BY 4.0',
    'licenseUrl': 'https://creativecommons.org/licenses/by/4.0/',
  },
  'locationProvenance': {
    'kind': 'verified_venue',
    'institutionId': _venueId,
    'dataSources': [
      {
        'id': 'osm',
        'attributionLine': '© OpenStreetMap contributors',
        'license': 'ODbL-1.0',
        'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
        'copyrightUrl': 'https://www.openstreetmap.org/copyright',
        'exportUrl': '/api/open-data/institutions-odbl.geojson',
        'fields': ['coordinates'],
      },
    ],
  },
};

const _evening = <String, Object?>{
  'startsAt': '2027-03-10T19:00:00+01:00',
  'endsAt': '2027-03-10T21:00:00+01:00',
};

KubusEvent _event(Map<String, Object?> extra) => KubusEvent.fromJson(
    <String, dynamic>{'id': _eventId, ..._common, ...extra});

Exhibition _exhibition(Map<String, Object?> extra) => Exhibition.fromJson(
    <String, dynamic>{'id': _exhibitionId, ..._common, ...extra});

class _Case {
  const _Case(this.name,
      {this.event,
      this.exhibition,
      this.manager = false,
      this.fail = false,
      this.programme = false,
      this.sizes = const [Size(390, 844), Size(1440, 900)],
      this.locale = 'en',
      this.scale = 1,
      this.pushed = false});
  final String name, locale;
  final Map<String, Object?>? event, exhibition;
  final bool manager, fail, programme, pushed;
  final List<Size> sizes;
  final double scale;
}

const _wide = [
  Size(390, 844),
  Size(900, 900),
  Size(1440, 900),
  Size(390, 1900),
];

final _cases = <_Case>[
  const _Case('event-drawing', event: {..._evening, ..._source}, sizes: _wide),
  _Case('event-photo-wide',
      event: {..._evening, ..._source, 'coverUrl': _url('wide.png')},
      sizes: _wide),
  _Case('event-photo-portrait',
      event: {..._evening, 'coverUrl': _url('portrait.png')}),
  _Case('event-photo-16x9', event: {..._evening, 'coverUrl': _url('16x9.png')}),
  _Case('event-photo-200', event: {..._evening, 'coverUrl': _url('small.png')}),
  _Case('event-photo-pending',
      event: {..._evening, 'coverUrl': _url('pending.png')}),
  _Case('event-photo-failed',
      event: {..._evening, 'coverUrl': _url('failure.png')}),
  const _Case('event-date-only', event: {'startsAt': '2027-03-10'}),
  const _Case('event-several-days', event: {
    'startsAt': '2027-03-10T10:00:00+01:00',
    'endsAt': '2027-03-12T18:00:00+01:00',
  }),
  const _Case('event-overnight', event: {
    'startsAt': '2027-03-10T19:00:00+01:00',
    'endsAt': '2027-03-11T01:00:00+01:00',
  }),
  const _Case('event-only-start',
      event: {'startsAt': '2027-03-10T19:00:00+01:00'}),
  const _Case('event-only-end', event: {'endsAt': '2027-03-10T19:00:00+01:00'}),
  const _Case('event-manager',
      event: {..._evening, ..._source, 'myRole': 'owner'},
      manager: true,
      sizes: _wide),
  const _Case('event-failed-parts',
      event: _evening, manager: true, fail: true, sizes: _wide),
  const _Case('event-sources-320-x2',
      event: {..._evening, ..._source},
      sizes: [Size(320, 2600)],
      scale: 2,
      locale: 'sl'),
  _Case('exhibition-drawing',
      exhibition: {..._evening, 'endsAt': '2027-05-30T18:00:00+02:00'},
      sizes: _wide),
  _Case('exhibition-photo-programme',
      exhibition: {
        ..._source,
        'startsAt': '2027-03-10T10:00:00+01:00',
        'endsAt': '2027-05-30T18:00:00+02:00',
        'coverUrl': _url('wide.png'),
        'sourceUrl': 'https://museum.example/exhibition',
      },
      programme: true,
      sizes: _wide),
  const _Case('exhibition-only-start', exhibition: {
    'startsOn': '2027-03-10',
    'startPrecision': 'date',
  }),
  const _Case('exhibition-only-end', exhibition: {
    'endsOn': '2027-05-30',
    'endPrecision': 'date',
  }),
  const _Case('exhibition-manager',
      exhibition: {..._evening, 'myRole': 'owner'},
      manager: true,
      sizes: _wide),
  _Case('exhibition-320-x2',
      exhibition: {
        'startsAt': '2027-03-05T10:00:00+01:00',
        'endsAt': '2027-05-08T11:00:00+02:00',
        'sourceUrl': 'https://museum.example/exhibition',
      },
      sizes: const [Size(320, 2600)],
      scale: 2),
  _Case('event-pushed-drawing',
      event: _evening, pushed: true, sizes: const [Size(390, 844)]),
  _Case('event-pushed-photo',
      event: {..._evening, 'coverUrl': _url('wide.png')},
      pushed: true,
      sizes: const [Size(390, 844)]),
  const _Case('exhibition-pushed-drawing',
      exhibition: _evening, pushed: true, sizes: [Size(390, 844)]),
  _Case('exhibition-pushed-photo',
      exhibition: {..._evening, 'coverUrl': _url('wide.png')},
      pushed: true,
      sizes: const [Size(390, 844)]),
  const _Case('exhibition-failed-parts',
      exhibition: _evening, manager: true, fail: true, sizes: _wide),
];

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('programme page pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to render.');
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  final pictures = ProfileImageHttpFixture();
  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
    await pictures.prepare();
    pictures.registerImage(
        'portrait.png', await pictures.imageBytes(width: 600, height: 800));
    pictures.registerImage(
        '16x9.png', await pictures.imageBytes(width: 960, height: 540));
    pictures.registerImage(
        'small.png', await pictures.imageBytes(width: 200, height: 150));
    pictures.keepPending('pending.png');
  });

  for (final entry in _cases) {
    for (final size in entry.sizes) {
      final name = '${entry.name}-${size.width.toInt()}x${size.height.toInt()}';
      testWidgets(name, (tester) async {
        final previousImageClient = debugNetworkImageHttpClientProvider;
        addTearDown(() {
          debugNetworkImageHttpClientProvider = previousImageClient;
        });
        SharedPreferences.setMockInitialValues(<String, Object>{});
        FlutterSecureStorage.setMockInitialValues(<String, String>{});
        BackendApiService().setHttpClient(MockClient((request) async =>
            http.Response(
                jsonEncode({'success': true, 'data': <String, Object?>{}}),
                200)));
        debugNetworkImageHttpClientProvider =
            () => pictures.createHttpClient(null);
        imageCache.clear();

        final event = entry.event == null ? null : _event(entry.event!);
        final exhibition =
            entry.exhibition == null ? null : _exhibition(entry.exhibition!);
        final Widget page = event != null
            ? EventDetailScreen(eventId: _eventId, initialEvent: event)
            : ExhibitionDetailScreen(
                exhibitionId: _exhibitionId, initialExhibition: exhibition);
        final handler = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          size: size,
          locale: Locale(entry.locale),
          textScale: entry.scale,
          signedInProfile: entry.manager
              ? UserProfile.fromJson(const {
                  'id': 'profile-manager',
                  'userId': 'host',
                  'displayName': 'Manager',
                })
              : null,
          extraProviders: [
            if (event != null)
              ChangeNotifierProvider<EventsProvider>.value(
                value: _Events(event,
                    fail: entry.fail,
                    linked: entry.manager && !entry.fail
                        ? [_exhibition(_evening)]
                        : const []),
              ),
            if (exhibition != null)
              ChangeNotifierProvider<ExhibitionsProvider>.value(
                value: _Exhibitions(
                  exhibition,
                  fail: entry.fail,
                  program: entry.programme
                      ? [
                          _event(_evening),
                          _event({
                            'id': 'second',
                            'title': 'Guided walk',
                            'startsAt': '2027-04-02T17:00:00+02:00',
                          }),
                        ]
                      : const [],
                ),
              ),
          ],
          child: Builder(
            builder: (context) {
              Widget capture(BuildContext context) => RepaintBoundary(
                    key: _capture,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                          size: size,
                          textScaler: TextScaler.linear(entry.scale),
                          alwaysUse24HourFormat: true),
                      child: page,
                    ),
                  );
              return entry.pushed
                  ? TextButton(
                      onPressed: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: capture)),
                      child: const Text('open'),
                    )
                  : capture(context);
            },
          ),
        );
        if (size.width == 1440) {
          final title = event != null
              ? find.byKey(const ValueKey<String>('public-event-title'))
              : find.byKey(const ValueKey<String>('public-exhibition-title'));
          expect(title, findsOneWidget);
          expect(tester.getRect(title).right, lessThanOrEqualTo(1400));
        }
        if (entry.name == 'event-photo-wide') {
          final credits =
              find.byKey(const ValueKey<String>('event-photo-credits'));
          expect(credits, findsOneWidget);
          if (size.width == 1440) {
            expect(tester.getRect(credits).left, closeTo(419, .01));
            expect(tester.getRect(credits).right, lessThanOrEqualTo(1400));
          } else if (size.width == 390) {
            expect(tester.getRect(credits).left, closeTo(21, .01));
          }
        }
        if (entry.name == 'exhibition-photo-programme') {
          final credits =
              find.byKey(const ValueKey<String>('exhibition-photo-credits'));
          expect(credits, findsOneWidget);
          if (size.width == 1440) {
            expect(tester.getRect(credits).left, closeTo(419, .01));
            expect(tester.getRect(credits).right, lessThanOrEqualTo(1400));
          } else if (size.width == 390) {
            expect(tester.getRect(credits).left, closeTo(21, .01));
          }
        }
        if (entry.pushed) await tester.tap(find.text('open'));
        for (var frame = 0; frame < 16; frame++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(const Duration(milliseconds: 500));
        }
        FlutterError.onError = handler;
        await tester.runAsync(() async {
          final image = await tester
              .renderObject<RenderRepaintBoundary>(find.byKey(_capture))
              .toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 12));
        expect(errors, isEmpty);
        // Painting variables are checked before tear-downs run.
        debugNetworkImageHttpClientProvider = previousImageClient;
      });
    }
  }
}
