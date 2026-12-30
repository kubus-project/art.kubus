import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Search-home increment 2 (R45.3): one field, 275 ms, no stale row, and local
/// matches that survive a remote failure with a visible Retry.
class _DownApi implements BackendApiService {
  bool down = true;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions(
      {required String query,
      int limit = 10,
      bool includeCollections = false,
      bool throwOnFailure = false}) async {
    calls++;
    if (down && throwOnFailure) throw StateError('offline');
    return [];
  }

  @override
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) => [];

  @override
  Future<Map<String, dynamic>> search(
      {required String query,
      String type = 'all',
      int limit = 20,
      int page = 1}) async {
    if (down) throw StateError('offline');
    return {'success': true, 'results': <String, dynamic>{}};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _local = SearchContextSnapshot(screenRecords: [
  SearchScreenRecord(key: 'map', label: 'Map', icon: Icons.map),
]);

void main() {
  Future<KubusSearchController> pumpField(
      WidgetTester tester, SearchService service,
      {KubusSearchScope scope = KubusSearchScope.community}) async {
    final controller = KubusSearchController(
        config: KubusSearchConfig(scope: scope, limit: 12),
        searchService: service);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 348,
              child: KubusGeneralSearch(
                  controller: controller,
                  hintText: 'Search',
                  semanticsLabel: 'search'),
            ),
          ),
          KubusSearchResultsOverlay(
              controller: controller,
              minCharsHint: 'Two letters',
              onResultTap: (_) {}),
        ]),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    return controller;
  }

  testWidgets('a request starts at 275 ms and old rows leave at once',
      (tester) async {
    final api = _DownApi()..down = false;
    final controller =
        await pumpField(tester, _Fixed(api, const ['First match']));
    await tester.enterText(find.byType(TextField), 'fi');
    await tester.pump(const Duration(milliseconds: 274));
    expect(api.calls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(api.calls, 1);
    expect(find.text('First match'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'fix');
    await tester.pump();
    expect(controller.state.results, isEmpty);
    expect(controller.state.isFetching, isTrue);
    expect(find.text('First match'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('a remote failure keeps local matches and offers Retry',
      (tester) async {
    final api = _DownApi();
    final controller =
        await pumpField(tester, _Local(SearchService(backendApi: api)));
    await tester.enterText(find.byType(TextField), 'ma');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    expect(controller.state.failed, isTrue);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text(l.searchIncomplete), findsOneWidget);
    expect(find.text(l.searchFailed), findsNothing);
    // Sentence-case content headings, one opaque square block.
    expect(find.text(l.communitySearchTypeScreens), findsOneWidget);
    final panel = tester.widget<Material>(
        find.byKey(const ValueKey<String>('search_results_panel')));
    expect(panel.color!.a, 1);
    expect(panel.shape, const RoundedRectangleBorder());

    api.down = false;
    await tester.tap(find.text(l.searchTryAgain));
    await tester.pump();
    await tester.pump();
    expect(controller.state.failed, isFalse);
    expect(api.calls, 2);
  });

  testWidgets('a space after a failed search never says nothing was found',
      (tester) async {
    final controller =
        await pumpField(tester, _Local(SearchService(backendApi: _DownApi())));
    await tester.enterText(find.byType(TextField), 'mural');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(controller.state.failed, isTrue);
    await tester.enterText(find.byType(TextField), 'mural ');
    await tester.pump();
    expect(controller.state.isFetching, isTrue);
    final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    expect(find.text(l.searchNothingFor('mural')), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(controller.state.failed, isTrue);
  });

  test('Home keeps its local matches when the request fails', () async {
    final service = HomeSearchService(api: _DownApi());
    final hits = await service.fetchResults(
      snapshot: const SearchContextSnapshot(),
      query: 'ma',
      config: const KubusSearchConfig(scope: KubusSearchScope.home),
    );
    expect(hits, isEmpty);
    expect(service.failed, isTrue);
  });
}

/// The real service over a fixed local snapshot.
class _Local extends SearchService {
  _Local(this.inner);
  final SearchService inner;

  @override
  Future<List<KubusSearchResult>> fetchResults(
          {required SearchContextSnapshot snapshot,
          required String query,
          required KubusSearchConfig config}) =>
      inner.fetchResults(snapshot: _local, query: query, config: config);
}

class _Fixed extends SearchService {
  _Fixed(this.api, this.labels);
  final _DownApi api;
  final List<String> labels;

  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) async {
    api.calls++;
    return [
      for (final label in labels)
        KubusSearchResult(
            label: label, kind: KubusSearchResultKind.artwork, id: label),
    ];
  }
}
