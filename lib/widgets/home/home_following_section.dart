import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../community/community_interactions.dart';
import '../../core/shell_routes.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/home_following_provider.dart';
import '../../providers/themeprovider.dart';
import '../../screens/community/post_detail_screen.dart';
import '../../screens/events/event_detail_screen.dart';
import '../../services/backend_api_service.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../community/community_post_card.dart';
import '../inline_loading.dart';
import '../common/kubus_square_title.dart';

/// Account-scoped posts and institution events shown on Home.
class HomeFollowingSection extends StatelessWidget {
  const HomeFollowingSection({super.key, required this.onOpenCommunity});

  final VoidCallback onOpenCommunity;

  @override
  Widget build(BuildContext context) => Consumer<HomeFollowingProvider>(
        builder: (context, following, _) => _HomeFollowingContent(
          posts: following.posts,
          events: following.events,
          onRetryPosts: following.loadMorePosts,
          onRetryEvents: following.loadMoreEvents,
          eventPeriod: following.eventPeriod,
          onEventPeriod: following.selectEventPeriod,
          onOpenCommunity: onOpenCommunity,
          onViewAll: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              appBar: AppBar(
                title: Text(AppLocalizations.of(context)!.commonFollowing),
              ),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(KubusSpacing.lg),
                child: Consumer<HomeFollowingProvider>(
                  builder: (context, following, _) => _HomeFollowingContent(
                    posts: following.posts,
                    events: following.events,
                    onRetryPosts: following.loadMorePosts,
                    onRetryEvents: following.loadMoreEvents,
                    eventPeriod: following.eventPeriod,
                    onEventPeriod: following.selectEventPeriod,
                    onOpenCommunity: () {
                      Navigator.of(context).pop();
                      onOpenCommunity();
                    },
                    showAll: true,
                  ),
                ),
              ),
            ),
          )),
        ),
      );
}

/// Institution updates at the head of the existing Following timelines.
class FollowedInstitutionEventsFeed extends StatelessWidget {
  const FollowedInstitutionEventsFeed({super.key});

  @override
  Widget build(BuildContext context) {
    final following = context.watch<HomeFollowingProvider?>();
    final events = following?.events;
    if (events == null ||
        events.status == HomeFollowingStatus.guest ||
        events.status == HomeFollowingStatus.hidden) {
      return const SizedBox.shrink();
    }

    return _EventsColumn(
      state: events,
      showAll: true,
      onRetry: following!.loadMoreEvents,
      period: following.eventPeriod,
      onPeriod: following.selectEventPeriod,
    );
  }
}

@visibleForTesting
class HomeFollowingContent extends StatelessWidget {
  const HomeFollowingContent({
    super.key,
    required this.posts,
    required this.events,
    required this.onRetryPosts,
    required this.onRetryEvents,
    required this.onOpenCommunity,
  });

  final HomeFollowingState<CommunityPost> posts;
  final HomeFollowingState<FollowedInstitutionEventDto> events;
  final VoidCallback onRetryPosts;
  final VoidCallback onRetryEvents;
  final VoidCallback onOpenCommunity;

  @override
  Widget build(BuildContext context) => _HomeFollowingContent(
        posts: posts,
        events: events,
        onRetryPosts: onRetryPosts,
        onRetryEvents: onRetryEvents,
        onOpenCommunity: onOpenCommunity,
      );
}

class _HomeFollowingContent extends StatelessWidget {
  const _HomeFollowingContent({
    required this.posts,
    required this.events,
    required this.onRetryPosts,
    required this.onRetryEvents,
    required this.onOpenCommunity,
    this.onViewAll,
    this.eventPeriod = HomeFollowingEventPeriod.thisWeek,
    this.onEventPeriod,
    this.showAll = false,
  });

