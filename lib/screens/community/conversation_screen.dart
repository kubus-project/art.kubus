import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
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
import '../../models/resolved_conversation_participant.dart';
import '../../models/user_profile.dart';
import 'messages_screen.dart';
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
import '../../utils/search_suggestions.dart';
import '../../utils/media_url_resolver.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import '../../widgets/common/kubus_screen_header.dart';
import '../../widgets/topbar_icon.dart';
import '../../providers/themeprovider.dart';

// Use AvatarWidget from widgets to render avatars safely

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
class ResolvedMessagePresentation {
  const ResolvedMessagePresentation({
    required this.rowKey,
    required this.senderIdentityKey,
    required this.senderLabel,
    this.senderAvatarUrl,
    required this.senderWallet,
    required this.isMine,
  });

  final Key rowKey;
  final String senderIdentityKey;
  final String senderLabel;
  final String? senderAvatarUrl;
  final String senderWallet;
  final bool isMine;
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
  // A walletless message has no wallet to compare, so it is own only when its
  // sender account is the signed-in account.
  final isMine = normalizedSender.isNotEmpty
      ? (normalizedSender == normalizedCurrentWallet ||
          normalizedSender == normalizedCurrentId)
      : message.isSentBy(accountId: currentUserId, wallet: currentUserWallet);

  return ResolvedMessagePresentation(
    rowKey: conversationMessageRowKey(message),
    senderIdentityKey: participant.identityKey,
    senderLabel: participant.stableDisplayLabel,
    senderAvatarUrl: participant.avatarUrl,
    senderWallet: participant.walletAddress ?? message.senderWallet,
    isMine: isMine,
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
    currentUserId: profile?.accountId,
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
  const ConversationScreen({
    super.key,
    required this.conversation,
    this.preloadedMembers,
    this.preloadedAvatars,
    this.preloadedDisplayNames,
    this.onClose,
    this.presentation = ConversationPresentation.fullscreen,
  });

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final _controller = TextEditingController();
  late ChatProvider _chatProvider;
  late CacheProvider _cacheProvider;
  final SocketService _socketService = SocketService();
  bool _isUploading = false;
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _messageKeys = {};
  // Header-only compatibility caches. Message sender rows must resolve identity
  // through ChatProvider's participant identity cache.
  AccountCacheScope _headerCacheScope = AccountCacheScope.capture();
  final Map<String, String?> _headerAvatarUrlCache = {};
  final Map<String, String?> _headerDisplayNameCache = {};
  Timer? _scrollDebounce;
  final Set<String> _pendingReadMarks = {};
  final Set<String> _animatedMessageIds =
      {}; // Track which messages have been animated
  Timer? _readQueueTimer;
  final List<String> _readQueue = [];
  // The account whose visible messages filled [_readQueue].
  AccountCacheScope _readQueueScope = AccountCacheScope.capture();
  final int _readQueueDelayMs = 150; // milliseconds between queued read sends
  String? _conversationAvatar;
  String? _conversationTitleOverride;
  List<String> _conversationMembers = [];
  String _lastParticipantHydrationSignature = '';
  String? _pendingParticipantHydrationSignature;
  final Set<String> _deleteDialogOpenConversationIds = <String>{};
  final Set<String> _deleteInFlightConversationIds = <String>{};
  String _normWallet(String? w) => WalletUtils.normalize(w);
  // Removed UserService cache listener usage; we now fetch user profiles directly.

  ChatMessage? _replyingTo;

  @override
  void initState() {
    super.initState();
    _chatProvider = Provider.of<ChatProvider>(context, listen: false);
    _cacheProvider = Provider.of<CacheProvider>(context, listen: false);
    // Defer initial load to a microtask to allow widget to fully initialize
    _chatProvider.addListener(_onChatProviderUpdated);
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
      } catch (_) {}
    }

    // Load messages and other conversation initialization off the main path
    _persistCacheSnapshots();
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

