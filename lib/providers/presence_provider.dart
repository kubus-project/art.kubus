import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/user_presence.dart';
import '../providers/app_refresh_provider.dart';
import '../providers/profile_provider.dart';
import '../services/account_cache_store.dart';
import '../services/presence_api.dart';
import '../services/socket_service.dart';

class PresenceProvider extends ChangeNotifier {
  static const Duration _cacheTtl = Duration(seconds: 15);
  static const Duration _batchDebounce = Duration(milliseconds: 60);
  static const Duration _visitDebounce = Duration(milliseconds: 400);
  static const Duration _visitDedupeWindow = Duration(minutes: 5);
  static const Duration _cacheMaxAge = Duration(minutes: 10);
  // Keep presence feeling "live" without spamming the backend.
  static const Duration _baseAutoRefreshInterval = Duration(seconds: 24);
  static const Duration _heartbeatInterval = Duration(seconds: 45);
  static const Duration _socketHealthyHeartbeatInterval = Duration(minutes: 4);
  static const Duration _socketHealthyPassiveHeartbeatInterval =
      Duration(minutes: 6);
  static const Duration _socketHealthyActiveRefreshInterval =
      Duration(minutes: 2);
  static const Duration _socketHealthyPassiveRefreshInterval =
      Duration(minutes: 4);
  static const int _inactiveSurfaceMinWatchers = 8;

  /// Prevent unbounded watched-wallet growth (e.g., scrolling long feeds).
  ///
  /// Presence is a "nice to have" - we prefer dropping old wallets rather
  /// than waking the network stack forever.
  static const int _maxWatchedWallets = 120;
  static const Duration _watchedWalletTtl = Duration(minutes: 2);
  static const int _maxCachedWallets = 180;
  static const int _maxVisitDedupeEntries = 240;

  final PresenceApi _api;
  final SocketService _socket = SocketService();

  AppRefreshProvider? _boundRefreshProvider;
  VoidCallback? _refreshListener;
  ProfileProvider? _profileProvider;
  VoidCallback? _profileListener;
  String? _lastAuthWalletLower;

  bool _initialized = false;

  Timer? _batchTimer;
  bool _batchInFlight = false;
  final Set<String> _pendingWalletsLower = <String>{};
  final Set<String> _watchedWalletsLower = <String>{};
  final Map<String, DateTime> _watchedWalletLastRequestedAt =
      <String, DateTime>{};
  Timer? _autoRefreshTimer;
  Duration? _autoRefreshIntervalCurrent;

  Timer? _heartbeatTimer;
  Duration? _heartbeatIntervalCurrent;
  bool _heartbeatInFlight = false;
  DateTime? _lastHeartbeatAt;

  Timer? _visitTimer;
  ({String type, String id})? _pendingVisit;
  final Map<String, DateTime> _lastVisitSentAt = <String, DateTime>{};

  int _lastGlobalVersion = 0;
  int _lastCommunityVersion = 0;
  int _lastChatVersion = 0;

  String? _lastAuthSignature;
  AccountCacheScope? _lastScope;

  int _debugAutoRefreshTicks = 0;
  int _debugAutoRefreshSkipped = 0;
  int _debugHeartbeats = 0;

  final Map<String, _PresenceCacheEntry> _cacheByWalletLower =
      <String, _PresenceCacheEntry>{};

