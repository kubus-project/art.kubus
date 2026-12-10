import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/public_venue_projection.dart';
import 'package:art_kubus/widgets/map/overlays/venue_programme_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
          title: 'Test opening'),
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
    });
  }
}
