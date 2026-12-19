import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/home_following_provider.dart';
import '../../providers/themeprovider.dart';
import '../../screens/community/post_detail_screen.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../services/backend_api_service.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/design_tokens.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../common/programme_cover_fallback.dart';
import '../community/community_post_card.dart';
import '../common/kubus_icon.dart';
import '../inline_loading.dart';
import '../common/kubus_square_title.dart';
import '../glass_components.dart';
import 'home_parts.dart';
import 'home_flow.dart';

/// Account-scoped posts and institution events shown on Home.
class HomeFollowingSection extends StatelessWidget {
  const HomeFollowingSection({super.key, required this.onOpenCommunity});

  final VoidCallback onOpenCommunity;

  @override
  Widget build(BuildContext context) => Consumer<HomeFollowingProvider>(
        builder: (context, following, _) {
          if (!following.isFollowingEnabled ||
              (following.posts.status == HomeFollowingStatus.guest &&
                  following.events.status == HomeFollowingStatus.guest)) {
            return const SizedBox.shrink();
          }
          return _HomeFollowingContent(
            posts: following.posts,
            events: following.events,
            onRetryPosts: following.loadMorePosts,
            onRetryEvents: following.loadMoreEvents,
            eventPeriod: following.eventPeriod,
            onEventPeriod: following.selectEventPeriod,
            onOpenCommunity: onOpenCommunity,
            onViewAll: () {
              final title = AppLocalizations.of(context)!.commonFollowing;
              final page = HomeFollowingListScreen(
                onOpenCommunity: onOpenCommunity,
              );
              if (!openInDesktopShell(context, title: title, child: page)) {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => HomeFollowingListScreen(
                    onOpenCommunity: onOpenCommunity,
                  ),
                ));
              }
            },
          );
        },
      );
}

/// Full Following list. The phone owns its platform page head; on desktop the
/// shell's DesktopSubScreen owns Back and the title strip.
class HomeFollowingListScreen extends StatefulWidget {
  const HomeFollowingListScreen({
    super.key,
    required this.onOpenCommunity,
  });

  final VoidCallback onOpenCommunity;

  @override
  State<HomeFollowingListScreen> createState() =>
      _HomeFollowingListScreenState();
}

class _HomeFollowingListScreenState extends State<HomeFollowingListScreen> {
  HomeFollowingProvider? _provider;
  DesktopShellScope? _shellScope;
  bool _hadAccount = false;
  bool _dismissScheduled = false;
  bool _dismissed = false;
  bool _showGuest = false;
  ModalRoute<dynamic>? _phoneRoute;
  bool _desktopEmbedded = false;
  Object? _desktopEntryIdentity;

  bool _hasAccountState(HomeFollowingProvider provider) =>
      provider.posts.status != HomeFollowingStatus.guest &&
      provider.events.status != HomeFollowingStatus.guest;

