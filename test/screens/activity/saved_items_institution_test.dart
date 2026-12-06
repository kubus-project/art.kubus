import 'dart:convert';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

class _InstitutionRecordsProvider extends SavedItemsProvider {
  _InstitutionRecordsProvider(Iterable<SavedItemRecord> initialRecords)
      : records = List<SavedItemRecord>.from(initialRecords);

  final List<SavedItemRecord> records;
  bool more = false;
  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  List<SavedItemRecord> get savedInstitutionItems =>
      records.toList(growable: false);

  @override
  int get savedInstitutionsCount => records.length;

  @override
  int get totalSavedCount => records.length;

  @override
  bool hasMore(SavedItemType type) => type == SavedItemType.institution && more;

  @override
  Future<void> loadMore(SavedItemType type) async {
    loadMoreCalls += 1;
    more = false;
    notifyListeners();
  }

  @override
  Future<void> reloadFromDisk() async {
    reloadCalls += 1;
    notifyListeners();
  }

  @override
  Future<void> removeItem(SavedItemType type, String id) async {
    records.removeWhere((record) => record.type == type && record.id == id);
    notifyListeners();
  }
}

SavedItemRecord _institutionRecord({
  required String id,
  String? title,
  String? subtitle,
}) {
  return SavedItemRecord(
    type: SavedItemType.institution,
    id: id,
    savedAt: DateTime(2026, 12, 5),
    title: title,
    subtitle: subtitle,
  );
}

Future<List<String>> _pumpSavedItems(
  WidgetTester tester, {
  required SavedItemsProvider provider,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
}) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: const SavedItemsScreen(),
    size: size,
    locale: locale,
    extraProviders: [
      ChangeNotifierProvider<SavedItemsProvider>.value(value: provider),
    ],
  );
  FlutterError.onError = previous;
  return errors;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('fake.session.token');
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('empty saved institutions use the saved library empty state', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider(const <SavedItemRecord>[]);
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(tester, provider: provider);

    expect(errors, isEmpty);
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(find.text('Saved institutions'), findsNothing);
  });

  testWidgets('institution section heading is grammatical in Slovene', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(id: 'fake-institution-sl', title: 'Synthetic Museum'),
    ]);
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(
      tester,
      provider: provider,
      locale: const Locale('sl'),
    );

    expect(errors, isEmpty);
    expect(find.text('Shranjene institucije'), findsOneWidget);
  });

  testWidgets('saved institution row shows its snapshot and opens detail', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: 'gone-institution',
        title: 'Synthetic Museum',
        subtitle: 'Synthetic Street 1',
      ),
    ]);
    addTearDown(provider.dispose);
    BackendApiService().setHttpClient(
      MockClient(
        (_) async => http.Response(
          jsonEncode(<String, Object>{'success': false}),
          404,
          headers: const {'content-type': 'application/json'},
        ),
      ),
    );

    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);
    expect(find.text('Saved institutions'), findsOneWidget);
    expect(find.text('Synthetic Museum'), findsOneWidget);
    expect(find.text('Synthetic Street 1'), findsOneWidget);
    expect(find.byIcon(Icons.apartment_outlined), findsNWidgets(2));

    await tester.tap(find.text('Synthetic Museum'));
    await tester.pumpAndSettle();

    expect(find.byType(InstitutionDetailScreen), findsOneWidget);
    expect(find.text('Institution not found'), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
  });

  testWidgets('saved institution can be removed from its section', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: 'fake-institution-remove',
        title: 'Synthetic Library',
        subtitle: 'Test address',
      ),
    ]);
    addTearDown(provider.dispose);
    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(provider.records, isEmpty);
    expect(find.text('Saved institutions'), findsNothing);
    expect(find.text('Nothing saved yet'), findsOneWidget);
  });

  testWidgets('pull to refresh reloads the saved institution snapshot', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: 'fake-institution-refresh',
        title: 'Synthetic Museum',
      ),
    ]);
    addTearDown(provider.dispose);
    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);

    await tester.drag(find.byType(ListView).first, const Offset(0, 360));
    await tester.pumpAndSettle();

    expect(provider.reloadCalls, 1);
    expect(find.text('Synthetic Museum'), findsOneWidget);
  });

  testWidgets('institution section shows the next page when requested', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      for (var index = 0; index < 51; index++)
        _institutionRecord(
          id: 'fake-institution-$index',
          title: 'Synthetic Institution $index',
        ),
    ]);
    provider.more = true;
    addTearDown(provider.dispose);
    final errors = await _pumpSavedItems(
      tester,
      provider: provider,
      size: const Size(390, 6000),
    );
    expect(errors, isEmpty);
    expect(find.text('Synthetic Institution 50'), findsNothing);
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(provider.loadMoreCalls, 1);
    expect(find.text('Synthetic Institution 50'), findsOneWidget);
  });
}
