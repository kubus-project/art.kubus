import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_handle.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/messaging/thread_widgets.dart';
import '../../widgets/messaging/inbox_widgets.dart';
import '../../widgets/common/kubus_focus_ring.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../utils/user_profile_navigation.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:file_picker/file_picker.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'dart:io' as io;
import 'package:flutter/foundation.dart'
    show kIsWeb, kDebugMode, visibleForTesting;
import 'dart:async';
import 'dart:math' as math;
import '../../models/conversation.dart';
import '../../models/user.dart';
import '../../models/message.dart';
import '../../models/profile_identity_data.dart';
import '../../models/resolved_conversation_participant.dart';
import '../../models/user_profile.dart';
import '../../providers/chat_provider.dart';
import '../../services/socket_service.dart';
import '../../providers/profile_provider.dart';
import '../../providers/cache_provider.dart';
import '../../services/user_service.dart';
import '../../services/account_cache_store.dart';
import '../../services/backend_api_service.dart';
import '../../services/event_bus.dart';
import '../../services/push_notification_service.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/messaging/message_grouping.dart';
import '../../widgets/messaging/messaging_composer.dart';
import '../../widgets/messaging/private_message_attachment.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/wallet_utils.dart';
import '../../utils/media_url_resolver.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_opened_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_stock_icon.dart';
import '../../widgets/common/kubus_tap_area.dart';

// Use AvatarWidget from widgets to render avatars safely

/// A sent message's own bubble follows the accent chosen in Settings. The words
/// on it keep fixed colours.
@visibleForTesting
Color conversationMessageBubbleColor(KubusColorRoles roles) => Color.lerp(
    roles.surfaceRaised, roles.chosenAccentSurface ?? roles.active, 0.12)!;

@visibleForTesting
Key conversationMessageRowKey(ChatMessage message) {
  final id = message.id.trim();
  if (id.isNotEmpty) return ValueKey<String>('message:$id');

  final stableTextHash = message.message.hashCode;
  return ValueKey<String>(
    'message-fallback:${message.senderWallet}:${message.createdAt.toIso8601String()}:$stableTextHash',
  );
}

/// Ids of the visible messages this session should mark as read. A session with
/// neither a wallet nor an account id marks nothing. A message the session sent
/// or has already read is never marked.
@visibleForTesting
List<String> readReceiptCandidateIds(
  Iterable<ChatMessage> visibleMessages, {
  required String accountId,
  required String wallet,
}) {
  if (accountId.trim().isEmpty && wallet.trim().isEmpty) {
    return const <String>[];
  }
  return <String>[
    for (final message in visibleMessages)
      if (!message.readByCurrent &&
          !message.isSentBy(accountId: accountId, wallet: wallet))
        message.id,
  ];
}

@visibleForTesting
List<String> visibleReadReceiptCandidateIds(
  Iterable<ChatMessage> messages, {
  required Map<String, Rect> messageRects,
  required Rect viewportRect,
  required String conversationId,
  required String activeConversationId,
  required bool routeIsVisible,
  required String accountId,
  required String wallet,
}) {
  if (!routeIsVisible ||
      conversationId != activeConversationId ||
      viewportRect.isEmpty) {
    return const <String>[];
  }
  return readReceiptCandidateIds(
    messages.where((message) {
      if (message.conversationId != conversationId) return false;
      final rect = messageRects[message.id];
      return rect != null && rect.overlaps(viewportRect);
    }),
    accountId: accountId,
    wallet: wallet,
  );
}

class _QueuedReadMark {
  const _QueuedReadMark({
    required this.conversationId,
    required this.messageId,
    required this.conversationEpoch,
    required this.accountScope,
  });

  final String conversationId;
  final String messageId;
  final int conversationEpoch;
  final AccountCacheScope accountScope;
}

@visibleForTesting
class ResolvedMessagePresentation {
  const ResolvedMessagePresentation({
    required this.rowKey,
    required this.senderLabel,
    this.senderAvatarUrl,
    required this.senderWallet,
    required this.isMine,
    this.senderNames = const <String?>[],
  });

  final Key rowKey;
  final String senderLabel;
  final String? senderAvatarUrl;
  final String senderWallet;
  final bool isMine;

  /// The names known for the sender, best first; any may be missing.
  final List<String?> senderNames;
}

@visibleForTesting
ResolvedMessagePresentation resolveMessagePresentationForTesting({
  required ChatMessage message,
  required Conversation conversation,
  required ChatProvider chatProvider,
  String? currentUserWallet,
  String? currentUserId,
  String? currentUserDisplayName,
  String? currentUserAvatarUrl,
}) {
  final participant = chatProvider.resolveParticipantForMessage(
    message: message,
    conversation: conversation,
    currentUserWallet: currentUserWallet,
    currentUserId: currentUserId,
    currentUserDisplayName: currentUserDisplayName,
    currentUserAvatarUrl: currentUserAvatarUrl,
  );
  final normalizedCurrentWallet = WalletUtils.normalize(currentUserWallet);
  final normalizedCurrentId = WalletUtils.normalize(currentUserId);
  final normalizedSender = WalletUtils.normalize(message.senderWallet);
  // The sender's account says it for every message that names one: without a
  // wallet, sent with an earlier wallet, or read before the profile arrived.
  final isMine = (normalizedSender.isNotEmpty &&
          (normalizedSender == normalizedCurrentWallet ||
              normalizedSender == normalizedCurrentId)) ||
      message.isSentBy(accountId: currentUserId, wallet: currentUserWallet);

  return ResolvedMessagePresentation(
    rowKey: conversationMessageRowKey(message),
    senderLabel: participant.stableDisplayLabel,
    senderAvatarUrl: participant.avatarUrl,
    senderWallet: participant.walletAddress ?? message.senderWallet,
    isMine: isMine,
    senderNames: <String?>[
      participant.displayName,
      participant.username,
      message.senderDisplayName,
      message.senderUsername,
    ],
  );
}

/// The presentation the screen resolves for a message against the signed-in
/// profile. The own-message id is the session's account id, never the profile
/// row id, which a message does not carry as its sender.
ResolvedMessagePresentation resolveMessagePresentationForProfile({
  required ChatMessage message,
  required Conversation conversation,
  required ChatProvider chatProvider,
  required ProfileProvider profileProvider,
}) {
  final profile = profileProvider.currentUser;
  return resolveMessagePresentationForTesting(
    message: message,
    conversation: conversation,
    chatProvider: chatProvider,
    currentUserWallet: profile?.walletAddress,
    currentUserId: profileProvider.ownAccountId,
    currentUserDisplayName: profile?.displayName,
    currentUserAvatarUrl: profile?.avatar,
  );
}

/// Where a [ConversationScreen] is hosted.
///
/// [fullscreen] is a routed page (mobile) and keeps the leading Back control
/// that pops to the conversation list. [embedded] is hosted inside a shell
/// pane (desktop) that already owns navigation, so the header drops the
/// redundant Back control and aligns the title to the pane inset.
enum ConversationPresentation { fullscreen, embedded }

class ConversationScreen extends StatefulWidget {
  final Conversation conversation;
  final List<String>? preloadedMembers;
  final Map<String, String?>? preloadedAvatars;
  final Map<String, String?>? preloadedDisplayNames;
  final VoidCallback? onClose;
  final ConversationPresentation presentation;

  /// Where a conversation made from this one opens, when a list holds this
  /// thread.
  final ValueChanged<Conversation>? onOpenConversation;
  const ConversationScreen({
    super.key,
    required this.conversation,
    this.preloadedMembers,
    this.preloadedAvatars,
    this.preloadedDisplayNames,
    this.onClose,
    this.presentation = ConversationPresentation.fullscreen,
    this.onOpenConversation,
  });

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final GlobalKey _threadViewportKey = GlobalKey();
  late ChatProvider _chatProvider;
  late CacheProvider _cacheProvider;
  final SocketService _socketService = SocketService();
  bool _isUploading = false;
  final ScrollController _scrollController = ScrollController();

  /// Set while the person reads further up: the time of the newest message
  /// then. What is newer stands before the list's center and moves nothing.
  DateTime? _readingFrom;
  DateTime? _newestShownAt;
  bool _headingToNewest = false;
  final Key _threadCenterKey = UniqueKey();
  final Map<String, GlobalKey> _messageKeys = {};
  // Header-only compatibility caches. Message sender rows must resolve identity
  // through ChatProvider's participant identity cache.
  AccountCacheScope _headerCacheScope = AccountCacheScope.capture();
  bool _conversationScopeCurrent = true;
  final Map<String, String?> _headerAvatarUrlCache = {};
  final Map<String, String?> _headerDisplayNameCache = {};
  Timer? _scrollDebounce;
  final Set<String> _pendingReadMarks = {};

  /// Reactions each message showed last time, so only a new one pops.
  final Map<String, Set<String>> _seenReactions = {};

  /// The messages present when the thread opened never rise into place.
  bool _threadSeeded = false;

  /// The first read of this thread has not answered yet.
  bool _threadLoading = true;
  final Set<String> _animatedMessageIds =
      {}; // Track which messages have been animated
  Timer? _readQueueTimer;
  final List<_QueuedReadMark> _readQueue = [];
  final int _readQueueDelayMs = 150; // milliseconds between queued read sends
  String? _conversationAvatar;
  String? _conversationTitleOverride;
  List<String> _conversationMembers = [];
  String _lastParticipantHydrationSignature = '';
  String? _pendingParticipantHydrationSignature;
  final Set<String> _deleteDialogOpenConversationIds = <String>{};
  final Set<String> _deleteInFlightConversationIds = <String>{};
  bool _managementActionInFlight = false;
  String _normWallet(String? w) => WalletUtils.normalize(w);
  // Removed UserService cache listener usage; we now fetch user profiles directly.

  ChatMessage? _replyingTo;
  bool _mouse = RendererBinding.instance.mouseTracker.mouseIsConnected;

  /// The conversation the field's words belong to; null while it is changing.
  String? _draftId;
  bool _isSending = false;
  int _conversationEpoch = 0;
  final Map<String, int> _attachmentImageRetryCounts = <String, int>{};

  @override
  void initState() {
    super.initState();
    _chatProvider = Provider.of<ChatProvider>(context, listen: false);
    _cacheProvider = Provider.of<CacheProvider>(context, listen: false);
    // Defer initial load to a microtask to allow widget to fully initialize
    _chatProvider.addListener(_onChatProviderUpdated);
    _chatProvider.addThreadView(_showsThread);
    WidgetsBinding.instance.addObserver(this);
    _draftId = widget.conversation.id;
    _controller.text = _chatProvider.draftFor(widget.conversation.id);
    _controller.addListener(_keepDraft);
    // Header caches are local compatibility state only; message rows use
    // ChatProvider participant identities.
    if (!mounted) return;

    final initialTitle = widget.conversation.title?.trim();
    if (initialTitle != null && initialTitle.isNotEmpty) {
      _conversationTitleOverride = initialTitle;
    }

    _seedFromConversationMetadata();

    // Initialize caches from optional preloaded values to avoid network fetch
    if (widget.preloadedAvatars != null) {
      _headerAvatarUrlCache.addAll(widget.preloadedAvatars!);
    }
    if (widget.preloadedDisplayNames != null) {
      _headerDisplayNameCache.addAll(widget.preloadedDisplayNames!);
    }
    _scheduleHeaderCacheParticipantSeed();
    if (widget.preloadedMembers != null &&
        widget.preloadedMembers!.isNotEmpty) {
      _conversationMembers = List<String>.from(widget.preloadedMembers!);
      for (final wallet in _conversationMembers) {
        _hydrateFromGlobalCache(wallet);
      }
      // If a preloaded avatar is present for the header, set it too
      if (_conversationMembers.isNotEmpty) {
        final w = _conversationMembers.first;
        if (_headerAvatarUrlCache.containsKey(w) &&
            (_headerAvatarUrlCache[w]?.isNotEmpty ?? false)) {
          _conversationAvatar = _headerAvatarUrlCache[w];
        }
      }
    }
    // As a fallback, use provider-level preloaded maps if we didn't receive explicit preloaded data.
    if ((_conversationMembers.isEmpty || _conversationAvatar == null) &&
        _headerAvatarUrlCache.isEmpty &&
        _headerDisplayNameCache.isEmpty) {
      try {
        final map = _chatProvider
            .getPreloadedProfileMapsForConversation(widget.conversation.id);
        final members =
            (map['members'] as List<dynamic>?)?.cast<String>() ?? [];
        final avatars = (map['avatars'] as Map<String, String?>?) ?? {};
        final names = (map['names'] as Map<String, String?>?) ?? {};
        if (members.isNotEmpty) {
          _conversationMembers = members;
          if (_headerAvatarUrlCache.isEmpty && avatars.isNotEmpty) {
            _headerAvatarUrlCache.addAll(avatars);
          }
          if (_headerDisplayNameCache.isEmpty && names.isNotEmpty) {
            _headerDisplayNameCache.addAll(names);
          }
          if (_conversationAvatar == null &&
              _headerAvatarUrlCache.containsKey(members.first)) {
            _conversationAvatar = _headerAvatarUrlCache[members.first];
          }
          _scheduleHeaderCacheParticipantSeed();
        }
      } catch (_) {
        // Header cache seeding is optional; the conversation provider can retry.
      }
    }

    // Load messages and other conversation initialization off the main path
    _persistCacheSnapshots();
    _chatProvider.forgetMemberReadFailure(widget.conversation.id);
    Future(() async {
      if (!mounted) return;
      try {
        await _load();
      } catch (e) {
        debugPrint('ConversationScreen.initState: _load error: $e');
      }
    });

    // Continue initState: add scroll + socket listeners
    _scrollController.addListener(_onScroll);
    _socketService.addConnectListener(_onSocketConnected);
  }

  bool _showsThread(String conversationId) =>
      mounted &&
      widget.conversation.id == conversationId &&
      ModalRoute.of(context)?.isCurrent == true;

