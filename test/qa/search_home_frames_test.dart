import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/services/settings_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/signed_in_profile.dart';

/// Opt-in frames: set QA_SEARCH_SHOTS to a folder. QA_SEARCH_ONLY, a list of
/// names, keeps the run to the frames of the states that changed.
final _out = Platform.environment['QA_SEARCH_SHOTS'];
final _only = Platform.environment['QA_SEARCH_ONLY']?.split(',').toSet();

/// A visitor whose position is known.
class _Here extends WalkingNavigationProvider {
  @override
  LatLng? get currentPosition => const LatLng(46.05, 14.5);
}

/// Three works a short walk away.
class _Near extends _History {
  @override
  List<Artwork> get artworks => [
        for (final id in const ['a1', 'a2', 'a3']) getArtworkById(id)
      ];
  @override
  List<Artwork> getArtworksNear(LatLng location,
          {double radiusMeters = 1000}) =>
      [
        for (final id in const ['a1', 'a2', 'a3']) getArtworkById(id)
      ];
  @override
  Future<Set<String>> fetchArtworksByIds(Iterable<String> artworkIds,
          {void Function()? onReadFailure}) async =>
      {};
  @override
  Artwork getArtworkById(String id) => super
      .getArtworkById(id)!
      .copyWith(position: const LatLng(46.051, 14.501), isPublic: true);
}

/// One row kept from an earlier read, while the newest read failed.
class _StaleLately extends RecentActivityProvider {
  int refreshes = 0;
  @override
  bool get isLoading => false;
  @override
  String? get error => 'activity read failed';
  @override
  List<RecentActivity> get activities => [
        RecentActivity(
            id: 'kept',
            category: ActivityCategory.comment,
            title: 'Kept from before',
            description: '',
            timestamp: DateTime.now(),
            isRead: true)
      ];
  @override
  Future<void> refresh({bool force = false}) async {
    if (force) refreshes++;
  }
}

/// Home's two public reads: one event today and two posts.
void _homeContent({Set<String> failing = const {}}) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day, 18);
  BackendApiService().setHttpClient(MockClient((request) async {
    final path = request.url.path;
    if (failing.any(path.startsWith)) {
      return http.Response('{"success":false}', 500);
    }
    final Object data = path == '/api/profiles/artists/list'
        ? [
            for (final (id, name) in const [
              ('u1', 'Maja Novak'),
              ('u2', 'Ana Kovač')
            ])
              {'id': id, 'isArtist': true, 'displayName': name}
          ]
        : path == '/api/stats/platform/global'
            ? {
                'entityType': 'platform',
                'entityId': 'global',
                'scope': 'public',
                'counters': {
                  'artworks': 128,
                  'arEnabledArtworks': 12,
                  'posts': 342,
                  'groups': 9,
                }
              }
            : path == '/api/events'
                ? {
                    'events': [
                      {
                        'id': 'e1',
                        'title': 'A walk by the river',
                        'status': 'published',
                        'startsAt': start.toIso8601String(),
                        'endsAt': start
                            .add(const Duration(hours: 2))
                            .toIso8601String(),
                        'locationName': 'Cukrarna',
                      }
                    ]
                  }
                : path == '/api/community/posts'
                    ? [
                        for (final (id, text) in const [
                          ('p1', 'The river wall is painted again.'),
                          ('p2', 'Open studio on Friday evening.')
                        ])
                          {
                            'id': id,
                            'content': text,
                            'createdAt': now.toIso8601String(),
                            'author': {'id': 'u1', 'displayName': 'Maja Novak'},
                          }
                      ]
                    : const <Object>[];
    return http.Response.bytes(
        utf8.encode(jsonEncode({'success': true, 'data': data})), 200,
        headers: const {'content-type': 'application/json; charset=utf-8'});
  }));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
}

/// The server answering with nothing.
/// Every read succeeds and holds nothing, each in its own shape.
void _nothing() {
  BackendApiService().setHttpClient(MockClient((request) async => http.Response(
      request.url.path == '/api/stats/platform/global'
          ? '{"success":true,"data":{"entityType":"platform",'
              '"entityId":"global","scope":"public","counters":{}}}'
          : '{"success":true,"data":[]}',
      200,
      headers: const {'content-type': 'application/json'})));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
}

const _hits = [
  KubusSearchResult(
      label: 'Riverside mural',
      kind: KubusSearchResultKind.artwork,
      id: 'a1',
      detail: 'Ana Kovač'),
  KubusSearchResult(
      label: 'Mural at dusk, a long name that has to wrap on a phone',
      kind: KubusSearchResultKind.artwork,
      id: 'a2'),
  KubusSearchResult(
      label: 'Ana Kovač', kind: KubusSearchResultKind.profile, id: 'p1'),
  KubusSearchResult(
      label: 'Cukrarna',
      kind: KubusSearchResultKind.institution,
      id: 'i1',
      detail: 'Poljanski nasip 40'),
  KubusSearchResult(
      label: 'Winter walk',
      kind: KubusSearchResultKind.event,
      id: 'e1',
      detail: 'Ljubljana'),
  KubusSearchResult(
      label: 'Winter light',
      kind: KubusSearchResultKind.exhibition,
      id: 'x1',
      detail: 'Cukrarna'),
];

enum _State { results, loading, empty, failed }

class _Service extends HomeSearchService {
  _Service(this.state);
  final _State state;

  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) async {
    if (state == _State.loading) {
      await Future<void>.delayed(const Duration(seconds: 20));
    }
    failed = state == _State.failed;
    if (failed && config.scope != KubusSearchScope.home) {
      throw MapSearchFailure(_hits.take(2).toList());
    }
    return switch (state) {
      _State.results => _hits,
      _State.failed => _hits.take(2).toList(),
      _ => const [],
    };
  }
}

class _Saved extends SavedItemsProvider {
  final _works = [
    for (final (id, title) in [('a1', 'River notes'), ('a2', 'Field of light')])
      SavedItemRecord(
          type: SavedItemType.artwork,
          id: id,
          savedAt: DateTime(2026, 12, 18, 14, 30),
          title: title),
  ];
  final _events = [
    SavedItemRecord(
        type: SavedItemType.event,
        id: 'e1',
        savedAt: DateTime(2026, 12, 18, 14, 30),
        title: 'Evening walk'),
  ];
  @override
  bool isCollectionSaved(String collectionId) => collectionId == 'c1';
  @override
  List<SavedItemRecord> get savedArtworkItems => _works;
  @override
  int get savedArtworksCount => _works.length;
  @override
  List<SavedItemRecord> get savedEventItems => _events;
  @override
  int get savedEventsCount => _events.length;
  @override
  int get totalSavedCount => _works.length + _events.length;
  @override
  DateTime? get mostRecentSave => DateTime(2026, 12, 18, 14, 30);
}

