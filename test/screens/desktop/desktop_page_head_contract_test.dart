import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import '../../support/messages_inbox_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/app_destination.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collections_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/art/collection_detail_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/community_group_creation.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/community/profile_posts_screen.dart';
import 'package:art_kubus/screens/community/profile_screen.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/download_app_screen.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/map_markers/manage_markers_screen.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/screens/web3/artist/artist_analytics.dart';
import 'package:art_kubus/screens/web3/artist/artist_portfolio_screen.dart';
import 'package:art_kubus/screens/web3/artist/artwork_ar_manager_screen.dart';
import 'package:art_kubus/screens/web3/dao/dao_analytics.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/screens/web3/institution/institution_analytics.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/profile_fixtures.dart';
import '../../support/qa_platform_provider.dart';
import '../../support/qa_font_loader.dart';
import '../../support/semantics_tree.dart';
import '../../support/verification_fixtures.dart';

const _show = Exhibition(
    id: 'show',
    title: 'Shared currents',
    description: 'Works on paper from the river valley.');
const _event = KubusEvent(
    id: 'walk',
    title: 'Winter walk',
    description: 'A guided walk past the riverside murals.',
    locationName: 'Ljubljana riverside',
    city: 'Ljubljana',
    country: 'SI');
const _collection = 'Works on paper';
const _gallery = 'River gallery';
const _artist = 'Ana Kovač';

class _AnalyticsConfig extends ConfigProvider {
  @override
  bool get enableAnalytics => true;
}

class _Stats extends StatsProvider {
  @override
  bool get analyticsBuildAvailable => true;
}

class _Collections implements BackendApiService {
  @override
  Future<Map<String, dynamic>> getCollection(String collectionId) async => {
        'id': collectionId,
        'name': _collection,
        'is_public': true,
        'artwork_count': 0,
        'artworks': <dynamic>[],
      };

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoStorageSavedItems extends SavedItemsProvider {
  @override
  Future<void> reconcileVisibleItems(Iterable<SavedItemRecord> items) async {}

  @override
  Future<void> hydrateSavedStatus({
    required SavedItemType type,
    required Iterable<String> ids,
  }) async {}
}

class _SavedInstitutionItems extends _NoStorageSavedItems {
  int count = 1;

  @override
  List<SavedItemRecord> get savedInstitutionItems => [
        if (count > 0)
          SavedItemRecord(
            type: SavedItemType.institution,
            id: 'shell-fixture-institution',
            savedAt: DateTime.utc(2026, 12, 18),
            title: 'Viewport fixture institution',
          ),
      ];

  @override
  int get savedInstitutionsCount => count;

  @override
  int get totalSavedCount => count;

  void clear() {
    count = 0;
    notifyListeners();
  }
}

class _DesktopShellEnvironment extends StatelessWidget {
  const _DesktopShellEnvironment({
    required this.view,
    required this.locale,
    required this.brightness,
  });

  final ui.FlutterView view;
  final ValueNotifier<Locale> locale;
  final ValueNotifier<Brightness> brightness;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([locale, brightness]),
        builder: (context, _) => Localizations.override(
          context: context,
          locale: locale.value,
          child: Theme(
            data: Theme.of(context).copyWith(brightness: brightness.value),
            child: MediaQuery.fromView(
              view: view,
              child: DesktopShell(),
            ),
          ),
        ),
      );
}

/// The comments card loads comments from its initState, and the provider
/// notifies synchronously there. That is outside this test; comments are not
/// part of the title, so the stub keeps them out of the build.
class _QuietArtworkProvider extends ArtworkProvider {
  @override
  Future<void> loadComments(String artworkId, {bool force = false}) async {}

  @override
  Future<void> incrementViewCount(String artworkId) async {}

  @override
  Future<Artwork?> refreshArtworkDetailMetadata(String artworkId) async =>
      getArtworkById(artworkId);
}

Future<http.Response> _fixture(http.Request request) async {
  final data = switch (request.url.path) {
    '/api/institutions' => {
        'institutions': [
          {
            'id': 'venue',
            'name': _gallery,
            'description': 'Exhibitions along the river.',
            'contactEmail': 'info@example.test',
            'website': 'https://example.test',
            'isVerified': true,
            'type': 'gallery',
            'address': 'River lane',
            'latitude': 46.05,
            'longitude': 14.5,
            'imageUrls': <String>[],
            'stats': {
              'totalVisitors': 0,
              'activeEvents': 0,
              'artworkViews': 0,
              'revenue': 0,
              'visitorGrowth': 0,
              'revenueGrowth': 0
            },
            'createdAt': '2026-07-01T10:00:00.000Z'
          }
        ]
      },
    '/api/events' => {
        'data': {'events': <Object>[]}
      },
    '/api/community/posts' => {'data': <Object>[]},
    _ => null,
  };
  if (data == null) return http.Response('{}', 400);
  return http.Response(jsonEncode({'success': true, ...data}), 200,
      headers: {'content-type': 'application/json'});
}