  /// A page over the thread came or went: what shows now is read now.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.of(context);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkVisibleMessages());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Coming back from a lost focus draws nothing by itself: ask for a frame.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _checkVisibleMessages())
      ..ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(covariant ConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id == widget.conversation.id) return;
    _conversationEpoch++;
    _isSending = false;
    _isUploading = false;
    _managementActionInFlight = false;
    _readQueue.clear();
    _pendingReadMarks.clear();
    _readQueueTimer?.cancel();
    _readQueueTimer = null;
    _scrollDebounce?.cancel();
    _messageKeys.clear();
    _animatedMessageIds.clear();
    _seenReactions.clear();
    _threadSeeded = false;
    _threadLoading = true;
    _readingFrom = null;
    _newestShownAt = null;
    _headingToNewest = false;
    _lastParticipantHydrationSignature = '';
    _pendingParticipantHydrationSignature = null;
    _conversationAvatar = null;
    _conversationMembers = <String>[];
    _headerAvatarUrlCache.clear();
    _headerDisplayNameCache.clear();
    _conversationTitleOverride =
        widget.conversation.title?.trim().isNotEmpty == true
            ? widget.conversation.title!.trim()
            : null;
    _draftId = null;
    _controller.text = _chatProvider.draftFor(widget.conversation.id);
    _draftId = widget.conversation.id;
    _replyingTo = null;
    _syncHeaderCacheScope();
    _conversationScopeCurrent = true;
    _seedFromConversationMetadata();
    if (widget.preloadedAvatars != null) {
      _headerAvatarUrlCache.addAll(widget.preloadedAvatars!);
    }
    if (widget.preloadedDisplayNames != null) {
      _headerDisplayNameCache.addAll(widget.preloadedDisplayNames!);
    }
    if (widget.preloadedMembers != null) {
      _conversationMembers = List<String>.from(widget.preloadedMembers!);
    }
    final messages = _chatProvider.messages[widget.conversation.id] ?? const [];
    _seedAndHydrateParticipants(messages);
    _chatProvider.forgetMemberReadFailure(widget.conversation.id);
    unawaited(
      _chatProvider.closeConversation(oldWidget.conversation.id).catchError(
            (Object error) => debugPrint(
              'ConversationScreen.didUpdateWidget: closeConversation failed: $error',
            ),
          ),
    );
    unawaited(
      _load().catchError(
        (Object error) => debugPrint(
          'ConversationScreen.didUpdateWidget: load failed: $error',
        ),
      ),
    );
  }

  void _seedFromConversationMetadata() {
    final conv = widget.conversation;
    final seen = <String>{};
    final seededMembers = <String>[];

    void addMember(String wallet, {String? displayName, String? avatarUrl}) {
      final trimmed = wallet.trim();
      if (trimmed.isEmpty) return;
      final lower = trimmed.toLowerCase();
      if (seen.add(lower)) {
        seededMembers.add(trimmed);
        _hydrateFromGlobalCache(trimmed);
      }
      if (displayName != null && displayName.trim().isNotEmpty) {
        final existing = _headerDisplayNameCache[trimmed];
        if (existing == null || existing.isEmpty || existing == trimmed) {
          _headerDisplayNameCache[trimmed] = displayName.trim();
        }
      }
      if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
        final existing = _headerAvatarUrlCache[trimmed];
        if (existing == null ||
            existing.isEmpty ||
            _isPlaceholderAvatar(existing, trimmed)) {
          _assignAvatarIfBetter(trimmed, avatarUrl.trim());
        }
      }
    }

    for (final profile in conv.memberProfiles) {
      addMember(profile.wallet,
          displayName: profile.displayName, avatarUrl: profile.avatarUrl);
    }
    if (conv.counterpartProfile != null) {
      addMember(conv.counterpartProfile!.wallet,
          displayName: conv.counterpartProfile!.displayName,
          avatarUrl: conv.counterpartProfile!.avatarUrl);
    }
    if (conv.memberWallets.isNotEmpty) {
      for (final wallet in conv.memberWallets) {
        addMember(wallet);
      }
    }

    if (_conversationMembers.isEmpty && seededMembers.isNotEmpty) {
      _conversationMembers = seededMembers;
    }

    _conversationAvatar ??= _normalizeAvatar(conv.displayAvatar) ??
        conv.displayAvatar ??
        (conv.counterpartProfile?.avatarUrl != null &&
                conv.counterpartProfile!.avatarUrl!.isNotEmpty
            ? _normalizeAvatar(conv.counterpartProfile!.avatarUrl)
            : null);

    if ((_conversationAvatar == null || _conversationAvatar!.isEmpty) &&
        _conversationMembers.isNotEmpty) {
      final primary = _conversationMembers.first;
      final candidate = _headerAvatarUrlCache[primary];
      if (candidate != null && candidate.isNotEmpty) {
        _conversationAvatar = candidate;
      }
    }
  }

  void _hydrateFromGlobalCache(String wallet) {
    if (wallet.isEmpty) return;
    try {
      final cachedAvatar = _cacheProvider.getAvatar(wallet);
      if (cachedAvatar != null && cachedAvatar.isNotEmpty) {
        final current = _headerAvatarUrlCache[wallet];
        if (current == null ||
            current.isEmpty ||
            _isPlaceholderAvatar(current, wallet)) {
          _assignAvatarIfBetter(wallet, cachedAvatar);
        }
      }
      final cachedName = _cacheProvider.getDisplayName(wallet);
      if (cachedName != null &&
          cachedName.isNotEmpty &&
          _isPlaceholderName(_headerDisplayNameCache[wallet], wallet)) {
        _headerDisplayNameCache[wallet] = cachedName;
      }
    } catch (_) {
      // The conversation header can use its existing name fallback.
    }
  }

  void _syncHeaderCacheScope() {
    if (_headerCacheScope.isCurrent) return;
    _headerCacheScope = AccountCacheScope.capture();
    _conversationScopeCurrent = false;
    _headerAvatarUrlCache.clear();
    _headerDisplayNameCache.clear();
    _conversationAvatar = null;
    _conversationMembers = [];
    _conversationTitleOverride = null;
    _draftId = null;
    _controller.clear();
    _replyingTo = null;
    _readQueue.clear();
    _pendingReadMarks.clear();
    _readQueueTimer?.cancel();
    _readQueueTimer = null;
  }

  void _persistCacheSnapshots({AccountCacheScope? scope}) {
    if (scope != null && !scope.isCurrent) return;
    _syncHeaderCacheScope();
    if (!mounted || !_cacheProvider.isInitialized) return;
    final avatarPayload = <String, String?>{};
    final displayPayload = <String, String?>{};
    for (final wallet in _headerAvatarUrlCache.keys) {
      // Persist the resolved avatar so a stale header snapshot cannot be
      // written back over a newer saved avatar.
      final resolved = _resolvedHeaderAvatar(wallet);
      if (resolved == null) continue;
      avatarPayload[wallet] = resolved;
    }
    _headerDisplayNameCache.forEach((wallet, name) {
      if ((name ?? '').trim().isEmpty || name == wallet) return;
      displayPayload[wallet] = name!.trim();
    });
    if (avatarPayload.isEmpty && displayPayload.isEmpty) return;
    unawaited(_cacheProvider.mergeProfiles(
      scope: scope ?? _headerCacheScope,
      avatars: avatarPayload.isEmpty ? null : avatarPayload,
      displayNames: displayPayload.isEmpty ? null : displayPayload,
    ));
  }

  /// Header avatar for [wallet] under the shared rule: the UserService cached
  /// avatar wins over this screen's payload snapshot, which is the fallback.
  String? _resolvedHeaderAvatar(String wallet) {
    final normalizedWallet = WalletUtils.normalize(wallet);
    return UserService.resolveAvatarUrl(
      wallet: wallet,
      payloadUrl: _headerAvatarUrlCache[wallet] ??
          _headerAvatarUrlCache[normalizedWallet],
    );
  }

  void _seedHeaderCacheIntoParticipantProvider() {
    final wallets = <String>{
      ..._conversationMembers,
      ..._headerAvatarUrlCache.keys,
      ..._headerDisplayNameCache.keys,
    };
    for (final wallet in wallets) {
      final normalizedWallet = WalletUtils.normalize(wallet);
      if (normalizedWallet.isEmpty) continue;
      final displayName = _headerDisplayNameCache[wallet] ??
          _headerDisplayNameCache[normalizedWallet];
      final avatarUrl = _resolvedHeaderAvatar(wallet);
      _chatProvider.upsertParticipantIdentity(
        ResolvedConversationParticipant(
          identityKey: normalizeParticipantIdentityKey(
            walletAddress: normalizedWallet,
            userId: normalizedWallet,
          ),
          walletAddress: normalizedWallet,
          userId: normalizedWallet,
          displayName: displayName,
          avatarUrl: avatarUrl,
          source: ParticipantIdentitySource.conversationSnapshot,
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  void _upsertHeaderFetchedUser(User user) {
    _chatProvider.upsertParticipantIdentity(
      ResolvedConversationParticipant(
        identityKey: normalizeParticipantIdentityKey(
          walletAddress: user.id,
          userId: user.id,
        ),
        walletAddress: user.id,
        userId: user.id,
        displayName: user.name,
        username: user.username,
        avatarUrl: user.profileImageUrl,
        source: ParticipantIdentitySource.profileHydration,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Load the messages and associated member data for this conversation.
  Future<void> _load() async {
    _syncHeaderCacheScope();
    if (!_conversationScopeCurrent) return;
    final cacheScope = AccountCacheScope.capture();
    final conversation = widget.conversation;
    final conversationId = conversation.id;
    final conversationEpoch = _conversationEpoch;
    bool isCurrentConversation() =>
        mounted &&
        cacheScope.isCurrent &&
        conversationId == widget.conversation.id &&
        conversationEpoch == _conversationEpoch;
    // Capture current wallet synchronously to avoid using BuildContext inside background async futures
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final myWallet = (profile.currentUser?.walletAddress ?? '');

    // Load messages and return quickly to render UI. Heavy follow-ups run in background.
    List<ChatMessage> list = [];
    final drops = _chatProvider.dropCount(conversationId);
    while (true) {
      final session = _chatProvider.sessionGeneration;
      try {
        list = await _chatProvider.loadMessages(conversationId);
      } catch (e) {
        debugPrint('ConversationScreen._load: loadMessages failed: $e');
        list = [];
      }
      // Taken away meanwhile: nothing of it is read or subscribed again.
      if (!isCurrentConversation() ||
          drops != _chatProvider.dropCount(conversationId)) {
        return;
      }
      // Opened by its address, the thread is asked for before the profile is
      // there. That answer is thrown away with the wallet's arrival; an empty
      // list would then read as "nobody has written yet". Ask again.
      if (session == _chatProvider.sessionGeneration) break;
    }
    _threadLoading = false;
    _seedAndHydrateParticipants(list);

    // Build a set of remote senders for header fallback only. Message row
    // identity is seeded/hydrated in ChatProvider above.
    final Set<String> remoteSenderWallets = {};
    for (final m in list) {
      final w = m.senderWallet;
      if (w.isEmpty) continue;
      if (_normWallet(w) == _normWallet(myWallet)) continue;
      remoteSenderWallets.add(w);
    }

    // Update UI with messages (and now with pre-fetched avatars/names)
    // Prefer to set conversation header info from first other participant if available
    final firstOther =
        remoteSenderWallets.isNotEmpty ? remoteSenderWallets.first : null;
    if (firstOther != null && !_conversationMembers.contains(firstOther)) {
      _conversationMembers = [firstOther];
      // prefer cached avatar & name if available
      if (_headerAvatarUrlCache.containsKey(firstOther) &&
          (_headerAvatarUrlCache[firstOther]?.isNotEmpty ?? false)) {
        if (_isPlaceholderAvatar(_conversationAvatar, firstOther)) {
          _conversationAvatar = _headerAvatarUrlCache[firstOther];
        }
      }
    }

    if (mounted) {
      setState(() {});
    }
    debugPrint(
        'ConversationScreen._load: ${list.length} messages loaded for $conversationId');
    _persistCacheSnapshots(scope: cacheScope);

    // Open conversation subscription, mark read, and fetch members in background; don't block initial render.
    Future(() async {
      if (!isCurrentConversation()) return;
      try {
        await _chatProvider.openConversation(conversationId);
      } catch (e) {
        debugPrint('ConversationScreen._load: openConversation failed: $e');
      }
      if (!isCurrentConversation()) return;

      try {
        final mems = await _chatProvider.fetchMembers(conversationId);
        if (!isCurrentConversation()) return;
        final wallets = (mems as List)
            .map((e) => (e['wallet_address'] as String?) ?? '')
            .where(
                (w) => w.isNotEmpty && _normWallet(w) != _normWallet(myWallet))
            .toList();

        // If backend returned no members, infer from messages in provider
        if (wallets.isEmpty) {
          final providerMessages =
              _chatProvider.messages[conversationId] ?? const [];
          for (final m in providerMessages) {
            try {
              final w = m.senderWallet;
              if (w.isNotEmpty && _normWallet(w) != _normWallet(myWallet)) {
                wallets.add(w);
                break;
              }
            } catch (_) {
              // Ignore one malformed wallet field and inspect the next member.
            }
          }
        }

        if (wallets.isNotEmpty) {
          _conversationMembers = wallets;
          for (final wallet in wallets) {
            _hydrateFromGlobalCache(wallet);
          }
        }

        // Fetch display name and avatar for header from user service (prefer caches first)
        if (wallets.isNotEmpty) {
          try {
            final missing = <String>[];
            for (final w in wallets) {
              final cu = _chatProvider.getCachedUser(w);
              if (cu != null) {
                if (cu.profileImageUrl != null &&
                    cu.profileImageUrl!.isNotEmpty) {
                  final cur = _headerAvatarUrlCache[cu.id];
                  final candidate = (cu.profileImageUrl != null &&
                          cu.profileImageUrl!.isNotEmpty)
                      ? (_normalizeAvatar(cu.profileImageUrl) ??
                          cu.profileImageUrl)
                      : null;
                  if (candidate != null && _isPlaceholderAvatar(cur, cu.id)) {
                    _assignAvatarIfBetter(cu.id, candidate,
                        allowOverrideReal: true);
                  }
                }
                if (cu.name.isNotEmpty) {
                  final cur = _headerDisplayNameCache[cu.id];
                  if (_isPlaceholderName(cur, cu.id)) {
                    _headerDisplayNameCache[cu.id] = cu.name;
                  }
                }
              } else {
                missing.add(w);
              }
            }
            if (missing.isNotEmpty) {
              final users = await UserService.getUsersByWallets(missing);
              if (!isCurrentConversation()) return;
              try {
                EventBus().emitProfilesUpdated(users);
              } catch (_) {
                // Cached profiles are already applied; this event only informs listeners.
              }
              for (final u in users) {
                _upsertHeaderFetchedUser(u);
                final key = u.id;
                final curAv = _headerAvatarUrlCache[key];
                final curName = _headerDisplayNameCache[key];
                if (u.profileImageUrl != null &&
                    u.profileImageUrl!.isNotEmpty) {
                  final candidate = (u.profileImageUrl != null &&
                          u.profileImageUrl!.isNotEmpty)
                      ? (_normalizeAvatar(u.profileImageUrl) ??
                          u.profileImageUrl)
                      : null;
                  if (candidate != null && _isPlaceholderAvatar(curAv, key)) {
                    _assignAvatarIfBetter(key, candidate,
                        allowOverrideReal: true);
                  }
                }
                if (u.name.isNotEmpty) {
                  if (_isPlaceholderName(curName, key)) {
                    _headerDisplayNameCache[key] = u.name;
                  }
                }
              }
            }
          } catch (_) {
            // Participant prefetch can retry on the next conversation update.
          }
        }

        // Prefer conversation display avatar from model if present
        _conversationAvatar = _normalizeAvatar(conversation.displayAvatar) ??
            conversation.displayAvatar;
        if (_conversationAvatar == null || _conversationAvatar!.isEmpty) {
          if (!conversation.isGroup && wallets.isNotEmpty) {
            final cached = _chatProvider.getCachedUser(wallets.first);
            if (cached != null && (cached.profileImageUrl ?? '').isNotEmpty) {
              _conversationAvatar = _normalizeAvatar(cached.profileImageUrl) ??
                  cached.profileImageUrl;
            } else if (_headerAvatarUrlCache[wallets.first]?.isNotEmpty ??
                false) {
              _conversationAvatar = _headerAvatarUrlCache[wallets.first];
            }
          }
        }

        if (isCurrentConversation()) {
          debugPrint(
              'ConversationScreen._load: header avatar=$_conversationAvatar, members=${_conversationMembers.length}, display cache keys=${_headerDisplayNameCache.keys.length}');
          _scheduleHeaderCacheParticipantSeed();
          setState(() {});
          _persistCacheSnapshots(scope: cacheScope);
        }
      } catch (e) {
        debugPrint(
            'ConversationScreen: failed to fetch members for header: $e');
      }
    });

    // Defer per-message marking to viewport-based detection
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isCurrentConversation()) _checkVisibleMessages();
    });
  }

  void _seedAndHydrateParticipants(Iterable<ChatMessage> messages) {
    final list = messages.toList(growable: false);
    final senderKeys = list
        .map((message) => WalletUtils.normalize(message.senderWallet))
        .where((wallet) => wallet.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final signature = '${widget.conversation.id}:${senderKeys.join('|')}';
    if (signature == _lastParticipantHydrationSignature ||
        signature == _pendingParticipantHydrationSignature) {
      return;
    }
    _pendingParticipantHydrationSignature = signature;
    final conversation = widget.conversation;
    final cacheScope = AccountCacheScope.capture();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pendingParticipantHydrationSignature != signature) return;
      _pendingParticipantHydrationSignature = null;
      if (!mounted ||
          !cacheScope.isCurrent ||
          widget.conversation.id != conversation.id ||
          _lastParticipantHydrationSignature == signature) {
        return;
      }
      _lastParticipantHydrationSignature = signature;
      _chatProvider.seedConversationParticipants(conversation);
      _chatProvider.seedMessageParticipants(list);
      unawaited(_chatProvider.hydrateConversationParticipants(
        conversation: conversation,
        messages: list,
      ));
    });
  }

  void _scheduleHeaderCacheParticipantSeed() {
    final conversation = widget.conversation;
    final cacheScope = AccountCacheScope.capture();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !cacheScope.isCurrent ||
          widget.conversation.id != conversation.id) {
        return;
      }
      _seedHeaderCacheIntoParticipantProvider();
    });
  }

  /// Normalize avatar URLs returned by backend to absolute URLs or gateways.
  String? _normalizeAvatar(String? a) {
    return MediaUrlResolver.resolve(a);
  }

  bool _isPlaceholderAvatar(String? current, String wallet) {
    if (current == null || current.isEmpty) return true;
    if (UserService.isPlaceholderAvatarUrl(current)) return true;
    try {
      return current == UserService.safeAvatarUrl(wallet);
    } catch (_) {
      return false;
    }
  }

  String? _normalizeAndValidateAvatar(String wallet, String? avatar) {
    if (wallet.isEmpty) return null;
    final normalized = _normalizeAvatar(avatar);
    if (normalized == null || normalized.isEmpty) return null;
    if (_isPlaceholderAvatar(normalized, wallet)) return null;
    return normalized;
  }

  bool _assignAvatarIfBetter(String wallet, String? avatar,
      {bool allowOverrideReal = false}) {
    final normalized = _normalizeAndValidateAvatar(wallet, avatar);
    if (normalized == null) return false;
    final current = _headerAvatarUrlCache[wallet];
    final hasReal = current != null &&
        current.isNotEmpty &&
        !_isPlaceholderAvatar(current, wallet);
    if (hasReal && !allowOverrideReal) return false;
    if (current == normalized) return false;
    _headerAvatarUrlCache[wallet] = normalized;
    _promoteConversationAvatar(wallet);
    return true;
  }

  void _promoteConversationAvatar(String wallet) {
    if (_conversationMembers.isEmpty) return;
    final primary = _conversationMembers.first;
    if (primary != wallet) return;
    final candidate = _headerAvatarUrlCache[wallet];
    if (candidate == null || candidate.isEmpty) return;
    if (_conversationAvatar == null ||
        _isPlaceholderAvatar(_conversationAvatar, wallet)) {
      _conversationAvatar = candidate;
    }
  }

  bool _isPlaceholderName(String? current, String wallet) {
    if (current == null || current.isEmpty) return true;
    return current == wallet || current == 'Conversation' || current == 'Group';
  }

  /// Simple time-ago formatter used in chat bubbles and tooltips.
  String _formatTimeAgo(DateTime dt) {
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 60) return l10n.commonTimeAgoJustNow;
    if (diff.inMinutes < 60) return l10n.commonTimeAgoMinutes(diff.inMinutes);
    if (diff.inHours < 24) return l10n.commonTimeAgoHours(diff.inHours);
    if (diff.inDays < 7) return l10n.commonTimeAgoDays(diff.inDays);
    return KubusDateFormat.dMMMy(l10n.localeName).format(dt.toLocal());
  }

  Future<void> _send() async {
    if (_isSending ||
        !_conversationScopeCurrent ||
        !_headerCacheScope.isCurrent) {
      return;
    }
    final typed = _controller.text;
    final text = typed.trim();
    if (text.isEmpty) return;
    final conversationId = widget.conversation.id;
    final conversationEpoch = _conversationEpoch;
    final cacheScope = AccountCacheScope.capture();
    final replyToId = _replyingTo?.id;
    setState(() => _isSending = true);
    // The words are on their way from here: neither the field nor the draft
    // offers them a second time.
    _controller.clear();
    _goToNewest();
    final drops = _chatProvider.dropCount(conversationId);
    try {
      await _chatProvider.sendMessage(
        conversationId,
        text,
        replyToId: replyToId,
      );
      if (!mounted ||
          !cacheScope.isCurrent ||
          conversationEpoch != _conversationEpoch ||
          conversationId != widget.conversation.id) {
        return;
      }
      if (_replyingTo?.id == replyToId) {
        setState(() => _replyingTo = null);
      }
      // Fire a lightweight local notification only after confirmed delivery.
      try {
        PushNotificationService().showCommunityInteractionNotification(
          postId: conversationId,
          type: 'message',
          userName: AppLocalizations.of(context)!.commonYou,
          comment: text,
        );
      } catch (_) {
        // Message send completion does not depend on optional activity tracking.
      }
    } catch (error) {
      // The conversation is gone, and its words with it.
      if (drops != _chatProvider.dropCount(conversationId)) return;
      final held = cacheScope.isCurrent &&
          (_chatProvider.messages[conversationId] ?? const [])
              .any((m) => _isUnsent(m) && m.message.trim() == text);
      final shown = mounted &&
          cacheScope.isCurrent &&
          conversationEpoch == _conversationEpoch &&
          conversationId == widget.conversation.id;
      // A row that holds the words has its own way to try again. Without one
      // they come back, unless something new was written meanwhile.
      if (!held && cacheScope.isCurrent) {
        if (shown) {
          if (_controller.text.isEmpty) _controller.text = typed;
        } else if (_chatProvider.draftFor(conversationId).isEmpty) {
          _chatProvider.saveDraft(conversationId, typed);
        }
      }
      if (shown) {
        if (!held) {
          _showSendFailed();
        } else {
          // Its Retry is in sight, wherever the person has read to since.
          _goToNewest();
          if (_replyingTo?.id == replyToId) setState(() => _replyingTo = null);
        }
      }
      debugPrint('ConversationScreen: sendMessage failed: $error');
    } finally {
      if (mounted && conversationEpoch == _conversationEpoch) {
        setState(() => _isSending = false);
      }
    }
  }

  /// After the person's own send the thread goes to its newest end.
  void _goToNewest() {
    if (!mounted || !_scrollController.hasClients) return;
    _rejoinThread();
    _headingToNewest = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(_scrollToNewest()))
      ..ensureVisualUpdate();
  }

  Future<void> _scrollToNewest() async {
    if (mounted && _scrollController.hasClients) {
      if (messagingReduceMotion(context)) {
        _scrollController.jumpTo(0);
      } else {
        await _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
      // A row added below what was in sight is measured only on the way
      // there, and the list moves up by its height: go the rest of the way,
      // unless the person has taken hold of it.
      for (var i = 0; i < 2; i++) {
        WidgetsBinding.instance.ensureVisualUpdate();
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || !_scrollController.hasClients) break;
        final position = _scrollController.position;
        if (position.isScrollingNotifier.value || position.pixels <= 0) break;
        _scrollController.jumpTo(0);
      }
    }
    _headingToNewest = false;
  }

  /// One run from the newest end again; what is in sight stays where it is.
  void _rejoinThread() {
    if (!mounted || _readingFrom == null || !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    position.correctBy(-position.minScrollExtent);
    setState(() => _readingFrom = null);
  }

  bool _onThreadScrollEnd(ScrollEndNotification notification) {
    if (notification.depth == 0 && notification.metrics.extentBefore <= 100) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _rejoinThread())
        ..ensureVisualUpdate();
    }
    return false;
  }

  void _keepDraft() {
    final id = _draftId;
    if (id != null) _chatProvider.saveDraft(id, _controller.text);
  }

  bool _isUnsent(ChatMessage message) =>
      message.data?['sendStatus'] == 'failed';

  void _showSendFailed() {
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.shareMessageFailedToast),
      ),
    );
  }

  /// One press sends one message: the failed one leaves the thread before it
  /// goes again, and nothing else is sent meanwhile.
  Future<void> _retry(ChatMessage message) async {
    if (_isSending ||
        !_conversationScopeCurrent ||
        !_headerCacheScope.isCurrent) {
      return;
    }
    final conversationId = widget.conversation.id;
    final conversationEpoch = _conversationEpoch;
    setState(() => _isSending = true);
    try {
      // A server without the client id rule would take it twice: ask for the
      // newest page first, and send only what is still unsent.
      try {
        await _chatProvider.loadMessages(conversationId);
      } catch (error) {
        debugPrint('ConversationScreen: reload before retry failed: $error');
      }
      if (!mounted ||
          conversationEpoch != _conversationEpoch ||
          !_conversationScopeCurrent ||
          !(_chatProvider.messages[conversationId] ?? const [])
              .any((m) => m.id == message.id)) {
        return;
      }
      _chatProvider.discardFailedMessage(conversationId, message.id);
      _goToNewest();
      await _chatProvider.sendMessage(
        conversationId,
        message.message,
        replyToId: message.data?['replyToId'] as String?,
        // The same client id: a server that already has it answers with it.
        data: <String, dynamic>{
          if (message.data?['clientTempId'] != null)
            'clientTempId': message.data!['clientTempId'],
        },
      );
    } catch (error) {
      debugPrint('ConversationScreen: retry failed: $error');
    } finally {
      if (mounted && conversationEpoch == _conversationEpoch) {
        setState(() => _isSending = false);
      }
    }
  }

  Widget _buildReadersAvatars(List<Map<String, dynamic>> readers,
      String senderWallet, String? senderUserId) {
    if (readers.isEmpty) return const SizedBox.shrink();
    final items = readers
        .where((r) => isReceiptFromOtherThanSender(
              r,
              senderUserId: senderUserId,
              senderWallet: senderWallet,
            ))
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final count = items.length;
    final visible = items.take(3).toList();
    final double avatarSize = 16.0;
    final double overlap = 6.0;
    final totalWidth = (visible.length * (avatarSize - overlap)) + avatarSize;
    return SizedBox(
      width: totalWidth,
      height: avatarSize,
      child: Stack(children: [
        for (var i = 0; i < visible.length; i++)
          Positioned(
            left: i * (avatarSize - overlap),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: 20 + (i * 40)),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Builder(
                  key: ValueKey(_readerKey(visible[i], i)),
                  builder: (ctx) {
                    final r = visible[i];
                    final avatar = r['avatar_url'] as String?;
                    final wallet = (r['wallet_address'] as String? ??
                        r['wallet'] as String? ??
                        '');
                    final userId = (r['user_id'] as String? ??
                        r['userId'] as String? ??
                        '');
                    final effectiveAvatar =
                        (avatar != null && avatar.isNotEmpty)
                            ? (_normalizeAvatar(avatar) ?? avatar)
                            : null;
                    final display =
                        _nameOf(wallet, <String?>[r['displayName'] as String?]);
                    String suffix = '';
                    final readAtStr =
                        r['read_at'] as String? ?? r['readAt'] as String?;
                    if (readAtStr != null && readAtStr.isNotEmpty) {
                      try {
                        final dt = DateTime.parse(readAtStr);
                        suffix = ' · ${_formatTimeAgo(dt)}';
                      } catch (_) {
                        // Malformed read timestamps omit the optional time suffix.
                      }
                    }
                    return Tooltip(
                      message: '$display$suffix',
                      child: _buildAvatar(
                          effectiveAvatar, wallet.isNotEmpty ? wallet : userId,
                          radius: avatarSize / 2),
                    );
                  }),
            ),
          ),
        if (count > 3)
          Positioned(
            left: visible.length * (avatarSize - overlap),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: KubusSpacing.sm,
                vertical: KubusSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(KubusRadius.sm),
                border: Border.all(
                    color: Theme.of(context).colorScheme.surface, width: 1.0),
              ),
              child: Text('+${count - visible.length}',
                  style: KubusTypography.inter(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurface)),
            ),
          ),
      ]),
    );
  }

  /// A reader counts when it is someone other than the sender. Account-only
  /// readers (no wallet) count by account id.
  bool _hasReceivedRead(List<Map<String, dynamic>> readers, String senderWallet,
      {String? senderUserId}) {
    return hasReceiptFromOtherThanSender(
      readers,
      senderUserId: senderUserId,
      senderWallet: senderWallet,
    );
  }

  /// A stable key for a reader avatar: the wallet, else the account id.
  String _readerKey(Map<String, dynamic> reader, int index) {
    final wallet = (reader['wallet_address'] as String? ??
            reader['wallet'] as String? ??
            '')
        .trim();
    if (wallet.isNotEmpty) return wallet;
    final userId =
        (reader['user_id'] as String? ?? reader['userId'] as String? ?? '')
            .trim();
    return userId.isNotEmpty ? userId : '#$index';
  }

  /// A new message rises 8 px and settles; the wrapper is always there so a
  /// rebuild does not cut the movement short.
  Widget _wrapWithAnimation(Widget child, bool animate,
      {required String messageId}) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('anim_$messageId'),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: animate ? 0 : 1, end: 1),
      builder: (context, value, moved) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 8),
          child: moved,
        ),
      ),
      child: child,
    );
  }

  Widget _buildAvatar(String? avatarUrl, String wallet, {double radius = 18}) {
    // Delegate to safeAvatarWidget which handles network errors and fallbacks.
    final normalized = _normalizeAvatar(avatarUrl) ?? avatarUrl;
    try {
      debugPrint(
          'ConversationScreen._buildAvatar: wallet=$wallet, avatarUrl=$normalized');
      final isLoading = avatarUrl == null || avatarUrl.isEmpty;
      return KubusIdentityAvatar(
          avatarUrl: normalized,
          wallet: wallet,
          radius: radius,
          isLoading: isLoading);
    } catch (e, st) {
      debugPrint(
          'ConversationScreen._buildAvatar: AvatarWidget build failed for $wallet, avatarUrl=$normalized: $e\n$st');
      // Return a simple initials-based fallback to avoid crash
      final parts = wallet.trim().split(RegExp(r'\\s+'));
      final initials = parts
          .where((p) => p.isNotEmpty)
          .map((p) => p[0])
          .take(2)
          .join()
          .toUpperCase();
      final base = Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(
                  AvatarWidget.shapeRadiusFor(radius: radius))),
          alignment: Alignment.center,
          child: Text(initials.isNotEmpty ? initials : 'U',
              style: TextStyle(
                  fontSize: (radius * 0.7).clamp(10, 14).toDouble(),
                  fontWeight: FontWeight.w600)));
      final isLoading = avatarUrl == null || avatarUrl.isEmpty;
      if (isLoading) {
        return Stack(alignment: Alignment.center, children: [
          base,
          SizedBox(
              width: radius,
              height: radius,
              child: InlineLoading(
                  expand: true,
                  shape: BoxShape.circle,
                  tileSize: (radius * 0.25).clamp(4.0, 10.0)))
        ]);
      }
      return base;
    }
  }

  /// The server's upload rules: each extension with a type it accepts for it.
  static const Map<String, String> _attachmentTypes = <String, String>{
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'avi': 'video/x-msvideo',
    'webm': 'video/webm',
    'glb': 'model/gltf-binary',
    'gltf': 'model/gltf+json',
    'usdz': 'model/vnd.usdz+zip',
  };

  Future<void> _attachAndSend() async {
    if (_isUploading ||
        _isSending ||
        !_conversationScopeCurrent ||
        !_headerCacheScope.isCurrent) {
      return;
    }
    final conversationId = widget.conversation.id;
    final conversationEpoch = _conversationEpoch;
    final cacheScope = AccountCacheScope.capture();
    setState(() => _isUploading = true);
    try {
      // What the server takes in a message, and nothing else.
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _attachmentTypes.keys.toList(),
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      if (!mounted ||
          !cacheScope.isCurrent ||
          conversationEpoch != _conversationEpoch ||
          conversationId != widget.conversation.id) {
        return;
      }
      final file = result.files.first;
      List<int> bytes;
      if (kIsWeb) {
        if (file.bytes == null) return;
        bytes = file.bytes!;
      } else {
        final path = file.path;
        if (path == null) return;
        final f = io.File(path);
        bytes = await f.readAsBytes();
      }
      if (!mounted ||
          !cacheScope.isCurrent ||
          conversationEpoch != _conversationEpoch ||
          conversationId != widget.conversation.id) {
        return;
      }
      final filename = file.name;
      final ext = file.extension?.toLowerCase() ?? '';
      final contentType = _attachmentTypes[ext] ?? 'application/octet-stream';
      final uploaded = await _chatProvider.uploadAttachment(
        conversationId,
        bytes,
        filename,
        contentType,
      );
      if (uploaded['success'] != true) {
        throw StateError('upload refused (${uploaded['status']})');
      }
      if (!mounted ||
          !cacheScope.isCurrent ||
          conversationEpoch != _conversationEpoch ||
          conversationId != widget.conversation.id) {
        return;
      }
      // The socket should push the new message; we refresh local list just in case
      await _load();
      if (mounted &&
          conversationEpoch == _conversationEpoch &&
          conversationId == widget.conversation.id) {
        _goToNewest();
      }
    } catch (e) {
      if (mounted &&
          cacheScope.isCurrent &&
          conversationEpoch == _conversationEpoch &&
          conversationId == widget.conversation.id) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content:
                Text(AppLocalizations.of(context)!.commonActionFailedToast),
          ),
        );
      }
      debugPrint('Attachment upload error: $e');
    } finally {
      if (mounted && conversationEpoch == _conversationEpoch) {
        setState(() => _isUploading = false);
      }
    }
  }

  Widget _buildReplyPreview(EdgeInsets side) {
    if (_replyingTo == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final isMe =
        _resolveMessagePresentation(_replyingTo!, _chatProvider, profile)
            .isMine;
    final senderName = isMe
        ? l10n.commonYou
        : _senderName(
            _resolveMessagePresentation(_replyingTo!, _chatProvider, profile));

    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    return Padding(
      key: const Key('thread_reply_preview'),
      padding: side.copyWith(top: KubusSpace.s8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(left: KubusSpace.s8),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: colors.ink, width: 2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.messagesReplyingToLabel(senderName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.smallStrong,
                  ),
                  KubusFamilyBrandText(
                    _replyingTo!.message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.small,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.commonClose,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: KubusIcon(KubusGlyph.close, color: colors.ink),
            onPressed: () => setState(() => _replyingTo = null),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageReactions(ChatMessage message, bool isMe) {
    if (message.reactions.isEmpty) {
      return const SizedBox.shrink();
    }

    final reactionCounts = <String, int>{};
    final myReactions = <String>{};
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final currentUserWallet = profile.currentUser?.walletAddress;
    final currentAccountId = profile.ownAccountId;

    for (final r in message.reactions) {
      reactionCounts[r.emoji] = r.count;
      if (r.isReactedBy(
        accountId: currentAccountId,
        wallet: currentUserWallet,
      )) {
        myReactions.add(r.emoji);
      }
    }

    final known = _seenReactions[message.id];
    final arrived = <String>{
      if (known != null) ...reactionCounts.keys.toSet().difference(known),
    };
    _seenReactions[message.id] = reactionCounts.keys.toSet();

    // A Wrap leaves its own spacing out of the width it asks a message for, so
    // the last of the row would drop to the next line.
    return Wrap(
      runSpacing: KubusSpace.s8,
      alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
      children: reactionCounts.entries.indexed.map((item) {
        final (index, entry) = item;
        final chip = ThreadReaction(
          key: ValueKey('reaction_${message.id}_${entry.key}'),
          emoji: entry.key,
          count: entry.value,
          mine: myReactions.contains(entry.key),
          arrived: arrived.contains(entry.key),
          onTap: () async {
            try {
              await _chatProvider.toggleReaction(
                  widget.conversation.id, message.id, entry.key);
            } catch (e) {
              if (kDebugMode) {
                debugPrint('ConversationScreen: reaction tap failed: $e');
              }
            }
          },
        );
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: isMe && index > 0 ? KubusSpace.s8 : 0,
            end: !isMe && index < reactionCounts.length - 1 ? KubusSpace.s8 : 0,
          ),
          child: chip,
        );
      }).toList(),
    );
  }

  void _showMessageOptions(ChatMessage message) {
    final l10n = AppLocalizations.of(context)!;
    final conversationId = widget.conversation.id;
    final conversationEpoch = _conversationEpoch;
    final accountScope = _headerCacheScope;
    bool stillHere() =>
        mounted &&
        _conversationScopeCurrent &&
        accountScope.isCurrent &&
        conversationEpoch == _conversationEpoch &&
        conversationId == widget.conversation.id;
    // A row only this device has: no server knows it to answer or react to.
    final local = message.id.startsWith('temp-');
    showAccountModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KubusFamilyColors.of(context).ground,
      shape: const RoundedRectangleBorder(),
      builder: (context) => ThreadMessageOptions(
        onDelete: !_isUnsent(message)
            ? null
            : () {
                Navigator.pop(context);
                if (!stillHere()) return;
                _chatProvider.discardFailedMessage(conversationId, message.id);
              },
        onReaction: local
            ? null
            : (emoji) async {
                Navigator.pop(context);
                if (!stillHere()) return;
                try {
                  await _chatProvider.toggleReaction(
                      conversationId, message.id, emoji);
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint(
                        'ConversationScreen: reaction toggle failed: $e');
                  }
                }
              },
        onReply: local
            ? null
            : () {
                Navigator.pop(context);
                if (!stillHere()) return;
                setState(() => _replyingTo = message);
              },
        onCopy: () async {
          Navigator.pop(context);
          try {
            if (!stillHere()) return;
            await Clipboard.setData(ClipboardData(text: message.message));
            if (!mounted) return;
            ScaffoldMessenger.of(this.context).showKubusSnackBar(
              SnackBar(
                  content: Text(l10n.messagesMessageCopiedToClipboardToast)),
            );
          } catch (e) {
            if (kDebugMode) {
              debugPrint('ConversationScreen: copy failed: $e');
            }
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => KubusOpenedPage(
        enabled: widget.presentation != ConversationPresentation.embedded,
        place: KubusPlace.community,
        // A column in the middle of the window, which knows no menu.
        aware: false,
        builder: _build,
      );

  Widget _build(BuildContext context) {
    // The rows name their people: another account or a new name draws them
    // again.
    context.select<ProfileProvider, UserProfile?>(
      (provider) => provider.currentUser,
    );
    context.select<ChatProvider, int>(
      (provider) => provider.participantIdentityRevision,
    );
    _syncHeaderCacheScope();
    final providerMessages = _conversationScopeCurrent
        ? _chatProvider.messages[widget.conversation.id] ?? const []
        : const <ChatMessage>[];
    if (providerMessages.isNotEmpty && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        try {
          final pos = _scrollController.position;
          if (_readingFrom == null && pos.pixels <= 100) {
            if (messagingReduceMotion(context)) {
              _scrollController.jumpTo(0.0);
            } else {
              _scrollController.animateTo(
                0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          }
        } catch (_) {
          // A disposed scroll controller needs no further position correction.
        }
      });
    }

    final colors = KubusFamilyColors.of(context);
    final isEmbedded = widget.presentation == ConversationPresentation.embedded;
    final wide = isEmbedded || MediaQuery.sizeOf(context).width >= 900;
    final grid = KubusGrid.of(context);
    final gutter = grid.gutter;
    // On a tablet the thread keeps the page's margin, as every page does; on
    // a wider window without the list it is a column of its own.
    final tablet = !isEmbedded &&
        grid.width >= KubusGrid.tabletFrom &&
        grid.width < KubusGrid.desktopFrom;
    final margin = tablet ? gutter : KubusSpace.s21;
    final scaler = MediaQuery.textScalerOf(context);
    // Name and handle, or the avatar, whichever is taller.
    // At large text the name takes two lines, above a second line of its own.
    final headRow = math.max(48.0, scaler.scale(21) * (_largeHead ? 3 : 2));
    final headTop = wide ? KubusSpace.s34 + KubusSpacing.xs + 2 : 8.0;
    final headHeight = headTop + headRow + (wide ? KubusSpace.s34 : 8.0);
    final sidePadding = isEmbedded
        ? EdgeInsets.only(right: gutter)
        : EdgeInsets.symmetric(horizontal: margin);

    Widget column(Widget child) => Align(
          alignment: isEmbedded ? Alignment.topLeft : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isEmbedded
                  ? ThreadMetrics.wideColumn + gutter
                  : tablet
                      ? grid.width
                      : kMessagingColumnMaxWidth,
            ),
            child: child,
          ),
        );

    // Older messages are asked for as the top comes near.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadOlder());

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(headHeight),
        child: SafeArea(
          bottom: false,
          child: column(
            Padding(
              padding: EdgeInsets.only(
                top: headTop,
                // Without its own Back the portrait stands on the messages'
                // edge.
                left: isEmbedded
                    ? 0
                    : KubusIslandScope.railHasBackOf(context)
                        ? margin
                        : margin - 12,
                right: isEmbedded ? math.max(0, gutter - 12) : margin - 12,
              ),
              child: SizedBox(
                height: headRow,
                child: Row(
                  children: [
                    if (!isEmbedded &&
                        !KubusIslandScope.railHasBackOf(context)) ...[
                      IconButton(
                        // Screen readers need a label for the icon-only
                        // control.
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        constraints:
                            const BoxConstraints(minWidth: 48, minHeight: 48),
                        icon: KubusIcon(KubusGlyph.back, color: colors.ink),
                        onPressed: widget.onClose ??
                            () => Navigator.of(context).maybePop(),
                      ),
                      // The portrait starts one control after the margin.
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: _buildHeaderTitle()),
                    ..._buildHeaderActions(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: column(
        SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              Expanded(
                child: Listener(
                  onPointerHover: _notePointer,
                  onPointerDown: _notePointer,
                  child: _buildMessagesList(sidePadding, wide: wide),
                ),
              ),
              _buildMessageInput(isEmbedded ? gutter : null, margin),
              if (_isUploading)
                InlineLoading(
                  height: 4,
                  borderRadius: BorderRadius.zero,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The signed-in account's id for a request, or empty when it has none.
  String _myAccountId(ProfileProvider profile) {
    final id = profile.ownAccountId ?? '';
    return WalletUtils.isAccountUuid(id) ? id : '';
  }

  /// The conversation as the list knows it now: a handed-over group has a new
  /// owner there.
  Conversation _knownConversation() {
    for (final known in _chatProvider.conversations) {
      if (known.id == widget.conversation.id) return known;
    }
    return widget.conversation;
  }

  /// The owner by account id; by address only where the server names no id.
  bool _ownsConversation(ProfileProvider profile) {
    final conversation = _knownConversation();
    return profile.isCurrentAccountActor(
      accountId: conversation.createdByUserId,
      wallet: conversation.createdBy,
    );
  }

  /// After leaving or deleting: a thread beside the list is taken away by the
  /// list itself.
  Future<void> _leaveThread(NavigatorState navigator) async {
    if (widget.presentation == ConversationPresentation.embedded) return;
    final close = widget.onClose;
    if (close != null) return close();
    await navigator.maybePop();
  }

  String _memberTitle(String wallet, bool isGroup, AppLocalizations l10n) {
    if (isGroup) return l10n.messagesFallbackGroupTitle;
    final name = (_headerDisplayNameCache[wallet] ?? '').trim();
    return name.isEmpty || _isAddressLike(name, wallet)
        ? l10n.collabUnknownSender
        : name;
  }

  /// A phone at large text: the head's picture gives way to the name.
  bool get _largeHead =>
      widget.presentation != ConversationPresentation.embedded &&
      MediaQuery.sizeOf(context).width < 600 &&
      MediaQuery.textScalerOf(context).scale(16) >= 24;

  Widget _buildHeaderTitle() {
    final l10n = AppLocalizations.of(context)!;
    final isGroup = _conversationScopeCurrent && widget.conversation.isGroup;
    final title = !_conversationScopeCurrent
        ? l10n.messagesFallbackConversationTitle
        : _conversationTitleOverride?.trim().isNotEmpty == true
            ? _conversationTitleOverride!.trim()
            : widget.conversation.title?.trim().isNotEmpty == true
                ? widget.conversation.title!.trim()
                : _conversationMembers.isNotEmpty
                    ? _memberTitle(_conversationMembers.first, isGroup, l10n)
                    : l10n.messagesFallbackConversationTitle;

    final counterpart = isGroup ? null : _counterpartWallet();
    // An address, whole or shortened, is never a name.
    final addressTitle = WalletUtils.isAddressText(title, <String>[
      if (counterpart != null) counterpart,
      ...widget.conversation.memberWallets,
    ]);
    final shownTitle = !addressTitle
        ? title
        : isGroup
            ? l10n.messagesFallbackGroupTitle
            : l10n.collabUnknownSender;
    final String? second;
    if (!_conversationScopeCurrent) {
      second = null;
    } else if (isGroup) {
      final recorded = widget.conversation.memberCount;
      final members = recorded > 0
          ? recorded
          : widget.conversation.memberWallets.isNotEmpty
              ? widget.conversation.memberWallets.length
              : _conversationMembers.length;
      second = members > 0 ? l10n.commonMembersCount(members) : null;
    } else {
      second = counterpart == null
          ? null
          : ProfileHandle.normalize(
              _chatProvider.getCachedUser(counterpart)?.username);
    }
    final type = KubusFamilyType.of(context);
    final avatarWallet = counterpart ?? (isGroup ? widget.conversation.id : '');

    final large = _largeHead;
    Widget name = Semantics(
      header: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(shownTitle,
              maxLines: second == null || large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: type.rowTitle),
          if (second != null)
            Text(second,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.small),
        ],
      ),
    );
    // Without the picture the name is the way to the profile.
    if (large && counterpart != null) {
      name = InkWell(
        key: const Key('thread_head_profile'),
        onTap: () => UserProfileNavigation.open(context, userId: counterpart),
        child: SizedBox(height: double.infinity, child: name),
      );
    }

    return Row(
      children: [
        if (!large) ...[
          KubusIdentityAvatar(
            key: const Key('thread_avatar'),
            wallet: avatarWallet,
            // The account's own portrait, also without a wallet.
            subjectId:
                isGroup ? null : widget.conversation.counterpartProfile?.userId,
            avatarUrl:
                _normalizeAvatar(_conversationAvatar) ?? _conversationAvatar,
            radius: 24,
            allowFabricatedFallback: true,
            showStatusIndicator: false,
            enableProfileNavigation: !isGroup,
          ),
          const SizedBox(width: KubusSpace.s13),
        ],
        Expanded(child: name),
      ],
    );
  }

  /// The other person of a direct conversation.
  String? _counterpartWallet() {
    final recorded = widget.conversation.counterpartProfile?.wallet ?? '';
    if (recorded.isNotEmpty) return recorded;
    final mine = Provider.of<ProfileProvider>(context, listen: false)
        .currentUser
        ?.walletAddress;
    for (final wallet in _conversationMembers) {
      if (!WalletUtils.equals(wallet, mine)) return wallet;
    }
    return null;
  }

  List<Widget> _buildHeaderActions() {
    if (!_conversationScopeCurrent) return const <Widget>[];
    final l10n = AppLocalizations.of(context)!;
    final scaffold = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    return [
      IconButton(
        tooltip: l10n.commonMore,
        icon: KubusIcon(KubusGlyph.more,
            color: KubusFamilyColors.of(context).ink),
        style: IconButton.styleFrom(shape: const RoundedRectangleBorder()),
        onPressed: () async {
          if (_managementActionInFlight) return;
          final openedScope = AccountCacheScope.capture();
          final openedConversationId = widget.conversation.id;
          final openedConversationEpoch = _conversationEpoch;
          final value = await showKubusSheet<String>(
            context: context,
            title: l10n.profileMoreOptionsTitle,
            tapBesideCloses: true,
            builder: (sheetContext) {
              Widget option(String value, String label,
                      {bool destructive = false}) =>
                  KubusOptionRow(
                    label: label,
                    destructive: destructive,
                    onTap: () => Navigator.of(sheetContext).pop(value),
                  );

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  option('members', l10n.commonMembers),
                  option('add_member', l10n.messagesMenuAddMember),
                  if (widget.conversation.isGroup) ...[
                    option('rename', l10n.messagesMenuRenameConversation),
                    option('change_group_avatar',
                        l10n.messagesMenuChangeGroupAvatar),
                    option('leave_group', l10n.messagesLeaveGroup,
                        destructive: true),
                  ] else
                    option('delete_conversation',
                        l10n.messagesMenuDeleteConversation,
                        destructive: true),
                ],
              );
            },
          );
          if (value == null ||
              !mounted ||
              !context.mounted ||
              !openedScope.isCurrent ||
              openedConversationEpoch != _conversationEpoch ||
              openedConversationId != widget.conversation.id) {
            return;
          }
          if (_managementActionInFlight) return;
          _managementActionInFlight = true;
          final conversationId = widget.conversation.id;
          final conversationEpoch = _conversationEpoch;
          final cacheScope = AccountCacheScope.capture();
          bool isCurrentAction() =>
              mounted &&
              cacheScope.isCurrent &&
              conversationEpoch == _conversationEpoch &&
              conversationId == widget.conversation.id;
          try {
            switch (value) {
              case 'members':
                try {
                  final dialogContext = context;
                  final profile = Provider.of<ProfileProvider>(dialogContext,
                      listen: false);
                  final isOwner = _ownsConversation(profile);
                  final conversation = _knownConversation();
                  final ownerId = (conversation.createdByUserId ?? '').trim();
                  final ownerWallet = conversation.createdBy ?? '';

                  // A list row seeds the cache without walletless members.
                  final members = await _chatProvider
                      .fetchMembers(conversationId, force: true);
                  if (!isCurrentAction()) {
                    return;
                  }
                  final wallets = members
                      .map((m) => (m['wallet_address'] as String?) ?? '')
                      .where((w) => w.isNotEmpty)
                      .toList();
                  List<User> users = [];
                  try {
                    users = await UserService.getUsersByWallets(wallets);
                    if (!isCurrentAction()) return;
                    for (final user in users) {
                      _upsertHeaderFetchedUser(user);
                    }
                    _chatProvider.mergeUserCache(users);
                  } catch (e) {
                    debugPrint(
                        'ConversationScreen: fetching users for members dialog failed: $e');
                  }
                  if (!isCurrentAction()) return;
                  final mappedMembers = members.map((m) {
                    final wallet = (m['wallet_address'] as String?) ??
                        (m['wallet'] as String?) ??
                        (m['walletAddress'] as String?) ??
                        (m['id'] as String?) ??
                        '';
                    final usernameFromPayload = (m['username'] as String?) ??
                        (m['userName'] as String?) ??
                        (m['handle'] as String?);
                    final displayNameFromPayload =
                        (m['displayName'] as String?) ??
                            (m['display_name'] as String?) ??
                            // The database folds the server's alias.
                            (m['displayname'] as String?) ??
                            (m['name'] as String?);
                    final avatarFromPayload = (m['avatar_url'] as String?) ??
                        (m['avatar'] as String?) ??
                        (m['profileImageUrl'] as String?);
                    User? matchedUser;
                    for (final candidate in users) {
                      if (candidate.id == wallet ||
                          candidate.username == wallet) {
                        matchedUser = candidate;
                        break;
                      }
                    }
                    final memberId =
                        (m['user_id'] ?? m['userId'])?.toString() ?? '';
                    return {
                      'user': matchedUser,
                      'owner': ownerId.isNotEmpty
                          ? memberId == ownerId
                          : ownerWallet.isNotEmpty && wallet == ownerWallet,
                      'wallet': wallet,
                      'userId': memberId,
                      'self': profile.isCurrentAccountActor(
                        accountId: memberId,
                        wallet: wallet,
                      ),
                      'username': usernameFromPayload,
                      'displayName': displayNameFromPayload,
                      'avatar': avatarFromPayload,
                    };
                  }).toList();
                  if (!isCurrentAction() || !dialogContext.mounted) return;
                  final selected =
                      await showKubusDialog<({String wallet, String userId})?>(
                    context: dialogContext,
                    builder: (_) => MembersDialog(
                      members: mappedMembers,
                      conversationId: conversationId,
                      isOwner: isOwner,
                    ),
                  );
                  if (!isCurrentAction()) {
                    return;
                  }
                  if (selected == null) return;
                  final ownerless = await _chatProvider.removeMember(
                      conversationId, selected.wallet,
                      userId: selected.userId);
                  if (!isCurrentAction()) {
                    return;
                  }
                  if (ownerless) {
                    scaffold.showKubusSnackBar(
                        SnackBar(content: Text(l10n.messagesGroupNoOwner)));
                  }
                  await _load();
                } on ChatMemberFailure catch (e) {
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(SnackBar(
                        content: Text(memberFailureText(l10n, e.code))));
                  }
                } catch (e) {
                  debugPrint('ConversationScreen: members dialog failed: $e');
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(
                      SnackBar(content: Text(l10n.commonActionFailedToast)),
                    );
                  }
                }
                break;
              case 'add_member':
                try {
                  final choice = await showKubusDialog<_AddMemberChoice?>(
                    context: context,
                    builder: (ctx) => _AddMemberDialog(),
                  );
                  debugPrint(
                      'ConversationScreen: add_member dialog returned: "${choice?.identifier}"');
                  if (!context.mounted || !isCurrentAction()) {
                    return;
                  }
                  if (choice == null) return;
                  final identifier = choice.identifier.trim();
                  if (identifier.isEmpty && choice.accountId == null) return;
                  final newConversation = await _chatProvider.addMember(
                      genericGroupTitle: l10n.messagesFallbackGroupTitle,
                      conversationId,
                      identifier,
                      memberUserId: choice.accountId);
                  if (!isCurrentAction()) {
                    return;
                  }
                  if (newConversation != null &&
                      newConversation.id != conversationId) {
                    scaffold.showKubusSnackBar(SnackBar(
                        content: Text(l10n.messagesCreatedNewGroupChatToast)));
                    if (!mounted) return;
                    final open = widget.onOpenConversation;
                    if (open != null) {
                      open(newConversation);
                      return;
                    }
                    await navigator.pushReplacement(
                      MaterialPageRoute(
                          builder: (_) => ConversationScreen(
                              conversation: newConversation)),
                    );
                    return;
                  }
                  await _load();
                } on ChatMemberFailure catch (e) {
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(SnackBar(
                        content: Text(e.code == null
                            ? l10n.commonActionFailedToast
                            : memberFailureText(l10n, e.code))));
                  }
                } catch (e) {
                  debugPrint(
                      'ConversationScreen: add member via menu failed: $e');
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(
                      SnackBar(content: Text(l10n.commonActionFailedToast)),
                    );
                  }
                }
                break;
              case 'rename':
                try {
                  final currentTitle = (_conversationTitleOverride ??
                          widget.conversation.title ??
                          '')
                      .trim();
                  final newTitle = await showKubusDialog<String?>(
                    context: context,
                    builder: (ctx) =>
                        _RenameConversationDialog(currentTitle: currentTitle),
                  );
                  if (!context.mounted || !isCurrentAction()) {
                    return;
                  }
                  if (newTitle == null) return;
                  final trimmed = newTitle.trim();
                  if (trimmed.isEmpty || trimmed == currentTitle) return;

                  await _chatProvider.renameConversation(
                      conversationId, trimmed);
                  if (!isCurrentAction()) {
                    return;
                  }

                  setState(() {
                    _conversationTitleOverride = trimmed;
                  });

                  await _load();
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint('ConversationScreen: rename failed: $e');
                  }
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(
                      SnackBar(content: Text(l10n.commonActionFailedToast)),
                    );
                  }
                }
                break;
              case 'change_group_avatar':
                try {
                  final result = await FilePicker.platform.pickFiles(
                    type: FileType.image,
                    withData: true,
                  );
                  if (result == null || result.files.isEmpty) break;
                  if (!isCurrentAction()) {
                    return;
                  }
                  final file = result.files.first;
                  if (file.bytes == null) break;

                  // Show loading indicator
                  if (!mounted) return;
                  scaffold.showKubusSnackBar(SnackBar(
                      content: Text(l10n.messagesUploadingAvatarToast)));

                  final uploadResult =
                      await _chatProvider.uploadConversationAvatar(
                    conversationId,
                    file.bytes!,
                    file.name,
                    'image/${file.extension ?? 'png'}',
                  );
                  if (!isCurrentAction()) {
                    return;
                  }
                  if (uploadResult['success'] != true) {
                    scaffold.showKubusSnackBar(
                      SnackBar(
                        content: Text(l10n.messagesUpdateAvatarFailedToast),
                      ),
                    );
                    break;
                  }

                  // Clear local avatar cache to force reload
                  _conversationAvatar = null;
                  await _load();

                  if (!isCurrentAction()) {
                    return;
                  }
                  scaffold.showKubusSnackBar(
                      SnackBar(content: Text(l10n.messagesAvatarUpdatedToast)));
                  setState(() {}); // Force rebuild with new avatar
                } catch (e) {
                  debugPrint(
                      'ConversationScreen: change group avatar failed: $e');
                  if (kDebugMode) {
                    debugPrint(
                        'ConversationScreen: change group avatar exception: $e');
                  }
                  if (!isCurrentAction()) {
                    return;
                  }
                  scaffold.showKubusSnackBar(
                    SnackBar(
                      content: Text(l10n.messagesUpdateAvatarFailedToast),
                    ),
                  );
                }
                break;
              case 'delete_conversation':
                try {
                  if (_deleteDialogOpenConversationIds
                          .contains(conversationId) ||
                      _deleteInFlightConversationIds.contains(conversationId)) {
                    break;
                  }

                  _deleteDialogOpenConversationIds.add(conversationId);
                  final confirmed = await showKubusDialog<bool>(
                    context: context,
                    builder: (dialogCtx) => KubusAlertDialog(
                      size: KubusDialogSize.compact,
                      title: Text(l10n.messagesDeleteConversationTitle),
                      content: Text(l10n.messagesDeleteConversationBody),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(false),
                          child: Text(l10n.commonCancel),
                        ),
                        FilledButton(
                          style: kubusDestructiveStyle(dialogCtx),
                          onPressed: () => Navigator.of(dialogCtx).pop(true),
                          child: Text(l10n.commonDelete),
                        ),
                      ],
                    ),
                  ).whenComplete(() {
                    _deleteDialogOpenConversationIds.remove(conversationId);
                  });
                  if (!isCurrentAction()) {
                    return;
                  }
                  if (confirmed != true) break;
                  if (_deleteInFlightConversationIds.contains(conversationId)) {
                    break;
                  }

                  _deleteInFlightConversationIds.add(conversationId);
                  await _chatProvider.deleteConversation(conversationId);
                  if (!cacheScope.isCurrent) {
                    return;
                  }
                  // Beside the list the thread is gone by now.
                  scaffold.showKubusSnackBar(SnackBar(
                      content:
                          Text(l10n.messagesDeleteConversationSuccessToast)));
                  if (!isCurrentAction()) {
                    return;
                  }
                  await _leaveThread(navigator);
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint(
                        'ConversationScreen: delete conversation failed: $e');
                  }
                  if (!isCurrentAction()) {
                    return;
                  }
                  scaffold.showKubusSnackBar(
                    SnackBar(
                      content: Text(l10n.messagesDeleteConversationFailedToast),
                    ),
                  );
                } finally {
                  _deleteInFlightConversationIds.remove(conversationId);
                }
                break;
              case 'leave_group':
                final owner =
                    Provider.of<ProfileProvider>(context, listen: false);
                final me = owner.currentUser;
                final confirmed = await showKubusDialog<bool>(
                  context: context,
                  builder: (dialogCtx) => KubusAlertDialog(
                    size: KubusDialogSize.compact,
                    title: Text(l10n.messagesLeaveGroup),
                    content: Text(l10n.messagesLeaveGroupConfirm),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(false),
                        child: Text(l10n.commonCancel),
                      ),
                      FilledButton(
                        style: kubusDestructiveStyle(dialogCtx),
                        onPressed: () => Navigator.of(dialogCtx).pop(true),
                        child: Text(l10n.messagesLeaveGroup),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !isCurrentAction()) break;
                try {
                  final ownerless = await _chatProvider.removeMember(
                    conversationId,
                    me?.walletAddress ?? '',
                    userId: _myAccountId(owner),
                    leaving: true,
                  );
                  if (ownerless) {
                    scaffold.showKubusSnackBar(
                        SnackBar(content: Text(l10n.messagesGroupNoOwner)));
                  }
                  if (!mounted) return;
                  await _leaveThread(navigator);
                } on ChatMemberFailure catch (e) {
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(SnackBar(
                        content: Text(memberFailureText(l10n, e.code))));
                  }
                } catch (e) {
                  debugPrint('ConversationScreen: leaving failed: $e');
                  if (isCurrentAction()) {
                    scaffold.showKubusSnackBar(SnackBar(
                        content: Text(l10n.messagesMemberActionUnavailable)));
                  }
                }
                break;
            }
          } finally {
            if (conversationEpoch == _conversationEpoch) {
              _managementActionInFlight = false;
            }
          }
        },
      ),
    ];
  }

  Widget _buildMessagesList(EdgeInsets side, {required bool wide}) {
    final profileProvider = context.read<ProfileProvider>();
    // Read directly from provider as single source of truth; never fall back to local _messages
    final sourceMessages = (_conversationScopeCurrent
            ? _chatProvider.messages[widget.conversation.id] ??
                const <ChatMessage>[]
            : const <ChatMessage>[])
        .where((message) => message.isRenderable)
        .toList();
    // Ensure chronological order (oldest -> newest)
    // Chronological list oldest -> newest
    final chrono = List<ChatMessage>.from(sourceMessages);
    chrono.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    // For display we want newest messages anchored at the bottom. Build a reversed
    // view list so index 0 corresponds to the newest visible message when the
    // ListView is reversed.
    final display = chrono.reversed.toList();

    if (!_threadSeeded &&
        _conversationScopeCurrent &&
        _chatProvider.messages[widget.conversation.id] != null) {
      _threadSeeded = true;
      _animatedMessageIds.addAll(display.map(_messageAnimationId));
      for (final message in display) {
        _seenReactions[message.id] = {
          for (final reaction in message.reactions) reaction.emoji,
        };
      }
    }

    if (display.isEmpty && _conversationScopeCurrent) return _emptyThread(side);

    final failure = _conversationScopeCurrent
        ? _chatProvider.threadFailure(widget.conversation.id)
        : null;

    if (_readingFrom == null &&
        !_headingToNewest &&
        _scrollController.hasClients &&
        _scrollController.position.pixels > 100) {
      _readingFrom = _newestShownAt;
    }
    _newestShownAt = display.isEmpty ? null : display.first.createdAt;
    final from = _readingFrom;
    final below = from == null
        ? 0
        : display.where((m) => m.createdAt.isAfter(from)).length;
    final above = display.sublist(below);

    final list = LayoutBuilder(
      builder: (context, constraints) {
        final bubbleWidth = ThreadMetrics.bubbleWidth(
            constraints.maxWidth - side.horizontal,
            wide: wide);
        final olderLine = _olderLine();
        // [run] ends the thread as far as its own rows know: what waits below
        // the reading place does not regroup what is above it.
        Widget row(List<ChatMessage> run, int index) {
          final message = run[index];
          final presentation = _resolveMessagePresentation(
              message, _chatProvider, profileProvider);
          // Newest first: index-1 is the newer neighbour, index+1 the older.
          final older = index == run.length - 1 ? null : run[index + 1];
          final newer = index == 0 ? null : run[index - 1];
          final dayStart = older == null ||
              !DateUtils.isSameDay(
                  older.createdAt.toLocal(), message.createdAt.toLocal());
          final groupEnd = newer == null ||
              !messagesShareGroup(message, newer) ||
              !DateUtils.isSameDay(
                  newer.createdAt.toLocal(), message.createdAt.toLocal());
          final groupStart = dayStart || !messagesShareGroup(older, message);
          // Receipts stay on the group end and on the last own message the
          // peer has read, so read state earlier in a run is not silently
          // dropped.
          final showReceipt =
              groupEnd || _isReadBoundary(run, index, presentation.isMine);
          final animationId = _messageAnimationId(message);
          final isNew = !_animatedMessageIds.contains(animationId);
          final visibilityKey =
              _messageKeys.putIfAbsent(animationId, () => GlobalKey());
          final built = _wrapWithAnimation(
            KeyedSubtree(
              key: presentation.rowKey,
              child: KeyedSubtree(
                key: visibilityKey,
                child: _buildMessageItem(message, presentation,
                    width: bubbleWidth,
                    groupStart: groupStart,
                    groupEnd: groupEnd,
                    showReceipt: showReceipt),
              ),
            ),
            shouldAnimateMessageEntrance(
              isNew: isNew,
              reduceMotion: messagingReduceMotion(context),
            ),
            messageId: animationId,
          );
          _animatedMessageIds.add(animationId);
          if (!dayStart) return built;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: KubusSpace.s8),
                child:
                    ThreadDayLabel(threadDayLabel(context, message.createdAt)),
              ),
              built,
            ],
          );
        }

        return NotificationListener<ScrollEndNotification>(
          onNotification: _onThreadScrollEnd,
          child: CustomScrollView(
            key: _threadViewportKey,
            controller: _scrollController,
            reverse: true,
            center: _threadCenterKey,
            slivers: [
              // Before the center: grows away from what is being read.
              SliverPadding(
                padding: side.copyWith(top: 0),
                sliver: SliverList.builder(
                  itemCount: below,
                  itemBuilder: (context, index) =>
                      row(display, below - 1 - index),
                ),
              ),
              SliverPadding(
                key: _threadCenterKey,
                padding: side.copyWith(top: KubusSpace.s13),
                sliver: SliverList.builder(
                  itemCount: above.length + (olderLine == null ? 0 : 1),
                  itemBuilder: (context, index) =>
                      index == above.length ? olderLine! : row(above, index),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (failure == null) return list;

    // The history is missing: said above what is there, until it is read.
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
            child: SingleChildScrollView(
              padding: side.copyWith(top: KubusSpace.s8),
              child: InboxNotice(
                offline: failure == ChatInboxFailure.offline,
                overRows: true,
                onRetry: _retryRead,
              ),
            ),
          ),
          Expanded(child: list),
        ],
      ),
    );
  }

  void _retryRead() {
    _chatProvider.forgetMemberReadFailure(widget.conversation.id);
    setState(() => _threadLoading = true);
    unawaited(_load());
  }

  /// Nothing to show: still loading, not read, or truly without a message.
  Widget _emptyThread(EdgeInsets side) {
    final failure = _chatProvider.threadFailure(widget.conversation.id);
    final Widget child;
    if (_threadLoading) {
      child = const InboxLoading();
    } else if (failure != null) {
      child = InboxNotice(
        offline: failure == ChatInboxFailure.offline,
        overRows: false,
        onRetry: _retryRead,
      );
    } else {
      child = SizedBox(
        width: double.infinity,
        child: Text(
          AppLocalizations.of(context)!.messagesWriteFirst,
          textAlign: TextAlign.center,
          style: KubusFamilyType.of(context).small,
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomLeft,
      child: SingleChildScrollView(
        padding: side.copyWith(bottom: KubusSpace.s8),
        child: child,
      ),
    );
  }

  /// True for an own message the peer has read while the next newer message
  /// is not read by the peer, i.e. the boundary of read state in the thread.
  /// [display] is newest-first.
  bool _isReadBoundary(List<ChatMessage> display, int index, bool isMine) {
    final message = display[index];
    final hasNewer = index > 0;
    final newer = hasNewer ? display[index - 1] : null;
    return isReadReceiptBoundary(
      isMine: isMine,
      readByPeer: _hasReceivedRead(
        message.readers,
        message.senderWallet,
        senderUserId: message.senderUserId,
      ),
      hasNewerMessage: hasNewer,
      newerReadByPeer: newer != null &&
          _hasReceivedRead(
            newer.readers,
            newer.senderWallet,
            senderUserId: newer.senderUserId,
          ),
    );
  }

  String _messageAnimationId(ChatMessage message) {
    final id = message.id.trim();
    if (id.isNotEmpty) return id;
    return conversationMessageRowKey(message).toString();
  }

  ResolvedMessagePresentation _resolveMessagePresentation(
    ChatMessage message,
    ChatProvider chatProvider,
    ProfileProvider profileProvider,
  ) {
    return resolveMessagePresentationForProfile(
      message: message,
      conversation: widget.conversation,
      chatProvider: chatProvider,
      profileProvider: profileProvider,
    );
  }

  String _resolveReplyParticipantLabel(MessageReply reply) {
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final replyMessage = ChatMessage(
      id: reply.messageId,
      conversationId: widget.conversation.id,
      senderWallet: reply.senderWallet,
      senderDisplayName: reply.senderDisplayName,
      message: reply.message ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    final presentation = _resolveMessagePresentation(
        replyMessage, _chatProvider, profileProvider);
    return _senderName(presentation);
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      // Debounce visible check
      _scrollDebounce?.cancel();
      _scrollDebounce =
          Timer(const Duration(milliseconds: 150), _checkVisibleMessages);
      _maybeLoadOlder();
    }
  }

  /// The list is reversed: its far end is the top. Appending there keeps the
  /// offset, so the reading place stays.
  void _maybeLoadOlder() {
    if (!mounted || !_conversationScopeCurrent) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.extentAfter > 300) return;
    final id = widget.conversation.id;
    if (!_chatProvider.hasOlderMessages(id) ||
        _chatProvider.isLoadingOlderMessages(id) ||
        _chatProvider.olderMessagesFailed(id)) {
      return;
    }
    unawaited(_chatProvider.loadOlderMessages(id));
  }

  /// The quiet line above the oldest message while an older page is on its way,
  /// or the way to ask for it again.
  Widget? _olderLine() {
    final id = widget.conversation.id;
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    if (_chatProvider.isLoadingOlderMessages(id)) {
      return Padding(
        key: const Key('thread_older_loading'),
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Text(l10n.messagesOlderLoading,
            textAlign: TextAlign.center, style: type.small),
      );
    }
    if (!_chatProvider.olderMessagesFailed(id)) return null;
    return TextButton(
      key: const Key('thread_older_retry'),
      style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
      onPressed: () => unawaited(_chatProvider.loadOlderMessages(id)),
      child: Text(l10n.messagesOlderRetry, textAlign: TextAlign.center),
    );
  }

  String _clockTime(DateTime at) => KubusDateFormat.clock(context, at);

  /// What the sender is called: a name from their profile or the message,
  /// never a piece of an address.
  String _senderName(ResolvedMessagePresentation presentation) =>
      _nameOf(presentation.senderWallet, presentation.senderNames);

  String _nameOf(String wallet, Iterable<String?> known) {
    final cached = wallet.isEmpty ? null : _chatProvider.getCachedUser(wallet);
    for (final candidate in <String?>[
      cached?.name,
      ...known,
    ]) {
      final name = (candidate ?? '').trim();
      if (name.isNotEmpty && !_isAddressLike(name, wallet)) return name;
    }
    final l10n = AppLocalizations.of(context)!;
    return widget.conversation.isGroup
        ? l10n.messagesMemberLabel
        : l10n.collabUnknownSender;
  }

  bool _isAddressLike(String name, String wallet) {
    const placeholders = <String>{
      'unknown',
      'unknown user',
      'unknown artist',
      'anonymous',
    };
    final lower = name.toLowerCase();
    if (placeholders.contains(lower) || lower.startsWith('user_')) return true;
    if (WalletUtils.looksLikeWallet(name)) return true;
    final head = lower.split(RegExp(r'\.\.\.|…')).first;
    final address = wallet.toLowerCase();
    return address.isNotEmpty && head.length >= 4 && address.startsWith(head);
  }

  Widget _buildMessageItem(
    ChatMessage message,
    ResolvedMessagePresentation presentation, {
    required double width,
    required bool groupStart,
    required bool groupEnd,
    required bool showReceipt,
  }) {
    // A send still on its way or failed is this account's own, also before
    // the server has named its sender.
    final unsent = _isUnsent(message);
    final isMe = presentation.isMine ||
        message.data?['sendStatus'] != null && message.id.startsWith('temp-');
    final displayName = _senderName(presentation);
    final type = KubusFamilyType.of(context);
    final attachment = message.data?['attachment'] as Map<String, dynamic>?;
    final hasAttachment = attachment != null &&
        ((attachment['url'] ?? attachment['remoteUrl'] ?? '')
            .toString()
            .isNotEmpty);
    final hasBubble = !hasAttachment ||
        message.message.trim().isNotEmpty ||
        message.replyTo != null;
    // My bubble is ink until an accent is chosen, then that accent's tint.
    // Words never take the accent: they stay ink or ground, whichever reads.
    final colors = KubusFamilyColors.of(context);
    final roles = KubusColorRoles.of(context);
    final accented = isMe && roles.chosenAccentSurface != null;
    final ownFill = !isMe
        ? null
        : accented
            ? conversationMessageBubbleColor(roles)
            : colors.ink;
    final foreground = isMe && !accented ? colors.ground : colors.ink;

    final bubble = !hasBubble
        ? null
        : ThreadBubble(
            key: Key('thread_bubble_${message.id}'),
            ownFill: ownFill,
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.replyTo != null)
                  _buildReplyQuote(message, foreground),
                if (!hasAttachment || message.message.trim().isNotEmpty)
                  _buildWords(message, type.body.copyWith(color: foreground)),
              ],
            ),
          );

    // Plain text bubbles carry one merged label for screen readers. Bubbles
    // with replies or attachments keep their own interactive children.
    final spokenAsOne =
        bubble != null && message.replyTo == null && !hasAttachment;
    final semanticBubble = spokenAsOne
        ? Semantics(
            container: true,
            excludeSemantics: true,
            label: [
              if (!isMe) displayName,
              message.message.trim(),
              _clockTime(message.createdAt),
            ].where((part) => part.isNotEmpty).join('. '),
            child: bubble,
          )
        : bubble;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: () => _showMessageOptions(message),
      onSecondaryTap: () => _showMessageOptions(message),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: groupEnd ? KubusSpace.s13 : KubusSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            // A group names who is speaking; a direct conversation does so
            // in its head.
            if (!isMe && groupStart && widget.conversation.isGroup)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s8),
                child: Row(
                  children: [
                    KubusIdentityAvatar(
                      key: Key('thread_sender_${message.id}'),
                      wallet: presentation.senderWallet,
                      subjectId: message.senderUserId,
                      avatarUrl:
                          _normalizeAvatar(presentation.senderAvatarUrl) ??
                              presentation.senderAvatarUrl,
                      radius: ThreadMetrics.target / 2,
                      allowFabricatedFallback: true,
                      showStatusIndicator: false,
                    ),
                    const SizedBox(width: KubusSpace.s8),
                    Flexible(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.smallStrong,
                      ),
                    ),
                  ],
                ),
              ),
            // The reactions and the time stand on the bubble's own edges,
            // however narrow it is.
            _hugged(
              hug: !hasAttachment,
              width: width,
              isMe: isMe,
              children: [
                KubusFocusRing(
                  borderRadius: BorderRadius.zero,
                  // Enter and the context-menu key do what a long press does.
                  child: Focus(
                    onKeyEvent: (node, event) {
                      final opens = event is KeyDownEvent &&
                          node.hasPrimaryFocus &&
                          (event.logicalKey == LogicalKeyboardKey.enter ||
                              event.logicalKey ==
                                  LogicalKeyboardKey.numpadEnter ||
                              event.logicalKey ==
                                  LogicalKeyboardKey.contextMenu);
                      if (!opens) return KeyEventResult.ignored;
                      _showMessageOptions(message);
                      return KeyEventResult.handled;
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: isMe
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (semanticBubble != null) semanticBubble,
                        if (hasAttachment) ...[
                          if (hasBubble) const SizedBox(height: KubusSpace.s8),
                          SizedBox(
                            width: width,
                            child: _buildAttachmentBubble(attachment),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (message.reactions.isNotEmpty) ...[
                  const SizedBox(height: KubusSpace.s8),
                  _sized(
                    hasAttachment ? width : null,
                    _buildMessageReactions(message, isMe),
                  ),
                ],
                if (!unsent && showReceipt) ...[
                  const SizedBox(height: KubusSpacing.xs + 1),
                  _sized(
                    hasAttachment ? width : null,
                    _buildMessageMeta(
                      message,
                      isMe,
                      showTime: groupEnd,
                      timeIncludedInBubble: spokenAsOne,
                    ),
                  ),
                ],
              ],
            ),
            if (unsent)
              TextButton(
                key: Key('thread_retry_${message.id}'),
                onPressed: _isSending ? null : () => unawaited(_retry(message)),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(),
                ),
                child: Text(AppLocalizations.of(context)!.messagesNotSentRetry,
                    style: type.link),
              )
          ],
        ),
      ),
    );
  }

  /// One message's bubble with what stands under it. A bubble with an
  /// attachment keeps the column's width; words alone take their own.
  Widget _hugged({
    required bool hug,
    required double width,
    required bool isMe,
    required List<Widget> children,
  }) {
    Widget column(CrossAxisAlignment alignment) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: alignment,
          children: children,
        );
    if (!hug) {
      return column(isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: IntrinsicWidth(child: column(CrossAxisAlignment.stretch)),
    );
  }

  Widget _sized(double? width, Widget child) =>
      width == null ? child : SizedBox(width: width, child: child);

  /// Selectable for a mouse; for touch a long press on the words opens the
  /// options instead. The right button opens them in both.
  Widget _buildWords(ChatMessage message, TextStyle style) {
    if (!_mouse) return KubusFamilyBrandText(message.message, style: style);
    var secondary = false;
    return Listener(
      onPointerDown: (event) =>
          secondary = event.buttons == kSecondaryMouseButton,
      onPointerUp: (_) {
        if (secondary) _showMessageOptions(message);
      },
      // The bubble is the tab stop, not the words in it.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        descendantsAreTraversable: false,
        child: SelectableText.rich(
          KubusFamilyBrandText.span(message.message, style: style),
          cursorWidth: 0,
          contextMenuBuilder: (_, __) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  /// Which pointer was last at the thread: a mouse or a finger.
  void _notePointer(PointerEvent event) {
    final mouse = event.kind == PointerDeviceKind.mouse;
    if (mouse != _mouse) setState(() => _mouse = mouse);
  }

  Widget _buildMessageMeta(ChatMessage message, bool isMe,
      {required bool showTime, required bool timeIncludedInBubble}) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isRead = _hasReceivedRead(
      message.readers,
      message.senderWallet,
      senderUserId: message.senderUserId,
    );

    return Row(
      key: Key('thread_meta_${message.id}'),
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (showTime)
          timeIncludedInBubble
              ? Semantics(
                  excludeSemantics: true,
                  child: Text(_clockTime(message.createdAt), style: type.small),
                )
              : Text(_clockTime(message.createdAt), style: type.small),
        if (isMe) ...[
          const SizedBox(width: KubusSpacing.xs),
          // Read and sent differ in shape, not in colour. A message still on
          // its way has no mark, only the room for it.
          // Only a local row: a server may hand the old state back.
          if (message.id.startsWith('temp-') &&
              message.data?['sendStatus'] == 'sending')
            Semantics(
              container: true,
              label: l10n.messageStateSending,
              child: const SizedBox(width: 14),
            )
          else
            Semantics(
              container: true,
              label:
                  isRead ? l10n.messagesReceiptRead : l10n.messagesReceiptSent,
              child: KubusStockIcon(
                isRead ? Icons.done_all : Icons.done,
                size: 14,
                color: colors.secondary,
              ),
            ),
          const SizedBox(width: KubusSpacing.xs),
          _buildReadersAvatars(
            message.readers,
            message.senderWallet,
            message.senderUserId,
          ),
        ],
      ],
    );
  }

  Widget _buildReplyQuote(ChatMessage message, Color color) {
    final l10n = AppLocalizations.of(context)!;
    final reply = message.replyTo!;
    return ThreadQuote(
      name: _resolveReplyParticipantLabel(reply),
      text: (reply.message ?? '').trim().isEmpty
          ? l10n.messagesFallbackConversationTitle
          : reply.message!,
      color: color,
    );
  }

  Widget _buildAttachmentBubble(Map<String, dynamic> attachment) {
    final l10n = AppLocalizations.of(context)!;
    final url = (attachment['url'] ?? attachment['remoteUrl'] ?? '').toString();
    final fileName = (attachment['filename'] ??
            attachment['name'] ??
            l10n.messagesAttachmentDefaultFilename)
        .toString();
    final kind = classifyMessageAttachment(attachment);
    final sizeLabel = attachment['size']?.toString();
    if (Uri.tryParse(url)?.path.startsWith('/api/messages/') == true) {
      return PrivateMessageAttachment(
        key: ValueKey('private:$url'),
        url: url,
        filename: fileName,
        mimeType: (attachment['mimeType'] ??
                attachment['contentType'] ??
                attachment['content_type'] ??
                'application/octet-stream')
            .toString()
            .trim()
            .toLowerCase(),
        kind: kind,
      );
    }

    final isImage = kind == MessageAttachmentKind.image;
    final isVideo = kind == MessageAttachmentKind.video;

    Future<void> open() async {
      try {
        final uri = Uri.parse(url);
        if (!await canLaunchUrl(uri) ||
            !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
              content: Text(l10n.messagesAttachmentUnavailable),
            ));
          }
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
            content: Text(l10n.messagesAttachmentUnavailable),
          ));
        }
      }
    }

    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(fileName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: type.smallStrong),
        if (sizeLabel != null) Text(sizeLabel, style: type.small),
        if (isVideo && !isImage)
          Text(l10n.messagesAttachmentVideoLabel, style: type.small),
      ],
    );
    Widget action(KubusGlyph glyph, String label) => TextButton.icon(
          onPressed: open,
          icon: KubusIcon(glyph, color: colors.ink),
          label: Text(label, style: type.control),
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
            foregroundColor: colors.ink,
            shape: const RoundedRectangleBorder(),
          ),
        );

    if (isImage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusTapArea(
            onTap: open,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 400),
              child: Image.network(
                url,
                key: ValueKey<String>(
                    'message-attachment:$url:${_attachmentImageRetryCounts[url] ?? 0}'),
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: 200,
                    color: colors.panel,
                    child: Center(
                      child: InlineLoading(
                          tileSize: 4,
                          progress: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                              : null),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 200,
                  width: double.infinity,
                  padding: const EdgeInsets.all(KubusSpace.s13),
                  color: colors.panel,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      KubusIcon(KubusGlyph.nopicture, color: colors.ink),
                      const SizedBox(height: KubusSpace.s8),
                      Text(l10n.messagesAttachmentFailedToLoadImage,
                          textAlign: TextAlign.center, style: type.small),
                      TextButton(
                        onPressed: () => setState(() {
                          _attachmentImageRetryCounts[url] =
                              (_attachmentImageRetryCounts[url] ?? 0) + 1;
                        }),
                        child: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: KubusSpace.s8),
          name,
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(KubusSpace.s13),
      decoration: BoxDecoration(
        border: Border.all(
          color: KubusColorRoles.of(context).rule,
          width: KubusSizes.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          name,
          const SizedBox(height: KubusSpace.s8),
          isVideo
              ? action(KubusGlyph.play, l10n.commonOpen)
              : action(KubusGlyph.external, l10n.commonOpen),
        ],
      ),
    );
  }

  /// [wideGutter] is the side margin of the pane beside the list, where the
  /// dock starts on the column's edge; null on a screen of its own, whose
  /// [margin] it keeps.
  Widget _buildMessageInput(double? wideGutter, double margin) {
    final l10n = AppLocalizations.of(context)!;
    final padding = wideGutter == null
        ? EdgeInsets.fromLTRB(
            margin - 13, KubusSpace.s8, margin, KubusSpace.s13)
        : EdgeInsets.fromLTRB(0, KubusSpace.s8, wideGutter, wideGutter);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildReplyPreview(wideGutter == null
            ? EdgeInsets.symmetric(horizontal: margin)
            : EdgeInsets.only(right: wideGutter)),
        MessagingComposer(
          controller: _controller,
          enabled: _conversationScopeCurrent,
          actionsEnabled: !_isSending && !_isUploading,
          onSend: () => _send(),
          onAttach: () => _attachAndSend(),
          hintText: l10n.messagesTypeMessageHint,
          shortHintText: l10n.messagesTypeMessageShort,
          sendTooltip: l10n.commonSend,
          attachTooltip: l10n.messagesAttachTooltip,
          padding: padding,
        ),
      ],
    );
  }

  void _checkVisibleMessages() {
    if (!mounted ||
        !_conversationScopeCurrent ||
        !_headerCacheScope.isCurrent ||
        !_chatProvider.isAppForeground) {
      return;
    }
    final route = ModalRoute.of(context);
    final viewportContext = _threadViewportKey.currentContext;
    final viewportObject = viewportContext?.findRenderObject();
    if (viewportObject is! RenderBox || !viewportObject.hasSize) return;

    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final myWallet = profile.currentUser?.walletAddress ?? '';
    final accountId = profile.ownAccountId ?? '';
    final conversationId = widget.conversation.id;
    final sourceMessages =
        _chatProvider.messages[conversationId] ?? const <ChatMessage>[];
    final viewportOffset = viewportObject.localToGlobal(Offset.zero);
    final viewportRect = Rect.fromLTWH(
      viewportOffset.dx,
      viewportOffset.dy,
      viewportObject.size.width,
      viewportObject.size.height,
    );
    final messageRects = <String, Rect>{};
    for (final message in sourceMessages) {
      final key = _messageKeys[_messageAnimationId(message)];
      if (key == null) continue;
      final ctx = key.currentContext;
      if (ctx == null) continue;
      final renderObject = ctx.findRenderObject();
      if (renderObject is! RenderBox) continue;
      // Guard against RenderBox not yet laid out (prevents "RenderBox was not
      // laid out" crash on web during rapid scroll/rebuild race conditions).
      if (!renderObject.hasSize) continue;
      final offset = renderObject.localToGlobal(Offset.zero);
      messageRects[message.id] = Rect.fromLTWH(
        offset.dx,
        offset.dy,
        renderObject.size.width,
        renderObject.size.height,
      );
    }

    final candidates = visibleReadReceiptCandidateIds(
      sourceMessages,
      messageRects: messageRects,
      viewportRect: viewportRect,
      conversationId: conversationId,
      activeConversationId: widget.conversation.id,
      routeIsVisible: route?.isCurrent == true,
      accountId: accountId,
      wallet: myWallet,
    );
    for (final messageId in candidates) {
      if (messageId.isEmpty) continue;
      if (_pendingReadMarks.contains(messageId)) continue;
      _pendingReadMarks.add(messageId);
      _chatProvider.markMessageReadLocal(conversationId, messageId);
      _queueMarkMessageRead(
        conversationId,
        messageId,
        conversationEpoch: _conversationEpoch,
        accountScope: _headerCacheScope,
      );
    }
  }

  void _queueMarkMessageRead(
    String conversationId,
    String messageId, {
    required int conversationEpoch,
    required AccountCacheScope accountScope,
  }) {
    if (_readQueue.any((item) =>
        item.conversationId == conversationId && item.messageId == messageId)) {
      return;
    }
    _readQueue.add(_QueuedReadMark(
      conversationId: conversationId,
      messageId: messageId,
      conversationEpoch: conversationEpoch,
      accountScope: accountScope,
    ));
    _scheduleNextReadMark();
  }

  void _scheduleNextReadMark() {
    if (_readQueueTimer != null || _readQueue.isEmpty) return;
    _readQueueTimer = Timer(Duration(milliseconds: _readQueueDelayMs), () {
      _readQueueTimer = null;
      unawaited(_sendNextReadMark());
    });
  }

  Future<void> _sendNextReadMark() async {
    if (_readQueue.isEmpty) return;
    final queued = _readQueue.removeAt(0);
    final isCurrent = mounted &&
        _conversationScopeCurrent &&
        queued.accountScope.isCurrent &&
        queued.conversationEpoch == _conversationEpoch &&
        queued.conversationId == widget.conversation.id;
    try {
      if (isCurrent) {
        await _chatProvider.markMessageRead(
          queued.conversationId,
          queued.messageId,
        );
      }
    } catch (e) {
      debugPrint(
        'ConversationScreen: markMessageRead failed for ${queued.messageId}: $e',
      );
    } finally {
      if (queued.conversationEpoch == _conversationEpoch) {
        _pendingReadMarks.remove(queued.messageId);
      }
      if (mounted) _scheduleNextReadMark();
    }
  }

  @override
  void dispose() {
    try {
      _chatProvider.removeListener(_onChatProviderUpdated);
    } catch (_) {
      // Listener removal is safe when ChatProvider has already been disposed.
    }
    _chatProvider.removeThreadView(_showsThread);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      _chatProvider.closeConversation(widget.conversation.id).catchError(
            (Object error) => debugPrint(
              'ConversationScreen.dispose: closeConversation failed: $error',
            ),
          ),
    );
    _scrollDebounce?.cancel();
    try {
      _scrollController.removeListener(_onScroll);
    } catch (_) {
      // Listener removal is safe when the scroll controller is already inactive.
    }
    _scrollController.dispose();
    _controller.dispose();
    _socketService.removeConnectListener(_onSocketConnected);
    _readQueueTimer?.cancel();
    _readQueue.clear();
    _pendingReadMarks.clear();
    super.dispose();
  }

  void _onChatProviderUpdated() {
    // Provider message list changed; trigger rebuild to use new data.
    _syncHeaderCacheScope();
    if (!_conversationScopeCurrent) {
      if (mounted) setState(() {});
      return;
    }
    if (_chatProvider.takeRemovalNotice(widget.conversation.id) && mounted) {
      _draftId = null;
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content:
              Text(AppLocalizations.of(context)!.messagesConversationRemoved)));
      // A sheet or dialog over the thread goes with it.
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        route.navigator?.popUntil((r) => r == route || r is PageRoute);
      }
      // A thread over the list goes; beside the list the list takes it away.
      if (widget.onClose == null &&
          widget.presentation == ConversationPresentation.fullscreen) {
        // A page over the thread stays; the thread leaves from under it.
        if (route != null && !route.isCurrent) {
          route.navigator?.removeRoute(route);
        } else {
          unawaited(Navigator.of(context).maybePop());
        }
      }
    }
    final messages = _chatProvider.messages[widget.conversation.id] ?? const [];
    _seedAndHydrateParticipants(messages);
    if (mounted) {
      setState(() {
        // No need to manually sync; rebuild will call _buildMessagesList()
        // which reads from provider directly.
      });
    }
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkVisibleMessages());
    _persistCacheSnapshots();
  }

  void _onSocketConnected() {
    // Resubscribe to conversation updates on socket reconnect
    final conversationId = widget.conversation.id;
    final conversationEpoch = _conversationEpoch;
    final accountScope = _headerCacheScope;
    Future(() async {
      if (!mounted ||
          !_conversationScopeCurrent ||
          !accountScope.isCurrent ||
          conversationEpoch != _conversationEpoch ||
          conversationId != widget.conversation.id) {
        return;
      }
      try {
        await _chatProvider.openConversation(conversationId);
        if (!mounted ||
            !accountScope.isCurrent ||
            conversationEpoch != _conversationEpoch ||
            conversationId != widget.conversation.id) {
          return;
        }
      } catch (e) {
        debugPrint(
            'ConversationScreen._onSocketConnected: openConversation failed: $e');
      }
    });
  }
}

