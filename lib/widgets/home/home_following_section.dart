import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/home_following_provider.dart';
import '../../providers/themeprovider.dart';
import '../../screens/community/post_detail_screen.dart';
import '../../screens/desktop/desktop_shell_scope.dart';
import '../../services/backend_api_service.dart';
import '../../services/share/share_deep_link_parser.dart';
import '../../services/share/share_types.dart';
import '../../utils/community_post_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/share_deep_link_navigation.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_whole_words.dart';
import '../common/programme_cover_fallback.dart';
import '../community/community_post_card.dart';
import '../community/community_post_media_carousel.dart';
import '../../utils/kubus_date_format.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import '../profile/profile_posts_preview_section.dart' show ProfilePostsReach;
import 'home_flow.dart';
import 'home_panels.dart';
import 'home_parts.dart';

/// Account-scoped posts and institution events shown on Home.
class HomeFollowingSection extends StatelessWidget {
  const HomeFollowingSection({
    super.key,
    required this.onOpenCommunity,
    this.panelInvites = true,
    this.failureSaid = false,
  });

  final VoidCallback onOpenCommunity;

  /// The chapter has already said, once, that the reads failed.
  final bool failureSaid;

  /// Whether an empty panel may carry the "Explore the community" link. The
  /// chapter that holds the section passes false when it already offers a way
  /// into Community of its own.
  final bool panelInvites;

  /// Whether the section draws anything for these states. The chapter asks
  /// this before it spaces the section into its column, so a section that
  /// draws nothing leaves no gap.
  static bool drawsAnything({
    required bool enabled,
    required HomeFollowingState<CommunityPost> posts,
    required HomeFollowingState<FollowedInstitutionEventDto> events,
    bool failureSaid = false,
  }) {
    if (!enabled) return false;
    if (posts.status == HomeFollowingStatus.guest &&
        events.status == HomeFollowingStatus.guest) {
      return false;
    }
    return _isDrawn(posts, failureSaid) || _isDrawn(events, failureSaid);
  }

