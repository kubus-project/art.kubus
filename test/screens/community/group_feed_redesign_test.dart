import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/community/community_composer_layout.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_place_name_dialog.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';

import '../../support/qa_font_loader.dart';
import '../../support/account_session_fixture.dart';
import '../../support/semantics_tree.dart';

/// A page title is painted by [KubusSquareTitle], not set as Text.
Finder _painted(String title) => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title == title);

/// A private name may not be written, painted as a title, or spoken.
const _privateNotice =
    'Only the owner and members can see the group and its posts.';

final Uint8List _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _GroupLinkWallet extends WalletProvider {
  _GroupLinkWallet() : super(deferInit: true);

  String? _address;

  @override
  String? get currentWalletAddress => _address;

  void link() {
    _address = 'linked-wallet';
    notifyListeners();
  }
}

void _expectNameHidden() {
  expect(find.text('Private studio'), findsNothing);
  expect(_painted('Private studio'), findsNothing);
  expect(find.bySemanticsLabel(RegExp('Private studio')), findsNothing);
}

class _IdleGroupHub extends CommunityHubProvider {
  var directoryShown = false;
  String searchQuery = '';

  @override
  String get currentGroupSearchQuery => searchQuery;

  var joinCalled = false;
  var directoryLoadCalls = 0;
  var groupPostsLoadCalls = 0;
  var directoryInitialized = false;
  var directoryHasMore = false;
  var groupPostHasMore = false;
  var groupPostsBusy = false;
  final List<CommunityPost> feedRows = <CommunityPost>[];
  CommunityGroupSummary? directoryResult;
  CommunityGroupSummary? nextDirectoryResult;
  String? directoryError;
  String? groupPostError;
  final List<CommunityGroupSummary> directoryRows = <CommunityGroupSummary>[];

  @override
  List<CommunityGroupSummary> get groups =>
      List<CommunityGroupSummary>.unmodifiable(directoryRows);

  @override
  String? get groupsError => directoryError;

  @override
  bool get groupsInitialized => directoryInitialized;

  @override
  bool get hasMoreGroups => directoryHasMore;

  @override
  void showDirectory() {
    directoryShown = true;
    super.showDirectory();
  }

  @override
  Future<void> loadGroups({
    required bool loadMore,
    bool refresh = false,
    String? search,
  }) async {
    directoryLoadCalls++;
    if (search != null) searchQuery = search;
    directoryInitialized = true;
    final result = loadMore ? nextDirectoryResult : directoryResult;
    if (loadMore) {
      nextDirectoryResult = null;
    } else {
      directoryResult = null;
    }
    directoryHasMore = nextDirectoryResult != null;
    if (result != null) {
      directoryRows
        ..clear()
        ..add(result);
    }
    // Mirror the provider's request-start notification once even when the
    // scripted response has no row, without creating a rebuild loop.
    if (result != null || directoryLoadCalls == 1) notifyListeners();
  }

  @override
  void clearAccount() {
    directoryRows.clear();
    feedRows.clear();
    directoryInitialized = false;
    directoryHasMore = false;
    super.clearAccount();
  }

  @override
  Future<CommunityGroupSummary> changeMembership(
      CommunityGroupSummary group) async {
    joinCalled = true;
    return group;
  }

  @override
  Future<void> loadGroupPosts(
    String id, {
    required bool loadMore,
    bool refresh = false,
  }) async {
    groupPostsLoadCalls++;
    if (loadMore) groupPostHasMore = false;
    groupPostError = null;
    notifyListeners();
  }

  @override
  List<CommunityPost> visibleGroupPosts(
    String id, {
    CommunityInteractionsProvider? interactions,
  }) =>
      List<CommunityPost>.unmodifiable(feedRows);

  @override
  void removeGroupPost(String groupId, String postId) {
    feedRows.removeWhere((post) => post.id == postId);
    super.removeGroupPost(groupId, postId);
  }

  @override
  bool groupPostsLoading(String id) => groupPostsBusy;

  @override
  bool groupPostsHasMore(String id) => groupPostHasMore;

  @override
  String? groupPostsError(String id) => groupPostError;
}

class _GroupPostsApi implements BackendApiService {
  _GroupPostsApi(this.pages);

