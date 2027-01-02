import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/features/map/shared/map_recenter_feedback.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/services/walking_directions_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/map/navigation/kubus_walking_navigation_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _intent = WalkingNavigationIntent(
  destinationId: 'artwork-1',
  destinationLabel: 'Artwork',
  destination: LatLng(46.05, 14.5),
);

void main() {
  // r5.2: a browser has no app settings to open.
  for (final desktop in [false, true]) {
    for (final web in [true, false]) {
      testWidgets(
          'r5.2: location blocked ${web ? 'in a browser' : 'in the app'} '
          '(${desktop ? 'desktop' : 'phone'})', (tester) async {
        MapRecenterFeedback.debugIsWeb = web;
        addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
        for (final locale in const ['en', 'sl']) {
          final provider = _providerWithLocationFailure(
              WalkingLocationAccessStatus.permissionDeniedPermanently);
          addTearDown(provider.dispose);
          var allow = 0;
          var settings = 0;
          await _pumpPanel(tester, provider,
              locale: Locale(locale),
              desktop: desktop,
              onAllowLocation: () => allow++,
              onOpenAppSettings: () => settings++);
          await tester.pumpAndSettle();
          final l10n = await AppLocalizations.delegate.load(Locale(locale));
          if (web) {
            expect(find.text(l10n.mapCenterOnMePermissionBlockedBrowser),
                findsOneWidget);
            expect(find.text(l10n.walkingNavigationPermissionDeniedPermanently),
                findsNothing);
            expect(
                find.text(l10n.walkingNavigationOpenAppSettings), findsNothing);
            await tester.tap(find.text(l10n.walkingNavigationRetry));
            expect((allow, settings), (1, 0));
          } else {
            expect(find.text(l10n.walkingNavigationPermissionDeniedPermanently),
                findsOneWidget);
            await tester.tap(find.text(l10n.walkingNavigationOpenAppSettings));
            expect((allow, settings), (0, 1));
          }
        }
      });
    }
  }

  // R64: text actions are plain links on the panel's own left edge.
  for (final desktop in [false, true]) {
    testWidgets(
        'r6.4: the text actions start on the text\'s left edge '
        '(${desktop ? 'desktop' : 'phone'})', (tester) async {
      MapRecenterFeedback.debugIsWeb = true;
      addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
      final provider = _providerWithLocationFailure(
          WalkingLocationAccessStatus.permissionDeniedPermanently);
      addTearDown(provider.dispose);
      await _pumpPanel(tester, provider, desktop: desktop);
      await tester.pumpAndSettle();
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final edge = tester
          .getTopLeft(find.text(l10n.mapCenterOnMePermissionBlockedBrowser))
          .dx;
      for (final label in [
        l10n.walkingNavigationRetry,
        l10n.walkingNavigationOpenInMapsApp,
        l10n.walkingNavigationEnd,
      ]) {
        expect(tester.getTopLeft(find.text(label)).dx, closeTo(edge, 0.5),
            reason: label);
        final button = tester.widget<TextButton>(find.ancestor(
            of: find.text(label), matching: find.byType(TextButton)));
        // Colour and underline are the theme's to decide.
        expect(button.style?.foregroundColor, isNull);
        expect(button.style?.textStyle, isNull);
        expect(tester.getSize(find.byWidget(button)).height,
            greaterThanOrEqualTo(44));
      }
      expect(find.byType(Icon), findsNothing);
    });
  }

  for (final locale in const ['en', 'sl']) {
    testWidgets('on a phone on its side Start stands in sight ($locale)',
        (tester) async {
      final provider = WalkingNavigationProvider(directionsApi: _RouteApi());
      addTearDown(provider.dispose);
      provider.start(_intent);
      await provider.updatePosition(const LatLng(46.04, 14.49));
      for (final (size, beside) in const [
        (Size(366, 135), true),
        (Size(278, 135), true),
        (Size(348, 240), false)
      ]) {
        await _pumpPanel(tester, provider, locale: Locale(locale), size: size);
        await tester.pumpAndSettle();
        final l10n = await AppLocalizations.delegate.load(Locale(locale));
        final start = tester.getRect(find.text(l10n.mapRouteStart));
        final time = tester.getRect(find.textContaining(' min').first);
        final place = tester.getRect(find.byType(KubusWalkingNavigationPanel));
        if (beside) expect(start.bottom, lessThanOrEqualTo(place.bottom));
        expect(start.left > time.right, beside, reason: '$size');
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(l10n.mapRouteStart));
        await tester.tap(find.text(l10n.mapRouteStart));
        await tester.pumpAndSettle();
        // The camera follows from here; nothing was paused.
        expect(find.text(l10n.mapCenterOnMeTooltip), findsOneWidget);
        // The first instruction keeps the panel's 21 above it.
        final step = tester.getRect(
            find.text('${l10n.walkingNavigationDepart} · Wall Street'));
        expect(step.top - place.top, closeTo(21, 1));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // The panel is read in groups: what is wrong or what to do, the beta note,
  // the route data's source, the actions.
  for (final state in ['blocked', 'on the way', 'arrived']) {
    for (final desktop in [false, true]) {
      testWidgets(
          'r8: 13 px between the groups and 21 px to the actions '
          '($state, ${desktop ? 'desktop' : 'phone'})', (tester) async {
        MapRecenterFeedback.debugIsWeb = true;
        addTearDown(() => MapRecenterFeedback.debugIsWeb = null);
        final WalkingNavigationProvider provider;
        if (state == 'blocked') {
          provider = _providerWithLocationFailure(
              WalkingLocationAccessStatus.permissionDeniedPermanently);
        } else {
          provider = WalkingNavigationProvider(directionsApi: _RouteApi());
          provider.start(_intent);
          await provider.updatePosition(const LatLng(46.04, 14.49));
          // Arrival takes two positions at the destination.
          for (var i = 0; state == 'arrived' && i < 2; i++) {
            await provider.updatePosition(_intent.destination);
          }
        }
        addTearDown(provider.dispose);
        expect(
            provider.status,
            switch (state) {
              'blocked' => WalkingNavigationStatus.error,
              'arrived' => WalkingNavigationStatus.arrived,
              _ => WalkingNavigationStatus.active,
            });
        await _pumpPanel(tester, provider, desktop: desktop);
        await tester.pumpAndSettle();
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        Rect text(String words) => tester.getRect(find.text(words));
        final above = text(switch (state) {
          'blocked' => l10n.mapCenterOnMePermissionBlockedBrowser,
          'arrived' => l10n.walkingNavigationArrived,
          // The desktop lists the steps; the phone says the next one.
          _ => '${l10n.walkingNavigationDepart} · Wall Street',
        });
        final beta = text(l10n.walkingNavigationBeta);
        final notice = text(l10n.walkingNavigationPreviewNotice(
            WalkingNavigationLimits.maxRouteKilometers));
        final credit = text(l10n.walkingNavigationRouteAttribution);
        final action = text(switch (state) {
          'blocked' => l10n.walkingNavigationRetry,
          'arrived' => l10n.walkingNavigationViewDestination,
          _ => l10n.walkingNavigationEnd,
        });
        expect(beta.top - above.bottom, closeTo(13, 0.5), reason: 'to beta');
        expect(notice.top - beta.bottom, closeTo(0, 0.5), reason: 'one group');
        expect(credit.top - notice.bottom, closeTo(13, 0.5),
            reason: 'to the credit');
        expect(action.top - credit.bottom, closeTo(21, 0.5),
            reason: 'to the actions');

        // A source line: normal weight, and a link like the others.
        final style = tester
            .widget<Text>(find.text(l10n.walkingNavigationRouteAttribution))
            .style!;
        final link = KubusFamilyType.of(
                tester.element(find.byType(KubusWalkingNavigationPanel)))
            .link;
        expect(style.fontWeight, FontWeight.w400);
        expect(style.color, link.color);
        expect(style.decoration, TextDecoration.underline);
        expect(
            tester
                .getSize(find.ancestor(
                    of: find.text(l10n.walkingNavigationRouteAttribution),
                    matching: find.byType(InkWell)))
                .height,
            greaterThanOrEqualTo(44));
      });
    }
  }

  testWidgets('permanently denied permission offers app settings',
      (tester) async {
    final provider = _providerWithLocationFailure(
      WalkingLocationAccessStatus.permissionDeniedPermanently,
    );
    addTearDown(provider.dispose);

    await _pumpPanel(tester, provider);

    expect(find.text('Open app settings'), findsOneWidget);
    expect(find.text('Open location settings'), findsNothing);
  });

  testWidgets('disabled services offer location settings', (tester) async {
    final provider = _providerWithLocationFailure(
      WalkingLocationAccessStatus.serviceDisabled,
    );
    addTearDown(provider.dispose);

    await _pumpPanel(tester, provider);

    expect(find.text('Open location settings'), findsOneWidget);
    expect(find.text('Open app settings'), findsNothing);
  });

  testWidgets('routing failures show distinct localized messages',
      (tester) async {
    final cases = <WalkingDirectionsErrorType, String>{
      WalkingDirectionsErrorType.noRoute:
          'No connected pedestrian route was found.',
      WalkingDirectionsErrorType.routeTooLong:
          'more than 5 km away in a straight line',
      WalkingDirectionsErrorType.sourceTimeout: 'route source timed out',
      WalkingDirectionsErrorType.sourceTransport:
          'route source could not be reached',
      WalkingDirectionsErrorType.sourceInvalidResponse:
          'returned an invalid response',
    };
    for (final entry in cases.entries) {
      final provider = WalkingNavigationProvider(
        directionsApi: _ThrowingApi(entry.key),
      );
      provider.start(_intent);
      await provider.updatePosition(const LatLng(46.04, 14.49));
      await _pumpPanel(tester, provider);
      expect(find.textContaining(entry.value), findsOneWidget);
      expect(find.text('internal routing detail'), findsNothing);
      provider.dispose();
    }
  });

  testWidgets('Slovene range message retains the map handoff and credit',
      (tester) async {
    final provider = WalkingNavigationProvider(
      directionsApi: _ThrowingApi(WalkingDirectionsErrorType.routeTooLong),
    );
    addTearDown(provider.dispose);
    provider.start(_intent);
    await provider.updatePosition(const LatLng(46.04, 14.49));

    await _pumpPanel(tester, provider, locale: const Locale('sl'));

    expect(find.textContaining('oddaljen več kot 5 km'), findsOneWidget);
    expect(find.text('Odpri cilj v drugi aplikaciji za zemljevide'),
        findsOneWidget);
    expect(find.textContaining('© sodelavci OpenStreetMap'), findsOneWidget);
  });

  testWidgets('the panel is as wide as its place, not as its longest line',
      (tester) async {
    tester.view.physicalSize = const Size(4000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = WalkingNavigationProvider(
      directionsApi: _ThrowingApi(WalkingDirectionsErrorType.noRoute),
    );
    addTearDown(provider.dispose);
    provider.start(_intent);
    await provider.updatePosition(const LatLng(46.04, 14.49));

    await _pumpPanel(tester, provider);

    expect(
        tester.getSize(find.byType(KubusWalkingNavigationPanel)).width, 4000);
  });
}

WalkingNavigationProvider _providerWithLocationFailure(
  WalkingLocationAccessStatus status,
) {
  final provider = WalkingNavigationProvider(directionsApi: _UnusedApi());
  final lease = provider.start(_intent);
  provider.reportLocationAccess(status, lease: lease);
  return provider;
}

Future<void> _pumpPanel(
  WidgetTester tester,
  WalkingNavigationProvider provider, {
  Locale locale = const Locale('en'),
  bool desktop = false,
  Size? size,
  VoidCallback? onAllowLocation,
  VoidCallback? onOpenAppSettings,
}) =>
    tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: size == null
                  ? const BoxConstraints()
                  : BoxConstraints(
                      minWidth: size.width,
                      maxWidth: size.width,
                      maxHeight: size.height),
              child: KubusWalkingNavigationPanel(
                desktop: desktop,
                navigation: provider,
                onEnd: () {},
                onResume: () {},
                onRetry: () {},
                onAllowLocation: onAllowLocation ?? () {},
                onOpenAppSettings: onOpenAppSettings ?? () {},
                onOpenLocationSettings: () {},
                onUseExternalMaps: () {},
                onViewDestination: () {},
              ),
            ),
          ),
        ),
      ),
    );

class _UnusedApi implements WalkingDirectionsApi {
  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) =>
      throw StateError('unused');

  @override
  void dispose() {}
}

class _ThrowingApi implements WalkingDirectionsApi {
  _ThrowingApi(this.type);

  final WalkingDirectionsErrorType type;

  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) =>
      Future<WalkingRoute>.error(
        WalkingDirectionsException('internal routing detail', type: type),
      );

  @override
  void dispose() {}
}

class _RouteApi implements WalkingDirectionsApi {
  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) async =>
      WalkingRoute(
        points: [origin, destination],
        steps: [
          WalkingRouteStep(
              type: 'depart',
              modifier: '',
              roadName: 'Wall Street',
              location: origin,
              distanceMeters: 120,
              durationSeconds: 90,
              geometryIndex: 0),
        ],
        distanceMeters: 1300,
        durationSeconds: 900,
      );

  @override
  void dispose() {}
}
