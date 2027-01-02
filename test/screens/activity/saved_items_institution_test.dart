import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/institution/institution_logo_mark.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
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
  int? reportedInstitutionCount;
  bool failRemove = false;

  /// A library that has been read: only then is "nothing saved" said (R61.1).
  @override
  bool get isInitialized => true;

  @override
  List<SavedItemRecord> get savedInstitutionItems =>
      records.toList(growable: false);

  @override
  int get savedInstitutionsCount => reportedInstitutionCount ?? records.length;

  @override
  int get totalSavedCount => reportedInstitutionCount ?? records.length;

  @override
  bool hasMore(SavedItemType type) => type == SavedItemType.institution && more;

  @override
  Future<bool> loadMore(SavedItemType type) async {
    loadMoreCalls += 1;
    more = false;
    notifyListeners();
    return true;
  }

  @override
  Future<void> reloadFromDisk() async {
    reloadCalls += 1;
    notifyListeners();
  }

  @override
  Future<void> removeItem(SavedItemType type, String id) async {
    if (failRemove) throw StateError('synthetic remove failure');
    records.removeWhere((record) => record.type == type && record.id == id);
    notifyListeners();
  }

  @override
  Future<bool> removeInstitutionItemWithResult(String institutionId) async {
    if (failRemove) throw StateError('synthetic remove failure');
    final wasPresent = records.any((record) => record.id == institutionId);
    records.removeWhere(
      (record) =>
          record.type == SavedItemType.institution &&
          record.id == institutionId,
    );
    notifyListeners();
    return wasPresent;
  }
}

class _Places extends InstitutionProvider {
  _Places(this.places);

  final List<Institution> places;

  @override
  List<Institution> get institutions => places;

  @override
  Future<void> refreshData() async {}
}

class _GatedSavedInstitutionRepository extends SavedItemsRepository {
  _GatedSavedInstitutionRepository() : super(api: BackendApiService());

  final Completer<void> saveStarted = Completer<void>();
  final Completer<SavedItemRecord> saveResult = Completer<SavedItemRecord>();
  int saveCalls = 0;
  int unsaveCalls = 0;

  void releaseSave(SavedItemRecord record) => saveResult.complete(record);

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) {
    saveCalls += 1;
    if (saveCalls == 1) {
      saveStarted.complete();
      return saveResult.future;
    }
    return Future<SavedItemRecord>.value(item);
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    unsaveCalls += 1;
  }
}

class _FailingUnsaveRepository extends SavedItemsRepository {
  _FailingUnsaveRepository(this.record) : super(api: BackendApiService());

  final SavedItemRecord record;

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async => <SavedItemRecord>[
        record,
      ];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async => item;

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    throw StateError('synthetic unsave failure');
  }
}

SavedItemRecord _institutionRecord({
  required String id,
  String? title,
  String? subtitle,
  String? imageUrl,
}) {
  return SavedItemRecord(
    type: SavedItemType.institution,
    id: id,
    savedAt: DateTime(2026, 12, 5),
    title: title,
    subtitle: subtitle,
    imageUrl: imageUrl,
  );
}

