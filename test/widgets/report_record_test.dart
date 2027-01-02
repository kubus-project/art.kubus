import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/content_report_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/report_record.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/map/marker_info_detail_screen.dart';

import '../spatial/spatial_test_fixtures.dart' show spatialProfile;
import '../support/account_session_fixture.dart';
import '../support/island_harness.dart' show islandReads;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final type in const [
    ShareEntityType.artwork,
    ShareEntityType.institution,
    ShareEntityType.event,
    ShareEntityType.exhibition,
    ShareEntityType.collection,
    ShareEntityType.marker,
  ]) {
    testWidgets('the report names the $type and says it was sent',
        (tester) async {
      AccountSessionFixture.start(accountId: 'report-record-account');
      addTearDown(AccountSessionFixture.end);
      final sent = <Map<String, dynamic>>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/reports') {
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response('{"success":true,"data":{}}', 200);
      }));
      addTearDown(
          () => BackendApiService().setHttpClient(createPlatformHttpClient()));
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => reportRecord(context,
                  type: type, id: 'record-1', title: 'River wall'),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('River wall'), findsOneWidget);
      final spam = find.byKey(Key('choice_${ReportCategory.spam.index}'));
      await tester.ensureVisible(spam);
      await tester.tap(spam);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('report-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(sent.single['targetType'], type.analyticsTargetType);
      expect(sent.single['targetId'], 'record-1');
      expect(sent.single['reasonCode'], 'spam');
      expect(find.textContaining('Report submitted'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  }

  testWidgets('a place for itself can be reported by everybody but its maker',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(AccountSessionFixture.end);
    final report = find.byKey(const ValueKey<String>('marker-report'));

    Future<void> show(ProfileProvider profile, {String id = 'marker-1'}) =>
        tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<ProfileProvider>.value(value: profile),
            ...islandReads(),
          ],
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: MarkerInfoDetailScreen(
              marker: ArtMarker(
                id: id,
                name: 'River wall',
                description: 'A painted wall.',
                position: const LatLng(46.0569, 14.5058),
                type: ArtMarkerType.streetArt,
                createdAt: DateTime(2026),
                createdBy: 'wallet-1',
              ),
            ),
          ),
        ));

    // A guest.
    AccountSessionFixture.end();
    final guest = ProfileProvider();
    addTearDown(guest.dispose);
    await show(guest);
    expect(report, findsOneWidget);
    // What a search puts on the map for a moment has no record behind it.
    await show(guest, id: 'search_temp_artwork-1');
    expect(report, findsNothing);

    // Another person, and then the one who made it.
    AccountSessionFixture.start(accountId: 'account-2', wallet: 'wallet-2');
    final visitor = ProfileProvider()
      ..setCurrentUser(spatialProfile('account-2', 'wallet-2'));
    addTearDown(visitor.dispose);
    await show(visitor);
    expect(report, findsOneWidget);
    await tester.tap(report);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('report-submit')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    AccountSessionFixture.start(accountId: 'account-1', wallet: 'wallet-1');
    final maker = ProfileProvider()..setCurrentUser(spatialProfile());
    addTearDown(maker.dispose);
    await show(maker);
    expect(report, findsNothing);
  });
}
