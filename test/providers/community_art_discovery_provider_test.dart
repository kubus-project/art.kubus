import 'dart:async';

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/block_server.dart';

final DateTime _now = DateTime.utc(2026, 10, 11, 12);

CommunityPost _post(String id, {String wallet = 'w', double? distanceKm}) =>
    CommunityPost(
      id: id,
      authorIdentityData: ProfileIdentityData.fromIdentityPayload(
        {
          'author': {
            'displayName': 'N$wallet',
            'username': wallet,
            'walletAddress': wallet
          }
        },
        fallbackLabel: 'x',
      ),
      content: 'post $id',
      timestamp: _now.subtract(const Duration(hours: 2)),
      distanceKm: distanceKm,
    );

Artwork _art(String id) => Artwork(
      id: id,
      walletAddress: 'artist-$id',
      title: 'Art $id',
      artist: 'artist-$id',
      description: '',
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: _now.subtract(const Duration(days: 2)),
    );

const _mapLocation = ArtDiscoveryLocation(
  latitude: 46.05,
  longitude: 14.5,
  source: ArtDiscoveryLocationSource.mapCenter,
);

class _Rig {
  _Rig({
    this.artFeedByRadius = const <double, int>{},
    this.publicPosts = 0,
    this.publicFeed,
    this.artworks = 0,
    this.map,
    this.selected,
    this.device,
    this.saved,
    this.failArtFeed = false,
    this.failPublic = false,
    this.failArtworks = false,
  });

  final Map<double, int> artFeedByRadius;
  final int publicPosts;
  final List<CommunityPost>? publicFeed;
  final int artworks;
  final ArtDiscoveryLocation? map;
  final ArtDiscoveryLocation? selected;
  final ArtDiscoveryLocation? device;
  final ArtDiscoveryLocation? saved;
  final bool failArtFeed;
  final bool failPublic;
  final bool failArtworks;

  final List<double> radiiAsked = <double>[];
  final List<bool> devicePrompts = <bool>[];
  ArtDiscoveryLocation? savedWrite;

  ArtDiscoverySources get sources => ArtDiscoverySources(
        artFeed: (lat, lng, radius, {int limit = 30}) async {
          radiiAsked.add(radius);
          if (failArtFeed) throw StateError('art feed down');
          final n = artFeedByRadius[radius] ?? 0;
          return [
            for (var i = 0; i < n; i++)
              _post('near-$radius-$i', wallet: 'n$i', distanceKm: 1),
          ];
        },
        publicPosts: ({int limit = 30}) async {
          if (failPublic) throw StateError('public down');
          return [
            ...?publicFeed,
            for (var i = 0; i < publicPosts; i++)
              _post('pub-$i', wallet: 'p$i'),
          ];
        },
        artworks: () async {
          if (failArtworks) throw StateError('artworks down');
          return [for (var i = 0; i < artworks; i++) _art('art-$i')];
        },
        exhibitions: (location, radius) async => const <Exhibition>[],
        signals: () async => ArtDiscoverySignals.none,
        selectedArea: () => selected,
        mapCenter: () => map,
        deviceLocation: ({required bool prompt}) async {
          devicePrompts.add(prompt);
          return device;
        },
        savedLocation: () async => saved,
        saveLocation: (l) async => savedWrite = l,
        now: () => _now,
      );
}

/// [base] with the public posts held until the test answers them, so a load can
/// be in flight across an identity change.
ArtDiscoverySources _withGatedPublicPosts(
  ArtDiscoverySources base,
  Completer<void> started,
  Completer<List<CommunityPost>> posts, {
  void Function()? onCall,
}) {
  return ArtDiscoverySources(
    artFeed: base.artFeed,
    publicPosts: ({int limit = 30}) {
      onCall?.call();
      if (!started.isCompleted) started.complete();
      return posts.future;
    },
    artworks: base.artworks,
    exhibitions: base.exhibitions,
    signals: base.signals,
    selectedArea: base.selectedArea,
    mapCenter: base.mapCenter,
    deviceLocation: base.deviceLocation,
    savedLocation: base.savedLocation,
    saveLocation: base.saveLocation,
    now: base.now,
  );
}