Future<List<String>> _pumpSavedItems(
  WidgetTester tester, {
  required SavedItemsProvider provider,
  InstitutionProvider? institutionProvider,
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
      if (institutionProvider != null)
        ChangeNotifierProvider<InstitutionProvider>.value(
          value: institutionProvider,
        ),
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
    expect(find.textContaining('Nothing saved yet.'), findsOneWidget);
    expect(find.text('Institutions'), findsNothing);
  });

  testWidgets('institution section has its own empty state in Slovene', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider(const <SavedItemRecord>[])
      ..reportedInstitutionCount = 1;
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(
      tester,
      provider: provider,
      locale: const Locale('sl'),
    );

    expect(errors, isEmpty);
    expect(find.text('Ni še shranjenih institucij'), findsOneWidget);
    expect(
      find.text('Shrani institucije, da jih pozneje najdeš na enem mestu.'),
      findsOneWidget,
    );
  });

  testWidgets('whole library empty copy uses informal Slovenian wording', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider(const <SavedItemRecord>[]);
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(
      tester,
      provider: provider,
      locale: const Locale('sl'),
    );

    expect(errors, isEmpty);
    // The shared empty state: one sentence and an action addressed with "ti".
    expect(find.textContaining('Nič še ni shranjeno.'), findsOneWidget);
    expect(find.text('Raziskuj zemljevid'), findsOneWidget);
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
    expect(find.text('Institucije'), findsOneWidget);
  });

  testWidgets('saved institution row shows its snapshot and opens detail', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: '00000000-0000-4000-8000-000000000001',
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
    expect(find.text('Institutions'), findsOneWidget);
    expect(find.text('Synthetic Museum'), findsOneWidget);
    expect(find.text('Synthetic Street 1'), findsOneWidget);
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.subjectId, '00000000-0000-4000-8000-000000000001');
    expect(portrait.isInstitution, isTrue);

    await tester.tap(find.text('Synthetic Museum'));
    await tester.pumpAndSettle();

    expect(find.byType(InstitutionDetailScreen), findsOneWidget);
    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    final goneTitle = tester.widget<KubusSquareTitle>(
      find.byType(KubusSquareTitle),
    );
    expect(
      goneTitle.title,
      AppLocalizations.of(tester.element(find.byType(KubusSquareTitle)))!
          .goneTitle,
    );
    expect(find.byType(ErrorWidget), findsNothing);
  });

  testWidgets('saved institution picture is a square without a frame', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: '00000000-0000-4000-8000-000000000003',
        title: 'Synthetic Museum',
        imageUrl: 'https://example.test/museum.png',
      ),
    ]);
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(tester, provider: provider);

    expect(errors, isEmpty);
    final mark = tester.widget<InstitutionLogoMark>(
      find.byType(InstitutionLogoMark),
    );
    expect(mark.plain, isTrue);
    // V1 point 10: every thumbnail is the same square, filled.
    expect(mark.fill, isTrue);
    expect(mark.size, greaterThan(0));
  });

  testWidgets('only a photograph fills the square, a logo stands whole on it', (
    tester,
  ) async {
    const id = '00000000-0000-4000-8000-000000000004';
    for (final photo in [true, false]) {
      final provider = _InstitutionRecordsProvider(
          [_institutionRecord(id: id, title: 'Synthetic Museum')]);
      addTearDown(provider.dispose);
      final places = _Places([
        Institution(
          id: id,
          name: 'Synthetic Museum',
          description: '',
          type: 'museum',
          address: '',
          latitude: 46,
          longitude: 14,
          contactEmail: '',
          website: '',
          logoUrl: 'https://example.test/logo.png',
          coverImageUrl: photo ? 'https://example.test/hall.jpg' : null,
          stats: InstitutionStats(
            totalVisitors: 0,
            activeEvents: 0,
            artworkViews: 0,
            revenue: 0,
            visitorGrowth: 0,
            revenueGrowth: 0,
          ),
          createdAt: DateTime.utc(2026),
        ),
      ]);
      addTearDown(places.dispose);

      await _pumpSavedItems(tester,
          provider: provider, institutionProvider: places);

      final hall = find.byWidgetPredicate((widget) =>
          widget is Image &&
          widget.image is NetworkImage &&
          (widget.image as NetworkImage).url.endsWith('hall.jpg') &&
          widget.fit == BoxFit.cover);
      expect(hall, photo ? findsOneWidget : findsNothing);
      if (!photo) expect(find.byType(InstitutionLogoMark), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('profile-backed institution row opens its profile', (
    tester,
  ) async {
    const profileId = 'fake-profile-wallet';
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: profileId,
        title: 'Synthetic Profile Museum',
        subtitle: 'Synthetic Place',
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
    expect(find.text('Synthetic Profile Museum'), findsOneWidget);
    expect(find.text('Synthetic Place'), findsOneWidget);

    await tester.tap(find.text('Synthetic Profile Museum'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(find.byType(InstitutionDetailScreen), findsNothing);
    expect(find.byType(ErrorWidget), findsNothing);
  });

  testWidgets('missing institution fetch keeps its saved snapshot visible', (
    tester,
  ) async {
    const recordId = '00000000-0000-4000-8000-000000000002';
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: recordId,
        title: 'Synthetic Snapshot Museum',
        subtitle: 'Synthetic Snapshot Street',
      ),
    ]);
    addTearDown(provider.dispose);
    final requestedPaths = <String>[];
    BackendApiService().setHttpClient(
      MockClient((request) async {
        requestedPaths.add(request.url.path);
        return http.Response(
          jsonEncode(<String, Object>{'success': false}),
          500,
          headers: const {'content-type': 'application/json'},
        );
      }),
    );

    final errors = await _pumpSavedItems(tester, provider: provider);

    expect(errors, isEmpty);
    expect(
        requestedPaths.where((path) => path.endsWith(recordId)), hasLength(1));
    expect(find.text('Synthetic Snapshot Museum'), findsOneWidget);
    expect(find.text('Synthetic Snapshot Street'), findsOneWidget);
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.subjectId, recordId);
    expect(portrait.isInstitution, isTrue);
  });

  testWidgets('institution row uses the singular fallback subtitle', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(
        id: 'fake-institution-no-place',
        title: 'Synthetic Hall',
      ),
    ]);
    addTearDown(provider.dispose);

    final errors = await _pumpSavedItems(tester, provider: provider);

    expect(errors, isEmpty);
    expect(find.text('Institution'), findsOneWidget);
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

    await tester.tap(find.byTooltip('Remove Synthetic Library from Saved'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(provider.records, isEmpty);
    expect(find.text('Removed from saved items'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Institutions'), findsNothing);
    expect(find.textContaining('Nothing saved yet.'), findsOneWidget);
  });

  testWidgets('failed institution removal shows error and keeps the row', (
    tester,
  ) async {
    final record = _institutionRecord(
      id: 'fake-institution-remove-failure',
      title: 'Synthetic Reading Room',
      subtitle: 'Synthetic Street',
    );
    final provider = SavedItemsProvider(
      repository: _FailingUnsaveRepository(record),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);
    await tester
        .tap(find.byTooltip('Remove Synthetic Reading Room from Saved'));
    await tester.pumpAndSettle();

    expect(find.text('Synthetic Reading Room'), findsOneWidget);
    expect(
        find.text('Something went wrong. Please try again.'), findsOneWidget);
  });

  testWidgets('a later save replaces a queued remove without a removed message',
      (
    tester,
  ) async {
    const id = 'fake-institution-queued-toggle';
    final repository = _GatedSavedInstitutionRepository();
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);
    final record = _institutionRecord(id: id, title: 'Synthetic Atrium');
    // The app reads the library at startup, before anything can be saved.
    await provider.initialize(syncBackend: false);

    final firstSave =
        provider.setInstitutionSaved(id, true, title: record.title);
    await repository.saveStarted.future;
    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);

    await tester.tap(find.byTooltip('Remove Synthetic Atrium from Saved'));
    await tester.pumpAndSettle();
    final lastSave =
        provider.setInstitutionSaved(id, true, title: record.title);
    repository.releaseSave(record);

    await firstSave;
    await lastSave;
    await tester.pumpAndSettle();

    expect(provider.isInstitutionSaved(id), isTrue);
    expect(repository.saveCalls, 1);
    expect(find.text('Removed from saved items'), findsNothing);
  });

  testWidgets('a remove queued behind save shows one message after it succeeds',
      (
    tester,
  ) async {
    const id = 'fake-institution-save-then-remove-ui';
    final repository = _GatedSavedInstitutionRepository();
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);
    final record = _institutionRecord(id: id, title: 'Synthetic Museum');
    await provider.initialize(syncBackend: false);

    final firstSave =
        provider.setInstitutionSaved(id, true, title: record.title);
    await repository.saveStarted.future;
    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);

    await tester.tap(find.byTooltip('Remove Synthetic Museum from Saved'));
    await tester.pumpAndSettle();
    repository.releaseSave(record);

    await firstSave;
    await tester.pumpAndSettle();

    expect(provider.isInstitutionSaved(id), isFalse);
    expect(repository.saveCalls, 1);
    expect(repository.unsaveCalls, 1);
    expect(find.text('Removed from saved items'), findsOneWidget);
  });

  testWidgets('clear-all dialog copy says items can be saved again later', (
    tester,
  ) async {
    final provider = _InstitutionRecordsProvider([
      _institutionRecord(id: 'fake-institution-clear', title: 'Synthetic Hall'),
    ]);
    addTearDown(provider.dispose);
    final errors = await _pumpSavedItems(tester, provider: provider);
    expect(errors, isEmpty);

    unawaited(showSavedItemsClearAllDialog(
      tester.element(find.byType(SavedItemsScreen)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('You can save these items again later.'), findsOneWidget);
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

    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, 360));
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

    await tester.ensureVisible(find.text('Load more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(provider.loadMoreCalls, 1);
    expect(find.text('Synthetic Institution 50'), findsOneWidget);
  });
}
