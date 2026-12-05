import 'dart:ui' show SemanticsAction;

import 'package:art_kubus/features/map/navigation/walking_navigation_models.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/services/walking_directions_service.dart';
import 'package:art_kubus/widgets/map/navigation/kubus_walking_navigation_panel.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

const _intent = WalkingNavigationIntent(
  destinationId: 'artwork-1',
  destinationLabel: 'Artwork',
  destination: LatLng(45.65, 13.77),
);

class _FailingApi implements WalkingDirectionsApi {
  _FailingApi(this.type, {this.statusCode});

  final WalkingDirectionsErrorType type;
  final int? statusCode;

  @override
  Future<WalkingRoute> route({
    required LatLng origin,
    required LatLng destination,
  }) =>
      Future<WalkingRoute>.error(
        WalkingDirectionsException('detail',
            type: type, statusCode: statusCode),
      );

  @override
  void dispose() {}
}

Future<WalkingNavigationProvider> _failed(
  WalkingDirectionsErrorType type, {
  int? statusCode,
}) async {
  final provider = WalkingNavigationProvider(
    directionsApi: _FailingApi(type, statusCode: statusCode),
  );
  provider.start(_intent);
  await provider.updatePosition(const LatLng(45.649, 13.768));
  return provider;
}

Future<void> _pump(
  WidgetTester tester,
  WalkingNavigationProvider provider, {
  Locale locale = const Locale('en'),
  VoidCallback? onUseExternalMaps,
  VoidCallback? onRetry,
  VoidCallback? onOpenAttribution,
}) =>
    tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: KubusWalkingNavigationPanel(
            navigation: provider,
            onEnd: () {},
            onResume: () {},
            onRetry: onRetry ?? () {},
            onAllowLocation: () {},
            onOpenAppSettings: () {},
            onOpenLocationSettings: () {},
            onUseExternalMaps: onUseExternalMaps ?? () {},
            onViewDestination: () {},
            onOpenAttribution: onOpenAttribution,
          ),
        ),
      ),
    );

/// Records what the platform is asked to open, so the credit link's default
/// action is checked down to the launch mode.
class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final List<String> urls = <String>[];
  final List<PreferredLaunchMode> modes = <PreferredLaunchMode>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    modes.add(options.mode);
    return true;
  }
}

