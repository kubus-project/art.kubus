import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/art_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;

void main() {
  testWidgets('ArtMapView mounts in widget tests', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ArtMapView(
            initialCenter: const ll.LatLng(46.056946, 14.505751),
            initialZoom: 12,
            minZoom: 3,
            maxZoom: 24,
            isDarkMode: false,
            styleAsset: 'assets/map_styles/kubus_light.json',
            onMapCreated: (_) {},
          ),
        ),
      ),
    );

    expect(
        find.byKey(const Key('art_map_view_test_placeholder')), findsOneWidget);
  });

  testWidgets('a mounted ArtMapView follows a theme change', (tester) async {
    var dark = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ArtMapView(
                    initialCenter: const ll.LatLng(46.056946, 14.505751),
                    initialZoom: 12,
                    minZoom: 3,
                    maxZoom: 24,
                    isDarkMode: dark,
                    styleAsset: dark
                        ? 'assets/map_styles/kubus_dark.json'
                        : 'assets/map_styles/kubus_light.json',
                    onMapCreated: (_) {},
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => dark = !dark),
                  child: const Text('Toggle map theme'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final map = find.byType(ArtMapView);
    expect(tester.widget<ArtMapView>(map).isDarkMode, isFalse);
    expect(tester.widget<ArtMapView>(map).styleAsset,
        'assets/map_styles/kubus_light.json');

    await tester.tap(find.text('Toggle map theme'));
    await tester.pump();
    expect(tester.widget<ArtMapView>(map).isDarkMode, isTrue);
    expect(tester.widget<ArtMapView>(map).styleAsset,
        'assets/map_styles/kubus_dark.json');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Retry resolves a failed map style again', (tester) async {
    var reads = 0;
    Future<String> resolveStyle() async {
      reads++;
      if (reads == 1) throw StateError('first style read failed');
      return 'assets/map_styles/kubus_light.json';
    }

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ArtMapView(
            initialCenter: const ll.LatLng(46.056946, 14.505751),
            initialZoom: 12,
            minZoom: 3,
            maxZoom: 24,
            isDarkMode: false,
            styleAsset: 'assets/map_styles/kubus_light.json',
            onMapCreated: (_) {},
            styleResolverForTest: resolveStyle,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(reads, 1);
    final retry = find.text('Retry');
    expect(retry, findsOneWidget);
    await tester.tap(retry);
    await tester.pump();
    await tester.pump();

    expect(reads, 2);
    expect(find.text('Retry'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, words, retryWords) in const [
    ('en', 'This did not load.', 'Retry'),
    ('sl', 'To se ni naložilo.', 'Poskusi znova'),
  ]) {
    for (final (size, scale) in const [
      (Size(390, 844), 1.0),
      (Size(360, 669), 1.0),
      (Size(360, 669), 2.0),
      (Size(834, 1112), 1.0),
      (Size(1440, 900), 1.0),
    ]) {
      testWidgets(
          'a failed map keeps Retry beside the tools ($locale, '
          '${size.width.toInt()}, ${scale}x)', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: ArtMapView(
                initialCenter: const ll.LatLng(46.056946, 14.505751),
                initialZoom: 12,
                minZoom: 3,
                maxZoom: 24,
                isDarkMode: false,
                styleAsset: 'assets/map_styles/kubus_light.json',
                onMapCreated: (_) {},
                styleResolverForTest: () async => throw StateError('gone'),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // The tools stand 21 px from the right edge and are 48 px wide.
        final free = size.width < 761 ? size.width - 21 - 48 : size.width - 21;
        expect(tester.getRect(find.text(words)).right, lessThan(free));
        final retry =
            tester.getRect(find.widgetWithText(TextButton, retryWords));
        expect(retry.right, lessThan(free));
        expect(retry.left, greaterThanOrEqualTo(21));
        expect(retry.height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