  bool _isGuestState(HomeFollowingProvider provider) =>
      provider.isSessionRejected ||
      (provider.posts.status == HomeFollowingStatus.guest &&
          provider.events.status == HomeFollowingStatus.guest);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _phoneRoute = ModalRoute.of(context);
    _shellScope = DesktopShellScope.of(context);
    _desktopEmbedded = DesktopPagePresentation.maybeOf(context) != null;
    _desktopEntryIdentity =
        _desktopEmbedded ? _shellScope?.currentScreenIdentity : null;
    final next = context.read<HomeFollowingProvider>();
    if (identical(next, _provider)) return;
    _provider?.removeListener(_onFollowingChanged);
    _provider = next;
    _hadAccount = _hadAccount || _hasAccountState(next);
    next.addListener(_onFollowingChanged);
  }

  void _onFollowingChanged() {
    final provider = _provider;
    if (provider == null) return;
    final entryIdentity = _desktopEntryIdentity;
    final shell = _shellScope;
    if (entryIdentity != null &&
        shell?.containsScreen?.call(entryIdentity) == false) {
      provider.removeListener(_onFollowingChanged);
      return;
    }
    if (!_isGuestState(provider)) {
      _hadAccount = _hadAccount || _hasAccountState(provider);
      return;
    }
    if (!_hadAccount || _dismissScheduled || _dismissed) return;
    _dismissScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dismissScheduled = false;
      if (_dismissed) return;
      final desktopIdentity = _desktopEntryIdentity;
      if (_desktopEmbedded && desktopIdentity == null) {
        if (mounted) {
          _dismissed = true;
          setState(() => _showGuest = true);
        }
        return;
      }
      if (desktopIdentity != null) {
        final shell = _shellScope;
        final wasPresent = shell?.containsScreen?.call(desktopIdentity);
        final removed = shell?.removeScreen?.call(desktopIdentity) ?? false;
        if (removed || wasPresent == false) {
          _dismissed = true;
          provider.removeListener(_onFollowingChanged);
        } else if (mounted) {
          _dismissed = true;
          setState(() => _showGuest = true);
        }
        return;
      }
      if (!mounted) return;
      final route = _phoneRoute;
      if (route != null && !route.isFirst) {
        _dismissed = true;
        Navigator.of(context).removeRoute(route);
        provider.removeListener(_onFollowingChanged);
        return;
      }
      _dismissed = true;
      setState(() => _showGuest = true);
    });
  }

  @override
  void dispose() {
    final identity = _desktopEntryIdentity;
    if (identity == null ||
        _shellScope?.containsScreen?.call(identity) != true) {
      _provider?.removeListener(_onFollowingChanged);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final embedded = _desktopEmbedded;
    final body = SingleChildScrollView(
      padding: const EdgeInsets.all(KubusSpacing.lg),
      child: Consumer<HomeFollowingProvider>(
        builder: (context, following, _) {
          if (_showGuest || _isGuestState(following)) {
            return _HomeFollowingGuestChapter(
              onOpenCommunity: widget.onOpenCommunity,
            );
          }
          return _HomeFollowingContent(
            posts: following.posts,
            events: following.events,
            onRetryPosts: following.loadMorePosts,
            onRetryEvents: following.loadMoreEvents,
            eventPeriod: following.eventPeriod,
            onEventPeriod: following.selectEventPeriod,
            onOpenCommunity: () {
              if (!embedded) Navigator.of(context).pop();
              widget.onOpenCommunity();
            },
            showAll: true,
          );
        },
      ),
    );
    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const KubusGlassAppBarBackdrop(showBottomDivider: true),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          _showGuest || _provider != null && _isGuestState(_provider!)
              ? l10n.homeBoardFollow
              : l10n.commonFollowing,
          style: KubusTextStyles.mobileAppBarTitle,
        ),
      ),
      body: body,
    );
  }
}

class _HomeFollowingGuestChapter extends StatelessWidget {
  const _HomeFollowingGuestChapter({required this.onOpenCommunity});

  final VoidCallback onOpenCommunity;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return HomeChapter(
      l10n.homeBoardFollow,
      HomeMessage(
        l10n.homeFollowGuest,
        action: HomeLink(l10n.homeExploreCommunity, onOpenCommunity, ink: true),
      ),
    );
  }
}

/// Institution updates at the head of the existing Following timelines.
class FollowedInstitutionEventsFeed extends StatelessWidget {
  const FollowedInstitutionEventsFeed({super.key});

