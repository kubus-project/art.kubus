import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/wallet_utils.dart';
import 'account_identity.dart';
import 'backend_api_service.dart';

/// One account on the list: everything it is addressed by, and the name the
/// server gives it. An account the server does not know has no name.
class BlockedPerson {
  const BlockedPerson({required this.identities, this.name, this.blockedAt});

  factory BlockedPerson.fromServer(Map<dynamic, dynamic> entry) {
    final name = [entry['displayName'], entry['username']]
        .map((value) => (value ?? '').toString().trim())
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    return BlockedPerson(
      identities: <Object?>[entry['userId'], entry['walletAddress']]
          .map((id) => WalletUtils.canonical(id?.toString()))
          .where((id) => id.isNotEmpty)
          .toSet(),
      name: name.isEmpty ? null : name,
      blockedAt: DateTime.tryParse((entry['blockedAt'] ?? '').toString()),
    );
  }

  final Set<String> identities;
  final String? name;
  final DateTime? blockedAt;

  /// Only its id still names an account that is no longer active.
  String get reference => identities.firstWhere(WalletUtils.isAccountUuid,
      orElse: () => identities.first);
}

/// Block list for wallets/users, kept per account.
///
/// Blocking is a safety control, so a returning account keeps its blocks: each
/// signed-in account has its own stored set. A guest has no stored set, so a
/// guest's blocks last for the session only.
///
/// Signed in, the server owns the list and this device keeps a copy, so a feed
/// never waits for the network to know who is blocked.
class BlockListService extends ChangeNotifier {
  static final BlockListService _instance = BlockListService._internal();
  factory BlockListService() => _instance;

  BlockListService._internal() {
    AccountIdentity.addListener(_handleIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleIdentityChanged);
  }

  static const int _pageSize = 200;

  /// Present once this device's own blocks were handed to the server. It lists
  /// those the server knows no account for, which stay hidden here only.
  static const String _handedOverKey = 'blocked_wallets_handed_over_v1';

  final BackendApiService _api = BackendApiService();

  /// The account whose set is [_blocked]. Null until that set is loaded.
  String? _loadedFor;
  Set<String> _blocked = <String>{};
  String? _deviceCopyFor;

  /// The account whose server list was fully read.
  String? _serverListFor;
  String? _serverReadFor;
  Future<bool>? _serverRead;

  /// This device's own blocks on their way to the server.
  Future<List<String>>? _handingOver;

  /// Wallet and account id of each blocked account, as the server names them.
  List<BlockedPerson> _accounts = <BlockedPerson>[];
  int _changes = 0;

  /// The read in progress for [_pendingFor]. Concurrent first reads share it,
  /// so two of them cannot each hold a different copy of the same set.
  String? _pendingFor;
  Future<Set<String>>? _pendingLoad;
  Future<Set<String>> Function(String accountKey)? _readOverrideForTesting;
  int _identityGeneration = 0;

  /// Whether this account's block set has answered for the current identity.
  /// Readers that gate a public record can wait for this instead of briefly
  /// showing content that the account already blocked. A device without a copy
  /// of the list does not know it before the server has answered.
  bool get isLoadedForCurrent => _hasKnownListFor(AccountIdentity.accountKey);

  void _handleIdentityChanged() {
    _identityGeneration += 1;
    // The previous account's blocks leave memory now, before anything awaits.
    _loadedFor = null;
    _blocked = <String>{};
    _deviceCopyFor = null;
    _pendingFor = null;
    _pendingLoad = null;
    _serverListFor = null;
    _serverReadFor = null;
    _serverRead = null;
    _accounts = <BlockedPerson>[];
    // Load the new account's set straight away. A failed read is retried by
    // the next caller, so the error is not raised here.
    unawaited(_current().then<void>((_) {}, onError: (_) {}));
  }

