import 'dart:async';

import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  void releaseBackendPage(SavedItemsPage page) => backendPage.complete(page);

  @override
  Future<SavedItemsPage> loadBackendItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) {
    if (_holdFirstPage) {
      _holdFirstPage = false;
      backendPageRequested.complete();
      return backendPage.future;
    }
    return super.loadBackendItems(type: type, limit: limit, cursor: cursor);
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
    'concurrent institution saves coalesce and record the typed activity',
    () async {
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

      expect(repository.saveCalls, 1);
      expect(provider.isInstitutionSaved(record.id), isTrue);
      final actions = await UserActionService().getRecentActions();
      expect(actions, hasLength(1));
      expect(actions.single['type'], 'save');
      expect(
        (actions.single['metadata'] as Map<String, dynamic>)['targetType'],
        'institution',
      );
    },
  );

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

  test('same-account token refresh preserves saved cache', () async {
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
    AccountIdentity.setAccountKey('account-A');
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
      await pending;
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
