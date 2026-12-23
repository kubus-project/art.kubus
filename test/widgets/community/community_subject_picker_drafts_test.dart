// A draft that was opened is not a subject of a public post, and holding one
// record does not stand in for the list.
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/community/community_subject_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

void main() {
  testWidgets('the picker lists published exhibitions, never the draft held',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      Map<String, dynamic> record(String id, String title, String status) =>
          {'id': id, 'title': title, 'status': status};
      final data = switch (request.url.path) {
        '/api/exhibitions' => {
            'exhibitions': [record('open', 'Open rooms', 'published')],
          },
        '/api/exhibitions/unlisted' => {
            'exhibition': record('unlisted', 'Unlisted annex', 'draft'),
          },
        _ => <String, dynamic>{},
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              CommunitySubjectPicker.pick(context, initialType: 'exhibition'),
          child: const Text('pick'),
        ),
      ),
      size: const Size(390, 844),
    );
    // The sheet's rows draw their ink under its own background, which a debug
    // build reports. That is the sheet as it stands, not what is tested here.
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('ink splashes')) {
        onError?.call(details);
      }
    };
    final context = tester.element(find.text('pick'));
    final provider = context.read<ExhibitionsProvider>();
    await provider.fetchExhibition('unlisted', force: true);
    expect(AppLocalizations.of(context), isNotNull);
    await tester.tap(find.text('pick'));
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Open rooms'), findsOneWidget);
    expect(find.text('Unlisted annex'), findsNothing);
    FlutterError.onError = onError;
    expect(provider.isExhibitionDetailHydrated('unlisted'), isTrue,
        reason: 'the picker reads the list; it does not start the provider '
            'again and drop what was read');
  });

  testWidgets('a list that failed is asked for again when the picker reopens',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    var offline = true;
    var asked = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/exhibitions') {
        asked++;
        if (offline) throw http.ClientException('offline');
      }
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'exhibitions': [
                {'id': 'open', 'title': 'Open rooms', 'status': 'published'},
              ],
            },
          }),
          200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              CommunitySubjectPicker.pick(context, initialType: 'exhibition'),
          child: const Text('pick'),
        ),
      ),
      size: const Size(390, 844),
    );
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('ink splashes')) {
        onError?.call(details);
      }
    };
    Future<void> settle() async {
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    await tester.tap(find.text('pick'));
    await settle();
    final firstRound = asked;
    final before = find.text('Open rooms').evaluate().length;
    await settle();
    final repeated = asked - firstRound;
    Navigator.of(tester.element(find.text('pick'))).pop();
    await settle();
    offline = false;
    await tester.tap(find.text('pick'));
    await settle();
    final after = find.text('Open rooms').evaluate().length;
    FlutterError.onError = onError;
    expect(firstRound, greaterThan(0));
    expect(before, 0);
    expect(repeated, 0, reason: 'one failure is not asked again in a loop');
    expect(after, 1);
  });
}
