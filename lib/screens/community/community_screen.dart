// NOTE: use_build_context_synchronously lint handled per-instance; avoid file-level ignore

import 'package:art_kubus/widgets/glass_components.dart';
import '../../utils/kubus_date_format.dart';
// NOTE: use_build_context_synchronously lint handled per-instance; avoid file-level ignore
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart'
    show KubusFamilyColors, KubusFamilyType, KubusSpace;
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import '../../widgets/community/community_post_media_carousel.dart';
import '../../widgets/community/community_post_token_chip.dart';
import '../../widgets/community/community_place_name_dialog.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/community_search_results.dart';
import '../../utils/user_profile_navigation.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/home/home_following_section.dart';
import '../../widgets/home/home_parts.dart' show HomeMessage;
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_inputs_while_busy.dart';
import '../../widgets/community/community_inline_comments.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../art/ar_sheets.dart' show showAccountKubusSheet;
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
import '../../widgets/community/community_search_row.dart';
import 'package:provider/provider.dart';
import '../../providers/app_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:latlong2/latlong.dart' show LatLng;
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
import '../../services/block_list_service.dart';
import '../../services/stored_wallet_address.dart';
import '../../services/community_post_save_controller.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart' as share_types;
import '../../community/community_timeline.dart';
import '../../community/community_feed_owner_selection.dart';
import '../../providers/community_session.dart';
import 'post_detail_screen.dart';
import 'group_feed_screen.dart';
import '../desktop/desktop_shell_scope.dart';
import '../web3/achievements/achievements_page.dart';
import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../community/community_composer_media.dart';
import '../../services/account_identity.dart';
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
import '../../widgets/community/community_group_card.dart';
import 'community_group_creation.dart';
import '../../widgets/community/community_group_picker_content.dart';
import '../../widgets/community/community_group_sections.dart';
import '../../widgets/community/community_likes_sheet.dart';
import '../../widgets/community/community_repost_flow.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_distance_format.dart';
import '../../utils/community_subject_navigation.dart';
import '../../utils/community_post_navigation.dart';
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
import 'package:art_kubus/community/art_discovery_sources.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import '../../widgets/search/kubus_search_config.dart';
import '../../widgets/search/kubus_search_controller.dart';
import '../../widgets/search/kubus_search_result.dart';
import '../../widgets/search/kubus_general_search.dart' as kubus_search;
import '../home_updates_screen.dart';
import '../../widgets/common/kubus_reading_order.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/common/kubus_send_hold.dart';
import '../../widgets/common/kubus_title_ramp.dart' show KubusSlant;
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/common/kubus_stock_icon.dart';

part 'community_screen_parts/community_screen_p1.dart';
part 'community_screen_parts/community_screen_p2.dart';
part 'community_screen_parts/community_screen_p3.dart';
part 'community_screen_parts/community_screen_p4.dart';
part 'community_screen_parts/community_screen_p5.dart';

enum CommunityFeedType { following, discover }

typedef _CommunityPostComposerBuilder = Widget Function(
  BuildContext context,
  _CommunityPostComposerDraft draft,
  StateSetter setPageState,
);

/// A page-owned snapshot and its editor resources live for the open composer
/// route, independent of which shell frame presents that route.
class _CommunityPostComposerDraft {
  _CommunityPostComposerDraft({
    required String initialBody,
    required CommunityPostDraft initialDetails,
  })  : details = initialDetails.copyWith(),
        bodyController = TextEditingController(text: initialBody),
        tagController = TextEditingController(),
        mentionController = TextEditingController(),
        media = CommunityComposerMediaController(
          maxItems: communityComposerMaxMediaItems(),
        );

  CommunityPostDraft details;
  final TextEditingController bodyController;
  final TextEditingController tagController;
  final TextEditingController mentionController;
  final CommunityComposerMediaController media;
  bool isPosting = false;
  bool isSubmitting = false;
  String? failureMessage;

  /// Empties the page at once when its account's session ends. The page itself
  /// closes when the next profile is known, which can take a while.
  void clearForAccountChange() {
    details = CommunityPostDraft();
    bodyController.clear();
    tagController.clear();
    mentionController.clear();
    media.clear(accountChanged: true);
    isPosting = false;
    isSubmitting = false;
    failureMessage = null;
  }

  void dispose() {
    bodyController.dispose();
    tagController.dispose();
    mentionController.dispose();
    media.dispose();
  }
}

class _CommunityPostComposerPage extends StatefulWidget {
  const _CommunityPostComposerPage({
    super.key,
    required this.initialBody,
    required this.initialDetails,
    required this.builder,
  });

  final String initialBody;
  final CommunityPostDraft initialDetails;
  final _CommunityPostComposerBuilder builder;

  @override
  State<_CommunityPostComposerPage> createState() =>
      _CommunityPostComposerPageState();
}