  PresenceProvider({PresenceApi? api}) : _api = api ?? BackendPresenceApi();

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _ensureHeartbeatTimer();
  }

  void bindToRefresh(AppRefreshProvider refreshProvider) {
    if (identical(_boundRefreshProvider, refreshProvider) &&
        _refreshListener != null) {
      return;
    }

    if (_boundRefreshProvider != null && _refreshListener != null) {
      try {
        _boundRefreshProvider!.removeListener(_refreshListener!);
      } catch (_) {}
    }

    _boundRefreshProvider = refreshProvider;
    _lastGlobalVersion = refreshProvider.globalVersion;
    _lastCommunityVersion = refreshProvider.communityVersion;
    _lastChatVersion = refreshProvider.chatVersion;

    _refreshListener = () {
      try {
        final nextGlobal = refreshProvider.globalVersion;
        final nextCommunity = refreshProvider.communityVersion;
        final nextChat = refreshProvider.chatVersion;

        final shouldRefresh = nextGlobal != _lastGlobalVersion ||
            nextCommunity != _lastCommunityVersion ||
            nextChat != _lastChatVersion;

        _lastGlobalVersion = nextGlobal;
        _lastCommunityVersion = nextCommunity;
        _lastChatVersion = nextChat;

        if (shouldRefresh) {
          if (!_isPresenceSurfaceActive) {
            _ensureAutoRefreshTimer();
            return;
          }

          // Mark only watched entries stale so we don't fan out a full-cache
          // refresh when unrelated refresh versions change.
          _markCacheEntriesStale(walletKeys: _watchedWalletsLower);
          _scheduleBatchFetch();
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('PresenceProvider: bindToRefresh listener error: $e');
        }
      }
    };
    refreshProvider.addListener(_refreshListener!);
  }

  void bindProfileProvider(ProfileProvider profileProvider) {
    if (identical(_profileProvider, profileProvider)) return;

    if (_profileProvider != null && _profileListener != null) {
      try {
        _profileProvider!.removeListener(_profileListener!);
      } catch (_) {}
    }

    _profileProvider = profileProvider;
    _profileListener = () {
      _handleAuthChange();
    };
    profileProvider.addListener(_profileListener!);
    _handleAuthChange();
  }

  void _handleAuthChange() {
    final profile = _profileProvider;
    if (profile == null) return;

    final wallet = (profile.currentUser?.walletAddress ?? '').trim();
    final signedIn = profile.isSignedIn == true;
    final allowVisible = profile.preferences.showActivityStatus == true;
    final previousScope = _lastScope;
    final accountChanged = previousScope != null && !previousScope.isCurrent;

    final signature =
        '${signedIn ? '1' : '0'}:${allowVisible ? '1' : '0'}:${wallet.toLowerCase()}';
    if (signature == _lastAuthSignature && !accountChanged) return;

    _lastScope = AccountCacheScope.capture();
    _lastAuthSignature = signature;
    // Whom a guest was looking at is still on the page after signing in.
    final accountLeft = previousScope?.account.isNotEmpty ?? true;
    final authAvailable = signedIn && wallet.isNotEmpty;
    final walletLower = wallet.toLowerCase();
    // The wallet recorded while presence was available names the previous one.
    final walletChanged = _lastAuthWalletLower != null &&
        _lastAuthWalletLower != walletLower &&
        walletLower.isNotEmpty;
    _lastAuthWalletLower = authAvailable ? walletLower : null;

    if (!_initialized) {
      unawaited(initialize());
    }

    if (!authAvailable) {
      _resetSessionState(
        clearWatchedWallets: accountLeft,
        clearLastVisitHistory: true,
      );
      return;
    }

    if (accountChanged || walletChanged) {
      _resetSessionState(
        clearWatchedWallets: walletChanged || accountLeft,
        clearLastVisitHistory: true,
      );
    }

    if (!allowVisible) {
      _resetSessionState(
        clearWatchedWallets: false,
        clearLastVisitHistory: false,
      );
      return;
    }

    _ensureHeartbeatTimer();
    _ensureAutoRefreshTimer();
    unawaited(activateCurrentUserPresence(
      walletAddress: wallet,
      userId: profile.currentUser?.id,
    ));
    _refreshWatchedWallets(forceImmediate: true);
  }

  void _refreshWatchedWallets({bool forceImmediate = false}) {
    if (!AppConfig.isFeatureEnabled('presence')) return;

    final now = DateTime.now();
    if (_watchedWalletsLower.isEmpty) return;

    _markCacheEntriesStale(walletKeys: _watchedWalletsLower);

    for (final key in _watchedWalletsLower) {
      _pendingWalletsLower.add(key);
      _watchedWalletLastRequestedAt[key] = now;
    }

    _scheduleBatchFetch();
    if (forceImmediate) {
      unawaited(_flushBatchFetch());
    }
  }

  void _markCacheEntriesStale({Iterable<String>? walletKeys}) {
    final keys = (walletKeys ?? _watchedWalletsLower)
        .map((wallet) => wallet.trim().toLowerCase())
        .where((wallet) => wallet.isNotEmpty)
        .toSet();
    if (keys.isEmpty) return;

    final staleAt = DateTime.fromMillisecondsSinceEpoch(0);
    for (final key in keys) {
      final existing = _cacheByWalletLower[key];
      if (existing == null) continue;
      _cacheByWalletLower[key] = existing.copyWith(fetchedAt: staleAt);
    }
  }

  UserPresenceEntry? presenceForWallet(String wallet) {
    final key = _walletLowerOrNull(wallet);
    if (key == null) return null;
    final cached = _cacheByWalletLower[key];
    return cached?.presence;
  }

  bool isPresenceVisible(String wallet) {
    final p = presenceForWallet(wallet);
    if (p == null) return false;
    return p.visible;
  }

  UserPresenceEntry? presenceFor(String walletOrKey) {
    return presenceForWallet(walletOrKey);
  }

  bool isOnlineFresh(String walletOrKey, {DateTime? now}) {
    return presenceFor(walletOrKey)?.isFreshOnline(now: now) == true;
  }

  bool shouldShowOnlineBadge(String walletOrKey, {DateTime? now}) {
    return isOnlineFresh(walletOrKey, now: now);
  }

  Future<void> activateCurrentUserPresence({
    required String walletAddress,
    String? userId,
  }) async {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    final wallet = walletAddress.trim();
    if (wallet.isEmpty) return;

    final now = DateTime.now();
    applyLocalCurrentUserPresence(UserPresenceEntry(
      walletAddress: wallet,
      exists: true,
      visible: true,
      isOnline: true,
      lastSeenAt: now,
      observedAt: now,
      source: PresenceSource.localOptimistic,
      lastVisited: null,
      lastVisitedTitle: null,
    ));

    final last = _lastHeartbeatAt;
    final minHeartbeatInterval = _heartbeatIntervalForWallet(wallet);
    if (last != null && now.difference(last) < minHeartbeatInterval) {
      return;
    }
    if (_heartbeatInFlight) return;

    _heartbeatInFlight = true;
    try {
      await _api.ensureAuthLoaded(walletAddress: wallet);
      final response = await _api.pingPresence(walletAddress: wallet);
      final returned = _presenceEntryFromResponse(response);
      if (returned != null) {
        applyPresenceUpdate(returned.copyWith(source: PresenceSource.api));
      }
      _lastHeartbeatAt = DateTime.now();
      _debugHeartbeats++;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PresenceProvider: activate current user failed: $e');
      }
    } finally {
      _heartbeatInFlight = false;
    }
  }

  Future<void> heartbeatCurrentUserPresence() async {
    final profile = _profileProvider;
    final wallet = (profile?.currentUser?.walletAddress ?? '').trim();
    if (profile?.isSignedIn != true || wallet.isEmpty) return;
    if (profile?.preferences.showActivityStatus != true) return;
    await activateCurrentUserPresence(
      walletAddress: wallet,
      userId: profile?.currentUser?.id,
    );
  }

  Future<void> markCurrentUserAwayOrOffline({bool offline = false}) async {
    final profile = _profileProvider;
    final wallet = (profile?.currentUser?.walletAddress ?? '').trim();
    if (wallet.isEmpty) return;
    final now = DateTime.now();
    applyLocalCurrentUserPresence(UserPresenceEntry(
      walletAddress: wallet,
      exists: true,
      visible: true,
      isOnline: offline ? false : null,
      lastSeenAt: now,
      observedAt: now,
      source: PresenceSource.localOptimistic,
      lastVisited: null,
      lastVisitedTitle: null,
    ));
  }

  void applyLocalCurrentUserPresence(UserPresenceEntry presence) {
    applyPresenceUpdate(
      presence.copyWith(source: PresenceSource.localOptimistic),
    );
  }

  void applyPresenceUpdate(UserPresenceEntry presence) {
    _applyPresenceUpdate(
      presence,
      fetchedAt: DateTime.now(),
      notify: true,
    );
  }

  void prefetch(Iterable<String> wallets) {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    final now = DateTime.now();
    for (final w in wallets) {
      final key = _walletLowerOrNull(w);
      if (key == null) continue;
      _pendingWalletsLower.add(key);
      _watchedWalletsLower.add(key);
      _watchedWalletLastRequestedAt[key] = now;
    }
    _pruneWatchedWallets(now);
    _prunePresenceCache(now);
    _ensureAutoRefreshTimer();
    _ensureHeartbeatTimer();
    _scheduleBatchFetch();
  }

  Future<void> refreshWallet(String wallet) async {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    final key = _walletLowerOrNull(wallet);
    if (key == null) return;
    final existing = _cacheByWalletLower[key];
    if (existing != null) {
      _cacheByWalletLower[key] = existing.copyWith(
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    _pendingWalletsLower.add(key);
    _watchedWalletsLower.add(key);
    _watchedWalletLastRequestedAt[key] = DateTime.now();
    _prunePresenceCache(DateTime.now());
    _ensureAutoRefreshTimer();
    _ensureHeartbeatTimer();
    await _flushBatchFetch();
  }

  void _ensureAutoRefreshTimer() {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    final interval = _computeAutoRefreshInterval();
    if (interval == null) {
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
      _autoRefreshIntervalCurrent = null;
      return;
    }

    if (_autoRefreshTimer != null && _autoRefreshIntervalCurrent == interval) {
      return;
    }

    _autoRefreshTimer?.cancel();
    _autoRefreshIntervalCurrent = interval;
    if (kDebugMode) {
      debugPrint(
        'PresenceProvider: auto-refresh interval=${interval.inSeconds}s (watchers=${_watchedWalletsLower.length})',
      );
    }

    _autoRefreshTimer = Timer.periodic(interval, (_) {
      if (!AppConfig.isFeatureEnabled('presence')) return;
      if (!_isForeground) {
        _debugAutoRefreshSkipped++;
        return;
      }
      if (_watchedWalletsLower.isEmpty) {
        _autoRefreshTimer?.cancel();
        _autoRefreshTimer = null;
        _autoRefreshIntervalCurrent = null;
        return;
      }

      final now = DateTime.now();
      _pruneWatchedWallets(now);
      if (_watchedWalletsLower.isEmpty) {
        _autoRefreshTimer?.cancel();
        _autoRefreshTimer = null;
        _autoRefreshIntervalCurrent = null;
        return;
      }

      _debugAutoRefreshTicks++;
      final cutoff = now.subtract(_watchedWalletTtl);
      for (final key in _watchedWalletsLower) {
        final lastRequested = _watchedWalletLastRequestedAt[key];
        if (lastRequested != null && lastRequested.isAfter(cutoff)) {
          _pendingWalletsLower.add(key);
        }
      }
      _scheduleBatchFetch();
    });
  }

  Duration? _computeAutoRefreshInterval() {
    if (!AppConfig.isFeatureEnabled('presence')) return null;
    if (_watchedWalletsLower.isEmpty) return null;
    if (!_isForeground) return null;

    if (!_isPresenceSurfaceActive &&
        _watchedWalletsLower.length < _inactiveSurfaceMinWatchers) {
      return null;
    }

    final wallet = (_profileProvider?.currentUser?.walletAddress ?? '').trim();
    final socketHealthy =
        wallet.isNotEmpty && _isSocketHealthyForPresence(wallet);
    if (socketHealthy) {
      return _isPresenceSurfaceActive
          ? _socketHealthyActiveRefreshInterval
          : _socketHealthyPassiveRefreshInterval;
    }

    final watcherCount = _watchedWalletsLower.length;
    Duration interval = _baseAutoRefreshInterval;
    if (watcherCount >= 80) {
      interval = const Duration(seconds: 50);
    } else if (watcherCount >= 40) {
      interval = const Duration(seconds: 35);
    } else if (watcherCount >= 20) {
      interval = const Duration(seconds: 28);
    }

    if (!_isPresenceSurfaceActive) {
      final tripled = interval.inSeconds * 3;
      interval = Duration(seconds: tripled.clamp(90, 240));
    }

    return interval;
  }

  bool get _isForeground => _boundRefreshProvider?.isAppForeground ?? true;

  bool get _isPresenceSurfaceActive {
    final refresh = _boundRefreshProvider;
    if (refresh == null) return true;
    return refresh.isViewActive(
          AppRefreshProvider.viewCommunity,
          defaultIfUnknown: false,
        ) ||
        refresh.isViewActive(
          AppRefreshProvider.viewChat,
          defaultIfUnknown: false,
        ) ||
        refresh.isViewActive(
          AppRefreshProvider.viewProfile,
          defaultIfUnknown: false,
        );
  }

  void _pruneWatchedWallets(DateTime now) {
    // Drop stale wallets first.
    final cutoff = now.subtract(_watchedWalletTtl);
    _watchedWalletLastRequestedAt
        .removeWhere((key, last) => last.isBefore(cutoff));
    _watchedWalletsLower
        .removeWhere((key) => !_watchedWalletLastRequestedAt.containsKey(key));

    if (_watchedWalletsLower.length <= _maxWatchedWallets) return;

    // Evict least-recently requested wallets until under the cap.
    final entries = _watchedWalletLastRequestedAt.entries
        .where((e) => _watchedWalletsLower.contains(e.key))
        .toList(growable: false);
    entries.sort((a, b) => a.value.compareTo(b.value));

    final overflow = _watchedWalletsLower.length - _maxWatchedWallets;
    for (var i = 0; i < overflow && i < entries.length; i++) {
      final key = entries[i].key;
      _watchedWalletsLower.remove(key);
      _watchedWalletLastRequestedAt.remove(key);
      _pendingWalletsLower.remove(key);
      // Keep cache entries around for now; they will naturally expire.
    }
  }

  void _prunePresenceCache(DateTime now) {
    final cutoff = now.subtract(_cacheMaxAge);
    _cacheByWalletLower.removeWhere((key, entry) {
      if (_watchedWalletsLower.contains(key)) return false;
      return entry.fetchedAt.isBefore(cutoff);
    });

    if (_cacheByWalletLower.length <= _maxCachedWallets) return;

    final nonWatchedEntries = _cacheByWalletLower.entries
        .where((entry) => !_watchedWalletsLower.contains(entry.key))
        .toList(growable: false)
      ..sort((a, b) => a.value.fetchedAt.compareTo(b.value.fetchedAt));

    var overflow = _cacheByWalletLower.length - _maxCachedWallets;
    for (final entry in nonWatchedEntries) {
      if (overflow <= 0) break;
      _cacheByWalletLower.remove(entry.key);
      overflow--;
    }

    if (overflow <= 0) return;

    final allEntries = _cacheByWalletLower.entries.toList(growable: false)
      ..sort((a, b) => a.value.fetchedAt.compareTo(b.value.fetchedAt));
    for (final entry in allEntries) {
      if (overflow <= 0) break;
      _cacheByWalletLower.remove(entry.key);
      overflow--;
    }
  }

  void _pruneVisitDedupes(DateTime now) {
    final cutoff = now.subtract(_visitDedupeWindow);
    _lastVisitSentAt.removeWhere((_, sentAt) => sentAt.isBefore(cutoff));

    if (_lastVisitSentAt.length <= _maxVisitDedupeEntries) return;

    final entries = _lastVisitSentAt.entries.toList(growable: false)
      ..sort((a, b) => a.value.compareTo(b.value));
    var overflow = _lastVisitSentAt.length - _maxVisitDedupeEntries;
    for (final entry in entries) {
      if (overflow <= 0) break;
      _lastVisitSentAt.remove(entry.key);
      overflow--;
    }
  }

  void _resetSessionState({
    required bool clearWatchedWallets,
    required bool clearLastVisitHistory,
  }) {
    _batchTimer?.cancel();
    _batchTimer = null;
    _batchInFlight = false;
    _visitTimer?.cancel();
    _visitTimer = null;
    _pendingVisit = null;
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    _autoRefreshIntervalCurrent = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _heartbeatIntervalCurrent = null;
    _heartbeatInFlight = false;
    _lastHeartbeatAt = null;
    _pendingWalletsLower.clear();

    if (clearWatchedWallets) {
      _watchedWalletsLower.clear();
      _watchedWalletLastRequestedAt.clear();
      _cacheByWalletLower.clear();
    }

    if (clearLastVisitHistory) {
      _lastVisitSentAt.clear();
    }
  }

  void _ensureHeartbeatTimer() {
    if (!_initialized) return;

    if (!AppConfig.isFeatureEnabled('presence')) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      _heartbeatIntervalCurrent = null;
      return;
    }

    if (!_isForeground) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      _heartbeatIntervalCurrent = null;
      return;
    }

    final profile = _profileProvider;
    final signedIn = profile?.isSignedIn == true;
    final wallet = (profile?.currentUser?.walletAddress ?? '').trim();
    final prefs = profile?.preferences;
    final allowVisible = prefs?.showActivityStatus == true;

    if (!signedIn || wallet.isEmpty || !allowVisible) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      _heartbeatIntervalCurrent = null;
      return;
    }

    if (!_isPresenceSurfaceActive && _watchedWalletsLower.isEmpty) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      _heartbeatIntervalCurrent = null;
      return;
    }

    final targetInterval = _heartbeatIntervalForWallet(wallet);
    if (_heartbeatTimer != null &&
        _heartbeatIntervalCurrent == targetInterval) {
      return;
    }

    _heartbeatTimer?.cancel();
    _heartbeatIntervalCurrent = targetInterval;
    _heartbeatTimer = Timer.periodic(targetInterval, (_) {
      unawaited(_sendHeartbeat());
    });
  }

  Future<void> onAppResumed() async {
    _ensureHeartbeatTimer();
    await heartbeatCurrentUserPresence();
  }

  Future<void> _sendHeartbeat({bool force = false}) async {
    if (force) {
      _lastHeartbeatAt = null;
    }
    if (_heartbeatInFlight) return;
    if (!AppConfig.isFeatureEnabled('presence')) return;

    final profile = _profileProvider;
    if (profile?.isSignedIn != true) return;
    final wallet = (profile?.currentUser?.walletAddress ?? '').trim();
    if (wallet.isEmpty) return;

    final prefs = profile?.preferences;
    if (prefs?.showActivityStatus != true) return;

    await activateCurrentUserPresence(
      walletAddress: wallet,
      userId: profile?.currentUser?.id,
    );
  }

  void handleAppForegroundChanged(bool isForeground) {
    _ensureAutoRefreshTimer();
    _ensureHeartbeatTimer();
    if (!isForeground) {
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
      _autoRefreshIntervalCurrent = null;
      return;
    }

    if (_isPresenceSurfaceActive && _watchedWalletsLower.isNotEmpty) {
      _refreshWatchedWallets();
    }
  }

  void handleViewVisibilityChanged() {
    _ensureAutoRefreshTimer();
    _ensureHeartbeatTimer();
  }

  bool _isSocketHealthyForPresence(String walletAddress) {
    final expectedWallet = _walletLowerOrNull(walletAddress);
    if (expectedWallet == null || expectedWallet.isEmpty) return false;
    if (!_socket.isConnected) return false;
    final subscribed = _walletLowerOrNull(_socket.currentSubscribedWallet);
    return subscribed != null && subscribed == expectedWallet;
  }

  Duration _heartbeatIntervalForWallet(String walletAddress) {
    final socketHealthy = _isSocketHealthyForPresence(walletAddress);
    if (!socketHealthy) {
      return _heartbeatInterval;
    }

    if (_isPresenceSurfaceActive) {
      return _socketHealthyHeartbeatInterval;
    }

    return _socketHealthyPassiveHeartbeatInterval;
  }

  void recordVisit({required String type, required String id}) {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!AppConfig.isFeatureEnabled('presenceLastVisitedLocation')) return;

    final now = DateTime.now();
    _pruneVisitDedupes(now);

    final normalizedType = type.trim().toLowerCase();
    final normalizedId = id.trim();
    if (normalizedType.isEmpty || normalizedId.isEmpty) return;

    final profile = _profileProvider;
    final prefs = profile?.preferences;
    if (prefs != null) {
      if (prefs.showActivityStatus != true) return;
      if (prefs.shareLastVisitedLocation != true) return;
    }

    final visitKey = '$normalizedType:$normalizedId';
    final lastSent = _lastVisitSentAt[visitKey];
    if (lastSent != null && now.difference(lastSent) < _visitDedupeWindow) {
      return;
    }

    _pendingVisit = (type: normalizedType, id: normalizedId);
    _visitTimer?.cancel();
    _visitTimer = Timer(_visitDebounce, () {
      unawaited(_flushVisit());
    });
  }

  void _scheduleBatchFetch() {
    _batchTimer?.cancel();
    _batchTimer = Timer(_batchDebounce, () {
      unawaited(_flushBatchFetch());
    });
  }

  Future<void> _flushBatchFetch() async {
    if (_batchInFlight) return;
    if (!AppConfig.isFeatureEnabled('presence')) return;

    final now = DateTime.now();
    final toRequest = <String>[];
    for (final key in _pendingWalletsLower) {
      final cached = _cacheByWalletLower[key];
      final isFresh =
          cached != null && now.difference(cached.fetchedAt) <= _cacheTtl;
      if (!isFresh) {
        toRequest.add(key);
      }
    }
    _pendingWalletsLower.clear();

    if (toRequest.isEmpty) return;

    final scope = AccountCacheScope.capture();
    _batchInFlight = true;
    try {
      final resp = await _api.getPresenceBatch(toRequest);
      if (!scope.isCurrent) return;
      if (resp['success'] == true) {
        final raw = resp['data'];
        final list = raw is List
            ? raw
            : (raw is Map<String, dynamic> && raw['data'] is List
                ? raw['data'] as List
                : const []);

        final returnedWalletsLower = <String>{};

        var didChange = false;
        for (final entry in list) {
          if (entry is! Map) continue;
          final parsed =
              UserPresenceEntry.fromJson(Map<String, dynamic>.from(entry));
          final walletKey = _walletLowerOrNull(parsed.walletAddress);
          if (walletKey == null) continue;
          returnedWalletsLower.add(walletKey);
          didChange = _applyPresenceUpdate(
                parsed.copyWith(source: PresenceSource.api),
                fetchedAt: now,
                notify: false,
              ) ||
              didChange;
        }

        // If the backend omits some requested wallets from the response, mark
        // them as fetched to avoid repeated immediate re-requests for unknown
        // wallets. Keep existing presence values if we already had them.
        for (final walletKey in toRequest) {
          if (returnedWalletsLower.contains(walletKey)) continue;

          final existing = _cacheByWalletLower[walletKey];
          if (existing != null) {
            _cacheByWalletLower[walletKey] = existing.copyWith(fetchedAt: now);
            continue;
          }

          _cacheByWalletLower[walletKey] = _PresenceCacheEntry(
            presence: UserPresenceEntry(
              walletAddress: walletKey,
              exists: false,
              visible: false,
              isOnline: null,
              lastSeenAt: null,
              observedAt: null,
              source: PresenceSource.unknown,
              lastVisited: null,
              lastVisitedTitle: null,
            ),
            fetchedAt: now,
          );
        }
        if (didChange) notifyListeners();
      }
      _prunePresenceCache(now);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PresenceProvider: batch fetch failed: $e');
      }
      // Best-effort: drop this batch on failure; next prefetch will retry.
    } finally {
      if (scope.isCurrent) _batchInFlight = false;
    }
  }

  @override
  void dispose() {
    _resetSessionState(
      clearWatchedWallets: true,
      clearLastVisitHistory: true,
    );
    if (_profileProvider != null && _profileListener != null) {
      try {
        _profileProvider!.removeListener(_profileListener!);
      } catch (_) {}
    }
    _profileProvider = null;
    _profileListener = null;
    if (_boundRefreshProvider != null && _refreshListener != null) {
      try {
        _boundRefreshProvider!.removeListener(_refreshListener!);
      } catch (_) {}
    }
    _boundRefreshProvider = null;
    _refreshListener = null;
    super.dispose();
  }

  Map<String, int> get debugCounters => <String, int>{
        'autoRefreshTicks': _debugAutoRefreshTicks,
        'autoRefreshSkipped': _debugAutoRefreshSkipped,
        'heartbeats': _debugHeartbeats,
      };

  Map<String, Object> get debugSnapshot => <String, Object>{
        'initialized': _initialized,
        'presenceAvailable': _lastAuthWalletLower != null,
        'watchedWallets': _watchedWalletsLower.length,
        'pendingWallets': _pendingWalletsLower.length,
        'cachedWallets': _cacheByWalletLower.length,
        'visitDedupeEntries': _lastVisitSentAt.length,
        'refreshBound': _refreshListener != null,
        'profileBound': _profileListener != null,
        'batchTimerActive': _batchTimer?.isActive ?? false,
        'autoRefreshTimerActive': _autoRefreshTimer?.isActive ?? false,
        'heartbeatTimerActive': _heartbeatTimer?.isActive ?? false,
      };

  Future<void> _flushVisit() async {
    final pending = _pendingVisit;
    _pendingVisit = null;
    if (pending == null) return;
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!AppConfig.isFeatureEnabled('presenceLastVisitedLocation')) return;

    final profile = _profileProvider;
    final wallet = profile?.currentUser?.walletAddress;
    if (profile?.isSignedIn != true || (wallet ?? '').trim().isEmpty) return;

    try {
      await _api.ensureAuthLoaded(walletAddress: wallet);
      final resp = await _api.recordPresenceVisit(
        type: pending.type,
        id: pending.id,
        walletAddress: wallet,
      );
      if (resp['success'] == true) {
        final key = '${pending.type}:${pending.id}';
        _lastVisitSentAt[key] = DateTime.now();
        _pruneVisitDedupes(DateTime.now());
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PresenceProvider: recordVisit failed: $e');
      }
    }
  }

  UserPresenceEntry? _presenceEntryFromResponse(Map<String, dynamic> response) {
    if (response['success'] != true) return null;
    final raw = response['data'] ?? response['presence'] ?? response['record'];
    if (raw is Map<String, dynamic>) return UserPresenceEntry.fromJson(raw);
    if (raw is Map) {
      return UserPresenceEntry.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  bool _applyPresenceUpdate(
    UserPresenceEntry presence, {
    required DateTime fetchedAt,
    required bool notify,
  }) {
    final key = _walletLowerOrNull(presence.walletAddress);
    if (key == null) return false;

    final existing = _cacheByWalletLower[key];
    final merged = existing == null
        ? presence
        : existing.presence.mergeFreshnessAware(presence);
    final changed = existing == null || existing.presence != merged;
    _cacheByWalletLower[key] = _PresenceCacheEntry(
      presence: merged,
      fetchedAt: fetchedAt,
    );
    if (changed && notify) notifyListeners();
    return changed;
  }

  String? _walletLowerOrNull(String? wallet) {
    final raw = (wallet ?? '').trim();
    if (raw.isEmpty) return null;
    final normalized = raw.toLowerCase();
    const invalid = {'unknown', 'anonymous', 'n/a', 'none'};
    if (invalid.contains(normalized)) return null;
    return normalized;
  }
}

class _PresenceCacheEntry {
  final UserPresenceEntry presence;
  final DateTime fetchedAt;

  const _PresenceCacheEntry({
    required this.presence,
    required this.fetchedAt,
  });

  _PresenceCacheEntry copyWith(
      {UserPresenceEntry? presence, DateTime? fetchedAt}) {
    return _PresenceCacheEntry(
      presence: presence ?? this.presence,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }
}
