import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/services/telemetry/telemetry_event.dart';
import 'package:art_kubus/services/telemetry/telemetry_event_queue.dart';
import 'package:art_kubus/services/telemetry/telemetry_sender.dart';
import 'package:art_kubus/services/telemetry/telemetry_service.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FakeSavedItemsRepository extends SavedItemsRepository {
  _FakeSavedItemsRepository({
    List<SavedItemRecord> cachedItems = const <SavedItemRecord>[],
    List<SavedItemRecord> backendItems = const <SavedItemRecord>[],
    Map<String, bool> statusMap = const <String, bool>{},
    List<SavedItemRecord> pendingSaves = const <SavedItemRecord>[],
    Set<String> pendingDeleteKeys = const <String>{},
    bool hasBackendSession = true,
  })  : _cachedItems = List<SavedItemRecord>.from(cachedItems),
        _backendItems = List<SavedItemRecord>.from(backendItems),
        _statusMap = Map<String, bool>.from(statusMap),
        _pendingSaves = List<SavedItemRecord>.from(pendingSaves),
        _pendingDeleteKeys = Set<String>.from(pendingDeleteKeys),
        _hasBackendSession = hasBackendSession,
        super(api: BackendApiService());

  List<SavedItemRecord> _cachedItems;
  List<SavedItemRecord> _backendItems;
  Map<String, bool> _statusMap;
  final List<SavedItemRecord> _pendingSaves;
  final Set<String> _pendingDeleteKeys;
  final bool _hasBackendSession;
  bool clearCachedStateCalled = false;
  int batchStatusCalls = 0;

  set backendItems(List<SavedItemRecord> value) {
    _backendItems = List<SavedItemRecord>.from(value);
  }

  set statusMap(Map<String, bool> value) {
    _statusMap = Map<String, bool>.from(value);
  }

  @override
  Future<bool> hasBackendSession() async => _hasBackendSession;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      List<SavedItemRecord>.from(_cachedItems);

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {
    _cachedItems = List<SavedItemRecord>.from(items);
  }

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    _pendingDeleteKeys.remove('${item.type.storageKey}:${item.id}');
    _backendItems.removeWhere(
      (existing) => existing.type == item.type && existing.id == item.id,
    );
    _backendItems.add(item);
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    _backendItems.removeWhere(
      (existing) => existing.type == type && existing.id == id,
    );
  }

  @override
  Future<SavedItemsPage> loadBackendItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) async {
    final items = _backendItems
        .where((item) => type == null || item.type == type)
        .toList(growable: false);
    return SavedItemsPage(items: items);
  }

  @override
  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async {
    batchStatusCalls += 1;
    return {
      for (final item in items)
        '${item.type.storageKey}:${item.id}':
            _statusMap['${item.type.storageKey}:${item.id}'] ?? false,
    };
  }

  @override
  Future<void> migrateLegacyItems(List<SavedItemRecord> items) async {}

  @override
  Future<void> replayPendingMutations() async {}

  @override
  Future<List<SavedItemRecord>> loadPendingSaves() async =>
      List<SavedItemRecord>.from(_pendingSaves);

  @override
  Future<Set<String>> loadPendingDeleteKeys() async =>
      Set<String>.from(_pendingDeleteKeys);

  @override
  Future<void> clearCachedState() async {
    clearCachedStateCalled = true;
    _cachedItems = const <SavedItemRecord>[];
  }
}

class _GatedSavedItemsRepository extends _FakeSavedItemsRepository {
  _GatedSavedItemsRepository({required super.cachedItems});

  final Completer<void> backendPageRequested = Completer<void>();
  final Completer<SavedItemsPage> backendPage = Completer<SavedItemsPage>();
  bool _holdFirstPage = true;
  int backendPageCalls = 0;

  void releaseBackendPage(SavedItemsPage page) => backendPage.complete(page);

  @override
  Future<SavedItemsPage> loadBackendItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) {
    backendPageCalls++;
    if (_holdFirstPage) {
      _holdFirstPage = false;
      backendPageRequested.complete();
      return backendPage.future;
    }
    return super.loadBackendItems(type: type, limit: limit, cursor: cursor);
  }
}

class _GatedSessionSavedItemsRepository extends _FakeSavedItemsRepository {
  final Completer<void> sessionLookupRequested = Completer<void>();
  final Completer<bool> sessionLookup = Completer<bool>();

  void releaseSession(bool hasSession) => sessionLookup.complete(hasSession);

  @override
  Future<bool> hasBackendSession() {
    if (!sessionLookupRequested.isCompleted) {
      sessionLookupRequested.complete();
    }
    return sessionLookup.future;
  }
}

class _GatedSavedMutationRepository extends _FakeSavedItemsRepository {
  _GatedSavedMutationRepository() : super();

  final Completer<void> saveStarted = Completer<void>();
  final Completer<SavedItemRecord> saveResult = Completer<SavedItemRecord>();
  int saveCalls = 0;

  void releaseSave(SavedItemRecord item) => saveResult.complete(item);

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) {
    saveCalls += 1;
    if (!saveStarted.isCompleted) saveStarted.complete();
    return saveResult.future;
  }
}

class _FailingSavedMutationRepository extends _FakeSavedItemsRepository {
  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    throw StateError('synthetic save failure');
  }
}