  @override
  Widget build(BuildContext context) {
    final following = context.watch<HomeFollowingProvider?>();
    final events = following?.events;
    if (following?.isEventsEnabled != true ||
        events == null ||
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
  Widget build(BuildContext context) {
    if (posts.status == HomeFollowingStatus.guest &&
        events.status == HomeFollowingStatus.guest) {
      return const SizedBox.shrink();
    }
    return _HomeFollowingContent(
      posts: posts,
      events: events,
      onRetryPosts: onRetryPosts,
      onRetryEvents: onRetryEvents,
      onOpenCommunity: onOpenCommunity,
    );
  }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!showAll)
          Row(
            children: [
              Expanded(
                child: KubusSquareTitle(
                  title: l10n.homeBoardFollowing,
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
              onOpenCommunity: onOpenCommunity,
              showAll: showAll,
            );
            final eventsColumn = _EventsColumn(
              state: events,
              onRetry: onRetryEvents,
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
      required this.onOpenCommunity,
      this.showAll = false});
  final HomeFollowingState<CommunityPost> state;
  final VoidCallback onRetry;
  final VoidCallback onOpenCommunity;
  final bool showAll;

  Future<void> _openPost(BuildContext context, CommunityPost post,
      [PostDetailInitialAction? action]) async {
    if (action == null) {
      await ShareDeepLinkNavigation.open(
        context,
        ShareDeepLinkTarget(type: ShareEntityType.post, id: post.id),
      );
      return;
    }
    final page = PostDetailScreen(post: post, initialAction: action);
    if (openInDesktopShell(
      context,
      title: AppLocalizations.of(context)!.commonPost,
      child: page,
    )) {
      return;
    }
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (context.mounted) {
      await context.read<HomeFollowingProvider?>()?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (state.status == HomeFollowingStatus.hidden ||
        state.status == HomeFollowingStatus.guest) {
      return const SizedBox.shrink();
    }
    final content = switch (state.status) {
      HomeFollowingStatus.loading => Center(
          heightFactor: 3,
          child: Semantics(
            liveRegion: true,
            label: l10n.commonLoading,
            child: const InlineLoading(expand: false),
          ),
        ),
      HomeFollowingStatus.guest => const SizedBox.shrink(),
      HomeFollowingStatus.empty => HomeMessage(
          l10n.desktopCommunityEmptyFollowingTitle,
          action: HomeLink(l10n.commonDiscoverArt, onOpenCommunity),
        ),
      HomeFollowingStatus.hidden => HomeMessage(l10n.commonSomethingWentWrong),
      HomeFollowingStatus.failure =>
        HomeMessage(l10n.userProfilePostsLoadFailedDescription, retry: onRetry),
      HomeFollowingStatus.ready => const SizedBox.shrink(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.userProfilePostsTitle,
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
      this.onOpenCommunity,
      this.period = HomeFollowingEventPeriod.thisWeek,
      this.onPeriod,
      this.showAll = false});
  final HomeFollowingState<FollowedInstitutionEventDto> state;
  final VoidCallback onRetry;
  final VoidCallback? onOpenCommunity;
  final HomeFollowingEventPeriod period;
  final ValueChanged<HomeFollowingEventPeriod>? onPeriod;
  final bool showAll;

  static const _periodChoices = [
    HomeFollowingEventPeriod.all,
    HomeFollowingEventPeriod.thisWeek,
    HomeFollowingEventPeriod.opening,
    HomeFollowingEventPeriod.closing,
    HomeFollowingEventPeriod.ongoing,
    HomeFollowingEventPeriod.today,
    HomeFollowingEventPeriod.upcoming,
    HomeFollowingEventPeriod.past,
  ];

  String _periodLabel(AppLocalizations l10n, HomeFollowingEventPeriod period) =>
      switch (period) {
        HomeFollowingEventPeriod.all => l10n.mapFilterAll,
        HomeFollowingEventPeriod.thisWeek => l10n.homeBoardWeek,
        HomeFollowingEventPeriod.opening => l10n.eventRelationTypeOpening,
        HomeFollowingEventPeriod.closing => l10n.homeBoardClosing,
        HomeFollowingEventPeriod.ongoing => l10n.homeBoardNow,
        HomeFollowingEventPeriod.today => l10n.homeBoardToday,
        HomeFollowingEventPeriod.upcoming => l10n.commonNext,
        HomeFollowingEventPeriod.past => l10n.homeBoardPast,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (state.status == HomeFollowingStatus.hidden ||
        state.status == HomeFollowingStatus.guest) {
      return const SizedBox.shrink();
    }
    final content = switch (state.status) {
      HomeFollowingStatus.loading => Center(
          heightFactor: 3,
          child: Semantics(
            liveRegion: true,
            label: l10n.commonLoading,
            child: const InlineLoading(expand: false),
          ),
        ),
      HomeFollowingStatus.guest => const SizedBox.shrink(),
      HomeFollowingStatus.empty => HomeMessage(
          l10n.homeBoardNoEvents,
          action: onOpenCommunity == null
              ? null
              : HomeLink(l10n.commonDiscoverArt, onOpenCommunity!),
        ),
      HomeFollowingStatus.hidden => const SizedBox.shrink(),
      HomeFollowingStatus.failure =>
        HomeMessage(l10n.homeFollowedVenueEventsError, retry: onRetry),
      HomeFollowingStatus.ready => const SizedBox.shrink(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeRailEventsTitle,
            style: KubusTypography.textTheme.titleMedium),
        if (onPeriod != null &&
            state.status != HomeFollowingStatus.guest &&
            state.status != HomeFollowingStatus.hidden)
          DropdownButton<HomeFollowingEventPeriod>(
            key: const ValueKey<String>('following-event-period'),
            value: period,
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
    final detail =
        [date, if (time != null) time, if (venue.isNotEmpty) venue].join(' · ');
    return HomeRow(
      HomeEntry(
        event.title,
        () => ShareDeepLinkNavigation.open(
          context,
          ShareDeepLinkTarget(type: ShareEntityType.event, id: event.id),
        ),
        id: event.id,
        detail: detail,
        photo: HomePhoto(
          event.coverUrl,
          recordId: event.id,
          programme: ProgrammeCoverKind.event,
        ),
        glyph: KubusGlyph.event,
      ),
      arrow: true,
    );
  }
}