  @override
  void didUpdateWidget(covariant ConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id == widget.conversation.id) return;
    _lastParticipantHydrationSignature = '';
    _messageKeys.clear();
    final messages = _chatProvider.messages[widget.conversation.id] ?? const [];
    _seedAndHydrateParticipants(messages);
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
    } catch (_) {}
  }

  void _syncHeaderCacheScope() {
    if (_headerCacheScope.isCurrent) return;
    _headerCacheScope = AccountCacheScope.capture();
    _headerAvatarUrlCache.clear();
    _headerDisplayNameCache.clear();
    _conversationAvatar = null;
    _conversationMembers = [];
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
    final cacheScope = AccountCacheScope.capture();
    // Capture current wallet synchronously to avoid using BuildContext inside background async futures
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final myWallet = (profile.currentUser?.walletAddress ?? '');

    // Load messages and return quickly to render UI. Heavy follow-ups run in background.
    List<ChatMessage> list = [];
    try {
      list = await _chatProvider.loadMessages(widget.conversation.id);
    } catch (e) {
      debugPrint('ConversationScreen._load: loadMessages failed: $e');
      list = [];
    }
    if (!mounted || !cacheScope.isCurrent) return;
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
        'ConversationScreen._load: ${list.length} messages loaded for ${widget.conversation.id}');
    _persistCacheSnapshots(scope: cacheScope);

    // Open conversation subscription, mark read, and fetch members in background; don't block initial render.
    Future(() async {
      if (!mounted || !cacheScope.isCurrent) return;
      try {
        await _chatProvider.openConversation(widget.conversation.id);
      } catch (e) {
        debugPrint('ConversationScreen._load: openConversation failed: $e');
      }
      if (!mounted || !cacheScope.isCurrent) return;

      try {
        final mems = await _chatProvider.fetchMembers(widget.conversation.id);
        if (!mounted || !cacheScope.isCurrent) return;
        final wallets = (mems as List)
            .map((e) => (e['wallet_address'] as String?) ?? '')
            .where(
                (w) => w.isNotEmpty && _normWallet(w) != _normWallet(myWallet))
            .toList();

        // If backend returned no members, infer from messages in provider
        if (wallets.isEmpty) {
          final providerMessages =
              _chatProvider.messages[widget.conversation.id] ?? const [];
          for (final m in providerMessages) {
            try {
              final w = m.senderWallet;
              if (w.isNotEmpty && _normWallet(w) != _normWallet(myWallet)) {
                wallets.add(w);
                break;
              }
            } catch (_) {}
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
              if (!mounted || !cacheScope.isCurrent) return;
              try {
                EventBus().emitProfilesUpdated(users);
              } catch (_) {}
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
          } catch (_) {}
        }

        // Prefer conversation display avatar from model if present
        _conversationAvatar =
            _normalizeAvatar(widget.conversation.displayAvatar) ??
                widget.conversation.displayAvatar;
        if (_conversationAvatar == null || _conversationAvatar!.isEmpty) {
          if (!widget.conversation.isGroup && wallets.isNotEmpty) {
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

        if (mounted) {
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
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkVisibleMessages());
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
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context)!;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();

    final replyToId = _replyingTo?.id;
    setState(() => _replyingTo = null);

    await _chatProvider.sendMessage(widget.conversation.id, text,
        replyToId: replyToId);
    // Fire a lightweight local notification so background listeners stay aware
    try {
      PushNotificationService().showCommunityInteractionNotification(
        postId: widget.conversation.id,
        type: 'message',
        userName: l10n.commonYou,
        comment: text,
      );
    } catch (_) {}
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
                    final display = (r['displayName'] as String?) ??
                        (wallet.isNotEmpty ? wallet : userId);
                    String suffix = '';
                    final readAtStr =
                        r['read_at'] as String? ?? r['readAt'] as String?;
                    if (readAtStr != null && readAtStr.isNotEmpty) {
                      try {
                        final dt = DateTime.parse(readAtStr);
                        suffix = ' • ${_formatTimeAgo(dt)}';
                      } catch (_) {}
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
                      fontSize: KubusSizes.badgeCountFontSize,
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

  Color _readIndicatorColor(BuildContext context,
      {required bool isMine, required bool isRead}) {
    final accent =
        Provider.of<ThemeProvider>(context, listen: false).accentColor;
    return isRead ? accent : accent.withValues(alpha: 0.72);
  }

  Widget _wrapWithAnimation(Widget child, bool shouldAnimate,
      {required String messageId}) {
    if (!shouldAnimate) return child;

    try {
      return TweenAnimationBuilder<double>(
        key: ValueKey('anim_$messageId'),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        tween: Tween<double>(begin: 0.0, end: 1.0),
        builder: (context, value, animChild) {
          final slideOffset = (1 - value) * 12;
          final scale = 0.96 + (value * 0.04);
          return Opacity(
            opacity: value.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, slideOffset),
              child: Transform.scale(
                scale: scale,
                child: animChild ?? child,
              ),
            ),
          );
        },
        child: child,
      );
    } catch (e) {
      debugPrint('ConversationScreen._wrapWithAnimation error: $e');
      return child; // Fallback to non-animated widget
    }
  }

  Widget _buildAvatar(String? avatarUrl, String wallet,
      {double radius = 18, bool allowFabricatedFallback = false}) {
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
          isLoading: isLoading,
          allowFabricatedFallback: allowFabricatedFallback);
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

  Future<void> _attachAndSend() async {
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (result == null || result.files.isEmpty) return;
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
      final filename = file.name;
      final ext = file.extension?.toLowerCase() ?? '';
      String contentType = 'application/octet-stream';
      if (['png', 'jpg', 'jpeg', 'webp', 'gif'].contains(ext)) {
        contentType = 'image/${ext == 'jpg' ? 'jpeg' : ext}';
      }
      if (['mp4', 'mov', 'webm', 'avi'].contains(ext)) {
        contentType = 'video/$ext';
      }
      setState(() => _isUploading = true);
      await _chatProvider.uploadAttachment(
          widget.conversation.id, bytes, filename, contentType);
      // The socket should push the new message; we refresh local list just in case
      await _load();
    } catch (e) {
      debugPrint('Attachment upload error: $e');
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  Widget _buildReplyPreview() {
    if (_replyingTo == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final isMe =
        _resolveMessagePresentation(_replyingTo!, _chatProvider, profile)
            .isMine;
    final senderName = isMe
        ? l10n.commonYou
        : _resolveMessagePresentation(_replyingTo!, _chatProvider, profile)
            .senderLabel;

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
            top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Icon(Icons.reply,
              size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.messagesReplyingToLabel(senderName),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 12,
                  ),
                ),
                Text(
                  _replyingTo!.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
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
    final currentAccount =
        Provider.of<ProfileProvider>(context, listen: false).currentUser;
    final currentUserWallet = currentAccount?.walletAddress;
    final currentAccountId = currentAccount?.accountId;

    for (final r in message.reactions) {
      reactionCounts[r.emoji] = r.count;
      if (r.isReactedBy(
        accountId: currentAccountId,
        wallet: currentUserWallet,
      )) {
        myReactions.add(r.emoji);
      }
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
      children: reactionCounts.entries.map((entry) {
        final isSelected = myReactions.contains(entry.key);
        return GestureDetector(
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
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.sm,
              vertical: KubusSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(KubusRadius.md),
              border: Border.all(
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.transparent,
                width: 1,
              ),
            ),
            child: Text(
              '${entry.key} ${entry.value}',
              style: KubusTypography.inter(
                fontSize: KubusChromeMetrics.navMetaLabel,
                color: isSelected
                    ? Theme.of(context).colorScheme.onPrimaryContainer
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showMessageOptions(ChatMessage message) {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(KubusSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: const <String>[
                  '\u{1F44D}',
                  '\u2764\uFE0F',
                  '\u{1F602}',
                  '\u{1F62E}',
                  '\u{1F622}',
                  '\u{1F621}',
                ].map((emoji) {
                  return GestureDetector(
                    onTap: () async {
                      Navigator.pop(context);
                      try {
                        await _chatProvider.toggleReaction(
                            widget.conversation.id, message.id, emoji);
                      } catch (e) {
                        if (kDebugMode) {
                          debugPrint(
                              'ConversationScreen: reaction toggle failed: $e');
                        }
                      }
                    },
                    child: Text(emoji, style: const TextStyle(fontSize: 32)),
                  );
                }).toList(),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.reply),
              title: Text(l10n.commonReply),
              onTap: () {
                Navigator.pop(context);
                setState(() => _replyingTo = message);
                // Focus text field after a short delay to allow UI to update
                Future.delayed(const Duration(milliseconds: 100), () {
                  // We don't have a FocusNode attached to the TextField yet,
                  // but the user will likely tap it anyway.
                  // Ideally we should add a FocusNode to the TextField.
                });
              },
            ),
            // Add copy option
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(l10n.commonCopy),
              onTap: () async {
                Navigator.pop(context);
                try {
                  await Clipboard.setData(ClipboardData(text: message.message));
                  if (!mounted) return;
                  ScaffoldMessenger.of(this.context).showKubusSnackBar(
                    SnackBar(
                        content:
                            Text(l10n.messagesMessageCopiedToClipboardToast)),
                  );
                } catch (e) {
                  if (kDebugMode) {
                    debugPrint('ConversationScreen: copy failed: $e');
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final providerMessages =
        _chatProvider.messages[widget.conversation.id] ?? const [];
    if (providerMessages.isNotEmpty && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        try {
          final pos = _scrollController.position;
          if (pos.pixels <= 100) {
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
        } catch (_) {}
      });
    }

    final roles = KubusColorRoles.of(context);
    final isEmbedded = widget.presentation == ConversationPresentation.embedded;
    return Scaffold(
      backgroundColor: roles.ground,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: roles.ground,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(
          bottom: BorderSide(color: roles.rule, width: KubusSizes.hairline),
        ),
        leadingWidth: isEmbedded
            ? null
            : KubusHeaderMetrics.actionHitArea + KubusSpacing.md,
        // Embedded panes have no leading control, so the title sits on the
        // pane inset instead of the default leading-slot gap.
        titleSpacing: isEmbedded ? KubusSpacing.md : null,
        leading: isEmbedded
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: KubusSpacing.sm),
                child: TopBarIcon(
                  icon: Icon(
                    Icons.arrow_back,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: KubusHeaderMetrics.actionIcon,
                  ),
                  // Screen readers need a label for the icon-only control.
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed:
                      widget.onClose ?? () => Navigator.of(context).maybePop(),
                ),
              ),
        title: _buildHeaderTitle(),
        actions: _buildHeaderActions(),
      ),
      body: GlassSurface(
        borderRadius: BorderRadius.zero,
        showBorder: false,
        child: Center(
          // On wide layouts the thread keeps a readable column; on phones the
          // constraint is inert.
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: kMessagingColumnMaxWidth,
            ),
            child: Column(
              children: [
                Expanded(child: _buildMessagesList()),
                _buildMessageInput(),
                if (_isUploading)
                  InlineLoading(
                    height: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderTitle() {
    final l10n = AppLocalizations.of(context)!;
    final isGroup = widget.conversation.isGroup;
    final title = _conversationTitleOverride?.trim().isNotEmpty == true
        ? _conversationTitleOverride!.trim()
        : widget.conversation.title?.trim().isNotEmpty == true
            ? widget.conversation.title!.trim()
            : _conversationMembers.isNotEmpty
                ? _headerDisplayNameCache[_conversationMembers.first] ??
                    _conversationMembers.first
                : l10n.messagesFallbackConversationTitle;

    Widget avatar;
    if (isGroup) {
      if (_conversationAvatar != null && _conversationAvatar!.isNotEmpty) {
        avatar = _buildAvatar(
          _conversationAvatar,
          _conversationMembers.isNotEmpty
              ? _conversationMembers.first
              : widget.conversation.id,
          radius: 18,
        );
      } else if (_conversationMembers.length >= 2) {
        avatar = SizedBox(
          width: 42,
          height: 42,
          child: Stack(
            children: List.generate(math.min(3, _conversationMembers.length),
                (index) {
              final wallet = _conversationMembers[index];
              final offset = 12.0 * index;
              return Positioned(
                left: offset,
                top: index.isOdd ? 0 : 8,
                child: _buildAvatar(null, wallet, radius: 10),
              );
            }),
          ),
        );
      } else {
        avatar = KubusMonogramAvatar(
            radius: 18,
            child: Text(_headerInitials(),
                style: const TextStyle(fontWeight: FontWeight.w600)));
      }
    } else {
      if (_conversationAvatar != null && _conversationAvatar!.isNotEmpty) {
        avatar = _buildAvatar(
          _conversationAvatar,
          _conversationMembers.isNotEmpty
              ? _conversationMembers.first
              : widget.conversation.id,
          radius: 18,
        );
      } else {
        avatar = KubusMonogramAvatar(
            radius: 18,
            child: Text(_headerInitials(),
                style: const TextStyle(fontWeight: FontWeight.w600)));
      }
    }

    return Row(
      children: [
        avatar,
        const SizedBox(width: KubusSpacing.sm + KubusSpacing.xxs),
        Expanded(
          child: KubusHeaderText(
            title: title,
            kind: KubusHeaderKind.screen,
            compact: true,
            maxTitleLines: 1,
          ),
        ),
      ],
    );
  }

  String _headerInitials() {
    final l10n = AppLocalizations.of(context)!;
    final name = _conversationTitleOverride?.trim().isNotEmpty == true
        ? _conversationTitleOverride!.trim()
        : widget.conversation.title?.trim().isNotEmpty == true
            ? widget.conversation.title!.trim()
            : _conversationMembers.isNotEmpty
                ? _headerDisplayNameCache[_conversationMembers.first] ??
                    _conversationMembers.first
                : l10n.messagesFallbackConversationTitle;
    final parts =
        name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.map((p) => p[0]).take(2).join().toUpperCase();
    return initials.isNotEmpty
        ? initials
        : l10n.messagesFallbackConversationInitial;
  }

  List<Widget> _buildHeaderActions() {
    final l10n = AppLocalizations.of(context)!;
    final scaffold = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    return [
      PopupMenuButton<String>(
        onSelected: (value) async {
          switch (value) {
            case 'members':
              try {
                final dialogContext = context;
                final profile =
                    Provider.of<ProfileProvider>(dialogContext, listen: false);
                final isOwner = (widget.conversation.createdBy ?? '') ==
                    (profile.currentUser?.walletAddress ?? '');

                final members =
                    await _chatProvider.fetchMembers(widget.conversation.id);
                if (!mounted) return;
                final wallets = members
                    .map((m) => (m['wallet_address'] as String?) ?? '')
                    .where((w) => w.isNotEmpty)
                    .toList();
                List<User> users = [];
                try {
                  users = await UserService.getUsersByWallets(wallets);
                  for (final user in users) {
                    _upsertHeaderFetchedUser(user);
                  }
                  _chatProvider.mergeUserCache(users);
                } catch (e) {
                  debugPrint(
                      'ConversationScreen: fetching users for members dialog failed: $e');
                }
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
                  return {
                    'user': matchedUser,
                    'role': m['role'] as String? ?? '',
                    'wallet': wallet,
                    'username': usernameFromPayload,
                    'displayName': displayNameFromPayload,
                    'avatar': avatarFromPayload,
                  };
                }).toList();
                if (!mounted || !dialogContext.mounted) return;
                final selected = await showKubusDialog<String?>(
                  context: dialogContext,
                  builder: (_) => MembersDialog(
                    members: mappedMembers,
                    conversationId: widget.conversation.id,
                    isOwner: isOwner,
                  ),
                );
                if (!mounted) return;
                if (selected == null || selected.isEmpty) return;
                await _chatProvider.removeMember(
                    widget.conversation.id, selected);
                if (!mounted) return;
                await _load();
              } catch (e) {
                debugPrint('ConversationScreen: members dialog failed: $e');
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
                if (!context.mounted) return;
                if (choice == null) return;
                final identifier = choice.identifier.trim();
                if (identifier.isEmpty && choice.accountId == null) return;
                final newConversation = await _chatProvider.addMember(
                    widget.conversation.id, identifier,
                    memberUserId: choice.accountId);
                if (!mounted) return;
                if (newConversation != null &&
                    newConversation.id != widget.conversation.id) {
                  scaffold.showKubusSnackBar(SnackBar(
                      content: Text(l10n.messagesCreatedNewGroupChatToast)));
                  if (!mounted) return;
                  await navigator.pushReplacement(
                    MaterialPageRoute(
                        builder: (_) =>
                            ConversationScreen(conversation: newConversation)),
                  );
                  return;
                }
                await _load();
              } catch (e) {
                debugPrint(
                    'ConversationScreen: add member via menu failed: $e');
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
                if (!context.mounted) return;
                if (newTitle == null) return;
                final trimmed = newTitle.trim();
                if (trimmed.isEmpty || trimmed == currentTitle) return;

                await _chatProvider.renameConversation(
                    widget.conversation.id, trimmed);
                if (!mounted) return;

                setState(() {
                  _conversationTitleOverride = trimmed;
                });

                await _load();
              } catch (e) {
                if (kDebugMode) {
                  debugPrint('ConversationScreen: rename failed: $e');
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
                final file = result.files.first;
                if (file.bytes == null) break;

                // Show loading indicator
                if (!mounted) return;
                scaffold.showKubusSnackBar(
                    SnackBar(content: Text(l10n.messagesUploadingAvatarToast)));

                await _chatProvider.uploadConversationAvatar(
                  widget.conversation.id,
                  file.bytes!,
                  file.name,
                  'image/${file.extension ?? 'png'}',
                );

                // Refresh conversations and reload
                await _chatProvider.refreshConversations();
                if (!mounted) return;

                // Clear local avatar cache to force reload
                _conversationAvatar = null;
                await _load();

                if (!mounted) return;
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
                if (!mounted) return;
                scaffold.showKubusSnackBar(SnackBar(
                    content: Text(l10n.messagesUpdateAvatarFailedToast)));
              }
              break;
            case 'delete_conversation':
              try {
                final conversationId = widget.conversation.id;
                if (_deleteDialogOpenConversationIds.contains(conversationId) ||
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
                      TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(true),
                        child: Text(
                          l10n.commonDelete,
                          style: TextStyle(
                              color: Theme.of(dialogCtx).colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ).whenComplete(() {
                  _deleteDialogOpenConversationIds.remove(conversationId);
                });
                if (!mounted) return;
                if (confirmed != true) break;
                if (_deleteInFlightConversationIds.contains(conversationId)) {
                  break;
                }

                _deleteInFlightConversationIds.add(conversationId);
                await _chatProvider.deleteConversation(conversationId);
                if (!mounted) return;
                scaffold.showKubusSnackBar(SnackBar(
                    content:
                        Text(l10n.messagesDeleteConversationSuccessToast)));
                if (!mounted) return;
                await navigator.maybePop();
              } catch (e) {
                if (kDebugMode) {
                  debugPrint(
                      'ConversationScreen: delete conversation failed: $e');
                }
                if (!mounted) return;
                scaffold.showKubusSnackBar(SnackBar(
                    content: Text(l10n.messagesDeleteConversationFailedToast)));
              } finally {
                _deleteInFlightConversationIds.remove(widget.conversation.id);
              }
              break;
            case 'messages_overlay':
              if (!mounted) break;
              showGeneralDialog(
                context: context,
                barrierDismissible: true,
                barrierLabel: l10n.messagesTitle,
                barrierColor: Colors.black54,
                transitionDuration: const Duration(milliseconds: 300),
                pageBuilder: (ctx, a1, a2) => const MessagesScreen(),
                transitionBuilder: (ctx, anim1, anim2, child) {
                  final curved = Curves.easeOut.transform(anim1.value);
                  return Transform.translate(
                    offset: Offset(
                        0, (1 - curved) * MediaQuery.of(context).size.height),
                    child: Opacity(opacity: anim1.value, child: child),
                  );
                },
              );
              break;
          }
        },
        itemBuilder: (ctx) => [
          PopupMenuItem(value: 'members', child: Text(l10n.commonMembers)),
          PopupMenuItem(
              value: 'add_member', child: Text(l10n.messagesMenuAddMember)),
          PopupMenuItem(
              value: 'rename',
              child: Text(l10n.messagesMenuRenameConversation)),
          PopupMenuItem(
              value: 'change_group_avatar',
              child: Text(l10n.messagesMenuChangeGroupAvatar)),
          PopupMenuItem(
            value: 'delete_conversation',
            child: Row(
              children: [
                Icon(Icons.delete_outline,
                    color: Theme.of(ctx).colorScheme.error),
                const SizedBox(width: KubusSpacing.sm),
                Text(
                  l10n.messagesMenuDeleteConversation,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ],
            ),
          ),
        ],
        icon: Icon(
          Icons.more_vert,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ];
  }

  Widget _buildMessagesList() {
    context.select<ProfileProvider, UserProfile?>(
      (provider) => provider.currentUser,
    );
    final profileProvider = context.read<ProfileProvider>();
    context.select<ChatProvider, int>(
      (provider) => provider.participantIdentityRevision,
    );
    // Read directly from provider as single source of truth; never fall back to local _messages
    final sourceMessages = (_chatProvider.messages[widget.conversation.id] ??
            const <ChatMessage>[])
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

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(
        KubusSpacing.md,
        KubusSpacing.sm,
        KubusSpacing.md,
        KubusSpacing.md + KubusSpacing.xs,
      ),
      itemCount: display.length,
      itemBuilder: (context, index) {
        final message = display[index];
        final presentation = _resolveMessagePresentation(
            message, _chatProvider, profileProvider);
        // display is newest-first: index-1 is the newer neighbour, index+1 the older.
        final groupEnd =
            index == 0 || !messagesShareGroup(message, display[index - 1]);
        final groupStart = index == display.length - 1 ||
            !messagesShareGroup(display[index + 1], message);
        // Receipts stay on the group end and on the last own message the peer
        // has read, so read state earlier in a run is not silently dropped.
        final showReceipt =
            groupEnd || _isReadBoundary(display, index, presentation.isMine);
        final animationId = _messageAnimationId(message);
        final shouldAnimate = !_animatedMessageIds.contains(animationId);
        final visibilityKey =
            _messageKeys.putIfAbsent(animationId, () => GlobalKey());
        final built = _wrapWithAnimation(
          KeyedSubtree(
            key: presentation.rowKey,
            child: KeyedSubtree(
              key: visibilityKey,
              child: _buildMessageItem(message, presentation,
                  groupStart: groupStart,
                  groupEnd: groupEnd,
                  showReceipt: showReceipt),
            ),
          ),
          shouldAnimateMessageEntrance(
            isNew: shouldAnimate,
            reduceMotion: messagingReduceMotion(context),
          ),
          messageId: animationId,
        );
        if (shouldAnimate) {
          _animatedMessageIds.add(animationId);
        }
        return built;
      },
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

  String _resolveReplyParticipantLabel(
    MessageReply reply,
    String fallbackName,
  ) {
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
    final label = presentation.senderLabel.trim();
    return label.isNotEmpty ? label : fallbackName;
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      // Debounce visible check
      _scrollDebounce?.cancel();
      _scrollDebounce =
          Timer(const Duration(milliseconds: 150), _checkVisibleMessages);
    }
  }

  Widget _buildMessageItem(
    ChatMessage message,
    ResolvedMessagePresentation presentation, {
    required bool groupStart,
    required bool groupEnd,
    required bool showReceipt,
  }) {
    final isMe = presentation.isMine;
    // Avatar and sender name belong to the first message of a group; the
    // meta row (time, read state) belongs to the last one.
    final bool showAvatar = groupStart;

    final avatarUrl = presentation.senderAvatarUrl;
    final displayName = presentation.senderLabel;
    final participantWallet = presentation.senderWallet;

    final double avatarRadius = 16;
    final double bubbleMaxWidth = math.min(
      MediaQuery.of(context).size.width * 0.72,
      kMessageBubbleMaxWidth,
    );
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);

    // Own messages sit on a restrained active tint; others on the raised
    // surface. Both flat: the thread is private conversation, not cards.
    final bubbleColor = isMe
        ? Color.lerp(roles.surfaceRaised, roles.active, 0.12)!
        : roles.surfaceRaised;
    final accent = roles.active;

    final senderLabelColor = scheme.onSurface.withValues(alpha: 0.92);

    final reactionBar = message.reactions.isNotEmpty
        ? Positioned(
            bottom: -10,
            left: isMe ? null : 14,
            right: isMe ? 14 : null,
            child: _buildMessageReactions(message, isMe),
          )
        : null;

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          KubusSpacing.md + KubusSpacing.xs,
          KubusSpacing.md,
          KubusSpacing.md + KubusSpacing.xs,
          KubusSpacing.md + KubusSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: messageBubbleRadius(
            isMine: isMe,
            groupStart: groupStart,
            groupEnd: groupEnd,
          ),
          border: Border.all(
            color: isMe ? accent.withValues(alpha: 0.28) : roles.rule,
            width: KubusSizes.hairline,
          ),
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe && showAvatar)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpacing.xxs),
                child: SizedBox(
                  height: 15,
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTextStyles.navMetaLabel.copyWith(
                      fontWeight: FontWeight.w700,
                      color: senderLabelColor,
                    ),
                  ),
                ),
              ),
            _buildMessageContent(message, isMe),
            if (showReceipt) ...[
              const SizedBox(height: KubusSpacing.xs),
              _buildMessageMeta(message, isMe, showTime: groupEnd),
            ],
          ],
        ),
      ),
    );

    // Plain text bubbles carry one merged label for screen readers. Bubbles
    // with replies or attachments keep their own interactive children.
    final isPlainText =
        message.replyTo == null && message.data?['attachment'] == null;
    final semanticBubble = isPlainText
        ? Semantics(
            container: true,
            excludeSemantics: true,
            label: [
              if (!isMe) displayName,
              message.message.trim(),
              _formatTimeAgo(message.createdAt),
            ].where((part) => part.isNotEmpty).join('. '),
            child: bubble,
          )
        : bubble;

    return GestureDetector(
      onLongPress: () => _showMessageOptions(message),
      child: Padding(
        padding: EdgeInsets.only(
          top:
              groupStart ? KubusSpacing.sm + KubusSpacing.xs : KubusSpacing.xxs,
          bottom: (groupEnd
                  ? KubusSpacing.sm + KubusSpacing.xs
                  : KubusSpacing.xxs) +
              (message.reactions.isNotEmpty ? KubusSpacing.sm : 0),
          left: KubusSpacing.sm,
          right: KubusSpacing.sm,
        ),
        child: Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isMe) ...[
                    SizedBox(
                      width: avatarRadius * 2,
                      height: avatarRadius * 2,
                      child: showAvatar
                          ? _buildAvatar(avatarUrl, participantWallet,
                              radius: avatarRadius)
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(width: KubusSpacing.sm),
                  ],
                  semanticBubble,
                ],
              ),
              if (reactionBar != null) reactionBar,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageMeta(ChatMessage message, bool isMe,
      {required bool showTime}) {
    final accent =
        Provider.of<ThemeProvider>(context, listen: false).accentColor;
    final isRead = _hasReceivedRead(
      message.readers,
      message.senderWallet,
      senderUserId: message.senderUserId,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTime)
          Text(
            _formatTimeAgo(message.createdAt),
            style: KubusTextStyles.navMetaLabel.copyWith(
              fontSize: 10,
              color: accent.withValues(alpha: 0.88),
              fontWeight: FontWeight.w600,
            ),
          ),
        if (isMe) ...[
          const SizedBox(width: 4),
          Icon(
            isRead ? Icons.done_all : Icons.done,
            size: 14,
            color: _readIndicatorColor(context, isMine: true, isRead: isRead),
          ),
          const SizedBox(width: 4),
          _buildReadersAvatars(
            message.readers,
            message.senderWallet,
            message.senderUserId,
          ),
        ],
      ],
    );
  }

  Widget _buildReplyOverlay(ChatMessage message, bool isMe) {
    final l10n = AppLocalizations.of(context)!;
    final reply = message.replyTo!;
    final scheme = Theme.of(context).colorScheme;
    final accent =
        Provider.of<ThemeProvider>(context, listen: false).accentColor;

    final fallbackName = reply.senderDisplayName ?? reply.messageId;
    final nameSource = _resolveReplyParticipantLabel(reply, fallbackName);

    final resolvedName = nameSource.trim();
    final localizedName =
        resolvedName.isNotEmpty ? resolvedName : l10n.commonUser;

    final overlayBase = isMe
        ? accent.withValues(alpha: 0.12)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.82);

    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: overlayBase,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: accent, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.reply, size: 14, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  localizedName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            (reply.message ?? '').trim().isEmpty
                ? l10n.messagesFallbackConversationTitle
                : reply.message!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageContent(ChatMessage message, bool isMe) {
    final scheme = Theme.of(context).colorScheme;
    final textColor = scheme.onSurface;
    final attachment = message.data?['attachment'] as Map<String, dynamic>?;
    final hasAttachment = attachment != null &&
        ((attachment['url'] ?? attachment['remoteUrl'] ?? '')
            .toString()
            .isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.replyTo != null) _buildReplyOverlay(message, isMe),
        if (attachment != null && hasAttachment)
          _buildAttachmentBubble(attachment, isMe),
        if (!hasAttachment || message.message.trim().isNotEmpty)
          SelectableText(
            message.message,
            style: TextStyle(
              color: textColor,
              fontSize: 14,
              height: 1.42,
              letterSpacing: 0.1,
            ),
            showCursor: true,
            cursorWidth: 2,
            cursorColor: Theme.of(context).colorScheme.primary,
          ),
      ],
    );
  }

  Widget _buildAttachmentBubble(Map<String, dynamic> attachment, bool isMe) {
    final l10n = AppLocalizations.of(context)!;
    final url = (attachment['url'] ?? attachment['remoteUrl'] ?? '').toString();
    final fileName = (attachment['filename'] ??
            attachment['name'] ??
            l10n.messagesAttachmentDefaultFilename)
        .toString();
    final contentType =
        (attachment['contentType'] ?? attachment['content_type'] ?? '')
            .toString()
            .toLowerCase();
    final sizeLabel = attachment['size']?.toString();
    if (Uri.tryParse(url)?.path.startsWith('/api/messages/') == true) {
      return PrivateMessageAttachment(
        key: ValueKey('private:$url'),
        url: url,
        filename: fileName,
        mimeType: (attachment['mimeType'] ??
                attachment['contentType'] ??
                'application/octet-stream')
            .toString(),
      );
    }

    final isImage = contentType.startsWith('image/') ||
        url.endsWith('.png') ||
        url.endsWith('.jpg') ||
        url.endsWith('.jpeg') ||
        url.endsWith('.webp') ||
        url.endsWith('.gif');
    final isVideo = contentType.startsWith('video/') ||
        url.endsWith('.mp4') ||
        url.endsWith('.mov') ||
        url.endsWith('.webm') ||
        url.endsWith('.avi');

    if (isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(KubusRadius.md),
        child: GestureDetector(
          onTap: () async {
            try {
              final uri = Uri.parse(url);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            } catch (e) {
              debugPrint('Failed to open image: $e');
            }
          },
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300, maxHeight: 400),
            child: Stack(
              children: [
                Image.network(
                  url,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      height: 200,
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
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
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      height: 200,
                      padding: const EdgeInsets.all(KubusSpacing.md),
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.broken_image,
                              size: 48,
                              color: Theme.of(context).colorScheme.error),
                          const SizedBox(height: KubusSpacing.sm),
                          Text(l10n.messagesAttachmentFailedToLoadImage,
                              style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onErrorContainer)),
                          Text(fileName,
                              style: TextStyle(
                                  fontSize: KubusChromeMetrics.navMetaLabel,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onErrorContainer)),
                        ],
                      ),
                    );
                  },
                ),
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpacing.sm,
                      vertical: KubusSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(KubusRadius.md),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.download, size: 16, color: Colors.white),
                        const SizedBox(width: KubusSpacing.xs),
                        Text(fileName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: KubusChromeMetrics.navMetaLabel)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (isVideo) {
      return Container(
        padding: const EdgeInsets.all(KubusSpacing.md),
        decoration: BoxDecoration(
          color: isMe
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(KubusRadius.md),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.play_circle_outline,
                    size: 48, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      if (sizeLabel != null)
                        Text(
                          sizeLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      Text(
                        l10n.messagesAttachmentVideoLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  try {
                    final uri = Uri.parse(url);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                    }
                  } catch (e) {
                    debugPrint('Failed to open video: $e');
                  }
                },
                icon: const Icon(Icons.play_arrow, size: 20),
                label: Text(l10n.messagesAttachmentPlayVideoButton),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Generic file attachment
    return Container(
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: isMe
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.attach_file,
                  size: 32, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: KubusSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    if (sizeLabel != null)
                      Text(
                        sizeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                try {
                  final uri = Uri.parse(url);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                } catch (e) {
                  debugPrint('Failed to open file: $e');
                }
              },
              icon: const Icon(Icons.download, size: 20),
              label: Text(l10n.messagesAttachmentDownloadButton),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      children: [
        _buildReplyPreview(),
        MessagingComposer(
          controller: _controller,
          onSend: () => _send(),
          onAttach: () => _attachAndSend(),
          hintText: l10n.messagesTypeMessageHint,
          sendTooltip: l10n.commonSend,
          attachTooltip: l10n.messagesAttachTooltip,
        ),
      ],
    );
  }

  void _checkVisibleMessages() {
    if (!mounted) return;
    // Before anything is compared with the pending marks: those of an earlier
    // account must not hide a message this account sees for the first time.
    if (!_readQueueScope.isCurrent) {
      _dropReadQueue();
      _readQueueScope = AccountCacheScope.capture();
    }
    final profile = Provider.of<ProfileProvider>(context, listen: false);
    final myWallet = profile.currentUser?.walletAddress ?? '';
    final accountId = profile.currentUser?.accountId ?? '';

    final availableHeight = MediaQuery.of(context).size.height -
        (kToolbarHeight + MediaQuery.of(context).padding.top);

    final sourceMessages =
        _chatProvider.messages[widget.conversation.id] ?? const <ChatMessage>[];
    final visibleMessages = <ChatMessage>[];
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
      final position = renderObject.localToGlobal(Offset.zero).dy;
      final height = renderObject.size.height;
      final visible = (position + height) > 0 && position < availableHeight;
      if (!visible) continue;
      visibleMessages.add(message);
    }

    final candidates = readReceiptCandidateIds(
      visibleMessages,
      accountId: accountId,
      wallet: myWallet,
    );
    for (final messageId in candidates) {
      if (_pendingReadMarks.contains(messageId)) continue;
      _pendingReadMarks.add(messageId);
      _chatProvider.markMessageReadLocal(widget.conversation.id, messageId);
      _queueMarkMessageRead(messageId);
    }
  }

  /// Forgets waiting read marks: they belong to the account that saw the
  /// messages and are never sent with the next account's credential.
  void _dropReadQueue() {
    _readQueueTimer?.cancel();
    _readQueueTimer = null;
    _readQueue.clear();
    _pendingReadMarks.clear();
  }

  void _queueMarkMessageRead(String messageId) {
    if (_readQueue.contains(messageId)) return;
    _readQueue.add(messageId);
    _readQueueTimer ??=
        Timer.periodic(Duration(milliseconds: _readQueueDelayMs), (_) async {
      if (!mounted || !_readQueueScope.isCurrent) {
        _dropReadQueue();
        return;
      }
      if (_readQueue.isEmpty) {
        _readQueueTimer?.cancel();
        _readQueueTimer = null;
        return;
      }
      final id = _readQueue.removeAt(0);
      try {
        await _chatProvider.markMessageRead(widget.conversation.id, id);
      } catch (e) {
        debugPrint('ConversationScreen: markMessageRead failed for $id: $e');
      } finally {
        _pendingReadMarks.remove(id);
      }
    });
  }

  @override
  void dispose() {
    try {
      _chatProvider.removeListener(_onChatProviderUpdated);
    } catch (_) {}
    try {
      _chatProvider.closeConversation(widget.conversation.id);
    } catch (_) {}
    _scrollDebounce?.cancel();
    try {
      _scrollController.removeListener(_onScroll);
    } catch (_) {}
    _scrollController.dispose();
    _controller.dispose();
    _socketService.removeConnectListener(_onSocketConnected);
    _readQueueTimer?.cancel();
    super.dispose();
  }

  void _onChatProviderUpdated() {
    // Provider message list changed; trigger rebuild to use new data.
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
    Future(() async {
      if (!mounted) return;
      try {
        await _chatProvider.openConversation(widget.conversation.id);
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
                    decoration: InputDecoration(
                        labelText: l10n.messagesAddMemberIdentifierLabel),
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
                            wallet: wallet,
                          );
                          final subtitle = formatted.secondary ??
                              (wallet.isNotEmpty ? maskWallet(wallet) : null);

                          return ListTile(
                            leading: KubusIdentityAvatar(
                              avatarUrl: effectiveAvatar,
                              wallet: wallet.isNotEmpty ? wallet : rawUsername,
                              allowFabricatedFallback: false,
                            ),
                            title: Text(formatted.primary),
                            subtitle: subtitle == null
                                ? null
                                : Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            onTap: () {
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
                            },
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
        TextButton(
            onPressed: () => Navigator.of(context)
                .pop(_AddMemberChoice(_controller.text.trim())),
            child: Text(l10n.commonAdd)),
      ],
    );
  }
}

class MembersDialog extends StatelessWidget {
  final List<Map<String, dynamic>> members;
  final String conversationId;
  final bool isOwner;

  const MembersDialog(
      {super.key,
      required this.members,
      required this.conversationId,
      this.isOwner = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusAlertDialog(
      title: Text(l10n.messagesConversationMembersTitle),
      content: SizedBox(
        width: 360,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: members.length,
          itemBuilder: (ctx, index) {
            final member = members[index];
            final user = member['user'] as User?;
            final role = member['role'] as String? ?? '';
            final wallet = (member['wallet'] as String?) ?? (user?.id ?? '');
            final displayName =
                (member['displayName'] as String?) ?? user?.name ?? wallet;
            final username =
                (member['username'] as String?) ?? user?.username ?? '';
            final avatarUrl =
                (member['avatar'] as String?) ?? user?.profileImageUrl;
            final effectiveAvatar =
                (avatarUrl != null && avatarUrl.isNotEmpty) ? avatarUrl : null;
            final formatted = CreatorDisplayFormat.format(
              fallbackLabel: l10n.commonUnknown,
              displayName: displayName,
              username: username,
              wallet: wallet,
            );
            final secondary = formatted.secondary;

            return ListTile(
              leading: KubusIdentityAvatar(
                  avatarUrl: effectiveAvatar,
                  wallet: wallet,
                  allowFabricatedFallback: false),
              title: Text(formatted.primary),
              subtitle: Text(
                secondary?.isNotEmpty == true
                    ? secondary!
                    : (role.isNotEmpty ? role : l10n.messagesMemberLabel),
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (choice) async {
                  try {
                    switch (choice) {
                      case 'manage':
                        // Open a small dialog with explicit actions
                        final action = await showKubusDialog<String?>(
                          context: context,
                          builder: (c) => KubusAlertDialog(
                            title: Text(l10n.messagesMemberOptionsTitle),
                            content: Text(
                                l10n.messagesMemberOptionsBody(displayName)),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.of(c).pop('transfer'),
                                  child: Text(
                                      l10n.messagesTransferOwnershipAction)),
                              TextButton(
                                  onPressed: () =>
                                      Navigator.of(c).pop('remove'),
                                  child: Text(l10n.messagesRemoveMemberAction)),
                              TextButton(
                                  onPressed: () => Navigator.of(c).pop(),
                                  child: Text(l10n.commonCancel)),
                            ],
                          ),
                        );

                        if (!context.mounted) return;
                        if (action == null) return;
                        if (action == 'remove') {
                          // Return wallet to caller so it can perform removal
                          Navigator.of(context).pop(wallet);
                          return;
                        }
                        if (action == 'transfer') {
                          // Confirm transfer
                          final confirmed = await showKubusDialog<bool>(
                            context: context,
                            builder: (c) => KubusAlertDialog(
                              size: KubusDialogSize.compact,
                              title: Text(l10n.messagesTransferOwnershipTitle),
                              content: Text(l10n.messagesTransferOwnershipBody(
                                  displayName, wallet)),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.of(c).pop(false),
                                    child: Text(l10n.commonCancel)),
                                TextButton(
                                    onPressed: () => Navigator.of(c).pop(true),
                                    child: Text(
                                        l10n.messagesTransferOwnershipAction)),
                              ],
                            ),
                          );
                          if (!context.mounted) return;
                          if (confirmed == true) {
                            try {
                              final chatProvider = Provider.of<ChatProvider>(
                                  context,
                                  listen: false);
                              final navigator = Navigator.of(context);
                              final scaffold = ScaffoldMessenger.of(context);
                              await chatProvider.transferOwnership(
                                  conversationId, wallet);
                              if (!context.mounted) return;
                              scaffold.showKubusSnackBar(SnackBar(
                                  content: Text(
                                      l10n.messagesOwnershipTransferredToast)));
                              // Close members dialog to surface updated ownership state
                              navigator.pop();
                            } catch (e) {
                              if (kDebugMode) {
                                debugPrint(
                                    'MembersDialog: transfer ownership failed: $e');
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showKubusSnackBar(
                                  SnackBar(
                                      content: Text(
                                          l10n.messagesTransferFailedToast)),
                                );
                              }
                            }
                          }
                        }
                        break;
                    }
                  } catch (e) {
                    debugPrint('MembersDialog menu action failed: $e');
                  }
                },
                itemBuilder: (menuCtx) => [
                  PopupMenuItem(
                      value: 'manage',
                      child: Text(l10n.messagesManageMemberAction)),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonClose)),
      ],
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
        decoration: InputDecoration(
          hintText: l10n.messagesRenameConversationHint,
          labelText: l10n.messagesRenameConversationFieldLabel,
        ),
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
        TextButton(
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