// All thirty audit kinds, including the three conditional narrow destinations.
// A null strip label uses the exact record name. A distinct label exercises
// generic and stale route titles independently of the resolved record.
class _Case {
  const _Case(this.name, this.title, this.page,
      {this.label, this.strip = false});
  final String name, title;
  final Widget page;
  final String? label;
  final bool strip;
}

List<_Case> _cases() => [
      const _Case(
          'ar', 'Riverside mural', ArtworkArManagerScreen(artworkId: 'art-a'),
          label: 'AR'),
      const _Case('event', 'Winter walk',
          EventDetailScreen(eventId: 'walk', initialEvent: _event)),
      const _Case('event-link', 'Winter walk',
          EventDetailScreen(eventId: 'walk', initialEvent: _event),
          label: 'Details'),
      const _Case(
          'exhibition',
          'Shared currents',
          ExhibitionDetailScreen(
              exhibitionId: 'show', initialExhibition: _show)),
      const _Case(
          'exhibition-map',
          'Shared currents',
          ExhibitionDetailScreen(
              exhibitionId: 'show', initialExhibition: _show, embedded: true),
          label: 'Exhibition'),
      const _Case('invites', 'Invites', InvitesInboxScreen(embedded: true),
          strip: true),
      const _Case('saved', 'Saved items', SavedItemsScreen(embedded: true),
          strip: true),
      const _Case('owner', _artist, ProfileScreen(), label: 'Profile'),
      _Case(
          'profile-posts',
          _artist,
          ProfilePostsScreen(
              userId: ProfileFixtures.wallet,
              initialCriticalPackage: ProfileFixtures.critical(),
              displayName: _artist,
              embedded: true),
          label: 'Posts'),
      _Case(
          'group-feed',
          'Ljubljana makers',
          GroupFeedScreen(
              group: CommunityGroupSummary(
                  id: 'group',
                  name: 'Ljubljana makers',
                  description: 'People who make or follow art together.',
                  isPublic: true,
                  ownerWallet: 'owner',
                  memberCount: 214,
                  isMember: false,
                  isOwner: false),
              embedded: true)),
      const _Case('download', 'View in AR', DownloadAppScreen(),
          label: 'Download'),
      const _Case(
          'portfolio', 'Your gallery', ArtistPortfolioScreen(walletAddress: ''),
          label: 'My Gallery'),
      const _Case('shows', 'Exhibitions', ExhibitionListScreen(embedded: true),
          label: 'Exhibitions'),
      const _Case('analytics', 'Artist analytics', ArtistAnalytics(),
          label: 'Analytics'),
      const _Case('dao', 'DAO analytics', DAOAnalytics(embedded: true),
          label: 'Analytics'),
      const _Case('institution-analytics', 'Institution analytics',
          InstitutionAnalytics(),
          label: 'Analytics'),
      const _Case('manager', 'Event Manager', EventManager(embedded: true),
          label: 'Manage events'),
      const _Case('artwork', 'Riverside mural',
          DesktopArtworkDetailScreen(artworkId: 'art-a')),
      const _Case('artwork-link', 'Riverside mural',
          DesktopArtworkDetailScreen(artworkId: 'art-a', showAppBar: true),
          label: 'Details'),
      const _Case('collection', _collection,
          CollectionDetailScreen(collectionId: 'work')),
      const _Case('collection-embedded', _collection,
          CollectionDetailScreen(collectionId: 'work', embedded: true)),
      _Case(
          'post',
          'Post',
          PostDetailScreen(
              post: CommunityPost(
                  id: 'post',
                  authorName: 'Maja Novak',
                  authorUsername: 'maja',
                  content: 'From the atelier.',
                  timestamp: DateTime.utc(2026, 10, 1)))),
      const _Case('institution', _gallery,
          InstitutionDetailScreen(institutionId: 'venue', embedded: true)),
      const _Case(
          'markers', 'Manage markers', ManageMarkersScreen(embedded: true),
          strip: true),
      const _Case('advanced', 'Profile analytics',
          AdvancedAnalyticsScreen(statType: 'Engagement', embedded: true),
          label: 'Analytics'),
      const _Case(
          'settings', 'Settings', DesktopSettingsScreen(embeddedInShell: true)),
      const _Case('history', 'View history', ViewHistoryScreen(embedded: true),
          strip: true),
      const _Case('achievements', 'Badges', AchievementsPage()),
      const _Case(
          'desktop-wallet', 'Connect wallet', DesktopConnectWalletScreen(),
          label: 'Details'),
      const _Case('wallet', 'Connect wallet', ConnectWallet(),
          label: 'Details'),
      const _Case('community', 'Details', DesktopCommunityScreen(),
          strip: true),
      const _Case('messages', 'Messages', MessagesScreen(), label: 'Details'),
      const _Case(
          'compact-art', 'Riverside mural', ArtDetailScreen(artworkId: 'art-a'),
          label: 'Details'),
      _Case(
          'web3',
          'Details',
          Builder(
              builder: (context) => ActivityNavigation.screenFor(
                  context, ResolvedDestination(AppDestination.web3))!),
          strip: true),
    ];