  @override
  Widget build(BuildContext context) => Consumer<HomeFollowingProvider>(
        builder: (context, following, _) {
          if (!drawsAnything(
            enabled: following.isFollowingEnabled,
            posts: following.posts,
            events: following.events,
            failureSaid: failureSaid,
          )) {
            return const SizedBox.shrink();
          }
          return _HomeFollowingContent(
            panelInvites: panelInvites,
            failureSaid: failureSaid,
            posts: following.posts,
            events: following.events,
            onRetryPosts: following.loadMorePosts,
            onRetryEvents: following.loadMoreEvents,
            eventPeriod: following.eventPeriod,
            onEventPeriod: following.selectEventPeriod,
            onOpenCommunity: onOpenCommunity,
            onViewAll: () {
              final title =
                  AppLocalizations.of(context)!.userProfileFollowingStatLabel;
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

bool _isVisible(HomeFollowingStatus status) =>
    status != HomeFollowingStatus.hidden && status != HomeFollowingStatus.guest;

bool _isDrawn(HomeFollowingState<Object?> state, bool failureSaid) =>
    _isVisible(state.status) &&
    !(failureSaid &&
        state.status == HomeFollowingStatus.failure &&
        state.items.isEmpty);

bool _isGuestState(HomeFollowingProvider provider) =>
    provider.isSessionRejected ||
    (provider.posts.status == HomeFollowingStatus.guest &&
        provider.events.status == HomeFollowingStatus.guest);

/// On a route of its own the common page has the word, Back and the menu. In
/// the desktop shell the shell has them and asks for the word.
class HomeFollowingListScreen extends StatefulWidget
    implements DesktopStripTitle {
  const HomeFollowingListScreen({
    super.key,
    required this.onOpenCommunity,
  });

  final VoidCallback onOpenCommunity;

  @override
  String desktopStripTitle(BuildContext context) =>
      context.select<HomeFollowingProvider, bool>(_isGuestState)
          ? ''
          : AppLocalizations.of(context)!.userProfileFollowingStatLabel;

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _phoneRoute = ModalRoute.of(context);
    _shellScope = DesktopShellScope.of(context);
    _desktopEmbedded = DesktopPagePresentation.maybeOf(context) != null;
    _desktopEntryIdentity =
        _desktopEmbedded ? _shellScope?.currentScreenIdentity : null;
    final next = context.read<HomeFollowingProvider>();
    if (!identical(next, _provider)) {
      _provider?.removeListener(_onFollowingChanged);
      _provider = next;
      _hadAccount = _hadAccount || _hasAccountState(next);
      next.addListener(_onFollowingChanged);
    }
    if (_isGuestState(next)) _scheduleGuestHandling(next);
  }

  void _onFollowingChanged() {
    final provider = _provider;
    if (provider == null) return;
    if (!_isGuestState(provider)) {
      final shouldUpdate = _showGuest || _dismissed;
      _hadAccount = _hadAccount || _hasAccountState(provider);
      _showGuest = false;
      _dismissed = false;
      if (shouldUpdate && mounted) setState(() {});
      return;
    }
    if (!_hadAccount || _dismissScheduled || _dismissed) return;
    _scheduleGuestHandling(provider);
  }

  void _scheduleGuestHandling(HomeFollowingProvider provider) {
    if (_dismissScheduled || _dismissed) return;
    _dismissScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dismissScheduled = false;
      if (!mounted || !identical(provider, _provider) || _dismissed) return;
      if (!_isGuestState(provider)) {
        _onFollowingChanged();
        return;
      }
      if (_desktopEmbedded) {
        final desktopIdentity = _desktopEntryIdentity;
        final shell = _shellScope;
        final removable = desktopIdentity != null && shell?.canPop == true;
        final removed = removable
            ? shell?.removeScreen?.call(desktopIdentity) ?? false
            : false;
        if (removed) {
          _dismissed = true;
          provider.removeListener(_onFollowingChanged);
          return;
        }
        _dismissed = true;
        setState(() => _showGuest = true);
        return;
      }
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
    _provider?.removeListener(_onFollowingChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final embedded = _desktopEmbedded;
    final guest = _showGuest ||
        context.select<HomeFollowingProvider, bool>(_isGuestState);
    final body = Consumer<HomeFollowingProvider>(
      builder: (context, following, _) {
        if (guest) {
          return embedded
              ? _HomeFollowingGuestChapter(
                  onOpenCommunity: widget.onOpenCommunity,
                )
              : HomeMessage(
                  l10n.homeFollowGuest,
                  action: HomeLink(
                    l10n.homeExploreCommunity,
                    widget.onOpenCommunity,
                    ink: true,
                  ),
                );
        }
        final postsFailed =
            following.posts.status == HomeFollowingStatus.failure;
        final eventsFailed =
            following.events.status == HomeFollowingStatus.failure;
        final failureSaid = postsFailed || eventsFailed;
        final content = _HomeFollowingContent(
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
          failureSaid: failureSaid,
        );
        if (!failureSaid) return content;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _onReadingEdge(
              context,
              HomeMessage(l10n.commonDidNotLoad, retry: () {
                if (postsFailed) following.loadMorePosts();
                if (eventsFailed) following.loadMoreEvents();
              }),
            ),
            content,
          ],
        );
      },
    );
    if (embedded) {
      return SingleChildScrollView(
        padding: const EdgeInsets.only(
          top: KubusSpace.s21,
          bottom: KubusSpace.s89,
        ),
        child: body,
      );
    }
    return KubusPage(
      // A guest reads the word of Home's chapter, as in the desktop app.
      title: guest ? l10n.homeBoardFollow : l10n.userProfileFollowingStatLabel,
      place: KubusPlace.home,
      slivers: [SliverToBoxAdapter(child: body)],
    );
  }
}

/// The common page has its content on the reading edge already.
Widget _onReadingEdge(BuildContext context, Widget child) =>
    KubusPage.contains(context) ? child : HomeReading(child);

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
        action: HomeLink(l10n.homeExploreCommunity, onOpenCommunity,
            ink: !KubusGrid.of(context).isDesktop),
      ),
    );
  }
}

