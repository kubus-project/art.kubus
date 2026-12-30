import 'dart:async';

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
import '../../utils/kubus_family_tokens.dart';
import '../../utils/community_post_navigation.dart';
import '../../utils/restoring_scroll_controller.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/home/home_parts.dart' show HomeMessage;
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/profile_gone_body.dart';
import '../../widgets/states/kubus_product_states.dart';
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

  /// Shown with the word where it is known, so the page says whose posts these
  /// are without a second request.
  final String? displayName;

  /// The desktop shell around the page has the menu and Back.
  final bool embedded;

  /// Somebody else's posts, or one's own as others see them.
  final bool publicOnly;

  /// The profile the page before this one already holds.
  final ProfileCriticalPackage? initialCriticalPackage;

  @override
  KubusPlace? get desktopPlace => KubusPlace.community;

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
    _scrollController = RestoringScrollController('posts:${widget.userId}');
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
    // A page that comes back to a place further down, or whose posts do not
    // fill the window, is never scrolled to its end: it asks by itself.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadMore();
    });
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
    if (!_scrollController.hasClients || !_controller.postsReadSucceeded) {
      return;
    }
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

  /// A post's action row starts left of its column; everything else on the
  /// page stands on the column itself.
  static Widget _onColumn(Widget child) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: CommunityPostCard.flatActionReach,
          ),
          child: child,
        ),
      );

  /// The profile's own post column, with the reach of the action row.
  static const double _postWidth = 574;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final accent = context.watch<ThemeProvider>().accentColor;
    // A like or a save on a row shows at once.
    final interactions = context.watch<CommunityInteractionsProvider>();
    context.watch<SavedItemsProvider?>();
    final profile = context.watch<ProfileProvider>();
    final posts = interactions.withoutDeletedPosts(_controller.posts);
    final name = (widget.displayName ?? _controller.user?.name ?? '').trim();
    final embedded =
        widget.embedded || DesktopPagePresentation.maybeOf(context) != null;
    final gone = _controller.criticalLoadNotFound;
    final failed = _controller.criticalLoadFailedTransiently;

    Widget post(int index) {
      final post = posts[index];
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _postWidth),
          child: CommunityPostCard(
            post: post,
            accentColor: accent,
            onOpenPostDetail: (target) =>
                CommunityPostNavigation.openPost(context, target),
            onOpenPostMedia: (target, media) =>
                CommunityPostNavigation.openPost(context, target, media: media),
            onToggleLike: () => CommunityPostNavigation.like(context, post),
            onOpenComments: () =>
                CommunityPostNavigation.comment(context, post),
            onRepost: () => CommunityPostNavigation.repost(context, post),
            onShare: () => CommunityPostNavigation.share(context, post),
            onToggleBookmark: () =>
                CommunityPostNavigation.bookmark(context, post),
            profileRow: true,
            flatFeed: !embedded,
            desktopFeed: embedded,
          ),
        ),
      );
    }

    return KubusAccountWatch(
      onChanged: (_, __) => _onAccountChanged(),
      child: CommunityMediaViewport(
        child: KubusPage(
          title: l10n.userProfilePostsTitle,
          place: profile.isCurrentAccount(widget.userId)
              ? KubusPlace.profile
              : KubusPlace.community,
          embedded: embedded,
          shellMenu: embedded,
          controller: _scrollController,
          contentReach: CommunityPostCard.flatActionReach,
          // With the profile in hand only its posts are read again.
          onRefresh: () => _controller.user == null
              ? _load(forceRefresh: true)
              : _loadPosts(),
          // The page of a missing profile has a word of its own.
          showTitle: !gone,
          sideReads: true,
          side: [
            if (name.isNotEmpty && !gone) ...[
              Semantics(
                header: true,
                child: KubusFamilyBrandText(name, style: type.subheading),
              ),
              const SizedBox(height: KubusSpace.s34),
            ],
          ],
          slivers: [
            if (gone)
              _onColumn(const ProfileGoneBody(scrolls: false))
            else if (failed)
              _onColumn(
                HomeMessage(
                  l10n.commonDidNotLoad,
                  retry: () => unawaited(_load(forceRefresh: true)),
                ),
              )
            else if (posts.isNotEmpty) ...[
              SliverList.separated(
                itemCount: posts.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: KubusSpace.s55),
                itemBuilder: (_, index) => post(index),
              ),
              if (_foot(l10n, type) case final foot?)
                _onColumn(
                  Padding(
                    padding: const EdgeInsets.only(top: KubusSpace.s34),
                    child: foot,
                  ),
                ),
            ] else if (_controller.postsLoading)
              _onColumn(const KubusSectionLoading(rows: 3, rowHeight: 89))
            else if (_controller.postsError != null)
              _onColumn(
                HomeMessage(
                  l10n.commonDidNotLoad,
                  retry: () => unawaited(_loadPosts()),
                ),
              )
            else
              _onColumn(Text(l10n.profilePostsEmptySentence, style: type.body)),
          ],
        ),
      ),
    );
  }

  /// What stands under the last post read so far.
  Widget? _foot(AppLocalizations l10n, KubusFamilyType type) {
    if (_controller.loadingMore) {
      return const Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox.square(
          dimension: 24,
          child: InlineLoading(tileSize: 4),
        ),
      );
    }
    if (_controller.postsError != null) {
      return Semantics(
        container: true,
        liveRegion: true,
        child: HomeMessage(
          l10n.commonDidNotLoad,
          retry: _controller.postsRefreshFailed
              ? () => unawaited(_loadPosts())
              : _loadMore,
        ),
      );
    }
    if (_controller.isLastPage) {
      return Text(l10n.userProfileNoMorePostsLabel, style: type.small);
    }
    return null;
  }
}