/// The same saved things, held as one list as the real provider holds them.
class _SavedFull extends _Saved {
  @override
  List<SavedItemRecord> getSavedItems({SavedItemType? type}) => [
        for (final record in [..._works, ..._events])
          if (type == null || record.type == type) record,
      ];
}

/// A history whose works cannot be fetched.
class _Unresolved extends ArtworkProvider {
  @override
  bool get historyLoaded => true;
  @override
  Future<void> ensureHistoryLoaded() async {}
  @override
  List<ViewHistoryEntry> get viewHistoryEntries =>
      [ViewHistoryEntry(artworkId: 'gone', viewedAt: DateTime(2026, 12, 1))];
}

class _History extends ArtworkProvider {
  @override
  bool get historyLoaded => true;
  @override
  Future<void> ensureHistoryLoaded() async {}
  @override
  List<ViewHistoryEntry> get viewHistoryEntries => [
        ViewHistoryEntry(
            artworkId: 'a1', viewedAt: DateTime.now(), markerId: 'M24'),
        ViewHistoryEntry(artworkId: 'a2', viewedAt: DateTime.now()),
        ViewHistoryEntry(artworkId: 'a3', viewedAt: DateTime(2026, 12, 1)),
      ];
  @override
  Artwork? getArtworkById(String id) => Artwork(
      id: id,
      walletAddress: 'w',
      title: const {
        'a1': 'River notes',
        'a2': 'Field of light',
        'a3': 'After rain, a long name that has to wrap on a phone'
      }[id]!,
      artist: 'Ana Kovač',
      description: '',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime(2026));
}

List<ChangeNotifierProvider> _records() => [
      ChangeNotifierProvider<ArtworkProvider>(create: (_) => _History()),
      ChangeNotifierProvider<SavedItemsProvider>(create: (_) => _Saved()),
    ];

/// One collection with works that have no picture, as most seeds have.
class _CollectionApi implements BackendApiService {
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) async => {
        'id': collectionId,
        'name': 'River lights',
        'description': 'Studies along the Ljubljanica.',
        'wallet_address': 'w',
        'is_public': true,
        'artwork_count': 6,
        'artworks': [
          for (final (i, title) in const [
            'River notes',
            'Field of light',
            'Blue hour',
            'Passage',
            'After rain, a long name that has to wrap on a phone',
            'The crossing'
          ].indexed)
            {'id': 'w$i', 'title': title, 'artistName': 'Maja Novak'},
        ],
      };

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Both panels of Follow could not be read.
class _BothFailed extends HomeFollowingProvider {
  _BothFailed() : super(followingEnabled: true);
  @override
  HomeFollowingState<CommunityPost> get posts =>
      const HomeFollowingState(HomeFollowingStatus.failure);
  @override
  HomeFollowingState<FollowedInstitutionEventDto> get events =>
      const HomeFollowingState(HomeFollowingStatus.failure);
}

/// One followed post kept from an earlier read, while both newest reads failed.
class _StaleFollow extends _BothFailed {
  int refreshes = 0;
  @override
  HomeFollowingState<CommunityPost> get posts =>
      HomeFollowingState(HomeFollowingStatus.failure, items: [
        CommunityPost(
            id: 'kept-post',
            authorIdentityData: ProfileIdentityData.fromCompactAuthor(
                const {'displayName': 'Maja Novak', 'username': 'maja'},
                fallbackLabel: 'x'),
            content: 'Kept followed post',
            timestamp: DateTime.now())
      ]);
  @override
  Future<void> refresh() async => refreshes++;
}

List<ChangeNotifierProvider> _collections() => [
      ChangeNotifierProvider<CollectionsProvider>(
          create: (_) => CollectionsProvider(api: _CollectionApi())),
    ];

/// A collection read that never answers, or fails.
class _ReadApi implements BackendApiService {
  _ReadApi(this.read);
  final Future<Map<String, dynamic>> Function() read;
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) => read();
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The saved items sync of a signed-in account, unanswered or failed.
class _SavedRead extends SavedItemsRepository {
  _SavedRead(this.read);
  final Future<SavedItemsPage> Function() read;
  @override
  Future<bool> hasBackendSession() async => true;
  @override
  Future<SavedItemsPage> loadBackendItems(
          {SavedItemType? type, int limit = 50, String? cursor}) =>
      read();
}

class _Invites implements CollabApi {
  _Invites(this.failure);
  final Object failure;
  @override
  String? getAuthToken() => 'token';
  @override
  Future<List<CollabInvite>> listMyCollabInvites() async => throw failure;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No invitations at all.
class _NoInvites extends _Invites {
  _NoInvites() : super(StateError('unused'));
  @override
  Future<List<CollabInvite>> listMyCollabInvites() async => const [];
}

/// The server answering badly, and no network at all.
const _troubles = ['failed', 'offline'];

void _trouble(String kind) {
  addTearDown(PublicFallbackService().resetForTesting);
  BackendApiService().setHttpClient(MockClient((request) async {
    if (kind == 'offline') throw http.ClientException('offline', request.url);
    return http.Response('{"success":false}', 500,
        headers: const {'content-type': 'application/json'});
  }));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (_out == null || (_only != null && !_only!.contains(name))) return;
  final layer =
      tester.binding.rootElement!.renderObject!.debugLayer! as OffsetLayer;
  final bounds = tester.binding.rootElement!.renderObject!.paintBounds;
  await tester.runAsync(() async {
    final image = await layer.toImage(bounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$_out/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _surface(WidgetTester tester, Widget child,
    {required Size size,
    String lang = 'en',
    Brightness brightness = Brightness.light,
    double scale = 1,
    bool signedIn = false,
    List<ChangeNotifierProvider> extra = const []}) async {
  SharedPreferences.setMockInitialValues({});
  StatsApiService.resetCacheForTesting();
  final prior = FlutterError.onError;
  await pumpProductSurface(tester,
      child: child,
      size: size,
      locale: Locale(lang),
      brightness: brightness,
      textScale: scale,
      profileProvider: signedIn ? signedInProfile(accountId: 'fixture') : null,
      extraProviders: extra);
  FlutterError.onError = prior;
}

void main() {
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    // The one clean-up of old records runs outside the fake clock, or every
    // later read of the block list would wait for it.
    SharedPreferences.setMockInitialValues({});
    await AccountIdentity.adoptLegacyRecords('first-account');
  });
  // A session read left in an earlier test's clock would hold this test's.
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null);
  });