/// Institution updates at the head of the existing Following timelines.
class FollowedInstitutionEventsFeed extends StatelessWidget {
  const FollowedInstitutionEventsFeed({
    super.key,
    this.padding = EdgeInsets.zero,
  });

  /// The room around the block. A block that draws nothing takes none: with
  /// no events, and no period the reader chose, the posts simply come first.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final following = context.watch<HomeFollowingProvider?>();
    final events = following?.events;
    if (following?.isEventsEnabled != true ||
        events == null ||
        events.status == HomeFollowingStatus.guest ||
        events.status == HomeFollowingStatus.hidden ||
        (events.status == HomeFollowingStatus.empty &&
            !following!.hasChosenEventPeriod)) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: padding,
      child: _EventsColumn(
        state: events,
        showAll: true,
        onRetry: following!.loadMoreEvents,
        period: following.eventPeriod,
        onPeriod: following.selectEventPeriod,
      ),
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
    this.panelInvites = true,
    this.failureSaid = false,
  });

  final bool failureSaid;
  final HomeFollowingState<CommunityPost> posts;
  final HomeFollowingState<FollowedInstitutionEventDto> events;
  final VoidCallback onRetryPosts;
  final VoidCallback onRetryEvents;
  final VoidCallback onOpenCommunity;
  final VoidCallback? onViewAll;
  final HomeFollowingEventPeriod eventPeriod;
  final ValueChanged<HomeFollowingEventPeriod>? onEventPeriod;
  final bool showAll;
  final bool panelInvites;

  @override
  Widget build(BuildContext context) {
    final hasPosts = _isDrawn(posts, failureSaid);
    final hasEvents = _isDrawn(events, failureSaid);
    if (!hasPosts && !hasEvents) return const SizedBox.shrink();

    final postsEmpty = hasPosts && posts.status == HomeFollowingStatus.empty;
    final eventsEmpty = hasEvents && events.status == HomeFollowingStatus.empty;
    final openList =
        posts.items.isNotEmpty || events.items.isNotEmpty ? onViewAll : null;
    final postsColumn = _PostsColumn(
      onViewAll: openList,
      failureSaid: failureSaid,
      state: posts,
      onRetry: onRetryPosts,
      // At most one panel carries the way into Community: the first shown
      // panel that is empty.
      onOpenCommunity: panelInvites && postsEmpty ? onOpenCommunity : null,
      showAll: showAll,
    );
    final eventsColumn = _EventsColumn(
      onViewAll: hasPosts ? null : openList,
      failureSaid: failureSaid,
      state: events,
      onRetry: onRetryEvents,
      onOpenCommunity:
          panelInvites && !postsEmpty && eventsEmpty ? onOpenCommunity : null,
      period: eventPeriod,
      onPeriod: onEventPeriod,
      showAll: showAll,
    );
    final panels = hasPosts && hasEvents
        ? HomePanelPair(postsColumn, eventsColumn)
        : hasPosts
            ? postsColumn
            : eventsColumn;
    // HomeChapter already owns the reading insets on both layouts.
    return showAll ? _onReadingEdge(context, panels) : panels;
  }
}

class _PostsColumn extends StatelessWidget {
  const _PostsColumn(
      {required this.state,
      required this.onRetry,
      required this.onOpenCommunity,
      this.onViewAll,
      this.showAll = false,
      this.failureSaid = false});
  final VoidCallback? onViewAll;
  final bool failureSaid;
  final HomeFollowingState<CommunityPost> state;
  final VoidCallback onRetry;
  final VoidCallback? onOpenCommunity;
  final bool showAll;

  /// The post column of a profile, whose rows these are.
  static const double _postWidth = 574 - CommunityPostCard.flatActionReach;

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

