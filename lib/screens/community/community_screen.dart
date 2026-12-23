// NOTE: use_build_context_synchronously lint handled per-instance; avoid file-level ignore

import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/glass_components.dart';
// NOTE: use_build_context_synchronously lint handled per-instance; avoid file-level ignore
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import '../../widgets/community/community_post_token_chip.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/community_search_results.dart';
import '../../utils/search_suggestions.dart';
import '../../utils/user_profile_navigation.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/home/home_following_section.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/keyboard_inset_padding.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/common/kubus_flat_tap.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/achievement/badge_unlock.dart';
import '../../widgets/forms/kubus_form.dart'
    show KubusFlatFieldNode, kubusFlatFieldDecoration, kubusFlatFieldTextStyle;
import '../../widgets/profile_identity_summary.dart';
import '../../widgets/community/community_compose_intent_resumer.dart';
import '../../widgets/community/post_like_settlement.dart';
import '../../services/pending_action_executor.dart';
import '../../widgets/community/community_post_card.dart';
import '../../widgets/community/community_post_options_sheet.dart';
import '../../widgets/community/community_search_institution_tile.dart';
import '../../widgets/community/community_subject_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/app_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:location/location.dart' as loc;
import '../../services/walking_location_service.dart';
import '../../features/map/navigation/walking_navigation_models.dart';
import '../../providers/themeprovider.dart';
import '../../providers/config_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_comments_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/home_following_provider.dart';
import '../../providers/task_provider.dart';
import '../../models/community_group.dart';
import '../../services/backend_api_service.dart';
import '../../services/stored_wallet_address.dart';
import '../../services/community_post_save_controller.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/profile_package_mutation_tracker.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart' as share_types;
import '../../community/community_timeline.dart';
import '../../community/community_feed_owner_selection.dart';
import '../../providers/community_session.dart';
import '../../utils/map_navigation.dart';
import 'post_detail_screen.dart';
import 'group_feed_screen.dart';
import '../web3/achievements/achievements_page.dart';
import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../community/community_composer_media.dart';
import '../../community/community_post_text_limits.dart';
import '../../community/community_upload_feedback.dart';
import '../../widgets/community/community_composer_character_counter.dart';
import '../../widgets/community/community_composer_media_tray.dart';
import '../../providers/app_refresh_provider.dart';
import '../../services/socket_service.dart';
import '../../providers/notification_provider.dart';
import '../../providers/chat_provider.dart';
import 'messages_screen.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/profile_provider.dart';
import '../../utils/app_animations.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/community_screen_utils.dart';
import '../../utils/home/home_quick_action_executor.dart';
import '../../utils/home/home_quick_action_models.dart';
import '../../utils/institution_navigation.dart';
import '../../widgets/community/community_composer_controls.dart';
import '../../widgets/community/community_composer_layout.dart';
import '../../widgets/community/community_expandable_fab.dart';
import '../../widgets/community/community_group_card.dart';
import 'community_group_creation.dart';
import '../../widgets/community/community_group_picker_content.dart';
import '../../widgets/community/community_group_sections.dart';
import '../../widgets/community/community_likes_sheet.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_distance_format.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../widgets/community/community_feed_header.dart';
import '../../widgets/community/community_new_posts_banner.dart';
import '../../widgets/community/contextual_contribution_card.dart';
import '../../widgets/community/community_search_actions.dart';
import '../../widgets/community/community_search_bar.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/art_discovery_sources.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import '../../widgets/search/kubus_search_config.dart';
import '../../widgets/search/kubus_search_controller.dart';
import '../../widgets/search/kubus_search_result.dart';
import '../../widgets/search/kubus_general_search.dart' as kubus_search;
import '../home_updates_screen.dart';
import '../../widgets/common/kubus_focus_ring.dart';
import '../../widgets/common/kubus_reading_order.dart';

part 'community_screen_parts/community_screen_p1.dart';
part 'community_screen_parts/community_screen_p2.dart';
part 'community_screen_parts/community_screen_p3.dart';
part 'community_screen_parts/community_screen_p4.dart';
part 'community_screen_parts/community_screen_p5.dart';

