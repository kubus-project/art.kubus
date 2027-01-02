import 'dart:async';

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/block_list_service.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/widgets/home/home_parts.dart'
    show HomeLink, HomeMessage;
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../support/semantics_tree.dart';

final DateTime _now = DateTime.utc(2026, 10, 11, 12);

CommunityPost _post(int i) => CommunityPost(
      id: 'p$i',
      authorIdentityData: ProfileIdentityData.fromIdentityPayload({
        'author': {
          'displayName': 'w$i',
          'username': 'w$i',
          'walletAddress': 'w$i',
        }
      }, fallbackLabel: 'x'),
      content: 'post number $i',
      timestamp: _now.subtract(Duration(minutes: i)),
    );

ArtDiscoverySources _sources(
  int count, {
  List<Artwork> artworks = const [],
  List<Exhibition> exhibitions = const [],
  Future<List<CommunityPost>> Function()? posts,
}) =>
    ArtDiscoverySources(
      artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
      publicPosts: ({int limit = 30}) async => posts != null
          ? await posts()
          : [for (var i = 0; i < count; i++) _post(i)],
      artworks: () async => artworks,
      exhibitions: (location, radius) async => exhibitions,
      signals: () async => ArtDiscoverySignals.none,
      selectedArea: () => null,
      mapCenter: () => null,
      deviceLocation: ({required bool prompt}) async => null,
      savedLocation: () async => null,
      saveLocation: (l) async {},
      now: () => _now,
    );