class _ControlledInstitutionMutationRepository
    extends _FakeSavedItemsRepository {
  _ControlledInstitutionMutationRepository({
    super.cachedItems = const <SavedItemRecord>[],
    this.holdFirstSave = false,
    this.holdFirstUnsave = false,
  });

  final bool holdFirstSave;
  final bool holdFirstUnsave;
  final Completer<void> saveStarted = Completer<void>();
  final Completer<SavedItemRecord> saveResult = Completer<SavedItemRecord>();
  final Completer<void> saveReturned = Completer<void>();
  final Completer<void> unsaveStarted = Completer<void>();
  final Completer<void> unsaveResult = Completer<void>();
  int saveCalls = 0;
  int unsaveCalls = 0;

  void releaseSave(SavedItemRecord item) => saveResult.complete(item);

  void failSave(Object error) => saveResult.completeError(error);

  void releaseUnsave() => unsaveResult.complete();

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saveCalls += 1;
    if (holdFirstSave && saveCalls == 1) {
      saveStarted.complete();
      final saved = await saveResult.future;
      if (!saveReturned.isCompleted) saveReturned.complete();
      return saved;
    }
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) {
    unsaveCalls += 1;
    if (holdFirstUnsave && unsaveCalls == 1) {
      unsaveStarted.complete();
      return unsaveResult.future;
    }
    return Future<void>.value();
  }
}

class _FailingInstitutionUnsaveRepository extends _FakeSavedItemsRepository {
  _FailingInstitutionUnsaveRepository({
    required super.cachedItems,
  });

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    throw StateError('synthetic unsave failure');
  }
}

class _PendingLegacyPreferenceStore extends InMemorySharedPreferencesStore {
  _PendingLegacyPreferenceStore() : super.empty();

  final Completer<String> legacyWriteStarted = Completer<String>();
  final Completer<void> releaseLegacyWrite = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (valueType == 'StringList' && !legacyWriteStarted.isCompleted) {
      legacyWriteStarted.complete(key);
      await releaseLegacyWrite.future;
    }
    return super.setValue(valueType, key, value);
  }
}

Future<void> _expectLegacyMutationCancelled({
  required bool isSave,
  required bool resetIdentity,
}) async {
  if (resetIdentity) AccountIdentity.setAccountKey('account-A');
  final store = _PendingLegacyPreferenceStore();
  SharedPreferencesStorePlatform.instance = store;
  final provider = SavedItemsProvider(
    repository: _FakeSavedItemsRepository(),
  );
  var disposed = false;
  addTearDown(() {
    if (!disposed) provider.dispose();
  });
  await provider.initialize(syncBackend: false);

  var notifications = 0;
  provider.addListener(() => notifications++);
  const savedId = 'legacy-write-pending-item';
  final operation = isSave
      ? provider.setArtworkSaved(savedId, true)
      : provider.setArtworkSaved('legacy-write-pending-missing-item', false);

  final legacyKey = await store.legacyWriteStarted.future;
  expect(legacyKey, 'flutter.saved_artwork_ids');
  if (resetIdentity) {
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
  } else {
    provider.dispose();
    disposed = true;
  }
  final notificationsAfterTransition = notifications;

  store.releaseLegacyWrite.complete();
  await expectLater(
    operation,
    throwsA(isA<SavedItemsOperationCancelled>()),
  );
  if (resetIdentity) await provider.identityCleanupForTesting;

  expect(notifications, notificationsAfterTransition);
  expect(
    provider.isArtworkSaved(savedId),
    !resetIdentity && isSave ? isTrue : isFalse,
  );
  if (!disposed) {
    provider.dispose();
    disposed = true;
  }
}

class _NoopTelemetrySender implements TelemetrySender {
  @override
  Future<TelemetrySendResult> sendBatch(List<AppTelemetryEvent> events) async =>
      TelemetrySendResult.ok();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(AccountIdentity.resetForTesting);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('saved items provider has all 9 types with getters', () async {
    final provider = SavedItemsProvider();

    // Verify all 9 types have getters
    expect(provider.savedArtworkIds, isA<Set<String>>());
    expect(provider.savedEventIds, isA<Set<String>>());
    expect(provider.savedCollectionIds, isA<Set<String>>());
    expect(provider.savedExhibitionIds, isA<Set<String>>());
    expect(provider.savedPostIds, isA<Set<String>>());
    expect(provider.savedArtistItems, isA<List<SavedItemRecord>>());
    expect(provider.savedInstitutionItems, isA<List<SavedItemRecord>>());
    expect(provider.savedGroupItems, isA<List<SavedItemRecord>>());
    expect(provider.savedMarkerItems, isA<List<SavedItemRecord>>());
  });

  test('saved items provider has count getters for all types', () async {
    final provider = SavedItemsProvider();

    expect(provider.savedArtworksCount, equals(0));
    expect(provider.savedEventsCount, equals(0));
    expect(provider.savedCollectionsCount, equals(0));
    expect(provider.savedExhibitionsCount, equals(0));
    expect(provider.savedPostsCount, equals(0));
    expect(provider.savedArtistsCount, equals(0));
    expect(provider.savedInstitutionsCount, equals(0));
    expect(provider.savedGroupsCount, equals(0));
    expect(provider.savedMarkersCount, equals(0));
  });

  test('artist saved state can be toggled', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(),
    );

    // Verify initial state
    expect(provider.isArtistSaved('artist-1'), isFalse);