  /// The set for the account signed in right now, with the key it belongs to.
  /// Loads it on first use, and again after the account changes.
  ///
  /// A device without a copy waits for the server's list, because an unread
  /// list must not look empty. A block or an unblock needs no list
  /// ([wholeList] false): it goes to the server even when reading fails.
  Future<({String key, Set<String> blocked})> _current({
    bool wholeList = true,
  }) async {
    final key = AccountIdentity.accountKey;
    final generation = _identityGeneration;
    if (_loadedFor == key) {
      var read = true;
      if (!wholeList || _deviceCopyFor == key) {
        unawaited(_ensureServerList(key));
      } else {
        read = await _ensureServerList(key);
      }
      // The answer belongs to an earlier sign-in: ask for the present one.
      if (generation != _identityGeneration) {
        return _current(wholeList: wholeList);
      }
      if (!read && !_hasKnownListFor(key)) {
        throw StateError('The block list did not load.');
      }
      return (key: key, blocked: _blocked);
    }
    if (key.isEmpty) {
      // A guest has no stored set: blocks made now last for this session.
      _loadedFor = key;
      _deviceCopyFor = key;
      _blocked = <String>{};
      return (key: key, blocked: _blocked);
    }
    final load = _pendingFor == key && _pendingLoad != null
        ? _pendingLoad!
        : _startLoad(key);
    final Set<String> loaded;
    try {
      loaded = await load;
    } catch (_) {
      // Forget the failed read so the next caller reads again.
      if (_pendingLoad == load) {
        _pendingFor = null;
        _pendingLoad = null;
      }
      rethrow;
    }
    // The account changed while this read was in flight: load the new one.
    if (AccountIdentity.accountKey != key || _pendingLoad != load) {
      return _current(wholeList: wholeList);
    }
    if (_loadedFor != key) {
      _loadedFor = key;
      _blocked = loaded;
    }
    var read = true;
    if (!wholeList || _deviceCopyFor == key) {
      unawaited(_ensureServerList(key));
    } else {
      read = await _ensureServerList(key);
    }
    if (generation != _identityGeneration) {
      return _current(wholeList: wholeList);
    }
    if (!read && !_hasKnownListFor(key)) {
      throw StateError('The block list did not load.');
    }
    return (key: key, blocked: _blocked);
  }

  bool _hasKnownListFor(String key) =>
      _loadedFor == key && (_deviceCopyFor == key || _serverListFor == key);

  /// Replaces the device copy with the account's list on the server. A read
  /// that failed is tried again by the next caller.
  Future<bool> _ensureServerList(String key) {
    if (key.isEmpty) return Future<bool>.value(true);
    if (_serverListFor == key) return Future<bool>.value(true);
    if (_readOverrideForTesting != null) {
      _serverListFor = key;
      return Future<bool>.value(true);
    }
    if (_serverReadFor == key && _serverRead != null) return _serverRead!;
    final read = _readServerList(key);
    _serverReadFor = key;
    _serverRead = read;
    unawaited(read.then<void>((_) {
      if (identical(_serverRead, read)) {
        _serverReadFor = null;
        _serverRead = null;
      }
    }));
    return read;
  }

