import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../community/community_interactions.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../models/profile_identity_data.dart';
import '../../services/backend_api_service.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../common/kubus_cube.dart';
import '../common/programme_cover_fallback.dart';
import '../common/kubus_pressable.dart';
import 'home_flow.dart';
import 'home_parts.dart';
import 'package:provider/provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../common/kubus_icon.dart';
import 'home_programme.dart';

const homeStoriesPageSize = 100;
const homeStoriesMaximumPages = 50;

typedef HomePage<T> = ({List<T> rows, bool hasMore});

typedef HomeEventsPage = ({
  List<KubusEvent> rows,
  bool hasMore,
  Set<String> venueEventIds,
  bool publicReadFailed,
  bool venueHasMore,
  bool venueReadFailed
});

/// Public events and the signed-in feed use separate, paged reads. A missing
/// follow response must not make unrelated activity appear to come from a follow.
class HomeStories {
  HomeStories({
    required this.signedIn,
    required this.wallet,
    this.accountId = '',
    BackendApiService? backendApiService,
  }) : _api = backendApiService ?? BackendApiService() {
    retryEvents();
    retryPeople();
    retryFollowedPosts();
    retryPosts();
  }
  final bool signedIn;
  final String wallet;
  final String accountId;
  final BackendApiService _api;
  late Future<HomeEventsPage> _events;
  late final String _account = signedIn && AppConfig.enableFollowing
      ? (accountId.trim().isNotEmpty ? accountId.trim() : _api.authAccountKey)
      : '';
  Future<HomePage<Map<String, dynamic>>> _people = Future.value((
    rows: <Map<String, dynamic>>[],
    hasMore: false,
  ));
  Future<List<CommunityPost>> _followedPosts = Future.value(<CommunityPost>[]);
  Future<List<CommunityPost>> _posts = Future.value(<CommunityPost>[]);
  bool followedPostsMayHaveMore = false;

  Future<HomeEventsPage> get events => _events;
  Future<HomePage<Map<String, dynamic>>> get people => _people;
  Future<List<CommunityPost>> get followedPosts => _followedPosts;
  Future<List<CommunityPost>> get posts => _posts;

