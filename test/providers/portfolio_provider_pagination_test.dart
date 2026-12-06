import 'dart:async';

import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_artworks_page.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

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
  final List<int> collectionPages = <int>[];

  @override
  Future<ProfileArtworksPage> getProfileArtworks(String walletAddress,
      {required String relationship,
      int limit = 20,
      int offset = 0,
      String? status,
      bool includeAuth = false}) async {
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
    if (collectionBatches.isEmpty) return const <Map<String, dynamic>>[];
    return collectionBatches.removeAt(0);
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const section = PortfolioStudioSection.authoredArtworks;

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
    expect(api.collectionPages, <int>[1, 2]);
    expect(provider.artworks, hasLength(50));
    expect(provider.collections, hasLength(50));
  });
}
