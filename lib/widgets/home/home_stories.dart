import 'dart:async';

import 'package:flutter/material.dart';
import '../../community/community_timeline.dart';
import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../models/profile_identity_data.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/home_following_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/block_list_service.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/community_post_navigation.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../common/kubus_cube.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_pressable.dart';
import '../community/community_post_caption.dart';
import '../community/community_post_card.dart';
import '../community/community_post_media_carousel.dart';
import 'home_flow.dart';
import 'home_following_section.dart';
import 'home_parts.dart';
import 'package:provider/provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../common/kubus_icon.dart';
import 'home_programme.dart';

const homeStoriesPageSize = 100;

typedef HomePage<T> = ({List<T> rows, bool hasMore});

typedef HomeEventsPage = HomePage<KubusEvent>;

/// Public events and the signed-in feed use separate, paged reads. A missing
/// follow response must not make unrelated activity appear to come from a follow.
class HomeStories {
  HomeStories({
    required this.signedIn,
    required this.wallet,
    BackendApiService? backendApiService,
    DateTime Function() now = DateTime.now,
  })  : _api = backendApiService ?? BackendApiService(),
        _now = now {
    retryEvents();
    retryPeople();
    retryPosts();
  }
  final bool signedIn;
  final String wallet;
  final BackendApiService _api;
  final DateTime Function() _now;
  late DateTime _eventsSince;
  late Future<HomeEventsPage> _events;
  Future<HomePage<Map<String, dynamic>>> _people = Future.value((
    rows: <Map<String, dynamic>>[],
    hasMore: false,
  ));
  Future<List<CommunityPost>> _posts = Future.value(<CommunityPost>[]);
  int _eventsOffset = 0;
  int _peoplePage = 1;
  int _postsPage = 1;
  Set<String> _eventIds = <String>{};
  bool _peopleHasMore = false;
  bool _postsHasMore = false;
  Future<void>? _eventsMore;
  Future<void>? _peopleMore;
  Future<void>? _postsMore;
  String? _postsMoreFailedFor;

  Future<HomeEventsPage> get events => _events;
  Future<HomePage<Map<String, dynamic>>> get people => _people;
  Future<List<CommunityPost>> get posts => _posts;
  bool get postsMoreFailed =>
      _postsMoreFailedFor != null &&
      _postsMoreFailedFor == AccountIdentity.accountKey;

