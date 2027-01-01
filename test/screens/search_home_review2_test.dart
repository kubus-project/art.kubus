/// Search and Home review 2: findings 2, 3 (Saved), 6, 7 and 10 (Saved).
library;

import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _pump(WidgetTester tester, Widget child,
    {List<ChangeNotifierProvider> providers = const [],
    Brightness brightness = Brightness.light}) async {
  final previous = FlutterError.onError;
  await pumpProductSurface(tester,
      child: child,
      size: const Size(390, 2400),
      brightness: brightness,
      extraProviders: providers);
  FlutterError.onError = previous;
  await _pumps(tester);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 5));
}

class _Gated extends SearchService {
  final asked = <Completer<List<KubusSearchResult>>>[];
  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) {
    asked.add(Completer<List<KubusSearchResult>>());
    return asked.last.future;
  }
}

/// One saved record.
class _Saved extends SavedItemsProvider {
  _Saved(this.type);
  final SavedItemType type;
  List<SavedItemRecord> _of(SavedItemType wanted) => [
        if (type == wanted)
          SavedItemRecord(
              type: type,
              id: 'record-1',
              savedAt: DateTime(2026, 12, 18),
              title: 'Kept title'),
      ];
  @override
  List<SavedItemRecord> get savedArtworkItems => _of(SavedItemType.artwork);
  @override
  int get savedArtworksCount => savedArtworkItems.length;
  @override
  List<SavedItemRecord> get savedCollectionItems =>
      _of(SavedItemType.collection);
  @override
  int get savedCollectionsCount => savedCollectionItems.length;
  @override
  int get totalSavedCount => 1;
  @override
  bool get isInitialized => true;

  // No storage here: a removal simply succeeds.
  @override
  Future<void> removeItem(SavedItemType type, String id) async {}
}

/// The first read is overtaken by a change of account and leaves no trace.
class _Overtaken extends SavedItemsProvider {
  final gate = Completer<void>();
  int calls = 0;
  bool ready = false;
  @override
  bool get isInitialized => ready;
  @override
  Future<void> initialize({bool syncBackend = true}) async {
    calls++;
    if (calls == 1) return gate.future;
    ready = true;
    notifyListeners();
  }
}

class _RefusedChange implements BackendApiService {
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) async =>
      {'id': collectionId, 'name': 'Public collection'};
  @override
  Future<void> addArtworkToCollection(
          {required String collectionId,
          required String artworkId,
          String? notes}) async =>
      throw const BackendApiRequestException(
          statusCode: 404, path: '/api/collections/c/artworks');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// The word is in the destructive colour and can be read on what is behind it.
void _destructiveWord(WidgetTester tester, Finder word) {
  final element = tester.element(word);
  final roles = KubusColorRoles.of(element);
  final colour = DefaultTextStyle.of(element)
      .style
      .merge(tester.widget<Text>(word).style)
      .color!;
  expect(colour, roles.destructive);
  Color? behind;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    final fill = widget is Material
        ? widget.color
        : widget is ColoredBox
            ? widget.color
            : null;
    if (fill == null || fill.a < 1) return true;
    behind = fill;
    return false;
  });
  behind ??= Theme.of(element).scaffoldBackgroundColor;
  expect(_contrast(colour, behind!), greaterThanOrEqualTo(4.5));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
    BackendApiService().setAuthTokenForTesting(null);
  });

  for (final answering in [false, true]) {
    testWidgets(
        'a search dismissed before its answer is asked again '
        '(${answering ? 'while reading' : 'before the read'})', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      })));
      final service = _Gated();
      final controller = KubusSearchController(
          config: const KubusSearchConfig(scope: KubusSearchScope.map),
          searchService: service);
      addTearDown(controller.dispose);
      final link = LayerLink();
      controller.updateFieldFocus(link, true);
      controller.onQueryChanged(context, 'mural');
      if (answering) await tester.pump(const Duration(seconds: 1));
      controller.dismissOverlay();
      controller.updateFieldFocus(link, false);
      final before = service.asked.length;
      controller.updateFieldFocus(link, true);
      await tester.pump(const Duration(seconds: 1));
      expect(controller.state.isOverlayVisible, isTrue);
      expect(controller.state.isFetching, isTrue);
      expect(service.asked.length, before + 1);
      service.asked.last.complete(const []);
      await tester.pump();
      expect(controller.state.isFetching, isFalse);
      // Answered now: coming back does not ask again.
      controller.dismissOverlay();
      controller.updateFieldFocus(link, false);
      controller.updateFieldFocus(link, true);
      await tester.pump(const Duration(seconds: 1));
      expect(service.asked.length, before + 1);
    });
  }

  testWidgets('a private saved collection says it is gone, with no Retry',
      (tester) async {
    BackendApiService().setHttpClient(MockClient((_) async => http.Response(
        '{"success":false}', 403,
        headers: const {'content-type': 'application/json'})));
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));
    await _pump(tester, const SavedItemsScreen(), providers: [
      ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => _Saved(SavedItemType.collection)),
      ChangeNotifierProvider<CollectionsProvider>(
          create: (_) => CollectionsProvider()),
    ]);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _pumps(tester);
    }
    expect(find.text('No longer available.'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    await _close(tester);
  });

  test('a refused change of a live collection does not make it gone', () async {
    final collections = CollectionsProvider(api: _RefusedChange());
    addTearDown(collections.dispose);
    await collections.fetchCollection('c', force: true);
    await expectLater(
        collections.addArtwork(collectionId: 'c', artworkId: 'deleted'),
        throwsA(isA<BackendApiRequestException>()));
    expect(collections.isNotFound('c'), isFalse);
    expect(collections.getCollectionById('c'), isNotNull);
  });

  testWidgets('a first read overtaken by an account change is asked again',
      (tester) async {
    final saved = _Overtaken();
    await _pump(tester, const SavedItemsScreen(), providers: [
      ChangeNotifierProvider<SavedItemsProvider>(create: (_) => saved),
    ]);
    expect(saved.calls, 1);
    saved.gate.complete();
    await _pumps(tester);
    expect(saved.calls, 2);
    expect(find.byType(KubusSearchLoading), findsNothing);
    await _close(tester);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Saved draws destructive words destructive (${brightness.name})',
        (tester) async {
      final l = lookupAppLocalizations(const Locale('en'));
      await _pump(tester, const SavedItemsScreen(),
          brightness: brightness,
          providers: [
            ChangeNotifierProvider<SavedItemsProvider>(
                create: (_) => _Saved(SavedItemType.artwork)),
          ]);
      final clear = find.text(l.savedItemsClearAllDialogAction);
      _destructiveWord(tester, clear);
      await tester.tap(clear);
      await _pumps(tester);
      final confirm =
          find.widgetWithText(FilledButton, l.savedItemsClearAllDialogAction);
      expect(
          tester
              .widget<FilledButton>(confirm)
              .style
              ?.backgroundColor
              ?.resolve(const {}),
          KubusColorRoles.of(tester.element(confirm)).destructive);
      await tester.tap(find.text(l.commonCancel));
      await _pumps(tester);
      // Removing one item asks nothing: it goes at once and Undo brings it
      // back, so no destructive question is left to draw.
      await tester
          .tap(find.byTooltip(l.savedItemsRemoveNamed('Kept title')).first);
      await _pumps(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(l.commonUndo), findsOneWidget);
      await _close(tester);
    });
  }
}