Future<CommunityArtDiscoveryProvider> _pump(
  WidgetTester tester, {
  bool Function(ArtDiscoveryItem item)? Function(
    CommunityArtDiscoveryProvider provider,
  )? matchesFor,
  bool Function(ArtDiscoveryItem item)? matches,
  List<Artwork> artworks = const [],
  Size physicalSize = const Size(900, 3000),
  double devicePixelRatio = 1,
  ArtDiscoverySources? sources,
  Future<void> Function()? onRefresh,
  bool waitForLoad = true,
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  final provider = CommunityArtDiscoveryProvider(pageSize: 12);
  final load = provider.refresh(sources ?? _sources(40, artworks: artworks));
  if (waitForLoad) await load;
  await tester.pumpWidget(
    ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
      value: provider,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CommunityArtDiscoveryFeed(
            postBuilder: (context, post) =>
                SizedBox(height: 24, child: Text(post.content)),
            onRefresh: onRefresh ?? () async {},
            onUseMyLocation: () async {},
            matches: matchesFor?.call(provider) ?? matches,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return provider;
}

void main() {
  testWidgets('Art feed waits for block-list Retry before loading posts', (
    tester,
  ) async {
    AccountIdentity.setAccountKey('art-discovery-block-read');
    var blockReads = 0;
    BlockListService().setReadAccountSetOverrideForTesting((_) async {
      blockReads++;
      if (blockReads == 1) throw StateError('store unavailable');
      return <String>{};
    });
    addTearDown(() {
      BlockListService().setReadAccountSetOverrideForTesting(null);
      AccountIdentity.setAccountKey('');
    });
    var postReads = 0;
    final provider = CommunityArtDiscoveryProvider(pageSize: 12);
    addTearDown(provider.dispose);
    final sources = _sources(0, posts: () async {
      postReads++;
      return [_post(1)];
    });
    await provider.refresh(sources);
    await tester.pumpWidget(
      ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
        value: provider,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CommunityArtDiscoveryFeed(
              postBuilder: (context, post) => Text(post.content),
              onRefresh: () => provider.refresh(sources),
              onUseMyLocation: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text('post number 1'), findsNothing);
    expect(postReads, 0,
        reason: 'public posts wait behind the block-list read');

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();

    expect(blockReads, 2);
    expect(postReads, 1);
    expect(find.text('post number 1'), findsOneWidget);
  });

  testWidgets('discovery artwork cover decode follows physical card width', (
    tester,
  ) async {
    await _pump(
      tester,
      artworks: [
        Artwork(
          id: 'discovery-artwork',
          title: 'Light study',
          artist: 'Mira',
          description: '',
          imageUrl: 'https://cdn.example.com/discovery-artwork.png',
          position: const LatLng(0, 0),
          rewards: 0,
          createdAt: _now,
        ),
      ],
      physicalSize: const Size(1170, 2532),
      devicePixelRatio: 3,
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    final resized = image.image as ResizeImage;
    // The wall's tile is taller than wide, so the one decode bound is the
    // tile's height, at the screen's pixels.
    final drawn = tester.getSize(find.byType(Image));
    expect(drawn.height, greaterThan(drawn.width));
    expect(resized.width, isNull);
    expect(resized.height, (drawn.height * 3).ceil());
    expect(resized.height, lessThanOrEqualTo(360 * 3));
  });

  testWidgets(
    'Art works lead in ArtworkWall, credited to the artist, with no For you '
    'line on the work',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        physicalSize: const Size(390, 844),
        // Alone in the feed: an old work ranks below a page of new posts.
        sources: _sources(
          0,
          artworks: [
            Artwork(
              id: 'discovery-artwork',
              title: 'Light study',
              artist: 'Mira',
              description: '',
              imageUrl: 'https://cdn.example.com/discovery-artwork.png',
              position: const LatLng(0, 0),
              rewards: 0,
              createdAt: _now.subtract(const Duration(days: 400)),
            ),
          ],
        ),
      );

      final wall = tester.widget<ArtworkWall>(find.byType(ArtworkWall));
      expect(wall.items, hasLength(1));
      expect(wall.items.single.id, 'discovery-artwork');
      expect(wall.items.single.credit, 'Mira');
      expect(find.text('Light study'), findsOneWidget);
      expect(find.text('Mira'), findsOneWidget);
      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      expect(find.text(l10n.communityArtDiscoveryReasonForYou), findsNothing);
      expectSpokenButton(tester, 'Light study, Mira');
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('a work without a picture uses its ArtworkWall drawing', (
    tester,
  ) async {
    await _pump(
      tester,
      physicalSize: const Size(390, 844),
      sources: _sources(
        0,
        artworks: [
          Artwork(
            id: 'drawing-work',
            title: 'Quiet room',
            artist: '',
            description: '',
            imageUrl: '',
            position: const LatLng(0, 0),
            rewards: 0,
            createdAt: _now.subtract(const Duration(days: 400)),
          ),
        ],
      ),
    );
    final wall = tester.widget<ArtworkWall>(find.byType(ArtworkWall));
    expect(wall.items.single.imageUrl, isNull);
    expect(
      find.byKey(const ValueKey('artwork-wall-drawing:drawing-work:light')),
      findsOneWidget,
    );
    expect(find.text('Quiet room'), findsOneWidget);
    expect(find.text(''), findsNothing);
  });

  testWidgets('artworks lead the wall, then ranked exhibition and post rows', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Artwork artwork(String id, String title, String artist) => Artwork(
          id: id,
          title: title,
          artist: artist,
          description: '',
          imageUrl: 'https://cdn.example.com/$id.png',
          position: const LatLng(0, 0),
          rewards: 0,
          createdAt: _now,
        );
    final starts = DateTime(2026, 10, 5, 12);
    final ends = DateTime(2026, 11, 5, 12);
    final exhibition = Exhibition(
      id: 'show-1',
      title: 'River rooms',
      status: 'published',
      coverUrl: 'https://cdn.example.com/show.png',
      locationName: 'Cukrarna',
      startsAt: starts,
      endsAt: ends,
    );
    final provider = await _pump(
      tester,
      physicalSize: const Size(900, 2000),
      sources: _sources(
        0,
        artworks: [
          artwork('a1', 'Light study', 'Mira'),
          artwork('a2', 'Wall notes', ' '),
        ],
        exhibitions: [exhibition],
        posts: () async => [_post(0)],
      ),
    );
    final dates = MaterialLocalizations.of(
      tester.element(find.byType(Scaffold)),
    );
    expectSpokenButton(tester, 'Light study, Mira');
    expectSpokenButton(tester, 'Wall notes');
    final exhibitionNode = spokenNodes(
      tester,
    ).singleWhere((node) => node.label.contains('River rooms'));
    expect(exhibitionNode.label, contains(dates.formatMediumDate(starts)));
    expect(exhibitionNode.label, contains(dates.formatMediumDate(ends)));
    expect(exhibitionNode.label, contains('Cukrarna'));
    final wall = tester.getRect(find.byType(ArtworkWall));
    final exhibitionRow = tester.getRect(find.text('River rooms'));
    final postRow = tester.getRect(find.text('post number 0'));
    expect(wall.left, postRow.left);
    expect(exhibitionRow.top, greaterThanOrEqualTo(wall.bottom));
    expect(postRow.top, greaterThanOrEqualTo(wall.bottom));
    final rowItems = provider.items
        .where((item) => item.kind != ArtDiscoveryKind.artwork)
        .toList(growable: false);
    expect(rowItems, hasLength(2));
    final rowRects = [
      for (final item in rowItems)
        tester.getRect(
          find.text(
            item.kind == ArtDiscoveryKind.post
                ? item.post!.content
                : item.exhibition!.title,
          ),
        ),
    ];
    expect(rowRects[0].top, lessThan(rowRects[1].top));
    expect(
      spokenNodes(tester).where((n) => n.label.contains('Light study')),
      hasLength(1),
    );
    semantics.dispose();
  });

  testWidgets('the only match, ranked last, is shown and needs no paging', (
    tester,
  ) async {
    final provider = await _pump(
      tester,
      matchesFor: (p) {
        final lastKey = p.allItems.last.key;
        return (item) => item.key == lastKey;
      },
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final last = provider.allItems.last;
    expect(
      provider.items.map((i) => i.key),
      isNot(contains(last.key)),
      reason: 'it is beyond the first page of 12',
    );
    expect(find.text(last.post!.content), findsOneWidget);
    expect(find.text(l10n.communityArtDiscoveryLoadMore), findsNothing);
  });

  testWidgets('a search finds an artwork below the first ranked page', (
    tester,
  ) async {
    final artworks = [
      for (var index = 0; index < 18; index++)
        Artwork(
          id: 'ranked-work-$index',
          title: 'Ranked work $index',
          artist: 'Artist $index',
          description: '',
          imageUrl: '',
          position: const LatLng(0, 0),
          rewards: 0,
          createdAt: _now.subtract(const Duration(days: 400)),
        ),
    ];
    final provider = await _pump(
      tester,
      sources: _sources(0, artworks: artworks),
      matchesFor: (p) {
        final lastArtwork = p.allItems.last.artwork!;
        return (item) => item.artwork?.id == lastArtwork.id;
      },
    );

    final lastArtwork = provider.allItems.last.artwork!;
    expect(
      provider.items.map((item) => item.id),
      isNot(contains(lastArtwork.id)),
    );
    expect(find.text(lastArtwork.title), findsOneWidget);
  });

  testWidgets('Show more reveals the next ranked works page', (tester) async {
    final artworks = [
      for (var index = 0; index < 15; index++)
        Artwork(
          id: 'paged-work-$index',
          title: 'Paged work $index',
          artist: 'Artist $index',
          description: '',
          imageUrl: '',
          position: const LatLng(0, 0),
          rewards: 0,
          createdAt: _now.subtract(const Duration(days: 400)),
        ),
    ];
    final provider = await _pump(
      tester,
      sources: _sources(0, artworks: artworks),
      matches: (item) => item.kind == ArtDiscoveryKind.artwork,
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;

    expect(
      tester.widget<ArtworkWall>(find.byType(ArtworkWall)).items,
      hasLength(12),
    );
    expect(find.text(l10n.communityArtDiscoveryLoadMore), findsOneWidget);
    await tester.tap(find.text(l10n.communityArtDiscoveryLoadMore));
    await tester.pump();

    expect(
      provider.visibleItems((item) => item.kind == ArtDiscoveryKind.artwork),
      hasLength(15),
    );
    expect(
      tester.widget<ArtworkWall>(find.byType(ArtworkWall)).items,
      hasLength(15),
    );
    expect(find.text(l10n.communityArtDiscoveryLoadMore), findsNothing);
  });

  testWidgets('more matches than one page still offer Load more', (
    tester,
  ) async {
    final provider = await _pump(
      tester,
      matches: (item) => item.post!.content.contains('post'),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(provider.visibleItems((i) => true), hasLength(12));
    expect(find.text(l10n.communityArtDiscoveryLoadMore), findsOneWidget);
  });

  testWidgets('the Art feed\'s Show more is an underlined family link', (
    tester,
  ) async {
    await _pump(tester, matches: (item) => item.post!.content.contains('post'));
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final link = find.ancestor(
      of: find.text(l10n.communityArtDiscoveryLoadMore),
      matching: find.byType(HomeLink),
    );
    expect(link, findsOneWidget);
    expect(
      tester.widget<HomeLink>(link).label,
      l10n.communityArtDiscoveryLoadMore,
    );
    final text = find.descendant(
      of: link,
      matching: find.text(l10n.communityArtDiscoveryLoadMore),
    );
    final style = tester.widget<Text>(text).style!;
    expect(style.color, KubusColorRoles.of(tester.element(text)).active);
    expect(style.decoration, TextDecoration.underline);
  });

  testWidgets('a failed read shows one common Retry; empty follows success', (
    tester,
  ) async {
    for (final failed in <bool>[true, false]) {
      var refreshes = 0;
      final provider = await _pump(
        tester,
        physicalSize: const Size(390, 844),
        sources: _sources(
          0,
          posts: failed ? () async => throw Exception('down') : null,
        ),
        onRefresh: () async => refreshes++,
      );
      expect(provider.error != null, failed);
      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      expect(find.byType(HomeMessage), findsOneWidget);
      if (failed) {
        expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsOneWidget);
        expect(find.text(l10n.communityArtDiscoveryErrorTitle), findsNothing);
        // Nothing else stands beside the message: no area line, no empty text.
        expect(find.text(l10n.communityArtDiscoveryEmptyTitle), findsNothing);
        expect(find.byType(ArtworkWall), findsNothing);
        final shown = tester
            .widgetList<Text>(find.descendant(
              of: find.byType(CommunityArtDiscoveryFeed),
              matching: find.byType(Text),
            ))
            .map((text) => text.data ?? text.textSpan?.toPlainText())
            .toSet();
        expect(shown, {l10n.commonDidNotLoad, l10n.commonRetry});
      } else {
        expect(find.text(l10n.communityArtDiscoveryEmptyTitle), findsOneWidget);
        expect(find.text(l10n.commonRefresh), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsNothing);
      }
      final label = failed ? l10n.commonRetry : l10n.commonRefresh;
      await tester.tap(find.text(label));
      await tester.pump();
      expect(refreshes, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'the Art feed loads with square marks in the active colour, as a fixed '
    'square and not a strip',
    (tester) async {
      final posts = Completer<List<CommunityPost>>();
      final provider = await _pump(
        tester,
        physicalSize: const Size(390, 844),
        sources: _sources(0, posts: () => posts.future),
        waitForLoad: false,
      );
      expect(provider.loading, isTrue);
      final loading = find.byType(InlineLoading);
      expect(loading, findsOneWidget);
      final size = tester.getSize(loading);
      expect(size.width, size.height);
      expect(size.width, lessThanOrEqualTo(48));
      expect(
        tester.widget<InlineLoading>(loading).color,
        KubusColorRoles.of(tester.element(loading)).active,
      );
      final clip = find.descendant(
        of: loading,
        matching: find.byType(ClipRRect),
      );
      expect(clip, findsOneWidget);
      expect(tester.widget<ClipRRect>(clip).borderRadius, BorderRadius.zero);
      posts.complete(const <CommunityPost>[]);
      await tester.pump();
    },
  );

  testWidgets('a search with no match says so instead of going blank', (
    tester,
  ) async {
    await _pump(tester, matches: (item) => false);
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.commonNoResultsFound), findsOneWidget);
    expect(find.text(l10n.communityArtDiscoveryLoadMore), findsNothing);
  });

  testWidgets(
    'tapping an exhibition inside the desktop shell stays in the shell',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final pushed = <Widget>[];
      final provider = CommunityArtDiscoveryProvider(pageSize: 12);
      final sources = ArtDiscoverySources(
        artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
        publicPosts: ({int limit = 30}) async => const <CommunityPost>[],
        artworks: () async => const <Artwork>[],
        exhibitions: (location, radius) async => [
          Exhibition(
            id: 'ex-1',
            title: 'Harbour light',
            status: 'published',
            createdAt: _now.subtract(const Duration(days: 3)),
          ),
        ],
        signals: () async => ArtDiscoverySignals.none,
        selectedArea: () => null,
        mapCenter: () => null,
        deviceLocation: ({required bool prompt}) async => null,
        savedLocation: () async => null,
        saveLocation: (l) async {},
        now: () => _now,
      );
      await provider.refresh(sources);
      expect(provider.allItems, hasLength(1));

      await tester.pumpWidget(
        ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
          value: provider,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DesktopShellScope(
              pushScreen: pushed.add,
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Scaffold(
                body: CommunityArtDiscoveryFeed(
                  postBuilder: (context, post) => const SizedBox(),
                  onRefresh: () async {},
                  onUseMyLocation: () async {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Harbour light'));
      await tester.pump();

      expect(pushed, hasLength(1));
      expect(pushed.single, isA<DesktopSubScreen>());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(
        navigator.canPop(),
        isFalse,
        reason: 'no route was pushed over the shell',
      );
    },
  );

  testWidgets('a keyboard activation opens the artwork by its stable id', (
    tester,
  ) async {
    final semanticsHandle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = CommunityArtDiscoveryProvider(pageSize: 12);
    addTearDown(provider.dispose);
    await provider.refresh(
      _sources(
        0,
        artworks: [
          Artwork(
            id: 'stable-artwork-id',
            title: 'Stable work',
            artist: 'Mira',
            description: '',
            imageUrl: '',
            position: const LatLng(0, 0),
            rewards: 0,
            createdAt: _now.subtract(const Duration(days: 400)),
          ),
        ],
      ),
    );
    final artworkProvider = ArtworkProvider();
    addTearDown(artworkProvider.dispose);
    final pushed = <Widget>[];

    await tester.pumpWidget(
      ChangeNotifierProvider<ArtworkProvider>.value(
        value: artworkProvider,
        child: ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
          value: provider,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DesktopShellScope(
              pushScreen: pushed.add,
              popScreen: () {},
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {Widget? content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Scaffold(
                body: CommunityArtDiscoveryFeed(
                  postBuilder: (context, post) => Text(post.content),
                  onRefresh: () async {},
                  onUseMyLocation: () async {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final semanticsNode = tester.getSemantics(
      find.bySemanticsLabel('Stable work, Mira'),
    );
    expect(semanticsNode.label, 'Stable work, Mira');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(pushed, hasLength(1));
    final page = pushed.single as DesktopSubScreen;
    expect(page.child, isA<DesktopArtworkDetailScreen>());
    expect(
      (page.child as DesktopArtworkDetailScreen).artworkId,
      'stable-artwork-id',
    );
    semanticsHandle.dispose();
  });
}
