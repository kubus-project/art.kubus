import 'dart:convert';

import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

class _SavedEvents extends SavedItemsProvider {
  @override
  List<SavedItemRecord> get savedEventItems => [
        for (final id in ['timed', 'civil'])
          SavedItemRecord(
              type: SavedItemType.event,
              id: id,
              savedAt: DateTime.utc(2026, 12, 10)),
      ];
  @override
  int get totalSavedCount => savedEventItems.length;
  @override
  int get savedEventsCount => savedEventItems.length;
}

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final language in ['en', 'sl']) {
    for (final saved in [true, false]) {
      testWidgets(
          '${saved ? "saved events" : "linked exhibition events"} use the venue civil day in $language',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        final api = BackendApiService();
        api.resetCredentialStoreForTesting(
            store: AuthCredentialStore(web: true));
        addTearDown(() {
          api.resetCredentialStoreForTesting();
          api.setHttpClient(createPlatformHttpClient());
        });
        const eventRows = [
          {
            'id': 'timed',
            'title': 'Midnight in Kathmandu',
            'startsAt': '2027-01-15T20:30:00Z',
            'timeZone': 'Asia/Kathmandu'
          },
          {
            'id': 'civil',
            'title': 'Santiago civil day',
            'startsAt': '2027-09-05',
            'timeZone': 'America/Santiago'
          },
        ];
        final exhibition = Exhibition(id: 'ex-1', title: 'Programme');
        api.setHttpClient(MockClient((request) async {
          final data = switch (request.url.path) {
            '/api/events' || '/api/exhibitions/ex-1/events' => {
                'events': eventRows
              },
            '/api/exhibitions/ex-1' => {
                'exhibition': {'id': exhibition.id, 'title': exhibition.title}
              },
            _ => <String, Object?>{},
          };
          return http.Response(jsonEncode({'success': true, 'data': data}), 200,
              headers: {'content-type': 'application/json'});
        }));
        final events = EventsProvider();
        final exhibitions = ExhibitionsProvider();
        await events.loadEvents(refresh: true);
        await exhibitions.listExhibitionEvents(exhibition.id);
        expect(events.events.length, 2);
        expect(exhibitions.programEventsFor(exhibition.id).length, 2);
        final prior = FlutterError.onError;
        try {
          expect(
              await pumpProductSurface(tester,
                  size: const Size(900, 2000),
                  locale: Locale(language),
                  extraProviders: [
                    ChangeNotifierProvider<SavedItemsProvider>.value(
                        value: _SavedEvents()),
                    ChangeNotifierProvider<EventsProvider>.value(value: events),
                    ChangeNotifierProvider<ExhibitionsProvider>.value(
                        value: exhibitions),
                  ],
                  child: saved
                      ? const SavedItemsScreen()
                      : ExhibitionDetailScreen(
                          exhibitionId: exhibition.id,
                          initialExhibition: exhibition)),
              isEmpty);
        } finally {
          FlutterError.onError = prior;
        }
        await tester.pumpAndSettle();
        final context = tester.element(
            find.byType(saved ? SavedItemsScreen : ExhibitionDetailScreen));
        for (final (title, date) in [
          ('Midnight in Kathmandu', DateTime.utc(2027, 1, 16)),
          ('Santiago civil day', DateTime.utc(2027, 9, 5))
        ]) {
          expect(find.text(title), findsWidgets);
          if (saved) {
            expect(find.text(KubusDateFormat.dMMMy(language).format(date)),
                findsWidgets);
          } else {
            final row = find
                .ancestor(of: find.text(title), matching: find.byType(InkWell))
                .first;
            Finder within(Finder match) =>
                find.descendant(of: row, matching: match);
            final material = MaterialLocalizations.of(context);
            expect(
                within(find.bySemanticsLabel(material.formatMediumDate(date))),
                findsOneWidget);
            expect(
                within(find.bySemanticsLabel(material
                    .formatMediumDate(date.subtract(const Duration(days: 1))))),
                findsNothing);
            expect(within(find.text(DateFormat.E(language).format(date))),
                findsOneWidget);
            expect(within(find.text(DateFormat.d(language).format(date))),
                findsOneWidget);
            expect(
                within(find
                    .textContaining(DateFormat.yMMM(language).format(date))),
                findsOneWidget);
          }
        }
      });
    }
  }
}
