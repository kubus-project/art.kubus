import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:provider/provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../widgets/app_mode_unavailable_state.dart';
import '../../widgets/community/community_compose_intent_resumer.dart';
import '../../providers/profile_provider.dart';
import '../../providers/cache_provider.dart';
import '../../providers/app_mode_provider.dart';
import '../../services/user_service.dart';
import '../../services/account_cache_store.dart';
import '../../services/backend_api_service.dart';
import '../../services/stored_wallet_address.dart';
import '../../models/user.dart';
import '../../models/conversation.dart';
import '../../core/conversation_navigator.dart';
import '../../core/place_navigation.dart';
import '../../core/public_entry_navigation.dart';
import 'conversation_screen.dart';
import '../../widgets/avatar_widget.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/user_activity_status_line.dart';
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../../widgets/home/home_parts.dart' show HomeMessage;
import '../../widgets/messaging/inbox_search.dart';
import '../../widgets/messaging/inbox_widgets.dart';
import '../../widgets/messaging/thread_widgets.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/family_page_measure.dart';
import '../../providers/collab_provider.dart';
import '../../providers/main_tab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/event_bus.dart';
import '../../utils/profile_handle.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../utils/media_url_resolver.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_inputs_while_busy.dart';

Future<bool> uploadCreatedConversationAvatarWithRetry({
  required ChatProvider chatProvider,
  required String conversationId,
  required List<int> bytes,
  required String filename,
  required String contentType,
}) async {
  final cacheScope = AccountCacheScope.capture();
  for (var attempt = 0; attempt < 2; attempt++) {
    if (!cacheScope.isCurrent) return false;
    try {
      final result = await chatProvider.uploadConversationAvatar(
        conversationId,
        bytes,
        filename,
        contentType,
      );
      if (!cacheScope.isCurrent) return false;
      if (result['success'] == true) return true;
    } catch (_) {
      // The upload is retried once against the already-created conversation.
    }
  }
  return false;
}

class MessagesScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const MessagesScreen({super.key, this.initialConversationId});

  final String? initialConversationId;

  /// The page draws its own columns and keeps Back on the rail.
  @override
  KubusPlace get desktopPlace => KubusPlace.community;

  @override
  bool get ownsDesktopBack => true;

  @override
  bool get fillsWindow => false;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  late ChatProvider _chatProvider;
  late CacheProvider _cacheProvider;
  AccountCacheScope _cacheScope = AccountCacheScope.capture();
  int _cacheEpoch = 0;
  final Map<String, String?> _conversationAvatars = {};
  final Map<String, String?> _conversationNames = {};
  final Map<String, List<String>> _convToWalletList = {};
  final Set<String> _pendingMemberLoads = {};
  String? _lastOpenedInitialConversationId;
  int _initialConversationIntentVersion = 0;
  String? _selectedDesktopConversationId;
  bool _isStartingConversation = false;
  final TextEditingController _search = TextEditingController();

  /// Where the glass panel had its search: from the upright island's width.
  static const double _searchFrom = KubusIslandMetrics.uprightFrom;

  void _syncAccountCacheScope() {
    if (_cacheScope.isCurrent) return;
    _cacheScope = AccountCacheScope.capture();
    _cacheEpoch++;
    _conversationAvatars.clear();
    _conversationNames.clear();
    _convToWalletList.clear();
    _pendingMemberLoads.clear();
    _lastOpenedInitialConversationId = null;
    _initialConversationIntentVersion++;
    _selectedDesktopConversationId = null;
    _threadOpen = false;
    _knownIds.clear();
    _unsaidRemovals.clear();
    _search.clear();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
    _chatProvider = Provider.of<ChatProvider>(context, listen: false);
    final resumed = _resume();
    _retainDesktopConversationSelection(_chatProvider.conversations);
    _cacheProvider = Provider.of<CacheProvider>(context, listen: false);
    _chatProvider.addListener(_onChatProviderChanged);
    // Until an address's own thread is open the page does not rename it.
    _openingInitial =
        !resumed && (widget.initialConversationId ?? '').trim().isNotEmpty;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // What left while the page was covered is said now.
      if (resumed && mounted) _sayRemoved(_chatProvider.conversations);
      unawaited(_openInitialConversation(widget.initialConversationId)
          .whenComplete(() {
        if (mounted && _openingInitial) {
          setState(() => _openingInitial = false);
        }
      }));
    });
    // Persisted user cache initialization moved to profile/wallet flows; MessagesScreen reads cache if available.
    // However, to avoid flicker we ensure that the persisted cache is initialized here as soon as we detect a persisted wallet
    // and the in-memory cache is empty for that wallet (defensive initialization only).
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final initialCacheScope = _cacheScope;
    Future(() async {
      try {
        final wallet = await StoredWalletAddress.forProfileStartup(
          profileProvider.currentUser?.walletAddress,
        );
        if (wallet != null && wallet.isNotEmpty) {
          // If we don't have a cached entry for any displayed participant, initialize persisted cache
          final cached = UserService.getCachedUser(wallet);
          if (cached == null) {
            try {
              await UserService.initialize();
            } catch (_) {
              // Existing ChatProvider entries remain available for the list.
            }
          }
        }
      } catch (_) {
        // Startup cache seeding is optional; the live conversation list follows.
      }
      if (!mounted || !initialCacheScope.isCurrent) return;
      // After ensuring persisted cache is available, seed our per-screen maps for immediate render
      try {
        _seedInitialConversationMaps();
      } catch (_) {
        // ChatProvider keeps its own member and profile cache.
      }
    });
    try {
      final allConvs = _chatProvider.conversations;
      for (final c in allConvs) {
        try {
          final pre = _chatProvider.getPreloadedProfileMapsForConversation(
            c.id,
          );
          final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
          final names = (pre['names'] as Map<String, String?>?) ?? {};
          final membersList = (pre['members'] as List<dynamic>? ?? const []);
          if (membersList.isNotEmpty) {
            _setConversationMembers(c.id, membersList);
          }
          // Seed with provider preloaded maps first
          if (avatars.isNotEmpty) {
            final firstKey =
                avatars.keys.isNotEmpty ? avatars.keys.first : null;
            if (firstKey != null) {
              _storeConversationAvatar(
                c.id,
                avatars[firstKey],
                walletHint: firstKey,
              );
            }
          }
          if (names.isNotEmpty) {
            final firstKey = names.keys.isNotEmpty ? names.keys.first : null;
            if (firstKey != null) {
              _conversationNames[c.id] = names[firstKey] ?? '';
            }
          }
          // Then attempt to pick values from persisted UserService cache to reduce flicker
          final convMap = _conversationAvatars[c.id];
          if (convMap == null || convMap.isEmpty) {
            if (membersList.isNotEmpty) {
              final firstWallet = _resolveMemberWallet(membersList.first);
              final cachedUser = UserService.getCachedUser(firstWallet) ??
                  _chatProvider.getCachedUser(firstWallet);
              if (cachedUser != null) {
                // Prefer an explicit profile image from cache; do not fabricate a placeholder here.
                if (cachedUser.profileImageUrl != null &&
                    cachedUser.profileImageUrl!.isNotEmpty) {
                  _storeConversationAvatar(
                    c.id,
                    cachedUser.profileImageUrl,
                    walletHint: cachedUser.id,
                  );
                }
                _conversationNames[c.id] = cachedUser.name;
              }
            }
          }
        } catch (_) {
          // One malformed conversation cache entry does not block other rows.
        }
      }
      if (mounted) setState(() {});
    } catch (_) {
      // The list remains usable from ChatProvider's conversation state.
    }
    // Proactively ensure members are loaded only for conversations that matter immediately.
    // Strategy: prefetch for conversations with unread messages plus N most recent conversations.
    try {
      final allConvs = _chatProvider.conversations;
      if (allConvs.isNotEmpty) {
        // Synchronously populate our per-screen caches from provider preloaded maps so
        // the UI shows avatars and names immediately on first build, avoiding flicker.
        for (final c in allConvs) {
          try {
            final pre = _chatProvider.getPreloadedProfileMapsForConversation(
              c.id,
            );
            final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
            final names = (pre['names'] as Map<String, String?>?) ?? {};
            final membersList = (pre['members'] as List<dynamic>? ?? const []);
            if (membersList.isNotEmpty) {
              _setConversationMembers(c.id, membersList);
            }
            if (avatars.isNotEmpty) {
              // For direct conversations choose the avatar associated with the first avatar entry
              final firstKey =
                  avatars.keys.isNotEmpty ? avatars.keys.first : null;
              if (firstKey != null) {
                _storeConversationAvatar(
                  c.id,
                  avatars[firstKey],
                  walletHint: firstKey,
                );
              }
            }
            if (names.isNotEmpty) {
              final firstKey = names.keys.isNotEmpty ? names.keys.first : null;
              if (firstKey != null) {
                _conversationNames[c.id] = names[firstKey] ?? '';
              }
            }
            // Do not set generated safe avatars here; let AvatarWidget render a safe fallback when needed.
          } catch (_) {
            // One malformed conversation cache entry does not block other rows.
          }
        }
        final unreadIds = <String>{};
        final unreadMap = _chatProvider.unreadCounts;
        for (final c in allConvs) {
          if ((unreadMap[c.id] ?? 0) > 0) unreadIds.add(c.id);
        }
        // Also prefetch for the most recent conversations (top 5) as a fallback for immediate UI
        final recentIds = allConvs.take(5).map((c) => c.id).toSet();
        final toPrefetchIds = <String>{...unreadIds, ...recentIds};
        for (final c in allConvs) {
          if (!toPrefetchIds.contains(c.id)) {
            continue; // skip uninteresting convs
          }
          if ((_conversationAvatars[c.id] ?? '').isEmpty ||
              (_conversationNames[c.id] ?? '').isEmpty) {
            // fire-and-forget per-conversation load
            _ensureConversationMembersLoaded(c.id);
          }
        }
        // Also attempt to load avatars in batch (non-blocking) only for convs we selected
        final toPrefetchConvs =
            allConvs.where((c) => toPrefetchIds.contains(c.id)).toList();
        _loadConversationAvatars(targetConvs: toPrefetchConvs);
      }
    } catch (_) {
      // Avatar prefetch is optional; safe avatar fallbacks remain available.
    }
  }

  Object? _addressClaim;
  String? _address;
  bool _askedForInbox = false;
  bool _openingInitial = false;
  LocalHistoryEntry? _backEntry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _addressClaim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => _address,
      restore: _restoreAddress,
    );
  }

  /// The browser went to [uri]: an address of this page is shown in place.
  bool _restoreAddress(Uri uri) {
    if (!mounted ||
        uri.path != '/messages' ||
        MediaQuery.sizeOf(context).width < _inPlaceFrom) {
      return false;
    }
    final id = (uri.queryParameters['conversationId'] ?? '').trim();
    if (id.isEmpty) {
      setState(() {
        _threadOpen = false;
        // Beside the list the bare address is the page as it opens.
        final rows = _chatProvider.conversations;
        if (MediaQuery.sizeOf(context).width >= _twoColumnsFrom &&
            rows.isNotEmpty) {
          _selectedDesktopConversationId = rows.first.id;
        }
      });
      return true;
    }
    if (_findConversation(id) == null) return false;
    _showThread(id);
    return true;
  }

  /// Where a thread can take the list's place, the address says which one is
  /// open, so the browser has a step back to the list.
  void _syncAddress() {
    final String? next;
    if (_openingInitial || MediaQuery.sizeOf(context).width < _inPlaceFrom) {
      next = null;
    } else {
      final id = _threadOpen ? _selectedDesktopConversationId : null;
      next = id == null
          ? '/messages'
          : Uri(path: '/messages', queryParameters: {'conversationId': id})
              .toString();
    }
    if (next == _address) return;
    final opened = _address == '/messages' && (next?.contains('?') ?? false);
    _address = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      opened
          ? PublicEntryNavigation.instance
              .recordShellRouteNavigation(ShellRouteNavigation.canonicalForward)
          : PublicEntryNavigation.instance.visibilityChanged();
    });
  }

  /// Back from a thread that stands for the list. In the shell the rail and the
  /// system ask the handler; elsewhere the route's own history holds it. The
  /// page never refuses to be left.
  void _syncBack(bool threadInPlace) {
    _threadInPlace = threadInPlace;
    final shell = DesktopShellScope.of(context);
    final identity = shell?.currentScreenIdentity;
    if (identity != null) {
      shell!.setBackHandlerFor(identity, () {
        if (!mounted || !_threadOpen || !_threadInPlace) return false;
        _closeThread();
        return true;
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final wanted = _threadOpen && _threadInPlace;
      if (wanted && _backEntry == null) {
        final route = ModalRoute.of(context);
        if (route == null) return;
        _backEntry = BackStepEntry.open(
          route,
          impliesAppBarDismissal: false,
          onRemove: (entry) {
            // Taken away by the layout, not by Back: the thread stays open.
            if (!identical(_backEntry, entry)) return;
            _backEntry = null;
            if (mounted && _threadOpen) _closeThread();
          },
        );
      } else if (!wanted && _backEntry != null) {
        final entry = _backEntry!;
        _backEntry = null;
        entry.remove();
      }
    });
  }

  /// Asks for the list once, as soon as somebody is signed in.
  void _askForInbox(ProfileProvider? profile) {
    if (_askedForInbox || !(profile?.isSignedIn ?? false)) return;
    _askedForInbox = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_chatProvider.refreshConversations());
    });
  }

  @override
  void didUpdateWidget(covariant MessagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAccountCacheScope();
    if (oldWidget.initialConversationId != widget.initialConversationId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_openInitialConversation(widget.initialConversationId));
      });
    }
  }

  Future<void> _openInitialConversation(String? rawId) async {
    _syncAccountCacheScope();
    final intentVersion = ++_initialConversationIntentVersion;
    final cacheScope = _cacheScope;
    final conversationId = (rawId ?? '').trim();
    if (conversationId.isEmpty ||
        conversationId.length > 128 ||
        conversationId == _lastOpenedInitialConversationId) {
      return;
    }
    _lastOpenedInitialConversationId = conversationId;

    var conversation = _findConversation(conversationId);
    if (conversation == null) {
      await _chatProvider.refreshConversations();
      if (!mounted ||
          !cacheScope.isCurrent ||
          intentVersion != _initialConversationIntentVersion) {
        return;
      }
      conversation = _findConversation(conversationId);
    }
    if (!mounted ||
        !cacheScope.isCurrent ||
        intentVersion != _initialConversationIntentVersion) {
      return;
    }
    if (conversation == null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!
                .messagesNotificationConversationUnavailable,
          ),
        ),
      );
      return;
    }
    // On a wide window the thread opens in this page.
    if (MediaQuery.sizeOf(context).width >= _inPlaceFrom) {
      _showThread(conversation.id);
      return;
    }
    await ConversationNavigator.openConversationWithPreload(
      context,
      conversation,
    );
  }

  Conversation? _findConversation(String conversationId) {
    for (final conversation in _chatProvider.conversations) {
      if (conversation.id == conversationId) return conversation;
    }
    return null;
  }

  void _showThread(String id) => setState(() {
        _selectedDesktopConversationId = id;
        _threadOpen = true;
      });

  void _closeThread() => setState(() => _threadOpen = false);

  /// A conversation that left the list while no thread of it is up is said
  /// here, once; an open thread says it itself.
  void _sayRemoved(List<Conversation> conversations) {
    final ids = conversations.map((c) => c.id).toSet();
    final gone = _knownIds.difference(ids);
    _knownIds
      ..clear()
      ..addAll(ids);
    _unsaidRemovals
      ..removeAll(ids)
      ..addAll(gone);
    if (_unsaidRemovals.isEmpty || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final shown = _threadShown ? _selectedDesktopConversationId : null;
    for (final id in _unsaidRemovals.toList()) {
      if (id == shown || !_chatProvider.takeRemovalNotice(id)) continue;
      _unsaidRemovals.remove(id);
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content:
              Text(AppLocalizations.of(context)!.messagesConversationRemoved)));
    }
  }

  void _retainDesktopConversationSelection(List<Conversation> conversations) {
    if (conversations.isEmpty) {
      // A list that was read and is empty has nothing left to show.
      if (!_chatProvider.isLoadingConversations &&
          _chatProvider.conversationsFailure == null) {
        _threadOpen = false;
        _selectedDesktopConversationId = null;
      }
      return;
    }
    final selectedId = _selectedDesktopConversationId;
    if (selectedId != null &&
        conversations.any((conversation) => conversation.id == selectedId)) {
      return;
    }
    _threadOpen = false;
    final requestedId = (widget.initialConversationId ?? '').trim();
    _selectedDesktopConversationId = conversations.any(
      (conversation) => conversation.id == requestedId,
    )
        ? requestedId
        : conversations.first.id;
  }

  void _onChatProviderChanged() {
    try {
      _syncAccountCacheScope();
      final allConvs = _chatProvider.conversations;
      _sayRemoved(allConvs);
      _retainDesktopConversationSelection(allConvs);
      // Seed avatars and display names synchronously from provider preloads and persisted cache
      try {
        for (final c in allConvs) {
          try {
            final pre = _chatProvider.getPreloadedProfileMapsForConversation(
              c.id,
            );
            final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
            final names = (pre['names'] as Map<String, String?>?) ?? {};
            final membersList = (pre['members'] as List<dynamic>? ?? const []);
            if (membersList.isNotEmpty) {
              _setConversationMembers(c.id, membersList);
            }
            if (avatars.isNotEmpty) {
              final firstKey =
                  avatars.keys.isNotEmpty ? avatars.keys.first : null;
              if (firstKey != null) {
                _storeConversationAvatar(
                  c.id,
                  avatars[firstKey],
                  walletHint: firstKey,
                );
              }
            }
            if (names.isNotEmpty) {
              final firstKey = names.keys.isNotEmpty ? names.keys.first : null;
              if (firstKey != null) {
                _conversationNames[c.id] = names[firstKey] ?? '';
              }
            }
            if ((_conversationAvatars[c.id] ?? '').isEmpty) {
              if (membersList.isNotEmpty) {
                final firstWallet = _resolveMemberWallet(membersList.first);
                final cached = UserService.getCachedUser(firstWallet) ??
                    _chatProvider.getCachedUser(firstWallet);
                if (cached != null) {
                  _storeConversationAvatar(
                    c.id,
                    cached.profileImageUrl,
                    walletHint: cached.id,
                  );
                  _conversationNames[c.id] = cached.name;
                }
              }
            }
          } catch (_) {
            // One malformed conversation cache entry does not block other rows.
          }
        }
        if (mounted) setState(() {});
      } catch (_) {
        // The list remains usable from ChatProvider's conversation state.
      }
      if (allConvs.isNotEmpty) {
        final unreadIds = <String>{};
        final unreadMap = _chatProvider.unreadCounts;
        for (final c in allConvs) {
          if ((unreadMap[c.id] ?? 0) > 0) unreadIds.add(c.id);
        }
        final recentIds = allConvs.take(5).map((c) => c.id).toSet();
        final toPrefetchIds = <String>{...unreadIds, ...recentIds};
        final toPrefetchConvs =
            allConvs.where((c) => toPrefetchIds.contains(c.id)).toList();
        _loadConversationAvatars(targetConvs: toPrefetchConvs);
      }
    } catch (_) {
      // Avatar prefetch is optional; safe avatar fallbacks remain available.
    }
  }

  void _seedInitialConversationMaps() {
    try {
      final allConvs = _chatProvider.conversations;
      for (final c in allConvs) {
        try {
          final pre = _chatProvider.getPreloadedProfileMapsForConversation(
            c.id,
          );
          final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
          final names = (pre['names'] as Map<String, String?>?) ?? {};
          final membersList = (pre['members'] as List<dynamic>? ?? const []);
          if (membersList.isNotEmpty) {
            _setConversationMembers(c.id, membersList);
          }
          if (avatars.isNotEmpty) {
            final firstKey =
                avatars.keys.isNotEmpty ? avatars.keys.first : null;
            if (firstKey != null) {
              _storeConversationAvatar(
                c.id,
                avatars[firstKey],
                walletHint: firstKey,
              );
            }
          }
          if (names.isNotEmpty) {
            final firstKey = names.keys.isNotEmpty ? names.keys.first : null;
            if (firstKey != null) {
              _conversationNames[c.id] = names[firstKey] ?? '';
            }
          }
          if ((_conversationAvatars[c.id] ?? '').isEmpty) {
            if (membersList.isNotEmpty) {
              final firstWallet = _resolveMemberWallet(membersList.first);
              final cachedUser = UserService.getCachedUser(firstWallet) ??
                  _chatProvider.getCachedUser(firstWallet);
              if (cachedUser != null) {
                _storeConversationAvatar(
                  c.id,
                  cachedUser.profileImageUrl,
                  walletHint: cachedUser.id,
                );
                _conversationNames[c.id] = cachedUser.name;
              }
            }
          }
        } catch (_) {
          // One malformed conversation cache entry does not block other rows.
        }
      }
      if (mounted) setState(() {});
    } catch (_) {
      // The list remains usable from ChatProvider's conversation state.
    }
  }

  void _setConversationMembers(
    String conversationId,
    Iterable<dynamic> members,
  ) {
    final normalized = _normalizeWalletEntries(members);
    if (normalized.isEmpty) return;
    _convToWalletList[conversationId] = normalized;
  }

  List<String> _normalizeWalletEntries(Iterable<dynamic> source) {
    final seen = <String>{};
    final normalized = <String>[];
    for (final entry in source) {
      final wallet = _resolveMemberWallet(entry);
      if (wallet.isEmpty) continue;
      final canonical = WalletUtils.canonical(wallet);
      if (canonical.isEmpty) continue;
      if (seen.add(canonical)) normalized.add(wallet);
    }
    return normalized;
  }

  String _resolveMemberWallet(dynamic entry) {
    if (entry == null) return '';
    if (entry is String) return WalletUtils.normalize(entry);
    if (entry is Map<String, dynamic>) {
      return WalletUtils.resolveFromMap(entry);
    }
    try {
      return WalletUtils.normalize(entry.toString());
    } catch (_) {
      return '';
    }
  }

  Future<void> _startConversation() async {
    if (_isStartingConversation) return;
    final chat = context.read<ChatProvider>();
    // The connection may be back since the list was last read.
    if (chat.conversationsFailure == ChatInboxFailure.offline) {
      await chat.refreshConversations();
      if (!mounted) return;
    }
    if (chat.conversationsFailure == ChatInboxFailure.offline) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.stateNetworkDescription)),
      );
      return;
    }
    setState(() => _isStartingConversation = true);
    try {
      // Starting a conversation is an account action on every entry point; the
      // gate runs before the composer dialog so a guest never fills one in.
      // A guest who starts a chat signs in and comes back to Messages, through
      // the same compose-access mechanism as New post.
      final allowed = await ensureCommunityComposeAccess(
        context,
        intent: CommunityComposeIntent.startChat,
        actionLabel: AppLocalizations.of(context)!
            .messagesEmptyStartChatAction
            .toLowerCase(),
        sourceScreen: 'messages_screen',
      );
      if (!allowed || !mounted) return;
      final cacheScope = AccountCacheScope.capture();
      final result = await showKubusDialog<Conversation>(
        context: context,
        builder: (ctx) => _CreateConversationDialog(),
      );
      if (!mounted || !cacheScope.isCurrent || result == null) return;
      if (MediaQuery.sizeOf(context).width >= _inPlaceFrom) {
        _showThread(result.id);
        return;
      }
      await ConversationNavigator.openConversationWithPreload(context, result);
    } finally {
      if (mounted) setState(() => _isStartingConversation = false);
    }
  }

  String? _normalizeAvatarUrl(String? raw) {
    return MediaUrlResolver.resolve(raw);
  }

  bool _storeConversationAvatar(
    String conversationId,
    String? avatarUrl, {
    String? walletHint,
  }) {
    final normalized = _normalizeAvatarUrl(avatarUrl);
    if (normalized == null || normalized.isEmpty) {
      _conversationAvatars.remove(conversationId);
      return false;
    }
    if (_isFabricatedAvatar(normalized, walletHint)) {
      _conversationAvatars.remove(conversationId);
      return false;
    }
    _conversationAvatars[conversationId] = normalized;
    return true;
  }

  bool _isFabricatedAvatar(String? url, String? wallet) {
    if (url == null || url.isEmpty) return false;
    if (UserService.isPlaceholderAvatarUrl(url)) {
      return true;
    }
    try {
      final normalizedWallet = WalletUtils.canonical(wallet);
      if (normalizedWallet.isNotEmpty &&
          url == UserService.safeAvatarUrl(normalizedWallet)) {
        return true;
      }
    } catch (_) {
      // An unknown avatar URL is treated as non-fabricated by this optional check.
    }
    return false;
  }

  Future<void> _loadConversationAvatars({
    List<Conversation>? targetConvs,
  }) async {
    _syncAccountCacheScope();
    final cacheScope = _cacheScope;
    try {
      final convs = targetConvs ?? _chatProvider.conversations;
      if (convs.isEmpty) return;
      // Determine wallets to fetch (for one-to-one conversations use other member
      final profile = Provider.of<ProfileProvider>(context, listen: false);
      final myWallet = WalletUtils.normalize(
        profile.currentUser?.walletAddress,
      );
      final Map<String, List<String>> convToWallet = {};
      final Set<String> wallets = {};
      final Set<String> walletCanonicals = {};
      final futures = <Future>[];
      // Avoid fetching members for all conversations at once (throttle to avoid rate limits)
      final toFetch = convs.take(25).toList();
      for (final c in toFetch) {
        // fetch members for this conversation
        futures.add(
          _chatProvider.fetchMembers(c.id).then((mbrs) {
            final others = (mbrs as List)
                .map((entry) => _resolveMemberWallet(entry))
                .where(
                  (w) => w.isNotEmpty && !WalletUtils.equals(w, myWallet),
                )
                .toList();
            if (others.isNotEmpty) {
              convToWallet[c.id] = others;
              for (final w in others) {
                final canonical = WalletUtils.canonical(w);
                if (canonical.isEmpty) continue;
                if (walletCanonicals.add(canonical)) {
                  wallets.add(w);
                }
              }
            }
          }).catchError((_) {
            // A failed member read leaves this conversation on its avatar fallback.
          }),
        );
      }
      // Limit concurrency: process in batches of 6
      const int batchSize = 6;
      for (var i = 0; i < futures.length; i += batchSize) {
        final batch = futures.skip(i).take(batchSize).toList();
        await Future.wait(batch);
        if (!cacheScope.isCurrent) return;
      }
      if (wallets.isEmpty) return;
      final users = await _chatProvider.readProfiles(wallets.toList());
      if (!mounted || !cacheScope.isCurrent) return;
      try {
        EventBus().emitProfilesUpdated(users);
      } catch (_) {
        // Fetched profiles are already applied; this event only informs listeners.
      }
      for (final c in convToWallet.keys) {
        final walletsForConv = convToWallet[c]!;
        _setConversationMembers(c, walletsForConv);
        // For direct conv, find first other participant for avatar; for group, we'll use composite later
        if (walletsForConv.isNotEmpty) {
          for (final wallet in walletsForConv) {
            _hydrateConversationFromCache(c, wallet);
          }
          final wallet = walletsForConv.first;
          User? matchedUser;
          for (final candidate in users) {
            if (WalletUtils.equals(candidate.id, wallet)) {
              matchedUser = candidate;
              break;
            }
          }
          final avatar = matchedUser?.profileImageUrl ?? '';
          final name = matchedUser?.name ?? '';
          // Only set avatar from a real profileImageUrl. Do not fabricate
          // placeholders here; AvatarWidget will handle safe fallbacks.
          final currentAvatar = _conversationAvatars[c];
          final currentName = _conversationNames[c];
          if ((currentAvatar == null || currentAvatar.isEmpty) &&
              avatar.isNotEmpty) {
            _storeConversationAvatar(c, avatar, walletHint: wallet);
          }
          final shouldReplaceName = (currentName == null ||
              currentName.isEmpty ||
              WalletUtils.equals(currentName, wallet));
          if (shouldReplaceName) {
            _conversationNames[c] = name.isNotEmpty ? name : wallet;
          }
          _persistWalletProfile(wallet,
              avatar: avatar, displayName: name, scope: cacheScope);
        }
      }
      setState(() {});
    } catch (e) {
      debugPrint('MessagesScreen: _loadConversationAvatars failed: $e');
    }
  }

  Widget _buildGroupAvatar(List<String> wallets) {
    const size = 55.0;
    // Build a composite avatar widget from up to 4 member avatars.
    final count = wallets.length;
    if (count == 0) {
      return const SizedBox.shrink();
    }
    // Positioning for 1..4 avatars
    if (count == 1) {
      // Let AvatarWidget handle loading and fallback; pass null for avatarUrl so it resolves the user's avatar via wallet.
      return SizedBox(
        width: size,
        height: size,
        child: AvatarWidget(
          avatarUrl: null,
          wallet: wallets[0],
          radius: size / 2,
          cornerRadiusFactor: 0,
          allowFabricatedFallback: false,
          enableProfileNavigation: false,
        ),
      );
    }
    // For 2 avatars: left/right
    if (count == 2) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: size * 0.15,
              child: AvatarWidget(
                avatarUrl: null,
                wallet: wallets[0],
                radius: size * 0.35,
                cornerRadiusFactor: 0,
                allowFabricatedFallback: false,
                enableProfileNavigation: false,
              ),
            ),
            Positioned(
              right: 0,
              top: size * 0.15,
              child: AvatarWidget(
                avatarUrl: null,
                wallet: wallets[1],
                radius: size * 0.35,
                cornerRadiusFactor: 0,
                allowFabricatedFallback: false,
                enableProfileNavigation: false,
              ),
            ),
          ],
        ),
      );
    }
    // For 3 avatars: triangle
    if (count == 3) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned(
              left: size * 0.25,
              top: 0,
              child: AvatarWidget(
                avatarUrl: null,
                wallet: wallets[0],
                radius: size * 0.28,
                cornerRadiusFactor: 0,
                allowFabricatedFallback: false,
                enableProfileNavigation: false,
              ),
            ),
            Positioned(
              left: 0,
              bottom: 0,
              child: AvatarWidget(
                avatarUrl: null,
                wallet: wallets[1],
                radius: size * 0.28,
                cornerRadiusFactor: 0,
                allowFabricatedFallback: false,
                enableProfileNavigation: false,
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: AvatarWidget(
                avatarUrl: null,
                wallet: wallets[2],
                radius: size * 0.28,
                cornerRadiusFactor: 0,
                allowFabricatedFallback: false,
                enableProfileNavigation: false,
              ),
            ),
          ],
        ),
      );
    }
    // 4 or more: 2x2 grid using first 4
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: AvatarWidget(
              avatarUrl: null,
              wallet: wallets[0],
              radius: size * 0.28,
              cornerRadiusFactor: 0,
              allowFabricatedFallback: false,
              enableProfileNavigation: false,
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: AvatarWidget(
              avatarUrl: null,
              wallet: wallets[1],
              radius: size * 0.28,
              cornerRadiusFactor: 0,
              allowFabricatedFallback: false,
              enableProfileNavigation: false,
            ),
          ),
          Positioned(
            left: 0,
            bottom: 0,
            child: AvatarWidget(
              avatarUrl: null,
              wallet: wallets[2],
              radius: size * 0.28,
              cornerRadiusFactor: 0,
              allowFabricatedFallback: false,
              enableProfileNavigation: false,
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: AvatarWidget(
              avatarUrl: null,
              wallet: wallets[3],
              radius: size * 0.28,
              cornerRadiusFactor: 0,
              allowFabricatedFallback: false,
              enableProfileNavigation: false,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _syncAccountCacheScope();
    final l10n = AppLocalizations.of(context)!;
    final appModeProvider = context.watch<AppModeProvider?>();
    final isIpfsFallbackMode = appModeProvider?.isIpfsFallbackMode ?? false;
    if (isIpfsFallbackMode) {
      return KubusPage(
        title: l10n.messagesTitle,
        place: KubusPlace.community,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s55),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KubusFamilyBrandText(
                    l10n.modeUnavailableSnapshotBody,
                    style: KubusFamilyType.of(context).body,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  Wrap(
                    spacing: KubusSpace.s13,
                    runSpacing: KubusSpace.s8,
                    children: [
                      const KubusTryAgain(),
                      KubusStateAction(
                        label: l10n.commonOpenMap,
                        primary: false,
                        onPressed: () => unawaited(
                          openKubusPlace(context, KubusPlace.map),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    // Without a session there is nothing to know about anyone's messages.
    final profile = context.watch<ProfileProvider?>();
    final sessionPending = profile?.isAccountArriving ?? false;
    final guest = profile?.isGuest ?? false;
    _sessionPending = sessionPending;
    _readAccountAgain =
        profile?.isAccountUnread ?? false ? profile!.readAccountAgain : null;
    _askForInbox(profile);
    return Consumer<ChatProvider>(
      builder: (context, cp, _) => LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= _twoColumnsFrom) {
            _threadShown = cp.conversations.isNotEmpty;
            _syncAddress();
            _syncBack(false);
            return FamilyPageMeasure(
              child: _buildTwoColumns(
                context,
                cp,
                math.min(constraints.maxWidth, KubusGrid.widest),
                guest: guest,
              ),
            );
          }
          final open = _threadOpen
              ? _findConversation(_selectedDesktopConversationId ?? '')
              : null;
          _threadShown = open != null;
          _syncAddress();
          _syncBack(open != null);
          if (open == null) {
            return _buildOneColumn(context, cp, guest: guest);
          }
          return _threadFor(open, beside: false);
        },
      ),
    );
  }

  /// A session whose profile has not arrived yet: loading, not signed out.
  bool _sessionPending = false;

  /// Set while a live session's profile could not be read.
  VoidCallback? _readAccountAgain;

  /// List and thread stand side by side from here.
  static const double _twoColumnsFrom = 1200;

  /// From here a thread takes the list's place in this page instead of opening
  /// over it, so it stays through a resize.
  static const double _inPlaceFrom = 900;

  /// The person opened this thread; in one column it stands for the list.
  bool _threadOpen = false;
  bool _threadShown = false;
  bool _threadInPlace = false;

  /// Keeps the list's place while a thread stands for it, and across widths.
  PageStorageBucket _listPlace = PageStorageBucket();

  Widget _keepingPlace(Widget list) => PageStorage(
        bucket: _listPlace,
        child: KeyedSubtree(
          key: const PageStorageKey<String>('inbox_list'),
          child: list,
        ),
      );

  /// The desktop shell builds only its top page, so one that is covered is
  /// built anew on the way back. What was open is held by the shell's entry.
  static final Expando<_Covered> _covered = Expando<_Covered>();
  Object? _shellEntry;

  /// True when this page takes up what it had before it was covered.
  bool _resume() {
    _shellEntry = DesktopShellScope.read(context)?.currentScreenIdentity;
    final entry = _shellEntry;
    final held = entry == null ? null : _covered[entry];
    if (held == null ||
        !identical(held.page, widget) ||
        !held.scope.isCurrent) {
      return false;
    }
    _selectedDesktopConversationId = held.selected;
    _threadOpen = held.open;
    _listPlace = held.listPlace;
    _knownIds.addAll(held.knownIds);
    _unsaidRemovals.addAll(held.unsaidRemovals);
    _lastOpenedInitialConversationId = held.openedInitial;
    return true;
  }

  void _hold() {
    final entry = _shellEntry;
    if (entry == null || _openingInitial) return;
    _covered[entry] = _Covered(
      page: widget,
      scope: _cacheScope,
      selected: _selectedDesktopConversationId,
      open: _threadOpen,
      listPlace: _listPlace,
      knownIds: _knownIds,
      unsaidRemovals: _unsaidRemovals,
      openedInitial: _lastOpenedInitialConversationId,
    );
  }

  final Set<String> _knownIds = <String>{};

  /// Gone from the list and not yet said: the reason can arrive later.
  final Set<String> _unsaidRemovals = <String>{};

  // One state for the thread, wherever the layout puts it. Another account
  // never inherits it.
  GlobalKey _threadHolder = GlobalKey();
  String _threadHolderFor = '';

  Widget _threadFor(Conversation conversation, {required bool beside}) {
    final holderFor = '$_cacheEpoch ${conversation.id}';
    if (holderFor != _threadHolderFor) {
      _threadHolderFor = holderFor;
      _threadHolder = GlobalKey();
    }
    return KeyedSubtree(
      key: _threadHolder,
      child: ConversationScreen(
        key: ValueKey<String>('desktop-thread-${conversation.id}'),
        conversation: conversation,
        presentation: beside
            ? ConversationPresentation.embedded
            : ConversationPresentation.fullscreen,
        onClose: beside ? null : _closeThread,
        onOpenConversation: (created) => _showThread(created.id),
      ),
    );
  }

  VoidCallback get _back {
    final shellBack = DesktopPagePresentation.maybeOf(context)?.onBack;
    return shellBack ?? () => unawaited(Navigator.of(context).maybePop());
  }

  /// The count and the "+" under the title. A guest has neither, and while the
  /// empty state offers "New message" nothing says it a second time.
  Widget? _headActions(ChatProvider cp, {required bool guest}) {
    if (_sessionPending || _readAccountAgain != null) return null;
    final offeredBelow = cp.conversations.isEmpty &&
        !cp.isLoadingConversations &&
        cp.conversationsFailure == null;
    if (guest || offeredBelow) return null;
    return InboxHeadActions(
      unread: cp.unreadCounts.values.fold<int>(0, (sum, n) => sum + n),
      onNewMessage: _isStartingConversation ? null : _startConversation,
    );
  }

  /// What the list shows, without the title: the notice, the rows, or one of
  /// the states that stand in for them.
  List<Widget> _listSlivers(
    ChatProvider cp, {
    required bool wide,
    required bool guest,
    Conversation? selected,
  }) {
    final rows = cp.conversations;
    final failure = cp.conversationsFailure;
    final searchable =
        rows.isNotEmpty && MediaQuery.sizeOf(context).width >= _searchFrom;
    final query = searchable ? _search.text.trim() : '';
    final hits = query.isEmpty ? null : searchConversations(rows, cp, query);
    final shown =
        hits == null ? rows : [for (final hit in hits) hit.conversation];
    return [
      if (searchable)
        SliverToBoxAdapter(child: InboxSearchField(controller: _search)),
      if (hits != null)
        SliverToBoxAdapter(child: _searchSummary(query, hits.length)),
      if (failure != null && rows.isNotEmpty)
        SliverToBoxAdapter(child: _notice(cp, overRows: true)),
      if (rows.isNotEmpty)
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (context, index) => _buildRow(
            context,
            cp,
            shown[index],
            wide: wide,
            selected: selected?.id == shown[index].id,
            showRule: index > 0,
            matched: hits?[index].preview,
          ),
        )
      // A wide page says it in the main column instead.
      else if (!wide)
        SliverToBoxAdapter(child: _emptyState(cp, guest: guest)),
    ];
  }

  /// How many were found, or that none was.
  Widget _searchSummary(String query, int count) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      child: count > 0
          ? Text(
              l10n.desktopCommunityMessagesSearchResultsLabel(count, query),
              style: type.small,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.desktopCommunityMessagesNoMatchesTitle,
                  style: type.subheading,
                ),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  l10n.desktopCommunityMessagesNoResultsBody(query),
                  style: type.body,
                ),
              ],
            ),
    );
  }

  Widget _notice(ChatProvider cp, {required bool overRows}) => InboxNotice(
        offline: cp.conversationsFailure == ChatInboxFailure.offline,
        overRows: overRows,
        onRetry: () => unawaited(cp.refreshConversations()),
      );

  Widget _emptyState(ChatProvider cp, {required bool guest}) {
    if (_sessionPending) return const InboxLoading();
    if (_readAccountAgain case final again?) {
      return HomeMessage(AppLocalizations.of(context)!.commonDidNotLoad,
          retry: again);
    }
    if (!guest) {
      if (cp.isLoadingConversations) return const InboxLoading();
      if (cp.conversationsFailure != null) {
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 554),
          child: _notice(cp, overRows: false),
        );
      }
    }
    return InboxEmpty(
      guest: guest,
      onAction: _isStartingConversation ? null : _startConversation,
    );
  }

  /// Phone, tablet and narrow desktop: the family page, the thread over it.
  Widget _buildOneColumn(
    BuildContext context,
    ChatProvider cp, {
    required bool guest,
  }) {
    final hasIsland = context.read<MainTabProvider?>() != null &&
        context.read<ProfileProvider?>() != null &&
        context.read<NotificationProvider?>() != null &&
        context.read<CollabProvider?>() != null;
    return _keepingPlace(KubusPage(
      title: AppLocalizations.of(context)!.messagesTitle,
      place: KubusPlace.community,
      onBack: _back,
      island: hasIsland,
      underHighEnd: _headActions(cp, guest: guest),
      underHighAtEnd: true,
      contentGap: KubusSpace.s55,
      readingFromWindow: true,
      slivers: _listSlivers(cp, wide: false, guest: guest),
    ));
  }

  Widget _buildTwoColumns(
    BuildContext context,
    ChatProvider cp,
    double width, {
    required bool guest,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.forWidth(width);
    final rows = cp.conversations;
    final selected = rows.isEmpty
        ? null
        : rows.firstWhere(
            (c) => c.id == _selectedDesktopConversationId,
            orElse: () => rows.first,
          );
    // Inside the shell the rail draws Back.
    final ownBack = (KubusIslandScope.maybeOf(context)?.uprightInset ?? 0) == 0;
    final top = MediaQuery.paddingOf(context).top + KubusFamilySquare.top;
    final side = EdgeInsets.only(left: grid.titleX, right: grid.gap);
    return Scaffold(
      backgroundColor: colors.ground,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: grid.readingX,
            child: _keepingPlace(CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: side.copyWith(top: top),
                  sliver: SliverToBoxAdapter(
                    child: KubusSquareTitle(
                      title: l10n.messagesTitle,
                      overLowEnd: ownBack
                          ? IconButton(
                              key: const Key('page_back'),
                              tooltip: l10n.commonBack,
                              onPressed: _back,
                              icon: KubusIcon(
                                KubusGlyph.back,
                                color: colors.ink,
                              ),
                            )
                          : null,
                      underHighEnd: _headActions(cp, guest: guest),
                      underHighAtEnd: true,
                      contentGap: KubusSpace.s55,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: side.copyWith(bottom: KubusSpace.s55),
                  sliver: SliverMainAxisGroup(
                    slivers: _listSlivers(
                      cp,
                      wide: true,
                      guest: guest,
                      selected: selected,
                    ),
                  ),
                ),
              ],
            )),
          ),
          Expanded(
            child: selected != null
                ? _threadFor(selected, beside: true)
                : SingleChildScrollView(
                    padding: EdgeInsets.only(top: top, right: grid.gutter),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: _emptyState(cp, guest: guest),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// The account behind a direct conversation. Its portrait is drawn from it
  /// everywhere, also when the person has no wallet or is not known here yet.
  String? _counterpartAccountId(Conversation c) {
    if (c.isGroup) return null;
    final id = c.counterpartProfile?.userId?.trim() ?? '';
    return id.isEmpty ? null : id;
  }

  Widget _defaultPicture(Conversation c) => KubusIdentityAvatar(
        wallet: '',
        subjectId: _counterpartAccountId(c) ?? c.id,
        radius: 27.5,
        cornerRadiusFactor: 0,
        fetchMissingAvatar: false,
        resolveCachedRoles: false,
        enableProfileNavigation: false,
        showStatusIndicator: false,
      );

  Widget _buildRow(
    BuildContext context,
    ChatProvider cp,
    Conversation c, {
    required bool wide,
    required bool selected,
    required bool showRule,
    String? matched,
  }) {
    final l10n = AppLocalizations.of(context)!;
    String? avatar = c.displayAvatar ?? _conversationAvatars[c.id];
    final memberWallets = _convToWalletList[c.id] ?? <String>[];
    if (memberWallets.isNotEmpty) {
      for (final wallet in memberWallets) {
        _hydrateConversationFromCache(c.id, wallet);
      }
    }
    final otherWallet =
        (!c.isGroup && memberWallets.isNotEmpty) ? memberWallets.first : '';
    String widgetWallet = otherWallet.isNotEmpty ? otherWallet : c.id;
    // Prefer provider preloaded avatars when available (avoid local per-screen duplication)
    if ((avatar == null || avatar.isEmpty)) {
      try {
        final pre = Provider.of<ChatProvider>(
          context,
          listen: false,
        ).getPreloadedProfileMapsForConversation(c.id);
        final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
        if (avatars.isNotEmpty) {
          final firstKey = avatars.keys.isNotEmpty ? avatars.keys.first : '';
          if (firstKey.isNotEmpty) {
            avatar = avatars[firstKey];
          }
        }
      } catch (_) {
        // Invalid preloaded avatars leave the safe widget fallback in place.
      }
    }
    avatar = _normalizeAvatarUrl(avatar);
    if (_isFabricatedAvatar(avatar, widgetWallet)) {
      avatar = null;
    }
    Widget leading;
    if (avatar != null && avatar.isNotEmpty) {
      final isLoading = false; // explicit avatar provided -> not loading
      // If this is a direct conversation, prefer to associate the avatar
      // with the other participant's wallet so AvatarWidget can fetch
      // the authoritative profile. Fall back to conversation id when
      // unknown (group avatars or server-provided URLs).
      leading = KubusIdentityAvatar(
        avatarUrl: avatar,
        wallet: widgetWallet,
        subjectId: _counterpartAccountId(c),
        radius: 27.5,
        cornerRadiusFactor: 0,
        isLoading: isLoading,
        allowFabricatedFallback: false,
        enableProfileNavigation: false,
      );
    } else if (c.isGroup) {
      if (memberWallets.isNotEmpty) {
        leading = _buildGroupAvatar(memberWallets);
      } else {
        leading = _defaultPicture(c);
      }
    } else {
      // Fallback for one-to-one: use other participant's wallet if available
      if (otherWallet.isNotEmpty) {
        // Prefer cached user profile avatar if available (ChatProvider cache first, then persisted cache)
        final cached = cp.getCachedUser(otherWallet);
        String? fallbackAvatar;
        if (cached != null && (cached.profileImageUrl ?? '').isNotEmpty) {
          fallbackAvatar = cached.profileImageUrl!;
        } else {
          try {
            final pre = cp.getPreloadedProfileMapsForConversation(
              c.id,
            );
            final avatars = (pre['avatars'] as Map<String, String?>?) ?? {};
            if (avatars.containsKey(otherWallet)) {
              fallbackAvatar = avatars[otherWallet];
            }
          } catch (_) {
            // Invalid preloaded avatars leave the safe widget fallback in place.
          }
          // As a last-resort, check persisted UserService cache synchronously
          if (fallbackAvatar == null || fallbackAvatar.isEmpty) {
            final persisted = UserService.getCachedUser(
              otherWallet,
            );
            if (persisted != null &&
                (persisted.profileImageUrl ?? '').isNotEmpty) {
              fallbackAvatar = persisted.profileImageUrl;
            }
          }
        }
        // Prefer any explicit avatar; do not fabricate a placeholder
        // here; AvatarWidget will render a safe fallback.
        final effectiveFallbackAvatar = _normalizeAvatarUrl(fallbackAvatar);
        final sanitizedFallback = _isFabricatedAvatar(
          effectiveFallbackAvatar,
          otherWallet,
        )
            ? null
            : effectiveFallbackAvatar;
        final isLoading = (otherWallet.isNotEmpty &&
            cp.getCachedUser(otherWallet) == null &&
            UserService.getCachedUser(otherWallet) == null &&
            (_conversationAvatars[c.id] == null ||
                _conversationAvatars[c.id]!.isEmpty));
        leading = KubusIdentityAvatar(
          avatarUrl: sanitizedFallback,
          wallet: otherWallet,
          subjectId: _counterpartAccountId(c),
          radius: 27.5,
          cornerRadiusFactor: 0,
          isLoading: isLoading,
          allowFabricatedFallback: false,
          enableProfileNavigation: false,
        );
      } else {
        leading = _defaultPicture(c);
      }
      // If we still don't have avatar/name, try to proactively load members for this conversation
    }
    if ((avatar == null || avatar.isEmpty) &&
        !_pendingMemberLoads.contains(c.id)) {
      _ensureConversationMembersLoaded(c.id);
    }
    // Determine title preferring conversation title, then cached user name for direct chats, then precomputed conversation name
    String titleText = c.title ?? '';
    if (titleText.isEmpty) {
      var nameless = false;
      if (!c.isGroup) {
        final fallbackWallet = (_convToWalletList[c.id] != null &&
                _convToWalletList[c.id]!.isNotEmpty)
            ? _convToWalletList[c.id]!.first
            : '';
        final cached = (fallbackWallet.isNotEmpty)
            ? cp.getCachedUser(fallbackWallet)
            : null;
        // A placeholder such as "Unknown artist" is not a name.
        for (final known in <String?>[
          cached?.name,
          UserService.getCachedUser(fallbackWallet)?.name,
          _conversationNames[c.id],
        ]) {
          if ((known ?? '').isEmpty) continue;
          titleText = CreatorDisplayFormat.normalizeDisplayName(known);
          nameless = titleText.isEmpty;
          if (!nameless) break;
        }
      }
      if (titleText.isEmpty) {
        titleText = c.isGroup
            ? l10n.messagesFallbackGroupTitle
            : nameless
                ? l10n.collabUnknownSender
                : l10n.messagesFallbackConversationTitle;
      }
    }
    // An address is never a name.
    if (!c.isGroup &&
        <String>[...memberWallets, ...c.memberWallets]
            .any((wallet) => WalletUtils.equals(wallet, titleText))) {
      titleText = l10n.collabUnknownSender;
    }
    Widget titleWidget;
    if ((titleText.isEmpty ||
            titleText == l10n.messagesFallbackConversationTitle) &&
        _convToWalletList[c.id]?.isNotEmpty == true) {
      final first = memberWallets.isNotEmpty ? memberWallets.first : '';
      final cached = cp.getCachedUser(first);
      if (cached == null &&
          (_conversationNames[c.id] == null ||
              _conversationNames[c.id]!.isEmpty)) {
        titleWidget = const Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            height: 16,
            width: 120,
            child: InlineLoading(
              expand: true,
              borderRadius: BorderRadius.zero,
              tileSize: 6.0,
            ),
          ),
        );
      } else {
        titleWidget = KubusFamilyBrandText(
          titleText.isNotEmpty
              ? titleText
              : l10n.messagesFallbackConversationTitle,
        );
      }
    } else {
      titleWidget = KubusFamilyBrandText(titleText);
    }
    return InboxRow(
      id: c.id,
      picture: leading,
      name: titleWidget,
      preview: matched ?? c.lastMessage ?? '',
      time:
          c.lastMessageAt == null ? null : inboxTime(context, c.lastMessageAt!),
      unreadCount: cp.unreadCounts[c.id] ?? 0,
      selected: wide && selected,
      showRule: showRule,
      status: !c.isGroup && otherWallet.isNotEmpty
          ? UserActivityStatusLine(
              walletAddress: otherWallet,
              textStyle: KubusFamilyType.of(context).small,
            )
          : null,
      onTap: () => unawaited(_openRow(cp, c, wide: wide)),
    );
  }

  Future<void> _openRow(
    ChatProvider cp,
    Conversation c, {
    required bool wide,
  }) async {
    // Ensure member avatars/names are preloaded into ChatProvider cache; give a short timeout so navigation flows fast
    List<String> wallets = [];
    try {
      await _ensureConversationMembersLoaded(
        c.id,
      ).timeout(const Duration(milliseconds: 700));
      wallets = _convToWalletList[c.id] ?? [];
    } catch (_) {
      wallets = _convToWalletList[c.id] ?? [];
    }
    // Capture context-friendly variables before any more async awaits
    // keep reference of provider 'cp' in closure if needed (no-op)
    // Build preloaded maps for avatars and display names from cached users and our screen-level caches
    final Map<String, String?> preAvatars = {};
    final Map<String, String?> preNames = {};
    for (final w in wallets) {
      final cached = cp.getCachedUser(w);
      if (cached != null) {
        if (cached.profileImageUrl != null &&
            cached.profileImageUrl!.isNotEmpty) {
          preAvatars[w] = cached.profileImageUrl;
        }
        if (cached.name.isNotEmpty) {
          preNames[w] = cached.name;
        }
      }
      // also allow our screen-level maps as fallback
      if (!preAvatars.containsKey(w) &&
          (_conversationAvatars[c.id] ?? '').isNotEmpty) {
        preAvatars[w] = _conversationAvatars[c.id];
      }
      if (!preNames.containsKey(w) &&
          (_conversationNames[c.id] ?? '').isNotEmpty) {
        preNames[w] = _conversationNames[c.id];
      }
      if (!preAvatars.containsKey(w)) {
        final cachedAvatar = _cacheProvider.getAvatar(w);
        if ((cachedAvatar ?? '').isNotEmpty) {
          preAvatars[w] = cachedAvatar;
        }
      }
      if (!preNames.containsKey(w)) {
        final cachedName = _cacheProvider.getDisplayName(w);
        if ((cachedName ?? '').isNotEmpty) {
          preNames[w] = cachedName;
        }
      }
    }
    // Defensive preloads: ensure we don't pass an empty members list (which blocks
    // ConversationScreen from falling back to provider-level preloads). If wallets
    // is empty, try provider preloads or cached conv-to-wallet list. Also ensure
    // avatar/name entries exist for the primary member when possible.
    if (!mounted) return;
    List<String>? finalMembers = wallets.isNotEmpty ? wallets : null;
    if (finalMembers == null) {
      try {
        final p = cp.getPreloadedProfileMapsForConversation(
          c.id,
        );
        final inferred =
            (p['members'] as List<dynamic>?)?.cast<String>() ?? <String>[];
        if (inferred.isNotEmpty) {
          finalMembers = inferred;
        }
      } catch (_) {
        // Missing preloaded membership lets ConversationScreen use its provider cache.
      }
    }
    // As last-resort, try screen-level conv->wallet mapping
    if ((finalMembers == null || finalMembers.isEmpty) &&
        (_convToWalletList[c.id]?.isNotEmpty ?? false)) {
      finalMembers = List<String>.from(
        _convToWalletList[c.id]!,
      );
    }

    // Ensure avatars/names include an entry for the primary member when available
    if (finalMembers != null && finalMembers.isNotEmpty) {
      final primary = finalMembers.first;
      if (!preAvatars.containsKey(primary) ||
          (preAvatars[primary] == null || preAvatars[primary]!.isEmpty)) {
        // prefer ChatProvider cache, then our screen-level avatar cache
        final cached = cp.getCachedUser(primary);
        if (cached != null && (cached.profileImageUrl ?? '').isNotEmpty) {
          preAvatars[primary] = cached.profileImageUrl;
        } else if ((_conversationAvatars[c.id] ?? '').isNotEmpty) {
          preAvatars[primary] ??= _conversationAvatars[c.id];
        }
      }
      if (!preNames.containsKey(primary) ||
          (preNames[primary] == null || preNames[primary]!.isEmpty)) {
        final cached = cp.getCachedUser(primary);
        if (cached != null && cached.name.isNotEmpty) {
          preNames[primary] = cached.name;
        } else if ((_conversationNames[c.id] ?? '').isNotEmpty) {
          preNames[primary] ??= _conversationNames[c.id];
        }
      }
    }

    if (!mounted) return;
    if (wide || MediaQuery.sizeOf(context).width >= _inPlaceFrom) {
      _showThread(c.id);
      return;
    }
    ConversationNavigator.openConversationWithPreload(
      context,
      c,
      preloadedMembers: finalMembers,
      preloadedAvatars: preAvatars.isNotEmpty ? preAvatars : null,
      preloadedDisplayNames: preNames.isNotEmpty ? preNames : null,
    );
  }

  // Proactively fetch members and resolve avatars/names for a single conversation row.
  Future<void> _ensureConversationMembersLoaded(String conversationId) async {
    _syncAccountCacheScope();
    final cacheScope = _cacheScope;
    final pendingKey = '$_cacheEpoch:$conversationId';
    if (_pendingMemberLoads.contains(pendingKey)) return;
    _pendingMemberLoads.add(pendingKey);
    try {
      final mbrs = await _chatProvider.fetchMembers(conversationId);
      if (!mounted || !cacheScope.isCurrent) return;

      final profile = Provider.of<ProfileProvider>(context, listen: false);
      final myWallet = WalletUtils.normalize(
        profile.currentUser?.walletAddress,
      );
      final wallets = (mbrs as List)
          .map((entry) => _resolveMemberWallet(entry))
          .where((w) => w.isNotEmpty && !WalletUtils.equals(w, myWallet))
          .toList();
      if (wallets.isEmpty) return;
      // What the row is drawn from: without a change there is nothing to draw
      // again, and drawing again would ask again.
      String drawn() => <Object?>[
            _conversationAvatars[conversationId],
            _conversationNames[conversationId],
            _convToWalletList[conversationId]?.join(','),
            for (final w in wallets)
              _chatProvider.getCachedUser(w) != null ||
                  UserService.getCachedUser(w) != null,
          ].join('|');
      final before = drawn();
      _setConversationMembers(conversationId, wallets);
      for (final wallet in wallets) {
        _hydrateConversationFromCache(conversationId, wallet);
      }
      try {
        // Prefer cached user profiles from ChatProvider to avoid duplicate network calls
        User? cachedUser;
        for (final w in wallets) {
          final cu = _chatProvider.getCachedUser(w);
          if (cu != null) {
            cachedUser = cu;
            break;
          }
        }
        if (cachedUser != null) {
          final avatar = cachedUser.profileImageUrl ?? '';
          final currentAvatar = _conversationAvatars[conversationId];
          final currentName = _conversationNames[conversationId];
          final shouldReplaceAvatar =
              (currentAvatar == null || currentAvatar.isEmpty);
          if (shouldReplaceAvatar && avatar.isNotEmpty) {
            _storeConversationAvatar(
              conversationId,
              avatar,
              walletHint: cachedUser.id,
            );
          }
          final shouldReplaceName = (currentName == null ||
              currentName.isEmpty ||
              WalletUtils.equals(currentName, cachedUser.id));
          if (shouldReplaceName) {
            _conversationNames[conversationId] =
                cachedUser.name.isNotEmpty ? cachedUser.name : cachedUser.id;
          }
          _persistWalletProfile(
            cachedUser.id,
            avatar: avatar,
            displayName: cachedUser.name,
            scope: cacheScope,
          );
        } else {
          final users = await _chatProvider.readProfiles(wallets);
          if (!mounted || !cacheScope.isCurrent) return;
          try {
            EventBus().emitProfilesUpdated(users);
          } catch (_) {
            // Fetched profiles are already applied; this event only informs listeners.
          }
          if (users.isNotEmpty) {
            final u = users.firstWhere(
              (x) => wallets.contains(x.id),
              orElse: () => users.first,
            );
            final avatar = u.profileImageUrl ?? '';
            final currentAvatar = _conversationAvatars[conversationId];
            final currentName = _conversationNames[conversationId];
            final shouldReplaceAvatar =
                (currentAvatar == null || currentAvatar.isEmpty);
            if (shouldReplaceAvatar && avatar.isNotEmpty) {
              _storeConversationAvatar(
                conversationId,
                avatar,
                walletHint: u.id,
              );
            }
            final shouldReplaceName = (currentName == null ||
                currentName.isEmpty ||
                WalletUtils.equals(currentName, u.id));
            if (shouldReplaceName) {
              _conversationNames[conversationId] =
                  u.name.isNotEmpty ? u.name : u.id;
            }
            _persistWalletProfile(u.id,
                avatar: avatar, displayName: u.name, scope: cacheScope);
            debugPrint(
              'MessagesScreen: loaded members for $conversationId -> name=${_conversationNames[conversationId]}, avatar=${_conversationAvatars[conversationId]}',
            );
          }
        }
      } catch (e) {
        // Best effort: leave the fallback null so AvatarWidget shows a safe
        // placeholder instead of a fabricated avatar.
      }
      if (mounted && drawn() != before) setState(() {});
    } catch (e) {
      debugPrint(
        'MessagesScreen: _ensureConversationMembersLoaded failed for $conversationId: $e',
      );
    } finally {
      _pendingMemberLoads.remove(pendingKey);
    }
  }

  void _hydrateConversationFromCache(String conversationId, String wallet) {
    final normalizedWallet = WalletUtils.normalize(wallet);
    if (normalizedWallet.isEmpty) return;
    final cachedAvatar = _cacheProvider.getAvatar(normalizedWallet);
    if ((cachedAvatar ?? '').isNotEmpty &&
        ((_conversationAvatars[conversationId] ?? '').isEmpty)) {
      _storeConversationAvatar(
        conversationId,
        cachedAvatar,
        walletHint: normalizedWallet,
      );
    }
    final cachedName = _cacheProvider.getDisplayName(normalizedWallet);
    if ((cachedName ?? '').isNotEmpty &&
        ((_conversationNames[conversationId] ?? '').isEmpty ||
            WalletUtils.equals(
              _conversationNames[conversationId],
              normalizedWallet,
            ))) {
      _conversationNames[conversationId] = cachedName;
    }
  }

  void _persistWalletProfile(
    String wallet, {
    required AccountCacheScope scope,
    String? avatar,
    String? displayName,
  }) {
    final normalizedWallet = WalletUtils.normalize(wallet);
    if (normalizedWallet.isEmpty) return;
    final avatarPayload = <String, String?>{};
    final namePayload = <String, String?>{};
    if ((avatar ?? '').trim().isNotEmpty) {
      avatarPayload[normalizedWallet] = avatar!.trim();
    }
    if ((displayName ?? '').trim().isNotEmpty) {
      namePayload[normalizedWallet] = displayName!.trim();
    }
    if (avatarPayload.isEmpty && namePayload.isEmpty) return;
    unawaited(
      _cacheProvider.mergeProfiles(
        scope: scope,
        avatars: avatarPayload.isEmpty ? null : avatarPayload,
        displayNames: namePayload.isEmpty ? null : namePayload,
      ),
    );
  }

  @override
  void dispose() {
    _hold();
    _backEntry = null;
    PublicEntryNavigation.instance.releasePageAddress(_addressClaim);
    try {
      _chatProvider.removeListener(_onChatProviderChanged);
    } catch (_) {
      // Listener removal is safe when ChatProvider has already been disposed.
    }
    _search.dispose();
    super.dispose();
  }
}