    // Toggle on
    await provider.setArtistSaved('artist-1', true);
    expect(provider.isArtistSaved('artist-1'), isTrue);
    expect(provider.savedArtistsCount, equals(1));

    // Toggle off
    await provider.setArtistSaved('artist-1', false);
    expect(provider.isArtistSaved('artist-1'), isFalse);
    expect(provider.savedArtistsCount, equals(0));
  });

  test('institution saved state can be toggled', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(),
    );

    expect(provider.isInstitutionSaved('institution-1'), isFalse);

    await provider.setInstitutionSaved('institution-1', true);
    expect(provider.isInstitutionSaved('institution-1'), isTrue);
    expect(provider.savedInstitutionsCount, equals(1));

    await provider.setInstitutionSaved('institution-1', false);
    expect(provider.isInstitutionSaved('institution-1'), isFalse);
    expect(provider.savedInstitutionsCount, equals(0));
  });

  test(
    'institution saved state is restored from the repository after restart',
    () async {
      final repository = _FakeSavedItemsRepository();
      final firstSession = SavedItemsProvider(repository: repository);
      await firstSession.setInstitutionSaved(
        'fake-institution-restart',
        true,
        title: 'Synthetic Museum',
        subtitle: 'Synthetic Street 1',
      );
      firstSession.dispose();

      final restartedSession = SavedItemsProvider(repository: repository);
      addTearDown(restartedSession.dispose);
      await restartedSession.initialize(syncBackend: false);

      expect(
        restartedSession.isInstitutionSaved('fake-institution-restart'),
        isTrue,
      );
      expect(
        restartedSession.savedInstitutionItems.single.title,
        'Synthetic Museum',
      );
    },
  );

  test('confirmed pending institution save is applied idempotently', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(),
    );
    addTearDown(provider.dispose);
    final intent = PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.institution,
      targetId: 'fake-institution-replay',
      targetLabel: 'Synthetic Museum',
      returnRoute: '/en/institutions/fake-institution-replay',
      sourceScreen: 'institution_detail',
    )!;
    const executor = PendingActionExecutor();

    final first = await executor.execute(
      intent: intent,
      artworkProvider: ArtworkProvider(),
      savedItemsProvider: provider,
    );
    final second = await executor.execute(
      intent: intent,
      artworkProvider: ArtworkProvider(),
      savedItemsProvider: provider,
    );

    expect(first.outcome, PendingActionOutcome.completed);
    expect(second.outcome, PendingActionOutcome.completed);
    expect(provider.isInstitutionSaved('fake-institution-replay'), isTrue);
    expect(provider.savedInstitutionItems, hasLength(1));
    expect(provider.savedInstitutionItems.single.title, 'Synthetic Museum');
  });

  test(
    'institution save continuation restores title, place, and picture after restart',
    () async {
      final repository = _FakeSavedItemsRepository();
      final firstSession = SavedItemsProvider(repository: repository);
      final intent = PendingActionIntent.fromJson(<String, Object?>{
        'action_type': 'save',
        'target_type': 'institution',
        'target_id': 'fake-institution-continuation',
        'target_label': 'Synthetic Museum',
        'target_subtitle': 'Synthetic Street 1',
        'target_image_url': 'https://fake.invalid/synthetic-museum.png',
        'return_route': '/en/institutions/fake-institution-continuation',
        'source_screen': 'map_marker',
        'created_at': '2026-12-06T12:00:00Z',
      })!;

      final result = await const PendingActionExecutor().execute(
        intent: intent,
        artworkProvider: ArtworkProvider(),
        savedItemsProvider: firstSession,
      );
      firstSession.dispose();

      final restartedSession = SavedItemsProvider(repository: repository);
      addTearDown(restartedSession.dispose);
      await restartedSession.initialize(syncBackend: false);

      expect(result.outcome, PendingActionOutcome.completed);
      expect(restartedSession.savedInstitutionItems.single.title,
          'Synthetic Museum');
      expect(
        restartedSession.savedInstitutionItems.single.subtitle,
        'Synthetic Street 1',
      );
      expect(
        restartedSession.savedInstitutionItems.single.imageUrl,
        'https://fake.invalid/synthetic-museum.png',
      );
    },
  );

  test(
    'concurrent institution saves coalesce and record the typed activity',
    () async {
      AccountIdentity.setAccountKey('synthetic-save-owner');
      final repository = _GatedSavedMutationRepository();
      final provider = SavedItemsProvider(repository: repository);
      addTearDown(provider.dispose);
      final record = SavedItemRecord(
        type: SavedItemType.institution,
        id: 'fake-institution-1',
        savedAt: DateTime(2026, 12, 6),
        title: 'Synthetic Museum',
        subtitle: 'Synthetic Street 1',
      );

      final first = provider.setInstitutionSaved(
        record.id,
        true,
        title: record.title,
        subtitle: record.subtitle,
      );
      await repository.saveStarted.future;
      final second = provider.setInstitutionSaved(
        record.id,
        true,
        title: record.title,
        subtitle: record.subtitle,
      );
      repository.releaseSave(record);
      await Future.wait<void>([first, second]);
      await provider.institutionSaveLogForTesting;

      expect(repository.saveCalls, 1);
      expect(provider.isInstitutionSaved(record.id), isTrue);
      final actions = await UserActionService()
          .getRecentActions(accountId: 'synthetic-save-owner');
      expect(actions, hasLength(1));
      expect(actions.single['type'], 'save');
      expect(
        (actions.single['metadata'] as Map<String, dynamic>)['targetType'],
        'institution',
      );
    },
  );

  test('an opposite remove follows an in-flight institution save', () async {
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);
    const id = 'fake-institution-save-then-remove';
    final record = SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 6),
      title: 'Synthetic Museum',
    );

    final save = provider.setInstitutionSaved(id, true, title: record.title);
    await repository.saveStarted.future;
    final remove = provider.removeItem(SavedItemType.institution, id);
    repository.releaseSave(record);

    await save;
    await remove;

    expect(provider.isInstitutionSaved(id), isFalse);
    expect(repository.saveCalls, 1);
    expect(repository.unsaveCalls, 1);
  });

  test(
      'account reset cancels active and queued institution waiters immediately',
      () async {
    const id = 'fake-institution-account-switch';
    final recordA = SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 14),
      title: 'Synthetic account A museum',
    );
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    AccountIdentity.setAccountKey('account-A');
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);

    final saveA = provider.toggleInstitutionSaved(id, title: recordA.title);
    await repository.saveStarted.future;
    final queuedA = provider.setInstitutionSaved(id, false);
    final activeSettlement = Completer<Object>();
    final queuedSettlement = Completer<Object>();
    saveA.then<void>(
      (_) => activeSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => activeSettlement.complete(error),
    );
    queuedA.then<void>(
      (_) => queuedSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => queuedSettlement.complete(error),
    );

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await Future<void>.delayed(Duration.zero);

    expect(activeSettlement.isCompleted, isTrue,
        reason: 'the active account-A caller must settle before HTTP release');
    expect(queuedSettlement.isCompleted, isTrue,
        reason: 'the queued account-A caller must settle before HTTP release');
    expect(await activeSettlement.future, isA<SavedItemsOperationCancelled>());
    expect(await queuedSettlement.future, isA<SavedItemsOperationCancelled>());
    final notificationsAtReset = <int>[];
    provider.addListener(() => notificationsAtReset.add(1));

    repository.releaseSave(recordA);
    await repository.saveReturned.future;
    await provider.identityCleanupForTesting;
    await Future<void>.delayed(Duration.zero);

    expect(provider.isInstitutionSaved(id), isFalse);
    expect(provider.totalSavedCount, 0);
    expect(repository.saveCalls, 1);
    expect(notificationsAtReset, isEmpty,
        reason: 'the detached old-account save must not notify after reset');
    await provider.institutionSaveLogForTesting;
    expect(await UserActionService().getRecentActions(), isEmpty);
  });

  test('pending institution action stays retryable after account cancellation',
      () async {
    await OptionalAnalyticsConsent.instance.resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"fixture"}',
    });
    final telemetryQueue = InMemoryTelemetryEventQueue();
    final telemetry = TelemetryService.createForTest(
      queue: telemetryQueue,
      sender: _NoopTelemetrySender(),
    );
    await telemetry.ensureInitialized();
    addTearDown(telemetry.dispose);

    const id = 'fake-institution-pending-cancel';
    const title = 'Synthetic pending-action museum';
    final intent = PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.institution,
      targetId: id,
      targetLabel: title,
      returnRoute: '/institutions/$id',
      sourceScreen: 'institution_detail',
    )!;
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    AccountIdentity.setAccountKey('account-A');
    final savedItems = SavedItemsProvider(repository: repository);
    final pendingActions = PendingActionProvider(telemetry: telemetry);
    addTearDown(savedItems.dispose);
    addTearDown(pendingActions.dispose);

    await pendingActions.capture(intent);
    await pendingActions.restore();
    final confirmation = pendingActions.confirm(
      artworkProvider: ArtworkProvider(),
      savedItemsProvider: savedItems,
    );
    await repository.saveStarted.future;
    final queuedSave = savedItems.setInstitutionSaved(id, false);
    final confirmationSettlement = Completer<Object>();
    final queuedSettlement = Completer<Object>();
    confirmation.then<void>(
      confirmationSettlement.complete,
      onError: (Object error, StackTrace _) =>
          confirmationSettlement.complete(error),
    );
    queuedSave.then<void>(
      (_) => queuedSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => queuedSettlement.complete(error),
    );

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await Future<void>.delayed(Duration.zero);

    expect(confirmationSettlement.isCompleted, isTrue,
        reason: 'confirmation must cancel before the held save is released');
    expect(queuedSettlement.isCompleted, isTrue,
        reason: 'the queued save must cancel before the held save is released');
    final confirmationResult = await confirmationSettlement.future;
    expect(confirmationResult, isA<PendingActionExecutionResult>());
    expect((confirmationResult as PendingActionExecutionResult).outcome,
        PendingActionOutcome.cancelled);
    expect(await queuedSettlement.future, isA<SavedItemsOperationCancelled>());
    expect(pendingActions.isExecuting, isFalse);
    expect(pendingActions.settledRevision, 0);
    expect(pendingActions.lastSettled, isNull);
    expect(pendingActions.pending?.identityKey, intent.identityKey);
    expect(await const PendingActionService().isCompleted(intent), isFalse);

    await pumpEventQueue();
    final eventsBeforeRelease = await telemetryQueue.peekBatch(200);
    expect(eventsBeforeRelease.map((event) => event.eventType),
        isNot(contains('pending_action_completed')));
    expect(eventsBeforeRelease.map((event) => event.eventType),
        isNot(contains('pending_action_failed')));
    expect(eventsBeforeRelease.map((event) => event.eventType),
        isNot(contains('first_save_completed')));
    final savedAtCancellation = savedItems.savedInstitutionItems;
    final pendingAtCancellation = pendingActions.pending?.identityKey;
    var savedNotificationsAfterCancellation = 0;
    var pendingNotificationsAfterCancellation = 0;
    savedItems.addListener(() => savedNotificationsAfterCancellation++);
    pendingActions.addListener(() => pendingNotificationsAfterCancellation++);

    repository.releaseSave(SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 14),
      title: title,
    ));
    await repository.saveReturned.future;
    await Future<void>.delayed(Duration.zero);
    await pumpEventQueue();

    expect(savedItems.savedInstitutionItems, equals(savedAtCancellation));
    expect(savedItems.isInstitutionSaved(id), isFalse);
    expect(pendingActions.pending?.identityKey, pendingAtCancellation);
    expect(pendingActions.settledRevision, 0);
    expect(savedNotificationsAfterCancellation, 0);
    expect(pendingNotificationsAfterCancellation, 0);
    expect(await const PendingActionService().isCompleted(intent), isFalse);
    final eventsAfterRelease = await telemetryQueue.peekBatch(200);
    expect(
      eventsAfterRelease.map((event) => event.eventType).toList(),
      eventsBeforeRelease.map((event) => event.eventType).toList(),
    );
    expect(eventsAfterRelease.map((event) => event.eventType),
        isNot(contains('pending_action_completed')));
    expect(eventsAfterRelease.map((event) => event.eventType),
        isNot(contains('pending_action_failed')));
    expect(eventsAfterRelease.map((event) => event.eventType),
        isNot(contains('first_save_completed')));
  });

  test('a new account tap uses a fresh queue after account reset', () async {
    const id = 'fake-institution-account-switch-fresh';
    final recordA = SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 14),
      title: 'Synthetic account A museum',
    );
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    AccountIdentity.setAccountKey('account-A');
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);

    final saveA = provider.toggleInstitutionSaved(id, title: recordA.title);
    await repository.saveStarted.future;
    final queuedA = provider.setInstitutionSaved(id, false);
    final activeSettlement = Completer<Object>();
    final queuedSettlement = Completer<Object>();
    saveA.then<void>(
      (_) => activeSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => activeSettlement.complete(error),
    );
    queuedA.then<void>(
      (_) => queuedSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => queuedSettlement.complete(error),
    );
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    await Future<void>.delayed(Duration.zero);
    expect(activeSettlement.isCompleted, isTrue,
        reason: 'the active account-A caller must settle before HTTP release');
    expect(queuedSettlement.isCompleted, isTrue,
        reason: 'the queued account-A caller must settle before HTTP release');
    expect(await activeSettlement.future, isA<SavedItemsOperationCancelled>());
    expect(await queuedSettlement.future, isA<SavedItemsOperationCancelled>());

    final saveB = provider.toggleInstitutionSaved(
      id,
      title: 'Synthetic account B museum',
    );
    repository.releaseSave(recordA);
    await saveB;

    expect(repository.saveCalls, 2);
    expect(provider.isInstitutionSaved(id), isTrue);
  });

  test('disposal cancels saved-item queue waiters and prevents late writes',
      () async {
    const id = 'fake-institution-dispose';
    final record = SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 14),
      title: 'Synthetic disposal museum',
    );
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    final provider = SavedItemsProvider(repository: repository);
    final active = provider.setInstitutionSaved(id, true, title: record.title);
    await repository.saveStarted.future;
    final queued = provider.setInstitutionSaved(id, false);
    final activeSettlement = Completer<Object>();
    final queuedSettlement = Completer<Object>();
    active.then<void>(
      (_) => activeSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => activeSettlement.complete(error),
    );
    queued.then<void>(
      (_) => queuedSettlement.complete('completed'),
      onError: (Object error, StackTrace _) => queuedSettlement.complete(error),
    );
    var notifications = 0;
    provider.addListener(() => notifications++);
    provider.dispose();
    final notificationsAtDispose = notifications;
    final savedAtDispose = provider.savedInstitutionItems;
    await Future<void>.delayed(Duration.zero);

    expect(activeSettlement.isCompleted, isTrue,
        reason: 'dispose must settle the active caller before HTTP release');
    expect(queuedSettlement.isCompleted, isTrue,
        reason: 'dispose must settle the queued caller before HTTP release');
    expect(await activeSettlement.future, isA<SavedItemsOperationCancelled>());
    expect(await queuedSettlement.future, isA<SavedItemsOperationCancelled>());
    repository.releaseSave(record);
    await repository.saveReturned.future;
    await Future<void>.delayed(Duration.zero);

    expect(provider.savedInstitutionItems, equals(savedAtDispose));
    expect(notifications, notificationsAtDispose);
    expect(repository.saveCalls, 1);
  });

  test('an institution save follows an in-flight remove', () async {
    const id = 'fake-institution-remove-then-save';
    final record = SavedItemRecord(
      type: SavedItemType.institution,
      id: id,
      savedAt: DateTime(2026, 12, 6),
      title: 'Synthetic Gallery',
    );
    final repository = _ControlledInstitutionMutationRepository(
      cachedItems: <SavedItemRecord>[record],
      holdFirstUnsave: true,
    );
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);

    final remove = provider.removeItem(SavedItemType.institution, id);
    await repository.unsaveStarted.future;
    final save = provider.setInstitutionSaved(id, true, title: record.title);
    repository.releaseUnsave();

    await remove;
    await save;

    expect(provider.isInstitutionSaved(id), isTrue);
    expect(repository.unsaveCalls, 1);
    expect(repository.saveCalls, 1);
  });

  test('a queued institution remove sees the rolled-back failed save state',
      () async {
    final repository = _ControlledInstitutionMutationRepository(
      holdFirstSave: true,
    );
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);
    const id = 'fake-institution-failed-save-then-remove';

    final save =
        provider.setInstitutionSaved(id, true, title: 'Synthetic Hall');
    await repository.saveStarted.future;
    final remove = provider.removeItem(SavedItemType.institution, id);
    repository.failSave(StateError('synthetic save failure'));

    await expectLater(save, throwsA(isA<StateError>()));
    await expectLater(remove, completes);

    expect(provider.isInstitutionSaved(id), isFalse);
    expect(repository.unsaveCalls, 0);
  });

  test('a failed institution save restores the previous saved state', () async {
    final provider = SavedItemsProvider(
      repository: _FailingSavedMutationRepository(),
    );
    addTearDown(provider.dispose);

    await expectLater(
      provider.setInstitutionSaved(
        'fake-institution-failure',
        true,
        title: 'Synthetic Library',
      ),
      throwsA(isA<StateError>()),
    );

    expect(provider.isInstitutionSaved('fake-institution-failure'), isFalse);
    expect(provider.savedInstitutionsCount, 0);
  });

  test('a failed institution remove restores and notifies the saved record',
      () async {
    final record = SavedItemRecord(
      type: SavedItemType.institution,
      id: 'fake-institution-unsave-failure',
      savedAt: DateTime(2026, 12, 6),
      title: 'Synthetic Archive',
    );
    final provider = SavedItemsProvider(
      repository: _FailingInstitutionUnsaveRepository(
        cachedItems: <SavedItemRecord>[record],
      ),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);
    var notifications = 0;
    provider.addListener(() => notifications += 1);

    await expectLater(
      provider.removeItem(SavedItemType.institution, record.id),
      throwsA(isA<StateError>()),
    );

    expect(provider.savedInstitutionItems.single.id, record.id);
    expect(notifications, greaterThanOrEqualTo(2));
  });

  test('group saved state can be toggled', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(),
    );

    expect(provider.isGroupSaved('group-1'), isFalse);

    await provider.setGroupSaved('group-1', true);
    expect(provider.isGroupSaved('group-1'), isTrue);
    expect(provider.savedGroupsCount, equals(1));

    await provider.setGroupSaved('group-1', false);
    expect(provider.isGroupSaved('group-1'), isFalse);
    expect(provider.savedGroupsCount, equals(0));
  });

  test('marker saved state can be toggled', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(),
    );

    expect(provider.isMarkerSaved('marker-1'), isFalse);

    await provider.setMarkerSaved('marker-1', true);
    expect(provider.isMarkerSaved('marker-1'), isTrue);
    expect(provider.savedMarkersCount, equals(1));

    await provider.setMarkerSaved('marker-1', false);
    expect(provider.isMarkerSaved('marker-1'), isFalse);
    expect(provider.savedMarkersCount, equals(0));
  });

  test('signed-out visitors never ask the backend for saved status', () async {
    final repository = _FakeSavedItemsRepository(hasBackendSession: false);
    final provider = SavedItemsProvider(repository: repository);

    await provider.reconcileVisibleItems(<SavedItemRecord>[
      SavedItemRecord(
        type: SavedItemType.communityPost,
        id: 'post-public',
        savedAt: DateTime.fromMillisecondsSinceEpoch(0),
      ),
    ]);

    expect(repository.batchStatusCalls, 0);
  });

  test('signed-out save does not mutate local saved state', () async {
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(hasBackendSession: false),
    );

    await expectLater(
      provider.setArtworkSaved('artwork-guest', true),
      throwsA(isA<SavedItemsAuthenticationRequired>()),
    );
    expect(provider.isArtworkSaved('artwork-guest'), isFalse);
  });

  test('backend refresh removes stale cached items', () async {
    final repository = _FakeSavedItemsRepository(
      cachedItems: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.artist,
          id: 'artist-1',
          savedAt: DateTime(2025, 1, 1),
          title: 'Cached artist',
        ),
      ],
      backendItems: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.communityPost,
          id: 'post-1',
          savedAt: DateTime(2025, 1, 2),
          title: 'Backend post',
        ),
      ],
    );

    final provider = SavedItemsProvider(repository: repository);
    await provider.initialize();

    expect(provider.isArtistSaved('artist-1'), isFalse);
    expect(provider.isPostSaved('post-1'), isTrue);
    expect(provider.savedArtistsCount, equals(0));
    expect(provider.savedPostsCount, equals(1));
  });

  test('initial read stays in flight through session restoration', () async {
    final repository = _GatedSessionSavedItemsRepository();
    final provider = SavedItemsProvider(repository: repository);
    addTearDown(provider.dispose);

    final initialization = provider.initialize();
    await repository.sessionLookupRequested.future;

    expect(provider.isInitialized, isTrue);
    expect(provider.isInitializationInFlight, isTrue);
    expect(provider.totalSavedCount, 0);

    repository.releaseSession(true);
    await initialization;

    expect(provider.isInitializationInFlight, isFalse);
    expect(provider.isRefreshInFlight, isFalse);
    expect(provider.syncFailed, isFalse);
  });

  test(
    'account change clears saved cache and drops an earlier refresh',
    () async {
      final savedA = SavedItemRecord(
        type: SavedItemType.artwork,
        id: 'saved-A',
        savedAt: DateTime.utc(2026, 11, 1),
      );
      final repository = _GatedSavedItemsRepository(
        cachedItems: <SavedItemRecord>[savedA],
      );
      AccountIdentity.setAccountKey('account-A');
      final provider = SavedItemsProvider(repository: repository);
      addTearDown(provider.dispose);
      await provider.initialize(syncBackend: false);
      expect(provider.isArtworkSaved(savedA.id), isTrue);

      final pending = provider.refreshFromBackend();
      await repository.backendPageRequested.future;
      AccountIdentity.setAccountKey('account-B');
      AccountIdentity.notifyListenersChanged();

      expect(provider.savedArtworkIds, isEmpty);
      expect(provider.totalSavedCount, 0);
      repository.releaseBackendPage(
        SavedItemsPage(items: <SavedItemRecord>[savedA]),
      );
      await pending;
      await provider.identityCleanupForTesting;

      expect(provider.savedArtworkIds, isEmpty);
      expect(provider.totalSavedCount, 0);
      expect(repository.clearCachedStateCalled, isTrue);
    },
  );

  test('dispose invalidates saved refresh and blocks a later page request',
      () async {
    final savedA = SavedItemRecord(
      type: SavedItemType.artwork,
      id: 'dispose-saved-A',
      savedAt: DateTime.utc(2026, 11, 1),
    );
    final repository = _GatedSavedItemsRepository(
      cachedItems: <SavedItemRecord>[savedA],
    );
    final provider = SavedItemsProvider(repository: repository);
    await provider.initialize(syncBackend: false);
    var notifications = 0;
    provider.addListener(() => notifications++);

    final pendingRefresh = provider.refreshFromBackend();
    await repository.backendPageRequested.future;
    provider.dispose();
    final itemsAtDispose = provider.savedArtworkItems;
    final notificationsAtDispose = notifications;
    final loadingAtDispose = provider.isRefreshInFlight;

    await provider.refreshFromBackend();
    repository.releaseBackendPage(
      SavedItemsPage(items: <SavedItemRecord>[savedA]),
    );
    await pendingRefresh;
    await provider.refreshFromBackend();

    expect(provider.savedArtworkItems, equals(itemsAtDispose));
    expect(provider.isRefreshInFlight, loadingAtDispose);
    expect(notifications, notificationsAtDispose);
    expect(repository.backendPageCalls, 1);
  });

  test('dispose during a pending legacy save write cancels without notifying',
      () async {
    await _expectLegacyMutationCancelled(isSave: true, resetIdentity: false);
  });

  test('dispose during a pending legacy unsave write cancels without notifying',
      () async {
    await _expectLegacyMutationCancelled(isSave: false, resetIdentity: false);
  });

  test(
      'identity reset during a pending legacy save write cancels without notifying',
      () async {
    await _expectLegacyMutationCancelled(isSave: true, resetIdentity: true);
  });

  test(
      'identity reset during a pending legacy unsave write cancels without notifying',
      () async {
    await _expectLegacyMutationCancelled(isSave: false, resetIdentity: true);
  });

  test('same-account token refresh preserves saved cache', () async {
    AccountIdentity.setAccountKey('account-A');
    final savedA = SavedItemRecord(
      type: SavedItemType.artwork,
      id: 'saved-A',
      savedAt: DateTime.utc(2026, 11, 1),
    );
    final provider = SavedItemsProvider(
      repository: _FakeSavedItemsRepository(
        cachedItems: <SavedItemRecord>[savedA],
      ),
    );
    addTearDown(provider.dispose);
    await provider.initialize(syncBackend: false);
    BackendApiService().setAuthTokenForTesting('token-A');
    BackendApiService().setAuthTokenForTesting('token-A-refreshed');
    AccountIdentity.setAccountKey('account-A');

    expect(provider.isArtworkSaved(savedA.id), isTrue);
  });

  test(
    'account change discards a delayed save completion and clears its outbox',
    () async {
      final repository = _GatedSavedMutationRepository();
      AccountIdentity.setAccountKey('account-A');
      final provider = SavedItemsProvider(repository: repository);
      addTearDown(provider.dispose);
      await provider.initialize(syncBackend: false);

      final savedA = SavedItemRecord(
        type: SavedItemType.artwork,
        id: 'saved-A',
        savedAt: DateTime.utc(2026, 11, 1),
      );
      final pending = provider.setArtworkSaved(savedA.id, true);
      await repository.saveStarted.future;
      expect(provider.isArtworkSaved(savedA.id), isTrue);

      AccountIdentity.setAccountKey('account-B');
      AccountIdentity.notifyListenersChanged();
      expect(provider.isArtworkSaved(savedA.id), isFalse);

      repository.releaseSave(savedA);
      await expectLater(
        pending,
        throwsA(isA<SavedItemsOperationCancelled>()),
        reason: 'a stale save must not report normal completion',
      );
      await provider.identityCleanupForTesting;
      expect(provider.isArtworkSaved(savedA.id), isFalse);
      expect(provider.totalSavedCount, 0);
      expect(repository.clearCachedStateCalled, isTrue);
    },
  );

  test('backend refresh preserves pending offline save', () async {
    final repository = _FakeSavedItemsRepository(
      cachedItems: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.artist,
          id: 'artist-pending',
          savedAt: DateTime(2025, 1, 1),
          title: 'Pending artist',
        ),
      ],
      pendingSaves: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.artist,
          id: 'artist-pending',
          savedAt: DateTime(2025, 1, 1),
          title: 'Pending artist',
        ),
      ],
    );

    final provider = SavedItemsProvider(repository: repository);
    await provider.initialize();

    expect(provider.isArtistSaved('artist-pending'), isTrue);
  });

  test('backend refresh does not resurrect pending offline unsave', () async {
    final repository = _FakeSavedItemsRepository(
      backendItems: <SavedItemRecord>[
        SavedItemRecord(
          type: SavedItemType.marker,
          id: 'marker-unsaved',
          savedAt: DateTime(2025, 1, 1),
          title: 'Backend marker',
        ),
      ],
      pendingDeleteKeys: <String>{'marker:marker-unsaved'},
    );

    final provider = SavedItemsProvider(repository: repository);
    await provider.initialize();

    expect(provider.isMarkerSaved('marker-unsaved'), isFalse);
  });

  test('batch hydration updates visible saved status from backend', () async {
    final repository = _FakeSavedItemsRepository(
      statusMap: <String, bool>{
        'artist:artist-2': true,
        'marker:marker-3': true,
      },
    );

    final provider = SavedItemsProvider(repository: repository);
    await provider.hydrateSavedBatchStatus(<SavedItemType, Iterable<String>>{
      SavedItemType.artist: ['artist-2'],
      SavedItemType.marker: ['marker-3'],
    });

    expect(provider.isArtistSaved('artist-2'), isTrue);
    expect(provider.isMarkerSaved('marker-3'), isTrue);
  });

  test(
    'guest batch hydration never calls the account-scoped endpoint',
    () async {
      final repository = _FakeSavedItemsRepository(
        hasBackendSession: false,
        statusMap: <String, bool>{'artwork:art-guest': true},
      );
      final provider = SavedItemsProvider(repository: repository);

      await provider.hydrateSavedStatus(
        type: SavedItemType.artwork,
        ids: const ['art-guest'],
      );

      expect(repository.batchStatusCalls, 0);
      expect(provider.isArtworkSaved('art-guest'), isFalse);
    },
  );

  test(
    'batch hydration removes stale visible saved status from backend',
    () async {
      final repository = _FakeSavedItemsRepository(
        cachedItems: <SavedItemRecord>[
          SavedItemRecord(
            type: SavedItemType.communityPost,
            id: 'post-stale',
            savedAt: DateTime(2025, 1, 1),
            title: 'Stale post',
          ),
        ],
        statusMap: <String, bool>{'community_post:post-stale': false},
      );

      final provider = SavedItemsProvider(repository: repository);
      await provider.initialize();
      expect(provider.isPostSaved('post-stale'), isFalse);

      await provider.setPostSaved('post-stale', true);
      expect(provider.isPostSaved('post-stale'), isTrue);

      await provider.hydrateSavedBatchStatus(<SavedItemType, Iterable<String>>{
        SavedItemType.communityPost: ['post-stale'],
      });

      expect(provider.isPostSaved('post-stale'), isFalse);
    },
  );

  test(
    'community feed hydration sets post bookmark state from provider',
    () async {
      final repository = _FakeSavedItemsRepository(
        statusMap: <String, bool>{'community_post:post-42': true},
      );
      final provider = SavedItemsProvider(repository: repository);
      final post = CommunityPost(
        id: 'post-42',
        authorIdentityData: ProfileIdentityData.fromCompactAuthor({
          'id': 'author-1',
          'walletAddress': 'wallet-1',
          'displayName': 'Artist One',
        }, fallbackLabel: 'Unknown author'),
        content: 'A community post',
        timestamp: DateTime(2025, 1, 3),
        tags: const <String>[],
        mentions: const <String>[],
      );

      await CommunityService.loadSavedInteractions([
        post,
      ], savedItemsProvider: provider);

      expect(provider.isPostSaved('post-42'), isTrue);
      expect(post.isBookmarked, isTrue);
    },
  );

  test(
    'logout reset clears local saved cache and login refresh restores it',
    () async {
      final repository = _FakeSavedItemsRepository(
        backendItems: <SavedItemRecord>[
          SavedItemRecord(
            type: SavedItemType.group,
            id: 'group-9',
            savedAt: DateTime(2025, 1, 4),
            title: 'Group 9',
          ),
        ],
      );

      final provider = SavedItemsProvider(repository: repository);
      await provider.initialize();
      expect(provider.isGroupSaved('group-9'), isTrue);

      await provider.resetForLogout();
      expect(provider.totalSavedCount, equals(0));
      expect(repository.clearCachedStateCalled, isTrue);

      await provider.initialize();
      expect(provider.isGroupSaved('group-9'), isTrue);
    },
  );
}