  final shots = [
    (const Size(390, 844), 'en', Brightness.light, 1.0),
    (const Size(390, 844), 'sl', Brightness.dark, 1.0),
    (const Size(320, 700), 'sl', Brightness.light, 2.0),
    (const Size(1440, 900), 'en', Brightness.light, 1.0),
    (const Size(900, 900), 'en', Brightness.light, 1.0),
    (const Size(2400, 1350), 'en', Brightness.light, 1.0),
  ];

  for (final (size, lang, brightness, scale) in shots) {
    final tag = '${size.width.toInt()}-$lang-${brightness.name}'
        '${scale == 1 ? '' : '-text2'}';
    for (final state in _State.values) {
      testWidgets('home search ${state.name} $tag', (tester) async {
        await _surface(
            tester,
            Scaffold(
                body: HomeSearch(
                    service: _Service(state), select: (_) {}, close: () {})),
            size: size,
            lang: lang,
            brightness: brightness,
            scale: scale);
        await tester.enterText(find.byType(TextField), 'mural');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 100));
        await _shot(tester, 'home-search-${state.name}-$tag');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 5));
      }, skip: _out == null);

      testWidgets('dropdown ${state.name} $tag', (tester) async {
        final controller = KubusSearchController(
            config: const KubusSearchConfig(
                scope: KubusSearchScope.community, limit: 12),
            searchService: _Service(state));
        addTearDown(controller.dispose);
        await _surface(
            tester,
            Scaffold(
              body: Stack(fit: StackFit.expand, children: [
                Positioned(
                  left: 21,
                  top: 21,
                  width: size.width < 560 ? size.width - 42 : 520,
                  child: Builder(builder: (context) {
                    final l = AppLocalizations.of(context)!;
                    return KubusGeneralSearch(
                        controller: controller,
                        hintText: l.commonSearch,
                        semanticsLabel: l.commonSearch);
                  }),
                ),
                Builder(builder: (context) {
                  final l = AppLocalizations.of(context)!;
                  return KubusSearchResultsOverlay(
                      controller: controller,
                      maxHeight: 640,
                      minCharsHint: l.mapSearchMinCharsHint,
                      onResultTap: (_) {});
                }),
              ]),
            ),
            size: size,
            lang: lang,
            brightness: brightness,
            scale: scale);
        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'mural');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await _shot(tester, 'dropdown-${state.name}-$tag');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 5));
      }, skip: _out == null);
    }

    // The viewer's own pages: with records and without.
    for (final full in [false, true]) {
      final kind = full ? 'full' : 'empty';
      final own = <String, Widget>{
        'saved': const SavedItemsScreen(),
        'history': const ViewHistoryScreen(),
        if (!full) 'invites': const InvitesInboxScreen(),
        if (!full) 'home': const HomeScreen(),
      };
      for (final page in own.entries) {
        if (size.width >= 900) break;
        testWidgets('page ${page.key} $kind $tag', (tester) async {
          await _surface(tester, page.value,
              size: size,
              lang: lang,
              brightness: brightness,
              scale: scale,
              extra: full ? _records() : const []);
          await _pumps(tester);
          await _shot(tester, 'page-${page.key}-$kind-$tag');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(minutes: 5));
        }, skip: _out == null);
      }
    }

    if (scale == 2) {
      testWidgets('page saved tall $tag', (tester) async {
        await _surface(tester, const SavedItemsScreen(),
            size: const Size(320, 1800),
            lang: lang,
            scale: scale,
            extra: _records());
        await _pumps(tester);
        await _shot(tester, 'page-saved-tall-$tag');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 5));
      }, skip: _out == null);
    }

    for (final kind in _troubles) {
      for (final page in <String, Widget>{
        'home': const HomeScreen(),
        'saved': const SavedItemsScreen(),
        'history': const ViewHistoryScreen(),
        'invites': const InvitesInboxScreen(),
        'collection': const CollectionDetailScreen(collectionId: 'c1'),
      }.entries) {
        testWidgets('page ${page.key} $kind $tag', (tester) async {
          _trouble(kind);
          final failure = kind == 'offline'
              ? http.ClientException('offline')
              : const BackendApiRequestException(
                  statusCode: 500, path: '/api/collab/invites');
          await _surface(tester, page.value,
              size: size,
              lang: lang,
              brightness: brightness,
              scale: scale,
              extra: [
                if (page.key == 'saved')
                  ChangeNotifierProvider<SavedItemsProvider>(
                      create: (_) => _Saved()),
                if (page.key == 'history')
                  ChangeNotifierProvider<ArtworkProvider>(
                      create: (_) => _Unresolved()),
                if (page.key == 'invites')
                  ChangeNotifierProvider<CollabProvider>(
                      create: (_) => CollabProvider(api: _Invites(failure))),
              ]);
          await _pumps(tester);
          await _shot(tester, 'page-${page.key}-$kind-$tag');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(minutes: 5));
        }, skip: _out == null);
      }
    }

    // A collection with its works, as a phone page.
    if (size.width < 900) {
      testWidgets('page collection full $tag', (tester) async {
        await _surface(tester, const CollectionDetailScreen(collectionId: 'c1'),
            size: Size(size.width, 1900),
            lang: lang,
            brightness: brightness,
            scale: scale,
            extra: _collections());
        await _pumps(tester);
        await _shot(tester, 'page-collection-full-$tag');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(minutes: 5));
      }, skip: _out == null);
    }

    if (size.width >= 900) {
      final pages = <String, Widget Function(BuildContext)>{
        'invites': (_) => const InvitesInboxScreen(embedded: true),
        'saved': (_) => const SavedItemsScreen(embedded: true),
        'history': (context) => DesktopSubScreen(
            title: AppLocalizations.of(context)!.profileMenuViewHistoryTitle,
            child: const ViewHistoryScreen(embedded: true)),
        'home': (_) => const HomeScreen(),
        'collection': (_) => const DesktopSubScreen(
            title: 'River lights',
            child: CollectionDetailScreen(collectionId: 'c1', embedded: true)),
      };
      for (final page in pages.entries) {
        testWidgets('frame ${page.key} $tag', (tester) async {
          final links = DeepLinkProvider();
          addTearDown(links.dispose);
          await _surface(tester, const DesktopShell(),
              signedIn: page.key == 'history',
              size: size,
              lang: lang,
              brightness: brightness,
              extra: [
                ChangeNotifierProvider.value(value: links),
                ..._records(),
                ..._collections()
              ]);
          if (page.key == 'history') {
            await tester.tap(find.byKey(const Key('island_profile')));
            await _pumps(tester);
          }
          if (page.key != 'home') {
            final context = tester.element(find.byType(DesktopShellFrame));
            tester
                .widget<DesktopShellScope>(find.byType(DesktopShellScope))
                .pushScreen(page.value(context));
          }
          await _pumps(tester);
          await _shot(tester, 'frame-${page.key}-$tag');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(minutes: 5));
        }, skip: _out == null);
      }
    }
  }

  // The states changed by the lead's last repairs.
  final repaired = [
    (const Size(390, 844), 'en', Brightness.light),
    (const Size(390, 844), 'sl', Brightness.dark),
    (const Size(1440, 900), 'en', Brightness.light),
  ];
  for (final (size, lang, brightness) in repaired) {
    final tag = '${size.width.toInt()}-$lang-${brightness.name}';
    testWidgets('home full $tag', (tester) async {
      _homeContent();
      final wide = size.width >= 900;
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      await _surface(tester, wide ? const DesktopShell() : const HomeScreen(),
          size: Size(size.width, wide ? 2200 : 2800),
          lang: lang,
          brightness: brightness,
          extra: [
            ChangeNotifierProvider.value(value: links),
            ChangeNotifierProvider<ArtworkProvider>(create: (_) => _Near()),
            ChangeNotifierProvider<WalkingNavigationProvider>(
                create: (_) => _Here()),
          ]);
      await _pumps(tester);
      // Read at the top: the lists build only what is near the window.
      expect(find.text('River notes'), findsWidgets);
      expect(find.text('A walk by the river'), findsWidgets);
      final feed = find.text(
          AppLocalizations.of(tester.element(find.byType(HomeScreen)))!
              .commonFeed);
      await tester.ensureVisible(feed);
      await tester.tap(feed);
      await _pumps(tester);
      expect(find.textContaining('The river wall'), findsWidgets);
      expect(find.textContaining('Open studio on Friday'), findsWidgets);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
      await _pumps(tester);
      await _shot(tester, 'page-home-full-$tag');
      await _close(tester);
    }, skip: _out == null);
  }

  for (final (size, lang, brightness) in repaired) {
    final tag = '${size.width.toInt()}-$lang-${brightness.name}';
    final wide = size.width >= 900;
    for (final signedIn in [false, true]) {
      testWidgets(
          'works already near stay when everything else failed '
          '${signedIn ? 'signed in' : 'guest'} $tag', (tester) async {
        _trouble('failed');
        final links = DeepLinkProvider();
        addTearDown(links.dispose);
        final lately = _StaleLately();
        addTearDown(lately.dispose);
        final follow = _StaleFollow();
        addTearDown(follow.dispose);
        await _surface(tester, wide ? const DesktopShell() : const HomeScreen(),
            size: Size(size.width, wide ? 2200 : 2400),
            lang: lang,
            brightness: brightness,
            signedIn: signedIn,
            extra: [
              ChangeNotifierProvider.value(value: links),
              ChangeNotifierProvider<ArtworkProvider>(create: (_) => _Near()),
              ChangeNotifierProvider<WalkingNavigationProvider>(
                  create: (_) => _Here()),
              if (signedIn)
                ChangeNotifierProvider<RecentActivityProvider>.value(
                    value: lately),
              if (signedIn)
                ChangeNotifierProvider<HomeFollowingProvider>.value(
                    value: follow),
            ]);
        // The desktop panels retry before they give up.
        await _settle(tester);
        final l = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
        expect(find.byType(HomeNear), findsOneWidget);
        if (signedIn) {
          expect(find.textContaining('Kept from before', findRichText: true),
              findsWidgets);
          expect(find.textContaining('Kept followed post', findRichText: true),
              findsWidgets);
        }
        expect(find.text(l.commonDidNotLoad), findsOneWidget);
        expect(find.text(l.commonRetry), findsOneWidget);
        if (!signedIn) {
          // Under the first word that did not load, with the works kept.
          expect(
              find.ancestor(
                  of: find.text(l.commonDidNotLoad),
                  matching: find.byWidgetPredicate(
                      (w) => w is HomeChapter && w.title == l.homeBoardNear)),
              findsOneWidget);
        }
        if (signedIn) {
          // The one Retry reads Lately and Follow again too.
          final before = lately.refreshes;
          final followed = follow.refreshes;
          await tester.tap(find.text(l.commonRetry));
          expect(lately.refreshes, before + 1);
          expect(follow.refreshes, followed + 1);
          await _pumps(tester);
        }
        await _shot(
            tester, 'page-home-partial-${signedIn ? 'account' : 'guest'}-$tag');
        await _close(tester);
        await PublicFallbackService().resetForTesting();
      });
    }
    for (final kind in ['empty', 'failed', 'offline']) {
      testWidgets('home says $kind $tag', (tester) async {
        kind == 'empty' ? _nothing() : _trouble(kind);
        final links = DeepLinkProvider();
        addTearDown(links.dispose);
        await _surface(tester, wide ? const DesktopShell() : const HomeScreen(),
            size: Size(size.width, wide ? 2200 : 2400),
            lang: lang,
            brightness: brightness,
            extra: [
              ChangeNotifierProvider.value(value: links),
              ChangeNotifierProvider<WalkingNavigationProvider>(
                  create: (_) => _Here()),
            ]);
        await _pumps(tester);
        final l = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
        expect(find.text(l.homeNearEmpty),
            kind == 'empty' ? findsOneWidget : findsNothing);
        expect(find.text(l.homeBoardNoEvents),
            kind == 'empty' ? findsOneWidget : findsNothing);
        // R61.5: everything that did not load is said once.
        expect(find.text(l.commonDidNotLoad),
            kind == 'failed' ? findsOneWidget : findsNothing);
        expect(find.text(l.commonOffline),
            kind == 'offline' ? findsOneWidget : findsNothing);
        expect(find.text(l.commonRetry),
            kind == 'empty' ? findsNothing : findsOneWidget);
        await _shot(tester, 'page-home-$kind-$tag');
        await _close(tester);
        // The unreachable server starts a health timer.
        await PublicFallbackService().resetForTesting();
      });
    }
  }

  testWidgets('saved end', (tester) async {
    await _surface(tester, const SavedItemsScreen(),
        size: const Size(390, 844), extra: _records());
    await _pumps(tester);
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await _pumps(tester);
    }
    await _shot(tester, 'page-saved-end-390-en-light');
    await _close(tester);
  }, skip: _out == null);

  testWidgets('collection saved', (tester) async {
    await _surface(tester, const CollectionDetailScreen(collectionId: 'c1'),
        size: const Size(390, 844),
        extra: [
          ..._collections(),
          ChangeNotifierProvider<SavedItemsProvider>(create: (_) => _Saved()),
        ]);
    await _pumps(tester);
    // The labelled button of the other records (29 December, point 6a): the
    // word and the filled bookmark say it.
    final button = find.byTooltip('Saved');
    expect(find.descendant(of: button, matching: find.text('Saved')),
        findsOneWidget);
    final icon = find.descendant(of: button, matching: find.byType(KubusIcon));
    expect(tester.widget<KubusIcon>(icon).glyph, KubusGlyph.bookmark(true));
    await _shot(tester, 'page-collection-saved-390-en-light');
    await _close(tester);
  });

  group('review 2', () {
    for (final (tag, width, lang, brightness) in const [
      ('390-en-light', 390.0, 'en', Brightness.light),
      ('390-sl-dark', 390.0, 'sl', Brightness.dark),
      ('1440-en-light', 1440.0, 'en', Brightness.light),
    ]) {
      final wide = width >= 900;
      Future<void> home(WidgetTester tester,
          {HomeFollowingProvider? follows}) async {
        final links = DeepLinkProvider();
        addTearDown(links.dispose);
        await _surface(tester, wide ? const DesktopShell() : const HomeScreen(),
            size: Size(width, wide ? 2400 : 3000),
            lang: lang,
            brightness: brightness,
            signedIn: follows != null,
            extra: [
              ChangeNotifierProvider.value(value: links),
              if (follows != null)
                ChangeNotifierProvider<HomeFollowingProvider>.value(
                    value: follows),
              ChangeNotifierProvider<WalkingNavigationProvider>(
                  create: (_) => _Here()),
            ]);
        await _settle(tester);
      }

      testWidgets('guest you $tag', (tester) async {
        _homeContent();
        await home(tester);
        await _shot(tester, 'guest-you-$tag');
        await _close(tester);
      }, skip: _out == null);

      testWidgets('private collection $tag', (tester) async {
        await _surface(tester, const CollectionDetailScreen(collectionId: 'c1'),
            size: Size(width, wide ? 900 : 844),
            lang: lang,
            brightness: brightness,
            extra: [
              ChangeNotifierProvider<CollectionsProvider>(
                  create: (_) => CollectionsProvider(
                      api: _ReadApi(() async =>
                          throw const BackendApiRequestException(
                              statusCode: 403, path: '/api/collections/c1')))),
            ]);
        await _pumps(tester);
        await _shot(tester, 'collection-private-$tag');
        await _close(tester);
      }, skip: _out == null);

      testWidgets('follow both failed $tag', (tester) async {
        _homeContent();
        await home(tester, follows: _BothFailed());
        final l = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
        expect(
            find.descendant(
                of: find.byType(HomeFollow),
                matching: find.text(l.commonDidNotLoad)),
            findsOneWidget);
        await tester.ensureVisible(find.byType(HomeFollow));
        await _pumps(tester);
        await _shot(tester, 'follow-both-failed-$tag');
        await _close(tester);
      }, skip: _out == null);

      testWidgets('destructive dialog $tag', (tester) async {
        await _surface(tester, const SavedItemsScreen(),
            size: Size(width, wide ? 900 : 844),
            lang: lang,
            brightness: brightness,
            extra: _records());
        await _pumps(tester);
        await _shot(tester, 'saved-clear-link-$tag');
        final l =
            AppLocalizations.of(tester.element(find.byType(SavedItemsScreen)))!;
        await tester.tap(find.text(l.savedItemsClearAllDialogAction));
        await _pumps(tester);
        await _shot(tester, 'saved-clear-dialog-$tag');
        await _close(tester);
      }, skip: _out == null);
    }
  });

  group('repairs', _repairs);
  group('review 3', _review3);
  group('drawn geometry', _drawnGeometry);
}

