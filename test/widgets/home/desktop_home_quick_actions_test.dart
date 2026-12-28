import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

void main() {
  const visited = <String>[
    'map',
    'community',
    'marketplace',
    'achievements',
    'dao_hub',
    'studio',
    'institution_hub',
  ];

  for (final scenario in const <(String, Locale, double)>[
    ('en 1x', Locale('en'), 1.0),
    ('sl 2x text', Locale('sl'), 2.0),
  ]) {
    testWidgets('desktop Home recorded quick actions lay out (${scenario.$1})',
        (tester) async {
      final api = BackendApiService();
      api.setHttpClient(MockClient((_) async => http.Response(
            jsonEncode({'success': true, 'data': <Object>[]}),
            200,
            headers: const {'content-type': 'application/json'},
          )));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: qaShellHost(const DesktopHomeScreen()),
        // Tall enough that the lazily built quick-actions section is laid
        // out at 2x text too.
        size: const Size(1440, 4000),
        locale: scenario.$2,
        textScale: scenario.$3,
        signedInProfile: qaOwner(),
        extraProviders: [qaNavigationWithVisits(visited)],
      );
      final shortcuts =
          tester.widget<HomeFlow>(find.byType(HomeFlow)).shortcuts;
      // Hand error reporting back before expecting: a failing expect while
      // the harness hook collects errors would hang the test.
      FlutterError.onError = prior;
      expect(errors, isEmpty, reason: errors.join(' | '));
      expect(shortcuts.length, AppConfig.enableWeb3 ? visited.length : 5);
      expect(shortcuts.map((e) => e.id), everyElement(isIn(visited)));

      final homeScroll = find
          .descendant(
              of: find.byType(HomeFlow), matching: find.byType(Scrollable))
          .first;
      final controls = <Rect>[];
      for (final shortcut in shortcuts) {
        final control = find.byKey(ValueKey<String>('entry:${shortcut.id}'));
        await tester.scrollUntilVisible(control, 500, scrollable: homeScroll);
        // ensureVisible can jump to a cached child before the viewport has
        // painted at the new offset. Measure every row in content coordinates.
        await tester.pump();
        expect(control, findsOneWidget, reason: shortcut.id);
        expect(
          find.descendant(
              of: control,
              matching: find.text(shortcut.label, findRichText: true)),
          findsOneWidget,
          reason: shortcut.id,
        );
        expect(tester.widget<KubusPressable>(control).onPressed, isNotNull,
            reason: shortcut.id);
        final rect = tester.getRect(control);
        expect(rect.left, greaterThanOrEqualTo(0), reason: shortcut.id);
        expect(rect.right, lessThanOrEqualTo(1440), reason: shortcut.id);
        expect(rect.height, greaterThanOrEqualTo(44), reason: shortcut.id);
        final offset =
            tester.state<ScrollableState>(homeScroll).position.pixels;
        controls.add(rect.shift(Offset(0, offset)));
      }
      for (var index = 1; index < controls.length; index++) {
        expect(
            controls[index].top, greaterThanOrEqualTo(controls[index - 1].top),
            reason: 'Rendered shortcut order must match HomeFlow order');
      }
    });
  }

  // Review 7, finding 1 (R61): the panel reads two sources, and either may fail.
  testWidgets(
      'a failed artwork read is said under Trending, and Retry reads it',
      (tester) async {
    var fails = true;
    var reads = 0;
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      final artworks = request.url.path == '/api/artworks';
      if (artworks) reads++;
      return http.Response(
        jsonEncode({
          'success': true,
          // The numbers answer too: only the works fail here.
          'data': request.url.path.startsWith('/api/stats/')
              ? {
                  'counters': <String, int>{'artworks': 3}
                }
              : <Object>[],
        }),
        artworks && fails ? 500 : 200,
        headers: const {'content-type': 'application/json'},
      );
    }));
    // The panels wait for every first read: the groups for the token, the feed
    // for the place. Both have to answer here.
    for (final name in ['geolocator', 'geolocator_android']) {
      final channel = MethodChannel('flutter.baseflow.com/$name');
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => false);
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
    }
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    addTearDown(api.resetCredentialStoreForTesting);
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: qaShellHost(const DesktopHomeScreen()),
      size: const Size(1440, 4000),
      signedInProfile: qaOwner(),
    );
    FlutterError.onError = prior;
    // The read is tried again once before it counts as failed.
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(HomeFlow)))!;
    final failure = find.text(l.commonDidNotLoad, findRichText: true);
    final retry = find.text(l.commonRetry);
    expect(reads, greaterThan(0));
    expect(find.text(l.homeBoardTrending, findRichText: true), findsOneWidget);
    expect(failure, findsOneWidget);
    expect(retry, findsOneWidget);

    fails = false;
    final before = reads;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(reads, before + 1);
    expect(failure, findsNothing);
    expect(retry, findsNothing);
  });
}
