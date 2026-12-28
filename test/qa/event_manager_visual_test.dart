import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

const _capture = Key('event-manager-visual-capture');
const _account = 'visual-institution-account';

class _ManagedEvents extends EventsProvider {
  _ManagedEvents(this.records, this.state, {this.error});

  final List<KubusEvent> records;
  final ManagedEventsState state;
  @override
  final String? error;

  @override
  List<KubusEvent> get managedEvents => records;

  @override
  ManagedEventsState get managedState => state;

  @override
  Object? get managedError => error;

  @override
  Future<void> loadManaged({required String? accountId}) async {}
}

class _PictureCase {
  const _PictureCase(
    this.name,
    this.size,
    this.state, {
    this.scale = 1,
    this.locale = 'en',
    this.brightness = Brightness.light,
    this.column = false,
    this.searchOpen = false,
    this.reducedMotion = false,
    this.showAll = false,
    this.records = const [],
    this.error,
  });

  final String name;
  final Size size;
  final ManagedEventsState state;
  final double scale;
  final String locale;
  final Brightness brightness;
  final bool column;
  final bool searchOpen;
  final bool reducedMotion;
  final bool showAll;
  final List<KubusEvent> records;
  final String? error;
}

UserProfile _profile() => UserProfile.fromJson(const {
      'id': 'visual-profile',
      'userId': _account,
      'displayName': 'Visual institution',
    });

KubusEvent _event(
  String id,
  String title, {
  String status = 'published',
  String? startsAt,
  String? endsAt,
  String? locationName,
}) =>
    KubusEvent.fromJson({
      'id': id,
      'title': title,
      'status': status,
      'timeZone': 'Europe/Ljubljana',
      if (startsAt != null) 'startsAt': startsAt,
      if (endsAt != null) 'endsAt': endsAt,
      if (locationName != null) 'locationName': locationName,
      'host': {'id': _account, 'displayName': 'Visual institution'},
    });

List<KubusEvent> _records() {
  final soon =
      DateTime.now().add(const Duration(hours: 20)).toUtc().toIso8601String();
  return [
    _event(
      'visual-evening',
      'Printmaking after dark: an open studio',
      startsAt: soon,
      locationName: 'Old mill, Ljubljana',
    ),
    _event(
      'visual-draft',
      'The draft sound walk with a long title',
      status: 'draft',
      startsAt: '2099-04-04T18:30:00+02:00',
    ),
    _event('visual-unscheduled', 'Unscheduled planning note'),
  ];
}

final _pictures = <_PictureCase>[
  _PictureCase(
    'reduced-motion',
    const Size(390, 844),
    ManagedEventsState.ready,
    reducedMotion: true,
    records: _records(),
  ),
  for (final size in const [
    Size(320, 1300),
    Size(390, 844),
    Size(900, 1000),
    Size(1440, 900),
    Size(2400, 1200),
  ])
    _PictureCase(
      'ready',
      size,
      ManagedEventsState.ready,
      scale: size.width == 320 ? 2 : 1,
      records: _records(),
    ),
  _PictureCase(
    'loading',
    const Size(390, 844),
    ManagedEventsState.loading,
  ),
  _PictureCase(
    'all-events',
    const Size(390, 1000),
    ManagedEventsState.ready,
    showAll: true,
    records: _records(),
  ),
  _PictureCase(
    'search-open',
    const Size(390, 844),
    ManagedEventsState.ready,
    searchOpen: true,
    records: _records(),
  ),
  _PictureCase(
    'search-open-wide',
    const Size(1440, 900),
    ManagedEventsState.ready,
    searchOpen: true,
    records: _records(),
  ),
  _PictureCase(
    'empty',
    const Size(390, 844),
    ManagedEventsState.ready,
  ),
  _PictureCase(
    'empty-wide',
    const Size(1440, 900),
    ManagedEventsState.ready,
  ),
  _PictureCase(
    'failed',
    const Size(390, 844),
    ManagedEventsState.failed,
    error: 'synthetic read failure',
  ),
  _PictureCase(
    'failed-with-kept-rows',
    const Size(1440, 900),
    ManagedEventsState.failed,
    records: _records(),
    error: 'synthetic read failure',
  ),
  _PictureCase(
    'hub-column',
    const Size(1440, 1100),
    ManagedEventsState.ready,
    column: true,
    records: _records(),
  ),
  _PictureCase(
    'slovenian-dark',
    const Size(390, 900),
    ManagedEventsState.ready,
    locale: 'sl',
    brightness: Brightness.dark,
    records: _records(),
  ),
];

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('event manager pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to render.');
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  tearDown(() async {
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  for (final entry in _pictures) {
    final name = '${entry.name}-${entry.size.width.toInt()}x'
        '${entry.size.height.toInt()}-${entry.locale}-${entry.brightness.name}';
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      if (entry.reducedMotion) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      Directory(out).createSync(recursive: true);
      final events = _ManagedEvents(
        entry.records,
        entry.state,
        error: entry.error,
      );
      addTearDown(events.dispose);
      final grid = KubusGrid.forWidth(entry.size.width);
      final columnWidth =
          (entry.size.width - grid.readingX - grid.gutter - KubusSpace.s34) / 2;
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: entry.size,
        brightness: entry.brightness,
        locale: Locale(entry.locale),
        textScale: entry.scale,
        signedInProfile: _profile(),
        extraProviders: [
          ChangeNotifierProvider<EventsProvider>.value(value: events),
        ],
        child: Builder(
          builder: (context) => RepaintBoundary(
            key: _capture,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: entry.size,
                textScaler: TextScaler.linear(entry.scale),
                alwaysUse24HourFormat: true,
              ),
              child: entry.column
                  ? SizedBox(
                      width: columnWidth,
                      height: entry.size.height,
                      child: SingleChildScrollView(
                        child: SizedBox(
                          width: columnWidth,
                          child: const EventManager(column: true),
                        ),
                      ),
                    )
                  : EventManager(column: entry.column),
            ),
          ),
        ),
      );
      FlutterError.onError = prior;
      expect(errors, isEmpty);

      if (entry.searchOpen) {
        await tester.tap(find.byKey(const Key('event-manager-search-toggle')));
        await tester.pump(const Duration(milliseconds: 300));
      }
      if (entry.showAll) {
        await tester.ensureVisible(find.text('All').first);
        await tester.tap(find.text('All').first);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tester.runAsync(() async {
        final image = await tester
            .renderObject<RenderRepaintBoundary>(find.byKey(_capture))
            .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
    });
  }
}
