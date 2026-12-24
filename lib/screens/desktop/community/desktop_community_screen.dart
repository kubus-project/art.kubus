import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/home/home_following_section.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/themeprovider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/saved_items_provider.dart';
import '../../../providers/community_hub_provider.dart';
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
import '../../../models/community_group.dart';
import '../../../models/conversation.dart';
import '../../../models/promotion.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/profile_package_mutation_tracker.dart';
import '../../../services/public_action_outbox_service.dart';
import '../../../services/community_post_save_controller.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../services/user_service.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart' as share_types;
import '../../../widgets/identity/kubus_identity_avatar.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/user_activity_status_line.dart';
import '../../../widgets/community/community_compose_intent_resumer.dart';
import '../../../widgets/community/post_like_settlement.dart';
import '../../../services/pending_action_executor.dart';
import '../../../widgets/community/community_post_card.dart';
import '../../../widgets/community/conversation_avatar.dart';
import '../../../widgets/community/community_post_options_sheet.dart';
import '../../../widgets/community/community_subject_picker.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/artwork_navigation.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/community_screen_utils.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/home/home_quick_action_executor.dart';
import '../../../utils/home/home_quick_action_models.dart';
import '../../../utils/institution_navigation.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/creator_display_format.dart';
import '../../../utils/search_suggestions.dart';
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
import '../../../widgets/community/community_composer_layout.dart';
import '../../../widgets/search/kubus_general_search.dart' as kubus_search;
import '../../../widgets/search/kubus_search_config.dart';
import '../../../widgets/search/kubus_search_controller.dart';
import '../../../widgets/search/kubus_search_result.dart';
import '../../../widgets/community/community_search_actions.dart';
import '../../../widgets/community/community_search_bar.dart';
import '../../../widgets/search/kubus_search_bar.dart';
import '../desktop_shell.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_tap.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_screen_header.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/community/community_feed_header.dart';
import 'package:intl/intl.dart';
import '../../../widgets/community/community_group_card.dart';
import '../../community/community_group_creation.dart';
import '../../../widgets/community/community_group_picker_content.dart';
import '../../../widgets/community/community_group_sections.dart';
import '../../../widgets/community/community_likes_sheet.dart';
import '../../../widgets/profile_identity_summary.dart';
import '../../community/group_feed_screen.dart';
import '../../community/conversation_screen.dart';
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

part 'desktop_community_screen_parts/desktop_feed.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p1.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p2.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p3.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p4.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p5.dart';
part 'desktop_community_screen_parts/desktop_community_screen_p6.dart';