  final List<List<CommunityPost>> pages;

  @override
  Future<List<CommunityGroupSummary>> listCommunityGroups({
    int page = 1,
    String? search,
    void Function()? onDispatch,
  }) async {
    onDispatch?.call();
    return const <CommunityGroupSummary>[];
  }

  @override
  Future<List<CommunityPost>> getGroupPosts(
    String groupId, {
    void Function()? onDispatch,
    int page = 1,
    int limit = 50,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    onDispatch?.call();
    final rows = pages.removeAt(0);
    onRawPageCount?.call(rows.length);
    return rows;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HeldGroupInteractionRead extends CommunityInteractionsProvider {
  final refreshStarted = Completer<void>();
  final refreshRelease = Completer<void>();
  var refreshCount = 0;

  @override
  Future<void> refreshPostStates(
    Iterable<CommunityPost> posts, {
    int? since,
    bool strict = false,
    void Function()? onDispatch,
  }) async {
    refreshCount++;
    if (refreshCount == 2) {
      refreshStarted.complete();
      await refreshRelease.future;
    }
  }
}

class _SignedInProfile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

class _RepostWriteApi implements BackendApiService {
  var reposts = 0;
  final events = <String>[];

  @override
  Future<CommunityPost> createRepost({
    required String originalPostId,
    String? content,
  }) async {
    reposts += 1;
    return CommunityPost(
      id: 'new-repost',
      authorId: 'group-undo-owner',
      authorName: 'Owner',
      content: '',
      timestamp: DateTime.utc(2026, 12, 2),
    );
  }

  @override
  Future<void> trackAnalyticsEvent({
    required String eventType,
    String? postId,
    String? targetType,
    String? targetId,
    String? eventCategory,
    Map<String, dynamic>? metadata,
  }) async {
    events.add(eventType);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The author of the repost: only they are offered Unrepost.
class _RepostOwnerProfile extends _SignedInProfile {
  @override
  UserProfile get currentUser => UserProfile(
        id: 'group-undo-owner',
        userId: 'group-undo-owner',
        walletAddress: 'group-undo-wallet',
        username: 'owner',
        displayName: 'Owner',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
}

class _OfflineAppMode extends AppModeProvider {
  @override
  bool get isIpfsFallbackMode => true;
}

CommunityGroupSummary _group({required bool isPublic}) => CommunityGroupSummary(
      id: isPublic ? 'public-group' : 'private-group',
      name: isPublic ? 'Ljubljana makers' : 'Private studio',
      description: 'People who make or follow art together.',
      isPublic: isPublic,
      ownerWallet: 'owner-wallet',
      memberCount: 214,
      isMember: false,
      isOwner: false,
    );

Widget _surface({
  required Widget child,
  _IdleGroupHub? hub,
  CommunityInteractionsProvider? interactions,
  CommunityArtDiscoveryProvider? discovery,
  AppRefreshProvider? appRefresh,
  ProfileProvider? profile,
  AppModeProvider? appMode,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MultiProvider(
      providers: [
        ChangeNotifierProvider<CommunityHubProvider>(
          create: (_) => hub ?? _IdleGroupHub(),
        ),
        if (interactions == null)
          ChangeNotifierProvider<CommunityInteractionsProvider>(
            create: (_) => CommunityInteractionsProvider(),
          )
        else
          ChangeNotifierProvider<CommunityInteractionsProvider>.value(
            value: interactions,
          ),
        if (discovery == null)
          ChangeNotifierProvider<CommunityArtDiscoveryProvider>(
            create: (_) => CommunityArtDiscoveryProvider(),
          )
        else
          ChangeNotifierProvider<CommunityArtDiscoveryProvider>.value(
            value: discovery,
          ),
        if (appRefresh != null)
          ChangeNotifierProvider<AppRefreshProvider>.value(value: appRefresh),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => profile ?? ProfileProvider(),
        ),
        ChangeNotifierProvider<CommunitySubjectProvider>(
          create: (_) => CommunitySubjectProvider(),
        ),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        if (appMode != null)
          ChangeNotifierProvider<AppModeProvider>.value(value: appMode),
      ],
      child: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  test('a loaded group refresh cannot restore a deleted repost', () async {
    final repost = CommunityPost(
      id: 'group-refresh-deleted-repost',
      authorId: 'owner',
      content: 'Removed from the group.',
      timestamp: DateTime.utc(2026, 12, 1),
    );
    final control = CommunityPost(
      id: 'group-refresh-control',
      authorId: 'other',
      content: 'Still in the group.',
      timestamp: DateTime.utc(2026, 11, 30),
    );
    final interactions = _HeldGroupInteractionRead();
    final hub = CommunityHubProvider(
      apiService: _GroupPostsApi(<List<CommunityPost>>[
        <CommunityPost>[repost, control],
        <CommunityPost>[repost, control],
      ]),
    );
    addTearDown(interactions.dispose);
    addTearDown(hub.dispose);
    hub.visibleGroupPosts('group-refresh', interactions: interactions);
    await hub.loadGroupPosts('group-refresh', loadMore: false, refresh: true);
    expect(hub.groupPosts('group-refresh').map((post) => post.id),
        <String>[repost.id, control.id]);

    final refresh =
        hub.loadGroupPosts('group-refresh', loadMore: false, refresh: true);
    await interactions.refreshStarted.future;
    hub.removeGroupPost('group-refresh', repost.id);
    expect(hub.groupPosts('group-refresh').map((post) => post.id),
        <String>[control.id]);
    interactions.refreshRelease.complete();
    await refresh;

    expect(hub.groupPosts('group-refresh').map((post) => post.id),
        <String>[control.id]);
    expect(hub.visibleGroupPosts('group-refresh').map((post) => post.id),
        <String>[control.id]);
  });

  testWidgets('a quick repost is written and counted once', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    BackendApiService().setAuthTokenForTesting('signed-in');
    addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
    final post = CommunityPost(
      id: 'group-repost-source',
      authorId: 'another-owner',
      authorName: 'Another owner',
      groupId: 'public-group',
      content: 'A post worth sharing.',
      timestamp: DateTime.utc(2026, 11, 30),
    );
    final api = _RepostWriteApi();
    final interactions = CommunityInteractionsProvider(api: api);
    addTearDown(interactions.dispose);
    await tester.pumpWidget(_surface(
      hub: _IdleGroupHub()..feedRows.add(post),
      interactions: interactions,
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;

    await tester.ensureVisible(find.text(post.content));
    await tester.pump();
    await tester.tap(find.byTooltip(l10n.communityRepostButtonLabel));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text(l10n.communityQuickRepostAction));
    await tester.pump(const Duration(milliseconds: 500));

    expect(api.reposts, 1);
    expect(post.shareCount, 1);
    expect(api.events, <String>['repost_created']);
    expect(find.text(l10n.postDetailRepostSuccessToast), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('group undo updates shared feeds after its page is disposed',
      (tester) async {
    // Both cards below the composer are built.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting('signed-in');
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('group-undo-owner');
    addTearDown(() {
      BackendApiService().setAuthTokenForTesting(null);
      AccountIdentity.notifyListenersChanged();
      AccountIdentity.resetForTesting();
    });
    final deleteStarted = Completer<void>();
    final deleteRelease = Completer<void>();
    addTearDown(() {
      if (!deleteRelease.isCompleted) deleteRelease.complete();
    });
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/blocks') {
        return http.Response(
          '{"success":true,"data":[],"hasMore":false}',
          200,
        );
      }
      if (request.method == 'DELETE' && request.url.path.endsWith('/repost')) {
        if (!deleteStarted.isCompleted) deleteStarted.complete();
        await deleteRelease.future;
        return http.Response('{}', 200);
      }
      return http.Response('{}', 404);
    }));
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));
    final repost = CommunityPost(
      id: 'group-commented-repost',
      authorId: 'group-undo-owner',
      authorWallet: 'group-undo-wallet',
      authorName: 'Owner',
      postType: 'repost',
      originalPostId: 'group-source-post',
      groupId: 'public-group',
      content: 'A comment kept on the repost.',
      timestamp: DateTime.utc(2026, 12, 1),
    );
    final control = CommunityPost(
      id: 'group-control-post',
      authorId: 'another-owner',
      authorName: 'Another owner',
      groupId: 'public-group',
      content: 'The other group post stays.',
      timestamp: DateTime.utc(2026, 11, 30),
    );
    final interactions = CommunityInteractionsProvider();
    final discovery = CommunityArtDiscoveryProvider();
    final hub = _IdleGroupHub()
      ..feedRows.addAll(<CommunityPost>[repost, control]);
    final appRefresh = AppRefreshProvider();
    addTearDown(interactions.dispose);
    addTearDown(discovery.dispose);
    addTearDown(appRefresh.dispose);

    // Pumped, not awaited: the refresh waits for reads that need frames.
    var discovered = false;
    unawaited(discovery
        .refresh(ArtDiscoverySources(
          artFeed: (latitude, longitude, radiusKm, {int limit = 30}) async =>
              const <CommunityPost>[],
          publicPosts: ({int limit = 30}) async =>
              <CommunityPost>[repost, control],
          artworks: () async => const <Artwork>[],
          exhibitions: (location, radiusKm) async => const <Exhibition>[],
          signals: () async => ArtDiscoverySignals.none,
          selectedArea: () => null,
          mapCenter: () => null,
          deviceLocation: ({required bool prompt}) async => null,
          savedLocation: () async => null,
          saveLocation: (location) async {},
        ))
        .whenComplete(() => discovered = true));
    for (var frame = 0; frame < 40 && !discovered; frame++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(discovered, isTrue);
    expect(discovery.allItems.map((item) => item.id),
        unorderedEquals(<String>[repost.id, control.id]));

    await tester.pumpWidget(_surface(
      child: ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => GroupFeedScreen(
              group: _group(isPublic: true).copyWith(isMember: true),
            ),
          ),
        ),
      ),
      hub: hub,
      interactions: interactions,
      discovery: discovery,
      appRefresh: appRefresh,
      profile: _RepostOwnerProfile(),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    final initiatingState = tester.state<State<GroupFeedScreen>>(
      find.byType(GroupFeedScreen),
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    final card = find
        .ancestor(
          of: find.text(repost.content),
          matching: find.byType(CommunityPostCard),
        )
        .first;
    await tester.ensureVisible(card);
    await tester.pump();
    await tester.tap(find.descendant(
      of: card,
      matching: find.byTooltip(l10n.communityRepostButtonLabel),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.communityUnrepostAction).first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.communityUnrepostAction).last);
    await tester.pump();
    for (var index = 0; index < 20 && !deleteStarted.isCompleted; index += 1) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(deleteStarted.isCompleted, isTrue);

    final refreshVersion = appRefresh.communityVersion;
    final navigator =
        Navigator.of(tester.element(find.byType(GroupFeedScreen)));
    unawaited(navigator.pushReplacement<void, void>(
      MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
    ));
    await tester.pump();
    for (var frame = 0; frame < 20 && initiatingState.mounted; frame++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(initiatingState.mounted, isFalse);
    expect(find.byType(GroupFeedScreen), findsNothing);
    expect(discovery.allItems.map((item) => item.id),
        unorderedEquals(<String>[repost.id, control.id]));
    expect(hub.feedRows.map((post) => post.id),
        unorderedEquals(<String>[repost.id, control.id]));

    deleteRelease.complete();
    for (var index = 0;
        index < 20 && discovery.allItems.any((item) => item.id == repost.id);
        index += 1) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(discovery.allItems.map((item) => item.id), <String>[control.id]);
    expect(hub.visibleGroupPosts('public-group').map((post) => post.id),
        <String>[control.id]);
    expect(interactions.isPostDeleted(repost.id), isTrue);
    expect(appRefresh.communityVersion, greaterThan(refreshVersion));
  });

  testWidgets('public group uses the redesigned header and join action',
      (tester) async {
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(KubusSquareTitle), findsOneWidget);
    expect(_painted('Ljubljana makers'), findsOneWidget);
    expect(
      tester
          .renderObject<RenderKubusSquareTitle>(
            _painted('Ljubljana makers'),
          )
          .ramp,
      isNotNull,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    expect(find.text('${l10n.commonPublic} · ${l10n.commonMembersCount(214)}'),
        findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Share'), findsNothing);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonMembers), findsNothing);
    expect(find.text(l10n.commonMembersCount(214)), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets('a group post opens as a page in the desktop shell',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final post = CommunityPost(
      id: 'group-post',
      authorName: 'Ana',
      content: 'A painting beside the river.',
      timestamp: DateTime.utc(2026, 12, 1),
      groupId: 'public-group',
    );
    final hub = _IdleGroupHub()..feedRows.add(post);
    final pushed = <Widget>[];
    await tester.pumpWidget(_surface(
      hub: hub,
      profile: _SignedInProfile(),
      child: DesktopShellScope(
        pushScreen: pushed.add,
        popScreen: () {},
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: false,
        child: GroupFeedScreen(
          group: _group(isPublic: true).copyWith(isMember: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text(post.content, findRichText: true));
    expect(pushed, hasLength(1));
    expect(pushed.single, isA<PostDetailScreen>());
    expect((pushed.single as PostDetailScreen).post?.id, post.id);
  });

  for (final width in [1100.0, 1440.0, 2560.0]) {
    testWidgets('a wide window keeps posts and form in the Feed column: $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final hub = _IdleGroupHub()
        ..feedRows.add(CommunityPost(
          id: 'wide-post',
          authorName: 'Ana',
          content: 'A painting beside the river.',
          timestamp: DateTime.utc(2026, 12, 1),
          groupId: 'public-group',
        ));
      await tester.pumpWidget(_surface(
        hub: hub,
        profile: _SignedInProfile(),
        child: GroupFeedScreen(
          group: _group(isPublic: true).copyWith(isMember: true),
        ),
      ));
      await tester.pumpAndSettle();

      // Twelve columns are at most 1440 wide and stand in the middle.
      final grid = KubusGrid.forWidth(width);
      final edge = (width - grid.width) / 2 + grid.readingX;
      final post = tester.getRect(find.byType(CommunityPostCard));
      final form = tester.getRect(find.byType(CommunityComposerFormBody));
      expect(post.left + CommunityPostCard.flatActionReach, closeTo(edge, 1));
      expect(form.left, closeTo(edge, 1));
      expect(post.right, closeTo(form.right, 1));
      expect(form.width, closeTo(560, 1));
    });
  }

  testWidgets('phone: the action, the composer and the posts share one column',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_surface(
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
      ),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    final joined = tester.getRect(find.ancestor(
        of: find.text(l10n.commonJoined),
        matching: find.byWidgetPredicate((w) => w is TextButton)));
    // The form begins with the kind of post, the field stands under it.
    final form = tester.getRect(find.byType(CommunityComposerFormBody));
    final field = tester.getRect(find.descendant(
      of: find.byType(CommunityComposerTextField),
      matching: find.byType(TextFormField),
    ));
    expect(joined.left, 21);
    expect(field.left, 21);
    expect(joined.width, 168);
    // The page's one ink action is Post; being a member is only outlined.
    final style = tester
        .widget<TextButton>(find.ancestor(
            of: find.text(l10n.commonJoined),
            matching: find.byWidgetPredicate((w) => w is TextButton)))
        .style!;
    final colors =
        KubusFamilyColors.of(tester.element(find.byType(GroupFeedScreen)));
    expect(style.backgroundColor!.resolve({}), colors.ground);
    expect(style.side!.resolve({})!.color, colors.ink);
    expect(form.top - joined.bottom, 34);
  });

  testWidgets('phone Post follows text and attachment changes', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The page puts it away with itself.
    final media = CommunityComposerMediaController(maxItems: 5);
    await tester.pumpWidget(_surface(
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
        composerMediaController: media,
      ),
    ));
    await tester.pump();

    final action = find.byType(CommunityComposerSubmitAction);
    final field = find.descendant(
      of: find.byType(CommunityComposerFormBody),
      matching: find.byType(TextFormField),
    );
    expect(
        tester.widget<CommunityComposerSubmitAction>(action).onPressed, isNull);
    await tester.enterText(field, 'A complete post');
    await tester.pump();
    expect(tester.widget<CommunityComposerSubmitAction>(action).onPressed,
        isNotNull);
    await tester.enterText(field, '   ');
    await tester.pump();
    expect(
        tester.widget<CommunityComposerSubmitAction>(action).onPressed, isNull);

    media.add([
      CommunityComposerPickedMedia(
        file: XFile('photo.png'),
        kind: CommunityComposerMediaKind.image,
        imageBytes: _onePixelPng,
      ),
    ]);
    await tester.pump();
    expect(tester.widget<CommunityComposerSubmitAction>(action).onPressed,
        isNotNull);
    media.remove(media.items.single.id);
    await tester.pump();
    expect(
        tester.widget<CommunityComposerSubmitAction>(action).onPressed, isNull);
  });

  testWidgets('group title falls back when the name is blank', (tester) async {
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(name: '  '),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    expect(_painted(l10n.commonGroup), findsOneWidget);
  });

  testWidgets('a long group name falls back to the bold page heading',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name =
        'A very long group name that cannot fit across the page in squares';
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(name: name),
      ),
    ));
    await tester.pump();

    final title = _painted(name);
    expect(title, findsOneWidget);
    expect(tester.renderObject<RenderKubusSquareTitle>(title).ramp, isNull);
  });

  testWidgets('group composer keeps every add action on the shared form',
      (tester) async {
    await tester.pumpWidget(_surface(
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
      ),
    ));
    await tester.pump();
    final form = find.byType(CommunityComposerFormBody);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;

    expect(form, findsOneWidget);
    expect(
      find.descendant(
        of: form,
        matching: find.byType(CommunityComposerTextField),
      ),
      findsOneWidget,
    );
    for (final label in [
      l10n.communityComposerMediaAddPhotos,
      l10n.communityComposerMediaAddVideo,
      l10n.communitySubjectSelectPrompt,
      l10n.desktopCommunityComposerAddLocationTooltip,
    ]) {
      expect(
        find.descendant(of: form, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(
        find.descendant(of: form, matching: find.byType(Card)), findsNothing);
  });

  testWidgets('group place naming opens from the shared draft label',
      (tester) async {
    final hub = _IdleGroupHub()..setDraftLocation('River lane');
    await tester.pumpWidget(_surface(
      hub: hub,
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
      ),
    ));
    await tester.pump();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;

    Future<Finder> open() async {
      final place =
          find.text(l10n.desktopCommunityComposerAddLocationTooltip).first;
      await tester.ensureVisible(place);
      await tester.pumpAndSettle();
      await tester.tap(place);
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(CommunityPlaceNameDialog),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, 'River lane');
      return field;
    }

    await open();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(hub.draft.locationLabel, 'River lane');

    final field = await open();
    await tester.enterText(field, 'Riverside path');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();
    expect(hub.draft.locationLabel, 'Riverside path');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'private group words and pictures survive same-account wallet refresh only',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    AccountSessionFixture.start(accountId: 'group-account-a');
    addTearDown(() {
      AccountSessionFixture.end();
      AccountIdentity.resetForTesting();
    });
    // The surface's provider disposes the hub.
    final hub = _IdleGroupHub();
    final media = CommunityComposerMediaController(maxItems: 5);
    final wallet = _GroupLinkWallet();
    addTearDown(wallet.dispose);

    await tester.pumpWidget(_surface(
      hub: hub,
      profile: _SignedInProfile(),
      child: GroupFeedScreen(
        group: _group(isPublic: false).copyWith(isMember: true),
        composerMediaController: media,
      ),
    ));
    await tester.pump();
    final form = find.byType(CommunityComposerFormBody);
    final field = find.descendant(of: form, matching: find.byType(TextField));
    final controller = tester.widget<TextField>(field).controller!;
    await tester.enterText(field, 'Private group words stay here.');
    await tester.pump(const Duration(milliseconds: 300));
    media.add(<CommunityComposerPickedMedia>[
      CommunityComposerPickedMedia(
        file: XFile.fromData(_onePixelPng, path: 'group.png'),
        kind: CommunityComposerMediaKind.image,
        imageBytes: _onePixelPng,
      ),
    ]);
    await tester.pump();
    expect(media.isNotEmpty, isTrue);

    hub.bindWalletProvider(wallet);
    wallet.link();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    _expectNameHidden();
    expect(find.text(_privateNotice), findsOneWidget);
    expect(find.byType(CommunityComposerFormBody), findsNothing);
    expect(controller.text, 'Private group words stay here.');
    expect(media.isNotEmpty, isTrue);

    hub.directoryRows.add(_group(isPublic: false).copyWith(isMember: true));
    hub.notifyListeners();
    await tester.pump();
    expect(find.byType(CommunityComposerFormBody), findsOneWidget);
    expect(controller.text, 'Private group words stay here.');
    expect(media.isNotEmpty, isTrue);

    AccountSessionFixture.end();
    await tester.pump();
    expect(controller.text, 'Private group words stay here.');
    expect(media.isNotEmpty, isTrue);

    AccountSessionFixture.start(accountId: 'group-account-b');
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(media.isEmpty, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    // The new account's block list is read with a one-second bound.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('private non-member sees no private details or actions',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1098);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(group: _group(isPublic: false)),
    ));
    await tester.pumpAndSettle();

    final hub = tester
        .element(find.byType(GroupFeedScreen))
        .read<CommunityHubProvider>() as _IdleGroupHub;
    _expectNameHidden();
    expect(find.text(_privateNotice), findsOneWidget);
    expect(find.byTooltip('More'), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Join'), findsNothing);
    expect(find.text('Join to post.'), findsNothing);
    expect(find.text('Sign in to post.'), findsNothing);
    expect(hub.directoryShown, isTrue);
    expect(hub.directoryLoadCalls, greaterThan(0));
    expect(hub.groupPostsLoadCalls, 0);
  });

  testWidgets('private non-member keeps details hidden while revalidating',
      (tester) async {
    final hub = _IdleGroupHub()..directoryResult = _group(isPublic: false);
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: false)),
    ));
    await tester.pump();

    expect(hub.directoryLoadCalls, greaterThan(0));
    expect(hub.groupPostsLoadCalls, 0);
    _expectNameHidden();
    expect(find.text(_privateNotice), findsOneWidget);
  });

