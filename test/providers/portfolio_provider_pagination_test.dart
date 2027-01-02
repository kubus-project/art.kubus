import 'dart:async';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_artworks_page.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Artwork _draftArtwork(String title) => Artwork(
      id: 'private-draft-a',
      title: title,
      artist: '',
      description: '',
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: DateTime.utc(2026),
      isPublic: false,
    );

ProfileArtworksPage _page(List<Map<String, dynamic>> items, {int? total}) =>
    ProfileArtworksPage(
      items: items,
      total: total,
      relationshipHonoured: true,
    );

List<Map<String, dynamic>> _artworks(String prefix, int count) =>
    List<Map<String, dynamic>>.generate(
      count,
      (index) => <String, dynamic>{'id': '$prefix-$index', 'title': 'Work'},
    );

class _PortfolioApi implements BackendApiService {
  _PortfolioApi(
    this.authoredReplies, {
    List<List<Artwork>> artworkBatches = const <List<Artwork>>[],
    List<List<Map<String, dynamic>>> collectionBatches =
        const <List<Map<String, dynamic>>>[],
  })  : artworkBatches = List<List<Artwork>>.from(artworkBatches),
        collectionBatches =
            List<List<Map<String, dynamic>>>.from(collectionBatches);

  final List<FutureOr<ProfileArtworksPage> Function()> authoredReplies;
  final List<List<Artwork>> artworkBatches;
  final List<List<Map<String, dynamic>>> collectionBatches;
  final List<int> authoredOffsets = <int>[];
  final List<int> artworkPages = <int>[];
  final List<(String?, bool)> artworkOwners = <(String?, bool)>[];
  final Set<String?> profileKeys = <String?>{};
  final Set<String?> collectionKeys = <String?>{};
  final List<int> collectionPages = <int>[];
  final Map<int, Completer<List<Map<String, dynamic>>>> heldCollectionPages =
      <int, Completer<List<Map<String, dynamic>>>>{};
  Completer<void>? updateArtworkStarted;
  Completer<Artwork?>? updateArtworkAnswer;
  Completer<void>? publishArtworkStarted;
  Completer<Artwork?>? publishArtworkAnswer;
  Completer<void>? unpublishArtworkStarted;
  Completer<Artwork?>? unpublishArtworkAnswer;
  Completer<void>? updateCollectionStarted;
  Completer<Map<String, dynamic>>? updateCollectionAnswer;
  Completer<void>? deleteArtworkStarted;
  Completer<bool>? deleteArtworkAnswer;

  @override
  Future<ProfileArtworksPage> getProfileArtworks(String walletAddress,
      {required String relationship,
      int limit = 20,
      int offset = 0,
      String? status,
      bool includeAuth = false}) async {
    profileKeys.add(walletAddress);
    if (relationship != 'authored') return _page(const [], total: 0);
    authoredOffsets.add(offset);
    if (authoredReplies.isEmpty) return _page(const [], total: 40);
    return await authoredReplies.removeAt(0)();
  }