/// What a covered Messages page takes up again, for the same account only.
class _Covered {
  const _Covered({
    required this.page,
    required this.scope,
    required this.selected,
    required this.open,
    required this.listPlace,
    required this.knownIds,
    required this.unsaidRemovals,
    required this.openedInitial,
  });

  final Widget page;
  final AccountCacheScope scope;
  final String? selected;
  final bool open;
  final PageStorageBucket listPlace;
  final Set<String> knownIds;
  final Set<String> unsaidRemovals;
  final String? openedInitial;
}

class _CreateConversationDialog extends StatefulWidget {
  @override
  State<StatefulWidget> createState() => _CreateConversationDialogState();
}

class _CreateConversationDialogState extends State<_CreateConversationDialog> {
  final _members = TextEditingController();
  final _title = TextEditingController();
  final BackendApiService _api = BackendApiService();
  final List<String> _memberList = [];

  /// What a chosen member is called; an address is never shown for one.
  final Map<String, String> _memberLabels = {};
  String? _avatarName;
  final List<Map<String, dynamic>> _memberSuggestions = [];
  Uint8List? _avatarBytes;
  bool _isGroup = false;
  bool _isCreating = false;
  int _createGeneration = 0;

  @override
  void initState() {
    super.initState();
    // The button follows what is typed.
    _members.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _members.dispose();
    _title.dispose();
    super.dispose();
  }

