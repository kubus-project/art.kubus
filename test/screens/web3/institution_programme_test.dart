import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/web3/institution/institution_programme.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app() => const MaterialApp(
      locale: Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: InstitutionProgramme(institutionId: 'venue')),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  testWidgets('loads the next public page and retains the first',
      (tester) async {
    final offsets = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final offset = request.url.queryParameters['offset']!;
      offsets.add(offset);
      return http.Response(
        jsonEncode({
          'success': true,
          'events': [
            {
              'id': 'event-$offset',
              'title': 'Museum event $offset',
              'status': 'published',
              'startsAt': '2026-12-12T19:00:00Z',
              'locationName': 'Cukrarna, Ljubljana',
            },
          ],
          'pagination': {'hasMore': offset == '0'},
        }),
        200,
      );
    }));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Museum event 0'), findsOneWidget);
    expect(find.text('Cukrarna, Ljubljana'), findsOneWidget);
    expect(find.text('Published'), findsOneWidget);
    expect(find.text('Sat'), findsOneWidget);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(offsets, ['0', '1']);
    expect(find.text('Museum event 0'), findsOneWidget);
    expect(find.text('Museum event 1'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });
}
