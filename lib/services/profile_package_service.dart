import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';
import '../community/community_interactions.dart';
import '../models/achievement_progress.dart' as legacy;
import '../models/achievements.dart' as backend;
import '../models/profile_artworks_page.dart';
import '../models/profile_package.dart';
import '../models/user.dart';
import '../models/user_profile.dart';
import '../utils/profile_showcase_normalizer.dart';
import '../utils/wallet_utils.dart';
import 'backend_api_service.dart';
import 'account_cache_store.dart';
import 'account_identity.dart';
import 'public_entity_load_outcome.dart';
import 'stats_api_service.dart';
import 'user_service.dart';

enum ProfilePackageCacheStatus {
  none,
  profileShellOnly,
  complete,
  staleComplete,
  failed,
}

@immutable
class ProfilePostAuthorFilter {
  const ProfilePostAuthorFilter({this.authorWallet, this.authorUserId});

  final String? authorWallet;
  final String? authorUserId;

  bool get isScoped => authorWallet != null || authorUserId != null;

  @override
  bool operator ==(Object other) =>
      other is ProfilePostAuthorFilter &&
      other.authorWallet == authorWallet &&
      other.authorUserId == authorUserId;

  @override
  int get hashCode => Object.hash(authorWallet, authorUserId);

  bool matches(CommunityPost post) {
    final wallet = authorWallet;
    if (wallet != null) {
      // The API has always filtered by wallet. A row that names no wallet is
      // its answer too; only one that names another wallet is dropped.
      final named = (post.authorWallet ?? '').trim();
      return !WalletUtils.looksLikeWallet(named) ||
          WalletUtils.sameIdentity(named, wallet);
    }
    final userId = authorUserId;
    return userId != null &&
        (post.authorUserId ?? '').trim().toLowerCase() == userId.toLowerCase();
  }
}

/// Selects exactly one verified author identity for profile post reads.
/// A real wallet has priority; walletless profiles use only their account ID.
ProfilePostAuthorFilter profilePostAuthorFilter(
  User? profile, {
  String? fallbackWalletAddress,
}) =>
    _postAuthorFilter(
      wallets: <String?>[
        profile?.walletAddress,
        profile?.messagingWallet,
        fallbackWalletAddress,
      ],
      profileId: profile?.profileId,
      accountId: profile?.userId,
    );

/// The same selector for the signed-in account's own profile, so the owner's
/// list needs no public profile read.
ProfilePostAuthorFilter profilePostAuthorFilterForAccount(
  UserProfile? profile,
) =>
    _postAuthorFilter(
      wallets: <String?>[profile?.walletAddress],
      accountId: profile?.accountId,
    );

ProfilePostAuthorFilter _postAuthorFilter({
  required List<String?> wallets,
  String? profileId,
  required String? accountId,
}) {
  final ownProfileId = profileId?.trim() ?? '';
  final wallet = wallets.map((candidate) => candidate?.trim() ?? '').firstWhere(
        (candidate) =>
            WalletUtils.looksLikeWallet(candidate) &&
            !WalletUtils.isAccountUuid(candidate) &&
            (ownProfileId.isEmpty ||
                !WalletUtils.equals(candidate, ownProfileId)) &&
            !candidate.toLowerCase().startsWith('linked_auth:'),
        orElse: () => '',
      );
  if (wallet.isNotEmpty) {
    return ProfilePostAuthorFilter(authorWallet: wallet);
  }
  final userId = accountId?.trim() ?? '';
  return ProfilePostAuthorFilter(
    authorUserId: WalletUtils.isAccountUuid(userId) ? userId : null,
  );
}

/// Owns public profile package loading and cache storage.
///
/// Critical packages contain profile, stats, and backend-owned achievement
/// data. Extended packages contain posts and showcase data. UI/provider write
/// paths should use ProfilePackageMutationTracker instead of calling cache
/// invalidation or patch methods here directly.
/// Authored and documented artwork sections of a creator profile.
@immutable
class ProfileArtworkSections {
  const ProfileArtworkSections({
    this.authored = const <Map<String, dynamic>>[],
    this.documented = const <Map<String, dynamic>>[],
    this.authoredTotal,
    this.documentedTotal,
    this.authoredUnavailable = false,
    this.documentedUnavailable = false,
  });

  /// Artworks the profile authored; credited to this wallet.
  final List<Map<String, dynamic>> authored;

  /// Artworks this profile documented on the map; credited to their own artists.
  final List<Map<String, dynamic>> documented;

  /// Full authored total, or null when the backend did not honour the scope.
  final int? authoredTotal;

  /// Full documented total, or null when the backend did not honour the scope.
  final int? documentedTotal;
  final bool authoredUnavailable;
  final bool documentedUnavailable;
}

class ProfilePackageService {
  ProfilePackageService._();

  static const Duration cacheTtl = Duration(minutes: 5);
  static const String _criticalCachePrefsKey = 'profile_critical_cache_v3';
  static const int _maxPersistedPackages = 80;

  static final Map<String, ProfileCriticalPackage> _criticalCache =
      <String, ProfileCriticalPackage>{};
  static final Map<String, ProfileExtendedPackage> _extendedCache =
      <String, ProfileExtendedPackage>{};
  static final Map<String,
          Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>>
      _criticalInFlight =
      <String, Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>>{};
  static final Map<String, Future<ProfileExtendedPackage?>> _extendedInFlight =
      <String, Future<ProfileExtendedPackage?>>{};
  static final Map<String, DateTime> _failedAt = <String, DateTime>{};
  static final Map<String, int> _criticalInvalidationEpoch = <String, int>{};
  static final Map<String, int> _extendedInvalidationEpoch = <String, int>{};
  static bool _persistentCacheLoaded = false;

  /// Account session the packages were loaded under. [clearForSignOut] ends it:
  /// a load that started earlier neither stores nor returns its result.
  static String _cacheOwner = AccountCacheStore.owner;
  static int _cacheGeneration = AccountCacheStore.generation;
  static bool _scopeListenerRegistered = false;

