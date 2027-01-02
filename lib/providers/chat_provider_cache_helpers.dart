part of 'chat_provider.dart';

void _chatProviderCacheMessages(
  ChatProvider provider,
  String conversationId,
  List<ChatMessage> messages,
) {
  // Older pages the person asked for are not cut off under their reading place.
  final List<ChatMessage> trimmed;
  if (messages.length <= ChatProvider._maxMessagesPerConversation ||
      provider._olderPaged.contains(conversationId)) {
    trimmed = List<ChatMessage>.from(messages);
  } else {
    var confirmedCount = 0;
    trimmed = <ChatMessage>[];
    for (final message in messages) {
      final sendStatus = message.data?['sendStatus']?.toString();
      final isPending = message.id.startsWith('temp-') ||
          sendStatus == 'sending' ||
          sendStatus == 'failed';
      if (isPending ||
          confirmedCount < ChatProvider._maxMessagesPerConversation) {
        trimmed.add(message);
        if (!isPending) confirmedCount += 1;
      }
    }
  }
  provider._messages[conversationId] = trimmed;
  provider._messageCacheTouchMs[conversationId] =
      DateTime.now().millisecondsSinceEpoch;
  provider._pruneCacheMap<List<ChatMessage>>(
    provider._messages,
    provider._messageCacheTouchMs,
    ChatProvider._maxCachedMessageConversations,
    // An unsent message is only here, so its conversation is not dropped.
    keep: (id) =>
        id == provider._openConversationId ||
        (provider._messages[id]?.any((m) => m.id.startsWith('temp-')) ?? false),
  );
}

void _chatProviderTouchMessageCache(
  ChatProvider provider,
  String conversationId,
) {
  if (provider._messages.containsKey(conversationId)) {
    provider._messageCacheTouchMs[conversationId] =
        DateTime.now().millisecondsSinceEpoch;
  }
}

void _chatProviderCacheMembers(
  ChatProvider provider,
  String conversationId,
  List<dynamic> list, {
  required int timestampMs,
}) {
  provider._membersCache[conversationId] = {
    'result': list,
    'ts': timestampMs,
  };
  provider._membersCacheTouchMs[conversationId] = timestampMs;
  provider._pruneCacheMap<Map<String, dynamic>>(
    provider._membersCache,
    provider._membersCacheTouchMs,
    ChatProvider._maxCachedMemberLists,
  );
}

void _chatProviderCacheUser(ChatProvider provider, User user) {
  if (user.id.isEmpty) return;
  provider._userCache[user.id] = user;
  provider._userCacheTouchMs[user.id] = DateTime.now().millisecondsSinceEpoch;
  provider._upsertUserParticipant(user);
  provider._pruneCacheMap<User>(
    provider._userCache,
    provider._userCacheTouchMs,
    ChatProvider._maxCachedUsers,
  );
}

void _chatProviderPruneCacheMap<T>(
  Map<String, T> cache,
  Map<String, int> touchMs,
  int maxEntries, {
  bool Function(String key)? keep,
}) {
  if (cache.length <= maxEntries) return;
  final entries = touchMs.entries.toList(growable: false)
    ..sort((a, b) => a.value.compareTo(b.value));
  for (final entry in entries) {
    if (cache.length <= maxEntries) break;
    if (keep?.call(entry.key) ?? false) continue;
    cache.remove(entry.key);
    touchMs.remove(entry.key);
  }
}

void _chatProviderResetSessionState(
  ChatProvider provider, {
  required String reason,
  required bool notify,
}) {
  // Invalidate every in-flight loader that belongs to the session being left.
  provider._sessionGeneration += 1;
  try {
    provider._pollTimer?.cancel();
    provider._pollTimer = null;
    provider._pollIntervalCurrent = null;
  } catch (_) {
    // Session reset continues if the polling timer was already inactive.
  }
  try {
    provider._subscriptionMonitorTimer?.cancel();
    provider._subscriptionMonitorTimer = null;
    provider._subscriptionMonitorIntervalCurrent = null;
  } catch (_) {
    // Session reset continues if the monitor timer was already inactive.
  }

  provider._openConversationEpoch += 1;
  provider._openConversationId = null;
  // Leave the session's personal rooms by wallet and by account UUID, and its
  // conversation rooms. A walletless session has only the UUID to leave.
  try {
    provider._socket.leaveAccountRooms(
      walletAddress: provider._socket.currentSubscribedWallet,
      accountId: provider._socketAccountId,
    );
  } catch (_) {
    // Session data is cleared even if the socket room already left.
  }
  // A same-account reset (wallet change, wallet clear, link session end) leaves
  // the rooms it joined but keeps the account: the next switch or sign-out must
  // still leave the account UUID room. Only a reset that ends the account, or
  // that may be for another one, forgets the id here. The next bind re-binds it.
  final keepsAccount = reason == 'walletChanged' ||
      reason == 'walletCleared' ||
      reason == 'accountLinkSessionEnded';
  if (!keepsAccount) provider._socketAccountId = '';

  // Remember the conversations being left so late socket events for them are
  // rejected by _isSocketEventForCurrentSession.
  provider._retiredSessionConversationIds
    ..addAll(provider._conversations.map((c) => c.id))
    ..addAll(provider._messages.keys);

  provider._currentWallet = null;
  provider._conversations = [];
  provider._inboxLoading = false;
  provider._inboxLoaded = false;
  provider._inboxFailure = null;
  provider._messages.clear();
  provider._threadFailures.clear();
  provider._olderCursors.clear();
  provider._olderPaged.clear();
  provider._olderLoading.clear();
  provider._olderFailed.clear();
  provider._drafts.clear();
  provider._removalNotices.clear();
  provider._removingIds.clear();
  provider._failedUploadIds.clear();
  provider._messageCacheTouchMs.clear();
  provider._unreadCounts.clear();
  provider._membersRequests.clear();
  provider._memberFailures.reset();
  provider._profileFailures.reset();
  provider._profileRequests.clear();
  provider._dropCounts.clear();
  provider._membersCache.clear();
  provider._membersCacheTouchMs.clear();
  provider._userCache.clear();
  provider._userCacheTouchMs.clear();
  provider._participantIdentityByKey.clear();
  provider._participantHydrationInFlight.clear();
  provider._participantIdentityRevision = 0;
  provider._lastUnauthorizedAt = null;
  provider._lastStateSignature = '';
  provider._lastTotalUnread = 0;

  if (kDebugMode) {
    debugPrint('ChatProvider: reset session state ($reason)');
  }
  if (notify) {
    provider._safeNotifyListeners(force: true);
  }
}