enum CommunityFeedType { following, discover }

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with TickerProviderStateMixin {
  /// setState shim for methods extracted into part-file extensions
  /// (State.setState is @protected and not callable from extensions).
  void _applyState(VoidCallback fn) => setState(fn);

  // Extension method tear-offs create fresh closures. Retain the registered
  // callbacks so dispose removes the same listeners from the shared socket.
  late final NotificationCallback _postListener = _handleIncomingPost;
  late final NotificationCallback _notificationListener =
      _onSocketNotificationForCommunity;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late AnimationController _bellController;
  late Animation<double> _bellScale;
  late AnimationController _messagePulseController;
  late Animation<double> _messageScale;
  int _messageUnreadCount = 0;
  int _bellUnreadCount = 0;
  bool _animationsInitialized = false;
  int _lastHandledComposerOpenNonce = 0;

  late TabController _tabController;
  // The section the last tab change landed on.
  int _lastTabIndex = 0;
  bool _communitySearchVisible = false;
  // The keyboard rises only when the search icon opened the field; a #tag tap
  // opens it unfocused so the keyboard does not cover the filtered feed.
  bool _communitySearchAutofocus = false;

  // The family gutter.
  static const double _feedGutter = 21;

  // The widest the Feed column grows: 560 px of post plus the two gutters.
  static const double _feedColumnMaxWidth = 602;

  // On a screen wider than the column (tablet width, up to the desktop
  // breakpoint) the extra room is split into two side margins. They are
  // padding inside the head and inside each section's own scroll view, not a
  // box around the scroll views, so a drag, a pull to refresh or a section
  // swipe that starts in a margin works as it does over the content.
  // Measured in [build] from the room the Feed is given.
  double _feedColumnExtraInset = 0;

  double get _feedHorizontalInset => _feedGutter + _feedColumnExtraInset;

  /// Contract 7.6: from the lowest element of the head (the composer line or
  /// the last section) to the first content of every section.
  static const double _feedHeadContentGap = 34;

  static const int _tabCount = 4;

  // The tabs run in the order the Feed head lists its sections.
  int get _tabForYou => 0;
  int get _tabFollowing => 1;
  int get _tabGroups => 2;
  int get _tabArt => 3;

  // Community data
  final _following = CommunityTimeline(true);
  final _discover = CommunityTimeline(false);
  CommunityTimeline get _timeline =>
      _activeFeed == CommunityFeedType.following ? _following : _discover;
  List<CommunityPost> get _communityPosts => _timeline.posts;
  set _communityPosts(List<CommunityPost> rows) => _timeline.posts = rows;
  List<CommunityPost> get _followingFeedPosts => _following.posts;
  set _followingFeedPosts(List<CommunityPost> rows) => _following.posts = rows;
  List<CommunityPost> get _discoverFeedPosts => _discover.posts;
  set _discoverFeedPosts(List<CommunityPost> rows) => _discover.posts = rows;
  // A like the continuation confirms for a post in this feed is shown on its
  // card at once, without reloading the list or moving the scroll position.
  late final PostLikeSettlementWatcher _likeSettlements =
      PostLikeSettlementWatcher(
    _applySettledPostLike,
    onLikeStarted: _applyStartedPostLike,
    onLikeAttemptEnded: _applyEndedPostLike,
  );
  List<CommunityPost> _artFeedPosts = [];
  final Set<String> _expandedCommentPostIds = <String>{};

  final Map<String, TextEditingController> _inlineCommentControllers =
      <String, TextEditingController>{};
  final Map<String, String?> _inlineReplyToCommentIds = <String, String?>{};
  bool get _isLoading => _timeline.loading;
  CommunityFeedType _activeFeed = CommunityFeedType.following;
  // Change detection snapshot only; the live answer always comes from
  // ProfileProvider.isSignedIn.
  bool? _lastObservedProfileSignedIn;
  final _feedOwnerSelection = CommunityFeedOwnerSelection();
  bool _applyingProfileDefault = false;
  // Avatar cache removed - ChatProvider or UserService are used for user avatars
  // Scroll controller for the feed to detect when user is away from top
  late ScrollController _feedScrollController;
  late final TextEditingController _groupSearchController;
  late final KubusSearchController _communitySearchController;
  Timer? _groupSearchDebounce;
  Timer? _postFeedStartupTimer;
  late final VoidCallback _stopGroupResetListener;
  final Set<String> _groupActionsInFlight = <String>{};
  final Set<String> _deleteDialogOpenPostIds = <String>{};
  final Set<String> _deleteInFlightPostIds = <String>{};

  // Buffered incoming posts when user is scrolled away from top
  final List<CommunityPost> _bufferedIncomingPosts = [];
  // Keep ids of posts we just created locally to suppress duplicate socket echoes
  final Set<String> _recentlyCreatedPostIds = <String>{};

  // New post state
  final TextEditingController _newPostController = TextEditingController();
  TextEditingController? _composerTagController;
  TextEditingController? _composerMentionController;
  bool _isPostingNew = false;
  bool _composerSubmitting = false;
  final CommunityComposerMediaController _composerMedia =
      CommunityComposerMediaController(
    maxItems: communityComposerMaxMediaItems(),
  );
  AppRefreshProvider? _appRefreshProvider;
  int _lastCommunityRefreshVersion = 0;
  int _lastGlobalRefreshVersion = 0;

  @override
  void initState() {
    super.initState();
    // Guests have no follow graph yet: an empty "Following" tab would be the
    // first thing they see, so they land on Discover instead.
    var isSignedIn = true;
    try {
      isSignedIn = Provider.of<ProfileProvider>(
        context,
        listen: false,
      ).isSignedIn;
    } catch (_) {}
    _lastObservedProfileSignedIn = isSignedIn;
    // Listen for tab changes to load appropriate content
    _tabController = _createTabController(
      isSignedIn ? _tabFollowing : _tabForYou,
      reducedMotion: WidgetsBinding
          .instance.platformDispatcher.accessibilityFeatures.disableAnimations,
    );
    // Seed once. The last completed request does not own the active edit.
    final groupHub = context.read<CommunityHubProvider>();
    _groupSearchController =
        TextEditingController(text: groupHub.requestedGroupSearchQuery);
    _stopGroupResetListener = groupHub.listenForAccountReset(() {
      _following.reset();
      _discover.reset();
      _bufferedIncomingPosts.clear();
      _recentlyCreatedPostIds.clear();
      _groupSearchDebounce?.cancel();
      _groupSearchController.clear();
      _newPostController.clear();
      _isPostingNew = false;
      _composerSubmitting = false;
      _composerTagController?.clear();
      _composerMentionController?.clear();
      _composerMedia.clear(accountChanged: true);
      _groupActionsInFlight.clear();
      _deleteDialogOpenPostIds.clear();
      _deleteInFlightPostIds.clear();
      for (final controller in _inlineCommentControllers.values) {
        controller.clear();
      }
      _inlineReplyToCommentIds.clear();
      // AccountIdentity listeners run synchronously in registration order.
      // Read the profile owner after that dispatch has finished, then load the
      // matching feed. On sign-in the profile itself may still arrive later;
      // didChangeDependencies follows that owner transition as well.
      scheduleMicrotask(() {
        if (!mounted) return;
        final profile = Provider.of<ProfileProvider>(
          context,
          listen: false,
        );
        final isSignedIn = profile.isSignedIn;
        _feedOwnerSelection.reset(
          profileHydrationPending: profile.isAccountProfileHydrationPending,
        );
        final feedChanged = _selectFeedForProfile(isSignedIn);
        if (!feedChanged) _startInitialCommunityLoad(startupWork: false);
      });
    });
    _communitySearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.community,
        limit: 12,
      ),
    );
    _communitySearchController.addListener(
      _handleCommunitySearchControllerChanged,
    );
    _activeFeed =
        isSignedIn ? CommunityFeedType.following : CommunityFeedType.discover;
    _startInitialCommunityLoad();

    // Feed scroll controller to detect whether user is at top
    _feedScrollController = ScrollController();
    _feedScrollController.addListener(() {
      try {
        // If user scrolled to near-top and we have buffered posts, prepend them
        if (_feedScrollController.hasClients &&
            _feedScrollController.offset <= 120 &&
            _bufferedIncomingPosts.isNotEmpty) {
          _prependBufferedPosts();
        }
      } catch (_) {}
    });

    // Listen for config provider changes to reload data
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final configProvider = Provider.of<ConfigProvider>(
        context,
        listen: false,
      );
      configProvider.addListener(_onConfigChanged);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _appRefreshProvider = Provider.of<AppRefreshProvider>(
          context,
          listen: false,
        );
        _lastCommunityRefreshVersion =
            _appRefreshProvider?.communityVersion ?? 0;
        _lastGlobalRefreshVersion = _appRefreshProvider?.globalVersion ?? 0;
        _appRefreshProvider?.addListener(_onAppRefreshTriggered);
      } catch (_) {}
    });
  }

  /// The sections' controller. With reduced motion a section changes at once
  /// (contract 11): the framework does not shorten this controller, and
  /// [TabBarView] reads the duration from it, not from `animateTo`.
  TabController _createTabController(
    int initialIndex, {
    required bool reducedMotion,
  }) {
    _lastTabIndex = initialIndex;
    return TabController(
      length: _tabCount,
      vsync: this,
      initialIndex: initialIndex,
      animationDuration: reducedMotion ? Duration.zero : null,
    )..addListener(_handleTabChanged);
  }

  void _handleTabChanged() {
    final idx = _tabController.index;
    if (idx == _lastTabIndex) return;
    _lastTabIndex = idx;
    _recordManualDiscoverSelection(idx);
    if (idx == _tabFollowing) {
      _activateFeed(CommunityFeedType.following);
    } else if (idx == _tabForYou) {
      _activateFeed(CommunityFeedType.discover);
    } else if (idx == _tabGroups) {
      _ensureGroupsLoaded();
    } else if (idx == _tabArt) {
      _ensureArtFeedLoaded();
    }
  }

  void _recordManualDiscoverSelection(int index) {
    if (index == _tabForYou && !_applyingProfileDefault) {
      _feedOwnerSelection.recordManualDiscoverSelection();
    }
  }

  void _selectSectionFromHeader(int index) {
    _recordManualDiscoverSelection(index);
    _tabController.animateTo(index);
  }

  /// Selects the default feed from the profile owner's current answer. Returns
  /// whether changing the tab already demanded its feed.
  bool _selectFeedForProfile(bool isSignedIn) {
    _lastObservedProfileSignedIn = isSignedIn;
    final target =
        isSignedIn ? CommunityFeedType.following : CommunityFeedType.discover;
    final targetIndex = isSignedIn ? _tabFollowing : _tabForYou;
    _activeFeed = target;
    // Account changes reset the feed data without taking someone away from
    // Groups or Art. When they are on a feed section, select its owner-based
    // default so the tab and the requested feed stay aligned.
    if (_tabController.index > _tabFollowing) return false;
    if (_tabController.index == targetIndex) return false;
    _applyingProfileDefault = true;
    try {
      _tabController.index = targetIndex;
    } finally {
      _applyingProfileDefault = false;
    }
    return true;
  }

  /// The reader can change the motion setting while the Feed is open.
  void _followMotionSetting() {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion == (_tabController.animationDuration == Duration.zero)) {
      return;
    }
    final previous = _tabController;
    _tabController = _createTabController(
      previous.index,
      reducedMotion: reducedMotion,
    );
    previous.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followMotionSetting();
    final profile = Provider.of<ProfileProvider>(context);
    final isSignedIn = profile.isSignedIn;
    final hydrationSettled = _feedOwnerSelection.settleHydration(
      isSignedIn: isSignedIn,
      profileHydrationPending: profile.isAccountProfileHydrationPending,
    );
    if (hydrationSettled == true) {
      _lastObservedProfileSignedIn = isSignedIn;
    } else if (hydrationSettled == false ||
        _lastObservedProfileSignedIn != isSignedIn) {
      _selectFeedForProfile(isSignedIn);
    }
    _likeSettlements.attach(readPendingActionsOrNull(context));
    if (!_animationsInitialized) {
      _animationsInitialized = true;
      final animationTheme = context.animationTheme;

      _animationController = AnimationController(
        duration: animationTheme.long,
        vsync: this,
      );

      _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: animationTheme.fadeCurve,
        ),
      );

      _slideAnimation =
          Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _animationController,
          curve: animationTheme.defaultCurve,
        ),
      );

      _bellController = AnimationController(
        duration: animationTheme.short,
        vsync: this,
      );

      _bellScale = Tween<double>(begin: 1.0, end: 1.18).animate(
        CurvedAnimation(
          parent: _bellController,
          curve: animationTheme.emphasisCurve,
        ),
      );

      _messagePulseController = AnimationController(
        duration: animationTheme.short,
        vsync: this,
      );
      _messageScale = Tween<double>(begin: 1.0, end: 1.12).animate(
        CurvedAnimation(
          parent: _messagePulseController,
          curve: animationTheme.defaultCurve,
        ),
      );

      _animationController.forward();
    }
  }

  DateTime? _lastConfigChange;

  // Helper to get user avatar from backend
  // _getUserAvatar removed (unused) — avatars are now resolved via UserService and ChatProvider caching

  @override
  void dispose() {
    _likeSettlements.detach();
    // Remove config provider listener
    try {
      final configProvider = Provider.of<ConfigProvider>(
        context,
        listen: false,
      );
      configProvider.removeListener(_onConfigChanged);
    } catch (e) {
      // Provider may not be available during dispose
    }

    _animationController.dispose();
    _composerMedia.dispose();
    try {
      SocketService().removeNotificationListener(
        _notificationListener,
      );
    } catch (_) {}
    try {
      Provider.of<NotificationProvider>(
        context,
        listen: false,
      ).removeListener(_onNotificationProviderChange);
    } catch (_) {}
    _bellController.dispose();
    _messagePulseController.dispose();
    try {
      _appRefreshProvider?.removeListener(_onAppRefreshTriggered);
    } catch (_) {}
    try {
      SocketService().removePostListener(_postListener);
    } catch (_) {}
    try {
      _feedScrollController.dispose();
    } catch (_) {}
    _stopGroupResetListener();
    _groupSearchDebounce?.cancel();
    _postFeedStartupTimer?.cancel();
    _groupSearchController.dispose();
    _communitySearchController
      ..removeListener(_handleCommunitySearchControllerChanged)
      ..dispose();
    _composerTagController?.dispose();
    _composerMentionController?.dispose();
    for (final controller in _inlineCommentControllers.values) {
      controller.dispose();
    }
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewer = context.watch<CommunityInteractionsProvider>();
    if (_tabController.index <= 1) {
      _timeline.demand(viewer, () => _loadInitialFeeds());
    }
    final composerOpenNonce = context.select<CommunityHubProvider, int>(
      (hub) => hub.composerOpenNonce,
    );
    _maybeHandleComposerOpenRequest(composerOpenNonce);

    final screen = Scaffold(
      backgroundColor: Colors.transparent,
      body: CommunityMediaViewport(
        child: SafeArea(
          bottom: false,
          // Tab goes through the head, then the open search results, then the
          // section: by position it would go from the field to the controls
          // the results cover.
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: _animationController,
                  builder: (context, child) {
                    return FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        // The Feed is a phone column: on a tablet-width screen
                        // (up to the desktop breakpoint) it keeps a readable
                        // width in the middle instead of stretching its media.
                        // The scroll views keep the full width (see
                        // [_feedColumnExtraInset]); only their content is inset.
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            _feedColumnExtraInset = math.max(
                              0.0,
                              (constraints.maxWidth - _feedColumnMaxWidth) / 2,
                            );
                            return NestedScrollView(
                              controller: _feedScrollController,
                              headerSliverBuilder: (
                                BuildContext context,
                                bool innerBoxIsScrolled,
                              ) {
                                return [
                                  SliverToBoxAdapter(
                                    child: FocusTraversalOrder(
                                      order: const NumericFocusOrder(0),
                                      child: _buildAppBar(),
                                    ),
                                  ),
                                ];
                              },
                              body: FocusTraversalOrder(
                                order: const NumericFocusOrder(2),
                                // The results live above the scroll view. Keep the
                                // covered section out of reading order only.
                                child: ExcludeSemantics(
                                  excluding: _communitySearchController
                                              .activeFieldLink !=
                                          null &&
                                      _communitySearchController
                                          .state.isOverlayVisible,
                                  child: FocusTraversalGroup(
                                    child: TabBarView(
                                      controller: _tabController,
                                      children: [
                                        _buildDiscoverTab(),
                                        _buildFeedTab(),
                                        _buildGroupsTab(),
                                        _buildArtTab(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: FocusTraversalGroup(
                    child: kubus_search.KubusSearchResultsOverlay(
                      controller: _communitySearchController,
                      accentColor: context.read<ThemeProvider>().accentColor,
                      minCharsHint: AppLocalizations.of(
                        context,
                      )!
                          .desktopCommunitySearchMinCharsHint,
                      noResultsText: AppLocalizations.of(
                        context,
                      )!
                          .communitySearchEmptyNoResults,
                      maxWidth: 520,
                      // The family's floating sheet under the flat field: square,
                      // no hairline, on the offset block.
                      panelRadius: 0,
                      flat: true,
                      onResultTap: (result) {
                        unawaited(_handleCommunitySearchResultTap(result));
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return CommunityComposeIntentResumer(
      isSignedIn: context.select<ProfileProvider, bool>((p) => p.isSignedIn),
      onResume: (intent) => unawaited(_openComposeIntent(intent)),
      child: screen,
    );
  }

  // Unread notification count is now managed via NotificationProvider.

  String get _communitySearchQuery {
    return _communitySearchController.state.query.trim();
  }

  String get _normalizedCommunityFeedQuery {
    final query = _communitySearchQuery.toLowerCase();
    return query.startsWith('#') ? query.substring(1) : query;
  }

  bool get _hasSelectedMedia => _composerMedia.isNotEmpty;
}