Widget _host(_Case sample, VoidCallback pop, {bool publicView = false}) =>
    DesktopShellScope(
      pushScreen: (_) {},
      popScreen: pop,
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: true,
      isPublicEntityView: publicView,
      child: Builder(
        builder: (context) => Material(
          color: KubusColorRoles.of(context).ground,
          child: DesktopShellFrame(
            fullWidth: DesktopShellFrame.usesRailBack(sample.page),
            island: KubusUprightIslands(
              selected: const {KubusPlace.map},
              onBack: DesktopShellFrame.usesRailBack(sample.page) ? pop : null,
              onPressed: (_) {},
              onOpen: () {},
            ),
            child: Builder(
              builder: (context) {
                final railBack = DesktopShellFrame.usesRailBack(sample.page);
                final inset = KubusIslandMetrics.uprightInset(
                  MediaQuery.sizeOf(context).width,
                );
                return Padding(
                  padding: EdgeInsets.only(left: railBack ? 0 : inset),
                  child: KubusIslandScope(
                    uprightInset: railBack ? inset : 0,
                    openPlaces: () {},
                    child: Semantics(
                      container: true,
                      explicitChildNodes: true,
                      key: const Key('host'),
                      child: DesktopSubScreen(
                        title: sample.label ?? sample.title,
                        child: sample.page,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

Future<void> _pump(WidgetTester tester, double width, Widget child,
    {bool signedIn = false,
    Brightness brightness = Brightness.light,
    List<SingleChildWidget> extraProviders = const []}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final verification = await readyVerificationProvider(verificationState(
      accountId: ProfileFixtures.wallet,
      artist: true,
      institutionIds: ['venue']));
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(tester,
      child: Navigator(
        pages: [
          const MaterialPage<void>(child: SizedBox.shrink()),
          MaterialPage<void>(child: child)
        ],
        onDidRemovePage: (_) {},
      ),
      size: Size(width, 960),
      brightness: brightness,
      signedInProfile: signedIn ? qaOwner() : null,
      extraProviders: [
        ChangeNotifierProvider(create: (_) => verification),
        ChangeNotifierProvider<ConfigProvider>(
            create: (_) => _AnalyticsConfig()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => _Stats()),
        ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
        ChangeNotifierProvider(create: (_) => ArtworkArConfigProvider()),
        ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
        ChangeNotifierProvider<PlatformProvider>.value(
          value: qaPlatformProvider(),
        ),
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) =>
                _QuietArtworkProvider()..seedArtworksForTesting([qaArtwork()])),
        ChangeNotifierProvider<SavedItemsProvider>(
            create: (_) => _NoStorageSavedItems()),
        ChangeNotifierProvider(
            create: (_) => CollectionsProvider(api: _Collections())
              ..seedPublicPresentation(
                  const {'id': 'work', 'title': _collection, 'itemCount': 0})),
        ...extraProviders,
      ]);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  FlutterError.onError = previous;
  expect(errors, isEmpty);
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 7));
  SocketService().disconnect();
  await tester.pump(const Duration(seconds: 21));
}

class _PendingCommunityHub extends CommunityHubProvider {
  final Completer<CommunityGroupSummary?> creation = Completer();
  bool requested = false;

  @override
  Future<CommunityGroupSummary?> createGroup({
    required String name,
    String? description,
    bool isPublic = true,
    String? coverImage,
  }) {
    requested = true;
    return creation.future;
  }
}

Future<void> _pumpDesktopShell(
  WidgetTester tester, {
  CommunityHubProvider? communityHub,
  SavedItemsProvider? savedItemsProvider,
  Widget shellChild = const DesktopShell(),
  double width = 1440,
  ChatProvider? chat,
}) async {
  await _pump(
    tester,
    width,
    shellChild,
    extraProviders: [
      if (chat != null) ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ChangeNotifierProvider<DeepLinkProvider>(
          create: (_) => DeepLinkProvider()),
      if (communityHub != null)
        ChangeNotifierProvider<CommunityHubProvider>.value(value: communityHub),
      if (savedItemsProvider != null)
        ChangeNotifierProvider<SavedItemsProvider>.value(
            value: savedItemsProvider),
    ],
  );
}

BuildContext _desktopShellContext(WidgetTester tester) =>
    tester.element(find.byType(DesktopShellFrame));

Future<void> _openImportWalletFromActivity(WidgetTester tester) async {
  final context = _desktopShellContext(tester);
  final opened = await ActivityNavigation.openDestination(
    context,
    ResolvedDestination(AppDestination.importWallet),
  );
  expect(opened, isTrue);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _openSavedFromActivity(WidgetTester tester) async {
  final opened = await ActivityNavigation.openDestination(
    _desktopShellContext(tester),
    ResolvedDestination(AppDestination.saved),
  );
  expect(opened, isTrue);
  await tester.pump();
}

Future<bool> _systemBack(WidgetTester tester) =>
    Navigator.of(_desktopShellContext(tester)).maybePop();

void _oneTitle(WidgetTester tester, String title) {
  // A named cover or portrait is an image, not a second spoken heading.
  final host = find.byKey(const Key('host'));
  final names = <String>[];
  void visit(SemanticsNode node) {
    if (node.isInvisible) return;
    final data = node.getSemanticsData();
    if (!node.isMergedIntoParent && !data.flagsCollection.isImage) {
      names.addAll(data.label.split('\n'));
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  if (host.evaluate().isNotEmpty) {
    visit(tester.getSemantics(host));
  } else {
    names.addAll(spokenNodes(tester)
        .where((node) => !node.flagsCollection.isImage)
        .expand((node) => node.label.split('\n')));
  }
  expect(names.where((label) => label == title), hasLength(1),
      reason: 'Spoken titles in $names');
  final square =
      find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);
  final label = find.text(title, findRichText: true);
  final text = host.evaluate().isEmpty
      ? label
      : find.descendant(of: host, matching: label);
  expect(text.evaluate().length + square.evaluate().length, 1,
      reason: 'One visual heading for $title');
}

const _pictures = {
  'exhibition',
  'event',
  'artwork',
  'collection',
  'institution',
  'profile-posts',
  'group-feed',
  'analytics',
  'settings'
};

const _covers = {'collection'};

/// The pages whose Back stands on the rail: the four pages that open with a
/// picture (artwork, event, exhibition and, from the 0.8.10 venue page, the
/// institution; R51.10, R65), the page about AR, Settings and Badges (the
/// family page frame, whose Back is the island's square: R11), and the inbox,
/// which draws its own family title across the whole window (step 2).
bool _railBack(Widget page) =>
    page is MessagesScreen ||
    page is ArtDetailScreen ||
    page is DesktopArtworkDetailScreen ||
    page is EventDetailScreen ||
    page is ExhibitionDetailScreen ||
    page is InstitutionDetailScreen ||
    page is DownloadAppScreen ||
    page is AchievementsPage ||
    page is DesktopSettingsScreen;

void _backSquare(WidgetTester tester) {
  final host = find.byType(DesktopSubScreen);
  final x = tester.getTopLeft(host).dx;
  final back = find.byTooltip('Back');
  expect(back, findsOneWidget);
  final detail = find
          .descendant(of: host, matching: find.byWidgetPredicate(_railBack))
          .evaluate()
          .isNotEmpty &&
      tester
              .widget<DesktopPagePresentation>(
                  find.byType(DesktopPagePresentation))
              .owner ==
          DesktopHeadOwner.page;
  final expected = detail
      ? Rect.fromLTWH(x + 40, 40, 56, 48)
      : Rect.fromLTWH(x + 8, 8, 44, 44);
  expect(tester.getRect(back), expected);
  expect(find.byIcon(Icons.arrow_back), findsNothing);
  final glyph = find.descendant(
      of: back,
      matching: find.byWidgetPredicate((w) =>
          w is KubusIcon && w.glyph == KubusGlyph.back && w.quarterTurns == 0));
  expect(glyph, findsOneWidget);
  expect(tester.getCenter(glyph), expected.center);
  final paint = find.descendant(
      of: back,
      matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is KubusOffsetBlockPainter));
  final block =
      tester.widget<CustomPaint>(paint).painter! as KubusOffsetBlockPainter;
  final colors = KubusFamilyColors.of(tester.element(back));
  expect(tester.getRect(paint), tester.getRect(back));
  expect(block.depth, 8);
  expect(block.plate, colors.ground);
  expect(block.block, colors.offset);
  expect(readingOrder(tester).where((label) => label == 'Back'), hasLength(1));
}

void _expectClearCorner(WidgetTester tester, Widget page) {
  final corner = tester.getRect(find.byTooltip('Back')).inflate(13);
  final controls = find.descendant(
      of: find.byWidget(page),
      matching: find.byWidgetPredicate((w) =>
          w is IconButton ||
          (w is Semantics && w.properties.onTap != null) ||
          (w is InkResponse && w.onTap != null) ||
          (w is GestureDetector && w.onTap != null)));
  for (final element in controls.evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final rect = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    expect(rect.overlaps(corner), isFalse,
        reason: '${element.widget.runtimeType} at $rect enters $corner');
  }
}

// Opt-in capture uses the same paint layer and local fonts as test/qa.
Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['QA_HEAD_SHOTS'];
  if (path == null) return;
  final root = tester.binding.rootElement!.renderObject!;
  final layer = root.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(root.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('$path-$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'the keyed sub-screen uses the rail Back only for picture pages, '
      'Settings, Badges and Messages', () {
    for (final sample in _cases()) {
      final hosted = KeyedSubtree(
          key: ObjectKey(sample),
          child: DesktopSubScreen(title: sample.title, child: sample.page));
      expect(DesktopShellFrame.usesRailBack(hosted), _railBack(sample.page),
          reason: sample.name);
    }
  });
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setHttpClient(MockClient(_fixture));
  });
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));
  for (final width in [1440.0, 2400.0]) {
    for (final sample in _cases()) {
      testWidgets('${sample.name} @ ${width.toInt()}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        var pops = 0;
        try {
          await _pump(tester, width, _host(sample, () => pops++),
              signedIn: const {
                'owner',
                'advanced',
                'analytics',
                'dao',
                'institution-analytics'
              }.contains(sample.name));
          if (_pictures.contains(sample.name)) {
            await _capture(tester, '${sample.name}-${width.toInt()}-light');
          }
          final host = find.byType(DesktopSubScreen);
          final back = find.byTooltip('Back');
          final strip = find.descendant(
              of: host, matching: find.byType(KubusScreenHeaderBar));
          expect(host, findsOneWidget);
          final presentation = tester.widget<DesktopPagePresentation>(
              find.byType(DesktopPagePresentation));
          expect(presentation.owner,
              sample.strip ? DesktopHeadOwner.shell : DesktopHeadOwner.page);
          expect(presentation.isPublicEntityView, isFalse);
          expect(presentation.onBack, isNotNull);
          _backSquare(tester);
          expect(tester.getTopLeft(find.byWidget(sample.page)).dy,
              _covers.contains(sample.name) || _railBack(sample.page) ? 0 : 60);
          if (_covers.contains(sample.name)) {
            _expectClearCorner(tester, sample.page);
          }
          if (sample.strip) {
            final title =
                find.descendant(of: strip, matching: find.text(sample.title));
            expect(
                tester.getTopLeft(title).dx, tester.getTopLeft(host).dx + 73);
          }

          _oneTitle(tester, sample.title);
          expect(strip, sample.strip ? findsOneWidget : findsNothing);
          await tester.tap(back);
          expect(pops, 1);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await _dispose(tester);
        }
      });
    }
  }

  for (final width in [899.0, 900.0]) {
    testWidgets('panel switches Post ownership at $width', (tester) async {
      final child = _cases().firstWhere((c) => c.name == 'post').page;
      final sample = _Case('post', 'Post', child);
      final outer = width + KubusIslandMetrics.uprightInset(width);
      await _pump(tester, outer, _host(sample, () {}));
      try {
        expect(tester.getSize(find.byType(DesktopSubScreen)).width, width);
        _backSquare(tester);
        _oneTitle(tester, 'Post');
        expect(find.byType(KubusScreenHeaderBar),
            width < 900 ? findsOneWidget : findsNothing);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets(
      'Activity sends Saved and Invites through the embedded shell hosts',
      (tester) async {
    final pushed = <Widget>[];
    await _pump(
        tester,
        1440,
        DesktopShellScope(
          pushScreen: pushed.add,
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {Widget? content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          child: const SizedBox(key: Key('activity')),
        ));
    final context = tester.element(find.byKey(const Key('activity')));
    for (final kind in [AppDestination.saved, AppDestination.invites]) {
      await ActivityNavigation.openDestination(
          context, ResolvedDestination(kind));
    }
    expect((pushed.first as SavedItemsScreen).embedded, isTrue);
    expect((pushed.last as InvitesInboxScreen).embedded, isTrue);
    await _dispose(tester);
  });

  for (final width in [390.0, 800.0, 899.0, 900.0]) {
    for (final profile in [true, false]) {
      testWidgets('standalone ${profile ? "profile" : "institution"} @ $width',
          (tester) async {
        await _pump(tester, width, const SizedBox(key: Key('entry')));
        final context = tester.element(find.byKey(const Key('entry')));
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => profile
                ? UserProfileScreen(
                    userId: ProfileFixtures.wallet,
                    initialCriticalPackage: ProfileFixtures.critical(),
                    initialExtendedPackageFuture:
                        Future.value(ProfileFixtures.extended()))
                : const InstitutionDetailScreen(institutionId: 'venue')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        try {
          expect(find.byTooltip('Back'), findsOneWidget);
          _oneTitle(tester, profile ? _artist : _gallery);
        } finally {
          await _dispose(tester);
        }
      });
    }
  }
  for (final page in const <Widget>[
    DesktopConnectWalletScreen(initialStep: 1),
    ConnectWallet(initialStep: 1)
  ]) {
    testWidgets(
        'one Back returns from a wallet step before popping ${page.runtimeType}',
        (tester) async {
      var pops = 0;
      await _pump(tester, 1440,
          _host(_Case('wallet-step', 'Details', page), () => pops++));
      try {
        _backSquare(tester);
        // The import action and the step heading share the English label.
        final label = find.text('Import wallet', findRichText: true);
        expect(label, findsNWidgets(2));
        expect(find.descendant(of: find.byType(KubusButton), matching: label),
            findsOneWidget);
        final names =
            spokenNodes(tester).where((node) => node.label == 'Import wallet');
        expect(
            names.where((node) => node.flagsCollection.isButton), hasLength(1));
        expect(names.where((node) => !node.flagsCollection.isButton),
            hasLength(1));
        expect(find.text('Connect wallet'), findsNothing);
        expect(find.text('Secure your wallet'), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await tester.pump();
        expect(pops, 0);
        _oneTitle(tester, 'Connect wallet');
        await tester.tap(find.byTooltip('Back'));
        expect(pops, 1);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets(
      'system Back consumes the Activity import-wallet step then closes it',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      await _openImportWalletFromActivity(tester);
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(find.text('Connect wallet'), findsOneWidget);
      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
      expect(find.byType(DesktopSubScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('registered Back handler survives desktop resize',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    await _pumpDesktopShell(
      tester,
      shellChild: MediaQuery.fromView(
        view: tester.view,
        child: const DesktopShell(),
      ),
    );
    try {
      await _openImportWalletFromActivity(tester);
      tester.view.physicalSize = const Size(1100, 960);
      await tester.pump();

      await _systemBack(tester);
      await tester.pump();

      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(find.text('Connect wallet'), findsOneWidget);
      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('system Back closes a hosted page with no step handler first',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      final scope = tester.widget<DesktopShellScope>(
        find.byType(DesktopShellScope),
      );
      scope.pushScreen(
        const DesktopSubScreen(
          title: 'Plain page',
          child: Text('Plain hosted page', key: Key('plain-hosted-page')),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('plain-hosted-page')), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();

      expect(find.byKey(const Key('plain-hosted-page')), findsNothing);
      expect(find.byType(DesktopShell), findsOneWidget);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('with a thread open, the first rail click goes where it says',
      (tester) async {
    final chat = InboxChat(rows: inboxRows());
    addTearDown(chat.dispose);
    await _pumpDesktopShell(tester, width: 1024, chat: chat);
    try {
      DesktopShellScope scope() => tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope).first);
      scope().pushScreen(const MessagesScreen());
      await tester.pump();
      await tester.tap(find.byKey(const Key('inbox_row_c3')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ConversationScreen), findsOneWidget);
      scope().openPlace!(KubusPlace.home);
      await tester.pump();
      expect(find.byType(MessagesScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  {
    testWidgets('rail Back returns from a thread to the list, pushed',
        (tester) async {
      final chat = InboxChat(rows: inboxRows());
      addTearDown(chat.dispose);
      await _pumpDesktopShell(tester, width: 1024, chat: chat);
      try {
        final scope = tester
            .widget<DesktopShellScope>(find.byType(DesktopShellScope).first);
        scope.pushScreen(const MessagesScreen());
        await tester.pump();
        await tester.tap(find.byKey(const Key('inbox_row_c3')));
        await tester.pump(const Duration(seconds: 1));
        tester
            .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
            .onBack!();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(ConversationScreen), findsNothing);
        expect(find.byType(MessagesScreen), findsOneWidget);
        expect(find.byKey(const Key('inbox_row_c3')), findsOneWidget);
      } finally {
        await _dispose(tester);
      }
    });
  }

  DesktopShellScope shellOf(WidgetTester tester) =>
      tester.widget<DesktopShellScope>(find.byType(DesktopShellScope).first);

  Future<void> openThread(WidgetTester tester, double width) async {
    final chat = InboxChat(rows: inboxRows());
    addTearDown(chat.dispose);
    await _pumpDesktopShell(tester, width: width, chat: chat);
    shellOf(tester).pushScreen(const MessagesScreen());
    await tester.pump();
    await tester.tap(find.byKey(const Key('inbox_row_c3')));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> coverAndReturn(WidgetTester tester,
      {Future<void> Function()? meanwhile}) async {
    shellOf(tester).pushScreen(const SizedBox(key: Key('profile_stand_in')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MessagesScreen), findsNothing);
    await meanwhile?.call();
    shellOf(tester).popScreen();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder threadOf(String id) =>
      find.byKey(ValueKey<String>('desktop-thread-$id'));

  testWidgets('1440: one rail Back leaves Messages after a row tap',
      (tester) async {
    await openThread(tester, 1440);
    try {
      tester
          .widget<KubusUprightIslands>(find.byType(KubusUprightIslands))
          .onBack!();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MessagesScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  for (final width in <double>[1024, 1440]) {
    testWidgets('$width: the open conversation survives a page over Messages',
        (tester) async {
      await openThread(tester, width);
      try {
        await coverAndReturn(tester);
        expect(threadOf('c3'), findsOneWidget);
        // Leaving Messages forgets it.
        shellOf(tester).popScreen();
        await tester.pump(const Duration(seconds: 1));
        shellOf(tester).pushScreen(const MessagesScreen());
        await tester.pump(const Duration(seconds: 1));
        expect(threadOf('c3'), findsNothing);
      } finally {
        await _dispose(tester);
      }
    });
  }

  testWidgets('another account does not get the open conversation back',
      (tester) async {
    await openThread(tester, 1024);
    try {
      await coverAndReturn(tester, meanwhile: () async {
        await tester.runAsync(AccountCacheStore.purge);
      });
      expect(threadOf('c3'), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('the pending group creation guard preserves the real shell page',
      (tester) async {
    final hub = _PendingCommunityHub();
    await _pumpDesktopShell(tester, communityHub: hub);
    try {
      CommunityGroupCreation.open(_desktopShellContext(tester));
      await tester.pump();
      await tester.enterText(
          find.byKey(const ValueKey('community_group_name')), 'River group');
      await tester.pump();
      await tester.tap(find.byType(KubusButton).last);
      await tester.pump();
      expect(hub.requested, isTrue);
      expect(find.byType(CommunityGroupCreation), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(CommunityGroupCreation), findsOneWidget);
      expect(find.text('River group'), findsOneWidget);

      final back = find.descendant(
        of: find.byType(CommunityGroupCreation),
        matching: find.byTooltip('Back'),
      );
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pump();
      expect(find.byType(CommunityGroupCreation), findsOneWidget);
    } finally {
      await _dispose(tester);
      if (!hub.creation.isCompleted) hub.creation.complete(null);
    }
  });

  testWidgets(
      'Saved section state survives viewport, theme, locale, and provider rebuilds',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    final savedItems = _SavedInstitutionItems();
    final locale = ValueNotifier(const Locale('en'));
    final brightness = ValueNotifier(Brightness.light);
    addTearDown(savedItems.dispose);
    addTearDown(locale.dispose);
    addTearDown(brightness.dispose);
    await _pumpDesktopShell(
      tester,
      savedItemsProvider: savedItems,
      shellChild: _DesktopShellEnvironment(
        view: tester.view,
        locale: locale,
        brightness: brightness,
      ),
    );
    try {
      await _openSavedFromActivity(tester);
      final savedPage = find.byType(SavedItemsScreen);
      expect(savedPage, findsOneWidget);
      expect(find.text('Viewport fixture institution'), findsOneWidget);
      final savedState = tester.state(savedPage);

      await tester.tap(find.text('Saved institutions'));
      await tester.pumpAndSettle();
      expect(find.text('Viewport fixture institution'), findsNothing);

      tester.view.physicalSize = const Size(1600, 960);
      await tester.pump();
      expect(
        tester.state(savedPage),
        same(savedState),
        reason: 'desktop resize must preserve the Saved page State',
      );
      expect(find.text('Viewport fixture institution'), findsNothing);

      tester.view.physicalSize = const Size(1100, 960);
      await tester.pump();
      expect(
        tester.state(savedPage),
        same(savedState),
        reason: 'crossing the desktop layout breakpoint must preserve state',
      );
      expect(find.text('Viewport fixture institution'), findsNothing);

      brightness.value = Brightness.dark;
      await tester.pump();
      expect(tester.state(savedPage), same(savedState));

      locale.value = const Locale('sl');
      await tester.pumpAndSettle();
      expect(find.text('Shranjene institucije'), findsOneWidget);
      expect(tester.state(savedPage), same(savedState));

      savedItems.clear();
      await tester.pump();
      expect(tester.state(savedPage), same(savedState));
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets(
      'system Back uses the top wallet step and preserves the lower one',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      await _openImportWalletFromActivity(tester);
      await _openImportWalletFromActivity(tester);
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(find.text('Connect wallet'), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(find.text('Connect wallet'), findsNothing);
      expect(find.text('Import wallet', findRichText: true), findsNWidgets(2));

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsOneWidget);
      expect(find.text('Connect wallet'), findsOneWidget);

      await _systemBack(tester);
      await tester.pump();
      expect(find.byType(DesktopConnectWalletScreen), findsNothing);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('clearing shell pages removes their handlers and local history',
      (tester) async {
    await _pumpDesktopShell(tester);
    try {
      final route = ModalRoute.of(_desktopShellContext(tester))!;
      await _openImportWalletFromActivity(tester);
      await _openImportWalletFromActivity(tester);
      expect(route.willHandlePopInternally, isTrue);

      tester
          .widget<DesktopShellScope>(find.byType(DesktopShellScope))
          .navigateToRoute('/home');
      await tester.pump();

      expect(find.byType(DesktopSubScreen), findsNothing);
      expect(route.willHandlePopInternally, isFalse);
      expect(
        tester
            .widget<DesktopShellScope>(find.byType(DesktopShellScope))
            .backHandlerCountForTesting,
        0,
      );
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('collapsed collection title clears the fixed Back block',
      (tester) async {
    final sample = _cases().firstWhere((c) => c.name == 'collection');
    await _pump(
        tester,
        1440,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
              height: 200,
              child: DesktopSubScreen(
                title: sample.title,
                child: sample.page,
              )),
        ));
    try {
      final view = find.descendant(
          of: find.byWidget(sample.page),
          matching: find.byType(CustomScrollView));
      await tester.drag(view, const Offset(0, -300));
      await tester.pump(const Duration(seconds: 1));
      _backSquare(tester);
      final title = tester.getRect(find.text(sample.title));
      expect(title.center.dy, inInclusiveRange(0, 60));
      expect(title.left, tester.getRect(find.byTooltip('Back')).right + 8 + 13);
    } finally {
      await _dispose(tester);
    }
  });

  testWidgets('artwork title clears the fixed Back block after scrolling',
      (tester) async {
    final sample = _cases().firstWhere((c) => c.name == 'artwork');
    await _pump(
        tester,
        1440,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: 200,
            child: DesktopSubScreen(
              title: sample.title,
              child: sample.page,
            ),
          ),
        ));
    try {
      final view = find.descendant(
        of: find.byWidget(sample.page),
        matching: find.byType(CustomScrollView),
      );
      await tester.drag(view, const Offset(0, -80));
      await tester.pump(const Duration(seconds: 1));
      _backSquare(tester);
      final title = tester.getRect(find.text(sample.title));
      expect(title.center.dy, inInclusiveRange(0, 60));
      expect(
        title.left,
        greaterThanOrEqualTo(
            tester.getRect(find.byTooltip('Back')).right + 8 + 13),
      );
    } finally {
      await _dispose(tester);
    }
  });
  testWidgets('exhibition @ 1440 dark', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final sample = _cases().firstWhere((c) => c.name == 'exhibition');
      await _pump(tester, 1440, _host(sample, () {}),
          brightness: Brightness.dark);
      expect(Theme.of(tester.element(find.byType(DesktopSubScreen))).brightness,
          Brightness.dark);
      _backSquare(tester);
      _oneTitle(tester, sample.title);
      await _capture(tester, 'exhibition-1440-dark');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await _dispose(tester);
    }
  });

  testWidgets('shared event keeps the ordinary desktop head and rail',
      (tester) async {
    await _pump(
        tester,
        1440,
        _host(_cases().firstWhere((c) => c.name == 'event'), () {},
            publicView: true));
    _backSquare(tester);
    expect(find.bySemanticsLabel('art.kubus'), findsNothing);
    expect(find.byType(KubusUprightIslands), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);
    _oneTitle(tester, 'Winter walk');
    await _dispose(tester);
  });
}
