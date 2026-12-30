import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      'search results are clickable and outside Flutter UI remains active',
      (tester) async {
    final themeProvider = ThemeProvider();
    addTearDown(themeProvider.dispose);

    final controller = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.home,
        minChars: 1,
        debounceDuration: Duration.zero,
      ),
      searchService: _FakeSearchService(),
    );
    addTearDown(controller.dispose);

    KubusSearchResult? tapped;
    var outsideButtonTapCount = 0;

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: KubusGeneralSearch(
                    controller: controller,
                    hintText: 'Search',
                    semanticsLabel: 'test_search_input',
                  ),
                ),
                Positioned(
                  right: 24,
                  bottom: 24,
                  child: ElevatedButton(
                    key: const ValueKey<String>('outside_search_button'),
                    onPressed: () => outsideButtonTapCount += 1,
                    child: const Text('Outside action'),
                  ),
                ),
                KubusSearchResultsOverlay(
                  controller: controller,
                  minCharsHint: 'min chars',
                  onResultTap: (result) {
                    tapped = result;
                    controller.dismissOverlay();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Let the initial route transition/overlay settle so widgets can receive
    // pointer events (Navigator uses IgnorePointer during transitions).
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    expect(field, findsOneWidget);

    // Focus the field to ensure the controller has an active anchor link.
    await tester.tap(field);
    await tester.pump();

    // Enter a query to trigger the overlay.
    await tester.enterText(field, 'a');
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(KubusSearchResultRow), findsAtLeastNWidgets(1));

    // Tap a result and ensure callback fires.
    final firstTile = find.byType(KubusSearchResultRow).first;
    await tester.ensureVisible(firstTile);
    await tester.tap(firstTile);
    await tester.pumpAndSettle();

    expect(tapped, isNotNull);

    // Show again and ensure the overlay does not install a full-screen
    // Flutter hit-test blocker above other map chrome.
    await tester.showKeyboard(field);
    await tester.enterText(field, 'ab');
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(KubusSearchResultRow), findsAtLeastNWidgets(1));

    await tester
        .tap(find.byKey(const ValueKey<String>('outside_search_button')));
    await tester.pump();

    expect(outsideButtonTapCount, 1);
  });

  for (final size in const [Size(390, 844), Size(360, 669)]) {
    testWidgets('on a phone the results end above the island $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final themeProvider = ThemeProvider();
      addTearDown(themeProvider.dispose);
      final controller = KubusSearchController(
        config: const KubusSearchConfig(
          scope: KubusSearchScope.home,
          minChars: 1,
          debounceDuration: Duration.zero,
        ),
        searchService: _FakeSearchService(count: 30),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<ThemeProvider>.value(
          value: themeProvider,
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(21, 303, 21, 0),
                    child: KubusGeneralSearch(
                      controller: controller,
                      hintText: 'Search',
                      semanticsLabel: 'test_search_input',
                    ),
                  ),
                  KubusSearchResultsOverlay(
                    controller: controller,
                    minCharsHint: 'min chars',
                    onResultTap: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pumpAndSettle();

      final block =
          find.byKey(const ValueKey<String>('search_results_offset_block'));
      final clear = KubusIslandMetrics.contentClearance(tester.element(block));
      expect(tester.getRect(block).height, greaterThan(144));
      expect(tester.getRect(block).bottom,
          lessThanOrEqualTo(size.height - clear + 0.5));

      final last = find.text('Result 29');
      await tester.scrollUntilVisible(last, 200,
          scrollable:
              find.descendant(of: block, matching: find.byType(Scrollable)));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).bottom, lessThan(size.height - clear));
    });
  }
}

class _FakeSearchService extends SearchService {
  _FakeSearchService({this.count = 0});

  final int count;

  @override
  Future<List<KubusSearchResult>> fetchResults({
    required SearchContextSnapshot snapshot,
    required String query,
    required KubusSearchConfig config,
  }) async {
    return <KubusSearchResult>[
      for (var i = 0; i < count; i++)
        KubusSearchResult(
          label: 'Result $i',
          kind: KubusSearchResultKind.screen,
          id: 'result-$i',
        ),
      if (count == 0) ...const [
        KubusSearchResult(
          label: 'Open Home',
          kind: KubusSearchResultKind.screen,
          id: 'home',
        ),
        KubusSearchResult(
          label: 'Open Map',
          kind: KubusSearchResultKind.screen,
          id: 'map',
        ),
      ],
    ];
  }
}
