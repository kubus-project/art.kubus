import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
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
    AccountIdentity.resetForTesting();
  });

  tearDown(AccountIdentity.resetForTesting);

  test('institution save does not wait for activity history persistence',
      () async {
    final pendingLog = Completer<void>();
    var loggerCalled = false;
    final provider = SavedItemsProvider(
      repository: _MemorySavedItemsRepository(),
      institutionSaveLoggerForTesting: (_) {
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

  test('an identity switch drops queued institution history and frees the tail',
      () async {
    final firstLogGate = Completer<void>();
    final firstLogStarted = Completer<void>();
    final accountBLogStarted = Completer<void>();
    final loggerAccounts = <String>[];
    var loggerCalls = 0;
    final provider = SavedItemsProvider(
      repository: _MemorySavedItemsRepository(),
      institutionSaveLoggerForTesting: (scope) {
        loggerCalls++;
        loggerAccounts.add(scope.account);
        if (loggerCalls == 1) {
          firstLogStarted.complete();
          return firstLogGate.future;
        }
        if (scope.account == 'account-B' && !accountBLogStarted.isCompleted) {
          accountBLogStarted.complete();
        }
        return Future<void>.value();
      },
    );
    addTearDown(provider.dispose);

    AccountIdentity.setAccountKey('account-A');
    AccountIdentity.notifyListenersChanged();
    await provider.setInstitutionSaved('institution-A1', true);
    await firstLogStarted.future;
    await provider.setInstitutionSaved('institution-A2', true);
    final staleTail = provider.institutionSaveLogForTesting;

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await provider.setInstitutionSaved('institution-B1', true);
    final currentTail = provider.institutionSaveLogForTesting;
    await Future<void>.delayed(Duration.zero);
    final accountBStartedBeforeAccountAReleased =
        accountBLogStarted.isCompleted;

    firstLogGate.complete();
    await Future.wait(<Future<void>>[staleTail, currentTail]);

    expect(accountBStartedBeforeAccountAReleased, isTrue,
        reason: 'the new account must not wait behind the stale tail');
    expect(loggerAccounts, ['account-A', 'account-B'],
        reason: 'the queued A2 history entry must be discarded');
  });
}
