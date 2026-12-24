import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/features/map/shared/map_recenter_feedback.dart';
import 'package:art_kubus/features/map/shared/map_marker_read.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_marker_layer_chips.dart';
import 'package:art_kubus/utils/geo_bounds.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/features/map/capabilities/kubus_map_capabilities.dart';
import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:art_kubus/widgets/map/map_compass_needle.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/programme_flags.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/navigation_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/map_screen.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/services/walking_location_service.dart';
import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';

import '../support/qa_font_loader.dart';

/// The real phone and desktop map screens with a selected record and in their
/// loading, empty and failed states. A test cannot draw the platform map, so
/// there is no base style behind them: the ground is the loading colour.
/// With `KUBUS_MAP_FRAMES` set to a folder it writes the pictures.
class _Blocked extends Fake implements WalkingLocationApi {
  @override
  Future<WalkingLocationAccessResult> acquireLiveFix(
          {required bool requestPermission}) async =>
      const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionDeniedPermanently);

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

class _Denied extends Fake implements WalkingLocationApi {
  @override
  Future<WalkingLocationAccessResult> acquireLiveFix(
          {required bool requestPermission}) async =>
      const WalkingLocationAccessResult(
          WalkingLocationAccessStatus.permissionDenied);

  @override
  Stream<WalkingLocationFix> liveFixes() =>
      const Stream<WalkingLocationFix>.empty();
}

Widget _wrapWithProviders({
  required Widget child,
  required Size size,
  required Brightness brightness,
  required String locale,
  double textScale = 1,
}) {
  final themes = ThemeProvider();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => themes),
      ChangeNotifierProvider(create: (_) => WalkingNavigationProvider()),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(create: (_) => TaskProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider()),
      ChangeNotifierProvider(create: (_) => MainTabProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => NavigationProvider()),
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(
        create: (_) => ActivationPromptProvider(),
      ),
      ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      Provider<TileProviders>(
        create: (context) => TileProviders(context.read<ThemeProvider>()),
        dispose: (_, value) => value.dispose(),
      ),
    ],
    child: MediaQuery(
      data: MediaQueryData(
          size: size,
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale)),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? themes.darkTheme
            : themes.lightTheme,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}

final _marker = ArtMarker(
  id: 'marker-7',
  name: 'Morning on the embankment wall',
  description: 'A painted wall beside the river, made in two weeks by a group '
      'of six and repainted every spring since.',
  position: const ll.LatLng(46.0569, 14.5058),
  type: ArtMarkerType.institution,
  createdAt: DateTime.utc(2026, 12, 11),
  createdBy: 'synthetic-test',
  metadata: const <String, dynamic>{'artistName': 'Ana Novak'},
);