/// One work of the history is in memory; the read of the others failed.
class _PartHistory extends _History {
  @override
  Artwork? getArtworkById(String id) =>
      id == 'a1' ? super.getArtworkById(id) : null;
  @override
  Future<Set<String>> fetchArtworksByIds(Iterable<String> artworkIds,
      {void Function()? onReadFailure}) async {
    onReadFailure?.call();
    return artworkIds.toSet();
  }
}

void _review3() {
  for (final (width, lang, brightness) in [
    (390.0, 'en', Brightness.light),
    (390.0, 'sl', Brightness.dark),
    (1440.0, 'en', Brightness.light),
    (1440.0, 'sl', Brightness.dark),
  ]) {
    final tag = '${width.toInt()}-$lang-${brightness.name}';
    final wide = width >= 900;

    testWidgets('home without a wallet, follows failed $tag', (tester) async {
      _homeContent();
      final links = DeepLinkProvider();
      addTearDown(links.dispose);
      await _surface(tester, wide ? const DesktopShell() : const HomeScreen(),
          size: Size(width, wide ? 2200 : 2800),
          lang: lang,
          brightness: brightness,
          signedIn: true,
          extra: [
            ChangeNotifierProvider.value(value: links),
            ChangeNotifierProvider<HomeFollowingProvider>(
                create: (_) => _BothFailed()),
            ChangeNotifierProvider<WalkingNavigationProvider>(
                create: (_) => _Here()),
          ]);
      await _pumps(tester);
      final l = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
      expect(find.text(l.homeFollowGuest), findsNothing);
      expect(find.text(l.homeNumbersNotCounted), findsOneWidget);
      await _shot(tester, 'review3-home-$tag');
      await _close(tester);
    }, skip: _out == null);

    testWidgets('history, part not read $tag', (tester) async {
      await _surface(tester, const ViewHistoryScreen(),
          size: Size(width, wide ? 900 : 844),
          lang: lang,
          brightness: brightness,
          extra: [
            ChangeNotifierProvider<ArtworkProvider>(
                create: (_) => _PartHistory()),
          ]);
      await _pumps(tester);
      await _shot(tester, 'review3-history-$tag');
      await _close(tester);
    }, skip: _out == null);

    if (wide) {
      testWidgets('desktop home search $tag', (tester) async {
        _homeContent();
        final links = DeepLinkProvider();
        addTearDown(links.dispose);
        await _surface(tester, const DesktopShell(),
            size: Size(width, 900),
            lang: lang,
            brightness: brightness,
            extra: [ChangeNotifierProvider.value(value: links)]);
        await _pumps(tester);
        await tester.tap(find.byKey(const Key('desktop-home-search-field')));
        await _pumps(tester);
        await tester.enterText(find.byType(TextField), 'river');
        await _pumps(tester);
        await _shot(tester, 'review3-search-$tag');
        await _close(tester);
      }, skip: _out == null);
    }
  }
}