  Future<bool> _readServerList(String key) async {
    final generation = _identityGeneration;
    bool isCurrent() =>
        generation == _identityGeneration && AccountIdentity.accountKey == key;
    try {
      final accounts = <BlockedPerson>[];
      late List<String> onlyHere;
      int changes;
      do {
        // A block made during the read may be missing from it: read again.
        changes = _changes;
        accounts.clear();
        final handingOver = _handOver(key, _blocked.toList(), generation);
        _handingOver = handingOver;
        try {
          onlyHere = await handingOver;
        } finally {
          if (identical(_handingOver, handingOver)) _handingOver = null;
        }
        if (!isCurrent()) return false;
        var hasMore = true;
        for (var offset = 0; hasMore; offset += _pageSize) {
          final page =
              await _api.getAccountBlocks(limit: _pageSize, offset: offset);
          if (!isCurrent()) return false;
          accounts.addAll((page['data'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map(BlockedPerson.fromServer)
              .where((person) => person.identities.isNotEmpty));
          hasMore = page['hasMore'] == true;
        }
        final serverIdentities =
            accounts.expand((person) => person.identities).toSet();
        final stillUnknown = onlyHere
            .where((identity) => !serverIdentities.contains(identity))
            .toList(growable: false);
        if (stillUnknown.length != onlyHere.length) {
          await _storeHandedOver(key, stillUnknown, generation);
          if (!isCurrent()) return false;
          onlyHere = stillUnknown;
        }
      } while (changes != _changes);
      if (!isCurrent()) return false;
      final before = _blocked;
      _accounts = accounts;
      _blocked = <String>{
        ...onlyHere,
        ...accounts.expand((person) => person.identities)
      };
      if (!setEquals(before, _blocked)) notifyListeners();
      if (!isCurrent()) return false;
      // The server list is known even if storing this device's copy fails.
      _serverListFor = key;
      await _store(key, generation);
      if (!isCurrent()) return false;
      _deviceCopyFor = key;
      return true;
    } catch (e) {
      debugPrint('BlockListService: server list not read: $e');
      return false;
    }
  }

  /// Sends the blocks of this device to the server, once per account.
  Future<List<String>> _handOver(
    String key,
    List<String> held,
    int generation,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (generation != _identityGeneration ||
        AccountIdentity.accountKey != key) {
      throw StateError('The account changed.');
    }
    final marker = AccountIdentity.scopedKey(_handedOverKey, accountKey: key)!;
    final stored = prefs.getStringList(marker);
    if (stored != null) return stored;
    final onlyHere = <String>[];
    for (var start = 0; start < held.length; start += _pageSize) {
      if (generation != _identityGeneration ||
          AccountIdentity.accountKey != key) {
        throw StateError('The account changed.');
      }
      final batch = held.skip(start).take(_pageSize).toList();
      final answer = await _api.importAccountBlocks(batch);
      if (generation != _identityGeneration ||
          AccountIdentity.accountKey != key) {
        throw StateError('The account changed.');
      }
      final skipped = (answer['data'] as Map)['skipped'] as List;
      onlyHere.addAll(skipped.cast<int>().map((index) => batch[index]));
    }
    if (generation != _identityGeneration ||
        AccountIdentity.accountKey != key) {
      throw StateError('The account changed.');
    }
    await prefs.setStringList(marker, onlyHere);
    return onlyHere;
  }

  Future<void> _storeHandedOver(
    String key,
    List<String> identities,
    int generation,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (generation != _identityGeneration ||
        AccountIdentity.accountKey != key) {
      return;
    }
    final marker = AccountIdentity.scopedKey(_handedOverKey, accountKey: key)!;
    await prefs.setStringList(marker, identities);
  }

  Future<Set<String>> _startLoad(String key) {
    final load = _readAccountSet(key);
    _pendingFor = key;
    _pendingLoad = load;
    return load;
  }

  /// Reads one account's stored set. A failed read throws rather than yielding
  /// an empty set, so a later write cannot overwrite the stored blocks.
  Future<Set<String>> _readAccountSet(String key) async {
    final override = _readOverrideForTesting;
    if (override != null) {
      _deviceCopyFor = key;
      return Set<String>.of(await override(key));
    }
    await AccountIdentity.adoptLegacyRecords(key);
    final scoped = AccountIdentity.scopedKey(
      AccountIdentity.blockedWalletsKey,
      accountKey: key,
    );
    if (scoped == null) return <String>{};
    final prefs = await SharedPreferences.getInstance();
    if (AccountIdentity.accountKey == key) {
      _deviceCopyFor = prefs.containsKey(scoped) ? key : null;
    }
    return AccountIdentity.decodeWalletList(prefs.getString(scoped));
  }

  /// Test seam for the persisted read. The account-scoped cache and retry
  /// behavior still run through [_current].
  @visibleForTesting
  void setReadAccountSetOverrideForTesting(
    Future<Set<String>> Function(String accountKey)? read,
  ) {
    _readOverrideForTesting = read;
    _loadedFor = null;
    _blocked = <String>{};
    _deviceCopyFor = null;
    _pendingFor = null;
    _pendingLoad = null;
    _serverListFor = null;
    _serverReadFor = null;
    _serverRead = null;
    _accounts = <BlockedPerson>[];
  }

  /// Whether [blocked] covers a post author, by wallet or by account id. A
  /// walletless author is blocked by account id, so a post with no wallet is
  /// still hidden. Blank identities never match; an account id ignores case.
  static bool blocksAuthor(
    Set<String> blocked, {
    String? wallet,
    String? accountId,
  }) {
    final author = WalletUtils.canonical(wallet);
    if (author.isNotEmpty && blocked.contains(author)) return true;
    final account = (accountId ?? '').trim();
    if (!WalletUtils.isAccountUuid(account)) return false;
    final lower = account.toLowerCase();
    return blocked.any((entry) => entry.toLowerCase() == lower);
  }

  /// Recheck a mounted feed and late arrivals against the loaded account.
  bool currentlyBlocks({String? wallet, String? accountId}) =>
      _loadedFor == AccountIdentity.accountKey &&
      blocksAuthor(_blocked, wallet: wallet, accountId: accountId);

  /// Reads the current account's block list and preserves storage failures.
  /// Feed reads use this so an unavailable safety list cannot look empty.
  Future<Set<String>> readBlockedWallets() async {
    final current = await _current();
    return Set<String>.of(current.blocked);
  }

  /// The account's own list for the page that lifts a block, newest first. A
  /// list the server did not give is an error, never an empty list.
  Future<List<BlockedPerson>> readBlockedPeople() async {
    final current = await _current();
    if (!await _ensureServerList(current.key) ||
        AccountIdentity.accountKey != current.key) {
      throw StateError('The block list did not load.');
    }
    final named = _accounts.expand((person) => person.identities).toSet();
    return <BlockedPerson>[
      ..._accounts,
      for (final identity in _blocked)
        if (!named.contains(identity))
          BlockedPerson(identities: <String>{identity}),
    ];
  }

  /// Legacy convenience read for callers that intentionally tolerate failure.
  Future<Set<String>> loadBlockedWallets() async {
    try {
      return await readBlockedWallets();
    } catch (e) {
      debugPrint('BlockListService.loadBlockedWallets failed: $e');
      return <String>{};
    }
  }

  Future<bool> isWalletBlocked(String wallet) async {
    final normalized = WalletUtils.canonical(wallet);
    if (normalized.isEmpty) return false;
    try {
      final current = await _current();
      return current.blocked.contains(normalized);
    } catch (e) {
      debugPrint('BlockListService.isWalletBlocked failed: $e');
      return false;
    }
  }

  Future<void> blockWallet(String wallet) => _mutate(wallet, add: true);

  /// False when the account changed before the answer: nothing was lifted from
  /// the list that is shown now.
  Future<bool> unblockWallet(String wallet) => _mutate(wallet, add: false);

  Future<bool> _mutate(String wallet, {required bool add}) async {
    final normalized = WalletUtils.canonical(wallet);
    if (normalized.isEmpty) return false;
    final owner = AccountIdentity.accountKey;
    final generation = _identityGeneration;
    bool isCurrent() =>
        generation == _identityGeneration &&
        AccountIdentity.accountKey == owner;
    final current = await _current(wholeList: false);
    // A cold read may have restarted under a different account.
    if (!isCurrent() || current.key != owner) return false;
    final handingOver = _handingOver;
    if (!add && handingOver != null) {
      // Its list may still hold this block and would bring it back.
      await handingOver.then<void>((_) {}, onError: (_) {});
      if (!isCurrent() || _loadedFor != owner) return false;
    }
    var person = _accounts.firstWhere(
      (person) => person.identities.contains(normalized),
      orElse: () => BlockedPerson(identities: <String>{normalized}),
    );
    var ids = person.identities;
    if (owner.isNotEmpty) {
      // The server applies the block, so nothing is reported before its answer.
      if (add) {
        final answer = await _api.createAccountBlock(normalized);
        final entry = answer['data'];
        if (entry is Map) person = BlockedPerson.fromServer(entry);
        ids = <String>{normalized, ...person.identities};
      } else {
        // A block the server never took over is held by this device alone.
        final onlyHere = _serverListFor == owner && !_accounts.contains(person);
        try {
          // Only its id still names an account that is no longer active.
          await _api.deleteAccountBlock(ids
              .firstWhere(WalletUtils.isAccountUuid, orElse: () => normalized));
        } on BackendApiRequestException catch (error) {
          if (!onlyHere || error.statusCode != 404) rethrow;
        }
      }
      if (!isCurrent() || _loadedFor != owner) return false;
      // A list read meanwhile may name the account's other identity too.
      ids = <String>{
        ...ids,
        for (final known in _accounts)
          if (known.identities.any(ids.contains)) ...known.identities,
      };
      _changes += 1;
      _accounts.removeWhere((known) => known.identities.any(ids.contains));
      if (add) {
        _accounts.insert(
          0,
          BlockedPerson(
            identities: ids,
            name: person.name,
            blockedAt: person.blockedAt,
          ),
        );
      }
      await _retireHandedOver(owner, ids, generation);
      if (!isCurrent() || _loadedFor != owner) return false;
    }
    if (!isCurrent() || _loadedFor != owner) return false;
    final before = _blocked.length;
    add ? _blocked.addAll(ids) : _blocked.removeAll(ids);
    if (_blocked.length != before) notifyListeners();
    // Stored before the whole list was read, one block would pass for all.
    if (_deviceCopyFor == owner) await _store(owner, generation);
    return true;
  }

  Future<void> _store(String key, int generation) async {
    final scoped = AccountIdentity.scopedKey(
      AccountIdentity.blockedWalletsKey,
      accountKey: key,
    );
    if (scoped == null) return;
    // Taken before the wait: the session may move on meanwhile.
    final value = jsonEncode(_blocked.toList());
    final prefs = await SharedPreferences.getInstance();
    if (generation != _identityGeneration ||
        AccountIdentity.accountKey != key) {
      return;
    }
    await prefs.setString(scoped, value);
  }

  Future<void> _retireHandedOver(
    String key,
    Set<String> resolved,
    int generation,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (generation != _identityGeneration ||
        AccountIdentity.accountKey != key) {
      return;
    }
    final marker = AccountIdentity.scopedKey(_handedOverKey, accountKey: key)!;
    final stored = prefs.getStringList(marker);
    if (stored == null) return;
    final remaining = stored
        .where((identity) => !resolved.contains(identity))
        .toList(growable: false);
    if (remaining.length != stored.length) {
      // Keep the empty marker so this device's old list is never imported again.
      await prefs.setStringList(marker, remaining);
    }
  }
}
