part of 'chat_provider.dart';

/// Reads that failed, by conversation or person, with the time and how often in
/// a row. Until the pause is over, a page that is only drawn again does not ask
/// again. The provider drops all of it with the session.
class _ReadFailures {
  final Map<String, ({DateTime at, int count})> _failed =
      <String, ({DateTime at, int count})>{};

  bool waits(String key, DateTime now) {
    final failure = _failed[key];
    if (failure == null) return false;
    // 30 s, 60, 120, 240, then five minutes.
    final seconds = failure.count >= 5 ? 300 : 30 << (failure.count - 1);
    return now.difference(failure.at) <= Duration(seconds: seconds);
  }

  void failed(String key, DateTime now) =>
      _failed[key] = (at: now, count: (_failed[key]?.count ?? 0) + 1);

  void clear(String key) => _failed.remove(key);

  void reset() => _failed.clear();
}

Future<List<Map<String, dynamic>>> _chatProviderFetchMembers(
  ChatProvider provider,
  String conversationId, {
  bool force = false,
}) async {
  List<Map<String, dynamic>> kept() {
    final list = provider._membersCache[conversationId]?['result'];
    return list is List
        ? list.cast<Map<String, dynamic>>()
        : <Map<String, dynamic>>[];
  }

  final now = provider.clock();
  if (!force) {
    final cache = provider._membersCache[conversationId];
    final ts = cache?['ts'] as int? ?? 0;
    if (cache != null && now.millisecondsSinceEpoch - ts < 30000) return kept();
    if (provider._memberFailures.waits(conversationId, now)) return kept();
  }

  final pending = provider._membersRequests[conversationId];
  if (pending != null) {
    // One request for everyone who asks while it is on its way.
    try {
      return await pending;
    } catch (_) {
      if (force) rethrow;
      return kept();
    }
  }

  final generation = provider._sessionGeneration;
  final completer = provider._api.fetchConversationMembers(conversationId).then(
    (resp) {
      // Members fetched for a previous session/account are neither cached nor returned.
      if (generation != provider._sessionGeneration) {
        return <Map<String, dynamic>>[];
      }
      if (resp['success'] == true) {
        provider._memberFailures.clear(conversationId);
        final list = (resp['data'] as List<dynamic>?) ?? [];
        provider._cacheMembers(
          conversationId,
          list,
          timestampMs: provider.clock().millisecondsSinceEpoch,
        );
        debugPrint(
            'ChatProvider: cached ${list.length} members for conversation $conversationId');
        try {
          provider._safeNotifyListeners();
        } catch (_) {
          // Cached members remain available when a disposed listener rejects notification.
        }
        try {
          final wallets = <String>[];
          for (final m in list) {
            final wallet = ((m['wallet_address'] ??
                        m['wallet'] ??
                        m['walletAddress'] ??
                        m['id'])
                    ?.toString() ??
                '');
            if (wallet.isNotEmpty) wallets.add(wallet);
          }
          if (wallets.isNotEmpty) {
            provider._prefetchUsersForWallets(wallets);
          }
        } catch (e) {
          debugPrint(
              'ChatProvider: prefetch profiles after fetchMembers failed: $e');
        }
        return list.map((e) => e as Map<String, dynamic>).toList();
      }

      // A failed read is not an empty group: nothing is cached.
      throw StateError('members were not read');
    },
  ).catchError((Object error) {
    if (generation == provider._sessionGeneration) {
      provider._memberFailures.failed(conversationId, provider.clock());
    }
    throw error;
  }).whenComplete(() {
    // A block body: an arrow would return the removed future itself, and
    // whenComplete waits on any future its action returns, so it never ends.
    provider._membersRequests.remove(conversationId);
  });

  provider._membersRequests[conversationId] = completer;
  try {
    return await completer;
  } catch (_) {
    // A forced read is asked for by a person: they are told.
    if (force) rethrow;
    return kept();
  }
}