/// What the add-member dialog returns: the typed or picked identifier, and for
/// a walletless suggestion the account id that names it.
class _AddMemberChoice {
  const _AddMemberChoice(this.identifier, {this.accountId});

  final String identifier;
  final String? accountId;
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog();

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final TextEditingController _controller = TextEditingController();
  final BackendApiService _api = BackendApiService();
  final List<Map<String, dynamic>> _suggestions = [];
  Timer? _debounce;
  int _searchCounter = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusAlertDialog(
      title: Text(l10n.messagesAddMemberDialogTitle),
      content: Builder(
        builder: (dialogCtx) {
          try {
            return SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _controller,
                    decoration: messageFieldDecoration(context)
                        .copyWith(labelText: l10n.messagesToHint),
                    onChanged: (value) {
                      _debounce?.cancel();
                      final currentValue = value;
                      _debounce =
                          Timer(const Duration(milliseconds: 300), () async {
                        if (!mounted) return;
                        final query = currentValue.trim();
                        if (query.isEmpty) {
                          if (_suggestions.isNotEmpty && mounted) {
                            setState(() {
                              _suggestions.clear();
                            });
                          }
                          return;
                        }

                        final int seq = ++_searchCounter;
                        try {
                          final resp = await _api.search(
                              query: query, type: 'profiles', limit: 8);
                          if (!mounted) return;
                          // discard if a newer search was issued
                          if (seq != _searchCounter) return;
                          final results = <Map<String, dynamic>>[];
                          if (resp['success'] == true) {
                            final data =
                                resp['results'] as Map<String, dynamic>?;
                            final profiles = data != null
                                ? (data['profiles'] as List<dynamic>? ?? [])
                                : (resp['data'] as List<dynamic>? ?? []);
                            for (final entry in profiles) {
                              if (entry is Map<String, dynamic>) {
                                results.add(entry);
                              }
                            }
                          }
                          if (!mounted) return;
                          // avoid applying stale results if the user continued typing
                          if (_controller.text.trim() != query) return;
                          setState(() {
                            _suggestions
                              ..clear()
                              ..addAll(results);
                          });
                        } catch (e) {
                          debugPrint('AddMemberDialog: search failed $e');
                        }
                      });
                    },
                  ),
                  if (_suggestions.isNotEmpty)
                    SizedBox(
                      height: 200,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _suggestions.length,
                        itemBuilder: (itemCtx, index) {
                          final suggestion = _suggestions[index];
                          final rawUsername =
                              suggestion['username']?.toString() ?? '';
                          final wallet =
                              suggestion['walletAddress']?.toString() ??
                                  suggestion['wallet_address']?.toString() ??
                                  '';
                          final displayName =
                              suggestion['displayName']?.toString() ??
                                  suggestion['display_name']?.toString();
                          final avatarCandidate =
                              suggestion['avatar'] ?? suggestion['avatar_url'];
                          final effectiveAvatar = avatarCandidate != null &&
                                  avatarCandidate.toString().isNotEmpty
                              ? avatarCandidate.toString()
                              : null;

                          final formatted = CreatorDisplayFormat.format(
                            fallbackLabel: l10n.commonUnknown,
                            displayName: displayName,
                            username: rawUsername,
                          );
                          final subtitle = formatted.secondary;

                          void selectSuggestion() {
                            final ret =
                                wallet.isNotEmpty ? wallet : rawUsername;
                            // A walletless suggestion is named by its account id.
                            final accountId = wallet.isEmpty
                                ? (suggestion['userId'] ??
                                        suggestion['user_id'])
                                    ?.toString()
                                    .trim()
                                : null;
                            if (kDebugMode) {
                              debugPrint(
                                  'AddMemberDialog: tapped suggestion -> username="$rawUsername" wallet="$wallet" returning="$ret"');
                            }
                            Navigator.of(dialogCtx).pop(_AddMemberChoice(
                              ret,
                              accountId: accountId,
                            ));
                          }

                          final type = KubusFamilyType.of(context);
                          final colors = KubusFamilyColors.of(context);
                          return KubusPressable(
                            label: [
                              formatted.primary,
                              if (subtitle != null) subtitle,
                            ].join(', '),
                            onPressed: selectSuggestion,
                            focusGap: 0,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: KubusSpace.s55,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: KubusSpace.s8,
                                ),
                                child: Row(
                                  children: [
                                    KubusIdentityAvatar(
                                      avatarUrl: effectiveAvatar,
                                      wallet: wallet.isNotEmpty
                                          ? wallet
                                          : rawUsername,
                                      subjectId:
                                          ProfileIdentityData.accountIdOf(
                                              suggestion),
                                      radius: KubusSpace.s21,
                                      allowFabricatedFallback: false,
                                      // The whole row chooses the person.
                                      enableProfileNavigation: false,
                                    ),
                                    const SizedBox(width: KubusSpace.s13),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          KubusFamilyBrandText(
                                            formatted.primary,
                                            style: type.rowTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (subtitle != null) ...[
                                            const SizedBox(
                                                height: KubusSpace.s8),
                                            Text(
                                              subtitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type.smallStrong.copyWith(
                                                color: colors.secondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          } catch (e, st) {
            debugPrint('AddMemberDialog build failed: $e\n$st');
            return SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.messagesAddMemberDialogLoadFailedTitle,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(l10n.messagesAddMemberDialogLoadFailedBody,
                      maxLines: 6, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                  ElevatedButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: Text(l10n.commonClose)),
                ],
              ),
            );
          }
        },
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel)),
        FilledButton(
          onPressed: () => Navigator.of(context)
              .pop(_AddMemberChoice(_controller.text.trim())),
          child: Text(l10n.commonAdd),
        ),
      ],
    );
  }
}

/// One plain sentence for a refused change of members or owner. No code is an
/// older server without the route.
String memberFailureText(AppLocalizations l10n, String? code) => switch (code) {
      'NOT_CONVERSATION_OWNER' => l10n.messagesOnlyOwner,
      'NOT_GROUP_CONVERSATION' => l10n.messagesNotGroup,
      'MEMBER_NOT_FOUND' => l10n.messagesMemberGone,
      'OWNER_MUST_TRANSFER' => l10n.messagesHandOverFirst,
      'GROUP_HAS_NO_OWNER' => l10n.messagesGroupNoOwner,
      'RECIPIENT_UNAVAILABLE' => l10n.messagingRecipientUnavailableToast,
      _ => l10n.messagesMemberActionUnavailable,
    };

class MembersDialog extends StatefulWidget {
  final List<Map<String, dynamic>> members;
  final String conversationId;
  final bool isOwner;