  // These reads start before their FutureBuilders attach. Observe failures
  // immediately so an early rejection is not reported to the current zone;
  // the original Future still carries its error to the eventual widget.
  void _observeEarlyFailure<T>(Future<T> future) {
    future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  void retryEvents() {
    _eventsOffset = 0;
    final future = _loadEvents();
    _events = future;
    _observeEarlyFailure(future);
  }

  void retryPeople() {
    _peoplePage = 1;
    _peopleHasMore = false;
    final future = _loadPeople();
    _people = future;
    _observeEarlyFailure(future);
  }

  void retryPosts() {
    _postsPage = 1;
    _postsHasMore = false;
    _postsMoreFailedFor = null;
    final future = _loadPosts();
    _posts = future;
    _observeEarlyFailure(future);
  }

  Future<HomeEventsPage> _loadEvents() async {
    final events = _loadPublicEvents();
    _observeEarlyFailure(events);
    return events;
  }

  Future<HomePage<KubusEvent>> _loadPublicEvents({
    int offset = 0,
    List<KubusEvent> existing = const <KubusEvent>[],
    bool Function()? stillWanted,
  }) async {
    final events = List<KubusEvent>.of(existing);
    // Ids left out of the list count too: the first copy of a record decides,
    // so a cancelled event cannot come back on a later page.
    final seenIds = offset == 0 ? <String>{} : Set<String>.of(_eventIds);
    if (offset == 0) {
      // The list runs from the oldest on, so Home starts at what is not over:
      // from yesterday, for venues whose clock is behind the reader's.
      final now = _now();
      _eventsSince = DateTime(now.year, now.month, now.day - 1);
    }
    final since = _eventsSince;
    final [raw, before] = await Future.wait([
      _api.listEventsForHome(
        from: since.toUtc().toIso8601String(),
        limit: homeStoriesPageSize,
        offset: offset,
      ),
      offset == 0
          ? _loadWeekBefore(since)
          : Future.value(const <Map<String, dynamic>>[]),
    ], eagerError: true);
    final validRows = [
      ...filterRowsWithNonEmptyStringIds(
        raw,
        'Home events page ${(offset ~/ homeStoriesPageSize) + 1}',
      ),
      ...filterRowsWithNonEmptyStringIds(before, 'Home events, week before'),
    ];
    final parsedEvents = validRows
        .map((row) => KubusEvent.fromJson(row as Map<String, dynamic>))
        .toList();
    for (final event in parsedEvents) {
      final id = event.id.trim();
      if (!seenIds.add(id)) continue;
      if (homeScheduled(event)) events.add(event);
    }
    final hasMore = raw.length >= homeStoriesPageSize;
    if (stillWanted?.call() ?? true) {
      _eventsOffset = offset + raw.length;
      _eventIds = seenIds;
    }
    return (rows: events, hasMore: hasMore);
  }

  /// The seven days before [since], for the Past tab. The newest stand at the
  /// end of the list, so it is read to its end.
  Future<List<Map<String, dynamic>>> _loadWeekBefore(DateTime since) async {
    final rows = <Map<String, dynamic>>[];
    for (var page = 0; page < 5; page++) {
      final next = await _api.listEventsForHome(
        from: DateTime(since.year, since.month, since.day - 7)
            .toUtc()
            .toIso8601String(),
        to: since.toUtc().toIso8601String(),
        limit: homeStoriesPageSize,
        offset: rows.length,
      );
      rows.addAll(next);
      if (next.length < homeStoriesPageSize) break;
    }
    return rows;
  }

  Future<HomePage<Map<String, dynamic>>> _loadPeople() async {
    if (wallet.isNotEmpty) {
      final rows = await _api.getFollowing(
        walletAddress: wallet,
        page: _peoplePage,
        limit: 200,
      );
      _peopleHasMore = rows.length >= 200;
      return (rows: rows, hasMore: _peopleHasMore);
    }

    // The authenticated following feed below supplies walletless activity by
    // account identity. This endpoint cannot enumerate walletless follows.
    return (rows: <Map<String, dynamic>>[], hasMore: false);
  }

  Future<List<CommunityPost>> _loadPosts() async {
    final accountKey = AccountIdentity.accountKey;
    await BlockListService().readBlockedWallets();
    if (accountKey != AccountIdentity.accountKey) {
      return const <CommunityPost>[];
    }
    var rawPageCount = -1;
    final rows = await _api.getCommunityPosts(
      page: 1,
      limit: homeStoriesPageSize,
      onRawPageCount: (count) => rawPageCount = count,
    );
    _postsPage = 1;
    _postsHasMore =
        (rawPageCount < 0 ? rows.length : rawPageCount) >= homeStoriesPageSize;
    final seenIds = <String>{};
    final result = <CommunityPost>[];
    for (final post in rows) {
      final id = post.id.trim();
      if (seenIds.add(id)) {
        result.add(post);
      }
    }
    return result;
  }

  Future<void> loadMoreEvents() {
    final running = _eventsMore;
    if (running != null) return running;
    final future = _appendEvents();
    _eventsMore = future;
    return future.whenComplete(() => _eventsMore = null);
  }

  Future<void> _appendEvents() async {
    final read = _events;
    final current = await read;
    if (!current.hasMore || !identical(read, _events)) return;
    final next = await _loadPublicEvents(
      offset: _eventsOffset,
      existing: current.rows,
      stillWanted: () => identical(read, _events),
    );
    // A Retry in the meantime started over; its answer stands.
    if (!identical(read, _events)) return;
    _events = Future<HomeEventsPage>.value(next);
  }

  Future<void> loadMorePeople() {
    final running = _peopleMore;
    if (running != null) return running;
    final future = _appendPeople();
    _peopleMore = future;
    return future.whenComplete(() => _peopleMore = null);
  }

  Future<void> _appendPeople() async {
    final read = _people;
    final current = await read;
    if (!current.hasMore || wallet.isEmpty || !identical(read, _people)) return;
    final nextPage = _peoplePage + 1;
    final rows = await _api.getFollowing(
      walletAddress: wallet,
      page: nextPage,
      limit: 200,
    );
    if (!identical(read, _people)) return;
    _peoplePage = nextPage;
    _peopleHasMore = rows.length >= 200;
    _people = Future<HomePage<Map<String, dynamic>>>.value((
      rows: <Map<String, dynamic>>[...current.rows, ...rows],
      hasMore: _peopleHasMore,
    ));
  }

  Future<void> loadMorePosts() {
    final running = _postsMore;
    if (running != null) return running;
    // After a failure only Retry asks again, not every scroll to the end.
    if (postsMoreFailed) return Future<void>.value();
    final future = _appendPosts();
    _postsMore = future;
    return future.whenComplete(() => _postsMore = null);
  }

  Future<void> _appendPosts() async {
    final read = _posts;
    final current = await read;
    if (!_postsHasMore || !identical(read, _posts)) return;
    final accountKey = AccountIdentity.accountKey;
    final nextPage = _postsPage + 1;
    try {
      await BlockListService().readBlockedWallets();
      if (accountKey != AccountIdentity.accountKey ||
          !identical(read, _posts)) {
        return;
      }
      var rawPageCount = -1;
      final rows = await _api.getCommunityPosts(
        page: nextPage,
        limit: homeStoriesPageSize,
        onRawPageCount: (count) => rawPageCount = count,
      );
      if (accountKey != AccountIdentity.accountKey ||
          !identical(read, _posts)) {
        return;
      }
      final seenIds = current.map((post) => post.id.trim()).toSet();
      final appended = <CommunityPost>[
        ...current,
        for (final post in rows)
          if (seenIds.add(post.id.trim())) post,
      ];
      _postsPage = nextPage;
      _postsHasMore = (rawPageCount < 0 ? rows.length : rawPageCount) >=
          homeStoriesPageSize;
      _postsMoreFailedFor = null;
      _posts = Future<List<CommunityPost>>.value(appended);
    } catch (_) {
      if (accountKey == AccountIdentity.accountKey && identical(read, _posts)) {
        _postsMoreFailedFor = accountKey;
      }
    }
  }

  Future<void> retryMorePosts() async {
    _postsMoreFailedFor = null;
    await loadMorePosts();
  }

  void clearPostsMoreFailure() {
    _postsMoreFailedFor = null;
  }
}

/// Requests the next page when the wrapped section nears the visible bottom.
class HomePageDemand extends StatefulWidget {
  const HomePageDemand({
    super.key,
    required this.onNearEnd,
    required this.child,
    this.threshold = 600,
  });