  /// Opens a post from a Home entry. On the phone the returned future
  /// completes when the post page pops, so the counts are read again once. The
  /// desktop shell completes at push time and keeps the page beside Home.
  Future<void> _openEntry(BuildContext context, CommunityPost post) async {
    final provider = context.read<HomeFollowingProvider?>();
    final refreshCount = provider?.refreshCount;
    final inShell = DesktopShellScope.of(context) != null;
    await _openPost(context, post);
    if (inShell || !context.mounted || provider == null) return;
    if (provider.refreshCount == refreshCount) await provider.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final visiblePosts = context
            .watch<CommunityInteractionsProvider?>()
            ?.withoutDeletedPosts(state.items) ??
        state.items;
    if (state.status == HomeFollowingStatus.hidden ||
        state.status == HomeFollowingStatus.guest) {
      return const SizedBox.shrink();
    }
    final content = switch (state.status) {
      HomeFollowingStatus.loading => Semantics(
          liveRegion: true,
          child: HomeMessage(l10n.commonLoading),
        ),
      HomeFollowingStatus.guest => const SizedBox.shrink(),
      HomeFollowingStatus.empty => HomeMessage(
          l10n.desktopCommunityEmptyFollowingTitle,
          action: onOpenCommunity == null
              ? null
              : HomeLink(l10n.homeExploreCommunity, onOpenCommunity!),
        ),
      HomeFollowingStatus.hidden => HomeMessage(l10n.commonSomethingWentWrong),
      HomeFollowingStatus.failure => failureSaid
          ? const SizedBox.shrink()
          : HomeMessage(l10n.commonDidNotLoad, retry: onRetry),
      HomeFollowingStatus.ready => visiblePosts.isEmpty
          ? HomeMessage(
              l10n.desktopCommunityEmptyFollowingTitle,
              action: onOpenCommunity == null
                  ? null
                  : HomeLink(l10n.homeExploreCommunity, onOpenCommunity!),
            )
          : const SizedBox.shrink(),
    };
    final theme = Theme.of(context);
    // Contained photos keep the source framing. The unused stage belongs
    // to the page, so it must have the same ground in both themes.
    return Theme(
        data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
          surfaceContainerHighest: KubusFamilyColors.of(context).ground,
        )),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HomeHeading.panel(l10n.userProfilePostsTitle, press: onViewAll),
            const SizedBox(height: KubusSpace.s8),
            for (final (index, post) in visiblePosts
                .take(showAll ? visiblePosts.length : 2)
                .indexed) ...[
              if (index > 0)
                SizedBox(height: showAll ? KubusSpace.s55 : KubusSpace.s21),
              if (!showAll)
                _PostEntry(
                  key: ValueKey('home_following_post_${post.id}'),
                  post: post,
                  open: () => _openEntry(context, post),
                )
              else
                LayoutBuilder(
                  key: ValueKey('home_following_post_${post.id}'),
                  builder: (row, box) => ProfilePostsReach(
                    width: math.min(box.maxWidth, _postWidth),
                    child: CommunityPostCard(
                      profileRow: true,
                      post: post,
                      accentColor: row.watch<ThemeProvider>().accentColor,
                      onOpenPostDetail: (item) => _openPost(context, item),
                      onOpenPostMedia: (item, media) =>
                          CommunityPostNavigation.openPost(context, item,
                              media: media),
                      onToggleLike: () => _openPost(
                          context, post, PostDetailInitialAction.like),
                      onOpenComments: () => _openPost(
                          context, post, PostDetailInitialAction.comment),
                      onRepost: () => _openPost(
                          context, post, PostDetailInitialAction.repost),
                      onShare: () => _openPost(
                          context, post, PostDetailInitialAction.share),
                      onToggleBookmark: () => _openPost(
                          context, post, PostDetailInitialAction.bookmark),
                    ),
                  ),
                ),
            ],
            content,
            if (showAll &&
                state.status == HomeFollowingStatus.ready &&
                state.nextCursor != null)
              HomeLink(l10n.communityArtDiscoveryLoadMore, onRetry),
          ],
        ));
  }
}

/// A label the reader can use: the placeholders a post carries when its author
/// is unknown are not names.
String? _usableAuthorLabel(CommunityPost post) {
  final label = post.authorIdentityData.label.trim();
  final lower = label.toLowerCase();
  if (label.isEmpty || lower == 'unknown author' || lower == 'unknown artist') {
    return null;
  }
  return label;
}