void main() {
  final folder = Platform.environment['KUBUS_MAP_FRAMES'];

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The compass is a phone sensor; a test has none.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(const EventChannel('hemanthraj/flutter_compass'),
            MockStreamHandler.inline(onListen: (arguments, events) {}));
  });

  Future<void> shot(
    WidgetTester tester,
    String name,
    Size size,
    Brightness brightness,
    String locale,
    Future<void> Function(WidgetTester tester, dynamic state) arrange, {
    double? zoom,
    WalkingLocationApi? location,
    WalkingNavigationIntent? walking,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = size.width < 700;
    final key = GlobalKey();
    // No base style can be drawn here: the loading colour stands for it.
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ColoredBox(
          color: ArtMapView.mapLoadingBackdropColorForTest(
              isDarkMode: brightness == Brightness.dark),
          child: KeyedSubtree(
            key: ValueKey('$name-${brightness.name}-$locale'),
            child: _wrapWithProviders(
                child: phone
                    ? MapScreen(
                        initialZoom: zoom,
                        walkingLocationApi: location,
                        walkingNavigationIntent: walking)
                    : DesktopMapScreen(
                        initialZoom: zoom,
                        walkingLocationApi: location,
                        walkingNavigationIntent: walking),
                size: size,
                brightness: brightness,
                locale: locale,
                textScale: textScale),
          )),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final dynamic state =
        tester.state(find.byType(phone ? MapScreen : DesktopMapScreen));
    await arrange(tester, state);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final errors = <Object>[];
    Object? error;
    while ((error = tester.takeException()) != null) {
      errors.add(error!);
    }
    expect(errors, isEmpty, reason: '$name ${brightness.name} $locale');
    if (folder != null) {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$folder/screen-$name-${brightness.name}-$locale.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 6));
  }

  Future<void> openPanel(WidgetTester tester, String label) async {
    await tester.tap(find
        .byWidgetPredicate((w) => w is KubusPressable && w.label == label)
        .first);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// The nearby list: the desktop screen opens it from its own control.
  Future<void> openNearby(WidgetTester tester, dynamic state) async {
    if (tester.view.physicalSize.width < 700) return;
    state.debugOpenNearbyPanelForTest();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> read(WidgetTester tester, dynamic state,
      {bool loading = false, bool failed = false, bool open = true}) async {
    state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
    state.debugSetMarkerReadForTest(loading: loading, failed: failed);
    if (open) await openNearby(tester, state);
  }

  final states = <String, Future<void> Function(WidgetTester, dynamic)>{
    // One marker and no other: the card draws no "0 nearby".
    'selected': (tester, state) async {
      state.debugSetLoadedMarkersForTest(<ArtMarker>[_marker]);
      state.debugSelectMarkerForTest(_marker);
    },
    'loading': (tester, state) async => read(tester, state, loading: true),
    'empty': (tester, state) async => read(tester, state),
    'failed': (tester, state) async => read(tester, state, failed: true),
    'filters': (tester, state) async {
      await read(tester, state, failed: true, open: false);
      final l10n = AppLocalizations.of(tester
          .element(find.byWidgetPredicate((w) => w is DesktopMapScreen)))!;
      await openPanel(tester, l10n.mapShowFiltersTooltip);
      // Something set, so that Reset is in the frame.
      final ar = find.byKey(const ValueKey('map_filter_ar'));
      await tester.ensureVisible(ar);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(ar);
      await tester.pump(const Duration(milliseconds: 400));
      // Back to the top, where the title and Reset stand.
      Scrollable.of(tester.element(ar)).position.jumpTo(0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('map_filter_reset')), findsOneWidget);
    },
    // The kinds with their models, each on the line of its word.
    'kinds': (tester, state) async {
      await read(tester, state, open: false);
      final l10n = AppLocalizations.of(tester
          .element(find.byWidgetPredicate((w) => w is DesktopMapScreen)))!;
      await openPanel(tester, l10n.mapShowFiltersTooltip);
      await Scrollable.ensureVisible(
          tester.element(find.byKey(const ValueKey('map_filter_artwork'))));
    },
  };

  // The second review of the chapter: what Near says in each state, the card
  // with and without "nearby", and the nine filter drawings.
  for (final (brightness, locale) in const [
    (Brightness.light, 'en'),
    (Brightness.dark, 'sl'),
  ]) {
    for (final (size, label) in const [
      (Size(390, 844), '390'),
      (Size(1440, 900), '1440'),
    ]) {
      for (final near in ['overview', 'empty', 'reading', 'failed']) {
        testWidgets('r2 near $near $label ${brightness.name}', (tester) async {
          if (near == 'overview') {
            BackendApiService()
                .setHttpClient(MockClient((request) async => http.Response(
                    '{"success":true,"zoom":4,"level":8,"data":[{"id":"n1",'
                    '"lat":48.2,"lng":16.3,"count":400,'
                    '"dominantType":"artwork"}]}',
                    200,
                    headers: const {'content-type': 'application/json'})));
            addTearDown(() =>
                BackendApiService().setHttpClient(createPlatformHttpClient()));
          }
          await shot(tester, 'r2-$label-near-$near', size, brightness, locale,
              (tester, state) async {
            await read(tester, state,
                loading: near == 'reading', failed: near == 'failed');
            if (near == 'overview') {
              await state.debugLoadOverviewForTest(
                  bounds: const GeoBounds(
                      south: 33, west: -38, north: 68, east: 66),
                  zoom: 4.0);
            }
            await tester.pump(const Duration(milliseconds: 500));
            if (label == '390') {
              // The collapsed sheet is pulled up to show the list.
              await tester.drag(
                  find.byType(MapNearbyPeek), const Offset(0, -420),
                  warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 600));
            }
          });
        });
      }
      for (final others in [false, true]) {
        final name = others ? 'with-nearby' : 'without-nearby';
        testWidgets('r2 card $name $label ${brightness.name}', (tester) async {
          await shot(tester, 'r2-$label-card-$name', size, brightness, locale,
              (tester, state) async {
            state.debugSetLoadedMarkersForTest(<ArtMarker>[
              _marker,
              if (others)
                _marker.copyWith(
                    id: 'marker-other',
                    position: const ll.LatLng(46.06, 14.51)),
            ]);
            state.debugSelectMarkerForTest(_marker);
            await tester.pump(const Duration(milliseconds: 800));
          });
        });
      }
    }
    // The collapsed control: no number, a failed read, a count.
    testWidgets('r2 peek ${brightness.name}', (tester) async {
      await picture(
        tester,
        folder,
        'r2-peek-${brightness.name}-$locale',
        const Size(390, 260),
        brightness,
        Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          for (final read in [
            MapMarkerRead.overview,
            MapMarkerRead.failed,
            MapMarkerRead.done,
          ])
            MapNearbyPeek(count: 0, read: read, retry: () {}, expand: () {}),
        ]),
        locale: locale,
      );
    });
    testWidgets('r2 filter drawings ${brightness.name}', (tester) async {
      await picture(
        tester,
        folder,
        'r2-filter-list-${brightness.name}-$locale',
        const Size(360, 520),
        brightness,
        Builder(
            builder: (context) => Padding(
                padding: const EdgeInsets.all(21),
                child: KubusMapMarkerLayerChips(
                    l10n: AppLocalizations.of(context)!,
                    visibility: const {},
                    onToggle: (_, __) {}))),
        locale: locale,
        // The drawings are read from the bundle.
        before: () async {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)));
        },
      );
    });
  }

  // The third review: Filters over the world, "Near me" without a location,
  // and each filter drawing beside the model the map draws.
  Future<KubusMapFilterContent> openFilters(WidgetTester tester) async {
    final l10n = AppLocalizations.of(tester.element(find
        .byWidgetPredicate((w) => w is MapScreen || w is DesktopMapScreen)))!;
    await openPanel(tester, l10n.mapShowFiltersTooltip);
    return tester
        .widget<KubusMapFilterContent>(find.byType(KubusMapFilterContent));
  }

  for (final (size, label, brightness, locale, scale) in const [
    (Size(390, 844), '390', Brightness.light, 'en', 1.0),
    (Size(390, 844), '390', Brightness.dark, 'sl', 1.0),
    (Size(1440, 900), '1440', Brightness.light, 'en', 1.0),
    (Size(1440, 900), '1440', Brightness.dark, 'sl', 1.0),
    (Size(320, 700), '320x2', Brightness.dark, 'sl', 2.0),
  ]) {
    testWidgets('r5 near blocked $label ${brightness.name}', (tester) async {
      MapRecenterFeedback.debugIsWeb = true;
      addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
      await shot(tester, 'r5-$label-near-blocked', size, brightness, locale,
          location: _Blocked(), textScale: scale, (tester, state) async {
        state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
        state.debugSetFilterStateForTest(
            KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
        if (size.width < 700) {
          await state.debugGetLocationForTest(promptForPermission: true);
          await tester.pump(const Duration(milliseconds: 500));
          tester
              .widget<DraggableScrollableSheet>(
                  find.byType(DraggableScrollableSheet))
              .controller!
              .jumpTo(0.5);
        } else {
          final l10n = await AppLocalizations.delegate.load(Locale(locale));
          await openPanel(tester, l10n.mapShowFiltersTooltip);
          tester
              .widget<KubusMapFilterContent>(find.byType(KubusMapFilterContent))
              .onChanged(KubusMapFilterState.defaults()
                  .withScope(KubusMapScope.nearMe));
          await tester.pump(const Duration(milliseconds: 500));
          state.debugOpenNearbyPanelForTest();
        }
        await tester.pump(const Duration(milliseconds: 600));
      });
    });
    testWidgets('r5 walking blocked $label ${brightness.name}', (tester) async {
      MapRecenterFeedback.debugIsWeb = true;
      addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
      await shot(tester, 'r5-$label-walking-blocked', size, brightness, locale,
          location: _Blocked(),
          textScale: scale,
          walking: const WalkingNavigationIntent(
              destinationId: 'artwork-1',
              destinationLabel: 'Morning on the embankment wall',
              destination: ll.LatLng(46.0569, 14.5058)), (tester, state) async {
        await tester.pump(const Duration(milliseconds: 800));
      });
    });
  }

  for (final brightness in Brightness.values) {
    final locale = brightness == Brightness.dark ? 'sl' : 'en';
    for (final (size, label) in const [
      (Size(390, 844), '390'),
      (Size(1440, 900), '1440'),
    ]) {
      testWidgets('r3 filters world $label ${brightness.name}', (tester) async {
        BackendApiService()
            .setHttpClient(MockClient((request) async => http.Response(
                '{"success":true,"zoom":4,"level":8,"data":[{"id":"n1",'
                '"lat":48.2,"lng":16.3,"count":400,'
                '"dominantType":"artwork"}]}',
                200,
                headers: const {'content-type': 'application/json'})));
        addTearDown(() =>
            BackendApiService().setHttpClient(createPlatformHttpClient()));
        await shot(tester, 'r3-$label-filters-world', size, brightness, locale,
            (tester, state) async {
          state.debugSetLoadedMarkersForTest(<ArtMarker>[_marker]);
          await openFilters(tester);
          await state.debugLoadOverviewForTest(
              bounds:
                  const GeoBounds(south: 33, west: -38, north: 68, east: 66),
              zoom: 4.0);
          await tester.pump(const Duration(milliseconds: 600));
          final end = Scrollable.of(tester
                  .element(find.byKey(const ValueKey('map_filter_other'))))
              .position;
          end.jumpTo(end.maxScrollExtent);
        });
      });
      testWidgets('r3 near no location $label ${brightness.name}',
          (tester) async {
        await shot(
            tester, 'r3-$label-near-no-location', size, brightness, locale,
            location: _Denied(), (tester, state) async {
          state.debugSetLoadedMarkersForTest(<ArtMarker>[_marker]);
          final filters = await openFilters(tester);
          filters.onChanged(
              KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe));
          await tester.pump(const Duration(milliseconds: 500));
          if (label == '390') {
            tester
                .widget<KubusMapFilterContent>(
                    find.byType(KubusMapFilterContent))
                .onShow!();
            await tester.pump(const Duration(milliseconds: 800));
            await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
                warnIfMissed: false);
          } else {
            state.debugOpenNearbyPanelForTest();
          }
          await tester.pump(const Duration(milliseconds: 600));
        });
      });
      testWidgets('r3 near failed $label ${brightness.name}', (tester) async {
        await shot(tester, 'r3-$label-near-failed', size, brightness, locale,
            (tester, state) async {
          await read(tester, state, failed: true);
          await tester.pump(const Duration(milliseconds: 500));
          if (label == '390') {
            await tester.drag(find.byType(MapNearbyPeek), const Offset(0, -420),
                warnIfMissed: false);
          }
        });
      });
    }
    testWidgets('r3 drawings beside models ${brightness.name}', (tester) async {
      final themes = ThemeProvider();
      final theme =
          brightness == Brightness.dark ? themes.darkTheme : themes.lightTheme;
      final models = <ArtMarkerType, MemoryImage>{};
      await tester.runAsync(() async {
        for (final type in ArtMarkerType.values) {
          final record = _marker.copyWith(
              id: 'sheet-1', type: type, metadata: const <String, dynamic>{});
          models[type] = MemoryImage(
              await ArtMarkerCubeIconRenderer.renderModelPng(
                modelKey: MarkerModel.forMarker(record).image(selected: false),
                marker: record,
                scheme: theme.colorScheme,
                roles: theme.extension<KubusColorRoles>()!,
                isDark: brightness == Brightness.dark,
                pixelRatio: 4,
              ),
              scale: 2);
        }
      });
      await picture(
        tester,
        folder,
        'r3-drawings-beside-models-${brightness.name}',
        const Size(520, 1380),
        brightness,
        Column(children: [
          for (final type in ArtMarkerType.values)
            SizedBox(
                height: 150,
                child: Row(children: [
                  SizedBox(
                      width: 140,
                      child: Text('  ${type.name}',
                          style:
                              TextStyle(color: theme.colorScheme.onSurface))),
                  SvgPicture.asset(
                      'assets/map_filters/${type.name}_${brightness.name}.svg',
                      width: 162,
                      height: 144),
                  const SizedBox(width: 55),
                  Image(image: models[type]!),
                ])),
        ]),
        before: () async {
          for (final image in models.values) {
            await tester.runAsync(() =>
                precacheImage(image, tester.element(find.byType(Scaffold))));
          }
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)));
        },
      );
    });
  }

  for (final brightness in Brightness.values) {
    for (final (size, label, locale) in const [
      (Size(390, 844), '390', 'en'),
      (Size(390, 844), '390', 'sl'),
      (Size(1440, 900), '1440', 'en'),
      (Size(1440, 900), '1440', 'sl'),
    ]) {
      for (final entry in states.entries) {
        // The phone opens its filters from a control with other words.
        if (const {'filters', 'kinds'}.contains(entry.key) && label == '390') {
          continue;
        }
        testWidgets('$label ${entry.key} ${brightness.name} $locale',
            (tester) async {
          await shot(tester, '$label-${entry.key}', size, brightness, locale,
              entry.value);
        });
      }
    }

    for (final locale in ['en', 'sl']) {
      testWidgets('390 world ${brightness.name} $locale', (tester) async {
        KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
        addTearDown(() => KubusMapCapabilities.debugOverride(null));
        await shot(tester, '390-world', const Size(390, 844), brightness,
            locale, (tester, state) async => read(tester, state),
            zoom: 2);
      });
    }
    testWidgets('1440 world ${brightness.name}', (tester) async {
      KubusMapCapabilities.debugOverride(KubusMapCapabilities.globe);
      addTearDown(() => KubusMapCapabilities.debugOverride(null));
      await shot(tester, '1440-world', const Size(1440, 900), brightness, 'en',
          (tester, state) async {
        state.debugSetLoadedMarkersForTest(<ArtMarker>[]);
        state.debugSetMarkerReadForTest();
      }, zoom: 2);
    });

    for (final (name, size, preference, anchor, kind) in const [
      (
        '390-flags-below',
        Size(390, 844),
        MapMarkerOverlayAnchorPreference.phone,
        Offset(195, 240),
        'institution'
      ),
      (
        '390-flags-above',
        Size(390, 844),
        MapMarkerOverlayAnchorPreference.phone,
        Offset(195, 700),
        'institution'
      ),
      (
        '390-artwork',
        Size(390, 844),
        MapMarkerOverlayAnchorPreference.phone,
        Offset(195, 700),
        'artwork'
      ),
      (
        '390-more-only',
        Size(390, 844),
        MapMarkerOverlayAnchorPreference.phone,
        Offset(195, 700),
        'more'
      ),
      (
        '390-menu',
        Size(390, 844),
        MapMarkerOverlayAnchorPreference.phone,
        Offset(195, 700),
        'menu'
      ),
      (
        '1440-flags',
        Size(1440, 900),
        MapMarkerOverlayAnchorPreference.desktop,
        Offset(520, 440),
        'institution'
      ),
    ]) {
      final locale = brightness == Brightness.dark ? 'sl' : 'en';
      testWidgets('$name ${brightness.name}', (tester) async {
        await flagged(tester, folder, name, size, brightness, preference,
            anchor, kind, locale);
      });
    }

    testWidgets('compass ${brightness.name}', (tester) async {
      await picture(
        tester,
        folder,
        'compass-0-45-90-${brightness.name}',
        const Size(680, 240),
        brightness,
        Builder(
            builder: (context) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final bearing in const [0.0, 45.0, 90.0])
                      MapCompassNeedle(bearing: bearing, size: 192),
                  ],
                )),
      );
    });
  }
}

