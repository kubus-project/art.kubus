import 'dart:async';

import 'package:art_kubus/core/deep_link_bootstrap_screen.dart'
    show publicPresentationApiId;
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeArtworkApi implements ArtworkBackendApi, ArtworkCurrentMediaApi {
  int getArtworkCalls = 0;
  int currentMediaCalls = 0;
  final callOrder = <String>[];
  final requestedIds = <String>[];
  Completer<Artwork>? completer;
  Completer<List<Artwork>>? artworksCompleter;

  @override
  Future<Artwork> getArtwork(String artworkId) {
    callOrder.add('detail');
    getArtworkCalls += 1;
    requestedIds.add(artworkId);
    final c = completer;
    if (c != null) return c.future;
    throw StateError('completer not set');
  }

  @override
  @override
  int get authSessionEpoch => 0;

  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async {
    callOrder.add('current');
    currentMediaCalls += 1;
    requestedIds.add(identifier);
    final c = completer;
    if (c == null) throw StateError('completer not set');
    return ArtworkCurrentMediaDetail(
      artwork: await c.future,
      publicMediaAllowed: true,
    );
  }

  // Unused endpoints for these tests.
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
  }) {
    final c = artworksCompleter;
    if (c != null) return c.future;
    throw UnimplementedError();
  }

  @override
  Future<Artwork?> updateArtwork(
          String artworkId, Map<String, dynamic> updates) =>
      throw UnimplementedError();

  @override
  Future<Artwork?> publishArtwork(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<Artwork?> unpublishArtwork(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<int?> likeArtwork(String artworkId) => throw UnimplementedError();

  @override
  Future<int?> unlikeArtwork(String artworkId) => throw UnimplementedError();

  @override
  Future<int?> discoverArtworkWithCount(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<int?> recordArtworkView(String artworkId) =>
      throw UnimplementedError();

  @override
  Future<List<ArtworkComment>> getArtworkComments({
    required String artworkId,
    int page = 1,
    int limit = 50,
  }) async =>
      comments;
  List<ArtworkComment> comments = const [];

  @override
  Future<ArtworkComment> createArtworkComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  }) =>
      throw UnimplementedError();

  @override
  Future<ArtworkComment> editArtworkComment(
          {required String commentId, required String content}) =>
      throw UnimplementedError();

  @override
  Future<int?> deleteArtworkComment(String commentId) =>
      throw UnimplementedError();

  @override
  Future<int?> likeComment(String commentId) => throw UnimplementedError();

  @override
  Future<int?> unlikeComment(String commentId) => throw UnimplementedError();
}

