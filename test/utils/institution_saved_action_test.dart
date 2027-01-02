import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/utils/institution_saved_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySavedItemsRepository extends SavedItemsRepository {
  _MemorySavedItemsRepository() : super(api: BackendApiService());

  int saveCalls = 0;
  int unsaveCalls = 0;
  bool failSave = false;
  Completer<void>? saveGate;
  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> saveReturned = Completer<void>();

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saveCalls += 1;
    final gate = saveGate;
    if (gate != null) {
      if (!saveStarted.isCompleted) saveStarted.complete();
      await gate.future;
      if (!saveReturned.isCompleted) saveReturned.complete();
    }
    if (failSave) throw StateError('synthetic save failure');
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    unsaveCalls += 1;
  }
}

Widget _app({required SavedItemsProvider savedItems}) {
  return ChangeNotifierProvider<SavedItemsProvider>.value(
    value: savedItems,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => _results.add(
              await toggleInstitutionSavedWithAuth(
                context,
                institutionId: 'fake-institution-1',
                title: 'Synthetic Museum',
                subtitle: 'Synthetic Street 1',
                returnRoute: '/en/institutions/fake-institution-1',
                sourceScreen: 'institution_detail',
              ),
            ),
            child: const Text('save'),
          ),
        ),
      ),
    ),
  );
}

final List<bool> _results = <bool>[];

/// The shared save action for a venue, as the map's venue card calls it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _results.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('fake.session.token');
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  testWidgets('saves without a Web3 provider, and a second call removes',
      (tester) async {
    final repository = _MemorySavedItemsRepository();
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(repository.saveCalls, 1);
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isTrue);

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);
    expect(repository.saveCalls, 1);
    expect(repository.unsaveCalls, 1);
    expect(_results, <bool>[true, true]);
  });

  testWidgets('a save failure rolls back and shows the shared error', (
    tester,
  ) async {
    final repository = _MemorySavedItemsRepository()..failSave = true;
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(_results, <bool>[false]);
  });

  testWidgets('an account change quietly cancels the save', (tester) async {
    AccountIdentity.setAccountKey('account-A');
    final repository = _MemorySavedItemsRepository()
      ..saveGate = Completer<void>();
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));

    await tester.tap(find.text('save'));
    await repository.saveStarted.future;
    await tester.pump();

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(_results, <bool>[false],
        reason: 'cancellation must answer before HTTP returns');
    expect(find.byType(SnackBar), findsNothing);
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);

    repository.saveGate!.complete();
    await repository.saveReturned.future;
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);
  });
}