  static void _syncCacheScope() {
    if (!_scopeListenerRegistered) {
      _scopeListenerRegistered = true;
      AccountIdentity.addListener(_syncCacheScope);
    }
    if (_cacheOwner == AccountCacheStore.owner &&
        _cacheGeneration == AccountCacheStore.generation) {
      return;
    }
    _cacheOwner = AccountCacheStore.owner;
    _cacheGeneration = AccountCacheStore.generation;
    _clearMemory();
  }

  static int get _sessionEpoch {
    _syncCacheScope();
    return BackendApiService().authSessionEpoch;
  }

  static void _clearMemory() {
    _criticalCache.clear();
    _extendedCache.clear();
    _criticalInFlight.clear();
    _extendedInFlight.clear();
    _failedAt.clear();
    _persistentCacheLoaded = false;
  }

  /// Drops every cached and in-flight package and the persisted copies. Sign-out
  /// calls this so the next sign-in never reads the previous session's packages.
  static Future<void> clearForSignOut({SharedPreferences? prefs}) async {
    _clearMemory();
    await AccountCacheStore.remove(_criticalCachePrefsKey);
    try {
      final store = prefs ?? await SharedPreferences.getInstance();
      await store.remove(_criticalCachePrefsKey);
      await store.remove('profile_package_cache_v1');
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageService.clearForSignOut: $e');
      }
    }
  }

  static Future<ProfileCriticalPackage?> loadPublicProfileCriticalPackage(
    String walletAddress, {
    bool forceRefresh = false,
    String? username,
    bool includeFollowState = true,
  }) async {
    final outcome = await loadPublicProfileCriticalOutcome(
      walletAddress,
      forceRefresh: forceRefresh,
      username: username,
      includeFollowState: includeFollowState,
    );
    return outcome.valueOrNull;
  }

  /// The answer to a lookup that a sign-in, a sign-out or a change of the
  /// profile has overtaken. It is dropped, which says nothing about the
  /// profile: whoever still shows the page asks again.
  static const PublicEntityLoadOutcome<ProfileCriticalPackage> overtaken =
      PublicEntityTransientFailure<ProfileCriticalPackage>(reason: 'overtaken');

  /// Public-entry variant of [loadPublicProfileCriticalPackage]: a failed
  /// lookup is a [PublicEntityTransientFailure], never a missing profile.
  static Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>
      loadPublicProfileCriticalOutcome(
    String walletAddress, {
    bool forceRefresh = false,
    String? username,
    bool includeFollowState = true,
  }) async {
    final lookup = _ProfileLookup(walletAddress, username: username);
    if (!lookup.hasLookup) return const PublicEntityNotFound();

    final sessionEpoch = _sessionEpoch;
    await _ensurePersistentCacheLoaded(sessionEpoch);

    final cached =
        lookup.wallet.isNotEmpty ? _criticalCache[lookup.wallet] : null;
    if (!forceRefresh &&
        cached != null &&
        cached.isComplete &&
        cached.isFresh(cacheTtl)) {
      _debugTelemetry('profile_package_critical_cache_hit',
          wallet: cached.user.id);
      return PublicEntityFound(cached);
    }
    if (!forceRefresh && cached != null && cached.isComplete) {
      _debugTelemetry('profile_package_critical_stale_hit',
          wallet: cached.user.id);
    }

    final existing = _criticalInFlight[lookup.requestKey];
    if (existing != null) {
      return existing;
    }

    final watch = Stopwatch()..start();
    _debugTelemetry('profile_package_critical_network_load',
        wallet: lookup.requestKey);
    // The answer may carry another identity than the one asked with (an id or
    // a name leads to a wallet), so its own count at the start is compared.
    final invalidationsAtStart = Map<String, int>.of(
      _criticalInvalidationEpoch,
    );
    final future = () async {
      final outcome = await _loadFreshPublicProfileCriticalOutcome(
        lookup,
        sessionEpoch: sessionEpoch,
        includeFollowState: includeFollowState,
      );
      if (sessionEpoch != _sessionEpoch) return overtaken;
      final critical = outcome.valueOrNull;
      final complete = critical != null && critical.isComplete;
      if (complete || outcome is PublicEntityNotFound) {
        final identity = critical?.user.id ?? lookup.wallet;
        if (_criticalInvalidatedSince(
          identity,
          invalidationsAtStart[WalletUtils.canonical(identity)] ?? 0,
        )) {
          return overtaken;
        }
      }
      if (outcome is PublicEntityNotFound<ProfileCriticalPackage> &&
          outcome.isGone &&
          lookup.wallet.isNotEmpty) {
        _clearMemory();
        await AccountCacheStore.remove(_criticalCachePrefsKey);
        return outcome;
      }
      if (complete) {
        _storeCriticalPackage(critical);
        UserService.setUsersInCacheAuthoritative(
          [critical.user],
          sessionEpoch: sessionEpoch,
        );
        if (critical.achievementsUnavailable) {
          _debugTelemetry(
            'profile_package_achievement_unavailable',
            wallet: critical.user.id,
          );
        }
      } else if (lookup.wallet.isNotEmpty) {
        _failedAt[lookup.wallet] = DateTime.now();
      }
      return outcome;
    }();
    _criticalInFlight[lookup.requestKey] = future;
    try {
      return await future;
    } finally {
      watch.stop();
      _debugTelemetry(
        'profile_package_critical_load_ms',
        wallet: lookup.requestKey,
        value: watch.elapsedMilliseconds,
      );
      if (identical(_criticalInFlight[lookup.requestKey], future)) {
        _criticalInFlight.remove(lookup.requestKey);
      }
    }
  }

  static Future<ProfileExtendedPackage?> loadPublicProfileExtendedPackage(
    String walletAddress, {
    bool forceRefresh = false,
    bool includePosts = true,
    bool includeShowcase = true,
    User? user,
  }) async {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return null;

    final cached =
        _extendedCache[wallet] ?? _extendedCache[WalletUtils.normalize(wallet)];
    if (!forceRefresh && cached != null) return cached;

    final sessionEpoch = _sessionEpoch;
    final inFlightKey = '$wallet|posts:$includePosts|showcase:$includeShowcase';
    final existing = _extendedInFlight[inFlightKey];
    if (existing != null) return existing;

    final watch = Stopwatch()..start();
    _debugTelemetry('profile_package_extended_network_load', wallet: wallet);
    final invalidationEpoch = _extendedInvalidationEpoch[wallet] ?? 0;
    final future = _loadFreshPublicProfileExtendedPackage(
      wallet,
      includePosts: includePosts,
      includeShowcase: includeShowcase,
      user: user,
    );
    _extendedInFlight[inFlightKey] = future;
    try {
      final extended = await future;
      // A result for a session that has ended is neither returned nor stored.
      if (sessionEpoch != _sessionEpoch) return null;
      if (extended != null) {
        if (_extendedInvalidatedSince(wallet, invalidationEpoch)) {
          return null;
        }
        final preserved = _preserveUnavailableLists(cached, extended);
        _storeExtendedPackage(wallet, preserved);
        return preserved;
      }
      return extended;
    } finally {
      watch.stop();
      _debugTelemetry(
        'profile_package_extended_load_ms',
        wallet: wallet,
        value: watch.elapsedMilliseconds,
      );
      if (identical(_extendedInFlight[inFlightKey], future)) {
        _extendedInFlight.remove(inFlightKey);
      }
    }
  }

  static ProfileExtendedPackage _preserveUnavailableLists(
    ProfileExtendedPackage? previous,
    ProfileExtendedPackage read,
  ) {
    if (previous == null) return read;
    return ProfileExtendedPackage(
      initialPosts: read.postsUnavailable || read.initialPosts == null
          ? previous.initialPosts
          : read.initialPosts,
      postsUnavailable: read.postsUnavailable,
      artistArtworks: read.authoredArtworksUnavailable
          ? previous.artistArtworks
          : read.artistArtworks,
      documentedArtworks: read.documentedArtworksUnavailable
          ? previous.documentedArtworks
          : read.documentedArtworks,
      authoredArtworksTotal: read.authoredArtworksUnavailable
          ? previous.authoredArtworksTotal
          : read.authoredArtworksTotal,
      documentedArtworksTotal: read.documentedArtworksUnavailable
          ? previous.documentedArtworksTotal
          : read.documentedArtworksTotal,
      authoredArtworksUnavailable: read.authoredArtworksUnavailable,
      documentedArtworksUnavailable: read.documentedArtworksUnavailable,
      artistCollections: read.collectionsUnavailable
          ? previous.artistCollections
          : read.artistCollections,
      collectionsUnavailable: read.collectionsUnavailable,
      artistEvents:
          read.eventsUnavailable ? previous.artistEvents : read.artistEvents,
      eventsUnavailable: read.eventsUnavailable,
      fetchedAt: read.fetchedAt,
    );
  }

  static Future<ProfilePackage?> loadPublicProfilePackage(
    String walletAddress, {
    bool forceRefresh = false,
    bool includePosts = true,
    bool includeShowcase = true,
    String? username,
  }) async {
    final critical = await loadPublicProfileCriticalPackage(
      walletAddress,
      forceRefresh: forceRefresh,
      username: username,
    );
    if (critical == null || !critical.isComplete) return null;

    final extended = (includePosts || includeShowcase)
        ? await loadPublicProfileExtendedPackage(
            critical.user.id,
            forceRefresh: forceRefresh,
            includePosts: includePosts,
            includeShowcase: includeShowcase,
            user: critical.user,
          )
        : getCachedExtendedPackage(critical.user.id, allowStale: true);

    return ProfilePackage.fromParts(
      critical: critical,
      extended: extended,
    );
  }

  static ProfileCriticalPackage? getCachedCriticalPackage(
    String walletAddress, {
    bool allowStale = true,
  }) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return null;
    final cached =
        _criticalCache[wallet] ?? _criticalCache[WalletUtils.normalize(wallet)];
    if (cached == null || !cached.isComplete) return null;
    final fresh = cached.isFresh(cacheTtl);
    if (!allowStale && !fresh) return null;
    if (allowStale && !fresh) {
      _debugTelemetry('profile_package_critical_stale_hit', wallet: wallet);
    }
    return cached;
  }

  static ProfileExtendedPackage? getCachedExtendedPackage(
    String walletAddress, {
    bool allowStale = true,
  }) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return null;
    return _extendedCache[wallet] ??
        _extendedCache[WalletUtils.normalize(wallet)];
  }

  static ProfilePackage? getCachedPackage(
    String walletAddress, {
    bool allowStale = true,
  }) {
    final critical = getCachedCriticalPackage(
      walletAddress,
      allowStale: allowStale,
    );
    if (critical == null) return null;
    return ProfilePackage.fromParts(
      critical: critical,
      extended: getCachedExtendedPackage(walletAddress, allowStale: allowStale),
    );
  }

  static Future<ProfileCriticalPackage?> prefetchPublicProfileCriticalPackage(
    String walletAddress, {
    bool forceRefresh = false,
    String? username,
  }) {
    return loadPublicProfileCriticalPackage(
      walletAddress,
      forceRefresh: forceRefresh,
      username: username,
    );
  }

  /// Prefetch for a public entry: the outcome carries a failed lookup through
  /// to the screen that takes over the address.
  static Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>
      prefetchPublicProfileCriticalOutcome(
    String walletAddress, {
    bool forceRefresh = false,
    String? username,
  }) {
    return loadPublicProfileCriticalOutcome(
      walletAddress,
      forceRefresh: forceRefresh,
      username: username,
    );
  }

  static Future<ProfileExtendedPackage?> prefetchPublicProfileExtendedPackage(
    String walletAddress, {
    bool forceRefresh = false,
    bool includePosts = true,
    bool includeShowcase = true,
    User? user,
  }) {
    return loadPublicProfileExtendedPackage(
      walletAddress,
      forceRefresh: forceRefresh,
      includePosts: includePosts,
      includeShowcase: includeShowcase,
      user: user,
    );
  }

  static Future<ProfilePackage?> prefetchPublicProfilePackage(
    String walletAddress, {
    bool forceRefresh = false,
    String? username,
  }) {
    return loadPublicProfilePackage(
      walletAddress,
      forceRefresh: forceRefresh,
      includePosts: true,
      includeShowcase: true,
      username: username,
    );
  }

  static ProfilePackageCacheStatus cacheStatus(String walletAddress) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return ProfilePackageCacheStatus.none;
    final critical = _criticalCache[wallet];
    if (critical != null && critical.isComplete) {
      return critical.isFresh(cacheTtl)
          ? ProfilePackageCacheStatus.complete
          : ProfilePackageCacheStatus.staleComplete;
    }
    if (_failedAt.containsKey(wallet)) return ProfilePackageCacheStatus.failed;
    if (UserService.getCachedUser(wallet) != null) {
      return ProfilePackageCacheStatus.profileShellOnly;
    }
    return ProfilePackageCacheStatus.none;
  }

  static void invalidate(String walletAddress) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    _removeKeys(wallet, critical: true, extended: true);
    unawaited(_persistCriticalCache());
  }

  static void invalidateMany(Iterable<String> walletAddresses) {
    var changed = false;
    for (final walletAddress in walletAddresses) {
      final wallet = WalletUtils.canonical(walletAddress);
      if (wallet.isEmpty) continue;
      _removeKeys(wallet, critical: true, extended: true);
      changed = true;
    }
    if (changed) unawaited(_persistCriticalCache());
  }

  static void invalidateAchievements(String walletAddress) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    _removeKeys(wallet, critical: true, extended: false);
    unawaited(_persistCriticalCache());
  }

  static void invalidatePosts(String walletAddress) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    _removeKeys(wallet, critical: false, extended: true);
  }

  static void invalidateShowcase(String walletAddress) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    _removeKeys(wallet, critical: false, extended: true);
  }

  static void patchUser(
    String walletAddress,
    User Function(User current) patch,
  ) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    final critical = _criticalCache[wallet];
    if (critical == null) return;
    final nextUser = patch(critical.user);
    _storeCriticalPackage(critical.copyWith(user: nextUser));
  }

  static void patchStats(String walletAddress, Map<String, int> patch) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty || patch.isEmpty) return;
    final critical = _criticalCache[wallet];
    if (critical == null) return;
    final updatedStats = <String, int>{...critical.publicStats, ...patch};
    _storeCriticalPackage(
      critical.copyWith(
        publicStats: updatedStats,
        user: critical.user.copyWith(
          postsCount: updatedStats['posts'] ?? critical.user.postsCount,
          followersCount:
              updatedStats['followers'] ?? critical.user.followersCount,
          followingCount:
              updatedStats['following'] ?? critical.user.followingCount,
        ),
      ),
    );
  }

  /// Patches every cached critical package of an account known by identity
  /// (account UUID or profile id) rather than by wallet. Walletless accounts
  /// are stored under their resolved profile id, so the wallet-keyed
  /// [patchUser] cannot reach them.
  static void patchUserByIdentity(
    String identity,
    User Function(User current) patch,
  ) {
    _patchByIdentity(
      identity,
      (critical) => critical.copyWith(user: patch(critical.user)),
    );
  }

  /// Identity-keyed variant of [patchStats]; see [patchUserByIdentity].
  static void patchStatsByIdentity(String identity, Map<String, int> patch) {
    if (patch.isEmpty) return;
    _patchByIdentity(identity, (critical) {
      final updatedStats = <String, int>{...critical.publicStats, ...patch};
      return critical.copyWith(
        publicStats: updatedStats,
        user: critical.user.copyWith(
          postsCount: updatedStats['posts'] ?? critical.user.postsCount,
          followersCount:
              updatedStats['followers'] ?? critical.user.followersCount,
          followingCount:
              updatedStats['following'] ?? critical.user.followingCount,
        ),
      );
    });
  }

  static void _patchByIdentity(
    String identity,
    ProfileCriticalPackage Function(ProfileCriticalPackage current) transform,
  ) {
    _syncCacheScope();
    final id = WalletUtils.canonical(identity);
    if (id.isEmpty) return;
    final keys = <String>[
      for (final entry in _criticalCache.entries)
        if (entry.key == id ||
            WalletUtils.canonical(entry.value.user.id) == id ||
            // A walletless profile is cached under its profile UUID while the
            // follow mutation knows it by its account UUID (User.userId).
            WalletUtils.canonical(entry.value.user.userId) == id)
          entry.key,
    ];
    if (keys.isEmpty) return;
    for (final key in keys) {
      final current = _criticalCache[key];
      if (current != null) _criticalCache[key] = transform(current);
    }
    unawaited(_persistCriticalCache());
  }

  static void patchPosts(
    String walletAddress,
    List<CommunityPost> posts, {
    bool updateCount = true,
  }) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    final current = _extendedCache[wallet];
    _storeExtendedPackage(
      wallet,
      (current ?? ProfileExtendedPackage(fetchedAt: DateTime.now())).copyWith(
        initialPosts: List<CommunityPost>.from(posts),
        fetchedAt: DateTime.now(),
      ),
    );
    if (updateCount) {
      patchStats(wallet, <String, int>{'posts': posts.length});
    }
  }

  static void patchAchievementResult(
    String walletAddress,
    backend.AchievementEventResult result,
  ) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    final critical = _criticalCache[wallet];
    if (critical == null) return;

    final progressById = <String, legacy.AchievementProgress>{
      for (final item in critical.achievementProgress) item.achievementId: item,
    };
    for (final progress in result.progress) {
      final code = progress.achievementCode.trim();
      if (code.isEmpty) continue;
      progressById[code] = legacy.AchievementProgress(
        achievementId: code,
        currentProgress: progress.currentProgress,
        isCompleted: progress.isCompleted,
        completedDate: progress.completedAt,
      );
    }
    for (final unlocked in result.unlocked) {
      final code = unlocked.code.trim();
      if (code.isEmpty) continue;
      final current = progressById[code];
      progressById[code] = legacy.AchievementProgress(
        achievementId: code,
        currentProgress: current?.currentProgress ?? 1,
        isCompleted: true,
        completedDate: unlocked.unlockedAt ?? current?.completedDate,
      );
    }

    final nextProgress = progressById.values.toList(growable: false);
    _storeCriticalPackage(
      critical.copyWith(
        achievementProgress: nextProgress,
        user: critical.user.copyWith(achievementProgress: nextProgress),
        fetchedAt: DateTime.now(),
      ),
    );
  }

  @visibleForTesting
  static void clearMemoryCacheForTesting() {
    _criticalCache.clear();
    _extendedCache.clear();
    _criticalInFlight.clear();
    _extendedInFlight.clear();
    _failedAt.clear();
    _criticalInvalidationEpoch.clear();
    _extendedInvalidationEpoch.clear();
    _persistentCacheLoaded = false;
  }

  @visibleForTesting
  static void setCachedCriticalPackageForTesting(
    ProfileCriticalPackage critical,
  ) {
    _storeCriticalPackage(critical, persist: false);
  }

  @visibleForTesting
  static void setCachedExtendedPackageForTesting(
    String walletAddress,
    ProfileExtendedPackage extended,
  ) {
    _storeExtendedPackage(walletAddress, extended);
  }

  @visibleForTesting
  static void setCachedPackageForTesting(ProfilePackage package) {
    _storeCriticalPackage(package.critical, persist: false);
    final extended = package.extended;
    if (extended != null) {
      _storeExtendedPackage(package.user.id, extended);
    }
  }

  static Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>
      _loadFreshPublicProfileCriticalOutcome(
    _ProfileLookup lookup, {
    required int sessionEpoch,
    required bool includeFollowState,
  }) async {
    try {
      final critical = await _loadFreshPublicProfileCriticalPackage(
        lookup,
        sessionEpoch: sessionEpoch,
        includeFollowState: includeFollowState,
      );
      return critical == null
          ? const PublicEntityNotFound()
          : PublicEntityFound(critical);
    } catch (error) {
      return classifyPublicEntityLoadError<ProfileCriticalPackage>(error);
    }
  }

  static Future<ProfileCriticalPackage?> _loadFreshPublicProfileCriticalPackage(
    _ProfileLookup lookup, {
    required int sessionEpoch,
    required bool includeFollowState,
  }) async {
    final hasIdentifier = lookup.wallet.isNotEmpty;
    final canPrefetchWalletPackage = hasIdentifier && !lookup.isUuid;

    // Rethrows so a failed lookup stays distinguishable from a missing profile.
    final userFuture = hasIdentifier
        ? UserService.getUserById(
            lookup.wallet,
            forceRefresh: true,
            includeAchievements: false,
            includeFollowState: includeFollowState,
            rethrowErrors: true,
          )
        : UserService.getUserByUsername(
            lookup.username ?? '',
            forceRefresh: true,
            includeAchievements: false,
            includeFollowState: includeFollowState,
            rethrowErrors: true,
          );

    final achievementFuture = canPrefetchWalletPackage
        ? UserService.loadPublicAchievementSummaryResult(lookup.wallet)
        : null;
    final statsFuture =
        canPrefetchWalletPackage ? _loadPublicStats(lookup.wallet) : null;

    final userShell = await userFuture;
    if (userShell == null) return null;

    final resolvedWallet = WalletUtils.canonical(userShell.id);
    final canUsePrefetchedPackage = canPrefetchWalletPackage &&
        WalletUtils.equals(lookup.wallet, resolvedWallet);
    final achievementResult = canUsePrefetchedPackage
        ? await achievementFuture!
        : await UserService.loadPublicAchievementSummaryResult(resolvedWallet);
    final stats = canUsePrefetchedPackage
        ? await statsFuture!
        : await _loadPublicStats(resolvedWallet);

    final statsWithFallback = <String, int>{
      'posts': userShell.postsCount,
      'followers': userShell.followersCount,
      'following': userShell.followingCount,
      ...stats,
    };

    final user = userShell.copyWith(
      postsCount: statsWithFallback['posts'],
      followersCount: statsWithFallback['followers'],
      followingCount: statsWithFallback['following'],
      achievementProgress: achievementResult.progress,
      achievementDefinitions: achievementResult.definitions,
    );

    final critical = ProfileCriticalPackage(
      user: user,
      achievementProgress: achievementResult.progress,
      achievementDefinitions: achievementResult.definitions,
      publicStats: statsWithFallback,
      fetchedAt: DateTime.now(),
      isComplete: achievementResult.isResolved,
      achievementsUnavailable: achievementResult.unavailable,
    );

    return critical;
  }

  static Future<ProfileExtendedPackage?> _loadFreshPublicProfileExtendedPackage(
    String walletAddress, {
    required bool includePosts,
    required bool includeShowcase,
    User? user,
  }) async {
    final wallet = WalletUtils.canonical(walletAddress);
    final effectiveUser = user ??
        getCachedCriticalPackage(wallet, allowStale: true)?.user ??
        UserService.getCachedUser(wallet);

    final postsFuture = includePosts
        ? _loadInitialPosts(
            effectiveUser,
            fallbackWalletAddress: wallet,
          )
        : Future<List<CommunityPost>?>.value(null);
    final showcaseFuture = includeShowcase && effectiveUser != null
        ? _loadShowcase(effectiveUser, wallet)
        : Future<_ProfileShowcasePayload>.value(
            const _ProfileShowcasePayload(),
          );

    final results = await Future.wait<dynamic>([
      postsFuture,
      showcaseFuture,
    ]);
    final showcase = results[1] as _ProfileShowcasePayload;
    return ProfileExtendedPackage(
      initialPosts: results[0] as List<CommunityPost>?,
      postsUnavailable: includePosts && results[0] == null,
      artistArtworks: showcase.artworks,
      documentedArtworks: showcase.documentedArtworks,
      authoredArtworksTotal: showcase.authoredArtworksTotal,
      documentedArtworksTotal: showcase.documentedArtworksTotal,
      authoredArtworksUnavailable: showcase.authoredArtworksUnavailable,
      documentedArtworksUnavailable: showcase.documentedArtworksUnavailable,
      artistCollections: showcase.collections,
      collectionsUnavailable: showcase.collectionsUnavailable,
      artistEvents: showcase.events,
      eventsUnavailable: showcase.eventsUnavailable,
      fetchedAt: DateTime.now(),
    );
  }

  static Future<Map<String, int>> _loadPublicStats(String walletAddress) async {
    // Two requests: a backend without the authorship contract rejects the
    // authorship metrics with 400, which must not cost the base counters.
    final results = await Future.wait(<Future<Map<String, int>>>[
      _loadPublicStatsFor(walletAddress, const <String>[
        'posts',
        'followers',
        'following',
        'publicStreetArtAdded',
      ]),
      _loadPublicStatsFor(walletAddress, const <String>[
        'authoredArtworks',
        'documentedArtworks',
      ]),
    ]);
    return <String, int>{...results[0], ...results[1]};
  }

  static Future<Map<String, int>> _loadPublicStatsFor(
    String walletAddress,
    List<String> metrics,
  ) async {
    try {
      final snapshot = await StatsApiService().fetchSnapshot(
        entityType: 'user',
        entityId: walletAddress,
        metrics: metrics,
        scope: 'public',
        forceRefresh: true,
      );
      return Map<String, int>.from(snapshot.counters);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageService._loadPublicStats($metrics): $e');
      }
      return const <String, int>{};
    }
  }

  static Future<List<CommunityPost>?> _loadInitialPosts(
    User? profile, {
    required String fallbackWalletAddress,
  }) async {
    final author = profilePostAuthorFilter(
      profile,
      fallbackWalletAddress: fallbackWalletAddress,
    );
    if (!author.isScoped) return const <CommunityPost>[];
    try {
      final posts = await BackendApiService().getCommunityPosts(
        page: 1,
        limit: 20,
        authorWallet: author.authorWallet,
        authorUserId: author.authorUserId,
        publicOnly: true,
      );
      return posts.where(author.matches).toList(growable: false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageService._loadInitialPosts: $e');
      }
      return null;
    }
  }

  /// Removes records the API explicitly marks as private, hidden, inactive,
  /// or not yet published. Missing visibility fields remain eligible because
  /// these records came from an anonymous public profile read.
  static List<Map<String, dynamic>> publicProfileRecords(
    Iterable<Map<String, dynamic>> records,
  ) =>
      records
          .where(_isPublicProfileRecord)
          .map((record) => Map<String, dynamic>.from(record))
          .toList(growable: false);

  static bool _isPublicProfileRecord(Map<String, dynamic> record) {
    for (final key in const <String>[
      'isPublic',
      'is_public',
      'public',
      'published',
      'isPublished',
      'is_published',
      'isActive',
      'is_active',
    ]) {
      if (record.containsKey(key) && _explicitFalse(record[key])) return false;
    }
    for (final key in const <String>[
      'isPrivate',
      'is_private',
      'private',
      'isDraft',
      'is_draft',
      'draft',
      'isHidden',
      'is_hidden',
      'deleted',
      'isDeleted',
      'is_deleted',
    ]) {
      if (record.containsKey(key) && _explicitTrue(record[key])) return false;
    }
    final visibility = (record['visibility'] ?? record['privacy'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (visibility.isNotEmpty &&
        visibility != 'public' &&
        visibility != 'published') {
      return false;
    }
    final status = (record['status'] ??
            record['publicationStatus'] ??
            record['publication_status'] ??
            record['moderationStatus'] ??
            record['moderation_status'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    return !const <String>{
      'draft',
      'private',
      'unpublished',
      'pending',
      'rejected',
      'hidden',
      'deleted',
      'inactive',
    }.contains(status);
  }

  static bool _explicitFalse(dynamic value) {
    if (value == false || value == 0) return true;
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'false' || normalized == '0' || normalized == 'no';
  }

  static bool _explicitTrue(dynamic value) {
    if (value == true || value == 1) return true;
    final normalized = value?.toString().trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }

  /// Authored and documented artwork sections of a profile. Older backends
  /// ignore `relationship` and answer with the legacy mixed list; that list is
  /// kept as authored and documented stays empty so nothing is double-counted.
  ///
  /// Read as a visitor, so that what is shown is what others see and drafts do
  /// not use up the few places. Only the owner of a private profile reads as
  /// themselves ([asOwner]): a visitor's answer would be empty.
  static Future<ProfileArtworkSections> loadProfileArtworkSections(
    String walletAddress, {
    int limit = 6,
    bool asOwner = false,
    User? user,
    String? authorProfileId,
    String legacyWalletAddress = '',
  }) async {
    final api = BackendApiService();
    final linkedWallet = user?.walletAddress?.trim().isNotEmpty == true
        ? user!.walletAddress!.trim()
        : legacyWalletAddress.trim();
    final profileId = (authorProfileId ?? user?.profileId ?? '').trim();
    if (linkedWallet.isEmpty && profileId.isNotEmpty) {
      final authored = await api.getArtworks(
        authorProfileId: profileId,
        limit: 200,
      );
      ProfileArtworksPage? documented;
      try {
        documented = await api.getProfileArtworks(
          profileId,
          relationship: 'documented',
          limit: limit,
          includeAuth: asOwner,
        );
      } catch (_) {}
      final rawItems = authored
          .take(200)
          .map((artwork) => artwork.toMap())
          .toList(growable: false);
      final items = publicProfileRecords(rawItems);
      final rawDocumented = documented?.items ?? const <Map<String, dynamic>>[];
      final publicDocumented = publicProfileRecords(rawDocumented);
      final documentedHonoured =
          documented != null && documented.relationshipHonoured;
      return ProfileArtworkSections(
        authored: items,
        documented: documentedHonoured
            ? publicDocumented
            : const <Map<String, dynamic>>[],
        authoredTotal: items.length == rawItems.length ? authored.length : null,
        documentedTotal: documentedHonoured &&
                publicDocumented.length == rawDocumented.length
            ? documented.total
            : null,
        documentedUnavailable: documented == null,
      );
    }
    if (linkedWallet.isEmpty &&
        user != null &&
        RegExp(r'^[0-9a-f-]{36}$', caseSensitive: false).hasMatch(user.id)) {
      // A UUID without explicit profileId is not enough to choose between the
      // account and profile namespaces; do not query with the ambiguous ID.
      return const ProfileArtworkSections();
    }

    final authoredFuture = api
        .getProfileArtworks(
          linkedWallet.isNotEmpty ? linkedWallet : walletAddress,
          relationship: 'authored',
          limit: limit,
          includeAuth: asOwner,
        )
        .then<ProfileArtworksPage?>(
          (page) => page,
          onError: (_) => null,
        );
    // A documented-scope failure must not hide the authored showcase.
    final documentedFuture = api
        .getProfileArtworks(
          linkedWallet.isNotEmpty ? linkedWallet : walletAddress,
          relationship: 'documented',
          limit: limit,
          includeAuth: asOwner,
        )
        .then<ProfileArtworksPage?>(
          (page) => page,
          onError: (_) => null,
        );

    final authored = await authoredFuture;
    final documented = await documentedFuture;
    if (authored == null) {
      // Works that did not load must not hide the public art that did.
      final documentedRead =
          documented != null && documented.relationshipHonoured;
      final rawDocumented = documented?.items ?? const <Map<String, dynamic>>[];
      final publicDocumented = publicProfileRecords(rawDocumented);
      return ProfileArtworkSections(
        documented:
            documentedRead ? publicDocumented : const <Map<String, dynamic>>[],
        documentedTotal:
            documentedRead && publicDocumented.length == rawDocumented.length
                ? documented.total
                : null,
        authoredUnavailable: true,
        documentedUnavailable: documented == null,
      );
    }
    final scopeHonoured = authored.relationshipHonoured;
    final documentedHonoured =
        scopeHonoured && documented != null && documented.relationshipHonoured;

    final rawAuthored = authored.items;
    final rawDocumented = documented?.items ?? const <Map<String, dynamic>>[];
    final publicAuthored = publicProfileRecords(rawAuthored);
    final publicDocumented = publicProfileRecords(rawDocumented);
    return ProfileArtworkSections(
      authored: publicAuthored,
      documented: documentedHonoured
          ? publicDocumented
          : const <Map<String, dynamic>>[],
      authoredTotal:
          scopeHonoured && publicAuthored.length == rawAuthored.length
              ? authored.total
              : null,
      documentedTotal:
          documentedHonoured && publicDocumented.length == rawDocumented.length
              ? documented.total
              : null,
      documentedUnavailable: documented == null,
    );
  }

  static Future<_ProfileShowcasePayload> _loadShowcase(
    User user,
    String walletAddress,
  ) async {
    final isCreator = user.isArtist || user.isInstitution;
    final hostUserId = profileEventHostUserId(user.userId);

    try {
      final api = BackendApiService();
      final sectionsFuture = loadProfileArtworkSections(
        walletAddress,
        limit: 6,
        user: user,
      ).then<ProfileArtworkSections?>((value) => value,
          onError: (_, __) => null);
      final collectionsFuture = api
          .getCollectionsForProfile(walletAddress: walletAddress, limit: 6)
          .then<List<Map<String, dynamic>>?>(
            (value) => value,
            onError: (_, __) => null,
          );
      final eventsFuture = isCreator
          ? api
              .listEventsForProfile(
                limit: 100,
                hostUserId: hostUserId,
              )
              .then<List<Map<String, dynamic>>?>(
                (value) => value,
                onError: (_, __) => null,
              )
          : Future.value(const <Map<String, dynamic>>[]);

      final results = await Future.wait<dynamic>([
        sectionsFuture,
        collectionsFuture,
        eventsFuture,
      ]);

      final sections = results[0] as ProfileArtworkSections?;

      final rawEvents = results[2] as List<Map<String, dynamic>>?;
      final events = profileEventShowcase(
        publicProfileRecords(rawEvents ?? const <Map<String, dynamic>>[]),
        walletAddress: walletAddress,
        hostUserId: hostUserId,
      );
      final rawAuthored = sections?.authored ?? const <Map<String, dynamic>>[];
      final rawDocumented =
          sections?.documented ?? const <Map<String, dynamic>>[];
      final authored = publicProfileRecords(rawAuthored);
      final documented = publicProfileRecords(rawDocumented);
      final rawCollections = (results[1] as List<Map<String, dynamic>>?) ??
          const <Map<String, dynamic>>[];
      final collections = publicProfileRecords(rawCollections);

      return _ProfileShowcasePayload(
        artworks: authored,
        documentedArtworks: documented,
        authoredArtworksTotal: authored.length == rawAuthored.length
            ? sections?.authoredTotal
            : null,
        documentedArtworksTotal: documented.length == rawDocumented.length
            ? sections?.documentedTotal
            : null,
        authoredArtworksUnavailable:
            sections?.authoredUnavailable ?? (sections == null),
        documentedArtworksUnavailable:
            sections?.documentedUnavailable ?? (sections == null),
        collectionsUnavailable: results[1] == null,
        eventsUnavailable: isCreator && rawEvents == null,
        collections: collections,
        events: events,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageService._loadShowcase: $e');
      }
      return _ProfileShowcasePayload(
        authoredArtworksUnavailable: true,
        documentedArtworksUnavailable: true,
        collectionsUnavailable: true,
        eventsUnavailable: isCreator,
      );
    }
  }

  static void _storeCriticalPackage(
    ProfileCriticalPackage critical, {
    bool persist = true,
  }) {
    _syncCacheScope();
    if (!critical.isComplete) return;
    final wallet = WalletUtils.canonical(critical.user.id);
    if (wallet.isEmpty) return;
    _criticalCache[wallet] = critical;
    _criticalCache[WalletUtils.normalize(wallet)] = critical;
    _failedAt.remove(wallet);
    if (persist) {
      unawaited(_persistCriticalCache());
    }
  }

  static void _storeExtendedPackage(
    String walletAddress,
    ProfileExtendedPackage extended,
  ) {
    _syncCacheScope();
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return;
    _extendedCache[wallet] = extended;
    _extendedCache[WalletUtils.normalize(wallet)] = extended;
  }

  static void _removeKeys(
    String wallet, {
    required bool critical,
    required bool extended,
  }) {
    final normalized = WalletUtils.normalize(wallet);
    final keys = <String>{wallet, normalized};
    if (critical) {
      _bumpEpoch(_criticalInvalidationEpoch, keys);
      for (final key in keys) {
        _criticalCache.remove(key);
        _failedAt.remove(key);
      }
      _criticalInFlight.removeWhere(
        (key, _) => keys.contains(key) || key.startsWith('$wallet|'),
      );
    }
    if (extended) {
      _bumpEpoch(_extendedInvalidationEpoch, keys);
      for (final key in keys) {
        _extendedCache.remove(key);
      }
      _extendedInFlight.removeWhere(
        (key, _) => keys.contains(key) || key.startsWith('$wallet|'),
      );
    }
  }

  static void _bumpEpoch(Map<String, int> epochs, Set<String> keys) {
    for (final key in keys) {
      if (key.isEmpty) continue;
      epochs[key] = (epochs[key] ?? 0) + 1;
    }
  }

  static bool _criticalInvalidatedSince(String walletAddress, int startEpoch) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return false;
    return (_criticalInvalidationEpoch[wallet] ?? 0) != startEpoch;
  }

  static bool _extendedInvalidatedSince(String walletAddress, int startEpoch) {
    final wallet = WalletUtils.canonical(walletAddress);
    if (wallet.isEmpty) return false;
    return (_extendedInvalidationEpoch[wallet] ?? 0) != startEpoch;
  }

  static Future<void> _ensurePersistentCacheLoaded(int sessionEpoch) async {
    if (_persistentCacheLoaded) return;
    _persistentCacheLoaded = true;
    try {
      final decoded = await AccountCacheStore.read(_criticalCachePrefsKey);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        try {
          final payload = entry.value;
          if (payload is! Map) continue;
          final map = Map<String, dynamic>.from(payload);
          final critical = map['critical'] is Map
              ? ProfileCriticalPackage.fromJson(
                  Map<String, dynamic>.from(map['critical'] as Map),
                )
              : ProfilePackage.fromJson(map).critical;
          if (!critical.isComplete) continue;
          if (!critical.isFresh(const Duration(hours: 24))) continue;
          if (sessionEpoch != _sessionEpoch) {
            // The session that replaces this one loads its own copy.
            _persistentCacheLoaded = false;
            return;
          }
          _storeCriticalPackage(critical, persist: false);
        } catch (_) {}
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProfilePackageService._ensurePersistentCacheLoaded: $e');
      }
    }
  }

  static Future<void> _persistCriticalCache() async {
    _syncCacheScope();
    final account = _cacheOwner;
    final generation = _cacheGeneration;
    try {
      final entries = _criticalCache.entries
          .where((entry) =>
              WalletUtils.canonical(entry.key) == entry.key &&
              WalletUtils.looksLikeWallet(entry.key))
          .map((entry) => MapEntry(entry.key, entry.value))
          .toList(growable: false)
        ..sort((a, b) => b.value.fetchedAt.compareTo(a.value.fetchedAt));
      final limited = entries.take(_maxPersistedPackages);
      final payload = <String, dynamic>{
        for (final entry in limited) entry.key: entry.value.toJson(),
      };
      await AccountCacheStore.write(_criticalCachePrefsKey, payload,
          account: account, generation: generation);
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('ProfilePackageService._persistCriticalCache: $e');
      }
    }
  }

  static void _debugTelemetry(
    String event, {
    String? wallet,
    int? value,
  }) {
    if (!kDebugMode) return;
    final suffix = <String>[
      if (wallet != null && wallet.isNotEmpty) 'wallet=$wallet',
      if (value != null) 'value=$value',
    ].join(' ');
    AppConfig.debugPrint(
      suffix.isEmpty
          ? 'ProfilePackageService.telemetry $event'
          : 'ProfilePackageService.telemetry $event $suffix',
    );
  }
}