  // These reads start before their FutureBuilders attach. Observe failures
  // immediately so an early rejection is not reported to the current zone;
  // the original Future still carries its error to the eventual widget.
  void _observeEarlyFailure<T>(Future<T> future) {
    future.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  void retryEvents() {
    final future = _loadEvents();
    _events = future;
    _observeEarlyFailure(future);
  }

  void retryPeople() {
    final future = _loadPeople();
    _people = future;
    _observeEarlyFailure(future);
  }

  void retryFollowedPosts() {
    followedPostsMayHaveMore = false;
    final future = _loadPosts(followingOnly: true);
    _followedPosts = future;
    _observeEarlyFailure(future);
  }

  void retryPosts() {
    final future = _loadPosts();
    _posts = future;
    _observeEarlyFailure(future);
  }

  Future<HomeEventsPage> _loadEvents() async {
    final public = _loadPublicEvents();
    _observeEarlyFailure(public);
    HomePage<KubusEvent>? venues;
    var venueReadFailed = false;
    if (_account.isNotEmpty &&
        AppConfig.enableInstitutions &&
        AppConfig.enableEvents) {
      try {
        venues = await _api.followedVenueEvents(_account,
            maxPages: homeStoriesMaximumPages);
      } catch (_) {
        venueReadFailed = true;
      }
    }
    HomePage<KubusEvent>? general;
    try {
      general = await public;
    } catch (_) {
      if (venues == null || venues.rows.isEmpty) rethrow;
    }
    final followed = <String, KubusEvent>{
      if (venues != null &&
          _api.isSessionOfAccount(_account) &&
          !_api.hasPendingAccountSwitch)
        for (final event in venues.rows.where(homeScheduled)) event.id: event,
    };
    final merged = {
      if (general != null)
        for (final event in general.rows) event.id: event,
      ...followed
    };
    final rows = merged.values.toList();
    if (followed.isNotEmpty) {
      rows.sort((a, b) {
        final order = homeScheduleDate(a, a.startSchedule!)
            .compareTo(homeScheduleDate(b, b.startSchedule!));
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    }
    return (
      rows: rows,
      hasMore: (general?.hasMore ?? false) || (venues?.hasMore ?? false),
      publicReadFailed: general == null,
      venueHasMore: venues?.hasMore ?? false,
      venueEventIds: followed.keys.toSet(),
      venueReadFailed: venueReadFailed
    );
  }

  Future<HomePage<KubusEvent>> _loadPublicEvents() async {
    final events = <KubusEvent>[];
    var offset = 0;
    for (var page = 0; page < homeStoriesMaximumPages; page++) {
      final raw = await _api.listEventsForHome(
        limit: homeStoriesPageSize,
        offset: offset,
      );
      events.addAll(raw.map(KubusEvent.fromJson).where(homeScheduled));
      if (raw.length < homeStoriesPageSize) {
        return (rows: events, hasMore: false);
      }
      offset += raw.length;
    }
    return (rows: events, hasMore: true);
  }

  Future<HomePage<Map<String, dynamic>>> _loadPeople() async {
    if (wallet.isNotEmpty) {
      final people = <Map<String, dynamic>>[];
      for (var page = 1; page <= homeStoriesMaximumPages; page++) {
        final rows = await _api.getFollowing(
          walletAddress: wallet,
          page: page,
          limit: 200,
        );
        people.addAll(rows);
        if (rows.length < 200) return (rows: people, hasMore: false);
      }
      return (rows: people, hasMore: true);
    }

    // The authenticated following feed below supplies walletless activity by
    // account identity. This endpoint cannot enumerate walletless follows.
    return (rows: <Map<String, dynamic>>[], hasMore: false);
  }

  Future<List<CommunityPost>> _loadPosts({bool followingOnly = false}) async {
    if (followingOnly) {
      if (_account.isEmpty) return <CommunityPost>[];
      final page = await _api.followedHomePosts(_account,
          maxPages: homeStoriesMaximumPages);
      followedPostsMayHaveMore = page.hasMore;
      return page.rows;
    }
    final result = <CommunityPost>[];
    for (var page = 1; page <= homeStoriesMaximumPages; page++) {
      final rows = await _api.getCommunityPosts(
        page: page,
        limit: homeStoriesPageSize,
      );
      result.addAll(rows);
      if (rows.length < homeStoriesPageSize) return result;
    }
    return result;
  }
}

String _field(Map<String, dynamic> row, List<String> fields) {
  for (final k in fields) {
    final value = row[k]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return '';
}

bool homeFollowsEvent(KubusEvent event, List<Map<String, dynamic>> rows) {
  final host = event.host;
  return rows.any((row) {
    final wallet = _field(row, ['walletAddress', 'wallet_address', 'wallet']);
    final account = _field(row, ['userId', 'user_id', 'id']);
    return wallet.isNotEmpty && wallet == host?.walletAddress ||
        account.isNotEmpty && account == host?.id;
  });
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
      {super.key, this.more});
  final HomeStories data;
  final List<KubusCubeItem> stair;
  final VoidCallback retry;
  final ValueChanged<KubusEvent> open;
  final VoidCallback? more;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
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
                      snapshot.hasError
                          ? l.commonSomethingWentWrong
                          : l.commonLoading,
                      retry: snapshot.hasError ? retry : null)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          if (snapshot.data!.publicReadFailed)
                            HomeMessage(l.commonSomethingWentWrong,
                                retry: retry),
                          HomeProgramme(events, open,
                              more: more,
                              hasMore: snapshot.data?.hasMore ?? false,
                              save: (event) => _EventSave(event)),
                        ]),
              falls: true,
              stair: stair,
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
  const HomeFollow(this.data, this.more, this.moreEvents, this.retryPeople,
      this.retryPosts, this.retryEvents, this.open,
      {super.key});
  final HomeStories data;
  final VoidCallback more, moreEvents, retryPeople, retryPosts, retryEvents;
  final ValueChanged<KubusEvent> open;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final explore = HomeLink(l.homeExploreCommunity, more, ink: true);
    if (!data.signedIn) {
      return HomeChapter(
          l.homeBoardFollow, HomeMessage(l.homeFollowGuest, action: explore));
    }
    return FutureBuilder(
        future: data.people,
        builder: (_, peopleSnapshot) => FutureBuilder(
            future: data.followedPosts,
            builder: (_, postsSnapshot) => FutureBuilder(
                future: data.events,
                builder: (_, eventsSnapshot) {
                  var rows =
                      peopleSnapshot.data?.rows ?? <Map<String, dynamic>>[];
                  final posts = postsSnapshot.data ?? <CommunityPost>[];
                  if (data.wallet.isEmpty && postsSnapshot.hasData) {
                    rows = homeWalletlessFollowRows(posts);
                  }
                  final events = eventsSnapshot.data?.rows
                          .where((e) =>
                              eventsSnapshot.data!.venueEventIds
                                  .contains(e.id) ||
                              homeFollowsEvent(e, rows))
                          .toList() ??
                      [];
                  final people = <KubusCubeItem>[];
                  for (final row in rows) {
                    final name = _field(row,
                        ['displayName', 'display_name', 'username', 'name']);
                    final identity = homeFollowIdentity(
                      row,
                      fallbackLabel: name,
                    );
                    final id = identity.navigationIdentifier ??
                        identity.walletSeed.trim();
                    if (id.isEmpty || name.isEmpty) continue;
                    people.add(KubusCubeItem.person(
                        label: name,
                        id: id,
                        photo: HomeIdentityPortrait.fromIdentity(identity),
                        onPressed: () =>
                            UserProfileNavigation.open(context, userId: id)));
                    if (people.length == 3) break;
                  }
                  final empty = events.isEmpty &&
                      posts.isEmpty &&
                      peopleSnapshot.hasData &&
                      postsSnapshot.hasData &&
                      eventsSnapshot.hasData &&
                      eventsSnapshot.data?.publicReadFailed != true &&
                      eventsSnapshot.data?.venueHasMore != true &&
                      eventsSnapshot.data?.venueReadFailed != true &&
                      peopleSnapshot.data?.hasMore != true &&
                      !data.followedPostsMayHaveMore;
                  return HomeChapter(
                      l.homeBoardFollow,
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!empty) ...[
                              Text(l.homeBoardFollowing,
                                  style:
                                      KubusFamilyType.of(context).smallStrong),
                              const SizedBox(height: KubusSpace.s13),
                            ],
                            if (eventsSnapshot.data?.venueHasMore == true)
                              HomeMessage(l.homeFollowedVenueEventsPartial),
                            if (eventsSnapshot.data?.venueReadFailed == true)
                              HomeMessage(l.homeFollowedVenueEventsError,
                                  retry: retryEvents),
                            if (data.signedIn && data.wallet.isEmpty)
                              HomeMessage(l.homeFollowsPartialNotice),
                            if (peopleSnapshot.hasError)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryPeople),
                            if (postsSnapshot.hasError)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryPosts),
                            if (eventsSnapshot.hasError ||
                                eventsSnapshot.data?.publicReadFailed == true)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryEvents),
                            if (empty)
                              HomeMessage(l.homeFollowEmpty, action: explore)
                            else if (events.isEmpty &&
                                posts.isEmpty &&
                                (!peopleSnapshot.hasData ||
                                    !postsSnapshot.hasData ||
                                    !eventsSnapshot.hasData) &&
                                !peopleSnapshot.hasError &&
                                !postsSnapshot.hasError &&
                                !eventsSnapshot.hasError &&
                                eventsSnapshot.data?.publicReadFailed != true &&
                                eventsSnapshot.data?.venueHasMore != true &&
                                eventsSnapshot.data?.venueReadFailed != true)
                              HomeMessage(l.commonLoading)
                            else ...[
                              if (peopleSnapshot.data?.hasMore == true ||
                                  data.followedPostsMayHaveMore)
                                Align(
                                    alignment: Alignment.centerRight,
                                    child: HomeLink(l.mapFilterAll, more)),
                              for (final event in events)
                                Padding(
                                    key: ValueKey<String>('event:${event.id}'),
                                    padding: const EdgeInsets.only(
                                        bottom: KubusSpace.s21),
                                    child: HomeRow(HomeEntry(
                                        event.title, () => open(event),
                                        photo: HomePhoto(event.coverUrl,
                                            recordId: event.id,
                                            programme:
                                                ProgrammeCoverKind.event),
                                        detail: event.startSchedule == null
                                            ? event.locationName
                                            : DateFormat.MMMd(l.localeName)
                                                .format(homeScheduleDate(event,
                                                    event.startSchedule!))))),
                              for (final post in posts.take(3))
                                Padding(
                                    key: ValueKey<String>('post:${post.id}'),
                                    padding: const EdgeInsets.only(
                                        bottom: KubusSpace.s21),
                                    child: HomeRow(HomeEntry(
                                        [post.authorName, post.content]
                                            .join(' · '),
                                        () => _open(context, post),
                                        photo: HomePhoto(
                                            post.imageUrl ?? post.authorAvatar),
                                        detail: DateFormat.E(l.localeName)
                                            .format(
                                                post.timestamp.toLocal())))),
                              if (eventsSnapshot.data?.hasMore == true)
                                Align(
                                    alignment: Alignment.centerRight,
                                    child:
                                        HomeLink(l.mapFilterAll, moreEvents)),
                            ]
                          ]),
                      stair: people,
                      columns: 6,
                      link: empty
                          ? null
                          : HomeLink(l.homeBoardFind, more,
                              icon: KubusGlyph.add));
                })));
  }
}

