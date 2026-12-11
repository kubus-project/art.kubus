import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/widgets/map/overlays/venue_programme_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('programme parses licensed import credit and ignores unsafe URLs', () {
    final item = PublicVenueItemProjection.fromJson({
      'id': '33333333-3333-4333-8333-333333333333',
      'type': 'event',
      'title': 'Imported event',
      'sourceAttribution': {
        'label': 'Linz open data',
        'sourceUrl': 'javascript:alert(1)',
        'datasetUrl': 'https://data.example/dataset',
        'license': 'CC BY 4.0',
        'licenseUrl': 'https://data.example/terms',
        'adaptation': 'Adapted to event facts',
      },
    });
    final credit = item!.sourceAttribution!;
    expect(credit, isA<EventSourceAttribution>());
    expect(credit.sourceUrl, isNull);
    expect(credit.toJson(), {
      'label': 'Linz open data',
      'datasetUrl': 'https://data.example/dataset',
      'license': 'CC BY 4.0',
      'licenseUrl': 'https://data.example/terms',
      'adaptation': 'Adapted to event facts',
    });
  });

  const venue = PublicVenueProjection(
    markerId: '11111111-1111-4111-8111-111111111111',
    institutionId: '22222222-2222-4222-8222-222222222222',
    name: 'Test venue',
    latitude: 46.05,
    longitude: 14.5,
    items: [
      PublicVenueItemProjection(
          id: '33333333-3333-4333-8333-333333333333',
          type: 'exhibition',
          title: 'Test exhibition'),
      PublicVenueItemProjection(
          id: '44444444-4444-4444-8444-444444444444',
          type: 'event',
          title: 'Test opening',
          sourceAttribution: EventSourceAttribution(
            label: 'Linz open data',
            license: 'CC BY 4.0',
            adaptation: 'Adapted to event facts',
          )),
    ],
  );
  for (final language in ['en', 'sl']) {
    testWidgets('only offers the selected venue’s programme ($language)',
        (tester) async {
      Future<void> render(String markerId) async {
        await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
              body: VenueProgrammeMenu(
            institutionId: venue.institutionId,
            markerId: markerId,
            load: (_) async => venue,
          )),
        ));
        await tester.pumpAndSettle();
      }

      await render('another-marker');
      expect(find.byIcon(Icons.event_outlined), findsNothing);
      await render(venue.markerId);
      await tester.tap(find.byIcon(Icons.event_outlined));
      await tester.pumpAndSettle();
      expect(find.textContaining('Test exhibition'), findsOneWidget);
      expect(find.textContaining('Test opening'), findsOneWidget);
      expect(find.textContaining('Linz open data'), findsOneWidget);
      expect(find.text('CC BY 4.0'), findsOneWidget);
      expect(
          find.text(language == 'sl'
              ? 'Podatki so prirejeni za prikaz dogodka.'
              : 'Adapted to event facts.'),
          findsOneWidget);
    });
  }

  group('the programme control names what the map flags stand for', () {
    PublicVenueItemProjection item(int n, String type) =>
        PublicVenueItemProjection(
          id: '55555555-5555-4555-8555-${n.toString().padLeft(12, '0')}',
          type: type,
          title: 'Item $n',
        );

    PublicVenueProjection venueWith(List<PublicVenueItemProjection> items) =>
        PublicVenueProjection(
          markerId: venue.markerId,
          institutionId: venue.institutionId,
          name: venue.name,
          latitude: venue.latitude,
          longitude: venue.longitude,
          items: items,
        );

    testWidgets('1 exhibition and 2 events, exhibitions first (en)',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: VenueProgrammeMenu(
            institutionId: venue.institutionId,
            markerId: venue.markerId,
            load: (_) async => venueWith(
              [item(1, 'event'), item(2, 'exhibition'), item(3, 'event')],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Programme · 1 exhibition, 2 events'),
        findsOneWidget,
      );
    });

    testWidgets('Slovene plurals follow the count (sl)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: VenueProgrammeMenu(
            institutionId: venue.institutionId,
            markerId: venue.markerId,
            load: (_) async => venueWith(
              [
                item(1, 'exhibition'),
                item(2, 'exhibition'),
                item(3, 'event'),
                item(4, 'event'),
                item(5, 'event'),
              ],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Program · 2 razstavi, 3 dogodki'),
        findsOneWidget,
      );
    });
  });
}
