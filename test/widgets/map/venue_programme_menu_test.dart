import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/widgets/map/overlays/venue_programme_menu.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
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
      expect(
          find.byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.event),
          findsNothing);
      await render(venue.markerId);
      final semantics = tester.ensureSemantics();
      expect(
          tester.getSemantics(
              find.byType(PopupMenuButton<PublicVenueItemProjection>)),
          isSemantics(isButton: true, hasTapAction: true));
      semantics.dispose();
      await tester.tap(find.byWidgetPredicate(
          (w) => w is KubusIcon && w.glyph == KubusGlyph.event));
      await tester.pumpAndSettle();
      expect(find.textContaining('Test exhibition'), findsOneWidget);
      expect(find.textContaining('Test opening'), findsOneWidget);
      expect(find.textContaining('Linz open data'), findsOneWidget);
      expect(find.text('CC BY 4.0'), findsOneWidget);
      expect(
          find.text(language == 'sl'
              ? 'Podatki so prirejeni za prikaz dogodka.'
              : 'Data adapted to show the event.'),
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

    group('says what is on now, as the flags do', () {
      PublicVenueItemProjection scheduled(
        int n,
        String type, {
        DateTime? startsAt,
        DateTime? endsAt,
        DateTime? startsOn,
        DateTime? endsOn,
        String status = 'scheduled',
      }) =>
          PublicVenueItemProjection(
            id: '66666666-6666-4666-8666-${n.toString().padLeft(12, '0')}',
            type: type,
            title: 'Scheduled $n',
            startsAt: startsAt,
            endsAt: endsAt,
            startsOn: startsOn,
            endsOn: endsOn,
            scheduleStatus: status,
          );

      final clock = DateTime(2026, 12, 11, 12);
      final items = <PublicVenueItemProjection>[
        scheduled(1, 'exhibition',
            startsOn: DateTime.utc(2026, 11, 20),
            endsOn: DateTime.utc(2099, 1, 7)),
        scheduled(2, 'event',
            startsAt: DateTime(2026, 12, 11, 10),
            endsAt: DateTime(2026, 12, 11, 14)),
        // Next month: in the programme, not on now.
        scheduled(3, 'event', startsAt: DateTime(2027, 1, 20, 19)),
        scheduled(4, 'event',
            startsAt: DateTime(2026, 12, 11, 10),
            endsAt: DateTime(2026, 12, 11, 14),
            status: 'cancelled'),
      ];

      PublicVenueProjection venueOf(List<PublicVenueItemProjection> items) =>
          PublicVenueProjection(
            markerId: venue.markerId,
            institutionId: venue.institutionId,
            name: venue.name,
            latitude: venue.latitude,
            longitude: venue.longitude,
            items: items,
          );

      test('only what a flag stands for is counted (en)', () {
        final l10n = AppLocalizationsEn();
        expect(
          venueProgrammeSummary(l10n, venueOf(items), now: clock),
          'On now: 1 exhibition, 1 event',
          reason: 'the event next month and the cancelled one are not on now',
        );
      });

      test('Slovene says the same (sl)', () {
        final l10n = AppLocalizationsSl();
        expect(
          venueProgrammeSummary(l10n, venueOf(items), now: clock),
          'Zdaj: 1 razstava, 1 dogodek',
        );
      });

      test('a venue with nothing on now says what its programme holds', () {
        final l10n = AppLocalizationsEn();
        expect(
          venueProgrammeSummary(l10n, venueOf([items[2]]), now: clock),
          '1 event',
          reason: 'no flag stands on the map, so nothing is claimed as on now',
        );
      });
    });
  });
}