  final HomeFollowingState<CommunityPost> posts;
  final HomeFollowingState<FollowedInstitutionEventDto> events;
  final VoidCallback onRetryPosts;
  final VoidCallback onRetryEvents;
  final VoidCallback onOpenCommunity;
  final VoidCallback? onViewAll;
  final HomeFollowingEventPeriod eventPeriod;
  final ValueChanged<HomeFollowingEventPeriod>? onEventPeriod;
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stop = Theme.of(context).brightness == Brightness.dark
        ? KubusProductPalette.appMemberDark
        : KubusProductPalette.appMemberLight;
    void openSignIn() {
      Navigator.of(context, rootNavigator: true).pushNamed<void>(
        '/sign-in',
        arguments: ShellRoutes.signInRedirectArguments(ShellRoutes.main),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!showAll)
          Row(
            children: [
              Expanded(
                child: KubusSquareTitle(
                  title: l10n.homeFollowingTitle,
                  stopColor: stop,
                  maxWidth: MediaQuery.sizeOf(context).width < 342
                      ? MediaQuery.sizeOf(context).width - 42
                      : 300,
                  fallbackStyle: KubusTypography.textTheme.headlineSmall,
                ),
              ),
              if (onViewAll != null &&
                  (posts.items.isNotEmpty || events.items.isNotEmpty))
                TextButton(
                  onPressed: onViewAll,
                  child: Text(l10n.commonViewAll),
                ),
            ],
          ),
        const SizedBox(height: KubusSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final postsColumn = _PostsColumn(
              state: posts,
              onRetry: onRetryPosts,
              onSignIn: openSignIn,
              onOpenCommunity: onOpenCommunity,
              showAll: showAll,
            );
            final eventsColumn = _EventsColumn(
              state: events,
              onRetry: onRetryEvents,
              onSignIn: openSignIn,
              onOpenCommunity: onOpenCommunity,
              period: eventPeriod,
              onPeriod: onEventPeriod,
              showAll: showAll,
            );
            if (constraints.maxWidth < 680) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  postsColumn,
                  const SizedBox(height: KubusSpacing.lg),
                  eventsColumn,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: postsColumn),
                const SizedBox(width: KubusSpacing.lg),
                Expanded(flex: 4, child: eventsColumn),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PostsColumn extends StatelessWidget {
  const _PostsColumn(
      {required this.state,
      required this.onRetry,
      required this.onSignIn,
      required this.onOpenCommunity,
      this.showAll = false});
  final HomeFollowingState<CommunityPost> state;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;
  final VoidCallback onOpenCommunity;
  final bool showAll;

  Future<void> _openPost(BuildContext context, CommunityPost post,
      [PostDetailInitialAction? action]) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PostDetailScreen(post: post, initialAction: action),
    ));
    if (action != null && context.mounted) {
      await context.read<HomeFollowingProvider?>()?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final content = switch (state.status) {
      HomeFollowingStatus.loading => Center(
          heightFactor: 3,
          child: Semantics(
            liveRegion: true,
            label: l10n.commonLoading,
            child: const InlineLoading(expand: false),
          ),
        ),
      HomeFollowingStatus.guest => _EmptyFollowing(
          title: l10n.authSignInTitle,
          description: l10n.homeFollowingGuestDescription,
          action: l10n.commonSignIn,
          onAction: onSignIn,
        ),
      HomeFollowingStatus.empty => _EmptyFollowing(
          title: l10n.homeFollowingPostsEmptyTitle,
          description: l10n.homeFollowingPostsEmptyDescription,
          action: l10n.commonDiscoverArt,
          onAction: onOpenCommunity,
        ),
      HomeFollowingStatus.hidden => _EmptyFollowing(
          title: l10n.homeFollowingUnavailableTitle,
          description: l10n.homeFollowingUnavailableDescription,
        ),
      HomeFollowingStatus.failure => _EmptyFollowing(
          title: l10n.homeFollowingUnavailableTitle,
          description: l10n.homeFollowingUnavailableDescription,
          action: l10n.commonRetry,
          onAction: onRetry,
        ),
      HomeFollowingStatus.ready => const SizedBox.shrink(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeFollowingPostsSectionTitle,
            style: KubusTypography.textTheme.titleMedium),
        const SizedBox(height: KubusSpacing.sm),
        for (final post in state.items.take(showAll ? state.items.length : 2))
          CommunityPostCard(
            key: ValueKey('home_following_post_${post.id}'),
            post: post,
            accentColor: context.watch<ThemeProvider>().accentColor,
            onOpenPostDetail: (item) => _openPost(context, item),
            onToggleLike: () =>
                _openPost(context, post, PostDetailInitialAction.like),
            onOpenComments: () =>
                _openPost(context, post, PostDetailInitialAction.comment),
            onRepost: () =>
                _openPost(context, post, PostDetailInitialAction.repost),
            onShare: () =>
                _openPost(context, post, PostDetailInitialAction.share),
            onToggleBookmark: () =>
                _openPost(context, post, PostDetailInitialAction.bookmark),
          ),
        content,
        if (showAll &&
            state.status == HomeFollowingStatus.ready &&
            state.nextCursor != null)
          TextButton(
            onPressed: onRetry,
            child: Text(l10n.communityArtDiscoveryLoadMore),
          ),
      ],
    );
  }
}

