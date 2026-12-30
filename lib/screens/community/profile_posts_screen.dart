import 'dart:async';
import 'dart:math' as math;

import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/profile_package.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/profile_package_controller.dart';
import '../../providers/profile_provider.dart';
import '../../services/profile_package_service.dart';
import '../../providers/saved_items_provider.dart';
import '../../providers/themeprovider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/community_post_navigation.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/home/home_parts.dart' show HomeMessage;
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/profile/family_page_measure.dart';
import '../../widgets/profile/profile_gone_body.dart';
import '../desktop/desktop_shell_scope.dart';

/// The complete post history of one profile.
///
/// The profile itself shows a bounded preview and sends the rest here. That is
/// the whole point: paging belongs on a screen whose job is the list, not above
/// a profile's closing statistics where it would make the bottom of the page
/// unreachable.
class ProfilePostsScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const ProfilePostsScreen({
    super.key,
    required this.userId,
    this.username,
    this.displayName,
    this.embedded = false,
    this.publicOnly = false,
    this.initialCriticalPackage,
  });

  final String userId;
  final String? username;

  /// Shown in the header where it is known, so the screen says whose posts
  /// these are without a second request.
  final String? displayName;

  /// A hosted list keeps the profile name in its heading and omits the AppBar.
  final bool embedded;

  /// Somebody else's posts, or one's own as others see them.
  final bool publicOnly;

  /// The profile the page before this one already holds.
  final ProfileCriticalPackage? initialCriticalPackage;

  @override
  State<ProfilePostsScreen> createState() => _ProfilePostsScreenState();
}

class _ProfilePostsScreenState extends State<ProfilePostsScreen> {
  late final ProfilePackageController _controller;
  late final ScrollController _scrollController;
  late final ProfileProvider _profileProvider;

  @override
  void initState() {
    super.initState();
    _profileProvider = context.read<ProfileProvider>();
    _controller = ProfilePackageController(
      walletAddress: widget.userId,
      username: widget.username,
      publicPostsOnly: widget.publicOnly ||
          !context.read<ProfileProvider>().isCurrentAccount(widget.userId),
      initialCriticalPackage: widget.initialCriticalPackage,
      currentViewerAuthorFilter: _ownAuthor,
    );
    _controller.addListener(_onControllerChanged);
    _scrollController = ScrollController();
    _scrollController.addListener(_maybeLoadMore);
    unawaited(_load());
  }

  /// The author the signed-in account is, on its own list. Null for a visitor,
  /// for "Public view" and for an account that names no author yet: those read
  /// the public profile first.
  ProfilePostAuthorFilter? _ownAuthor() {
    if (widget.publicOnly ||
        !_profileProvider.isCurrentAccount(widget.userId)) {
      return null;
    }
    final author =
        profilePostAuthorFilterForAccount(_profileProvider.currentUser);
    return author.isScoped ? author : null;
  }