Future<DesktopShellScope> _shell(WidgetTester tester) async {
  final links = DeepLinkProvider();
  addTearDown(links.dispose);
  await _surface(tester, const DesktopShell(),
      signedIn: true,
      size: const Size(1440, 900),
      extra: [
        ChangeNotifierProvider.value(value: links),
        ..._records(),
        ..._collections(),
        ChangeNotifierProvider<WalkingNavigationProvider>(
            create: (_) => _Here()),
        ChangeNotifierProvider<CollabProvider>(
            create: (_) => CollabProvider(api: _NoInvites())),
      ]);
  await _pumps(tester);
  return tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 5));
}

/// The panels' reads retry before they give up.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 3));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  }
  await _pumps(tester);
}

Future<AppLocalizations> _home(WidgetTester tester, Size size,
    {bool works = true}) async {
  final links = DeepLinkProvider();
  addTearDown(links.dispose);
  await _surface(
      tester, size.width >= 900 ? const DesktopShell() : const HomeScreen(),
      size: size,
      extra: [
        ChangeNotifierProvider.value(value: links),
        if (works)
          ChangeNotifierProvider<ArtworkProvider>(create: (_) => _Near()),
        ChangeNotifierProvider<WalkingNavigationProvider>(
            create: (_) => _Here()),
      ]);
  await _settle(tester);
  return AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
}