/// Who wrote a post and when: the portrait, the name and the age, on both post
/// lists of Home. Opens the profile when there is one.
class HomePostAuthor extends StatelessWidget {
  const HomePostAuthor(this.post, {super.key});
  final CommunityPost post;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final identity = post.authorIdentityData;
    final author = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 44,
            child: Center(
                widthFactor: 1,
                child: HomeIdentityPortrait.fromIdentity(identity, radius: 17)),
          ),
          const SizedBox(width: KubusSpace.s13),
          Flexible(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KubusFamilyBrandText(identity.label,
                  style: type.rowTitle,
                  maxLines: kubusLargeText(context) ? 2 : 1,
                  overflow: TextOverflow.ellipsis),
              Text(CommunityPostCard.age(context, post), style: type.small),
            ]),
          ),
        ]);
    if (!identity.canOpenProfile) return ExcludeSemantics(child: author);
    return KeyedSubtree(
      key: ValueKey('home-follow-post-author-${post.id}'),
      child: KubusFlatTap(
        onTap: () => openProfileIdentity(context, identity),
        child: author,
      ),
    );
  }
}

/// The words of a post on Home and, for a repost, whose post it was.
({String words, String? repostLine}) homePostWords(
    BuildContext context, CommunityPost post) {
  final l10n = AppLocalizations.of(context)!;
  final original = post.postType == 'repost' ? post.originalPost : null;
  final originalLabel = original == null ? null : _usableAuthorLabel(original);
  // The reposter's own words when they wrote any, otherwise the original's.
  final words =
      post.content.trim().isNotEmpty ? post.content : original?.content ?? '';
  return (
    words: words,
    repostLine: post.postType != 'repost'
        ? null
        : originalLabel == null
            ? l10n.homeFollowRepost
            : l10n.homeFollowRepostOf(originalLabel),
  );
}

class _PostEntry extends StatelessWidget {
  const _PostEntry({super.key, required this.post, required this.open});
  final CommunityPost post;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final identity = post.authorIdentityData;
    final original = post.postType == 'repost' ? post.originalPost : null;
    final (:words, :repostLine) = homePostWords(context, post);
    final hasWords = words.trim().isNotEmpty;
    final ownMedia = communityPostMediaUrls(post);
    final previewPost =
        ownMedia.isNotEmpty || original == null ? post : original;
    final compactMedia = communityPostPreviewMediaUrls(previewPost);
    final hasCounts =
        post.likeCount > 0 || post.commentCount > 0 || post.shareCount > 0;
    final counts = [
      if (post.likeCount > 0) l10n.communityPostLikesCount(post.likeCount),
      if (post.commentCount > 0) l10n.commonCommentsCount(post.commentCount),
      if (post.shareCount > 0) l10n.communityPostRepostsCount(post.shareCount),
    ];
    // The post target is named by its author first, then the words, then the
    // counts; a repost adds its line.
    final targetLabel = [
      identity.label,
      if (repostLine != null) repostLine,
      hasWords ? words.trim() : l10n.commonPost,
      ...counts,
    ].join(', ');
    return KubusFlatTap.around(
      onTap: open,
      child: Semantics(
        label: targetLabel,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: KubusSpace.s8,
              children: [
                HomePostAuthor(post),
                if (repostLine != null)
                  ExcludeSemantics(
                    child: Text(repostLine,
                        style: type.small,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                if (hasWords)
                  ExcludeSemantics(
                    child: KubusFamilyBrandText(words,
                        style: type.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ),
                if (hasCounts)
                  KeyedSubtree(
                    key: ValueKey('home-follow-post-counts-${post.id}'),
                    child:
                        ExcludeSemantics(child: CommunityPostCard.counts(post)),
                  ),
              ],
            ),
          ),
          if (compactMedia.isNotEmpty) ...[
            const SizedBox(width: KubusSpace.s13),
            SizedBox.square(
              dimension: KubusSpace.s55,
              child: CommunityPostMediaCarousel(
                mediaUrls: compactMedia,
                compact: true,
                squareCorners: true,
                compactAspectRatio: 1,
              ),
            ),
          ],
        ]),
      ),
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
      this.onViewAll,
      this.showAll = false,
      this.failureSaid = false});
  final VoidCallback? onViewAll;
  final bool failureSaid;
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
        HomeFollowingEventPeriod.upcoming => l10n.eventManagerFilterUpcoming,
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
      HomeFollowingStatus.loading => Semantics(
          liveRegion: true,
          child: HomeMessage(l10n.commonLoading),
        ),
      HomeFollowingStatus.guest => const SizedBox.shrink(),
      HomeFollowingStatus.empty => HomeMessage(
          l10n.homeBoardNoEvents,
          action: onOpenCommunity == null
              ? null
              : HomeLink(l10n.homeExploreCommunity, onOpenCommunity!),
        ),
      HomeFollowingStatus.hidden => const SizedBox.shrink(),
      HomeFollowingStatus.failure => failureSaid
          ? const SizedBox.shrink()
          : HomeMessage(l10n.commonDidNotLoad, retry: onRetry),
      HomeFollowingStatus.ready => const SizedBox.shrink(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeHeading.panel(
          l10n.homeRailEventsTitle,
          // Keep the popup owned by the list route during account changes.
          trailing: onPeriod == null
              ? null
              : DropdownButton<HomeFollowingEventPeriod>(
                  underline: const SizedBox.shrink(),
                  icon: const SizedBox.shrink(),
                  selectedItemBuilder: (context) => [
                    for (final choice in _periodChoices)
                      HomeChoiceLabel(
                        _periodLabel(l10n, choice),
                        selected: choice == period,
                        disclosure: true,
                      ),
                  ],
                  style: KubusFamilyType.of(context).control,
                  dropdownColor: KubusFamilyColors.of(context).ground,
                  itemHeight: null,
                  menuWidth:
                      MediaQuery.textScalerOf(context).scale(KubusSpace.s144),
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
        ),
        const SizedBox(height: KubusSpace.s8),
        for (final (index, event)
            in state.items.take(showAll ? state.items.length : 4).indexed) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s21),
          _FollowedEventRow(key: ValueKey(event.id), record: event),
        ],
        content,
        if (showAll &&
            state.status == HomeFollowingStatus.ready &&
            state.nextCursor != null)
          HomeLink(l10n.communityArtDiscoveryLoadMore, onRetry),
        if (onViewAll != null) ...[
          // The heading's place belongs to the choice that changes the rows;
          // the way to the rest follows the rows it continues.
          const SizedBox(height: KubusSpace.s21),
          HomeLink(l10n.mapFilterAll, onViewAll!, start: true),
        ],
      ],
    );
  }
}