  @override
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  }) async {
    artworkPages.add(page);
    artworkOwners.add((walletAddress, mine));
    if (artworkBatches.isEmpty) return const <Artwork>[];
    return artworkBatches.removeAt(0);
  }

  @override
  Future<List<Map<String, dynamic>>> getCollections({
    String? walletAddress,
    int page = 1,
    int limit = 20,
    String? legacyWalletAddress,
  }) async {
    collectionPages.add(page);
    collectionKeys.add(walletAddress);
    final held = heldCollectionPages.remove(page);
    if (held != null) return held.future;
    if (collectionBatches.isEmpty) return const <Map<String, dynamic>>[];
    return collectionBatches.removeAt(0);
  }

  @override
  Future<bool> deleteArtwork(String artworkId) {
    deleteArtworkStarted?.complete();
    return deleteArtworkAnswer?.future ?? Future<bool>.value(true);
  }

  @override
  Future<List<Exhibition>> listExhibitions({
    String? eventId,
    bool? mine,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 20,
    int offset = 0,
  }) async =>
      const <Exhibition>[];

  @override
  Future<List<ArtMarker>> getMyArtMarkers() async => const <ArtMarker>[];

  @override
  Future<Artwork?> updateArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  ) {
    updateArtworkStarted?.complete();
    return updateArtworkAnswer?.future ?? Future<Artwork?>.value();
  }

  @override
  Future<Artwork?> publishArtwork(String artworkId) {
    publishArtworkStarted?.complete();
    return publishArtworkAnswer?.future ?? Future<Artwork?>.value();
  }

  @override
  Future<Artwork?> unpublishArtwork(String artworkId) {
    unpublishArtworkStarted?.complete();
    return unpublishArtworkAnswer?.future ?? Future<Artwork?>.value();
  }

  @override
  Future<Map<String, dynamic>> updateCollection({
    required String collectionId,
    String? name,
    String? description,
    bool? isPublic,
    String? thumbnailUrl,
  }) {
    updateCollectionStarted?.complete();
    return updateCollectionAnswer?.future ??
        Future<Map<String, dynamic>>.value(<String, dynamic>{});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const section = PortfolioStudioSection.authoredArtworks;

  tearDown(AccountIdentity.resetForTesting);

  test('a missing pagination total stays unknown', () {
    final page = ProfileArtworksPage.fromJson(
      <String, dynamic>{
        'relationship': 'authored',
        'data': _artworks('unknown', 24),
      },
      requestedRelationship: 'authored',
    );

    expect(page.total, isNull);
  });

  test('a larger total cannot keep an empty portfolio page alive', () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () =>
          _page(_artworks('first', PortfolioProvider.scopePageSize), total: 40),
      () => _page(const [], total: 40),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(provider.statusFor(section).hasMore, isTrue);
    await provider.loadMore(section);
    await provider.loadMore(section);

    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize]);
    expect(provider.statusFor(section).hasMore, isFalse);
  });

  test('a short portfolio page ends paging', () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(_artworks('short', 4)),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(provider.statusFor(section).hasMore, isFalse);
    await provider.loadMore(section);
    expect(api.authoredOffsets, <int>[0]);
  });

  test('a late owner refresh cannot seed the previous account artwork',
      () async {
    final pendingAuthored = Completer<ProfileArtworksPage>();
    final draft = _draftArtwork('Private draft');
    final api = _PortfolioApi(
      <FutureOr<ProfileArtworksPage> Function()>[() => pendingAuthored.future],
      artworkBatches: <List<Artwork>>[
        <Artwork>[draft]
      ],
    );
    final artworkProvider = ArtworkProvider()
      ..seedArtworksForTesting(<Artwork>[draft]);
    final provider = PortfolioProvider(api: api)
      ..bindArtworkProvider(artworkProvider)
      ..setWalletAddress('wallet-a');
    addTearDown(artworkProvider.dispose);
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('portfolio-account-a');

    final refresh = provider.refresh(force: true);
    await Future<void>.delayed(Duration.zero);
    AccountIdentity.setAccountKey('portfolio-account-b');
    await AccountIdentity.notifyChanged();
    pendingAuthored.complete(_page(_artworks('private-draft-a', 1), total: 1));
    await refresh;

    expect(provider.artworks, isEmpty);
    expect(artworkProvider.artworks, isEmpty);
  });

  test('a late artwork update cannot repopulate the previous account',
      () async {
    final draft = _draftArtwork('Updated private draft');
    final api =
        _PortfolioApi(const <FutureOr<ProfileArtworksPage> Function()>[])
          ..updateArtworkStarted = Completer<void>()
          ..updateArtworkAnswer = Completer<Artwork?>();
    final artworkProvider = ArtworkProvider();
    final provider = PortfolioProvider(api: api)
      ..bindArtworkProvider(artworkProvider);
    addTearDown(artworkProvider.dispose);
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('portfolio-account-a');

    final update = provider.updateArtwork(draft.id, const <String, dynamic>{});
    await api.updateArtworkStarted!.future;
    AccountIdentity.setAccountKey('portfolio-account-b');
    await AccountIdentity.notifyChanged();
    api.updateArtworkAnswer!.complete(draft);
    await update;

    expect(provider.artworks, isEmpty);
    expect(artworkProvider.artworks, isEmpty);
  });

  for (final publish in <bool>[true, false]) {
    test(
        'a late ${publish ? 'publish' : 'unpublish'} result is cancelled on account change',
        () async {
      final result = Completer<Artwork?>();
      final started = Completer<void>();
      final draft = _draftArtwork('Private draft');
      final api =
          _PortfolioApi(const <FutureOr<ProfileArtworksPage> Function()>[])
            ..publishArtworkAnswer = publish ? result : null
            ..unpublishArtworkAnswer = publish ? null : result
            ..publishArtworkStarted = publish ? started : null
            ..unpublishArtworkStarted = publish ? null : started;
      final provider = PortfolioProvider(api: api);
      addTearDown(provider.dispose);
      AccountIdentity.setAccountKey('portfolio-account-a');

      final pending = publish
          ? provider.publishArtwork(draft.id)
          : provider.unpublishArtwork(draft.id);
      await started.future;
      AccountIdentity.setAccountKey('portfolio-account-b');
      await AccountIdentity.notifyChanged();
      result.complete(draft);

      expect(await pending, isNull);
      expect(provider.artworks, isEmpty);
    });
  }

  for (final fail in <bool>[false, true]) {
    test(
        'a late artwork delete ${fail ? 'failure' : 'success'} cannot change B cache',
        () async {
      final deleteStarted = Completer<void>();
      final deleteAnswer = Completer<bool>();
      final updateStarted = Completer<void>();
      final updateAnswer = Completer<Artwork?>();
      final api =
          _PortfolioApi(const <FutureOr<ProfileArtworksPage> Function()>[])
            ..deleteArtworkStarted = deleteStarted
            ..deleteArtworkAnswer = deleteAnswer
            ..updateArtworkStarted = updateStarted
            ..updateArtworkAnswer = updateAnswer;
      final provider = PortfolioProvider(api: api);
      addTearDown(provider.dispose);
      AccountIdentity.setAccountKey('portfolio-account-a');
      await AccountIdentity.notifyChanged();

      final deleting = provider.deleteArtwork('shared-id');
      await deleteStarted.future;
      AccountIdentity.setAccountKey('portfolio-account-b');
      await AccountIdentity.notifyChanged();
      final bArtwork = Artwork(
        id: 'shared-id',
        title: 'B work',
        artist: 'Artist B',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime.utc(2026),
        isPublic: true,
      );
      final updating = provider.updateArtwork('shared-id', const {});
      await updateStarted.future;
      updateAnswer.complete(bArtwork);
      expect(await updating, same(bArtwork));

      if (fail) {
        deleteAnswer.completeError(StateError('delete failed'));
        await expectLater(deleting, throwsStateError);
      } else {
        deleteAnswer.complete(true);
        await deleting;
      }

      expect(provider.artworks, contains(same(bArtwork)));
    });
  }

  test('a late collection update cannot repopulate the previous account',
      () async {
    final api =
        _PortfolioApi(const <FutureOr<ProfileArtworksPage> Function()>[])
          ..updateCollectionStarted = Completer<void>()
          ..updateCollectionAnswer = Completer<Map<String, dynamic>>();
    final provider = CollectionsProvider(api: api);
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('portfolio-account-a');

    final update = provider.updateCollection(
      id: 'private-collection-a',
      name: 'Private collection',
    );
    await api.updateCollectionStarted!.future;
    AccountIdentity.setAccountKey('portfolio-account-b');
    await AccountIdentity.notifyChanged();
    api.updateCollectionAnswer!.complete(<String, dynamic>{
      'id': 'private-collection-a',
      'name': 'Private collection',
    });
    await update;

    expect(provider.getCollectionById('private-collection-a'), isNull);
    expect(provider.collections, isEmpty);
  });

  test('a failed first portfolio page offers retry without load more',
      () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => throw StateError('temporary first-page failure'),
      () =>
          _page(_artworks('retry', PortfolioProvider.scopePageSize), total: 40),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);

    await provider.refresh(force: true);

    expect(provider.statusFor(section).error, isNotNull);
    expect(provider.statusFor(section).hasMore, isFalse);
    await provider.loadMore(section);
    expect(api.authoredOffsets, <int>[0]);

    await provider.refresh(force: true);
    expect(provider.statusFor(section).hasMore, isTrue);
  });

  test('overlapping portfolio load more calls share the in-flight result',
      () async {
    final secondPage = Completer<ProfileArtworksPage>();
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () =>
          _page(_artworks('first', PortfolioProvider.scopePageSize), total: 48),
      () => secondPage.future,
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    var secondCallFinished = false;
    final firstCall = provider.loadMore(section);
    final secondCall = provider.loadMore(section).then((_) {
      secondCallFinished = true;
    });
    await Future<void>.delayed(Duration.zero);

    expect(secondCallFinished, isFalse);
    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize]);
    secondPage.complete(
        _page(_artworks('second', PortfolioProvider.scopePageSize), total: 48));
    await Future.wait<void>(<Future<void>>[firstCall, secondCall]);
    expect(provider.entriesFor(section), hasLength(48));
  });

  test('load more during a portfolio refresh runs when page one lands',
      () async {
    final firstPage = Completer<ProfileArtworksPage>();
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => firstPage.future,
      () => _page(_artworks('next', PortfolioProvider.scopePageSize),
          total: PortfolioProvider.scopePageSize * 2),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);

    final firstLoad = provider.refresh(force: true);
    await Future<void>.delayed(Duration.zero);
    await provider.loadMore(section);
    expect(api.authoredOffsets, <int>[0]);

    firstPage.complete(
      _page(_artworks('first', PortfolioProvider.scopePageSize),
          total: PortfolioProvider.scopePageSize * 2),
    );
    await firstLoad;

    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize]);
    expect(provider.entriesFor(section), hasLength(48));
    expect(provider.entriesFor(section).last.id, 'next-23');
  });

  test('pending portfolio load-more is dropped when page one is empty',
      () async {
    final firstPage = Completer<ProfileArtworksPage>();
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => firstPage.future,
      () => _page(_artworks('must-not-load', PortfolioProvider.scopePageSize),
          total: 48),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);

    final refresh = provider.refresh(force: true);
    await Future<void>.delayed(Duration.zero);
    await provider.loadMore(section);
    firstPage.complete(_page(const <Map<String, dynamic>>[], total: 48));
    await refresh;

    expect(api.authoredOffsets, <int>[0]);
    expect(provider.statusFor(section).hasMore, isFalse);
  });

  test('a refreshed portfolio session drops a stale load-more page', () async {
    final stalePage = Completer<ProfileArtworksPage>();
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () =>
          _page(_artworks('first', PortfolioProvider.scopePageSize), total: 72),
      () => stalePage.future,
      () => _page(_artworks('refreshed', PortfolioProvider.scopePageSize),
          total: 72),
      () =>
          _page(_artworks('next', PortfolioProvider.scopePageSize), total: 72),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    final staleLoad = provider.loadMore(section);
    await Future<void>.delayed(Duration.zero);
    await provider.refresh(force: true);
    stalePage.complete(
        _page(_artworks('stale', PortfolioProvider.scopePageSize), total: 72));
    await staleLoad;

    expect(
        provider.entriesFor(section).map((entry) => entry.id),
        _artworks('refreshed', PortfolioProvider.scopePageSize)
            .map((item) => item['id']));
    await provider.loadMore(section);
    expect(api.authoredOffsets, <int>[
      0,
      PortfolioProvider.scopePageSize,
      0,
      PortfolioProvider.scopePageSize
    ]);
    expect(provider.entriesFor(section).map((entry) => entry.id), <String>[
      ...List<String>.generate(24, (index) => 'refreshed-$index'),
      ...List<String>.generate(24, (index) => 'next-$index')
    ]);
  });

  test('a wallet change starts portfolio paging at the first page', () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () =>
          _page(_artworks('first', PortfolioProvider.scopePageSize), total: 40),
      () => _page(const [], total: 40),
      () => _page(_artworks('other-wallet', PortfolioProvider.scopePageSize),
          total: 40),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);
    await provider.loadMore(section);
    expect(provider.statusFor(section).hasMore, isFalse);

    provider.setWalletAddress('other-wallet');
    await provider.refresh(force: true);

    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize, 0]);
    expect(provider.entriesFor(section).first.id, 'other-wallet-0');
    expect(provider.statusFor(section).hasMore, isTrue);
  });

  test('refresh restarts portfolio paging after a reached total', () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(_artworks('first', PortfolioProvider.scopePageSize),
          total: PortfolioProvider.scopePageSize),
      () => _page(_artworks('refreshed', PortfolioProvider.scopePageSize),
          total: 48),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);
    expect(provider.statusFor(section).hasMore, isFalse);

    await provider.refresh(force: true);

    expect(api.authoredOffsets, <int>[0, 0]);
    expect(provider.entriesFor(section).first.id, 'refreshed-0');
    expect(provider.statusFor(section).hasMore, isTrue);
  });

  test('deleting a portfolio row keeps the next offset and total in sync',
      () async {
    final firstPage = _artworks('first', PortfolioProvider.scopePageSize);
    final secondPage = <Map<String, dynamic>>[
      firstPage.last,
      ..._artworks('middle', PortfolioProvider.scopePageSize - 1),
    ];
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(firstPage, total: 49),
      () => _page(secondPage, total: 48),
      () => _page(<Map<String, dynamic>>[
            <String, dynamic>{'id': 'last-row', 'title': 'Work'},
          ], total: 48),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    await provider.deleteArtwork('first-0');
    await provider.loadMore(section);
    expect(provider.statusFor(section).hasMore, isTrue);
    await provider.loadMore(section);

    expect(
        api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize - 1, 47]);
    expect(provider.entriesFor(section).map((entry) => entry.id),
        contains('last-row'));
  });

  test('a page containing only portfolio rows already held ends paging',
      () async {
    final firstPage = _artworks('same', PortfolioProvider.scopePageSize);
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(firstPage, total: 100),
      () => _page(firstPage, total: 100),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    await provider.loadMore(section);
    await provider.loadMore(section);

    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize]);
    expect(provider.statusFor(section).hasMore, isFalse);
  });

  test('a missing portfolio total lets a full page continue to the empty page',
      () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(_artworks('unknown', PortfolioProvider.scopePageSize)),
      () => _page(const []),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(provider.statusFor(section).total, isNull);
    expect(provider.statusFor(section).hasMore, isTrue);
    await provider.loadMore(section);
    await provider.loadMore(section);

    expect(api.authoredOffsets, <int>[0, PortfolioProvider.scopePageSize]);
    expect(provider.statusFor(section).hasMore, isFalse);
  });

  test('a failed portfolio page keeps its offset and can be retried', () async {
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () =>
          _page(_artworks('first', PortfolioProvider.scopePageSize), total: 40),
      () => throw StateError('temporary page failure'),
      () => _page(const [], total: 40),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    await provider.loadMore(section);
    expect(provider.statusFor(section).hasMore, isTrue);
    expect(provider.statusFor(section).error, isNotNull);
    await provider.loadMore(section);
    await provider.loadMore(section);

    expect(api.authoredOffsets, <int>[
      0,
      PortfolioProvider.scopePageSize,
      PortfolioProvider.scopePageSize
    ]);
    expect(provider.statusFor(section).hasMore, isFalse);
  });

  test('full portfolio snapshots stop when later pages contain only held rows',
      () async {
    final artworkPage = List<Artwork>.generate(
      50,
      (index) => Artwork.fromMap(<String, dynamic>{'id': 'art-$index'}),
    );
    final collectionPage = List<Map<String, dynamic>>.generate(
      50,
      (index) => <String, dynamic>{'id': 'collection-$index', 'name': 'Set'},
    );
    final api = _PortfolioApi(
      <FutureOr<ProfileArtworksPage> Function()>[
        () => _page(const [], total: 0),
      ],
      artworkBatches: <List<Artwork>>[artworkPage, artworkPage],
      collectionBatches: <List<Map<String, dynamic>>>[
        collectionPage,
        collectionPage,
      ],
    );
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(api.artworkPages, <int>[1, 2]);
    // Collections come page by page, when the person asks for more.
    const section = PortfolioStudioSection.collectionsAndExhibitions;
    expect(api.collectionPages, <int>[1]);
    expect(provider.statusFor(section).hasMore, isTrue);
    await provider.loadMore(section);
    expect(api.collectionPages, <int>[1, 2]);
    expect(provider.statusFor(section).hasMore, isFalse);
    expect(provider.artworks, hasLength(50));
    expect(provider.collections, hasLength(50));
  });

  test('an artist without a wallet sees the works of the account', () async {
    const account = '2afd6742-2d15-4402-9398-fdcae9f09c91';
    final api = _PortfolioApi(<FutureOr<ProfileArtworksPage> Function()>[
      () => _page(const [], total: 0),
      () => _page(const [], total: 0),
    ]);
    final provider = PortfolioProvider(api: api)
      ..setOwner(walletAddress: '', accountId: account);
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    expect(api.artworkOwners, contains((null, true)));
    expect(api.artworkOwners, isNot(contains((account, false))));
    expect(api.profileKeys, {account});
    expect(api.collectionKeys, {account});
    expect(provider.statusFor(PortfolioStudioSection.authoredArtworks).loaded,
        isTrue);
  });

  test('a refresh drops a collections page asked for before it', () async {
    const section = PortfolioStudioSection.collectionsAndExhibitions;
    final api = _PortfolioApi(
      const <FutureOr<ProfileArtworksPage> Function()>[],
      collectionBatches: <List<Map<String, dynamic>>>[
        _artworks('first', 50),
        _artworks('again', 50),
        _artworks('second', 50),
      ],
    );
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    final late = Completer<List<Map<String, dynamic>>>();
    api.heldCollectionPages[2] = late;
    final stale = provider.loadMore(section);
    await Future<void>.delayed(Duration.zero);
    await provider.refresh(force: true);
    late.complete(_artworks('stale', 50));
    await stale;

    expect(provider.collections.map((item) => item.id),
        List<String>.generate(50, (index) => 'again-$index'));
    expect(provider.statusFor(section).isLoadingMore, isFalse);
    await provider.loadMore(section);
    expect(api.collectionPages, <int>[1, 2, 1, 2]);
    expect(provider.collections.last.id, 'second-49');
  });

  test('more collections asked for during a refresh come after it', () async {
    const section = PortfolioStudioSection.collectionsAndExhibitions;
    final api = _PortfolioApi(
      const <FutureOr<ProfileArtworksPage> Function()>[],
      collectionBatches: <List<Map<String, dynamic>>>[
        _artworks('first', 50),
        _artworks('second', 3),
      ],
    );
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);
    await provider.refresh(force: true);

    final again = Completer<List<Map<String, dynamic>>>();
    api.heldCollectionPages[1] = again;
    final refreshing = provider.refresh(force: true);
    await provider.loadMore(section);
    expect(api.collectionPages, <int>[1, 1]);
    again.complete(_artworks('again', 50));
    await refreshing;
    expect(api.collectionPages, <int>[1, 1, 2]);
    expect(provider.collections, hasLength(53));
  });

  // The server applies every visibility rule before it cuts the page, so a
  // page shorter than asked for is the last one.
  test('a short collections page is the last one', () async {
    final api = _PortfolioApi(
      <FutureOr<ProfileArtworksPage> Function()>[
        () => _page(const [], total: 0),
      ],
      collectionBatches: <List<Map<String, dynamic>>>[
        _artworks('collection-first', 10),
        _artworks('collection-second', 10),
        const <Map<String, dynamic>>[],
      ],
    );
    final provider = PortfolioProvider(api: api)
      ..setWalletAddress('profile-wallet');
    addTearDown(provider.dispose);

    await provider.refresh(force: true);

    const section = PortfolioStudioSection.collectionsAndExhibitions;
    expect(provider.statusFor(section).hasMore, isFalse);
    await provider.loadMore(section);
    expect(api.collectionPages, <int>[1]);
    expect(provider.collections, hasLength(10));
  });
}