ArtDiscoverySources _withGatedArtFeed(
  ArtDiscoverySources base,
  Completer<void> started,
  Completer<List<CommunityPost>> posts, {
  void Function()? onCall,
}) {
  return ArtDiscoverySources(
    artFeed: (lat, lng, radius, {int limit = 30}) {
      onCall?.call();
      if (!started.isCompleted) started.complete();
      return posts.future;
    },
    publicPosts: base.publicPosts,
    artworks: base.artworks,
    exhibitions: base.exhibitions,
    signals: base.signals,
    selectedArea: base.selectedArea,
    mapCenter: base.mapCenter,
    deviceLocation: base.deviceLocation,
    savedLocation: base.savedLocation,
    saveLocation: base.saveLocation,
    now: base.now,
  );
}

class _HeldInteractionRead extends CommunityInteractionsProvider {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<void> refreshPostStates(
    Iterable<CommunityPost> posts, {
    int? since,
    bool strict = false,
    void Function()? onDispatch,
  }) async {
    if (!started.isCompleted) started.complete();
    await release.future;
  }
}

void main() {
  setUp(() {
    // A feed waits for the account's block list, so every test has a server.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final blocks = FakeBlockServer();
    BackendApiService().setHttpClient(MockClient(
        (request) async => blocks.answer(request) ?? http.Response('', 404)));
  });
  tearDown(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(http.Client());
  });

  test(
      'a confirmed block removes Art posts before filtering, paging and refresh',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('art-viewer');
    const author = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    const other = '9xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
    final blocks = FakeBlockServer()
      ..know(wallet: author)
      ..know(wallet: other);
    final api = BackendApiService()
      ..setHttpClient(MockClient(
          (request) async => blocks.answer(request) ?? http.Response('', 404)));
    addTearDown(() => api.setHttpClient(http.Client()));
    final provider = CommunityArtDiscoveryProvider(pageSize: 1);
    addTearDown(provider.dispose);
    final sources = _Rig(publicFeed: [
      _post('one', wallet: author),
      _post('two', wallet: other),
    ]).sources;
    await provider.refresh(sources);
    expect(provider.allItems, hasLength(2));
    final first = provider.items.single.post!;
    final wallet = first.authorWallet!;
    var changed = false;
    provider.addListener(() => changed = true);
    await BlockListService().blockWallet(wallet);
    addTearDown(() => BlockListService().unblockWallet(wallet));
    expect(changed, isTrue, reason: 'an open Art tab rebuilds on confirmation');
    void verify() {
      expect(provider.allItems, hasLength(1));
      expect(provider.items.single.post!.authorWallet, isNot(wallet));
      expect(
          provider.visibleItems((item) => item.post?.id == first.id), isEmpty);
      expect(provider.hasMore, isFalse);
      expect(provider.hasMoreMatching((item) => true), isFalse);
    }

    verify();
    await provider.refresh(sources);
    verify();
    await BlockListService().unblockWallet(wallet);
    await provider.refresh(sources);
    expect(provider.allItems, hasLength(2));
  });

  test('walletless account change clears and invalidates discovery feed',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityArtDiscoveryProvider();
    addTearDown(provider.dispose);
    await provider.refresh(_Rig(publicPosts: 2).sources);
    expect(provider.allItems, isNotEmpty);

    final started = Completer<void>();
    final stalePosts = Completer<List<CommunityPost>>();
    final sources = _withGatedPublicPosts(_Rig().sources, started, stalePosts);
    final pending = provider.refresh(sources);
    await started.future;
    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();

    expect(provider.allItems, isEmpty);
    expect(provider.loaded, isFalse);
    stalePosts.complete([_post('stale-A')]);
    await pending;
    expect(provider.allItems, isEmpty);
    expect(provider.loaded, isFalse);
  });

  test('dispose invalidates discovery reads and blocks a later refresh',
      () async {
    final provider = CommunityArtDiscoveryProvider();
    final started = Completer<void>();
    final posts = Completer<List<CommunityPost>>();
    var requests = 0;
    final sources = _withGatedPublicPosts(
      _Rig().sources,
      started,
      posts,
      onCall: () => requests++,
    );
    var notifications = 0;
    provider.addListener(() => notifications++);

    final pending = provider.refresh(sources);
    await started.future;
    provider.dispose();
    final notificationsAtDispose = notifications;
    final loadingAtDispose = provider.loading;
    final itemsAtDispose = provider.allItems;

    await provider.refresh(sources);
    expect(requests, 1);
    posts.complete([_post('after-dispose')]);
    await pending;
    await Future<void>.delayed(Duration.zero);

    expect(provider.allItems, same(itemsAtDispose));
    expect(provider.loading, loadingAtDispose);
    expect(notifications, notificationsAtDispose);
    expect(requests, 1);
  });

  test('dispose stops radius widening after a held nearby request', () async {
    final provider = CommunityArtDiscoveryProvider();
    final started = Completer<void>();
    final posts = Completer<List<CommunityPost>>();
    var nearbyRequests = 0;
    final sources = _withGatedArtFeed(
      _Rig(map: _mapLocation).sources,
      started,
      posts,
      onCall: () => nearbyRequests++,
    );

    final pending = provider.refresh(sources);
    await started.future;
    provider.dispose();
    posts.complete(const <CommunityPost>[]);
    await pending;

    expect(nearbyRequests, 1,
        reason: 'a stale page must not start another radius request');
  });

  test('same-account token refresh preserves discovery feed', () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityArtDiscoveryProvider();
    addTearDown(provider.dispose);
    await provider.refresh(_Rig(publicPosts: 2).sources);
    final before = provider.allItems.map((item) => item.key).toList();
    expect(before, isNotEmpty);

    AccountIdentity.setAccountKey('account-A');

    expect(provider.allItems.map((item) => item.key), before);
  });

  test('a same-account identity notification keeps the loaded feed', () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityArtDiscoveryProvider();
    addTearDown(provider.dispose);
    await provider.refresh(_Rig(publicPosts: 2).sources);
    final before = provider.allItems.map((item) => item.key).toList();
    expect(before, isNotEmpty);

    // A wallet link or re-issued token announces the change, same account.
    AccountIdentity.notifyListenersChanged();

    expect(provider.loaded, isTrue);
    expect(provider.allItems.map((item) => item.key), before);
  });

  test('a same-account identity notification lets a load in flight finish',
      () async {
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityArtDiscoveryProvider();
    addTearDown(provider.dispose);
    final started = Completer<void>();
    final posts = Completer<List<CommunityPost>>();
    final sources = _withGatedPublicPosts(_Rig().sources, started, posts);

    final pending = provider.refresh(sources);
    await started.future;
    AccountIdentity.notifyListenersChanged();
    posts.complete([_post('fresh-A')]);
    await pending;

    expect(provider.loaded, isTrue);
    expect(provider.allItems.map((item) => item.id), contains('fresh-A'));
  });

  test('a dense neighbourhood stays at the first radius', () async {
    final rig = _Rig(map: _mapLocation, artFeedByRadius: {3: 8});
    final provider = CommunityArtDiscoveryProvider();
    await provider.refresh(rig.sources);
    expect(rig.radiiAsked, [3]);
    expect(provider.radiusKm, 3);
    expect(provider.location?.source, ArtDiscoveryLocationSource.mapCenter);
  });

  test('a sparse neighbourhood widens until it has enough', () async {
    final rig = _Rig(map: _mapLocation, artFeedByRadius: {3: 0, 15: 2, 60: 7});
    final provider = CommunityArtDiscoveryProvider();
    await provider.refresh(rig.sources);
    expect(rig.radiiAsked, [3, 15, 60]);
    expect(provider.radiusKm, 60);
  });

  test('empty local results do not empty the tab', () async {
    final rig = _Rig(
      map: _mapLocation,
      publicPosts: 3,
      artworks: 4,
      artFeedByRadius: const {},
    );
    final provider = CommunityArtDiscoveryProvider();
    await provider.refresh(rig.sources);
    expect(rig.radiiAsked, kArtDiscoveryRadiiKm);
    expect(provider.allItems, isNotEmpty);
    expect(provider.error, isNull);
    expect(
      provider.allItems.map((i) => i.reason),
      isNot(contains(ArtDiscoveryReason.nearby)),
      reason: 'nothing local was found, so nothing is called nearby',
    );
  });

  test('without a location the feed is public discovery and asks no area',
      () async {
    final rig = _Rig(publicPosts: 2, artworks: 2);
    final provider = CommunityArtDiscoveryProvider();
    await provider.refresh(rig.sources);
    expect(rig.radiiAsked, isEmpty);
    expect(provider.location, isNull);
    expect(provider.allItems, hasLength(4));
  });

  group('location resolution', () {
    const selected = ArtDiscoveryLocation(
      latitude: 1,
      longitude: 1,
      source: ArtDiscoveryLocationSource.selected,
    );
    const device = ArtDiscoveryLocation(
      latitude: 2,
      longitude: 2,
      source: ArtDiscoveryLocationSource.device,
    );
    const saved = ArtDiscoveryLocation(
      latitude: 3,
      longitude: 3,
      source: ArtDiscoveryLocationSource.saved,
    );

    test('a chosen area wins over everything', () async {
      final rig = _Rig(selected: selected, map: _mapLocation, device: device);
      final p = CommunityArtDiscoveryProvider();
      await p.refresh(rig.sources);
      expect(p.location?.source, ArtDiscoveryLocationSource.selected);
      expect(rig.devicePrompts, isEmpty);
    });

    test('then the map, without ever prompting for the device', () async {
      final rig = _Rig(map: _mapLocation, device: device, saved: saved);
      final p = CommunityArtDiscoveryProvider();
      await p.refresh(rig.sources);
      expect(p.location?.source, ArtDiscoveryLocationSource.mapCenter);
      expect(rig.devicePrompts, isEmpty);
    });

    test('then the device, asked quietly unless the visitor chose to',
        () async {
      final rig = _Rig(device: device, saved: saved);
      final p = CommunityArtDiscoveryProvider();
      await p.refresh(rig.sources);
      expect(p.location?.source, ArtDiscoveryLocationSource.device);
      expect(rig.devicePrompts, [false]);

      final rig2 = _Rig(device: device, saved: saved);
      await CommunityArtDiscoveryProvider()
          .refresh(rig2.sources, promptForLocation: true);
      expect(rig2.devicePrompts, [true]);
    });

    test('then the last saved area, and never invents one', () async {
      final rig = _Rig(saved: saved);
      final p = CommunityArtDiscoveryProvider();
      await p.refresh(rig.sources);
      expect(p.location?.source, ArtDiscoveryLocationSource.saved);

      final none = CommunityArtDiscoveryProvider();
      await none.refresh(_Rig().sources);
      expect(none.location, isNull);
    });

    test('a location that was used is remembered', () async {
      final rig = _Rig(map: _mapLocation);
      await CommunityArtDiscoveryProvider().refresh(rig.sources);
      await Future<void>.delayed(Duration.zero);
      expect(rig.savedWrite?.latitude, 46.05);
    });
  });

  group('failures', () {
    test('one failing source only removes its own entries', () async {
      final rig = _Rig(
        publicPosts: 3,
        failArtworks: true,
        map: _mapLocation,
        artFeedByRadius: {3: 7},
      );
      final provider = CommunityArtDiscoveryProvider();
      await provider.refresh(rig.sources);
      expect(provider.allItems.where((i) => i.kind == ArtDiscoveryKind.post),
          isNotEmpty);
      expect(provider.error, isNull);
    });

    test('everything failing is an error, not an empty tab', () async {
      final rig = _Rig(
        map: _mapLocation,
        failArtFeed: true,
        failPublic: true,
        failArtworks: true,
      );
      final provider = CommunityArtDiscoveryProvider();
      await provider.refresh(rig.sources);
      expect(provider.allItems, isEmpty);
      expect(provider.error, isNotNull);
      expect(provider.loading, isFalse);
    });

    test('nothing to show and nothing failed is a plain empty feed', () async {
      final provider = CommunityArtDiscoveryProvider();
      await provider.refresh(_Rig().sources);
      expect(provider.allItems, isEmpty);
      expect(provider.error, isNull);
      expect(provider.loaded, isTrue);
    });
  });

  test('pagination reveals a stable ranked list page by page', () async {
    final rig = _Rig(publicPosts: 20, artworks: 10);
    final provider = CommunityArtDiscoveryProvider(pageSize: 12);
    await provider.refresh(rig.sources);
    expect(provider.items, hasLength(12));
    expect(provider.hasMore, isTrue);
    final firstPage = provider.items.map((i) => i.key).toList();

    provider.loadMore();
    expect(provider.items, hasLength(24));
    expect(provider.items.take(12).map((i) => i.key), firstPage,
        reason: 'earlier entries never move');
    provider.loadMore();
    expect(provider.items, hasLength(30));
    expect(provider.hasMore, isFalse);
  });

  group('filtered pagination', () {
    test('a match beyond the first page stays reachable', () async {
      final rig = _Rig(publicPosts: 30);
      final provider = CommunityArtDiscoveryProvider(pageSize: 12);
      await provider.refresh(rig.sources);
      final last = provider.allItems.last;
      bool onlyLast(ArtDiscoveryItem item) => item.key == last.key;

      expect(provider.items.map((i) => i.key), isNot(contains(last.key)));
      expect(provider.visibleItems(onlyLast).map((i) => i.key), [last.key],
          reason: 'the filter runs before the page is cut');
      expect(provider.hasMoreMatching(onlyLast), isFalse);
    });

    test('Load more pages through the matches only', () async {
      final rig = _Rig(publicPosts: 40);
      final provider = CommunityArtDiscoveryProvider(pageSize: 5);
      await provider.refresh(rig.sources);
      // Every second entry matches: 20 matches in 40 entries.
      final keys = provider.allItems.map((i) => i.key).toList();
      bool even(ArtDiscoveryItem item) => keys.indexOf(item.key).isEven;

      expect(provider.visibleItems(even), hasLength(5));
      expect(provider.hasMoreMatching(even), isTrue);
      provider.loadMore();
      expect(provider.visibleItems(even), hasLength(10));
      provider.loadMore();
      provider.loadMore();
      expect(provider.visibleItems(even), hasLength(20));
      expect(provider.hasMoreMatching(even), isFalse);
      // Ranking is stable: matches keep their global order.
      expect(
        provider.visibleItems(even).map((i) => i.key),
        [for (var i = 0; i < keys.length; i += 2) keys[i]],
      );
    });

    test('no match is an empty page, not a stuck Load more', () async {
      final rig = _Rig(publicPosts: 30);
      final provider = CommunityArtDiscoveryProvider(pageSize: 12);
      await provider.refresh(rig.sources);
      bool none(ArtDiscoveryItem item) => false;
      expect(provider.visibleItems(none), isEmpty);
      expect(provider.hasMoreMatching(none), isFalse);
    });

    test('without a filter nothing changes', () async {
      final rig = _Rig(publicPosts: 30);
      final provider = CommunityArtDiscoveryProvider(pageSize: 12);
      await provider.refresh(rig.sources);
      expect(provider.visibleItems(null), provider.items);
      expect(provider.hasMoreMatching(null), provider.hasMore);
    });
  });

  test('a deleted post leaves the feed and does not return on refresh',
      () async {
    final rig = _Rig(publicPosts: 3);
    final interactions = _HeldInteractionRead();
    final provider = CommunityArtDiscoveryProvider(interactions: interactions);
    addTearDown(provider.dispose);
    addTearDown(interactions.dispose);

    final refresh = provider.refresh(rig.sources);
    await interactions.started.future;
    provider.removePost('pub-1');
    interactions.release.complete();
    await refresh;

    expect(provider.allItems.any((i) => i.id == 'pub-1'), isFalse);
    expect(provider.allItems.any((i) => i.id == 'pub-0'), isTrue);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-1'), isFalse);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-0'), isTrue);
    provider.removePost('pub-0');
    expect(provider.allItems.any((i) => i.id == 'pub-0'), isFalse);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-0'), isFalse);
    expect(provider.allItems.any((i) => i.id == 'pub-2'), isTrue);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-2'), isTrue);
    await provider.refresh(rig.sources);
    expect(provider.allItems.any((i) => i.id == 'pub-1'), isFalse);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-1'), isFalse);
    expect(provider.allItems.any((i) => i.id == 'pub-0'), isFalse);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-0'), isFalse);
    expect(provider.allItems.any((i) => i.id == 'pub-2'), isTrue);
    expect(provider.visibleItems(null).any((i) => i.id == 'pub-2'), isTrue);
  });

  test('a newer refresh supersedes a slower older one', () async {
    final slowStarted = Completer<void>();
    final slow = Completer<List<CommunityPost>>();
    var call = 0;
    final base = _Rig(publicPosts: 1).sources;
    final sources = ArtDiscoverySources(
      artFeed: base.artFeed,
      publicPosts: ({int limit = 30}) {
        call += 1;
        if (call == 1) {
          slowStarted.complete();
          return slow.future;
        }
        return Future.value([_post('fresh')]);
      },
      artworks: base.artworks,
      exhibitions: base.exhibitions,
      signals: base.signals,
      selectedArea: base.selectedArea,
      mapCenter: base.mapCenter,
      deviceLocation: base.deviceLocation,
      savedLocation: base.savedLocation,
      saveLocation: base.saveLocation,
      now: base.now,
    );
    final provider = CommunityArtDiscoveryProvider();
    final first = provider.refresh(sources);
    await slowStarted.future;
    await provider.refresh(sources);
    slow.complete([_post('stale')]);
    await first;
    expect(provider.allItems.map((i) => i.id), ['fresh']);
  });
}