Future<void> _chatProviderPrefetchUsersForWallets(
  ChatProvider provider,
  List<String> wallets,
) async {
  try {
    debugPrint(
        'ChatProvider._prefetchUsersForWallets: wallets=${wallets.length}');
    final uniq = wallets.where((w) => w.isNotEmpty).toSet().toList();
    if (uniq.isEmpty) return;
    final generation = provider._sessionGeneration;
    final users = await provider.readProfiles(uniq);
    if (generation != provider._sessionGeneration) return;
    final updated = <String>[];
    for (final u in users) {
      if (u.id.isNotEmpty) {
        provider._cacheUser(u);
        updated.add(u.id);
      }
    }
    if (updated.isNotEmpty) {
      debugPrint(
          'ChatProvider._prefetchUsersForWallets: updated users=${updated.length}, sample=${updated.take(6).toList()}');
    }
    try {
      UserService.setUsersInCache(users);
    } catch (_) {
      // The provider cache still holds these profiles if the shared cache is unavailable.
    }
    try {
      provider._safeNotifyListeners(force: true);
    } catch (_) {
      // Profile prefetch is best effort; the caller can still render the provider cache.
    }
  } catch (e) {
    debugPrint('ChatProvider._prefetchUsersForWallets failed: $e');
  }
}

/// Loads the profiles of walletless participants by their account UUID. A
/// profile fetched this way is cached like a wallet profile.
Future<void> _chatProviderPrefetchUsersForAccountIds(
  ChatProvider provider,
  List<String> accountIds,
) async {
  try {
    final uniq = accountIds
        .where((id) => WalletUtils.isAccountUuid(id))
        .toSet()
        .toList();
    if (uniq.isEmpty) return;
    final generation = provider._sessionGeneration;
    final loaded = await Future.wait(
      uniq.map(
        (id) => UserService.getUserById(id).catchError((_) => null),
      ),
    );
    if (generation != provider._sessionGeneration) return;
    for (final user in loaded) {
      if (user != null && user.id.isNotEmpty) {
        provider._cacheUser(user);
      }
    }
    try {
      provider._safeNotifyListeners(force: true);
    } catch (_) {
      // The provider cache still holds these profiles if listeners cannot be notified.
    }
  } catch (e) {
    debugPrint('ChatProvider._prefetchUsersForAccountIds failed: $e');
  }
}

void _chatProviderMergeUserCache(
  ChatProvider provider,
  List<User> users,
) {
  final updated = <String>[];
  for (final u in users) {
    if (u.id.isNotEmpty) {
      provider._cacheUser(u);
      updated.add(u.id);
    }
  }
  if (updated.isNotEmpty) {
    debugPrint(
        'ChatProvider.mergeUserCache: updated ${updated.length} users, sample=${updated.take(5).toList()}');
    try {
      provider._safeNotifyListeners();
    } catch (_) {
      // The provider cache remains usable if listeners cannot be notified.
    }
    try {
      UserService.setUsersInCache(users);
    } catch (_) {
      // This shared-cache write is secondary to the provider's own cache.
    }
  }
}

/// Profiles by wallet, leaving out those that were just asked for in vain.
Future<List<User>> _chatProviderReadProfiles(
  ChatProvider provider,
  List<String> wallets,
) async {
  final now = provider.clock();
  final ask = wallets
      .where((w) => w.isNotEmpty && !provider._profileFailures.waits(w, now))
      .toList(growable: false);
  if (ask.isEmpty) return <User>[];
  // One request for everyone who asks for the same people meanwhile.
  final key = (ask.toList()..sort()).join(',');
  return provider._profileRequests[key] ??=
      _chatProviderAskProfiles(provider, ask).whenComplete(() {
    provider._profileRequests.remove(key);
  });
}

Future<List<User>> _chatProviderAskProfiles(
  ChatProvider provider,
  List<String> ask,
) async {
  final generation = provider._sessionGeneration;
  try {
    return await UserService.getUsersByWallets(ask);
  } finally {
    // A failed lookup answers with stand-ins and caches nothing.
    if (generation == provider._sessionGeneration) {
      for (final wallet in ask) {
        if (UserService.getCachedUser(wallet) == null) {
          provider._profileFailures.failed(wallet, provider.clock());
        } else {
          provider._profileFailures.clear(wallet);
        }
      }
    }
  }
}