/// A part on the flat ground, written to [folder].
Future<void> picture(
  WidgetTester tester,
  String? folder,
  String name,
  Size size,
  Brightness brightness,
  Widget part, {
  Future<void> Function()? before,
  String locale = 'en',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: _wrapWithProviders(
        child: Scaffold(
            backgroundColor: ArtMapView.loadingGround(
                isDarkMode: brightness == Brightness.dark),
            body: part),
        size: size,
        brightness: brightness,
        locale: locale),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  await before?.call();
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull, reason: name);
  if (folder != null) {
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 6));
}

/// The selected marker, its card and its line as the map's own overlay places
/// them. The marker image is the model the map registers
/// (`ArtMarkerCubeIconRenderer.renderModelPng`), with both programme flags on
/// a place.
Future<void> flagged(
  WidgetTester tester,
  String? folder,
  String name,
  Size size,
  Brightness brightness,
  MapMarkerOverlayAnchorPreference preference,
  Offset anchor,
  String kind,
  String locale,
) async {
  final themes = ThemeProvider();
  final theme =
      brightness == Brightness.dark ? themes.darkTheme : themes.lightTheme;
  final roles = theme.extension<KubusColorRoles>()!;
  final place = kind == 'institution';
  final record = ArtMarker(
    id: 'marker-7',
    name: _marker.name,
    description: _marker.description,
    position: _marker.position,
    type: place ? ArtMarkerType.institution : ArtMarkerType.artwork,
    createdAt: _marker.createdAt,
    createdBy: _marker.createdBy,
    metadata: <String, dynamic>{
      'artistName': 'Ana Novak',
      if (place) 'subjectId': 'institution-7',
      if (kind == 'more' || kind == 'menu') 'imageAuthor': 'Ana Novak',
    },
    programmeFlags: place
        ? const ProgrammeFlags(exhibitions: 1, events: 1)
        : ProgrammeFlags.none,
  );
  late MemoryImage markerImage;
  await tester.runAsync(() async {
    markerImage = MemoryImage(
        await ArtMarkerCubeIconRenderer.renderModelPng(
          modelKey: MarkerModel.forMarker(record).image(selected: true),
          marker: record,
          scheme: theme.colorScheme,
          roles: roles,
          isDark: brightness == Brightness.dark,
          pixelRatio: 2,
        ),
        scale: 2);
  });
  final position = ValueNotifier<Offset?>(anchor);
  addTearDown(position.dispose);
  await picture(
    tester,
    folder,
    '$name-${brightness.name}-$locale',
    size,
    brightness,
    Stack(fit: StackFit.expand, children: [
      KubusMarkerOverlayCardWrapper(
        anchorListenable: position,
        anchorPreference: preference,
        // As the map stacks it (map_overlay_stack.dart).
        includeLiftedCover: true,
        markerExtent: () => MapMarkerExtent.forMarker(scale: 1, flagged: place),
        widthResolver: (_, __) => 354,
        heightResolver: (_, __, ___) => 340,
        cardBuilder: (context, layout) {
          final l10n = AppLocalizations.of(context)!;
          return KubusMarkerOverlayCard(
            marker: record,
            baseColor: KubusFamilyColors.of(context).artMember,
            displayTitle: record.name,
            canPresentExhibition: false,
            onClose: () {},
            onPrimaryAction: () {},
            primaryActionLabel:
                place ? l10n.mapViewPlace : l10n.commonViewDetails,
            maxWidth: 348,
            maxHeight: layout.cardHeight,
            actions: [
              if (kind == 'artwork')
                for (final id in [
                  'like',
                  'comments',
                  'save',
                  'share',
                  'directions'
                ])
                  MarkerOverlayActionSpec(
                      id: id == 'directions'
                          ? 'marker_directions'
                          : 'marker_$id',
                      icon: Icons.circle_outlined,
                      label: id == 'like'
                          ? '12'
                          : id == 'comments'
                              ? '3'
                              : '',
                      isActive: false,
                      activeColor: Colors.teal,
                      onTap: () {}),
            ],
          );
        },
      ),
      Positioned(
        left: anchor.dx,
        top: anchor.dy,
        child: FractionalTranslation(
            translation: const Offset(-0.5, -1),
            child: Image(image: markerImage)),
      ),
    ]),
    locale: locale,
    before: () async {
      await tester.runAsync(() =>
          precacheImage(markerImage, tester.element(find.byType(Scaffold))));
      if (kind == 'menu') {
        await tester.pump();
        await tester.tap(find
            .byKey(const ValueKey<String>('marker_overlay_action_overflow')));
        await tester.pump(const Duration(milliseconds: 400));
      }
    },
  );
}
