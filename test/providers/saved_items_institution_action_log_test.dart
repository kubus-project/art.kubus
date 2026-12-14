import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySavedItemsRepository extends SavedItemsRepository {
  _MemorySavedItemsRepository() : super(api: BackendApiService());

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async => item;

  @override
  Future<void> unsave(SavedItemType type, String id) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('institution save does not wait for activity history persistence',
      () async {
    final pendingLog = Completer<void>();
    var loggerCalled = false;
    final provider = SavedItemsProvider(
      repository: _MemorySavedItemsRepository(),
      institutionSaveLoggerForTesting: () {
        loggerCalled = true;
        return pendingLog.future;
      },
    );
    addTearDown(provider.dispose);

    final save = provider.setInstitutionSaved(
      'synthetic-institution',
      true,
      title: 'Synthetic institution',
    );
    try {
      await expectLater(save.timeout(const Duration(seconds: 1)), completes);
    } finally {
      if (!pendingLog.isCompleted) pendingLog.complete();
      await save;
      await provider.institutionSaveLogForTesting;
    }

    expect(loggerCalled, isTrue);
    expect(provider.isInstitutionSaved('synthetic-institution'), isTrue);
  });
}
