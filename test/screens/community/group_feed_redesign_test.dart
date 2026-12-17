import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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
  CommunityGroupSummary? directoryResult;
  CommunityGroupSummary? nextDirectoryResult;
  String? directoryError;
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
  }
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

Widget _surface({required Widget child, _IdleGroupHub? hub}) {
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
          create: (_) => ProfileProvider(),
        ),
      ],
      child: child,
    ),
  );
}

void main() {
  testWidgets('public group uses the redesigned header and join action',
      (tester) async {
    await tester.pumpWidget(_surface(
      child: GroupFeedScreen(group: _group(isPublic: true)),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(KubusSquareTitle), findsOneWidget);
    expect(find.text('Ljubljana makers'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Share'), findsNothing);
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
    expect(find.text('Private studio'), findsNothing);
    expect(find.text('Not available'), findsOneWidget);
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
    expect(find.text('Private studio'), findsNothing);
    expect(find.text('Not available'), findsOneWidget);
  });

  testWidgets('private directory error offers an explicit retry',
      (tester) async {
    final hub = _IdleGroupHub()..directoryError = 'temporary outage';
    await tester.pumpWidget(_surface(
      hub: hub,
      child: GroupFeedScreen(group: _group(isPublic: false)),
    ));
    await tester.pump();

    expect(find.text('Retry'), findsOneWidget);
    final beforeRetry = hub.directoryLoadCalls;
    await tester.tap(find.text('Retry'));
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
    expect(find.text('Private studio'), findsNothing);
    expect(find.text('Not available'), findsNothing);
    hub.directoryResult = private.copyWith(isMember: true);
    await tester.tap(find.text('Clear search'));
    await tester.pump();
    expect(hub.currentGroupSearchQuery, isEmpty);
    expect(find.text('Private studio'), findsOneWidget);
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

    expect(find.text('Not available'), findsNothing);
    expect(hub.groupPostsLoadCalls, 0);
    expect(find.text('Load more'), findsOneWidget);
    await tester.tap(find.text('Load more'));
    await tester.pump();

    expect(find.text('Not available'), findsNothing);
    expect(find.text('Private studio'), findsOneWidget);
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
    expect(find.text('Private studio'), findsOneWidget);
    expect(find.text('Not available'), findsNothing);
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
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Group and posts'), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('About'), findsNothing);
    expect(
        find.text('People who make or follow art together.'), findsOneWidget);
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
    expect(find.text('Private studio'), findsNothing);
    expect(find.byTooltip('More'), findsNothing);
    expect(find.text('Not available'), findsOneWidget);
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
        find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('People who make or follow art together.')),
        findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
  });
}