  /// Why the last try failed. A notice would lie behind the dialog.
  String? _failure;
  final GlobalKey _failureKey = GlobalKey();

  Future<void> _create() async {
    if (_isCreating || !_hasMember) return;
    final isGroup = _isGroup;
    final title = isGroup ? _title.text : '';
    final manualMembers = _members.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final members = <String>[..._memberList, ...manualMembers];
    final avatarBytes = isGroup ? _avatarBytes : null;
    _createGeneration++;
    final cacheScope = AccountCacheScope.capture();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final route = ModalRoute.of(context);
    // Still on screen: a dialog on its way out takes no line and no pop.
    bool open() => mounted && (route?.isActive ?? true);
    void say(String text) {
      if (open()) {
        setState(() => _failure = text);
        // On a low window the fields fill the dialog: bring the reason up.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final line = _failureKey.currentContext;
          if (line == null || !line.mounted) return;
          unawaited(Scrollable.ensureVisible(line,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
        });
      } else {
        messenger.showKubusSnackBar(SnackBar(content: Text(text)));
      }
    }

    setState(() {
      _isCreating = true;
      _failure = null;
    });
    try {
      final cp = Provider.of<ChatProvider>(context, listen: false);
      final outcome = await cp.createConversationOutcome(
        title,
        isGroup,
        members,
      );
      if (!cacheScope.isCurrent) return;
      if (outcome.recipientUnavailable) {
        // Neutral: the dialog stays open and the reason is not
        // shown.
        say(l10n.messagingRecipientUnavailableToast);
        return;
      }
      final res = outcome.conversation;
      if (res == null) {
        say(l10n.commonActionFailedToast);
        return;
      }
      if (!open()) return;

      if (avatarBytes != null) {
        final uploaded = await uploadCreatedConversationAvatarWithRetry(
          chatProvider: cp,
          conversationId: res.id,
          bytes: avatarBytes,
          filename: 'group_avatar.png',
          contentType: 'image/png',
        );
        if (!mounted || !cacheScope.isCurrent) return;
        if (!uploaded) {
          messenger.showKubusSnackBar(
            SnackBar(
              content: Text(
                l10n.messagesUpdateAvatarFailedToast,
              ),
            ),
          );
        }
      }
      if (!open() || !cacheScope.isCurrent) return;
      navigator.pop(res);
    } catch (error) {
      if (cacheScope.isCurrent) say(l10n.commonActionFailedToast);
      debugPrint(
        'CreateConversationDialog: create failed: $error',
      );
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  bool get _hasMember =>
      _memberList.isNotEmpty ||
      _members.text.split(',').any((entry) => entry.trim().isNotEmpty);

  Future<void> _search(String v) async {
    if (v.trim().isEmpty) {
      setState(() => _memberSuggestions.clear());
      return;
    }
    try {
      final resp = await _api.search(
        query: v.trim(),
        type: 'profiles',
        limit: 6,
      );
      final list = <Map<String, dynamic>>[];
      if (resp['success'] == true) {
        // search may return results in different shapes; handle both
        if (resp['results'] is Map<String, dynamic>) {
          final data = resp['results'] as Map<String, dynamic>;
          final profiles = (data['profiles'] as List<dynamic>?) ??
              (data['results'] as List<dynamic>?) ??
              [];
          for (final d in profiles) {
            try {
              list.add(d as Map<String, dynamic>);
            } catch (_) {
              // Skip malformed profile rows and retain the other results.
            }
          }
        } else if (resp['data'] is List) {
          for (final d in resp['data']) {
            try {
              list.add(d as Map<String, dynamic>);
            } catch (_) {
              // Skip malformed profile rows and retain the other results.
            }
          }
        } else if (resp['data'] is Map<String, dynamic>) {
          final data = resp['data'] as Map<String, dynamic>;
          final profiles = (data['profiles'] as List<dynamic>?) ?? [];
          for (final d in profiles) {
            try {
              list.add(d as Map<String, dynamic>);
            } catch (_) {
              // Skip malformed profile rows and retain the other results.
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _memberSuggestions.clear();
        _memberSuggestions.addAll(list);
      });
    } catch (e) {
      debugPrint(
        'CreateConversationDialog: profile search error: $e',
      );
    }
  }

  Future<void> _pickAvatar() async {
    final generation = _createGeneration;
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (!mounted || generation != _createGeneration || _isCreating) return;
      if (result?.files.isNotEmpty ?? false) {
        final file = result!.files.first;
        setState(() {
          _avatarBytes = file.bytes;
          _avatarName = file.name;
        });
      }
    } catch (e) {
      debugPrint('CreateConversationDialog: avatar pick error: $e');
    }
  }

  Widget _suggestion(Map<String, dynamic> s) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final username = (s['username'] ?? '').toString();
    final display =
        (s['displayName'] ?? s['display_name'] ?? '').toString().trim();
    final handle = ProfileHandle.normalize(username);
    final name = display.isNotEmpty ? display : handle ?? l10n.commonUser;
    final avatar = (s['avatar'] ?? s['avatar_url'] ?? '').toString();
    // Prefer the wallet, then the account UUID of a walletless account, then
    // the username.
    final walletAddr =
        (s['wallet_address'] ?? s['wallet'] ?? s['walletAddress'])
                ?.toString() ??
            '';
    final accountUserId =
        ((s['userId'] ?? s['user_id'])?.toString() ?? '').trim();
    final addValue = walletAddr.isNotEmpty
        ? walletAddr
        : (WalletUtils.isAccountUuid(accountUserId) ? accountUserId : username);
    return InkWell(
      onTap: () {
        if (addValue.isEmpty) return;
        setState(() {
          _memberList.add(addValue);
          _memberLabels[addValue] = name;
          _members.clear();
          _memberSuggestions.clear();
        });
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Row(
          children: [
            KubusIdentityAvatar(
              avatarUrl: avatar.isEmpty ? null : avatar,
              wallet: walletAddr.isNotEmpty ? walletAddr : username,
              subjectId: accountUserId,
              radius: 24,
              allowFabricatedFallback: false,
              enableProfileNavigation: false,
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.rowTitle),
                  if (handle != null && handle != name)
                    Text(handle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.small),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _fields({required bool showSubmit}) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final decoration = messageFieldDecoration(context);
    final canSubmit = !_isCreating && _hasMember;
    final submitLabel =
        _isGroup ? l10n.messagesCreateGroup : l10n.messagesStartConversation;
    Widget field(String label, Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s21),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CreatorLabel(label),
                const SizedBox(height: KubusSpace.s8),
                child,
              ],
            ),
          ),
        );

    return [
      KubusInputsWhileBusy(
        busy: _isCreating,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field(
              l10n.messagesToLabel,
              TextField(
                key: const Key('new_members'),
                controller: _members,
                decoration: decoration.copyWith(
                  hintText: l10n.messagesToHint,
                  hintMaxLines: 2,
                ),
                style: type.body,
                onChanged: (v) => unawaited(_search(v)),
              ),
            ),
            if (_memberList.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                child: Wrap(
                  spacing: KubusSpace.s13,
                  runSpacing: KubusSpace.s8,
                  children: [
                    for (final member in _memberList)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(_memberLabels[member] ?? member,
                                style: type.body),
                          ),
                          IconButton(
                            tooltip: l10n.commonRemove,
                            onPressed: () =>
                                setState(() => _memberList.remove(member)),
                            constraints: const BoxConstraints.tightFor(
                              width: 48,
                              height: 48,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const KubusIcon(KubusGlyph.close, size: 18),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            for (final suggestion in _memberSuggestions)
              _suggestion(suggestion),
            if (_isGroup) ...[
              field(
                l10n.messagesCreateConversationTitleOptionalLabel,
                TextField(
                  key: const Key('new_title'),
                  controller: _title,
                  decoration: decoration,
                  style: type.body,
                ),
              ),
              field(
                l10n.messagesCreateConversationGroupAvatarOptionalLabel,
                InkWell(
                  key: const Key('new_avatar'),
                  onTap: () => unawaited(_pickAvatar()),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.ink, width: 2),
                    ),
                    child: Row(
                      children: [
                        if (_avatarBytes != null) ...[
                          Image.memory(_avatarBytes!,
                              width: 34, height: 34, fit: BoxFit.cover),
                          const SizedBox(width: KubusSpace.s13),
                        ],
                        Expanded(
                          child: Text(
                            _avatarName ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.body,
                          ),
                        ),
                        KubusIcon(KubusGlyph.upload, color: colors.ink),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            MergeSemantics(
              child: InkWell(
                onTap: () => setState(() => _isGroup = !_isGroup),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(l10n.messagesCreateConversationIsGroupLabel,
                            style: type.control),
                      ),
                      Semantics(
                        key: const Key('new_group_box'),
                        checked: _isGroup,
                        child: KubusCheckSquare(
                          value: _isGroup,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      if (showSubmit) const SizedBox(height: KubusSpace.s34),
      if (_failure case final failure?) ...[
        if (!showSubmit) const SizedBox(height: KubusSpace.s21),
        CreatorProblem(failure, key: _failureKey),
        if (showSubmit) const SizedBox(height: KubusSpace.s13),
      ],
      if (showSubmit)
        Semantics(
          key: const Key('new_submit'),
          container: true,
          hint: _hasMember ? null : l10n.messagesNeedsMember,
          child: SizedBox(
            width: double.infinity,
            // The same button as in the window of a wide screen.
            child: KubusSquareButton(
              label: submitLabel,
              minHeight: 55,
              onPressed: canSubmit ? () => unawaited(_create()) : null,
            ),
          ),
        ),
    ];
  }

  /// A full page on a phone, a plain square sheet of fields on a wider screen.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final width = MediaQuery.sizeOf(context).width;
    if (width < 600) {
      final fields = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _fields(showSubmit: true),
      );
      // "New message" where its squares stay 8 px or more, else "New".
      final ramp = KubusSquareTitle.rampOf(
        context,
        l10n.messagesNewTitle,
        slant: KubusSlant.rising,
        room: width - 2 * KubusGrid.forWidth(width).gutter,
      );
      return Dialog.fullscreen(
        backgroundColor: colors.ground,
        child: KubusPage(
          title: ramp != null && ramp.square >= 8
              ? l10n.messagesNewTitle
              : l10n.messagesNewTitleShort,
          place: KubusPlace.community,
          island: false,
          onBack: () => Navigator.of(context).pop(),
          slivers: [SliverToBoxAdapter(child: fields)],
        ),
      );
    }
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _fields(showSubmit: false),
    );
    final canSubmit = !_isCreating && _hasMember;
    final submitLabel =
        _isGroup ? l10n.messagesCreateGroup : l10n.messagesStartConversation;
    return KubusAlertDialog(
      title: Text(l10n.messagesNewTitle),
      content: fields,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        Semantics(
          key: const Key('new_submit'),
          container: true,
          hint: _hasMember ? null : l10n.messagesNeedsMember,
          child: FilledButton(
            onPressed: canSubmit ? () => unawaited(_create()) : null,
            style: FilledButton.styleFrom(minimumSize: const Size(44, 55)),
            child: Text(submitLabel),
          ),
        ),
      ],
    );
  }
}
