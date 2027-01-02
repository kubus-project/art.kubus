import '../../../utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../community/messages_screen.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/home/home_following_section.dart';
import '../../../widgets/home/home_parts.dart' show HomeHeading, HomeMessage;
import 'package:provider/provider.dart';
import '../../../core/public_entry_navigation.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/community_hub_provider.dart';
import '../../../services/account_identity.dart';
import '../../../providers/chat_provider.dart';
import '../../../providers/app_mode_provider.dart';
import '../../../providers/app_refresh_provider.dart';
import '../../../providers/home_following_provider.dart';
import '../../../providers/community_subject_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/community_comments_provider.dart';
import '../../../providers/community_interactions_provider.dart';
import '../../../providers/profile_package_controller.dart';
import '../../../community/community_interactions.dart';
import '../../../community/community_reply_draft.dart';
import '../../../models/community_group.dart';
import '../../../models/conversation.dart';
import '../../../models/promotion.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/block_list_service.dart';
import '../../../services/profile_package_mutation_tracker.dart';
import '../../../services/public_action_outbox_service.dart';
import '../../../services/community_post_save_controller.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../services/user_service.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart' as share_types;
import '../../../widgets/identity/kubus_identity_avatar.dart';
import '../../../widgets/achievement/badge_unlock.dart';
import '../../../widgets/community/community_compose_intent_resumer.dart';
import '../../../widgets/community/post_like_settlement.dart';
import '../../../services/pending_action_executor.dart';
import '../../../widgets/community/community_post_card.dart';
import '../../../widgets/community/community_post_options_sheet.dart';
import '../../../widgets/community/community_place_name_dialog.dart';
import '../../../widgets/community/community_repost_flow.dart';
import '../../../widgets/community/community_search_row.dart';
import '../../../utils/community_search_results.dart';
import '../../../widgets/community/community_subject_picker.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/creator_display_format.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/community_screen_utils.dart';
import '../../../utils/home/home_quick_action_executor.dart';
import '../../../utils/home/home_quick_action_models.dart';
import '../../../utils/institution_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/user_profile_navigation.dart';
import '../../../utils/profile_identity_navigation.dart';
import '../../../utils/wallet_utils.dart';
import '../../../utils/community_subject_navigation.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/community/community_composer_controls.dart';
import '../../../widgets/community/community_composer_media_tray.dart';
import '../../../community/community_timeline.dart';
import '../../../community/community_feed_owner_selection.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../providers/community_session.dart';
import '../../../community/community_composer_media.dart';
import '../../../community/community_post_text_limits.dart';
import '../../../community/community_upload_feedback.dart';
import '../../../config/config.dart';
import '../../../widgets/community/community_composer_layout.dart';
import '../../../widgets/community/community_composer_character_counter.dart';
import '../../../widgets/search/kubus_general_search.dart' as kubus_search;
import '../../../widgets/search/kubus_search_config.dart';
import '../../../widgets/search/kubus_search_controller.dart';
import '../../../widgets/search/kubus_search_result.dart';
import '../../../widgets/community/community_search_actions.dart';
import '../../../widgets/community/community_search_bar.dart';
import '../../../widgets/search/kubus_search_bar.dart';
import '../desktop_shell.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/restoring_scroll_controller.dart';
import '../../../widgets/common/kubus_flat_tap.dart';
import '../../../widgets/common/kubus_reading_order.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_rail_ground.dart';
import '../../../widgets/community/community_feed_header.dart';
import 'package:intl/intl.dart';
import '../../../widgets/community/community_group_card.dart';
import '../../community/community_group_creation.dart';
import '../../../widgets/community/community_group_picker_content.dart';
import '../../../widgets/community/community_group_sections.dart';
import '../../../widgets/community/community_inline_comments.dart';
import '../../../widgets/community/community_likes_sheet.dart';
import '../../../widgets/profile_identity_summary.dart';
import '../../community/group_feed_screen.dart';
import '../../community/post_detail_screen.dart';
import '../../download_app_screen.dart';
import '../../../utils/map_navigation.dart';
import '../../web3/achievements/achievements_page.dart';
import '../../../widgets/community/contextual_contribution_card.dart';