void main() {
  testWidgets('English out-of-coverage state: honest, no retry, handoff kept',
      (tester) async {
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);
    var handoffs = 0;

    await _pump(tester, provider, onUseExternalMaps: () => handoffs += 1);

    expect(find.text("Walking directions aren't available in this area yet."),
        findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.text('The walking route source could not be reached.'),
        findsNothing);
    expect(
        find.text('Open the destination in another maps app'), findsOneWidget);
    expect(find.text('Use external maps'), findsNothing);
    await tester.tap(find.text('Open the destination in another maps app'));
    expect(handoffs, 1);
  });

  testWidgets('Slovene out-of-coverage state: honest, no retry, handoff kept',
      (tester) async {
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);

    await _pump(tester, provider, locale: const Locale('sl'));

    expect(find.text('Navodila za hojo na tem območju še niso na voljo.'),
        findsOneWidget);
    expect(find.text('Poskusi znova'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.text('Odpri cilj v drugi aplikaciji za zemljevide'),
        findsOneWidget);
    expect(find.text('Uporabi zunanje zemljevide'), findsNothing);
  });

  testWidgets('the unavailable state keeps its retry control', (tester) async {
    final provider = await _failed(
      WalkingDirectionsErrorType.sourceHttp,
      statusCode: 503,
    );
    addTearDown(provider.dispose);
    var retries = 0;

    await _pump(tester, provider, onRetry: () => retries += 1);

    expect(find.text('The walking route source could not be reached.'),
        findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(
        find.text('Open the destination in another maps app'), findsOneWidget);
    expect(find.text('Use external maps'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('the ODbL credit is a focusable link to the OSM copyright page',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);
    var opened = 0;

    await _pump(tester, provider, onOpenAttribution: () => opened += 1);

    final credit = find.text('Route data © OpenStreetMap contributors, ODbL');
    expect(credit, findsOneWidget);
    final data = tester.getSemantics(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.link == true,
      ),
    );
    expect(data.flagsCollection.isLink, isTrue);
    expect(data.label, 'Route data © OpenStreetMap contributors, ODbL');
    expect(data.hint, contains('OpenStreetMap copyright'));
    // A screen reader activates the link through the semantics tap action; the
    // wrapper node must carry it because it hides the InkWell's own node.
    expect(data.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(walkingRouteAttributionUri.toString(),
        'https://www.openstreetmap.org/copyright');

    final inkWell = find.ancestor(of: credit, matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(inkWell).canRequestFocus, isTrue);
    await tester.tap(credit);
    expect(opened, 1);
    tester.semantics.tap(find.semantics.byLabel(
      'Route data © OpenStreetMap contributors, ODbL',
    ));
    await tester.pump();
    expect(opened, 2);
    semantics.dispose();
  });

  testWidgets(
      'the credit link opens the OSM copyright page in the system browser '
      'by default, by tap and by the screen-reader action', (tester) async {
    final semantics = tester.ensureSemantics();
    final launcher = _RecordingUrlLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);

    // No onOpenAttribution: the panel's own default action runs.
    await _pump(tester, provider);

    await tester.tap(
      find.text('Route data © OpenStreetMap contributors, ODbL'),
    );
    await tester.pump();
    expect(launcher.urls, <String>['https://www.openstreetmap.org/copyright']);
    expect(launcher.modes, <PreferredLaunchMode>[
      PreferredLaunchMode.externalApplication,
    ]);

    tester.semantics.tap(find.semantics.byLabel(
      'Route data © OpenStreetMap contributors, ODbL',
    ));
    await tester.pump();
    expect(launcher.urls, hasLength(2));
    expect(launcher.urls.last, 'https://www.openstreetmap.org/copyright');
    expect(launcher.modes.last, PreferredLaunchMode.externalApplication);
    semantics.dispose();
  });

  testWidgets('the credit link is a tap target of at least 44 logical pixels',
      (tester) async {
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);

    await _pump(tester, provider);

    final inkWell = find.ancestor(
      of: find.text('Route data © OpenStreetMap contributors, ODbL'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(inkWell).height, greaterThanOrEqualTo(44));
  });

  testWidgets('the Slovene credit names the ODbL licence', (tester) async {
    final provider = await _failed(
      WalkingDirectionsErrorType.outOfCoverage,
      statusCode: 422,
    );
    addTearDown(provider.dispose);

    await _pump(tester, provider, locale: const Locale('sl'));

    expect(find.text('Podatki poti © sodelavci OpenStreetMap, ODbL'),
        findsOneWidget);
  });

  for (final desktop in <TargetPlatform>[
    TargetPlatform.windows,
    TargetPlatform.android,
  ]) {
    for (final entry in <String,
        ({
      WalkingDirectionsErrorType type,
      int status,
      List<String> labels,
    })>{
      'out of coverage': (
        type: WalkingDirectionsErrorType.outOfCoverage,
        status: 422,
        labels: <String>['Open the destination in another maps app'],
      ),
      'unavailable (503)': (
        type: WalkingDirectionsErrorType.sourceHttp,
        status: 503,
        labels: <String>[
          'Retry',
          'Open the destination in another maps app',
        ],
      ),
    }.entries) {
      testWidgets(
          'every action in the ${entry.key} state is a button of at least '
          '44 logical pixels on ${desktop.name}, with a tap action',
          (tester) async {
        // Reset in finally: the binding checks the override before tear-downs.
        debugDefaultTargetPlatformOverride = desktop;
        final semantics = tester.ensureSemantics();
        final provider = await _failed(
          entry.value.type,
          statusCode: entry.value.status,
        );
        addTearDown(provider.dispose);

        try {
          await _pump(tester, provider);

          final buttons = find.bySubtype<TextButton>();
          // The handoff (and Retry when offered) plus End.
          expect(buttons, findsNWidgets(entry.value.labels.length + 1));
          for (final element in buttons.evaluate()) {
            final size = tester.getSize(find.byElementPredicate(
              (candidate) => candidate == element,
            ));
            expect(size.height, greaterThanOrEqualTo(44));
          }
          for (final label in entry.value.labels) {
            final data = tester.getSemantics(find.text(label));
            expect(data.flagsCollection.isButton, isTrue, reason: label);
            expect(data.label, contains(label));
            expect(
                data.getSemanticsData().hasAction(SemanticsAction.tap), isTrue,
                reason: label);
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
        semantics.dispose();
      });
    }
  }
}