class _EventsColumn extends StatelessWidget {
  const _EventsColumn(
      {required this.state,
      required this.onRetry,
      this.onSignIn,
      this.onOpenCommunity,
      this.period = HomeFollowingEventPeriod.thisWeek,
      this.onPeriod,
      this.showAll = false});
  final HomeFollowingState<FollowedInstitutionEventDto> state;
  final VoidCallback onRetry;
  final VoidCallback? onSignIn;
  final VoidCallback? onOpenCommunity;
  final HomeFollowingEventPeriod period;
  final ValueChanged<HomeFollowingEventPeriod>? onPeriod;
  final bool showAll;

  static const _periodChoices = [
    HomeFollowingEventPeriod.all,
    HomeFollowingEventPeriod.thisWeek,
    HomeFollowingEventPeriod.opening,
    HomeFollowingEventPeriod.closing,
    HomeFollowingEventPeriod.onNow,
    HomeFollowingEventPeriod.today,
    HomeFollowingEventPeriod.upcoming,
    HomeFollowingEventPeriod.past,
  ];

  String _periodLabel(AppLocalizations l10n, HomeFollowingEventPeriod period) =>
      switch (period) {
        HomeFollowingEventPeriod.all => l10n.homeFollowingPeriodAll,
        HomeFollowingEventPeriod.thisWeek => l10n.homeFollowingPeriodThisWeek,
        HomeFollowingEventPeriod.opening => l10n.homeFollowingPeriodOpening,
        HomeFollowingEventPeriod.closing => l10n.homeFollowingPeriodClosing,
        HomeFollowingEventPeriod.onNow ||
        HomeFollowingEventPeriod.ongoing =>
          l10n.homeFollowingPeriodOnNow,
        HomeFollowingEventPeriod.today => l10n.homeFollowingPeriodToday,
        HomeFollowingEventPeriod.upcoming => l10n.homeFollowingPeriodUpcoming,
        HomeFollowingEventPeriod.past => l10n.homeFollowingPeriodPast,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final content = switch (state.status) {
      HomeFollowingStatus.loading => Center(
          heightFactor: 3,
          child: Semantics(
            liveRegion: true,
            label: l10n.commonLoading,
            child: const InlineLoading(expand: false),
          ),
        ),
      HomeFollowingStatus.guest => _EmptyFollowing(
          title: l10n.authSignInTitle,
          description: l10n.homeFollowingGuestDescription,
          action: l10n.commonSignIn,
          onAction: onSignIn,
        ),
      HomeFollowingStatus.empty => _EmptyFollowing(
          title: l10n.homeFollowingEventsEmptyTitle,
          description: l10n.homeFollowingEventsEmptyDescription,
          action: l10n.commonDiscoverArt,
          onAction: onOpenCommunity,
        ),
      HomeFollowingStatus.hidden => _EmptyFollowing(
          description: l10n.homeFollowingHiddenEventsDescription,
        ),
      HomeFollowingStatus.failure => _EmptyFollowing(
          title: l10n.homeFollowingUnavailableTitle,
          description: l10n.homeFollowingUnavailableDescription,
          action: l10n.commonRetry,
          onAction: onRetry,
        ),
      HomeFollowingStatus.ready => const SizedBox.shrink(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeFollowingEventsSectionTitle,
            style: KubusTypography.textTheme.titleMedium),
        if (onPeriod != null &&
            state.status != HomeFollowingStatus.guest &&
            state.status != HomeFollowingStatus.hidden)
          DropdownButton<HomeFollowingEventPeriod>(
            key: const ValueKey<String>('following-event-period'),
            value: period == HomeFollowingEventPeriod.ongoing
                ? HomeFollowingEventPeriod.onNow
                : period,
            isExpanded: true,
            onChanged: (value) {
              if (value != null) onPeriod!(value);
            },
            items: [
              for (final choice in _periodChoices)
                DropdownMenuItem(
                  value: choice,
                  child: Text(_periodLabel(l10n, choice)),
                ),
            ],
          ),
        const SizedBox(height: KubusSpacing.sm),
        for (final event in state.items.take(showAll ? state.items.length : 4))
          _FollowedEventRow(key: ValueKey(event.id), record: event),
        content,
        if (showAll &&
            state.status == HomeFollowingStatus.ready &&
            state.nextCursor != null)
          TextButton(
            onPressed: onRetry,
            child: Text(l10n.communityArtDiscoveryLoadMore),
          ),
      ],
    );
  }
}