  final Future<void> Function() onNearEnd;
  final Widget child;
  final double threshold;

  @override
  State<HomePageDemand> createState() => _HomePageDemandState();
}

class _HomePageDemandState extends State<HomePageDemand> {
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  double? _lastPixels;
  bool _armed = false;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextScrollable = Scrollable.of(context);
    final next = nextScrollable.position;
    if (identical(nextScrollable, _scrollable) && identical(next, _position)) {
      return;
    }
    _position?.removeListener(_checkDistance);
    _scrollable = nextScrollable;
    _position = next;
    _lastPixels = null;
    // Built late in a page that is already scrolled: that scroll counts.
    _armed = next.hasPixels && next.pixels > 0;
    _position?.addListener(_checkDistance);
    _scheduleDistanceCheck();
  }

  @override
  void didUpdateWidget(covariant HomePageDemand oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleDistanceCheck();
  }

  void _scheduleDistanceCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkDistance();
    });
  }

  void _checkDistance() {
    final pixels = _position?.pixels;
    if (pixels == null) return;
    if (_lastPixels != null && pixels != _lastPixels) _armed = true;
    _lastPixels = pixels;
    if (!_armed || _loading) return;
    final section = context.findRenderObject();
    final viewport = _scrollable?.context.findRenderObject();
    if (section is! RenderBox || viewport is! RenderBox) return;
    if (!section.hasSize || !viewport.hasSize) return;
    final sectionBottom = section
        .localToGlobal(
          Offset(0, section.size.height),
        )
        .dy;
    final viewportBottom = viewport
        .localToGlobal(
          Offset(0, viewport.size.height),
        )
        .dy;
    if (sectionBottom - viewportBottom > widget.threshold) return;
    _armed = false;
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    if (_loading || !mounted) return;
    _loading = true;
    try {
      await widget.onNearEnd();
    } catch (_) {
      // Keep the first page usable; a later scroll can try again.
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_checkDistance);
    _scrollable = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

String _field(Map<String, dynamic> row, List<String> fields) {
  for (final k in fields) {
    final value = row[k]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return '';
}

List<Map<String, dynamic>> homeWalletlessFollowRows(
    Iterable<CommunityPost> posts) {
  final rows = <String, Map<String, dynamic>>{};
  for (final post in posts) {
    final author = post.authorIdentityData;
    final id = (author.userId ?? author.walletSeed).trim();
    if (id.isEmpty) continue;
    rows.putIfAbsent(
        id,
        () => <String, dynamic>{
              'userId': author.userId,
              'walletAddress': author.walletSeed,
              'displayName': author.label,
              'username': author.username,
              'avatarUrl': author.avatarUrl,
              'isInstitution': post.authorIsInstitution,
            });
  }
  return rows.values.toList(growable: false);
}

/// Normalizes the compact identity returned by the Home following endpoint
/// through the same account/wallet rules used by full profile payloads.
ProfileIdentityData homeFollowIdentity(
  Map<String, dynamic> row, {
  required String fallbackLabel,
}) =>
    ProfileIdentityData.fromIdentityPayload(
      {'author': row},
      fallbackLabel: fallbackLabel,
    );

class HomeProgrammeChapter extends StatelessWidget {
  const HomeProgrammeChapter(this.data, this.stair, this.retry, this.open,
      {super.key, this.more, this.now, this.headingFocusNode});
  final HomeStories data;
  final List<KubusCubeItem> stair;
  final VoidCallback retry;
  final ValueChanged<KubusEvent> open;
  final VoidCallback? more;
  final DateTime? now;
  final FocusNode? headingFocusNode;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final following = context.watch<HomeFollowingProvider?>();
    final followingEvents = following?.events;
    final followedEventIds = following?.isFollowingEnabled == true
        ? followingEvents?.items.map((event) => event.id).toSet() ?? <String>{}
        : <String>{};
    return FutureBuilder(
        future: data.events,
        builder: (_, snapshot) {
          final events = snapshot.data?.rows ?? <KubusEvent>[];
          final cities = events
              .map((e) => e.city)
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .toSet();
          return HomeChapter(
              l.homeRailEventsTitle,
              !snapshot.hasData
                  ? HomeMessage(
                      snapshot.hasError ? l.commonDidNotLoad : l.commonLoading,
                      retry: snapshot.hasError ? retry : null)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          HomeProgramme(events, open,
                              now: now,
                              elsewhere: followedEventIds,
                              more: more,
                              hasMore: snapshot.data?.hasMore ?? false,
                              save: (event) => _EventSave(event)),
                        ]),
              falls: true,
              stair: stair,
              headingFocusNode: headingFocusNode,
              link: cities.length == 1
                  ? Text(cities.first,
                      style: KubusFamilyType.of(context).rowTitle)
                  : null);
        });
  }
}