class _ProfileLookup {
  _ProfileLookup(String walletAddress, {String? username})
      : wallet = WalletUtils.canonical(walletAddress),
        username = username?.trim().replaceFirst(RegExp(r'^@+'), '');

  final String wallet;
  final String? username;

  bool get isUuid => RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      ).hasMatch(wallet);

  bool get hasLookup =>
      wallet.isNotEmpty || (username != null && username!.isNotEmpty);

  String get requestKey =>
      wallet.isNotEmpty ? wallet : 'username:${username!.toLowerCase()}';
}

class _ProfileShowcasePayload {
  const _ProfileShowcasePayload({
    this.artworks = const <Map<String, dynamic>>[],
    this.documentedArtworks = const <Map<String, dynamic>>[],
    this.authoredArtworksTotal,
    this.documentedArtworksTotal,
    this.authoredArtworksUnavailable = false,
    this.documentedArtworksUnavailable = false,
    this.collections = const <Map<String, dynamic>>[],
    this.collectionsUnavailable = false,
    this.events = const <Map<String, dynamic>>[],
    this.eventsUnavailable = false,
  });

  final List<Map<String, dynamic>> artworks;
  final List<Map<String, dynamic>> documentedArtworks;
  final int? authoredArtworksTotal;
  final int? documentedArtworksTotal;
  final bool authoredArtworksUnavailable;
  final bool documentedArtworksUnavailable;
  final List<Map<String, dynamic>> collections;
  final bool collectionsUnavailable;
  final List<Map<String, dynamic>> events;
  final bool eventsUnavailable;
}
