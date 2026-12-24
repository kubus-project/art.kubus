import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter_test/flutter_test.dart';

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
    expect(find.text(l.searchFailed), findsOneWidget);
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