  const MembersDialog(
      {super.key,
      required this.members,
      required this.conversationId,
      this.isOwner = false});

  @override
  State<MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends State<MembersDialog> {
  bool _managementActionInFlight = false;

  /// Why the last action failed. A notice would lie behind the dialog.
  String? _failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusAlertDialog(
      title: Text(l10n.messagesConversationMembersTitle),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_failure case final failure?)
            Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s13),
              child: CreatorProblem(failure),
            ),
          Flexible(
              child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.members.length,
            itemBuilder: (ctx, index) {
              final member = widget.members[index];
              final user = member['user'] as User?;
              final wallet = (member['wallet'] as String?) ?? (user?.id ?? '');
              final userId = (member['userId'] as String?) ?? '';
              final named =
                  (member['displayName'] as String?) ?? user?.name ?? '';
              // Never an address for a name.
              final displayName = named.isEmpty || named == wallet
                  ? l10n.messagesMemberLabel
                  : named;
              final username =
                  (member['username'] as String?) ?? user?.username ?? '';
              final avatarUrl =
                  (member['avatar'] as String?) ?? user?.profileImageUrl;
              final effectiveAvatar =
                  (avatarUrl != null && avatarUrl.isNotEmpty)
                      ? avatarUrl
                      : null;
              final formatted = CreatorDisplayFormat.format(
                fallbackLabel: l10n.commonUnknown,
                displayName: displayName,
                username: username,
              );
              // An ordinary member needs no line that says so.
              final detail = <String>[
                if (formatted.secondary?.isNotEmpty == true)
                  formatted.secondary!,
                if (member['owner'] == true) l10n.commonOwner,
              ].join(' · ');

              return _MemberRow(
                avatar: KubusIdentityAvatar(
                    avatarUrl: effectiveAvatar,
                    wallet: wallet,
                    subjectId: userId,
                    allowFabricatedFallback: false),
                name: formatted.primary,
                detail: detail,
                menu: !widget.isOwner || member['self'] == true
                    ? null
                    : IconButton(
                        tooltip: l10n.commonMore,
                        icon: const KubusStockIcon(Icons.more_vert),
                        style: IconButton.styleFrom(
                          shape: const RoundedRectangleBorder(),
                        ),
                        onPressed: () async {
                          if (_managementActionInFlight) return;
                          _managementActionInFlight = true;
                          final notices = ScaffoldMessenger.of(context);
                          final dialog = ModalRoute.of(context);
                          final scope = AccountCacheScope.capture();
                          void say(String text) {
                            if (!scope.isCurrent) return;
                            if (mounted && (dialog?.isActive ?? true)) {
                              setState(() => _failure = text);
                            } else {
                              notices.showKubusSnackBar(
                                  SnackBar(content: Text(text)));
                            }
                          }

                          if (_failure != null) setState(() => _failure = null);
                          try {
                            final action = await showKubusSheet<String>(
                              context: context,
                              title: l10n.messagesMemberOptionsTitle,
                              tapBesideCloses: true,
                              builder: (c) => Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    l10n.messagesMemberOptionsBody(
                                        formatted.primary),
                                    style: KubusFamilyType.of(c).body,
                                  ),
                                  const SizedBox(height: KubusSpace.s13),
                                  KubusOptionRow(
                                    label: l10n.messagesTransferOwnershipAction,
                                    onTap: () =>
                                        Navigator.of(c).pop('transfer'),
                                  ),
                                  KubusOptionRow(
                                    label: l10n.messagesRemoveMemberAction,
                                    destructive: true,
                                    onTap: () => Navigator.of(c).pop('remove'),
                                  ),
                                ],
                              ),
                            );

                            if (!context.mounted || !scope.isCurrent) return;
                            if (action == null) return;
                            if (action == 'remove') {
                              // The caller removes, so it can say what happened.
                              Navigator.of(context)
                                  .pop((wallet: wallet, userId: userId));
                              return;
                            }
                            if (action == 'transfer') {
                              final confirmed = await showKubusDialog<bool>(
                                context: context,
                                builder: (c) => KubusAlertDialog(
                                  size: KubusDialogSize.compact,
                                  title:
                                      Text(l10n.messagesTransferOwnershipTitle),
                                  content: Text(
                                      l10n.messagesTransferOwnershipBody(
                                          formatted.primary)),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.of(c).pop(false),
                                        child: Text(l10n.commonCancel)),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(c).pop(true),
                                      child: Text(
                                          l10n.messagesTransferOwnershipAction),
                                    ),
                                  ],
                                ),
                              );
                              if (!context.mounted || !scope.isCurrent) return;
                              if (confirmed == true) {
                                try {
                                  final chatProvider =
                                      Provider.of<ChatProvider>(context,
                                          listen: false);
                                  final navigator = Navigator.of(context);
                                  final scaffold =
                                      ScaffoldMessenger.of(context);
                                  final cacheScope =
                                      AccountCacheScope.capture();
                                  final result =
                                      await chatProvider.transferOwnership(
                                    widget.conversationId,
                                    wallet,
                                    userId: userId,
                                  );
                                  if (!cacheScope.isCurrent) return;
                                  if (result['success'] != true) {
                                    say(l10n.messagesTransferFailedToast);
                                    return;
                                  }
                                  if (!context.mounted ||
                                      !(dialog?.isActive ?? true)) {
                                    return;
                                  }
                                  scaffold.showKubusSnackBar(SnackBar(
                                      content: Text(l10n
                                          .messagesOwnershipTransferredToast)));
                                  // Close members dialog to surface updated ownership state
                                  navigator.pop();
                                } on ChatMemberFailure catch (e) {
                                  say(memberFailureText(l10n, e.code));
                                } catch (e) {
                                  if (kDebugMode) {
                                    debugPrint(
                                        'MembersDialog: transfer ownership failed: $e');
                                  }
                                  say(l10n.messagesTransferFailedToast);
                                }
                              }
                            }
                          } catch (e) {
                            debugPrint('MembersDialog menu action failed: $e');
                            say(l10n.commonActionFailedToast);
                          } finally {
                            if (mounted) _managementActionInFlight = false;
                          }
                        },
                      ),
              );
            },
          )),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonClose)),
      ],
    );
  }
}