void _open(BuildContext context, CommunityPost post) =>
    ShareDeepLinkNavigation.open(
        context, ShareDeepLinkTarget(type: ShareEntityType.post, id: post.id));

class HomeFollow extends StatelessWidget {
  const HomeFollow(this.data, this.more, this.retryPeople,
      {super.key,
      this.quiet = false,
      this.arriving = false,
      this.readAccountAgain});

  /// Home has already said that nothing loaded.
  final bool quiet;

  /// Somebody is signed in and their profile is still on its way.
  final bool arriving;

  /// Set while the profile of whoever is signed in could not be read.
  final VoidCallback? readAccountAgain;
  final HomeStories data;
  final VoidCallback more;
  final VoidCallback retryPeople;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final following = context.watch<HomeFollowingProvider?>();
    final followedPosts = following?.posts;
    final showPanels = following?.isFollowingEnabled == true &&
        !(quiet &&
            following!.posts.items.isEmpty &&
            following.events.items.isEmpty);
    final drawsPanels = following != null &&
        HomeFollowingSection.drawsAnything(
          enabled: following.isFollowingEnabled,
          posts: following.posts,
          events: following.events,
        );
    final panelsShowLoading = drawsPanels &&
        (following.posts.status == HomeFollowingStatus.loading ||
            following.events.status == HomeFollowingStatus.loading);
    final panelsHaveItems = following != null &&
        (following.posts.items.isNotEmpty || following.events.items.isNotEmpty);
    final explore = HomeLink(l10n.homeExploreCommunity, more,
        ink: !KubusGrid.of(context).isDesktop);
    if (arriving) {
      return HomeChapter(l10n.homeBoardFollow, HomeMessage(l10n.commonLoading));
    }
    if (readAccountAgain != null) {
      return quiet
          ? const SizedBox.shrink()
          : HomeChapter(l10n.homeBoardFollow,
              HomeMessage(l10n.commonDidNotLoad, retry: readAccountAgain));
    }
    if (!data.signedIn) {
      // A guest meets the community once, at the end of the feed.
      return HomeChapter(
        l10n.homeBoardFollow,
        HomeMessage(l10n.homeFollowGuest,
            action: HomeLink(l10n.commonSignIn,
                () => Navigator.of(context).pushNamed('/sign-in'),
                ink: true)),
      );
    }
    return FutureBuilder<HomePage<Map<String, dynamic>>>(
      future: data.people,
      builder: (context, snapshot) {
        var rows = snapshot.data?.rows ?? const <Map<String, dynamic>>[];
        if (data.wallet.isEmpty &&
            followedPosts != null &&
            followedPosts.items.isNotEmpty) {
          rows = homeWalletlessFollowRows(followedPosts.items);
        }
        final people = <KubusCubeItem>[];
        for (final row in rows) {
          final name =
              _field(row, ['displayName', 'display_name', 'username', 'name']);
          final identity = homeFollowIdentity(row, fallbackLabel: name);
          final id =
              identity.navigationIdentifier ?? identity.walletSeed.trim();
          if (id.isEmpty || name.isEmpty) continue;
          people.add(KubusCubeItem.person(
            label: name,
            id: id,
            keepsStartEdge: people.isEmpty && !KubusGrid.of(context).isDesktop,
            photo: HomeIdentityPortrait.fromIdentity(identity),
            onPressed: () => UserProfileNavigation.open(context, userId: id),
          ));
          if (people.length == 3) break;
        }
        final peopleReadEmpty = snapshot.hasData && rows.isEmpty;
        // What the followed posts and events answered; nothing is read where
        // following is off.
        final followed = following?.isFollowingEnabled == true
            ? [following!.posts.status, following.events.status]
            : const <HomeFollowingStatus>[];
        // R69: never while a followed read is loading or has failed. Without a
        // wallet the fixed empty people list is not a read, so these decide.
        final answeredEmpty = followed.every((status) =>
            status == HomeFollowingStatus.empty ||
            status == HomeFollowingStatus.hidden);
        // A person who follows only venues (or a feed that disagrees with the
        // people read) has entries below: the invitation sentence would stand
        // above the very posts and events it says will come.
        final invite = peopleReadEmpty &&
            answeredEmpty &&
            !panelsHaveItems &&
            snapshot.data?.hasMore != true;
        // A failed people read is answered by Retry, even if feed rows could
        // otherwise fill the walletless stair.
        final link = snapshot.hasError
            ? null
            : people.isNotEmpty
                ? HomeLink(l10n.homeBoardFind, more, icon: KubusGlyph.add)
                : snapshot.data?.hasMore == true
                    ? HomeLink(l10n.mapFilterAll, more)
                    : peopleReadEmpty && panelsHaveItems
                        ? HomeLink(l10n.homeBoardFind, more,
                            icon: KubusGlyph.add)
                        : null;
        // Two or more failed reads share one sentence and one Retry (R61.3).
        final failures = <VoidCallback>[
          if (snapshot.hasError) retryPeople,
          if (showPanels &&
              following!.posts.status == HomeFollowingStatus.failure)
            following.loadMorePosts,
          if (showPanels &&
              following!.events.status == HomeFollowingStatus.failure)
            following.loadMoreEvents,
        ];
        final together = !quiet && failures.length >= 2;
        // Said here once for all panels, or by Home for the whole page.
        final said = quiet || together;
        final notices = [
          // Beside "This did not load." stands Retry only (R69).
          if (data.wallet.isEmpty &&
              !quiet &&
              !snapshot.hasError &&
              !followed.contains(HomeFollowingStatus.failure) &&
              !followed.contains(HomeFollowingStatus.loading))
            HomeMessage(l10n.homeFollowsPartialNotice),
          if (together)
            HomeMessage(l10n.commonDidNotLoad, retry: () {
              for (final retry in failures) {
                retry();
              }
            }),
          if (snapshot.hasError) ...[
            if (!quiet && !together)
              HomeMessage(l10n.commonDidNotLoad, retry: retryPeople)
          ]
          // Each panel says "Loading" under its own heading.
          else if (!snapshot.hasData && !panelsShowLoading)
            HomeMessage(l10n.commonLoading)
          else if (invite)
            HomeMessage(l10n.homeFollowGuest, action: explore),
        ];
        // One way into Community per chapter: the panels' empty messages carry
        // the link only when the chapter offers none of its own.
        final panelsInvite = snapshot.hasError;
        // People notices belong with the stair. On a phone with a populated
        // stair the walletless qualification follows the entries as a note.
        final beside = showPanels && KubusGrid.of(context).isDesktop;
        final content = <Widget>[];
        var hasDrawnContent = false;

        void addSpaced(Widget child) {
          if (hasDrawnContent) {
            content.add(const SizedBox(height: KubusSpace.s21));
          }
          content.add(child);
          hasDrawnContent = true;
        }

        if (!beside && people.isEmpty) {
          for (final notice in notices) {
            addSpaced(notice);
          }
        }
        // Under the one shared line, a failed panel with nothing in it draws
        // nothing.
        final panelsDrawn = drawsPanels &&
            (!said ||
                HomeFollowingSection.drawsAnything(
                  enabled: true,
                  posts: following.posts,
                  events: following.events,
                  failureSaid: true,
                ));
        if (showPanels) {
          if (panelsDrawn && hasDrawnContent) {
            content.add(const SizedBox(height: KubusSpace.s21));
          }
          content.add(
            HomeFollowingSection(
              onOpenCommunity: more,
              panelInvites: panelsInvite,
              failureSaid: said,
            ),
          );
          if (panelsDrawn) hasDrawnContent = true;
        }
        if (!beside && people.isNotEmpty) {
          for (final notice in notices) {
            addSpaced(notice);
          }
        }
        return HomeChapter(
          l10n.homeBoardFollow,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: content,
          ),
          stair: people,
          columns: showPanels ? 8 : 6,
          link: beside && notices.isNotEmpty
              ? Padding(
                  padding: EdgeInsets.only(
                      top: link == null ? KubusSpace.s34 : homeNoSpacing),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: KubusSpace.s21,
                    children: [if (link != null) link, ...notices],
                  ),
                )
              : link,
        );
      },
    );
  }
}