class _CommunityPostComposerPageState
    extends State<_CommunityPostComposerPage> {
  late final _CommunityPostComposerDraft _draft = _CommunityPostComposerDraft(
    initialBody: widget.initialBody,
    initialDetails: widget.initialDetails,
  );
  late final VoidCallback _stopAccountReset;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addAnotherAccountListener(_clearAndClose);
    _stopAccountReset = context
        .read<CommunityHubProvider>()
        .listenForAccountReset(
            () => AccountIdentity.whenLeavingOnPurpose(_clearAndClose));
  }

  /// Nobody finds the words of the person before. A session that merely ended
  /// keeps them on the page: Post asks for the sign-in.
  void _clearAndClose() {
    if (!mounted) return;
    _draft.clearForAccountChange();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) closeKubusRoute(context);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _stopAccountReset();
    AccountIdentity.removeAnotherAccountListener(_clearAndClose);
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _draft, setState);
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, this.initialSearchQuery});

  final String? initialSearchQuery;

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
  int _bellUnreadCount = 0;
  late int _lastHandledComposerOpenNonce;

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
  late final VoidCallback _forgetInlineReplyDrafts =
      _clearInlineReplyDraftsForAccountChange;
  final Set<String> _groupActionsInFlight = <String>{};
  final Set<String> _deleteDialogOpenPostIds = <String>{};
  final Set<String> _deleteInFlightPostIds = <String>{};

  // Buffered incoming posts when user is scrolled away from top
  final List<CommunityPost> _bufferedIncomingPosts = [];
  bool _reloadFeedAfterUnblock = false;
  // Keep ids of posts we just created locally to suppress duplicate socket echoes
  final Set<String> _recentlyCreatedPostIds = <String>{};

  AppRefreshProvider? _appRefreshProvider;
  int _lastCommunityRefreshVersion = 0;
  int _lastGlobalRefreshVersion = 0;

  @override
  void initState() {
    super.initState();
    _lastHandledComposerOpenNonce =
        context.read<CommunityHubProvider>().answeredComposerNonce;
    BlockListService().addListener(_onBlockListChanged);
    // Guests have no follow graph yet: an empty "Following" tab would be the
    // first thing they see, so they land on Discover instead.
    var isSignedIn = true;
    try {
      isSignedIn = Provider.of<ProfileProvider>(
        context,
        listen: false,
      ).isSignedIn;
    } catch (_) {
      // The feed can render as a guest when the profile provider is absent.
    }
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
      _reloadFeedAfterUnblock = false;
      _bufferedIncomingPosts.clear();
      _recentlyCreatedPostIds.clear();
      _groupSearchDebounce?.cancel();
      _groupSearchController.clear();
      _groupActionsInFlight.clear();
      _deleteDialogOpenPostIds.clear();
      _deleteInFlightPostIds.clear();
      AccountIdentity.whenLeavingOnPurpose(_forgetInlineReplyDrafts);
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
    AccountIdentity.addAnotherAccountListener(_forgetInlineReplyDrafts);
    _communitySearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.community,
        limit: 12,
      ),
    );
    _communitySearchController.addListener(
      _handleCommunitySearchControllerChanged,
    );
    final initialSearchQuery = widget.initialSearchQuery?.trim() ?? '';
    if (initialSearchQuery.isNotEmpty) {
      _communitySearchVisible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _communitySearchController.setQuery(context, initialSearchQuery);
      });
    }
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
      } catch (_) {
        // Incoming posts are retried by the next socket or feed refresh.
      }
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
      } catch (_) {
        // The feed keeps its existing refresh state without this optional provider.
      }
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

  void _clearInlineReplyDraftsForAccountChange() {
    if (!mounted) return;
    for (final controller in _inlineCommentControllers.values) {
      controller.clear();
    }
    _applyState(_inlineReplyToCommentIds.clear);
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
  }

  DateTime? _lastConfigChange;

  void _onBlockListChanged() {
    if (!mounted) return;
    final artBefore = _artFeedPosts.length;
    final bufferedBefore = _bufferedIncomingPosts.length;
    var removed = _following.removeBlocked() + _discover.removeBlocked();
    _artFeedPosts = _artFeedPosts
        .where((post) => !CommunityTimeline.isBlocked(post))
        .toList();
    removed += artBefore - _artFeedPosts.length;
    _bufferedIncomingPosts.removeWhere(CommunityTimeline.isBlocked);
    final totalRemoved =
        removed + bufferedBefore - _bufferedIncomingPosts.length;
    if (totalRemoved > 0) {
      _reloadFeedAfterUnblock = true;
    } else if (_reloadFeedAfterUnblock) {
      _reloadFeedAfterUnblock = false;
      unawaited(_loadCommunityData(followingOnly: true));
      unawaited(_loadCommunityData(followingOnly: false));
    }
    _applyState(() {});
  }

  // Helper to get user avatar from backend
  // _getUserAvatar removed (unused) — avatars are now resolved via UserService and ChatProvider caching

  @override
  void dispose() {
    BlockListService().removeListener(_onBlockListChanged);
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

    try {
      Provider.of<NotificationProvider>(
        context,
        listen: false,
      ).removeListener(_onNotificationProviderChange);
    } catch (_) {
      // Disposal continues when the notification provider already detached.
    }
    try {
      _appRefreshProvider?.removeListener(_onAppRefreshTriggered);
    } catch (_) {
      // Disposal continues when the refresh provider already detached.
    }
    try {
      SocketService().removePostListener(_postListener);
    } catch (_) {
      // Disposal continues when the socket listener already left.
    }
    try {
      _feedScrollController.dispose();
    } catch (_) {
      // This controller may already be disposed by its owner.
    }
    _stopGroupResetListener();
    AccountIdentity.removeAnotherAccountListener(_forgetInlineReplyDrafts);
    _groupSearchDebounce?.cancel();
    _postFeedStartupTimer?.cancel();
    _groupSearchController.dispose();
    _communitySearchController
      ..removeListener(_handleCommunitySearchControllerChanged)
      ..dispose();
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
                // The Feed is a phone column: on a tablet-width screen (up to
                // the desktop breakpoint) it keeps a readable width instead
                // of stretching its media. Content is inset within the full
                // width scroll views (see [_feedColumnExtraInset]).
                LayoutBuilder(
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
                              _communitySearchController.state.isOverlayVisible,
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
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: FocusTraversalGroup(
                    child: kubus_search.KubusSearchResultsOverlay(
                      controller: _communitySearchController,
                      minCharsHint: AppLocalizations.of(
                        context,
                      )!
                          .desktopCommunitySearchMinCharsHint,
                      maxWidth: 520,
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
}
