import 'dart:io';

import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/artwork_location_actions.dart';
import 'package:art_kubus/utils/map_navigation.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

Artwork _artwork({
  LatLng position = const LatLng(46.056946, 14.505751),
  String? markerId = 'marker-hint',
}) {
  return Artwork(
    id: 'artwork-1',
    title: 'Črna mačka / 100%',
    artist: 'Artist',
    description: 'Description',
    position: position,
    rewards: 0,
    createdAt: DateTime.utc(2026),
    arMarkerId: markerId,
  );
}

void main() {
  group('ArtworkLocationActions', () {
    testWidgets('in-app option dismisses the sheet and starts walking flow',
        (tester) async {
      WalkingNavigationIntent? openedIntent;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    MapDestination.ofArtwork(_artwork()).showNavigationOptions(
                  context,
                  walkingOpener: (context, {required intent}) {
                    openedIntent = intent;
                  },
                ),
                child: const Text('Navigate'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Navigate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('In-app walking navigation'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(openedIntent?.destinationId, 'artwork-1');
      expect(openedIntent?.destination, _artwork().position);
    });

    test('accepts bounded coordinates and rejects invalid locations', () {
      expect(ArtworkLocationActions.hasValidLocation(_artwork()), isTrue);
      expect(
        ArtworkLocationActions.hasValidLocation(
          _artwork(position: const LatLng(0, 0)),
        ),
        isFalse,
      );
      expect(
        ArtworkLocationActions.hasValidLocation(
          _artwork(position: const LatLng(91, 14)),
        ),
        isFalse,
      );
    });

    testWidgets(
      'showOnMap forwards exact artwork target and marker hint',
      (tester) async {
        late LatLng openedCenter;
        double? openedZoom;
        bool? openedAutoFollow;
        String? openedMarkerId;
        String? openedArtworkId;
        String? openedLabel;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  ArtworkLocationActions.showOnMap(
                    context,
                    _artwork(),
                    mapOpener: (
                      context, {
                      required center,
                      zoom,
                      autoFollow = false,
                      initialMarkerId,
                      initialArtworkId,
                      initialSubjectId,
                      initialSubjectType,
                      initialTargetLabel,
                    }) {
                      openedCenter = center;
                      openedZoom = zoom;
                      openedAutoFollow = autoFollow;
                      openedMarkerId = initialMarkerId;
                      openedArtworkId = initialArtworkId;
                      openedLabel = initialTargetLabel;
                    },
                  );
                },
                child: const Text('Show'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Show'));

        expect(openedCenter, const LatLng(46.056946, 14.505751));
        expect(openedZoom, 16);
        expect(openedAutoFollow, isFalse);
        expect(openedArtworkId, 'artwork-1');
        expect(openedMarkerId, 'marker-hint');
        expect(openedLabel, 'Črna mačka / 100%');
      },
    );

    test('external navigation URIs encode labels and coordinates safely', () {
      final artwork = _artwork();
      final appleUris = MapDestination.ofArtwork(artwork).externalUris(
        ArtworkExternalMapDestination.appleMaps,
        platform: TargetPlatform.iOS,
      );
      final androidUris = MapDestination.ofArtwork(artwork).externalUris(
        ArtworkExternalMapDestination.platformDefault,
        platform: TargetPlatform.android,
      );

      expect(appleUris.first.queryParameters['q'], artwork.title);
      expect(appleUris.first.queryParameters['ll'], '46.056946,14.505751');
      expect(appleUris.first.toString(), isNot(contains('Črna mačka')));
      expect(
        androidUris.single.queryParameters['q'],
        '46.056946,14.505751 (${artwork.title})',
      );
    });

    test('platform policies expose only appropriate native map choices', () {
      expect(
        MapDestination.shouldShowAppleMaps(TargetPlatform.iOS),
        isTrue,
      );
      expect(
        MapDestination.shouldShowAppleMaps(TargetPlatform.macOS),
        isTrue,
      );
      expect(
        MapDestination.shouldShowAppleMaps(TargetPlatform.android),
        isTrue,
      );
      expect(
        MapDestination.shouldShowPlatformDefaultMaps(
          TargetPlatform.android,
          isWeb: false,
        ),
        isTrue,
      );
      expect(
        MapDestination.shouldShowPlatformDefaultMaps(
          TargetPlatform.android,
          isWeb: true,
        ),
        isFalse,
      );
    });

    test('launcher falls back from native app URI to HTTPS', () async {
      final launched = <Uri>[];
      final modes = <LaunchMode>[];

      final didLaunch = await MapDestination.ofArtwork(_artwork()).launch(
        ArtworkExternalMapDestination.googleMaps,
        platform: TargetPlatform.android,
        canLaunch: (_) async => true,
        launcher: (uri, mode) async {
          launched.add(uri);
          modes.add(mode);
          return uri.scheme == 'https';
        },
      );

      expect(didLaunch, isTrue);
      expect(launched.map((uri) => uri.scheme), ['google.navigation', 'https']);
      expect(
          modes, [LaunchMode.platformDefault, LaunchMode.externalApplication]);
    });

    testWidgets('copy failure is localized and leaves the page usable',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('sl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    MapDestination.ofArtwork(_artwork()).showNavigationOptions(
                  context,
                  platform: TargetPlatform.android,
                  isWeb: false,
                  clipboardWriter: (_) async => throw StateError('blocked'),
                ),
                child: const Text('Navigate'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Navigate'));
      await tester.pumpAndSettle();

      expect(find.byType(BackdropGlassSheet), findsOneWidget);
      expect(find.text('Navigacija za pešce v aplikaciji'), findsOneWidget);
      final inAppTile = tester.widget<KubusOptionRow>(
        find.widgetWithText(
          KubusOptionRow,
          'Navigacija za pešce v aplikaciji',
        ),
      );
      expect(inAppTile.onTap, isNotNull);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('navigation-option-in-app')),
          matching: find.textContaining(
            RegExp(r'^Beta\. .*do 5 km zračne razdalje'),
          ),
        ),
        findsOneWidget,
        reason: 'the limits belong to the walk in the app, not to the maps',
      );
      expect(find.text('Google Zemljevidi'), findsOneWidget);
      expect(find.text('Drugi zemljevidi'), findsOneWidget);
      expect(find.text('Apple Zemljevidi'), findsOneWidget);

      await tester.ensureVisible(find.text('Kopiraj koordinate'));
      await tester.tap(find.text('Kopiraj koordinate'));
      await tester.pumpAndSettle();

      expect(find.text('Koordinat ni bilo mogoče kopirati'), findsOneWidget);
    });
  });

  testWidgets(
    'MapNavigation activates the main desktop map without adding another page',
    (tester) async {
      var navigateCalls = 0;
      Widget? pushedScreen;
      final requests = MapDeepLinkProvider();
      addTearDown(requests.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
            value: requests,
            child: MaterialApp(
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: MediaQuery(
                data: const MediaQueryData(size: Size(1280, 800)),
                child: DesktopShellScope(
                  pushScreen: (screen) => pushedScreen = screen,
                  popScreen: () {},
                  navigateToRoute: (route) {
                    expect(route, '/explore');
                    navigateCalls++;
                  },
                  openNotifications: () {},
                  openFunctionsPanel: (_, {content}) {},
                  setFunctionsPanelContent: (_) {},
                  closeFunctionsPanel: () {},
                  canPop: true,
                  child: Builder(
                    builder: (context) => TextButton(
                      onPressed: () => MapNavigation.open(
                        context,
                        center: const LatLng(46, 14),
                        initialArtworkId: 'artwork-1',
                      ),
                      child: const Text('Open map'),
                    ),
                  ),
                ),
              ),
            )),
      );

      await tester.tap(find.text('Open map'));
      await tester.pump();

      expect(navigateCalls, 1);
      expect(pushedScreen, isNull);
      expect(requests.takeShellRequest()!.target.artworkId, 'artwork-1');
      expect(requests.takeShellRequest(), isNull);
    },
  );

  test('walking launch does not submit a competing normal map target', () {
    final source = File('lib/utils/map_navigation.dart').readAsStringSync();
    final walkingBody =
        source.substring(source.indexOf('static void openWalking'));
    expect(walkingBody, isNot(contains('initialArtworkId:')));
    expect(walkingBody, isNot(contains('initialMarkerId:')));
    expect(walkingBody, contains('walkingNavigationIntent: intent'));

    final mobileSource = File('lib/screens/map_screen.dart').readAsStringSync();
    final desktopSource =
        File('lib/screens/desktop/desktop_map_screen.dart').readAsStringSync();
    expect(
      mobileSource,
      contains('widget.walkingNavigationIntent == null &&'),
    );
    expect(mobileSource, contains('initialTarget.hasIdentity'));
    expect(
      desktopSource,
      contains('widget.walkingNavigationIntent == null &&'),
    );
    expect(desktopSource, contains('initialTarget.hasIdentity'));
  });

  test('walking external fallback preserves destination and travel mode', () {
    const intent = WalkingNavigationIntent(
      destinationId: 'artwork-1',
      destinationLabel: 'Artwork',
      destination: LatLng(46.056946, 14.505751),
    );

    final uri = MapDestination.fromWalkingIntent(intent).walkingExternalUri;

    expect(uri.host, 'www.google.com');
    expect(uri.queryParameters['destination'], '46.056946,14.505751');
    expect(uri.queryParameters['travelmode'], 'walking');
  });
}
