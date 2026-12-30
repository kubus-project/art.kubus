import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/community/community_composer_layout.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/qa_font_loader.dart';
import '../../support/semantics_tree.dart';

/// A page title is painted by [KubusSquareTitle], not set as Text.
Finder _painted(String title) => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title == title);

/// A private name may not be written, painted as a title, or spoken.
const _privateNotice =
    'Only the owner and members can see the group and its posts.';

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
  CommunityGroupSummary? directoryResult;
  CommunityGroupSummary? nextDirectoryResult;
  List<CommunityPost> postRows = <CommunityPost>[];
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
    directoryInitialized = false;
    directoryHasMore = false;
    super.clearAccount();
  }

  @override
  Future<void> joinGroup(String groupId) async {
    joinCalled = true;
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
      postRows;

  @override
  bool groupPostsLoading(String id) => groupPostsBusy;

  @override
  bool groupPostsHasMore(String id) => groupPostHasMore;

  @override
  String? groupPostsError(String id) => groupPostError;
}

class _SignedInProfile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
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
        ChangeNotifierProvider<CommunityInteractionsProvider>(
          create: (_) => CommunityInteractionsProvider(),
        ),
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
    final hub = _IdleGroupHub()..postRows = <CommunityPost>[post];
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