Finder _inPanels(String text) =>
    find.descendant(of: find.byType(HomePanels), matching: find.text(text));

/// The measured corrections of the redrawn desktop pages (screens-1, 1440x900).
void _drawnGeometry() {
  testWidgets('Home: picture from the corner and the action', (tester) async {
    _homeContent();
    await _home(tester, const Size(1440, 900));
    final photo = find.byKey(const Key('desktop-home-lead-photo'));
    final look = find.byKey(const Key('desktop-home-take-a-look'));
    expect(tester.getTopLeft(photo), Offset.zero);
    expect(tester.getSize(photo).width, 899);
    expect(tester.getSize(look), const Size(234, 55));
    expect(tester.getTopLeft(look).dx, 920);
    await _shot(tester, 'home-1440x900');
    await _close(tester);
  });

  testWidgets('Collection: picture from the corner, wall on the record line',
      (tester) async {
    _nothing();
    final shell = await _shell(tester);
    shell.pushScreen(const DesktopSubScreen(
        title: 'River lights',
        child: CollectionDetailScreen(collectionId: 'c1', embedded: true)));
    await _pumps(tester);
    expect(
        tester.getTopLeft(
            find.byKey(const ValueKey<String>('collection-opening-c1'))),
        Offset.zero);
    expect(tester.getTopLeft(find.byType(ArtworkWall)).dx, 419);
    await _shot(tester, 'collection-1440x900');
    await _close(tester);
  });

  testWidgets('Saved with works and with nothing, as drawn', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SettingsService.showAnimals.value = true;
    await SettingsService.loadShowAnimals();
    for (final empty in [false, true]) {
      _nothing();
      await _surface(tester, const DesktopShell(),
          size: const Size(1440, 900),
          signedIn: true,
          extra: [
            ChangeNotifierProvider<DeepLinkProvider>(
                create: (_) => DeepLinkProvider()),
            ChangeNotifierProvider<SavedItemsProvider>(
                create: (_) => empty ? SavedItemsProvider() : _SavedFull()),
          ]);
      await _pumps(tester);
      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope).first)
          .pushScreen(const SavedItemsScreen(embedded: true));
      await _pumps(tester);
      if (empty) {
        // The cat is an asset; it decodes outside the fake clock.
        // Sitting or mid-blink, it is the same cat in the same place.
        final kiwi = find.byWidgetPredicate((widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage)
                .assetName
                .startsWith('assets/gang/kiwi-'));
        expect(kiwi, findsOneWidget);
        await tester.runAsync(() => precacheImage(
            tester.widget<Image>(kiwi).image, tester.element(kiwi)));
        await tester.pump();
        debugPrint('P23 kiwi ${tester.getRect(kiwi)}');
        expect(tester.getSize(kiwi).width, 224);
      }
      await _shot(
          tester, empty ? 'saved-empty-1440x900' : 'saved-works-1440x900');
      await _close(tester);
    }
  });

  testWidgets('Saved: filters on the wall line, 13 apart, Clear all right',
      (tester) async {
    _nothing();
    final shell = await _shell(tester);
    shell.pushScreen(const SavedItemsScreen(embedded: true));
    await _pumps(tester);
    Finder filter(int i) => find.byKey(ValueKey<String>('saved-filter-$i'));
    expect(tester.getTopLeft(filter(0)).dx, closeTo(500.3, 0.5));
    for (var i = 1; i < 5; i++) {
      expect(
          tester.getTopLeft(filter(i)).dx -
              tester.getTopRight(filter(i - 1)).dx,
          closeTo(13, 0.5));
    }
    final l =
        AppLocalizations.of(tester.element(find.byType(DesktopShellFrame)))!;
    expect(tester.getTopRight(find.text(l.savedItemsClearAllDialogAction)).dx,
        greaterThan(1300));
    await _shot(tester, 'saved-1440x900');
    await _close(tester);
  });

  testWidgets('an empty page: cube, sentence beside it, 234 px action',
      (tester) async {
    _nothing();
    final shell = await _shell(tester);
    shell.pushScreen(const InvitesInboxScreen(embedded: true));
    await _pumps(tester);
    final cube = find.byKey(const ValueKey<String>('kubus-empty-open-cube'));
    expect(tester.getSize(cube), const Size(437, 437));
    // The cube's ink as drawn: 459 to 816.
    expect(tester.getCenter(cube).dx, closeTo(637, 1.5));
    final l =
        AppLocalizations.of(tester.element(find.byType(DesktopShellFrame)))!;
    final sentence = tester.getTopLeft(find.text(l.collabEmptyTitle));
    expect(sentence.dx, closeTo(920, 1));
    final action = find.ancestor(
        of: find.text(l.collabEmptyAction), matching: find.byType(HomeLink));
    expect(tester.getSize(action).width, KubusEmptyState.actionWidth);
    expect(tester.getTopLeft(action).dx, sentence.dx);
    debugPrint('P23 empty cube ${tester.getRect(cube)} sentence $sentence '
        'action ${tester.getRect(action)}');
    await _shot(tester, 'invites-empty-1440x900');
    await _close(tester);
  });

  testWidgets('an empty page on a phone: the cube in the middle',
      (tester) async {
    _nothing();
    await _surface(tester, const InvitesInboxScreen(),
        size: const Size(390, 844),
        signedIn: true,
        extra: [
          ChangeNotifierProvider<CollabProvider>(
              create: (_) => CollabProvider(api: _NoInvites())),
        ]);
    await _pumps(tester);
    final cube = find.byKey(const ValueKey<String>('kubus-empty-open-cube'));
    expect(tester.getSize(cube), const Size(254, 254));
    expect(tester.getCenter(cube).dx, 195);
    await _shot(tester, 'invites-empty-390x844');
    await _close(tester);
  });
}

