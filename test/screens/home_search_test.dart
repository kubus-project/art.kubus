import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

class _SearchApi implements BackendApiService {
  int requests = 0;
  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions(
          {required String query,
          int limit = 10,
          bool includeCollections = false,
          bool throwOnFailure = false}) async =>
      [];
  @override
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) => [];
  @override
  Future<Map<String, dynamic>> search(
      {required String query,
      String type = 'all',
      int limit = 20,
      int page = 1}) async {
    requests++;
    return {
      'success': requests != 1,
      'results': {
        'institutions': [
          if (query == 'Cuk') {'name': 'Cukrarna', 'id': 'place-1'},
          {'name': 'No target'},
        ]
      }
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Suggestions are refused (rate limit, 5xx) and full search finds no row.
class _RefusedSuggestions extends _SearchApi {
  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions(
          {required String query,
          int limit = 10,
          bool includeCollections = false,
          bool throwOnFailure = false}) async =>
      throw Exception('Request failed: 429');
  @override
  Future<Map<String, dynamic>> search(
          {required String query,
          String type = 'all',
          int limit = 20,
          int page = 1}) async =>
      {'success': true, 'results': <String, dynamic>{}};
}

/// Suggestions are refused, and full search finds a work and a person.
class _PartlyRefused extends _RefusedSuggestions {
  @override
  Future<Map<String, dynamic>> search(
          {required String query,
          String type = 'all',
          int limit = 20,
          int page = 1}) async =>
      {
        'success': true,
        'results': {
          'artworks': [
            {'id': 'work-1', 'title': 'River wall'}
          ],
        }
      };
}

/// The person answers best, but works stand above people in the list.
class _Ranked extends _SearchApi {
  static const _rows = [
    {'type': 'profile', 'id': 'person-1', 'label': 'River'},
    {'type': 'artwork', 'id': 'work-1', 'label': 'River wall'},
  ];
  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions(
          {required String query,
          int limit = 10,
          bool includeCollections = false,
          bool throwOnFailure = false}) async =>
      _rows;
  @override
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) => _rows;
}

void main() {
  testWidgets('empty search shows no history heading without a history source',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: HomeSearch(
          service: HomeSearchService(api: _SearchApi()),
          select: (_) {},
          close: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    expect(find.text(l10n.searchRecentHeading), findsNothing);
    expect(find.text(l10n.mapSearchMinCharsHint), findsNothing);
  });

  testWidgets('empty search previews local viewing history before typing',
      (tester) async {
    final provider = _LocalHistory();
    String? opened;
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ArtworkProvider>.value(
        value: provider,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: HomeSearch(
              service: HomeSearchService(api: _SearchApi()),
              select: (result) => opened = result.id,
              close: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    expect(find.text(l10n.searchRecentHeading), findsOneWidget);
    expect(find.text('A work seen on this device'), findsOneWidget);
    await tester.tap(find.text('A work seen on this device'));
    expect(opened, 'local-history-work');
  });

  Future<AppLocalizations> searched(WidgetTester tester, _SearchApi api,
      {void Function(String?)? select}) async {
    await tester.pumpWidget(MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
            body: HomeSearch(
                service: HomeSearchService(api: api),
                select: (r) => select?.call(r.id),
                close: () {}))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'river');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(TextField)))!;
  }

  testWidgets('a hit of the fallback does not hide the refused read',
      (tester) async {
    final l = await searched(tester, _PartlyRefused());
    expect(find.text('River wall'), findsOneWidget);
    // Rows stand there, so it does not say that the search did not work.
    expect(find.text(l.searchIncomplete), findsOneWidget);
    expect(find.text(l.searchFailed), findsNothing);
    expect(find.text(l.searchTryAgain), findsOneWidget);
  });

  testWidgets('Enter opens the first row shown', (tester) async {
    String? opened;
    await searched(tester, _Ranked(), select: (id) => opened = id);
    expect(tester.getTopLeft(find.text('River wall')).dy,
        lessThan(tester.getTopLeft(find.text('River').last).dy));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(opened, 'work-1');
  });

  testWidgets('a refused suggestions read is not "nothing found"',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
            body: HomeSearch(
                service: HomeSearchService(api: _RefusedSuggestions()),
                select: (_) {},
                close: () {}))));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
    await tester.enterText(find.byType(TextField), 'river');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text(l.searchNothingFor('river')), findsNothing);
    expect(find.text(l.searchFailed), findsOneWidget);
    expect(find.text(l.searchTryAgain), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    for (final size in [1.0, 2.0]) {
      testWidgets(
          'Home search retry, open, clear and no matches at $width x $size',
          (tester) async {
        tester.view.physicalSize = Size(width, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        String? selected;
        final api = _SearchApi();
        await tester.pumpWidget(MaterialApp(
            locale: const Locale('sl'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
                body: MediaQuery(
                    data: MediaQueryData(
                        size: Size(width, 760),
                        disableAnimations: true,
                        textScaler: TextScaler.linear(size)),
                    child: HomeSearch(
                        service: HomeSearchService(api: api),
                        select: (r) => selected = r.id,
                        close: () {})))));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final decoration = tester.widget<TextField>(field).decoration!;
        expect(decoration.border, InputBorder.none);
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.errorBorder, InputBorder.none);
        final l = AppLocalizations.of(tester.element(field))!;
        Future<void> wait() async {
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
        }

        await tester.enterText(field, 'C');
        await wait();
        expect(api.requests, 0);
        await tester.enterText(field, 'Cuk');
        await tester.pump();
        expect(find.byType(KubusSearchLoading), findsOneWidget);
        // The mark stands at the left edge of the results, not centred.
        expect(tester.getTopLeft(find.byType(InlineLoading)).dx,
            tester.getTopLeft(find.byType(KubusSearchLoading)).dx);
        await wait();
        expect(find.text(l.searchFailed), findsOneWidget);
        await tester.tap(find.text(l.searchTryAgain));
        await wait();
        expect(api.requests, 2);
        expect(find.text('No target'), findsNothing);
        final portrait =
            tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
        expect(portrait.subjectId, 'place-1');
        expect(portrait.isInstitution, isTrue);
        await tester.tap(find.text('Cukrarna'));
        expect(selected, 'place-1');
        await tester.tap(find.byType(HomeSquare).last);
        await tester.pump();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(find.text('Cukrarna'), findsNothing);
        await tester.enterText(field, 'abc');
        await wait();
        expect(find.text(l.searchNothingFor('abc')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _LocalHistory extends ArtworkProvider {
  static final Artwork _work = Artwork(
    id: 'local-history-work',
    title: 'A work seen on this device',
    artist: 'Ana',
    description: '',
    position: LatLng(0, 0),
    rewards: 0,
    createdAt: DateTime.utc(2025),
  );

  @override
  bool get historyLoaded => true;

  @override
  bool get historyUnreadable => false;

  @override
  List<ViewHistoryEntry> get viewHistoryEntries => [
        ViewHistoryEntry(
          artworkId: 'local-history-work',
          viewedAt: DateTime.utc(2025),
        ),
      ];

  @override
  Artwork? getArtworkById(String id) => id == _work.id ? _work : null;

  @override
  Future<void> ensureHistoryLoaded() async {}
}