class HomeFeed extends StatefulWidget {
  const HomeFeed(this.data, this.more, this.retryPosts,
      {super.key, this.quiet = false});

  /// Home has already said that nothing loaded.
  final bool quiet;
  final HomeStories data;
  final VoidCallback more;
  final VoidCallback retryPosts;

  @override
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  final BlockListService _blockList = BlockListService();
  bool _blocksReady = false;
  bool _blocksFailed = false;
  String? _blocksReadyFor;
  int _blockRead = 0;

  @override
  void initState() {
    super.initState();
    _blockList.addListener(_blocksChanged);
    AccountIdentity.addListener(_blocksChanged);
    AccountIdentity.addSessionStartListener(_blocksChanged);
    unawaited(_refreshBlocks());
  }

  Future<void> _refreshBlocks() async {
    final read = ++_blockRead;
    final accountKey = AccountIdentity.accountKey;
    try {
      await _blockList.readBlockedWallets();
    } catch (_) {
      if (!mounted ||
          read != _blockRead ||
          accountKey != AccountIdentity.accountKey) {
        return;
      }
      setState(() {
        _blocksReady = false;
        _blocksFailed = true;
        _blocksReadyFor = accountKey;
      });
      return;
    }
    if (!mounted ||
        read != _blockRead ||
        accountKey != AccountIdentity.accountKey) {
      return;
    }
    if (_retryPostsAfterBlockRead) {
      _retryPostsAfterBlockRead = false;
      widget.data.retryPosts();
    }
    setState(() {
      _blocksReady = true;
      _blocksFailed = false;
      _blocksReadyFor = accountKey;
    });
  }