class _EmptyFollowing extends StatelessWidget {
  const _EmptyFollowing(
      {this.title, required this.description, this.action, this.onAction});
  final String? title;
  final String description;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title case final heading?) ...[
              Text(heading, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: KubusSpacing.xs),
            ],
            Text(description, style: Theme.of(context).textTheme.bodyMedium),
            if (action != null) ...[
              const SizedBox(height: KubusSpacing.sm),
              TextButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      );
}

class _FollowedEventRow extends StatelessWidget {
  const _FollowedEventRow({super.key, required this.record});
  final FollowedInstitutionEventDto record;

  DateTime? _venueLocalStart() {
    final start = record.event.startsAt;
    if (start == null || !record.startsAtHasTime) return start;
    final zone = record.timeZone?.trim();
    if (zone == null || zone.isEmpty) return null;
    if (!tz.timeZoneDatabase.isInitialized) tz_data.initializeTimeZones();
    try {
      return tz.TZDateTime.from(start, tz.getLocation(zone));
    } on tz.LocationNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final event = record.event;
    final starts = _venueLocalStart();
    final date = starts == null
        ? l10n.commonNotAvailable
        : MaterialLocalizations.of(context).formatShortDate(starts);
    final time = starts == null || !record.startsAtHasTime
        ? null
        : MaterialLocalizations.of(context)
            .formatTimeOfDay(TimeOfDay.fromDateTime(starts));
    final venue = [record.venue?['name'] ?? event.locationName, event.city]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(' · ');
    return Semantics(
      button: true,
      label:
          '${event.title}, $date${time == null ? '' : ', $time'}${venue.isEmpty ? '' : ', $venue'}',
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                EventDetailScreen(eventId: event.id, initialEvent: event))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 76,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (starts != null)
                      Text(
                        DateFormat.E(l10n.localeName).format(starts),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    Text(
                      starts == null ? date : '${starts.day}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KubusSpacing.sm),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                    if (time != null || venue.isNotEmpty) ...[
                      const SizedBox(height: KubusSpacing.xs),
                      Text(
                          [time, if (venue.isNotEmpty) venue]
                              .whereType<String>()
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: roles.foregroundMuted)),
                    ],
                    const SizedBox(height: KubusSpacing.xs),
                    Text(l10n.exhibitionDetailProgramOpenEvent,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: roles.active)),
                  ])),
            ],
          ),
        ),
      ),
    );
  }
}