  testWidgets('the page keeps its name and Back while the first posts load',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final hub = _IdleGroupHub()..groupPostsBusy = true;
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    expect(_painted('Ljubljana makers'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byType(KubusSectionLoading), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
  });

  testWidgets('a failed group post read uses one shared retry', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final hub = _IdleGroupHub()..groupPostError = 'private detail';
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    final beforeRetry = hub.groupPostsLoadCalls;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    expect(hub.groupPostsLoadCalls, beforeRetry + 1);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });

  testWidgets('group post page two has an accessible continuation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final hub = _IdleGroupHub()..groupPostHasMore = true;
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    expect(find.text(l10n.savedItemsLoadMoreButton), findsOneWidget);
    await tester.tap(find.text(l10n.savedItemsLoadMoreButton));
    await tester.pump();
    expect(hub.groupPostsLoadCalls, 1);
    expect(find.text(l10n.savedItemsLoadMoreButton), findsNothing);
  });

  testWidgets('group page Back, More, and post paging are keyboard controls',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final hub = _IdleGroupHub()..groupPostHasMore = true;
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    // Back is an icon button: its name is its tooltip.
    final back = spokenNodes(tester)
        .where((node) => node.tooltip == l10n.commonBack)
        .toList();
    expect(back, hasLength(1));
    expect(back.single.flagsCollection.isButton, isTrue);
    expect(back.single.hasAction(SemanticsAction.tap), isTrue);
    expect(back.single.hasAction(SemanticsAction.focus), isTrue);
    expectSpokenButton(tester, l10n.commonMore);
    expectSpokenButton(tester, l10n.savedItemsLoadMoreButton);
    semantics.dispose();
  });

  testWidgets('offline post feedback says the group draft stays here',
      (tester) async {
    final profile = _SignedInProfile();
    final appMode = _OfflineAppMode();
    await tester.pumpWidget(_surface(
      profile: profile,
      appMode: appMode,
      child: GroupFeedScreen(
        group: _group(isPublic: true).copyWith(isMember: true),
      ),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    await tester.enterText(find.byType(TextField).first, 'A saved draft');
    final send =
        find.byKey(const ValueKey<String>('community_composer_submit'));
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(find.text(l10n.communityOfflinePosting), findsOneWidget);
    expect(find.text('A saved draft'), findsOneWidget);
  });

  testWidgets('private directory error offers an explicit retry',
      (tester) async {
    final hub = _IdleGroupHub()..directoryError = 'temporary outage';
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: false)),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(GroupFeedScreen)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    final beforeRetry = hub.directoryLoadCalls;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    expect(hub.directoryLoadCalls, beforeRetry + 1);
  });

  testWidgets('a stale directory search cannot permanently hide membership',
      (tester) async {
    final private = _group(isPublic: false);
    final hub = _IdleGroupHub()..searchQuery = 'other';
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: private),
    ));
    await tester.pump();
    expect(hub.groupPostsLoadCalls, 0);
    _expectNameHidden();
    expect(find.text(_privateNotice), findsNothing);
    hub.directoryResult = private.copyWith(isMember: true);
    await tester.tap(find.text('Clear search'));
    await tester.pump();
    expect(hub.currentGroupSearchQuery, isEmpty);
    expect(_painted('Private studio'), findsOneWidget);
  });

  testWidgets('private gate can continue beyond the first directory page',
      (tester) async {
    final nonMember = _group(isPublic: false);
    final member = nonMember.copyWith(isMember: true);
    final hub = _IdleGroupHub()
      ..directoryResult = nonMember
      ..nextDirectoryResult = member
      ..directoryHasMore = true;
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: nonMember),
    ));
    await tester.pump();

    expect(find.text(_privateNotice), findsNothing);
    expect(hub.groupPostsLoadCalls, 0);
    expect(find.text('Load more'), findsOneWidget);
    await tester.tap(find.text('Load more'));
    await tester.pump();

    expect(find.text(_privateNotice), findsNothing);
    expect(_painted('Private studio'), findsOneWidget);
  });

  testWidgets('authorized private member recovers after session reset',
      (tester) async {
    final member = _group(isPublic: false).copyWith(isMember: true);
    final hub = _IdleGroupHub();
    addTearDown(() {
      AccountIdentity.notifyListenersChanged();
      AccountIdentity.resetForTesting();
    });
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: member),
    ));
    await tester.pump();

    final before = hub.directoryLoadCalls;
    hub.directoryResult = member;
    AccountIdentity.setAccountKey('group-feed-member');
    await tester.pump();
    await tester.pump();

    expect(hub.directoryLoadCalls, greaterThan(before));
    expect(_painted('Private studio'), findsOneWidget);
    expect(find.text(_privateNotice), findsNothing);
    // The new account's block list is read with a one-second bound.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('embedded feed follows shell width and leaves back to the shell',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1098);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(
        group: _group(isPublic: true),
        embedded: true,
      ),
    ));
    await tester.pump();

    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('About'), findsNothing);
    expect(find.text('Group and posts'), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('About'), findsNothing);
    expect(find.text('People who make or follow art together.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest Join opens account gate before membership mutation',
      (tester) async {
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    final hub = tester
        .element(find.byType(GroupFeedScreen))
        .read<CommunityHubProvider>() as _IdleGroupHub;
    await tester.tap(find.text('Join').first);
    await tester.pumpAndSettle();

    expect(find.text('Not now'), findsOneWidget);
    expect(hub.joinCalled, isFalse);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(hub.joinCalled, isFalse);
  });

  testWidgets('a desktop rail leaves less room than the browser window',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 980);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_surface(
        child: Align(
      child: SizedBox(
          width: 1080,
          child: Builder(
            builder: (c) => GroupFeedScreen.inShell(c, _group(isPublic: true)),
          )),
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Join this group to post.'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('a covered private group cannot reuse the previous session',
      (tester) async {
    late GroupFeedScreen entry;
    await tester.pumpWidget(_surface(child: Builder(builder: (c) {
      entry = GroupFeedScreen.inShell(
          c, _group(isPublic: false).copyWith(isMember: true));
      return const SizedBox.shrink();
    })));
    // A replacement session has its own hub. The old entry remains on the shell stack.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_surface(child: entry));
    await tester.pumpAndSettle();
    _expectNameHidden();
    expect(find.byTooltip('More'), findsNothing);
    expect(find.text(_privateNotice), findsOneWidget);
  });

  testWidgets('group More action opens About sheet', (tester) async {
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pump();

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('About'), findsOneWidget);
    expect(
        find.text('People who make or follow art together.'), findsOneWidget);
    Navigator.of(tester.element(find.text('About'))).pop();
    await tester.pumpAndSettle();
  });
}
