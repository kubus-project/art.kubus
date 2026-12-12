import 'dart:async';

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../support/semantics_tree.dart';

final DateTime _now = DateTime.utc(2026, 10, 11, 12);

CommunityPost _post(int i) => CommunityPost(
      id: 'p$i',
      authorIdentityData: ProfileIdentityData.fromCompactAuthor({
        'displayName': 'w$i',
        'username': 'w$i',
        'walletAddress': 'w$i',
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
  bool flat = false,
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
            flat: flat,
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
    expect(resized.width, greaterThan(0));
    expect(resized.width, lessThanOrEqualTo(1170));
    expect(resized.height, isNull);
  });

  testWidgets(
      'the flat feed draws entries as plain lines: no card, square cover, no '
      'icon or mono caption on the reason', (tester) async {
    final artworks = [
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
    ];
    await _pump(tester, artworks: artworks);
    expect(find.byType(KubusCard), findsOneWidget,
        reason: 'the default look keeps its card (desktop)');
    expect(
      tester.widget<ClipRRect>(find.byType(ClipRRect).first).borderRadius,
      isNot(BorderRadius.zero),
    );

    await _pump(tester, artworks: artworks, flat: true);
    expect(find.byType(KubusCard), findsNothing);
    expect(find.text('Light study'), findsOneWidget);
    expect(find.text('Mira'), findsOneWidget);
    // An entry's title is a list head, 17/600, under the section's own head,
    // 21/800 (contract 4.2), as in Groups.
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    for (final (head, size, weight) in <(String, double, FontWeight)>[
      ('Light study', 17, FontWeight.w600),
      (l10n.communityArtDiscoveryTitle, 21, FontWeight.w800),
    ]) {
      final style = tester.widget<Text>(find.text(head)).style!;
      expect(style.fontSize, size, reason: head);
      expect(style.fontWeight, weight, reason: head);
    }
    for (final clip in tester.widgetList<ClipRRect>(find.byType(ClipRRect))) {
      expect(clip.borderRadius, BorderRadius.zero);
    }
    // The entry still opens its artwork: it is a tappable area.
    expect(
      find.ancestor(
          of: find.text('Light study'), matching: find.byType(InkWell)),
      findsOneWidget,
    );
    // The reason is a plain content line: no icon, no Space Mono, at 15 px
    // like every line of the flat feed (contract 4.2: no text below 15 px).
    final reasons = tester.widgetList<Text>(find.byWidgetPredicate(
        (w) => w is Text && (w.style?.fontSize == 15) && w.maxLines == 1));
    expect(reasons, isNotEmpty);
    for (final reason in reasons) {
      expect(reason.style?.fontFamily ?? '', isNot(contains('Mono')));
    }
    for (final text in tester.widgetList<Text>(find.descendant(
        of: find.byType(CommunityArtDiscoveryFeed),
        matching: find.byType(Text)))) {
      final size = text.style?.fontSize;
      if (size == null) continue;
      expect(size, greaterThanOrEqualTo(15), reason: '"${text.data}"');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an artwork and an exhibition are each read out once, with everything '
      'they show', (tester) async {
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
    for (final flat in <bool>[true, false]) {
      await _pump(
        tester,
        flat: flat,
        sources: _sources(
          0,
          artworks: [
            artwork('a1', 'Light study', 'Mira'),
            artwork('a2', 'Wall notes', ' '),
          ],
          exhibitions: [exhibition],
        ),
      );
      final dates =
          MaterialLocalizations.of(tester.element(find.byType(Scaffold)));
      expectSpokenButton(tester, 'Light study, Mira');
      expectSpokenButton(tester, 'Wall notes');
      expectSpokenButton(
          tester,
          'River rooms, ${dates.formatMediumDate(starts)} \u2013 '
          '${dates.formatMediumDate(ends)}, Cukrarna');
      expect(spokenNodes(tester).where((n) => n.label.contains('Light study')),
          hasLength(1),
          reason: 'flat: $flat');
    }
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

  testWidgets(
      'the flat feed\'s links take the family link colour, as the Feed\'s '
      'other links', (tester) async {
    await _pump(
      tester,
      flat: true,
      matches: (item) => item.post!.content.contains('post'),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final link = find.ancestor(
      of: find.text(l10n.communityArtDiscoveryLoadMore),
      matching: find.byType(TextButton),
    );
    expect(link, findsOneWidget);
    final colour = tester
        .widget<TextButton>(link)
        .style!
        .foregroundColor!
        .resolve(<WidgetState>{});
    expect(colour, KubusColorRoles.of(tester.element(link)).active);
  });

  testWidgets(
      'the flat feed\'s error and empty states are flat, with a square action '
      'link that refreshes; the default keeps its card', (tester) async {
    for (final (failed, flat) in <(bool, bool)>[
      (true, true),
      (false, true),
      (true, false),
      (false, false),
    ]) {
      var refreshes = 0;
      final provider = await _pump(
        tester,
        physicalSize: const Size(390, 844),
        flat: flat,
        sources: _sources(0,
            posts: failed ? () async => throw Exception('down') : null),
        onRefresh: () async => refreshes++,
      );
      expect(provider.error != null, failed);
      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      final state = find.byType(EmptyStateCard);
      expect(state, findsOneWidget);
      expect(
          find.text(failed
              ? l10n.communityArtDiscoveryErrorTitle
              : l10n.communityArtDiscoveryEmptyTitle),
          findsOneWidget);
      final label = failed ? l10n.commonRetry : l10n.commonRefresh;
      final boxes = tester
          .widgetList<DecoratedBox>(
              find.descendant(of: state, matching: find.byType(DecoratedBox)))
          .map((box) => box.decoration)
          .whereType<BoxDecoration>();
      if (!flat) {
        expect(boxes.any((box) => box.border != null), isTrue,
            reason: 'the default look keeps its card (desktop)');
        expect(find.descendant(of: state, matching: find.byType(KubusButton)),
            findsOneWidget);
        continue;
      }
      expect(tester.widget<EmptyStateCard>(state).flat, isTrue);
      for (final box in boxes) {
        expect(box.border, isNull, reason: '$box');
        expect(box.borderRadius ?? BorderRadius.zero, BorderRadius.zero);
      }
      for (final element in find
          .descendant(of: state, matching: find.byType(RichText))
          .evaluate()) {
        if (element.findAncestorWidgetOfExactType<Icon>() != null) continue;
        final text = (element.renderObject! as RenderParagraph).text;
        expect(text.style?.fontSize, greaterThanOrEqualTo(15),
            reason: '"${text.toPlainText()}"');
      }
      expect(find.byType(KubusButton), findsNothing);
      final action = find.widgetWithText(TextButton, label);
      expect(action, findsOneWidget);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(action).width, greaterThanOrEqualTo(48));
      expect(
          tester
              .widget<TextButton>(action)
              .style!
              .shape!
              .resolve(<WidgetState>{}),
          const RoundedRectangleBorder());
      await tester.tap(action);
      await tester.pump();
      expect(refreshes, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'the flat feed loads with square tiles in the active colour, as a fixed '
      'square and not a strip', (tester) async {
    final posts = Completer<List<CommunityPost>>();
    final provider = await _pump(
      tester,
      physicalSize: const Size(390, 844),
      flat: true,
      sources: _sources(0, posts: () => posts.future),
      waitForLoad: false,
    );
    expect(provider.loading, isTrue);
    final loading = find.byType(InlineLoading);
    expect(loading, findsOneWidget);
    final size = tester.getSize(loading);
    expect(size.width, size.height);
    expect(size.width, lessThanOrEqualTo(48));
    expect(tester.widget<InlineLoading>(loading).color,
        KubusColorRoles.of(tester.element(loading)).active);
    final clip = find.descendant(of: loading, matching: find.byType(ClipRRect));
    expect(clip, findsOneWidget);
    expect(tester.widget<ClipRRect>(clip).borderRadius, BorderRadius.zero);
    posts.complete(const <CommunityPost>[]);
    await tester.pump();
  });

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
}
