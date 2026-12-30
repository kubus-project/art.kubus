import 'dart:convert';

import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _key = 'artwork_view_history_v1.guest.local';

Future<void> _pump(WidgetTester tester,
    {Locale locale = const Locale('en')}) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const ViewHistoryScreen(),
    size: const Size(390, 844),
    locale: locale,
  );
  FlutterError.onError = previous;
  await tester.pump(const Duration(seconds: 1));
  expect(errors, isEmpty);
}

class _OneWork extends ArtworkProvider {
  @override
  Artwork? getArtworkById(String id) => Artwork(
      id: id,
      walletAddress: 'w',
      title: 'River notes',
      artist: 'Ana Kovač',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime(2026));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty history says one sentence and offers the map',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _pump(tester);
    expect(find.text('Artworks you open on this device appear here.'),
        findsOneWidget);
    expect(find.text('Explore the map'), findsOneWidget);
  });

  testWidgets('a list that cannot be read is not called empty and is kept',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _key: <String>['{broken'],
    });
    await _pump(tester, locale: const Locale('sl'));
    expect(find.byType(HomeMessage), findsOneWidget);
    // R61.1: a failed read, never "not available".
    expect(find.text('To se ni naložilo.'), findsOneWidget);
    expect(find.text('Tu se prikažejo umetnine, ki jih odpreš na tej napravi.'),
        findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(_key), <String>['{broken']);
  });

  test('a list of the wrong kind stays unread and unchanged', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_key: 'text'});
    final provider = ArtworkProvider();
    await provider.ensureHistoryLoaded();
    expect(provider.historyLoaded, isFalse);
    expect(provider.historyUnreadable, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_key), 'text');
  });

  // Review 3, finding 5: a failed read is said once, under what did load; a
  // work that is gone or private is not a failure.
  String entry(String id) => jsonEncode(<String, Object>{
        'artworkId': id,
        'viewedAt': DateTime.now().toIso8601String(),
      });
  void server(http.Response Function() answer) {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    BackendApiService().setHttpClient(MockClient((request) async => answer()));
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));
  }

  http.Response works(List<String> ids) => http.Response(
      jsonEncode({
        'success': true,
        'data': [
          for (final id in ids)
            {'id': id, 'title': 'Work $id', 'artist': 'Ana Kovač'}
        ],
      }),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'});

  Future<void> openHistory(WidgetTester tester, List<String> cached) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _key: <String>[entry('a1'), entry('a2')],
    });
    await PublicFallbackService().resetForTesting();
    final provider = ArtworkProvider();
    for (final id in cached) {
      provider.addOrUpdateArtwork(_OneWork().getArtworkById(id)!);
    }
    final previous = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const ViewHistoryScreen(),
        size: const Size(390, 844),
        extraProviders: [
          ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ]);
    FlutterError.onError = previous;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> closeHistory(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 5));
  }

  for (final cached in const [
    ['a1'],
    <String>[]
  ]) {
    testWidgets(
        'works that could not be read have one line and Retry '
        '(${cached.length} in memory)', (tester) async {
      var down = true;
      server(() =>
          down ? http.Response('{"success":false}', 503) : works(['a1', 'a2']));
      await openHistory(tester, cached);
      expect(find.byType(KubusSearchResultRow), findsNWidgets(cached.length));
      expect(find.text('This did not load.'), findsOneWidget);
      // Nothing that removes stands beside an unread part.
      expect(find.text('Clear history on this device'), findsNothing);
      down = false;
      // The breaker that the outage opened is closed again.
      await PublicFallbackService().resetForTesting();
      await tester.tap(find.text('Retry'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(KubusSearchResultRow), findsNWidgets(2));
      expect(find.text('This did not load.'), findsNothing);
      await closeHistory(tester);
    });

    testWidgets(
        'a work that is gone leaves no line and no Retry '
        '(${cached.length} in memory)', (tester) async {
      server(() => works(const []));
      await openHistory(tester, cached);
      expect(find.byType(KubusSearchResultRow), findsNWidgets(cached.length));
      expect(find.text('This did not load.'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Artworks you open on this device appear here.'),
          cached.isEmpty ? findsOneWidget : findsNothing);
      await closeHistory(tester);
    });
  }

  testWidgets('a row never shows a marker code', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _key: <String>[
        jsonEncode(<String, Object>{
          'artworkId': 'a1',
          'markerId': 'M24',
          'viewedAt': DateTime.now().toIso8601String(),
        }),
      ],
    });
    final previous = FlutterError.onError;
    await pumpProductSurface(tester,
        child: const ViewHistoryScreen(),
        size: const Size(390, 844),
        extraProviders: [
          ChangeNotifierProvider<ArtworkProvider>(create: (_) => _OneWork()),
        ]);
    FlutterError.onError = previous;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('River notes'), findsOneWidget);
    expect(find.textContaining('M24'), findsNothing);
    expect(find.textContaining('Viewed'), findsOneWidget);
  });

  testWidgets('desktop history uses the artwork wall and its default drawing',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _key: <String>[
        jsonEncode(<String, Object>{
          'artworkId': 'a1',
          'viewedAt': DateTime.now().toIso8601String(),
        }),
      ],
    });
    await pumpProductSurface(
      tester,
      child: const ViewHistoryScreen(),
      size: const Size(1440, 900),
      extraProviders: [
        ChangeNotifierProvider<ArtworkProvider>(create: (_) => _OneWork()),
      ],
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ArtworkWall), findsOneWidget);
    expect(find.byType(ArtworkWallDrawing), findsOneWidget);
    expect(find.byType(KubusSearchResultRow), findsNothing);
    expect(find.text('River notes'), findsOneWidget);
    expect(find.textContaining('Viewed'), findsOneWidget);
  });

  testWidgets('works that cannot be resolved offer a retry', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _key: <String>[
        jsonEncode(<String, Object>{
          'artworkId': 'gone',
          'viewedAt': DateTime(2026, 12, 1).toIso8601String(),
        }),
      ],
    });
    await _pump(tester);
    await tester.pump(const Duration(seconds: 2));
    // R61.1 (review finding 7).
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Not available'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });
}