/// One member. The menu goes under the name when a word of it would not fit
/// beside the menu; a word is never cut.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.avatar,
    required this.name,
    required this.detail,
    required this.menu,
  });

  final Widget avatar;
  final String name;
  final String detail;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
      child: LayoutBuilder(builder: (context, constraints) {
        // Avatar 40, gap 13, menu 48.
        final beside = constraints.maxWidth -
            40 -
            KubusSpace.s13 -
            (menu == null ? 0 : 48);
        final under = math.max(kubusWidestWord(context, name, type.rowTitle),
                kubusWidestWord(context, detail, type.small)) >
            beside;
        final words = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KubusWholeWords(child: Text(name, style: type.rowTitle)),
            if (detail.isNotEmpty)
              KubusWholeWords(child: Text(detail, style: type.small)),
            // In the same column as the menus of the other rows.
            if (under && menu != null)
              Align(alignment: Alignment.centerRight, child: menu),
          ],
        );
        return Row(
          children: [
            SizedBox.square(dimension: 40, child: avatar),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: words),
            if (!under && menu != null) menu!,
          ],
        );
      }),
    );
  }
}

class _RenameConversationDialog extends StatefulWidget {
  final String currentTitle;

  const _RenameConversationDialog({required this.currentTitle});

  @override
  State<_RenameConversationDialog> createState() =>
      _RenameConversationDialogState();
}

class _RenameConversationDialogState extends State<_RenameConversationDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusAlertDialog(
      title: Text(l10n.messagesRenameConversationTitle),
      content: TextField(
        controller: _controller,
        decoration: messageFieldDecoration(context,
                hint: l10n.messagesRenameConversationHint)
            .copyWith(labelText: l10n.messagesRenameConversationFieldLabel),
        autofocus: true,
        onSubmitted: (value) {
          if (value.trim().isNotEmpty) {
            Navigator.of(context).pop(value.trim());
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isNotEmpty) {
              Navigator.of(context).pop(text);
            }
          },
          child: Text(l10n.commonRename),
        ),
      ],
    );
  }
}