/// The Community place in the desktop shell.
class DesktopCommunityScreen extends StatefulWidget
    implements KubusIslandAware {
  const DesktopCommunityScreen({
    super.key,
    this.initialShowMessages = false,
    this.initialConversationId,
    this.now = DateTime.now,
    this.onSuggestionsLoadForTesting,
    this.onFollowingReadForTesting,
    this.onFollowActionForTesting,
  });

  final bool initialShowMessages;
  final String? initialConversationId;
  final DateTime Function() now;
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
  late TextEditingController _messageSearchController;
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
  bool _showMessagesPanel = false;
  bool _isComposerExpanded = false;
  bool _isPosting = false;
  bool _postingBackMessageShown = false;
  int _lastHandledComposerOpenNonce = 0;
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
  String? _activeConversationId;
  String _messageSearchQuery = '';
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
  final Set<String> _followRequestsInFlight = <String>{};
  final Map<String, String> _pendingSuggestedFollowTargets = <String, String>{};
  final Set<String> _deleteDialogOpenPostIds = <String>{};
  final Set<String> _deleteInFlightPostIds = <String>{};

  // Feed state for different tabs
  final _discover = CommunityTimeline(false),
      _following = CommunityTimeline(true);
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
  // The composer lies over everything. Messages covers a tag feed, while a post
  // or conversation stands beside it.
  void _stepBack() {
    if (_isPosting) {
      _showCreatorStillSaving();
    } else if (_showComposeDialog) {
      unawaited(_closeComposer());
    } else if (_showMessagesPanel &&
        (_paneStack.isEmpty || _activeTag != null)) {
      _handleSidebarTabChange(false);
    } else if (_paneStack.isNotEmpty) {
      _popPane();
    } else if (_composerMedia.isNotEmpty) {
      unawaited(_leaveWithPictures());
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
  void didUpdateWidget(covariant DesktopCommunityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialShowMessages != widget.initialShowMessages) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleSidebarTabChange(widget.initialShowMessages);
      });
    }
    if (oldWidget.initialConversationId != widget.initialConversationId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openInitialConversation(widget.initialConversationId));
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _followOutbox.addListener(_onSuggestedFollowOutboxChanged);
    _showMessagesPanel = widget.initialShowMessages;
    var isSignedIn = false;
    try {
      isSignedIn = context.read<ProfileProvider>().isSignedIn;
    } catch (_) {}
    _lastObservedProfileSignedIn = isSignedIn;
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: isSignedIn ? 1 : 0,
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
    final groupHub = context.read<CommunityHubProvider>();
    _groupSearchController =
        TextEditingController(text: groupHub.requestedGroupSearchQuery);
    _composeController.text = groupHub.draftBody;
    _composeController
        .addListener(() => groupHub.draftBody = _composeController.text);
    _stopGroupResetListener = groupHub.listenForAccountReset(() {
      _discover.reset();
      _following.reset();
      for (final list in _tagFeeds.values) {
        list.reset();
      }
      _paneStack
          .removeWhere((route) => route.type == _PaneViewType.conversation);
      _activeConversationId = null;
      _showMessagesPanel = false;
      _showComposeDialog = false;
      _isComposerExpanded = false;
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
      _composeController.clear();
      _isPosting = false;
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
      scheduleMicrotask(() {
        if (!mounted) return;
        _messageSearchController.clear();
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
    _messageSearchController = TextEditingController();
    _messageSearchController.addListener(_handleMessageSearchChanged);

    // Load community feed data first; sidebar/profile work is deferred until
    // the active feed has had a chance to render.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startInitialCommunityLoad();
      unawaited(_openInitialConversation(widget.initialConversationId));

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

  Future<void> _openInitialConversation(String? rawId) async {
    final conversationId = (rawId ?? '').trim();
    if (conversationId.isEmpty || conversationId.length > 128) return;
    if (!_showMessagesPanel) _handleSidebarTabChange(true);

    final chatProvider = context.read<ChatProvider>();
    Conversation? conversation;
    for (final item in chatProvider.conversations) {
      if (item.id == conversationId) {
        conversation = item;
        break;
      }
    }
    if (conversation == null) {
      final fence = CommunitySessionFence(
        context.read<CommunityHubProvider>(),
      );
      await chatProvider.refreshConversations();
      if (!mounted || !fence.isCurrent) return;
      for (final item in chatProvider.conversations) {
        if (item.id == conversationId) {
          conversation = item;
          break;
        }
      }
    }
    if (!mounted || conversation == null) return;
    _openConversation(conversation);
  }

  @override
  void dispose() {
    _holdDeparture?.call(this, null);
    if (_railStepShown) {
      final report = _setRailStep;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => report?.call(this, null));
    }
    _composerFocus.dispose();
    _sidebarStartup?.cancel();
    _likeSettlements.detach();
    _appRefreshProvider?.removeListener(_onAppRefreshTriggered);
    _followOutbox.removeListener(_onSuggestedFollowOutboxChanged);
    _feedScroll.dispose();
    _tabController.dispose();
    _stopGroupResetListener();
    _groupSearchDebounce?.cancel();
    _groupSearchController.dispose();
    _communitySearchController
      ..removeListener(_handleSearchControllerChanged)
      ..dispose();
    _messageSearchController.removeListener(_handleMessageSearchChanged);
    _messageSearchController.dispose();
    _tagController.dispose();
    _mentionController.dispose();
    for (final controller in _inlineCommentControllers.values) {
      controller.dispose();
    }
    _composeController.dispose();
    _composerMedia.dispose();
    super.dispose();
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

    final screen = DesktopProfilePresentationScope(
      presentation: DesktopProfilePresentation.communityOverlay,
      child: PopScope(
        // A pushed page also holds its place while the inline composer has
        // pictures: they go with the page, a place stays in the shared draft.
        canPop: !_isPosting &&
            _paneStack.isEmpty &&
            !_showMessagesPanel &&
            !_showComposeDialog &&
            !(_composerMedia.isNotEmpty &&
                (DesktopShellScope.of(context)?.canPop ?? false)),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _stepBack();
        },
        child: Scaffold(
          backgroundColor: KubusFamilyColors.of(context).ground,
          body: CommunityMediaViewport(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _desktopBoard(themeProvider),
                if (_searchOpen && _paneStack.isEmpty && !_showMessagesPanel)
                  kubus_search.KubusSearchResultsOverlay(
                    controller: _communitySearchController,
                    accentColor: KubusFamilyColors.of(context).active,
                    minCharsHint: AppLocalizations.of(
                      context,
                    )!
                        .desktopCommunitySearchMinCharsHint,
                    noResultsText: AppLocalizations.of(
                      context,
                    )!
                        .desktopCommunitySearchNoResults,
                    panelRadius: 0,
                    flat: true,
                    onResultTap: (result) {
                      unawaited(_handleSearchResultTap(result));
                    },
                  ),

                // Compose dialog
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
      ),
    );
    return CommunityComposeIntentResumer(
      isSignedIn: context.select<ProfileProvider, bool>((p) => p.isSignedIn),
      onResume: _resumeComposeIntent,
      child: screen,
    );
  }
}

enum _PaneViewType { tagFeed, postDetail, conversation }

class _PaneRoute {
  const _PaneRoute.tag(this.tag)
      : type = _PaneViewType.tagFeed,
        post = null,
        conversation = null,
        initialAction = null;

  const _PaneRoute.post(this.post, {this.initialAction})
      : type = _PaneViewType.postDetail,
        tag = null,
        conversation = null;

  const _PaneRoute.conversation(this.conversation)
      : type = _PaneViewType.conversation,
        tag = null,
        post = null,
        initialAction = null;

  final _PaneViewType type;
  final String? tag;
  final CommunityPost? post;
  final Conversation? conversation;
  final PostDetailInitialAction? initialAction;

  String get viewKey {
    switch (type) {
      case _PaneViewType.tagFeed:
        return 'tag-${(tag ?? '').toLowerCase()}';
      case _PaneViewType.postDetail:
        return 'post-${post?.id ?? ''}-${initialAction?.name ?? 'view'}';
      case _PaneViewType.conversation:
        return 'conversation-${conversation?.id ?? ''}';
    }
  }
}

class _TagFeedState extends CommunityTimeline {
  _TagFeedState(
      {bool followingOnly = false,
      this.arOnly = false,
      this.sortMode = 'popularity'})
      : super(followingOnly);
  final bool arOnly;
  final String sortMode;
}

/// Dialog to start a new conversation
class _NewConversationDialog extends StatefulWidget {
  final ThemeProvider themeProvider;
  final Function(String) onStartConversation;

  const _NewConversationDialog({
    required this.themeProvider,
    required this.onStartConversation,
  });

  @override
  State<_NewConversationDialog> createState() => _NewConversationDialogState();
}

class _NewConversationDialogState extends State<_NewConversationDialog> {
  final BackendApiService _backendApi = BackendApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    setState(() {
      _isSearching = query.isNotEmpty;
    });

    _debounce?.cancel();
    if (query.length < 2) {
      setState(() {
        _searchResults = [];
        _isLoading = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        final resp = await _backendApi.search(
          query: query,
          type: 'profiles',
          limit: 20,
        );
        final parsed = _parseProfileSearchResults(resp);
        if (!mounted) return;
        setState(() {
          _searchResults = parsed;
          _isLoading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _searchResults = [];
          _isLoading = false;
        });
      }
    });
  }

  List<Map<String, dynamic>> _parseProfileSearchResults(
    Map<String, dynamic> payload,
  ) {
    final results = <Map<String, dynamic>>[];

    void addEntries(List<dynamic>? entries) {
      if (entries == null) return;
      for (final item in entries) {
        if (item is Map<String, dynamic>) {
          results.add(item);
        } else if (item is Map) {
          final mapped = <String, dynamic>{};
          item.forEach((key, value) {
            mapped[key.toString()] = value;
          });
          results.add(mapped);
        }
      }
    }

    final dynamic resultsNode = payload['results'];
    if (resultsNode is Map<String, dynamic>) {
      addEntries(
        (resultsNode['profiles'] as List?) ?? (resultsNode['results'] as List?),
      );
    } else if (resultsNode is List) {
      addEntries(resultsNode);
    }

    final dynamic dataNode = payload['data'];
    if (dataNode is Map<String, dynamic>) {
      addEntries(
        (dataNode['profiles'] as List?) ?? (dataNode['results'] as List?),
      );
    } else if (dataNode is List) {
      addEntries(dataNode);
    }

    if (results.isEmpty) {
      addEntries(payload['profiles'] as List?);
    }

    return results;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KubusRadius.xl),
      ),
      child: Container(
        width: 400,
        constraints: const BoxConstraints(maxHeight: 500),
        padding: const EdgeInsets.all(KubusSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: KubusHeaderText(
                    title: AppLocalizations.of(
                      context,
                    )!
                        .desktopCommunityNewMessageTitle,
                    kind: KubusHeaderKind.section,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(KubusRadius.md),
                border: Border.all(
                  color: Theme.of(
                    context,
                  ).colorScheme.outline.withValues(alpha: 0.18),
                ),
              ),
              child: LiquidGlassPanel(
                padding: EdgeInsets.zero,
                margin: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(KubusRadius.md),
                blurSigma: KubusGlassStyle.resolve(
                  context,
                  surfaceType: KubusGlassSurfaceType.card,
                  tintBase: Theme.of(context).colorScheme.surface,
                ).blurSigma,
                fallbackMinOpacity: KubusGlassStyle.resolve(
                  context,
                  surfaceType: KubusGlassSurfaceType.card,
                  tintBase: Theme.of(context).colorScheme.surface,
                ).fallbackMinOpacity,
                showBorder: false,
                backgroundColor: KubusGlassStyle.resolve(
                  context,
                  surfaceType: KubusGlassSurfaceType.card,
                  tintBase: Theme.of(context).colorScheme.surface,
                ).tintColor,
                child: SizedBox(
                  height: 44,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      hintText: AppLocalizations.of(
                        context,
                      )!
                          .desktopCommunitySearchUsersHint,
                      hintStyle: KubusTextStyles.sectionSubtitle.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                      border: InputBorder.none,
                      prefixIcon: Icon(
                        Icons.search,
                        size: 20,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                    ),
                    style: KubusTextStyles.sectionSubtitle,
                    onChanged: _onSearchChanged,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: _isLoading
                  ? const Center(child: InlineLoading(width: 40, height: 40))
                  : _isSearching && _searchResults.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.person_search,
                                size: 48,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.3),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                AppLocalizations.of(
                                  context,
                                )!
                                    .desktopCommunitySearchUsersToMessageHint,
                                style: KubusTextStyles.sectionSubtitle.copyWith(
                                  color: Theme.of(
                                    context,
                                  )
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _searchResults.length,
                          itemBuilder: (context, index) {
                            final user = _searchResults[index];
                            final wallet = (user['wallet_address'] ??
                                        user['walletAddress'] ??
                                        user['wallet'] ??
                                        user['id'])
                                    ?.toString() ??
                                '';
                            final rawUsername =
                                (user['username'] ?? '').toString().trim();
                            final username = rawUsername.startsWith('@')
                                ? rawUsername.substring(1).trim()
                                : rawUsername;
                            final displayName =
                                (user['displayName'] ?? user['display_name'])
                                    ?.toString()
                                    .trim();
                            final formatted = CreatorDisplayFormat.format(
                              fallbackLabel: wallet.isNotEmpty
                                  ? maskWallet(wallet)
                                  : AppLocalizations.of(context)!.commonUser,
                              displayName: displayName,
                              username: username,
                              wallet: wallet,
                            );
                            final subtitle = formatted.secondary ??
                                (wallet.isNotEmpty ? maskWallet(wallet) : null);
                            final statedRoles =
                                ProfileIdentityRoles.fromProfileMap(user);
                            final avatarUrl = user['avatar'] ??
                                user['avatar_url'] ??
                                user['profileImageUrl'] ??
                                user['profileImage'];
                            return ListTile(
                              leading: KubusIdentityAvatar(
                                wallet: wallet,
                                avatarUrl: avatarUrl?.toString(),
                                isArtist: statedRoles.isArtist,
                                isInstitution: statedRoles.isInstitution,
                                isVerified: statedRoles.isVerified,
                                radius: 20,
                                allowFabricatedFallback: true,
                              ),
                              title: Text(formatted.primary),
                              subtitle: subtitle == null || subtitle.isEmpty
                                  ? null
                                  : Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              onTap: wallet.isEmpty
                                  ? null
                                  : () => widget.onStartConversation(wallet),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConversationSearchResult {
  final Conversation conversation;
  final double score;
  final String? highlight;

  const _ConversationSearchResult({
    required this.conversation,
    required this.score,
    this.highlight,
  });
}