void _repairs() {
  for (final size in const [Size(390, 2800), Size(1440, 3400)]) {
    testWidgets('the feed ends in one way to the community ${size.width}',
        (tester) async {
      _homeContent();
      final l = await _home(tester, size);
      // A guest's You has no tabs: under its sentence stands the feed with a
      // name of its own, for these are other people's posts.
      expect(find.byType(HomeTabs), findsNothing);
      expect(
          find.widgetWithText(HomeHeading, l.commonFeed, skipOffstage: false),
          findsOneWidget);
      final post = find.textContaining('Open studio on Friday');
      final explore = find.text(l.homeExploreCommunity);
      final feedLinks = find.descendant(
          of: find.byType(HomeFeed), matching: find.byType(HomeLink));
      expect(feedLinks, findsOneWidget);
      expect(find.descendant(of: feedLinks, matching: explore), findsOneWidget);
      expect(tester.getTopLeft(feedLinks).dx, tester.getTopLeft(post).dx);
      expect(
          tester
              .getTopLeft(
                  find.descendant(of: feedLinks, matching: find.byType(Text)))
              .dx,
          tester.getTopLeft(post).dx);
      await _close(tester);
    });

    testWidgets('the link under the events stands on the line ${size.width}',
        (tester) async {
      _homeContent();
      final l = await _home(tester, size);
      final onMap = find.descendant(
          of: find.byType(HomeProgramme),
          matching: find.text(l.homeBoardOnMap));
      expect(tester.getTopLeft(onMap).dx,
          tester.getTopLeft(find.byType(HomeProgramme)).dx);
      await _close(tester);
    });
  }

  for (final size in const [Size(390, 2800), Size(1440, 2200)]) {
    for (final kind in ['failed', 'offline']) {
      testWidgets('everything $kind is said once ${size.width}',
          (tester) async {
        _trouble(kind);
        final l = await _home(tester, size, works: false);
        final line = kind == 'offline' ? l.commonOffline : l.commonDidNotLoad;
        expect(find.text(line), findsOneWidget);
        expect(find.text(l.commonRetry), findsOneWidget);
        expect(find.byType(HomeProgrammeChapter), findsNothing);
        expect(find.byType(HomeFollow), findsOneWidget);
        // "You." stays; a guest's has no tabs (review 2, finding 9).
        expect(find.byType(HomeTabs), findsNothing);
        expect(find.text(l.homeGuestNotCounted), findsOneWidget);
        // No name stands over a feed that has nothing to say.
        expect(find.text(l.commonFeed, skipOffstage: false), findsNothing);
        // The one Retry reloads everything.
        await PublicFallbackService().resetForTesting();
        _homeContent();
        await tester.tap(find.text(l.commonRetry));
        await _settle(tester);
        expect(find.text(line), findsNothing);
        expect(find.text('A walk by the river'), findsWidgets);
        // Other people's posts carry their own name under "You.".
        expect(find.text(l.commonFeed, skipOffstage: false), findsOneWidget);
        await _close(tester);
        await PublicFallbackService().resetForTesting();
      });
    }

    testWidgets('nothing counted is one short line ${size.width}',
        (tester) async {
      _nothing();
      final l = await _home(tester, size, works: false);
      // A guest is told no count (review 2, finding 9).
      expect(find.text(l.homeNothingCounted), findsNothing);
      expect(find.text(l.homeGuestNotCounted), findsOneWidget);
      expect(find.text(l.homeNoStatsAvailableDescription), findsNothing);
      expect(find.text(l.homeNoRecentActivityDescription), findsNothing);
      expect(find.text(l.homeBoardLately), findsNothing);
      await _close(tester);
    });
  }

  // Tall enough for the list to build the links at its end.
  for (final size in const [Size(390, 3600), Size(1440, 4000)]) {
    testWidgets('rows without an icon start on the heading ${size.width}',
        (tester) async {
      _homeContent();
      final l = await _home(tester, size);
      expect(find.text(l.navigationScreenExploreMap), findsNothing);
      for (final (heading, row) in [
        (l.homeQuickActionsTitle, l.homeIntroExploreMapAction),
        (l.supportSectionTitle, l.supportMethodKofi),
      ]) {
        expect(tester.getTopLeft(find.text(row)).dx,
            tester.getTopLeft(find.text(heading)).dx,
            reason: row);
        expect(
            tester
                .getSize(find.ancestor(
                    of: find.text(row), matching: find.byType(HomeRow)))
                .height,
            greaterThanOrEqualTo(48));
      }
      await _close(tester);
    });
  }

  testWidgets('three failed panels share one line and one retry',
      (tester) async {
    _homeContent(failing: {
      '/api/stats/',
      '/api/profiles/artists',
      '/api/community/art-feed',
      '/api/artworks',
    });
    final l = await _home(tester, const Size(1440, 2200), works: false);
    expect(_inPanels(l.commonDidNotLoad), findsOneWidget);
    expect(_inPanels(l.commonRetry), findsOneWidget);
    for (final title in [
      l.homeBoardTrending,
      l.homeBoardTop,
      l.homeBoardPlatform
    ]) {
      expect(_inPanels(title), findsNothing);
    }
    await _close(tester);
    await PublicFallbackService().resetForTesting();
  });

  testWidgets('one failed panel keeps its own retry', (tester) async {
    _homeContent(failing: {'/api/stats/'});
    final l = await _home(tester, const Size(1440, 2200));
    expect(_inPanels(l.homeBoardTrending), findsOneWidget);
    expect(_inPanels(l.homeBoardTop), findsOneWidget);
    expect(_inPanels(l.homeBoardPlatform), findsOneWidget);
    expect(_inPanels(l.commonDidNotLoad), findsOneWidget);
    expect(_inPanels(l.commonRetry), findsOneWidget);
    await _shot(tester, 'page-home-one-failed-1440-en-light');
    await _close(tester);
  });

  testWidgets('a panel that is only empty is left out', (tester) async {
    _nothing();
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    await _surface(tester, const DesktopShell(),
        size: const Size(1440, 2200),
        extra: [ChangeNotifierProvider.value(value: links)]);
    await _pumps(tester);
    final l = AppLocalizations.of(tester.element(find.byType(HomeScreen)))!;
    expect(_inPanels(l.homeBoardTrending), findsNothing);
    expect(_inPanels(l.homeBoardTop), findsNothing);
    expect(_inPanels(l.homeBoardPlatform), findsNothing);
    expect(_inPanels(l.commonDidNotLoad), findsNothing);
    expect(_inPanels(l.commonNotAvailable), findsNothing);
    await _close(tester);
  });

  testWidgets('the collection text stands under its labelled Save',
      (tester) async {
    await _surface(tester, const CollectionDetailScreen(collectionId: 'c1'),
        size: const Size(390, 844), extra: _collections());
    await _pumps(tester);
    final save = find.byKey(const ValueKey<String>('collection-save-action'));
    final gap =
        tester.getTopLeft(find.text('Studies along the Ljubljanica.')).dy -
            tester.getBottomLeft(save).dy;
    debugPrint('DBG gap $gap');
    expect(gap, closeTo(21, .5));
    await _close(tester);
  });

  testWidgets('desktop: the five pages start on the line of Home',
      (tester) async {
    _nothing();
    final shell = await _shell(tester);
    final context = tester.element(find.byType(DesktopShellFrame));
    final l = AppLocalizations.of(context)!;
    // Nearby stands under the opening, so it is read once scrolled to.
    await tester.scrollUntilVisible(find.text(l.homeNearEmpty), 300,
        scrollable: find
            .descendant(
                of: find.byType(HomeScreen), matching: find.byType(Scrollable))
            .first);
    final line = tester.getTopLeft(find.text(l.homeNearEmpty)).dx;
    final pages = <String, (Widget, Finder)>{
      // Nobody is invited here, so the page shows the one empty state, whose
      // cube starts on the content line. Saved starts with its filters.
      'invites': (
        const InvitesInboxScreen(embedded: true),
        find.byType(KubusEmptyState)
      ),
      'saved': (
        const SavedItemsScreen(embedded: true),
        find.byKey(const ValueKey<String>('saved-filter-0'))
      ),
      'history': (
        DesktopSubScreen(
            title: l.viewHistoryHeading,
            child: const ViewHistoryScreen(embedded: true)),
        find.text(l.homeBoardToday)
      ),
      'collection': (
        const DesktopSubScreen(
            title: 'River lights',
            child: CollectionDetailScreen(collectionId: 'c1', embedded: true)),
        find.byType(ArtworkWall)
      ),
    };
    final starts = <String, double>{};
    for (final page in pages.entries) {
      shell.pushScreen(page.value.$1);
      await _pumps(tester);
      starts[page.key] = tester.getTopLeft(page.value.$2).dx;
      shell.popScreen();
      await _pumps(tester);
    }
    // The collection is a drawn record page: its wall stands on the record
    // line of collection-d, one column left of the list pages.
    expect(starts, {
      for (final page in pages.keys) page: line,
      'collection': 419.0,
    });
    await _close(tester);
  });

  testWidgets('history opened from the profile lights the profile',
      (tester) async {
    _nothing();
    final shell = await _shell(tester);
    await tester.tap(find.byKey(const Key('island_profile')));
    await _pumps(tester);
    shell.pushScreen(const DesktopSubScreen(
        title: 'History', child: ViewHistoryScreen(embedded: true)));
    await _pumps(tester);
    expect(
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .selected,
        {KubusPlace.profile});
    await _close(tester);
  });

  testWidgets('a search without results offers the map on the full page only',
      (tester) async {
    for (final full in [true, false]) {
      final controller = KubusSearchController(
          config: const KubusSearchConfig(
              scope: KubusSearchScope.community, limit: 12),
          searchService: _Service(_State.empty));
      addTearDown(controller.dispose);
      await _surface(
          tester,
          Scaffold(
              body: full
                  ? HomeSearch(
                      service: _Service(_State.empty),
                      select: (_) {},
                      close: () {})
                  : Stack(fit: StackFit.expand, children: [
                      Positioned(
                          left: 21,
                          top: 21,
                          width: 348,
                          child: KubusGeneralSearch(
                              controller: controller,
                              hintText: 'Search',
                              semanticsLabel: 'Search')),
                      KubusSearchResultsOverlay(
                          controller: controller,
                          maxHeight: 640,
                          minCharsHint: '',
                          onResultTap: (_) {}),
                    ])),
          size: const Size(390, 844));
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'mural');
      await _pumps(tester);
      final count = full ? findsOneWidget : findsNothing;
      expect(find.text('Try another word, or look around the map.'), count);
      expect(find.text('Open the map'), count);
      expect(find.textContaining('Nothing found'), findsOneWidget);
      await _close(tester);
    }
  });

  // Review 1: the states its repairs changed.
  for (final (size, lang, brightness) in const [
    (Size(390, 844), 'en', Brightness.light),
    (Size(390, 844), 'sl', Brightness.dark),
    (Size(1440, 900), 'en', Brightness.light),
  ]) {
    final tag = '${size.width.toInt()}-$lang-${brightness.name}';
    const down = BackendApiRequestException(
        statusCode: 503, path: '/api/collections/c1');
    const missing = BackendApiRequestException(
        statusCode: 404, path: '/api/collections/c1');
    for (final (name, answer, seeded) in [
      ('saved-syncing', null, false),
      ('saved-sync-failed', down, false),
      ('collection-reading', null, true),
      ('collection-warning', down, true),
      ('collection-gone', missing, true),
    ]) {
      testWidgets('review $name $tag', (tester) async {
        final saved = name.startsWith('saved');
        Future<T> read<T>() =>
            answer == null ? Completer<T>().future : Future<T>.error(answer);
        final collections =
            CollectionsProvider(api: _ReadApi(read<Map<String, dynamic>>));
        if (seeded) {
          collections.seedPublicPresentation(const {
            'id': 'c1',
            'title': 'River lights',
            'itemCount': 12,
          });
        }
        await _surface(
            tester,
            saved
                ? const SavedItemsScreen()
                : const CollectionDetailScreen(collectionId: 'c1'),
            size: size,
            lang: lang,
            brightness: brightness,
            extra: [
              if (saved)
                ChangeNotifierProvider<SavedItemsProvider>(
                    create: (_) => SavedItemsProvider(
                        repository: _SavedRead(read<SavedItemsPage>)))
              else
                ChangeNotifierProvider<CollectionsProvider>(
                    create: (_) => collections),
            ]);
        await _pumps(tester);
        await _shot(tester, 'review-$name-$tag');
        await _close(tester);
      }, skip: _out == null);
    }
  }

  testWidgets('review collection opened outside the shell', (tester) async {
    await _surface(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const CollectionDetailScreen(
                        collectionId: 'c1', embedded: true))),
                child: const Text('open'))),
        size: const Size(1440, 900),
        extra: _collections());
    await tester.tap(find.text('open'));
    await _pumps(tester);
    await _shot(tester, 'review-collection-outside-shell-1440-en-light');
    await _close(tester);
  }, skip: _out == null);
}