import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/community/community_post_delete.dart';
import 'package:art_kubus/widgets/community/community_posting_wallet.dart';
import 'package:art_kubus/widgets/community/community_art_discovery_feed.dart';
import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/art_discovery_sources.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/kubus_send_hold.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/common/kubus_family_brand.dart';

part 'desktop_community_screen_parts/desktop_feed.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p1.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p2.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p3.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p4.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p5.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p6.dart';

/// The Community place in the desktop shell.
class DesktopCommunityScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopCommunityScreen({
    super.key,
    this.now = DateTime.now,
    this.initialSearchQuery,
    this.onSuggestionsLoadForTesting,
    this.onFollowingReadForTesting,
    this.onFollowActionForTesting,
  });

  @override
  bool get fillsWindow => true;

  final DateTime Function() now;
  final String? initialSearchQuery;
  @visibleForTesting
  final ValueChanged<Future<void>>? onSuggestionsLoadForTesting;
  @visibleForTesting
  final ValueChanged<Future<void>>? onFollowingReadForTesting;
  @visibleForTesting
  final ValueChanged<Future<void>>? onFollowActionForTesting;

  @override
  State<DesktopCommunityScreen> createState() => _DesktopCommunityScreenState();
}

class _DesktopCommunityScreenState extends State<DesktopCommunityScreen>
    with SingleTickerProviderStateMixin {
  /// setState shim for methods extracted into part-file extensions
  /// (State.setState is @protected and not callable from extensions).
  void _applyState(VoidCallback fn) => setState(fn);

  final _feedScroll = ScrollController();
  late TabController _tabController;
  bool? _lastObservedProfileSignedIn;
  final _feedOwnerSelection = CommunityFeedOwnerSelection();
  bool _applyingProfileDefault = false;
  int _lastTabIndex = 0;
  late TextEditingController _groupSearchController;
  late KubusSearchController _communitySearchController;
  Timer? _groupSearchDebounce;
  Timer? _sidebarStartup;
  late final VoidCallback _stopGroupResetListener;
  final Set<String> _groupActionsInFlight = <String>{};
  bool _searchOpen = false;
  String _feedQuery = '';
  bool _createOpen = false;
  final List<String> _tabs = ['discover', 'following', 'groups', 'art'];
  final BackendApiService _backendApi = BackendApiService();
  final PublicActionOutboxService _followOutbox = PublicActionOutboxService();
  bool _showComposeDialog = false;
  final _composerFocus = FocusScopeNode();
  // The art drop explanation lies over the composer and keeps the focus.
  bool _arInfoOpen = false;
  bool _isComposerExpanded = false;
  bool _isPosting = false;
  Timer? _backHoldTimer;
  bool _backHoldExpired = false;

  /// Back waits for a post on its way, but not for ever.
  bool get _holdsBack => _isPosting && !_backHoldExpired;

  void _startBackHold() {
    _backHoldTimer?.cancel();
    _backHoldExpired = false;
    _backHoldTimer = Timer(kubusSendHoldLimit, () {
      if (mounted) _applyState(() => _backHoldExpired = true);
    });
  }

  void _endBackHold() => _backHoldTimer?.cancel();
  String? _composerFailureMessage;
  bool _postingBackMessageShown = false;
  late int _lastHandledComposerOpenNonce;
  final TextEditingController _composeController = TextEditingController();
  final CommunityComposerMediaController _composerMedia =
      CommunityComposerMediaController(
    maxItems: communityComposerMaxMediaItems(),
  );
  bool _composerSubmitInFlight = false;
  String? _selectedLocation;
  String _selectedCategory = 'post';
  final TextEditingController _tagController = TextEditingController();
  final TextEditingController _mentionController = TextEditingController();
  List<Map<String, dynamic>> _trendingTopics = [];
  bool _isLoadingTrending = false;
  String? _trendingError;
  bool _trendingFromFeed = false;
  List<Map<String, dynamic>> _suggestedArtists = [];
  bool _isLoadingSuggestions = false;
  String? _suggestionsError;
  final List<_PaneRoute> _paneStack = [];
  // Hands the pane step to the rail while this page is a main place.
  void Function(Object, VoidCallback?)? _setRailStep;
  bool _railStepShown = false;
  final Map<String, _TagFeedState> _tagFeeds = {};
  String _discoverSortMode = 'hybrid';
  String _followingSortMode = 'hybrid';
  final _arOnly = <String>{};

  AppRefreshProvider? _appRefreshProvider;
  int _lastCommunityRefreshVersion = 0;
  int _lastGlobalRefreshVersion = 0;
  bool _refreshInFlight = false;
  Set<String> _followingWallets = <String>{};
  int _followingRead = 0;
  final Set<String> _followRequestsInFlight = <String>{};
  final Map<String, String> _pendingSuggestedFollowTargets = <String, String>{};
  final Set<String> _deleteDialogOpenPostIds = <String>{};
  final Set<String> _deleteInFlightPostIds = <String>{};

  // Feed state for different tabs
  final _discover = CommunityTimeline(false),
      _following = CommunityTimeline(true);
  bool _reloadFeedAfterUnblock = false;
  List<CommunityPost> get _discoverPosts => _discover.posts;
  set _discoverPosts(List<CommunityPost> rows) => _discover.posts = rows;
  List<CommunityPost> get _followingPosts => _following.posts;
  set _followingPosts(List<CommunityPost> rows) => _following.posts = rows;
  // A like the continuation confirms for a post in this feed is shown on its
  // card at once, without reloading the list or moving the scroll position.
  late final PostLikeSettlementWatcher _likeSettlements =
      PostLikeSettlementWatcher(
    _applySettledPostLike,
    onLikeStarted: _applyStartedPostLike,
    onLikeAttemptEnded: _applyEndedPostLike,
    onFollowSettled: _applySettledFollow,
  );

  // Inline comments state (matching mobile behavior)
  final Set<String> _expandedCommentPostIds = <String>{};

  final Map<String, TextEditingController> _inlineCommentControllers =
      <String, TextEditingController>{};
  final Map<String, String?> _inlineReplyToCommentIds = <String, String?>{};

  // Hands the shell the question to ask before it takes this page away.
  void Function(Object, Future<bool>? Function()?)? _holdDeparture;

  // The leave question while it stands.
  Future<bool>? _closing;

  // The one step back, for the rail and the system alike: it closes what shows.
  // The composer lies over everything.
  void _stepBack() {
    if (_holdsBack) {
      _showCreatorStillSaving();
    } else if (_showComposeDialog) {
      unawaited(_closeComposer());
    } else if (_paneStack.isNotEmpty) {
      _popPane();
    } else if (_composerMedia.isNotEmpty) {
      // On the place itself Back only closes the composer; a pushed page goes.
      unawaited(DesktopShellScope.read(context)?.canPop ?? false
          ? _leaveWithPictures()
          : _closeComposer());
    } else if (_isComposerExpanded) {
      // The words and the place stay in the shared draft.
      setState(() => _isComposerExpanded = false);
    }
  }

  // Back on a pushed page takes the inline composer's pictures with it.
  Future<void> _leaveWithPictures() async {
    if (!await _closeComposer() || !mounted) return;
    // The next frame lets the pop through.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) popDesktopShellAware(context);
    });
  }

  // The tray takes pictures out by itself; Back must know when none is left.
  bool _hadComposerMedia = false;
  void _onComposerMedia() {
    if (!mounted || _hadComposerMedia == _composerMedia.isNotEmpty) return;
    setState(() => _hadComposerMedia = _composerMedia.isNotEmpty);
  }

  Object? _backStep;
  bool _composeStepShown = false;

  /// What a Back closes here first: the covering composer, the pictures of the
  /// inline one, or the inline one itself. A pushed page is left at once
  /// instead, as nothing written is lost with it.
  bool get _composerHoldsBack =>
      _showComposeDialog ||
      _composerMedia.isNotEmpty ||
      (_isComposerExpanded &&
          !(DesktopShellScope.read(context)?.canPop ?? false));

  /// The written post is a step for the browser's Back; the panes are the
  /// shell's rail step. This page answers Back for both.
  void _syncBackStep() {
    final navigation = PublicEntryNavigation.instance;
    _backStep ??= navigation.claimBackStep(
      ModalRoute.of(context),
      () => mounted && _composerHoldsBack,
      takesBack: () =>
          mounted &&
          !(DesktopShellScope.read(context)?.isCovered ?? false) &&
          (_holdsBack || _composerHoldsBack || _paneStack.isNotEmpty),
    );
    if (_composeStepShown == _composerHoldsBack) return;
    _composeStepShown = _composerHoldsBack;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) navigation.visibilityChanged();
    });
  }

  void _syncRailStep() {
    if (_setRailStep == null || _paneStack.isNotEmpty == _railStepShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _paneStack.isNotEmpty == _railStepShown) return;
      _railStepShown = _paneStack.isNotEmpty;
      _setRailStep!(this, _railStepShown ? _stepBack : null);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final report = KubusIslandScope.maybeOf(context)?.setRailStep;
    if (report != null) _setRailStep = report;
    _holdDeparture = DesktopShellScope.of(context)?.holdDeparture;
    _holdDeparture?.call(this, _askBeforeDeparture);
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

  @override
  void initState() {
    super.initState();
    _lastHandledComposerOpenNonce =
        context.read<CommunityHubProvider>().answeredComposerNonce;
    BlockListService().addListener(_onBlockListChanged);
    _followOutbox.addListener(_onSuggestedFollowOutboxChanged);
    _composerMedia.addListener(_onComposerMedia);
    var isSignedIn = false;
    try {
      isSignedIn = context.read<ProfileProvider>().isSignedIn;
    } catch (_) {}
    _lastObservedProfileSignedIn = isSignedIn;
    final groupHub = context.read<CommunityHubProvider>();
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: groupHub.takeGroupsRequest()
          ? _tabs.indexOf('groups')
          : isSignedIn
              ? 1
              : 0,
    );
    _lastTabIndex = _tabController.index;
    _tabController.addListener(() {
      final index = _tabController.index;
      if (index != _lastTabIndex) {
        _lastTabIndex = index;
        if (index == 0 && !_applyingProfileDefault) {
          _feedOwnerSelection.recordManualDiscoverSelection();
        }
      }
      setState(() => _createOpen = false);
      _ensureActiveTabLoaded();
    });
    AccountIdentity.addAnotherAccountListener(_forgetComposerDraft);
    _groupSearchController =
        TextEditingController(text: groupHub.requestedGroupSearchQuery);
    _composeController.text = groupHub.draftBody;
    _composeController
        .addListener(() => groupHub.draftBody = _composeController.text);
    _stopGroupResetListener = groupHub.listenForAccountReset(() {
      _discover.reset();
      _following.reset();
      _reloadFeedAfterUnblock = false;
      for (final list in _tagFeeds.values) {
        list.reset();
      }
      _createOpen = false;
      _arOnly.clear();
      _trendingTopics = [];
      // Suggestions are public. Keep them during refresh, never the former
      // account’s relationship state.
      _followingWallets.clear();
      _refreshInFlight = false;
      _followRequestsInFlight.clear();
      _pendingSuggestedFollowTargets.clear();
      _groupActionsInFlight.clear();
      _deleteDialogOpenPostIds.clear();
      _deleteInFlightPostIds.clear();
      _groupSearchDebounce?.cancel();
      _groupSearchController.clear();
      _isPosting = false;
      _endBackHold();
      _composerFailureMessage = null;
      _composerSubmitInFlight = false;
      AccountIdentity.whenLeavingOnPurpose(_forgetComposerDraft);
      scheduleMicrotask(() {
        if (!mounted) return;
        _communitySearchController.clearQueryWithContext(context);
        unawaited(_loadSidebarData());
        final profile = context.read<ProfileProvider>();
        _feedOwnerSelection.reset(
          profileHydrationPending: profile.isAccountProfileHydrationPending,
        );
        final feedChanged = _selectFeedForProfile(profile.isSignedIn);
        if (!feedChanged) _startInitialCommunityLoad(startupWork: false);
      });
    });
    _communitySearchController = KubusSearchController(
      config: const KubusSearchConfig(
        scope: KubusSearchScope.community,
        limit: 12,
      ),
    );
    _communitySearchController.addListener(_handleSearchControllerChanged);
    final initialSearchQuery = widget.initialSearchQuery?.trim() ?? '';
    if (initialSearchQuery.isNotEmpty) {
      _searchOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _communitySearchController.setQuery(context, initialSearchQuery);
      });
    }

    // Load community feed data first; sidebar/profile work is deferred until
    // the active feed has had a chance to render.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startInitialCommunityLoad();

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

  void _forgetComposerDraft() {
    if (!mounted) return;
    _showComposeDialog = false;
    _isComposerExpanded = false;
    _composeController.clear();
    _isPosting = false;
    _composerFailureMessage = null;
    _composerSubmitInFlight = false;
    _tagController.clear();
    _mentionController.clear();
    _selectedLocation = null;
    _selectedCategory = 'post';
    _composerMedia.clear(accountChanged: true);
    for (final controller in _inlineCommentControllers.values) {
      controller.clear();
    }
    _inlineReplyToCommentIds.clear();
    _endBackHold();
    setState(() {});
  }

  bool _selectFeedForProfile(bool isSignedIn) {
    _lastObservedProfileSignedIn = isSignedIn;
    final targetIndex = isSignedIn ? 1 : 0;
    // Keep an explicitly selected Groups or Art section open, as the phone
    // Community screen does, while choosing the owner's default feed.
    if (_tabController.index > 1 || _tabController.index == targetIndex) {
      return false;
    }
    _applyingProfileDefault = true;
    try {
      _tabController.index = targetIndex;
    } finally {
      _applyingProfileDefault = false;
    }
    return true;
  }

  @override
  void dispose() {
    BlockListService().removeListener(_onBlockListChanged);
    _holdDeparture?.call(this, null);
    if (_railStepShown) {
      final report = _setRailStep;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => report?.call(this, null));
    }
    PublicEntryNavigation.instance.releaseBackStep(_backStep);
    _backHoldTimer?.cancel();
    _composerFocus.dispose();
    _sidebarStartup?.cancel();
    _likeSettlements.detach();
    _appRefreshProvider?.removeListener(_onAppRefreshTriggered);
    _followOutbox.removeListener(_onSuggestedFollowOutboxChanged);
    _feedScroll.dispose();
    _tabController.dispose();
    _stopGroupResetListener();
    AccountIdentity.removeAnotherAccountListener(_forgetComposerDraft);
    _groupSearchDebounce?.cancel();
    _groupSearchController.dispose();
    _communitySearchController
      ..removeListener(_handleSearchControllerChanged)
      ..dispose();
    _tagController.dispose();
    _mentionController.dispose();
    for (final controller in _inlineCommentControllers.values) {
      controller.dispose();
    }
    _composeController.dispose();
    _composerMedia
      ..removeListener(_onComposerMedia)
      ..dispose();
    super.dispose();
  }

  void _onBlockListChanged() {
    if (!mounted) return;
    var removed = _discover.removeBlocked() + _following.removeBlocked();
    for (final feed in _tagFeeds.values) {
      removed += feed.removeBlocked();
    }
    if (removed > 0) {
      _reloadFeedAfterUnblock = true;
    } else if (_reloadFeedAfterUnblock) {
      _reloadFeedAfterUnblock = false;
      unawaited(_loadDiscoverFeed());
      unawaited(_loadFollowingFeed());
      for (final tag in _tagFeeds.keys) {
        unawaited(_loadTagFeed(tag, forceRefresh: true));
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<CommunityHubProvider>();
    final viewer = context.watch<CommunityInteractionsProvider>();
    if (_tabController.index == 0) _discover.demand(viewer, _loadDiscoverFeed);
    if (_tabController.index == 1) {
      _following.demand(viewer, _loadFollowingFeed);
    }
    _maybeHandleComposerOpenRequest(hub);
    final themeProvider = Provider.of<ThemeProvider>(context);
    hub.showDirectory();
    _syncRailStep();
    _syncBackStep();

    final screen = PopScope(
      // The open inline composer holds Back as well.
      // Under a pushed page Back belongs to that page, not to what is open
      // here.
      canPop: (DesktopShellScope.of(context)?.isCovered ?? false) ||
          (!_holdsBack && _paneStack.isEmpty && !_composerHoldsBack),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _stepBack();
      },
      child: Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: CommunityMediaViewport(
          child: Stack(
            fit: StackFit.expand,
            children: [
              DesktopShellFrame(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _desktopBoard(themeProvider),
                    if (_searchOpen && _paneStack.isEmpty)
                      kubus_search.KubusSearchResultsOverlay(
                        controller: _communitySearchController,
                        minCharsHint: AppLocalizations.of(
                          context,
                        )!
                            .desktopCommunitySearchMinCharsHint,
                        onResultTap: (result) {
                          unawaited(_handleSearchResultTap(result));
                        },
                      ),
                  ],
                ),
              ),
              // The composer takes the window while the board stays centred.
              if (_showComposeDialog)
                CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape):
                          _stepBack,
                    },
                    child: FocusScope(
                        node: _composerFocus,
                        child: _buildComposeDialog(themeProvider))),
            ],
          ),
        ),
      ),
    );
    return CommunityComposeIntentResumer(
      isSignedIn: context.select<ProfileProvider, bool>((p) => p.isSignedIn),
      onResume: _resumeComposeIntent,
      child: screen,
    );
  }
}

enum _PaneViewType { tagFeed, postDetail }

class _PaneRoute {
  const _PaneRoute.tag(this.tag)
      : type = _PaneViewType.tagFeed,
        post = null,
        media = null,
        initialAction = null;

  const _PaneRoute.post(this.post, {this.initialAction, this.media})
      : type = _PaneViewType.postDetail,
        tag = null;

  final _PaneViewType type;
  final String? tag;
  final CommunityPost? post;
  final PostDetailInitialAction? initialAction;

  /// The picture the reader tapped, which the opened post shows first.
  final CommunityPostMediaSelection? media;

  String get viewKey {
    switch (type) {
      case _PaneViewType.tagFeed:
        return 'tag-${(tag ?? '').toLowerCase()}';
      case _PaneViewType.postDetail:
        return 'post-${post?.id ?? ''}-${initialAction?.name ?? 'view'}';
    }
  }
}

class _TagFeedState extends CommunityTimeline {
  _TagFeedState(
      {bool followingOnly = false,
      this.arOnly = false,
      this.sortMode = 'popularity'})
      : super(followingOnly, pageSize: 50, allowMore: false);
  final bool arOnly;
  final String sortMode;
}