void main() {
  test(
      'collectible bootstrap revalidates the backing artwork, never the route ID',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);
    final presentation = <String, dynamic>{
      'version': 2,
      'type': 'collectible',
      'id': 'collectible-route',
      'backingArtworkId': 'backing-record',
      'title': 'Public edition',
    };
    provider.seedPublicPresentation(presentation);
    final id = publicPresentationApiId(presentation);
    expect(id, 'backing-record');
    final refresh = provider.refreshArtwork(id!);
    expect(api.requestedIds, ['backing-record']);
    api.completer!.complete(Artwork(
        id: 'backing-record',
        title: 'Fresh',
        artist: 'Artist',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime(2026),
        isNft: true));
    await refresh;
    expect(provider.getArtworkById('backing-record')?.title, 'Fresh');
    expect(provider.getArtworkById('collectible-route'), isNull);
  });

  test('artwork bootstrap and legacy collectible resolve their API identity',
      () {
    expect(
        publicPresentationApiId({'type': 'artwork', 'id': ' art-1 '}), 'art-1');
    expect(publicPresentationApiId({'type': 'collectible', 'id': 'c'}), isNull);
  });

  test(
      'collectible bootstrap caches the explicit backing record, not the route ID',
      () {
    final provider = ArtworkProvider(backendApi: _FakeArtworkApi());
    provider.seedPublicPresentation({
      'version': 2,
      'type': 'collectible',
      'id': 'collectible-route',
      'backingArtworkId': 'backing-record',
      'title': 'Public edition',
    });
    expect(provider.getArtworkById('collectible-route'), isNull);
    expect(provider.getArtworkById('backing-record')?.isNft, isTrue);
  });

  test(
      'older collectible bootstrap without backing identity falls back to fetch',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);
    provider.seedPublicPresentation({
      'version': 2,
      'type': 'collectible',
      'id': 'opened-mint',
      'title': 'Public edition',
    });
    expect(provider.getArtworkById('opened-mint'), isNull);
    final fetch = provider.fetchArtworkIfNeeded('opened-mint');
    await Future<void>.delayed(Duration.zero);
    expect(api.getArtworkCalls, 0);
    expect(api.callOrder, <String>['current']);
    api.completer!.complete(Artwork(
        id: 'backing-record',
        title: 'Public edition',
        artist: 'Artist',
        description: '',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime(2026),
        isNft: true,
        nftMintAddress: 'opened-mint'));
    expect((await fetch)?.id, 'backing-record');
    expect(provider.getArtworkById('opened-mint'), isNull);
    expect(provider.getArtworkById('backing-record')?.isNft, isTrue);
  });

  test(
      'ArtworkProvider.fetchArtworkIfNeeded dedupes in-flight getArtwork calls',
      () async {
    final api = _FakeArtworkApi()..completer = Completer<Artwork>();
    final provider = ArtworkProvider(backendApi: api);

    final f1 = provider.fetchArtworkIfNeeded('a1');
    final f2 = provider.fetchArtworkIfNeeded('a1');

    await Future<void>.delayed(Duration.zero);
    expect(api.getArtworkCalls, 0);
    expect(api.currentMediaCalls, 1);
    expect(api.callOrder, <String>['current']);

    api.completer!.complete(
      Artwork(
        id: 'a1',
        title: 'Test',
        artist: 'Artist',
        description: 'Desc',
        position: const LatLng(0, 0),
        rewards: 0,
        createdAt: DateTime.utc(2025, 1, 1),
      ),
    );

    final results = await Future.wait([f1, f2]);
    expect(results.first?.id, 'a1');
    expect(results.last?.id, 'a1');

    // Subsequent call should hit local cache, not backend.
    final f3 = await provider.fetchArtworkIfNeeded('a1');
    expect(f3?.id, 'a1');
    expect(api.getArtworkCalls, 0);
  });

  test('ArtworkProvider retains a deep-link detail fetched during list startup',
      () async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>();
    final provider = ArtworkProvider(backendApi: api);

    final listLoad = provider.loadArtworks(refresh: true);
    final detailLoad = provider.fetchArtworkIfNeeded('deep-link-artwork');

    api.completer!.complete(_artwork('deep-link-artwork'));
    await detailLoad;
    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');

    api.artworksCompleter!.complete(<Artwork>[_artwork('homepage-artwork')]);
    await listLoad;

    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');
    expect(
      provider.artworks.map((artwork) => artwork.id),
      containsAll(<String>['deep-link-artwork', 'homepage-artwork']),
    );
  });

  Future<ArtworkProvider> readThenList({required int listed}) async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>()
      ..comments = [
        ArtworkComment(
          id: 'c1',
          artworkId: 'opened',
          userId: 'u1',
          userName: 'Neža',
          content: 'I had to step back.',
          createdAt: DateTime.utc(2026),
        ),
      ];
    final provider = ArtworkProvider(backendApi: api);
    final detailLoad = provider.fetchArtworkIfNeeded('opened');
    api.completer!.complete(_artwork('opened'));
    await detailLoad;
    expect(provider.commentsKnown('opened'), isFalse);

    final listLoad = provider.loadArtworks(refresh: true);
    await provider.loadComments('opened');
    expect(provider.commentsKnown('opened'), isTrue);
    api.artworksCompleter!
        .complete([_artwork('opened').copyWith(commentsCount: listed)]);
    await listLoad;
    return provider;
  }

  test('a list load keeps the comments already read', () async {
    final provider = await readThenList(listed: 1);
    expect(provider.commentsKnown('opened'), isTrue);
    expect(provider.getComments('opened').single.id, 'c1');
  });

  test('a list that counts another number has the comments read again',
      () async {
    final provider = await readThenList(listed: 0);
    expect(provider.commentsKnown('opened'), isFalse);
    expect(provider.getComments('opened'), isEmpty);
    expect(provider.getArtworkById('opened')!.commentsCount, 0);
  });

  test('ArtworkProvider retains a deep-link detail fetched before list startup',
      () async {
    final api = _FakeArtworkApi()
      ..completer = Completer<Artwork>()
      ..artworksCompleter = Completer<List<Artwork>>();
    final provider = ArtworkProvider(backendApi: api);

    final detailLoad = provider.fetchArtworkIfNeeded('deep-link-artwork');
    api.completer!.complete(_artwork('deep-link-artwork'));
    await detailLoad;

    final listLoad = provider.loadArtworks(refresh: true);
    api.artworksCompleter!.complete(<Artwork>[_artwork('homepage-artwork')]);
    await listLoad;

    expect(
        provider.getArtworkById('deep-link-artwork')?.id, 'deep-link-artwork');
    expect(
      provider.artworks.map((artwork) => artwork.id),
      containsAll(<String>['deep-link-artwork', 'homepage-artwork']),
    );
  });
}

Artwork _artwork(String id) {
  return Artwork(
    id: id,
    title: 'Test $id',
    artist: 'Artist',
    description: 'Desc',
    position: const LatLng(0, 0),
    rewards: 0,
    createdAt: DateTime.utc(2025, 1, 1),
  );
}