  @override
  void dispose() {
    _scrollController.removeListener(_maybeLoadMore);
    _scrollController.dispose();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onAccountChanged() {
    final profile = context.read<ProfileProvider>();
    _controller.resetPostsForViewerChange(
      publicOnly: widget.publicOnly || !profile.isCurrentAccount(widget.userId),
    );
    // A page opened with the profile needs no second read of it for whoever
    // reads on.
    final held = widget.initialCriticalPackage;
    if (_controller.user == null && held != null) {
      _controller.applyCritical(held, isFollowingOverride: false);
    }
    if (_controller.user == null) {
      unawaited(_load(forceRefresh: true));
    } else {
      unawaited(_loadPosts());
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // The owner's list never asks for the public profile: a private one
    // answers a public read as gone.
    if (_ownAuthor() != null) {
      // Not inside initState, where the texts cannot be read yet.
      await null;
      return _loadPosts();
    }
    await _controller.load(
      forceRefresh: forceRefresh,
      includeExtended: false,
    );
    if (!mounted) return;
    if (_controller.user == null) return;
    await _loadPosts();
  }

  Future<void> _loadPosts() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    await _controller.loadPosts(
      savedItemsProvider: context.read<SavedItemsProvider>(),
      interactionsProvider: context.read<CommunityInteractionsProvider>(),
      errorMessage: l10n?.commonDidNotLoad,
    );
  }

  void _maybeLoadMore() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels < position.maxScrollExtent - 320) return;
    if (_controller.isLastPage || _controller.loadingMore) return;
    // A failed page waits for the footer's Retry instead of re-firing on
    // every scroll tick.
    if (_controller.postsError != null) return;
    _loadMore();
  }

  void _loadMore() {
    final l10n = AppLocalizations.of(context);
    unawaited(
      _controller.loadMorePosts(
        savedItemsProvider: context.read<SavedItemsProvider>(),
        interactionsProvider: context.read<CommunityInteractionsProvider>(),
        errorMessage: l10n?.userProfilePostsLoadMoreFailedDescription,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final accent = context.watch<ThemeProvider>().accentColor;
    // A like or a save on a row shows at once.
    final interactions = context.watch<CommunityInteractionsProvider>();
    context.watch<SavedItemsProvider?>();
    final posts = interactions.withoutDeletedPosts(_controller.posts);
    final name = (widget.displayName ?? _controller.user?.name ?? '').trim();
    final titleStyle = KubusTypography.content(
      fontSize: 34,
      height: 38 / 34,
      fontWeight: FontWeight.w800,
      color: roles.foreground,
    );
    final sectionStyle = KubusTypography.content(
      fontSize: 21,
      height: 25 / 21,
      fontWeight: FontWeight.w800,
      color: roles.foreground,
    );

    final embedded =
        widget.embedded || DesktopPagePresentation.maybeOf(context) != null;
    final heading = Padding(
      padding: const EdgeInsets.only(bottom: KubusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (name.isNotEmpty)
            Semantics(
              header: true,
              child: KubusFamilyBrandText(name, style: titleStyle),
            ),
          if (name.isNotEmpty) const SizedBox(height: KubusSpacing.lg),
          Semantics(
            header: true,
            child: Text(l10n.userProfilePostsTitle, style: sectionStyle),
          ),
        ],
      ),
    );
    const loading = Center(child: InlineLoading(width: 40, height: 40));
    final body = CommunityMediaViewport(
      child: RefreshIndicator(
        // With the profile in hand only its posts are read again.
        onRefresh: () =>
            _controller.user == null ? _load(forceRefresh: true) : _loadPosts(),
        color: accent,
        child: _controller.postsLoading && posts.isEmpty
            ? embedded
                ? Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(KubusSpacing.md),
                        child: heading,
                      ),
                      loading,
                    ],
                  )
                : loading
            : ListView.separated(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  // A post's action row starts left of its column, so the
                  // list starts there too and everything else steps in.
                  embedded
                      ? 0
                      : KubusSpace.s21 - CommunityPostCard.flatActionReach,
                  KubusSpacing.lg,
                  embedded ? 0 : KubusSpace.s21,
                  KubusSpacing.xxl,
                ),
                // Header, the posts, then the paging foot.
                itemCount: _controller.criticalLoadFailedTransiently ||
                        _controller.criticalLoadNotFound
                    ? 1
                    : posts.isEmpty
                        ? 2
                        : posts.length + 2,
                separatorBuilder: (_, index) => SizedBox(
                  height: index == 0 ? KubusSpacing.lg : KubusSpace.s55,
                ),
                itemBuilder: (context, index) {
                  Widget onColumn(Widget child) => Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: CommunityPostCard.flatActionReach,
                        ),
                        child: child,
                      );
                  if (_controller.criticalLoadFailedTransiently) {
                    return onColumn(
                      Center(
                        child: HomeMessage(
                          l10n.commonDidNotLoad,
                          retry: () => unawaited(_load(forceRefresh: true)),
                        ),
                      ),
                    );
                  }
                  if (_controller.criticalLoadNotFound) {
                    return onColumn(const ProfileGoneBody());
                  }
                  if (index == 0) return onColumn(heading);
                  if (posts.isEmpty) {
                    final error = _controller.postsError;
                    if (error != null) {
                      return onColumn(
                        Padding(
                          padding: const EdgeInsets.only(top: KubusSpacing.sm),
                          child: HomeMessage(
                            l10n.commonDidNotLoad,
                            retry: () => unawaited(_loadPosts()),
                          ),
                        ),
                      );
                    }
                    return onColumn(
                      Padding(
                        padding: const EdgeInsets.only(top: KubusSpace.s8),
                        child: Text(
                          l10n.profilePostsEmptySentence,
                          style: KubusFamilyType.of(context).body,
                        ),
                      ),
                    );
                  }
                  if (index <= posts.length) {
                    final post = posts[index - 1];
                    return CommunityPostCard(
                      post: post,
                      accentColor: accent,
                      onOpenPostDetail: (target) =>
                          CommunityPostNavigation.openPost(context, target),
                      onOpenPostMedia: (target, media) =>
                          CommunityPostNavigation.openPost(
                        context,
                        target,
                        media: media,
                      ),
                      onToggleLike: () =>
                          CommunityPostNavigation.like(context, post),
                      onOpenComments: () =>
                          CommunityPostNavigation.comment(context, post),
                      onRepost: () =>
                          CommunityPostNavigation.repost(context, post),
                      onShare: () =>
                          CommunityPostNavigation.share(context, post),
                      onToggleBookmark: () =>
                          CommunityPostNavigation.bookmark(context, post),
                      profileRow: true,
                      flatFeed: !embedded,
                      desktopFeed: embedded,
                    );
                  }
                  if (_controller.loadingMore) {
                    return onColumn(
                      const Padding(
                        padding:
                            EdgeInsets.symmetric(vertical: KubusSpacing.md),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: InlineLoading(tileSize: 4),
                          ),
                        ),
                      ),
                    );
                  }
                  if (_controller.postsError != null) {
                    return onColumn(
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: KubusSpacing.sm,
                          ),
                          child: HomeMessage(
                            l10n.commonDidNotLoad,
                            retry: _controller.postsRefreshFailed
                                ? () => unawaited(_loadPosts())
                                : _loadMore,
                          ),
                        ),
                      ),
                    );
                  }
                  if (_controller.isLastPage) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: KubusSpacing.sm,
                      ),
                      child: Center(
                        child: Text(
                          l10n.userProfileNoMorePostsLabel,
                          style: KubusTextStyles.sectionSubtitle.copyWith(
                            color: roles.foregroundMuted,
                          ),
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
      ),
    );

    const maxFrameWidth = 1440.0;
    const readingColumnWidth = 574.0;

    final pageBody = LayoutBuilder(
      builder: (context, constraints) {
        final frameWidth =
            math.min(constraints.maxWidth, maxFrameWidth).toDouble();
        final grid = KubusGrid.forWidth(frameWidth);
        final columnStart = grid.readingX;
        final columnWidth = math
            .min(
              readingColumnWidth,
              math.max(0, frameWidth - columnStart - grid.gutter),
            )
            .toDouble();
        return Center(
          child: SizedBox(
            key: const ValueKey<String>('profile-posts-page-frame'),
            width: frameWidth,
            height: constraints.maxHeight,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: EdgeInsetsDirectional.only(start: columnStart),
                child: SizedBox(
                  key: const ValueKey<String>('profile-posts-reading-column'),
                  width: columnWidth,
                  height: constraints.maxHeight,
                  child: body,
                ),
              ),
            ),
          ),
        );
      },
    );

    if (embedded) {
      return KubusAccountWatch(
        onChanged: (_, __) => _onAccountChanged(),
        child: Material(
          color: KubusFamilyColors.of(context).ground,
          child: pageBody,
        ),
      );
    }

    return KubusAccountWatch(
      onChanged: (_, __) => _onAccountChanged(),
      child: FamilyPageMeasure(
        child: Scaffold(
          backgroundColor: KubusFamilyColors.of(context).ground,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(kToolbarHeight),
            child: SafeArea(
              bottom: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final frameWidth =
                      math.min(constraints.maxWidth, maxFrameWidth).toDouble();
                  final grid = KubusGrid.forWidth(frameWidth);
                  final start = grid.readingX + grid.gutter;
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(start: start),
                      child: IconButton(
                        tooltip: l10n.commonBack,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: KubusIcon(
                          KubusGlyph.back,
                          color: KubusFamilyColors.of(context).ink,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          body: pageBody,
        ),
      ),
    );
  }
}