class _FollowedEventRow extends StatelessWidget {
  const _FollowedEventRow({super.key, required this.record});
  final FollowedInstitutionEventDto record;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final event = record.event;
    final starts = EventScheduleTime.wall(event.startsAtRaw ?? event.startsAt,
        timeZone: record.timeZone, hasTime: record.startsAtHasTime);
    final date = starts == null
        ? l10n.commonNotAvailable
        : MaterialLocalizations.of(context).formatShortDate(starts);
    final time = starts == null || !record.startsAtHasTime
        ? null
        : KubusDateFormat.wallClock(context, starts);
    final venue = [record.venue?['name'] ?? event.locationName, event.city]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(' · ');
    final detail =
        [date, if (time != null) time, if (venue.isNotEmpty) venue].join(' · ');
    return HomeRow.programme(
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
      height: KubusSpace.s55,
      programme: (
        caption: starts == null
            ? ''
            : DateFormat.MMM(l10n.localeName).format(starts),
        day: starts?.day.toString() ?? '',
        year: starts != null && starts.year != DateTime.now().year
            ? starts.year.toString()
            : null,
        line: starts == null
            ? ''
            : (starts.year != DateTime.now().year
                    ? KubusDateFormat.dMMMy(l10n.localeName)
                    : KubusDateFormat.dMMM(l10n.localeName))
                .format(starts),
        detail: [
          if (starts == null) date,
          // A line never begins with the dot.
          if (venue.isNotEmpty) venue.replaceAll(' · ', '\u00a0· '),
          // Keep the day period with the hour even in a narrow text column.
          if (time != null) time.replaceAll(' ', '\u00a0'),
        ].join('\u00a0· '),
      ),
    );
  }
}