  /// A block made here takes effect at once; only another account waits for
  /// its own list, so its blocked people never flash by.
  void _blocksChanged() {
    if (!mounted) return;
    final accountChanged = _blocksReadyFor != AccountIdentity.accountKey;
    if (accountChanged) {
      widget.data.clearPostsMoreFailure();
      _retryPostsAfterBlockRead = false;
    }
    setState(() {
      if (accountChanged) {
        _blocksReady = false;
        _blocksFailed = false;
      }
    });
    unawaited(_refreshBlocks());
  }

  bool _retryPostsAfterBlockRead = false;

  void _retryBlockRead() {
    setState(() {
      _blocksFailed = false;
      _retryPostsAfterBlockRead = true;
    });
    unawaited(_refreshBlocks());
  }

  void _retryPosts() {
    widget.retryPosts();
    setState(() {});
  }

  Future<void> _retryMorePosts() async {
    await widget.data.retryMorePosts();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _blockList.removeListener(_blocksChanged);
    AccountIdentity.removeListener(_blocksChanged);
    AccountIdentity.removeSessionStartListener(_blocksChanged);
    _blockRead += 1;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final following = context.watch<HomeFollowingProvider?>();
    final followingPosts = following?.posts;
    final followedIds = following?.isFollowingEnabled == true
        ? followingPosts?.items.map((post) => post.id).toSet() ?? <String>{}
        : <String>{};
    return FutureBuilder<List<CommunityPost>>(
      future: widget.data.posts,
      builder: (context, snapshot) {
        final allPosts = snapshot.data ?? const <CommunityPost>[];
        final visiblePosts = context
                .watch<CommunityInteractionsProvider?>()
                ?.withoutDeletedPosts(allPosts) ??
            allPosts;
        final known = visiblePosts
            .where((post) => !CommunityTimeline.isBlocked(post))
            .toList(growable: false);
        final posts = known
            .where((post) => !followedIds.contains(post.id))
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: KubusSpace.s34,
          children: [
            if (_blocksFailed)
              HomeMessage(l10n.commonDidNotLoad, retry: _retryBlockRead)
            else if (!_blocksReady)
              HomeMessage(l10n.commonLoading),
            if (_blocksReady && snapshot.hasError && !widget.quiet)
              HomeMessage(l10n.commonDidNotLoad, retry: _retryPosts),
            if (_blocksReady && !snapshot.hasData && !snapshot.hasError)
              HomeMessage(l10n.commonLoading),
            if (_blocksReady &&
                snapshot.hasData &&
                known.isEmpty &&
                !snapshot.hasError)
              HomeMessage(l10n.userProfileNoPostsTitle),
            if (_blocksReady && posts.isNotEmpty)
              _HomeFeedPostList(
                posts: posts,
                itemBuilder: (context, post) => _HomeFeedPost(
                  key: ValueKey<String>('post:${post.id}'),
                  post: post,
                ),
              ),
            if (_blocksReady && snapshot.hasData && widget.data.postsMoreFailed)
              HomeMessage(l10n.commonDidNotLoad, retry: _retryMorePosts),
            // The feed's one way into the community, once it has answered.
            if (_blocksReady &&
                snapshot.hasData &&
                !snapshot.hasError &&
                !widget.data.postsMoreFailed)
              Align(
                alignment: Alignment.centerLeft,
                child: HomeLink(
                  l10n.homeExploreCommunity,
                  widget.more,
                  start: true,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A public post on Home: who wrote it, its pictures or film as Community
/// shows them, then the words. The film plays here; everything else opens the
/// post.
class _HomeFeedPost extends StatelessWidget {
  const _HomeFeedPost({super.key, required this.post});
  final CommunityPost post;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final original = post.postType == 'repost' ? post.originalPost : null;
    final (:words, :repostLine) = homePostWords(context, post);
    final hasWords = words.trim().isNotEmpty;
    // A repost without pictures of its own shows the original's, and a tapped
    // picture opens the post it belongs to.
    final mediaPost = original != null && communityPostMediaUrls(post).isEmpty
        ? original
        : post;
    final media = communityPostMediaUrls(mediaPost);
    final hasCounts =
        post.likeCount > 0 || post.commentCount > 0 || post.shareCount > 0;
    void open() => _open(context, post);
    return KubusFlatTap.around(
      onTap: open,
      child: Semantics(
        label: [
          post.authorIdentityData.label,
          if (repostLine != null) repostLine,
          hasWords ? words.trim() : l10n.commonPost,
        ].join(', '),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: KubusSpace.s8,
          children: [
            HomePostAuthor(post),
            if (repostLine != null)
              ExcludeSemantics(child: Text(repostLine, style: type.small)),
            if (media.isNotEmpty)
              CommunityPostMediaCarousel(
                key: ValueKey<String>('home-media-${post.id}'),
                mediaUrls: media,
                stageAspectRatio: 1,
                squareCorners: true,
                onOpenMedia: (selection) => CommunityPostNavigation.openPost(
                  context,
                  mediaPost,
                  media: selection,
                ),
              ),
            if (hasWords)
              CommunityPostCaption(
                text: words,
                hasMedia: media.isNotEmpty,
                style: type.body,
                flat: true,
              ),
            if (hasCounts)
              ExcludeSemantics(child: CommunityPostCard.counts(post)),
          ],
        ),
      ),
    );
  }
}

class _HomeFeedPostList extends StatefulWidget {
  const _HomeFeedPostList({
    required this.posts,
    required this.itemBuilder,
  });

  final List<CommunityPost> posts;
  final Widget Function(BuildContext context, CommunityPost post) itemBuilder;

  @override
  State<_HomeFeedPostList> createState() => _HomeFeedPostListState();
}

class _HomeFeedPostListState extends State<_HomeFeedPostList> {
  static const int _batchSize = 4;
  int _visibleCount = _batchSize;

  Future<void> _revealNextBatch() async {
    if (_visibleCount >= widget.posts.length) return;
    setState(() {
      _visibleCount =
          (_visibleCount + _batchSize).clamp(0, widget.posts.length).toInt();
    });
  }

  @override
  Widget build(BuildContext context) {
    final visibleCount = _visibleCount.clamp(0, widget.posts.length).toInt();
    final rows = ListView.separated(
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: visibleCount,
      separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s34),
      itemBuilder: (context, index) => widget.itemBuilder(
        context,
        widget.posts[index],
      ),
    );
    if (visibleCount >= widget.posts.length) return rows;
    return HomePageDemand(
      onNearEnd: _revealNextBatch,
      threshold: 0,
      child: rows,
    );
  }
}

class _EventSave extends StatelessWidget {
  const _EventSave(this.event);
  final KubusEvent event;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final saved =
        context.watch<SavedItemsProvider?>()?.isEventSaved(event.id) ?? false;
    return KubusPressable(
        label: [l.commonSave, event.title].join(', '),
        selected: saved,
        onPressed: () async {
          final authenticated = await const ContextualAuthGate()
              .ensureAuthenticated(context,
                  actionLabel: l.commonSave.toLowerCase(),
                  returnRoute: Uri.base.path,
                  actionType: PendingActionType.save,
                  targetType: PendingActionTargetType.event,
                  targetId: event.id,
                  targetLabel: event.title,
                  sourceScreen: 'home_screen');
          if (!authenticated || !context.mounted) return;
          await context.read<SavedItemsProvider>().toggleEventSaved(event.id);
        },
        child: SizedBox.square(
            dimension: 48,
            child: Center(
                child: KubusIcon(KubusGlyph.bookmark(saved),
                    color:
                        saved ? KubusFamilyColors.of(context).active : null))));
  }
}