class HomeFeed extends StatelessWidget {
  const HomeFeed(this.data, this.more, this.retryPosts, this.retryPeople,
      this.retryFollowedPosts, this.retryEvents, this.open,
      {super.key});
  final ValueChanged<KubusEvent> open;
  final HomeStories data;
  final VoidCallback more, retryPosts, retryPeople, retryFollowedPosts;
  final VoidCallback retryEvents;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return FutureBuilder(
        future: data.posts,
        builder: (_, all) => FutureBuilder(
            future: data.people,
            builder: (_, peopleSnapshot) => FutureBuilder(
                future: data.followedPosts,
                builder: (_, following) => FutureBuilder(
                    future: data.events,
                    builder: (_, eventSnapshot) {
                      var hosts =
                          peopleSnapshot.data?.rows ?? <Map<String, dynamic>>[];
                      final followedPosts = following.data ?? <CommunityPost>[];
                      if (data.wallet.isEmpty && following.hasData) {
                        hosts = homeWalletlessFollowRows(followedPosts);
                      }
                      final events = eventSnapshot.data?.rows
                              .where((e) =>
                                  eventSnapshot.data!.venueEventIds
                                      .contains(e.id) ||
                                  homeFollowsEvent(e, hosts))
                              .toList() ??
                          <KubusEvent>[];
                      final seen = <String>{};
                      final posts = [
                        ...followedPosts,
                        ...all.data ?? <CommunityPost>[]
                      ]
                          .where((p) => p.id.isNotEmpty && seen.add(p.id))
                          .toList();
                      final hasError =
                          eventSnapshot.data?.publicReadFailed == true ||
                              eventSnapshot.data?.venueHasMore == true ||
                              eventSnapshot.data?.venueReadFailed == true ||
                              all.hasError ||
                              peopleSnapshot.hasError ||
                              following.hasError ||
                              eventSnapshot.hasError;
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: KubusSpace.s34,
                          children: [
                            if (eventSnapshot.data?.venueHasMore == true)
                              HomeMessage(l.homeFollowedVenueEventsPartial),
                            if (eventSnapshot.data?.venueReadFailed == true)
                              HomeMessage(l.homeFollowedVenueEventsError,
                                  retry: retryEvents),
                            if (data.signedIn && data.wallet.isEmpty)
                              HomeMessage(l.homeFollowsPartialNotice),
                            if (all.hasError)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryPosts),
                            if (peopleSnapshot.hasError)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryPeople),
                            if (following.hasError)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryFollowedPosts),
                            if (eventSnapshot.hasError ||
                                eventSnapshot.data?.publicReadFailed == true)
                              HomeMessage(l.commonSomethingWentWrong,
                                  retry: retryEvents),
                            if (!hasError &&
                                all.hasData &&
                                peopleSnapshot.hasData &&
                                following.hasData &&
                                eventSnapshot.hasData &&
                                posts.isEmpty &&
                                events.isEmpty)
                              HomeMessage(l.userProfileNoPostsTitle),
                            if (!hasError &&
                                (!all.hasData ||
                                    !peopleSnapshot.hasData ||
                                    !following.hasData ||
                                    !eventSnapshot.hasData) &&
                                posts.isEmpty &&
                                events.isEmpty)
                              HomeMessage(l.commonLoading),
                            if (all.hasData &&
                                following.hasData &&
                                data.followedPostsMayHaveMore)
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: HomeLink(l.mapFilterAll, more)),
                            for (final event in events)
                              KubusPressable(
                                  key: ValueKey<String>('event:${event.id}'),
                                  label: [
                                    event.title,
                                    DateFormat.yMMMd(l.localeName).format(
                                        homeScheduleDate(
                                            event, event.startSchedule!))
                                  ].join(', '),
                                  onPressed: () => open(event),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: KubusSpace.s8,
                                      children: [
                                        AspectRatio(
                                            aspectRatio: 1,
                                            child: HomePhoto(event.coverUrl,
                                                recordId: event.id,
                                                programme:
                                                    ProgrammeCoverKind.event)),
                                        Text(event.title, style: type.rowTitle),
                                        Text(
                                            [
                                              DateFormat.yMMMd(l.localeName)
                                                  .format(homeScheduleDate(
                                                      event,
                                                      event.startSchedule!)),
                                              event.venue?.name ??
                                                  event.locationName
                                            ].whereType<String>().join(' · '),
                                            style: type.body)
                                      ])),
                            for (final p in posts)
                              KubusPressable(
                                  key: ValueKey<String>('post:${p.id}'),
                                  label: [p.authorName, p.content].join(', '),
                                  onPressed: () => _open(context, p),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: KubusSpace.s8,
                                      children: [
                                        if (p.imageUrl != null)
                                          AspectRatio(
                                              aspectRatio: 1,
                                              child: HomePhoto(p.imageUrl)),
                                        Text(p.authorName,
                                            style: type.rowTitle),
                                        Text(p.content, style: type.body)
                                      ])),
                            if (eventSnapshot.data?.hasMore == true)
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: HomeLink(l.mapFilterAll, more)),
                          ]);
                    }))));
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
                child: KubusIcon(KubusGlyph.save,
                    color:
                        saved ? KubusFamilyColors.of(context).active : null))));
  }
}
