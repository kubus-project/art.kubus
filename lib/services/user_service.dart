import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/config.dart';
import '../models/achievement_progress.dart';
import '../models/achievements.dart' as backend_achievements;
import '../models/profile_identity_data.dart';
import '../models/user.dart';
import 'backend_api_service.dart';
import 'account_cache_store.dart';
import 'account_identity.dart';
import 'profile_package_mutation_tracker.dart';
import 'stored_wallet_address.dart';
import 'stats_api_service.dart';
import 'achievement_service.dart' as achievement_svc;
import '../utils/avatar_media.dart';
import '../utils/media_url_resolver.dart';
import '../utils/wallet_utils.dart';
import 'user_action_logger.dart';

class UserFollowMutationResult {
  const UserFollowMutationResult({
    required this.isFollowing,
    required this.targetWallet,
    this.followersCount,
    this.followingCount,
    this.actorFollowingCount,
    this.changed,
    this.followCreated,
    this.unfollowed,
    this.removed,
    this.hasCanonicalPayload = false,
    this.pending = false,
    this.requestedIsFollowing,
  });

  final bool isFollowing;
  final String targetWallet;
  final int? followersCount;
  final int? followingCount;
  final int? actorFollowingCount;
  final bool? changed;
  final bool? followCreated;
  final bool? unfollowed;
  final bool? removed;
  final bool hasCanonicalPayload;
  final bool pending;
  final bool? requestedIsFollowing;

  bool get hasCanonicalCounters =>
      followersCount != null ||
      followingCount != null ||
      actorFollowingCount != null;
}

class UserAchievementSummaryPayload {
  const UserAchievementSummaryPayload({
    this.progress = const <AchievementProgress>[],
    this.definitions = const <backend_achievements.AchievementDefinition>[],
  });

  final List<AchievementProgress> progress;
  final List<backend_achievements.AchievementDefinition> definitions;
}

class UserAchievementSummaryResult extends UserAchievementSummaryPayload {
  const UserAchievementSummaryResult({
    super.progress = const <AchievementProgress>[],
    super.definitions = const <backend_achievements.AchievementDefinition>[],
    this.unavailable = false,
  });

  final bool unavailable;

  bool get isResolved => true;
}

class UserService {
  static final RegExp _accountIdPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static const String _followingKey = 'following_users';
  static const String _cachePrefsKey = 'user_cache_v1';
  static const String _placeholderAvatarScheme = 'placeholder://';

  // Persistence defaults: keep entries for 6 hours and cap stored entries to avoid unbounded growth
  static int _maxEntries = 500;
  static int _ttlMillis = 6 * 60 * 60 * 1000; // 6 hours

  // Simple in-memory cache for user profiles to reduce network round-trips
  static final Map<String, User> _cache = {};
  // A profile-media update can race a network profile read. Track its version
  // separately so the older response cannot replace a newly saved avatar or
  // cover when it eventually completes.
  static int _profileMediaRevision = 0;
  static final Map<String, int> _profileMediaRevisionByUser = <String, int>{};
  // Revision of the last explicit local avatar/cover save per user. Only these
  // revisions are appended to rendered URLs as a cache-busting parameter, so
  // first-time network fetches keep their stable, HTTP-cacheable URLs.
  static final Map<String, int> _profileMediaBustByUser = <String, int>{};
  // Timestamps (epoch millis) for when entries were cached
  static final Map<String, int> _cacheTimestamps = {};
  // Tracks legacy cache entries that were persisted before we stored `coverImageUrl`.
  // Used to force a one-time refresh so profile covers load without manual reload.
  static final Set<String> _legacyCacheMissingCoverKey = <String>{};
  // NOTE: Removed prior cacheVersion notifier. UI components should call
  // UserService.getUsersByWallets/getUserById for explicit fetches and not rely on
  // an implicit cache notification system.

  static String _scopeOwner = AccountCacheStore.owner;
  static int _scopeGeneration = AccountCacheStore.generation;

  static bool _scopeListenerRegistered = false;

  static void _ensureCacheScope() {
    if (!_scopeListenerRegistered) {
      _scopeListenerRegistered = true;
      AccountIdentity.addListener(_ensureCacheScope);
    }
    if (_scopeOwner == AccountCacheStore.owner &&
        _scopeGeneration == AccountCacheStore.generation) {
      return;
    }
    _scopeOwner = AccountCacheStore.owner;
    _scopeGeneration = AccountCacheStore.generation;
    _cache.clear();
    _cacheTimestamps.clear();
    _legacyCacheMissingCoverKey.clear();
    _profileMediaRevisionByUser.clear();
    _profileMediaBustByUser.clear();
  }

  // Sample users data
  static final List<User> _sampleUsers = [
    const User(
      id: 'maya_3d',
      name: 'Maya Digital',
      username: 'maya_3d',
      bio:
          'AR artist exploring the intersection of digital and physical reality. Creating immersive experiences that transform everyday spaces.',
      followersCount: 1250,
      followingCount: 189,
      postsCount: 42,
      isFollowing: false,
      isVerified: true,
      isArtist: true,
      joinedDate: 'Joined March 2024',
      achievementProgress: [
        AchievementProgress(
            achievementId: 'first_ar_view',
            currentProgress: 1,
            isCompleted: true),
        AchievementProgress(
            achievementId: 'ar_enthusiast',
            currentProgress: 10,
            isCompleted: false),
        AchievementProgress(
            achievementId: 'community_builder',
            currentProgress: 12,
            isCompleted: false),
        AchievementProgress(
            achievementId: 'early_adopter',
            currentProgress: 1,
            isCompleted: true),
      ],
    ),
    const User(
      id: 'alex_nft',
      name: 'Alex Creator',
      username: 'alex_archive',
      bio:
          'Digital archive creator exploring open cultural infrastructure through art and technology.',
      followersCount: 892,
      followingCount: 341,
      postsCount: 67,
      isFollowing: false,
      isVerified: false,
      isArtist: true,
      joinedDate: 'Joined January 2024',
      achievementProgress: [
        AchievementProgress(
            achievementId: 'first_nft_mint',
            currentProgress: 1,
            isCompleted: true),
        AchievementProgress(
            achievementId: 'nft_collector',
            currentProgress: 3,
            isCompleted: false),
        AchievementProgress(
            achievementId: 'art_supporter',
            currentProgress: 1,
            isCompleted: false),
      ],
    ),
    const User(
      id: 'sam_ar',
      name: 'Sam Artist',
      username: 'sam_ar',
      bio:
          'Interactive AR sculptor. Passionate about collaborative art that responds to viewer interaction. Let\'s build the future together! 🚀',
      followersCount: 2150,
      followingCount: 203,
      postsCount: 28,
      isFollowing: false,
      isVerified: true,
      isArtist: true,
      joinedDate: 'Joined February 2024',
      achievementProgress: [
        AchievementProgress(
            achievementId: 'first_ar_view',
            currentProgress: 1,
            isCompleted: true),
        AchievementProgress(
            achievementId: 'ar_enthusiast',
            currentProgress: 8,
            isCompleted: false),
        AchievementProgress(
            achievementId: 'first_post', currentProgress: 1, isCompleted: true),
        AchievementProgress(
            achievementId: 'art_supporter',
            currentProgress: 5,
            isCompleted: false),
      ],
    ),
    const User(
      id: 'luna_viz',
      name: 'Luna Vision',
      username: 'luna_viz',
      bio:
          'Exploring the infinite possibilities at the intersection of blockchain and creativity. Every pixel tells a story.',
      followersCount: 743,
      followingCount: 156,
      postsCount: 91,
      isFollowing: false,
      isVerified: false,
      isArtist: false,
      joinedDate: 'Joined April 2024',
      achievementProgress: [
        AchievementProgress(
            achievementId: 'first_comment',
            currentProgress: 1,
            isCompleted: true),
        AchievementProgress(
            achievementId: 'commentator',
            currentProgress: 7,
            isCompleted: false),
        AchievementProgress(
            achievementId: 'gallery_visitor',
            currentProgress: 1,
            isCompleted: true),
      ],
    ),
  ];

  /// Whether [walletAddress] refers to the currently authenticated/active user.
  ///
  /// Some endpoints (like detailed achievements) are intentionally self-only on
  /// the backend and return 403 for other wallets. Public profile viewing must
  /// not call those endpoints.
  static const List<String> _storedWalletAliases = <String>[
    'wallet_address',
    'wallet',
    'walletAddress',
  ];

  // The device wallet, not the signed-in account: this static service has no
  // provider access. It only decides whether to skip self-only endpoints.
  static Future<bool> _isCurrentUserWallet(String walletAddress) async {
    final normalizedTarget = WalletUtils.normalize(walletAddress);
    if (normalizedTarget.isEmpty) return false;

    try {
      final prefs = await SharedPreferences.getInstance();
      final stored =
          StoredWalletAddress.read(prefs, _storedWalletAliases) ?? '';
      if (stored.isEmpty) return false;
      return WalletUtils.equals(stored, normalizedTarget);
    } catch (_) {
      return false;
    }
  }

  static Future<String> _activeWalletAddressFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return WalletUtils.canonical(
          StoredWalletAddress.read(prefs, _storedWalletAliases) ?? '');
    } catch (_) {
      return '';
    }
  }

  @visibleForTesting
  static Future<String> activeWalletAddressFromPrefsForTesting() =>
      _activeWalletAddressFromPrefs();

  static String _followingKeyForWallet(String walletAddress) {
    final canonical = WalletUtils.canonical(walletAddress);
    return canonical.isEmpty ? _followingKey : '${_followingKey}_$canonical';
  }

  static Future<bool> _fetchAuthoritativeFollowState(
    String walletAddress, {
    bool fallbackToLocalOverlay = false,
  }) async {
    final scope = AccountCacheScope.capture();
    final targetWallet = WalletUtils.canonical(walletAddress);
    if (targetWallet.isEmpty) return false;
    if (await _isCurrentUserWallet(targetWallet)) return false;
    if (!scope.isCurrent) return false;

    final remote = await fetchAuthoritativeFollowState(targetWallet);
    if (!scope.isCurrent) return false;
    if (remote != null) return remote;
    if (kDebugMode) {
      debugPrint(
        'UserService._fetchAuthoritativeFollowState: failed for $targetWallet',
      );
    }
    if (fallbackToLocalOverlay) {
      final local = await _loadFollowingUsersFromPrefs();
      return scope.isCurrent &&
          local.map(WalletUtils.canonical).contains(targetWallet);
    }
    return false;
  }

  /// Reads the server's current relationship state, returning null when the
  /// request could not establish an authoritative answer.
  static Future<bool?> fetchAuthoritativeFollowState(
    String walletAddress,
  ) async {
    final scope = AccountCacheScope.capture();
    final targetWallet = WalletUtils.canonical(walletAddress);
    if (targetWallet.isEmpty) return null;
    if (await _isCurrentUserWallet(targetWallet)) {
      return scope.isCurrent ? false : null;
    }
    if (!scope.isCurrent) return null;
    try {
      final result =
          await BackendApiService().isFollowingAuthoritatively(targetWallet);
      return scope.isCurrent ? result : null;
    } catch (e) {
      if (!scope.isCurrent) return null;
      if (kDebugMode) {
        debugPrint(
          'UserService.fetchAuthoritativeFollowState: failed for $targetWallet: $e',
        );
      }
      return null;
    }
  }

  static String? _verifiedAccountId(Object? value) {
    final candidate = (value ?? '').toString().trim().toLowerCase();
    return _accountIdPattern.hasMatch(candidate) ? candidate : null;
  }

  /// The canonical account UUID for [value], or null when it is not one. A
  /// wallet or any other identifier is never mistaken for an account id.
  static String? accountIdOrNull(String? value) => _verifiedAccountId(value);

  static Future<bool?> fetchAuthoritativeFollowStateByUserId(
      String userId) async {
    final scope = AccountCacheScope.capture();
    final accountId = _verifiedAccountId(userId);
    if (accountId == null) return null;
    try {
      final result = await BackendApiService()
          .isFollowingAccountAuthoritatively(accountId);
      return scope.isCurrent ? result : null;
    } catch (e) {
      if (!scope.isCurrent) return null;
      if (kDebugMode) {
        debugPrint(
            'UserService.fetchAuthoritativeFollowStateByUserId failed: $e');
      }
      return null;
    }
  }

  static void _reconcileFollowMutationCache({
    required String targetWallet,
    required bool isFollowing,
    required bool changed,
    FollowMutationRecord? mutation,
    String? actorWallet,
    int? actorFollowingCount,
  }) {
    final canonicalTarget = WalletUtils.canonical(targetWallet);

    // A walletless target (official institution account) has no wallet-keyed
    // entry; the actor's own count below must still be reconciled.
    final targetExisting =
        canonicalTarget.isEmpty ? null : _cache[canonicalTarget];
    if (targetExisting != null) {
      final nextFollowersCount = mutation?.followersCount ??
          (() {
            final current = targetExisting.followersCount;
            if (!changed) return current;
            if (isFollowing) return current + 1;
            return current > 0 ? current - 1 : 0;
          })();
      final nextFollowingCount =
          mutation?.followingCount ?? targetExisting.followingCount;
      _cache[canonicalTarget] = targetExisting.copyWith(
        isFollowing: isFollowing,
        followersCount: nextFollowersCount,
        followingCount: nextFollowingCount,
      );
    }

    final canonicalActor = WalletUtils.canonical(actorWallet);
    if (canonicalActor.isNotEmpty) {
      final actorExisting = _cache[canonicalActor];
      if (actorExisting != null && actorFollowingCount != null) {
        _cache[canonicalActor] = actorExisting.copyWith(
          followingCount: actorFollowingCount,
        );
      }
    }

    try {
      _persistCache();
    } catch (_) {}
  }

  /// Tracks when an achievement summary fetch was last *attempted* per user.
  ///
  /// Users with zero achievements (and guests hitting auth-only endpoints)
  /// produce empty achievement lists; without this marker the cache check
  /// below would treat every such entry as incomplete and refetch the full
  /// profile + achievements on every call.
  static final Map<String, int> _achievementsCheckedAtMillis = <String, int>{};

  static bool _achievementsRecentlyChecked(String userId) {
    final ts = _achievementsCheckedAtMillis[userId] ?? 0;
    return ts > 0 && DateTime.now().millisecondsSinceEpoch - ts <= _ttlMillis;
  }

  static void _markAchievementsChecked(Iterable<String> keys) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final key in keys) {
      if (key.isEmpty) continue;
      _achievementsCheckedAtMillis[key] = now;
    }
  }

  /// [rethrowErrors] is for public-entry loads that must tell a failed lookup
  /// from a missing profile (see `PublicEntityLoadOutcome`). The default keeps
  /// the null-on-error contract that general callers depend on.
  static Future<User?> getUserById(String userId,
      {bool forceRefresh = false,
      bool includeAchievements = true,
      bool rethrowErrors = false}) async {
    _ensureCacheScope();
    final sessionEpoch = BackendApiService().authSessionEpoch;
    try {
      // Consult cache first (unless caller requests fresh data)
      if (!forceRefresh) {
        if (userId.isNotEmpty && _cache.containsKey(userId)) {
          // Check TTL
          try {
            final ts = _cacheTimestamps[userId] ?? 0;
            if (ts > 0 &&
                DateTime.now().millisecondsSinceEpoch - ts > _ttlMillis) {
              // expired
              _cache.remove(userId);
              _cacheTimestamps.remove(userId);
              _legacyCacheMissingCoverKey.remove(userId);
            } else {
              // Force a one-time refresh for legacy cache entries that predate
              // coverImageUrl persistence so profile covers load automatically.
              final cached = _cache[userId];
              final hasAchievementPackage = cached != null &&
                  (cached.achievementDefinitions.isNotEmpty ||
                      cached.achievementProgress.isNotEmpty ||
                      _achievementsRecentlyChecked(userId));
              if (!_legacyCacheMissingCoverKey.contains(userId) &&
                  (!includeAchievements || hasAchievementPackage)) {
                return cached;
              }
            }
          } catch (_) {
            final cached = _cache[userId];
            final hasAchievementPackage = cached != null &&
                (cached.achievementDefinitions.isNotEmpty ||
                    cached.achievementProgress.isNotEmpty ||
                    _achievementsRecentlyChecked(userId));
            if (!_legacyCacheMissingCoverKey.contains(userId) &&
                (!includeAchievements || hasAchievementPackage)) {
              return cached;
            }
          }
        }
      }
    } catch (_) {}
    final mediaRevisionAtRequestStart = _profileMediaRevision;
    try {
      // Fetch a public profile by wallet, profile UUID, account UUID, or
      // username. Canonical public pages use the profile UUID, while community
      // payloads normally resolve to the wallet before reaching this method.
      final profile = await BackendApiService().getProfileByWallet(userId);

      final profileRoles = ProfileIdentityRoles.fromProfileMap(profile);
      final accountUserId =
          _verifiedAccountId(profile['userId'] ?? profile['user_id']);
      final rawProfileWallet = (profile['walletAddress'] ??
              profile['wallet_address'] ??
              profile['wallet'] ??
              '')
          .toString()
          .trim();
      final publicWalletAddress = WalletUtils.looksLikeWallet(rawProfileWallet)
          ? WalletUtils.canonical(rawProfileWallet)
          : '';
      final resolvedWallet = WalletUtils.canonical(
        (profile['targetWallet'] ??
                profile['target_wallet'] ??
                profile['walletAddress'] ??
                profile['wallet'] ??
                profile['wallet_address'] ??
                profile['publicKey'] ??
                profile['public_key'] ??
                profile['publicActorId'] ??
                profile['public_actor_id'] ??
                profile['profileId'] ??
                profile['profile_id'] ??
                userId)
            .toString(),
      );
      final profileIsFollowing =
          profile['isFollowing'] == true || profile['is_following'] == true;
      final hasTopLevelFollowers = profile.containsKey('followersCount') ||
          profile.containsKey('followers_count') ||
          profile.containsKey('followers');
      final hasTopLevelFollowing = profile.containsKey('followingCount') ||
          profile.containsKey('following_count') ||
          profile.containsKey('following');
      final topLevelFollowers = hasTopLevelFollowers
          ? _parseInt(profile['followersCount'] ??
              profile['followers_count'] ??
              profile['followers'])
          : 0;
      final topLevelFollowing = hasTopLevelFollowing
          ? _parseInt(profile['followingCount'] ??
              profile['following_count'] ??
              profile['following'])
          : 0;
      final isFollowing = profileIsFollowing
          ? true
          : accountUserId != null
              ? (await fetchAuthoritativeFollowStateByUserId(accountUserId) ??
                  false)
              : await _fetchAuthoritativeFollowState(resolvedWallet);
      // Try to parse embedded stats if the profile payload contains them
      int followersFromProfile = topLevelFollowers;
      int followingFromProfile = topLevelFollowing;
      int postsFromProfile = 0;
      try {
        final stats =
            profile['stats'] ?? profile['statistics'] ?? profile['meta'];
        if (stats is Map<String, dynamic>) {
          followersFromProfile = hasTopLevelFollowers
              ? followersFromProfile
              : _parseInt(stats['followers'] ??
                  stats['followersCount'] ??
                  stats['followers_count']);
          followingFromProfile = hasTopLevelFollowing
              ? followingFromProfile
              : _parseInt(stats['following'] ??
                  stats['followingCount'] ??
                  stats['following_count']);
          postsFromProfile = _parseInt(
              stats['posts'] ?? stats['postsCount'] ?? stats['posts_count']);
        }
      } catch (_) {}
      UserAchievementSummaryPayload achievementSummary =
          const UserAchievementSummaryPayload();
      if (includeAchievements) {
        try {
          achievementSummary =
              await loadPublicAchievementSummary(resolvedWallet);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
                'UserService.getUserById: failed to load achievements for $resolvedWallet: $e');
          }
        }
        _markAchievementsChecked([userId, resolvedWallet]);
      }

      List<String> fieldOfWork = const <String>[];
      int yearsActive = 0;
      try {
        final artistInfo = profile['artistInfo'] ?? profile['artist_info'];
        if (artistInfo is Map<String, dynamic>) {
          final rawSpecialty = artistInfo['specialty'] ??
              artistInfo['fieldOfWork'] ??
              artistInfo['field_of_work'];
          if (rawSpecialty is List) {
            fieldOfWork = rawSpecialty
                .map((v) => (v ?? '').toString().trim())
                .where((v) => v.isNotEmpty)
                .toList(growable: false);
          } else if (rawSpecialty is String) {
            fieldOfWork = rawSpecialty
                .split(',')
                .map((v) => v.trim())
                .where((v) => v.isNotEmpty)
                .toList(growable: false);
          }
          yearsActive = _parseInt(
              artistInfo['yearsActive'] ?? artistInfo['years_active']);
        } else {
          final raw = profile['fieldOfWork'] ?? profile['field_of_work'];
          if (raw is List) {
            fieldOfWork = raw
                .map((v) => (v ?? '').toString().trim())
                .where((v) => v.isNotEmpty)
                .toList(growable: false);
          } else if (raw is String) {
            fieldOfWork = raw
                .split(',')
                .map((v) => v.trim())
                .where((v) => v.isNotEmpty)
                .toList(growable: false);
          }
          yearsActive =
              _parseInt(profile['yearsActive'] ?? profile['years_active']);
        }
      } catch (_) {}

      // Convert backend profile to User model
      // NOTE: Do not fabricate @handles from wallet addresses. Keep username
      // as the backend-provided handle (without leading '@') or empty.
      final rawUsername = (profile['username'] ?? '').toString().trim();
      final normalizedUsername =
          rawUsername.replaceFirst(RegExp(r'^@+'), '').trim();
      final safeUsername = normalizedUsername.isNotEmpty &&
              !WalletUtils.looksLikeWallet(normalizedUsername)
          ? normalizedUsername
          : '';

      final rawDisplayName =
          (profile['displayName'] ?? profile['display_name'] ?? '')
              .toString()
              .trim();
      final safeDisplayName = rawDisplayName.isNotEmpty &&
              !WalletUtils.looksLikeWallet(rawDisplayName)
          ? rawDisplayName
          : '';

      final effectiveName = safeDisplayName.isNotEmpty
          ? safeDisplayName
          : (safeUsername.isNotEmpty ? safeUsername : 'Unknown artist');
      var user = User(
        id: resolvedWallet,
        userId: accountUserId,
        profileId: (profile['profileId'] ?? profile['profile_id'])?.toString(),
        walletAddress: publicWalletAddress.isEmpty ? null : publicWalletAddress,
        // The wallet requirement lives in User.supportsMessaging: a profile
        // without a wallet has no message target, whatever its preference.
        allowsMessages: profile['preferences'] is Map
            ? (profile['preferences']['allowMessages'] != false &&
                profile['preferences']['allow_messages'] != false)
            : true,
        name: effectiveName,
        username: safeUsername,
        bio: profile['bio']?.toString() ?? '',
        followersCount: followersFromProfile,
        followingCount: followingFromProfile,
        postsCount: postsFromProfile,
        isFollowing: isFollowing,
        isVerified: profileRoles.isVerified,
        isVerifiedSpecified: profileRoles.isVerifiedSpecified,
        isArtist: profileRoles.isArtist,
        isArtistSpecified: profileRoles.isArtistSpecified,
        isInstitution: profileRoles.isInstitution,
        isInstitutionSpecified: profileRoles.isInstitutionSpecified,
        showAchievements: _extractShowAchievements(profile),
        fieldOfWork: fieldOfWork,
        yearsActive: yearsActive,
        joinedDate: profile['createdAt'] != null
            ? 'Joined ${DateTime.parse(profile['createdAt']).month}/${DateTime.parse(profile['createdAt']).year}'
            : 'Joined recently',
        achievementProgress: achievementSummary.progress,
        achievementDefinitions: achievementSummary.definitions,
        profileImageUrl: _profilePicture(profile),
        coverImageUrl: _extractMediaCandidate(
          profile['coverImage'] ??
              profile['coverImageUrl'] ??
              profile['cover_image_url'] ??
              profile['cover_image'] ??
              profile['coverUrl'] ??
              profile['cover_url'] ??
              profile['cover'],
        ),
      );
      final resolvedMediaRevision =
          _profileMediaRevisionByUser[WalletUtils.canonical(resolvedWallet)] ??
              0;
      final lookupMediaRevision =
          _profileMediaRevisionByUser[WalletUtils.canonical(userId)] ?? 0;
      if (resolvedMediaRevision > mediaRevisionAtRequestStart ||
          lookupMediaRevision > mediaRevisionAtRequestStart) {
        final savedProfile =
            _cachedUserFor(resolvedWallet) ?? _cachedUserFor(userId);
        if (savedProfile != null) {
          user = _copyWithProfileMedia(user, savedProfile);
        }
      }
      // populate cache & timestamp
      try {
        if (user.id.isNotEmpty) {
          // Use the central cache setter to remain consistent and avoid direct cacheVersion bumps
          setUsersInCacheAuthoritative([user], sessionEpoch: sessionEpoch);
          // Legacy cache entries should force-refresh only once.
          try {
            _legacyCacheMissingCoverKey.remove(userId);
            _legacyCacheMissingCoverKey.remove(user.id);
          } catch (_) {}
        }
      } catch (_) {}
      return user;
    } catch (e) {
      if (rethrowErrors) rethrow;
      if (kDebugMode) {
        debugPrint(
            'UserService.getUserById: failed to load profile for $userId: $e');
      }
      // Return null if profile not found
      return null;
    }
  }

  static User? _cachedUserFor(String userId) {
    _ensureCacheScope();
    final canonical = WalletUtils.canonical(userId);
    return _cache[userId] ?? (canonical.isEmpty ? null : _cache[canonical]);
  }

  static User _copyWithProfileMedia(User profile, User mediaSource) => User(
        id: profile.id,
        userId: profile.userId,
        walletAddress: profile.walletAddress,
        allowsMessages: profile.allowsMessages,
        name: profile.name,
        username: profile.username,
        bio: profile.bio,
        profileImageUrl: mediaSource.profileImageUrl,
        coverImageUrl: mediaSource.coverImageUrl,
        fieldOfWork: profile.fieldOfWork,
        yearsActive: profile.yearsActive,
        followersCount: profile.followersCount,
        followingCount: profile.followingCount,
        postsCount: profile.postsCount,
        isFollowing: profile.isFollowing,
        isVerified: profile.isVerified,
        isVerifiedSpecified: profile.isVerifiedSpecified,
        isArtist: profile.isArtist,
        isArtistSpecified: profile.isArtistSpecified,
        isInstitution: profile.isInstitution,
        isInstitutionSpecified: profile.isInstitutionSpecified,
        showAchievements: profile.showAchievements,
        joinedDate: profile.joinedDate,
        achievementProgress: profile.achievementProgress,
        achievementDefinitions: profile.achievementDefinitions,
      );

  static String? _profilePicture(Map<String, dynamic> profile) {
    if (AvatarMedia.generated(profile)) return null;
    final candidate =
        profile['avatar'] ?? profile['avatar_url'] ?? profile['avatarUrl'];
    try {
      String? url;
      if (candidate == null) return null;
      if (candidate is String) {
        url = candidate.isEmpty ? null : candidate;
      } else if (candidate is Map) {
        if (candidate['url'] != null &&
            candidate['url'].toString().isNotEmpty) {
          url = candidate['url'].toString();
        } else if (candidate['httpUrl'] != null &&
            candidate['httpUrl'].toString().isNotEmpty) {
          url = candidate['httpUrl'].toString();
        } else if (candidate['ipfsUrl'] != null &&
            candidate['ipfsUrl'].toString().isNotEmpty) {
          url = candidate['ipfsUrl'].toString();
        } else if (candidate['path'] != null &&
            candidate['path'].toString().isNotEmpty) {
          url = candidate['path'].toString();
        } else {
          url = candidate.toString();
        }
      } else {
        url = candidate.toString();
      }

      if (url == null) return null;
      final trimmed = url.trim();
      if (trimmed.isEmpty) return null;
      // Treat DiceBear/placeholder URLs as missing so UI renders local portraits instead of remote SVGs
      if (isPlaceholderAvatarUrl(trimmed)) return null;
      if (trimmed.contains('api.dicebear.com') && trimmed.contains('/svg')) {
        return trimmed.replaceAll('/svg', '/png');
      }
      return trimmed;
    } catch (_) {
      return null;
    }
  }

  // Helper to extract cover/media strings from various payload shapes that may be returned.
  // This intentionally does not attempt to resolve URLs; widgets should use MediaUrlResolver.
  static String? _extractMediaCandidate(dynamic candidate) {
    try {
      if (candidate == null) return null;
      final String url = candidate is String
          ? candidate
          : candidate is Map
              ? ((candidate['url'] ??
                          candidate['httpUrl'] ??
                          candidate['ipfsUrl'] ??
                          candidate['path'] ??
                          candidate['cid'] ??
                          candidate['hash'])
                      ?.toString() ??
                  candidate.toString())
              : candidate.toString();
      final trimmed = url.trim();
      if (trimmed.isEmpty) return null;
      final lower = trimmed.toLowerCase();
      if (lower == 'null' || lower == 'undefined') return null;
      if (lower.startsWith(_placeholderAvatarScheme)) return null;
      return trimmed;
    } catch (_) {
      return null;
    }
  }

  static bool _extractShowAchievements(dynamic rawProfile) {
    try {
      if (rawProfile is! Map) return true;
      final preferences = rawProfile['preferences'];
      if (preferences is Map<String, dynamic>) {
        final direct = preferences['showAchievements'];
        if (direct is bool) return direct;
        final legacy = preferences['show_achievements'];
        if (legacy is bool) return legacy;
      } else if (preferences is Map) {
        final direct = preferences['showAchievements'];
        if (direct is bool) return direct;
        final legacy = preferences['show_achievements'];
        if (legacy is bool) return legacy;
      }
      final directTopLevel = rawProfile['showAchievements'];
      if (directTopLevel is bool) return directTopLevel;
      final legacyTopLevel = rawProfile['show_achievements'];
      if (legacyTopLevel is bool) return legacyTopLevel;
    } catch (_) {}
    return true;
  }

  /// Populate UserService internal cache with a list of users
  // By default, do not attempt to perform global cache-based UI notifications; callers should
  // explicitly trigger UI updates (e.g., call provider refresh methods) if they want to
  // reflect cache changes. The `notify` flag is kept for API compatibility but does
  // not perform any implicit global notification.
  /// [sessionEpoch] is the epoch captured when the request that fetched [users]
  /// started; a write for a session that has since ended is dropped.
  static void setUsersInCache(List<User> users, {int? sessionEpoch}) {
    _setUsersInCache(
      users,
      allowNullMediaOverwrite: false,
      sessionEpoch: sessionEpoch,
    );
  }

  /// Same as `setUsersInCache` but treats null media fields as authoritative updates.
  /// Use this when the caller has fetched a full profile payload or explicitly updated profile media.
  static void setUsersInCacheAuthoritative(List<User> users,
      {int? sessionEpoch}) {
    _setUsersInCache(
      users,
      allowNullMediaOverwrite: true,
      sessionEpoch: sessionEpoch,
    );
  }

  /// Account identity survives partial copies: an incoming value wins, and a copy
  /// that states no identity (no userId and no wallet) keeps the cached identity
  /// and messaging preference instead of resetting them.
  static User _withIdentityFrom(User incoming, User? existing) {
    if (existing == null) return incoming;
    final identityStated =
        incoming.userId != null || incoming.walletAddress != null;
    return incoming.copyWith(
      userId: incoming.userId ?? existing.userId,
      walletAddress: incoming.walletAddress ?? existing.walletAddress,
      allowsMessages:
          identityStated ? incoming.allowsMessages : existing.allowsMessages,
    );
  }

  static void _setUsersInCache(
    List<User> users, {
    required bool allowNullMediaOverwrite,
    int? sessionEpoch,
  }) {
    _ensureCacheScope();
    // A write captured under a session that has since ended is dropped whole,
    // so it reaches neither memory nor the persisted cache of the next account.
    if (sessionEpoch != null &&
        sessionEpoch != BackendApiService().authSessionEpoch) {
      return;
    }
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final u in users) {
        if (u.id.isEmpty) continue;

        final existing = _cache[u.id];
        // A stated role (true or explicit false) replaces the cached value; an
        // unstated one (partial payload, synthetic record) keeps it.
        final roles = existing == null
            ? u.roleStatements
            : existing.roleStatements.merge(u.roleStatements);
        late final User updated;
        if (allowNullMediaOverwrite || existing == null) {
          updated = u.copyWith(
            isVerified: roles.isVerified,
            isVerifiedSpecified: roles.isVerifiedSpecified,
            isArtist: roles.isArtist,
            isArtistSpecified: roles.isArtistSpecified,
            isInstitution: roles.isInstitution,
            isInstitutionSpecified: roles.isInstitutionSpecified,
          );
        } else {
          updated = User(
            id: u.id,
            name: u.name,
            username: u.username,
            bio: u.bio,
            profileImageUrl: u.profileImageUrl ?? existing.profileImageUrl,
            coverImageUrl: u.coverImageUrl ?? existing.coverImageUrl,
            followersCount: u.followersCount,
            followingCount: u.followingCount,
            postsCount: u.postsCount,
            isFollowing: u.isFollowing,
            isVerified: roles.isVerified,
            isVerifiedSpecified: roles.isVerifiedSpecified,
            isArtist: roles.isArtist,
            isArtistSpecified: roles.isArtistSpecified,
            isInstitution: roles.isInstitution,
            isInstitutionSpecified: roles.isInstitutionSpecified,
            showAchievements: u.showAchievements,
            joinedDate: u.joinedDate,
            achievementProgress: u.achievementProgress.isNotEmpty
                ? u.achievementProgress
                : existing.achievementProgress,
            achievementDefinitions: u.achievementDefinitions.isNotEmpty
                ? u.achievementDefinitions
                : existing.achievementDefinitions,
          );
        }
        _cache[u.id] = _withIdentityFrom(updated, existing);
        if (existing?.profileImageUrl != updated.profileImageUrl ||
            existing?.coverImageUrl != updated.coverImageUrl) {
          final revision = ++_profileMediaRevision;
          _profileMediaRevisionByUser[WalletUtils.canonical(u.id)] = revision;
        }
        try {
          _cacheTimestamps[u.id] = now;
        } catch (_) {}
        if (allowNullMediaOverwrite) {
          try {
            _legacyCacheMissingCoverKey.remove(u.id);
          } catch (_) {}
        }
      }
      // Persist asynchronously (best-effort)
      try {
        _persistCache();
        // prefer explicit API fetches by consumers; no implicit global cache notification
      } catch (_) {}
    } catch (_) {}
  }

  static Map<String, dynamic> _cacheUserToJson(User u, int cachedAt) {
    return {
      'id': u.id,
      // Account identity survives a restart, so a walletless account restored
      // from the cache still follows/messages by its real identity.
      if (u.userId != null) 'userId': u.userId,
      if (u.walletAddress != null) 'walletAddress': u.walletAddress,
      'allowsMessages': u.allowsMessages,
      'name': u.name,
      'username': u.username,
      'bio': u.bio,
      'followersCount': u.followersCount,
      'followingCount': u.followingCount,
      'postsCount': u.postsCount,
      'isFollowing': u.isFollowing,
      // Role keys are written only when stated, so a reload keeps unstated
      // values unstated (ProfileIdentityRoles.fromProfileMap reads key presence).
      if (u.roleStatements.isVerifiedSpecified) 'isVerified': u.isVerified,
      if (u.roleStatements.isArtistSpecified) 'isArtist': u.isArtist,
      if (u.roleStatements.isInstitutionSpecified)
        'isInstitution': u.isInstitution,
      'showAchievements': u.showAchievements,
      'joinedDate': u.joinedDate,
      'profileImageUrl': u.profileImageUrl,
      'coverImageUrl': u.coverImageUrl,
      'achievementProgress':
          u.achievementProgress.map(_achievementProgressToJson).toList(),
      'achievementDefinitions':
          u.achievementDefinitions.map(_achievementDefinitionToJson).toList(),
      'cachedAt': cachedAt,
    };
  }

  static Map<String, dynamic> _achievementProgressToJson(
      AchievementProgress progress) {
    return {
      'achievementId': progress.achievementId,
      'currentProgress': progress.currentProgress,
      'isCompleted': progress.isCompleted,
      'completedDate': progress.completedDate?.toIso8601String(),
    };
  }

  static AchievementProgress _achievementProgressFromJson(
      Map<String, dynamic> json) {
    return AchievementProgress(
      achievementId: json['achievementId']?.toString() ?? '',
      currentProgress: _parseInt(json['currentProgress']),
      isCompleted: json['isCompleted'] == true,
      completedDate: _parseDate(json['completedDate']),
    );
  }

  static Map<String, dynamic> _achievementDefinitionToJson(
      backend_achievements.AchievementDefinition definition) {
    return {
      'code': definition.code,
      'title': definition.title,
      'description': definition.description,
      'category': definition.category,
      'rarity': definition.rarity,
      'iconKey': definition.iconKey,
      'isPoap': definition.isPoap,
      'isActive': definition.isActive,
      'seasonId': definition.seasonId,
      'requiredCount': definition.requiredCount,
      'eventType': definition.eventType,
      'metricKey': definition.metricKey,
      'kub8Reward': definition.kub8Reward,
    };
  }

  static Future<void> _persistCache() async {
    try {
      _ensureCacheScope();
      final account = _scopeOwner;
      final generation = _scopeGeneration;
      // Build map of wallet -> serialized user + cachedAt
      final map = <String, dynamic>{};
      final entries = _cache.keys.toList();
      // Enforce max entries by oldest-first eviction
      if (entries.length > _maxEntries) {
        final sorted = entries
          ..sort((a, b) =>
              (_cacheTimestamps[a] ?? 0).compareTo(_cacheTimestamps[b] ?? 0));
        final keep = sorted.reversed.take(_maxEntries).toList();
        for (final k in keep) {
          final u = _cache[k]!;
          map[k] = _cacheUserToJson(
            u,
            _cacheTimestamps[k] ?? DateTime.now().millisecondsSinceEpoch,
          );
        }
      } else {
        for (final k in entries) {
          final u = _cache[k]!;
          map[k] = _cacheUserToJson(
            u,
            _cacheTimestamps[k] ?? DateTime.now().millisecondsSinceEpoch,
          );
        }
      }
      await AccountCacheStore.write(_cachePrefsKey, map,
          account: account, generation: generation);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService._persistCache: $e');
      }
    }
  }

  /// Initialize persistent cache into memory. Call once at app startup.
  static Future<void> initialize(
      {int maxEntries = 500, Duration ttl = const Duration(hours: 24)}) async {
    try {
      _maxEntries = maxEntries;
      _ttlMillis = ttl.inMilliseconds;
      _legacyCacheMissingCoverKey.clear();
      _ensureCacheScope();
      final account = _scopeOwner;
      final generation = _scopeGeneration;
      final raw = await AccountCacheStore.read(_cachePrefsKey);
      if (account != AccountCacheStore.owner ||
          generation != AccountCacheStore.generation) {
        return;
      }
      final map = Map<String, dynamic>.from(raw as Map? ?? const {});
      final now = DateTime.now().millisecondsSinceEpoch;
      final entries = <String, User>{};
      final timestamps = <String, int>{};
      for (final k in map.keys) {
        try {
          final v = map[k] as Map<String, dynamic>;
          final cachedAt = (v['cachedAt'] is int)
              ? v['cachedAt'] as int
              : int.tryParse((v['cachedAt'] ?? '').toString()) ?? 0;
          if (cachedAt == 0) continue;
          if (now - cachedAt > _ttlMillis) continue; // expired
          // Entries persisted before cover support did not include `coverImageUrl`.
          // Mark them so first access forces a refresh and profile covers load automatically.
          if (!v.containsKey('coverImageUrl')) {
            _legacyCacheMissingCoverKey.add(k);
          }
          final cachedRoles = ProfileIdentityRoles.fromProfileMap(v);
          final user = User(
            id: v['id']?.toString() ?? k,
            userId: _verifiedAccountId(v['userId']),
            walletAddress:
                WalletUtils.looksLikeWallet(v['walletAddress']?.toString())
                    ? v['walletAddress'].toString()
                    : null,
            allowsMessages: v['allowsMessages'] is bool
                ? v['allowsMessages'] as bool
                : true,
            name: v['name']?.toString() ?? 'Unknown artist',
            username: (v['username']?.toString() ?? '')
                .replaceFirst(RegExp(r'^@+'), ''),
            bio: v['bio']?.toString() ?? '',
            followersCount: (v['followersCount'] is int)
                ? v['followersCount'] as int
                : int.tryParse((v['followersCount'] ?? '0').toString()) ?? 0,
            followingCount: (v['followingCount'] is int)
                ? v['followingCount'] as int
                : int.tryParse((v['followingCount'] ?? '0').toString()) ?? 0,
            postsCount: (v['postsCount'] is int)
                ? v['postsCount'] as int
                : int.tryParse((v['postsCount'] ?? '0').toString()) ?? 0,
            isFollowing: (v['isFollowing'] == true),
            isVerified: cachedRoles.isVerified,
            isVerifiedSpecified: cachedRoles.isVerifiedSpecified,
            isArtist: cachedRoles.isArtist,
            isArtistSpecified: cachedRoles.isArtistSpecified,
            isInstitution: cachedRoles.isInstitution,
            isInstitutionSpecified: cachedRoles.isInstitutionSpecified,
            showAchievements: v['showAchievements'] is bool
                ? v['showAchievements'] as bool
                : true,
            joinedDate: v['joinedDate']?.toString() ?? 'Joined recently',
            achievementProgress: _listOfMaps(v['achievementProgress'])
                .map(_achievementProgressFromJson)
                .where((progress) => progress.achievementId.trim().isNotEmpty)
                .toList(growable: false),
            achievementDefinitions: _listOfMaps(v['achievementDefinitions'])
                .map(backend_achievements.AchievementDefinition.fromJson)
                .where((definition) => definition.code.trim().isNotEmpty)
                .toList(growable: false),
            profileImageUrl: v['profileImageUrl']?.toString(),
            coverImageUrl: v['coverImageUrl']?.toString(),
          );
          entries[k] = user;
          timestamps[k] = cachedAt;
        } catch (_) {}
      }
      // If entries exceed max, evict oldest
      if (entries.length > _maxEntries) {
        final sorted = timestamps.keys.toList()
          ..sort((a, b) => (timestamps[a] ?? 0).compareTo(timestamps[b] ?? 0));
        final toKeep = sorted.reversed.take(_maxEntries).toSet();
        final newEntries = <String, User>{};
        final newTimestamps = <String, int>{};
        for (final k in toKeep) {
          newEntries[k] = entries[k]!;
          newTimestamps[k] = timestamps[k]!;
        }
        _cache.clear();
        _cache.addAll(newEntries);
        _cacheTimestamps.clear();
        _cacheTimestamps.addAll(newTimestamps);
      } else {
        _cache.clear();
        _cache.addAll(entries);
        _cacheTimestamps.clear();
        _cacheTimestamps.addAll(timestamps);
      }
      // Cleanup legacy fabricated avatars persisted in cache: if a cached
      // profileImageUrl matches our placeholder token/legacy DiceBear URL,
      // remove it so UI fallback logic can decide whether to render a
      // synthesized image without persisting it.
      try {
        final keys = _cache.keys.toList();
        for (final k in keys) {
          final u = _cache[k];
          if (u != null && isPlaceholderAvatarUrl(u.profileImageUrl)) {
            _cache[k] = u.copyWith(profileImageUrl: null);
          }
        }
        // Persist cleaned cache back to prefs (best-effort)
        try {
          await _persistCache();
        } catch (_) {}
      } catch (_) {}
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.initialize: $e');
      }
    }
  }

  /// Returns a cached User if present in the in-memory cache. This is synchronous
  /// and useful for UI paths that need immediate access to previously persisted
  /// user profiles without performing async calls.
  static User? getCachedUser(String userId) {
    _ensureCacheScope();
    try {
      if (userId.isEmpty) return null;
      return _cache[userId];
    } catch (_) {
      return null;
    }
  }

  /// Returns a map of cached User objects for the given ids. Non-existing ids are omitted.
  static Map<String, User> getCachedUsers(List<String> walletIds) {
    _ensureCacheScope();
    final Map<String, User> result = {};
    try {
      for (final id in walletIds) {
        if (id.isEmpty) continue;
        final u = _cache[id];
        if (u != null) result[id] = u;
      }
    } catch (_) {}
    return result;
  }

  /// Clear persistent and in-memory cache
  static Future<void> clearCache() async {
    try {
      _cache.clear();
      _cacheTimestamps.clear();
      _legacyCacheMissingCoverKey.clear();
      _profileMediaRevisionByUser.clear();
      _profileMediaBustByUser.clear();
      await AccountCacheStore.write(_cachePrefsKey, <String, dynamic>{},
          account: AccountCacheStore.owner,
          generation: AccountCacheStore.generation);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.clearCache: $e');
      }
    }
  }

  static Future<User?> getUserByUsername(
    String username, {
    bool includeAchievements = true,
  }) async {
    _ensureCacheScope();
    final sessionEpoch = BackendApiService().authSessionEpoch;
    final trimmed = username.trim();
    if (trimmed.isEmpty) return null;
    final lookup = trimmed.replaceFirst(RegExp(r'^@+'), '').toLowerCase();

    // Check in-memory cache first for instant hits
    try {
      for (final entry in _cache.values) {
        final cachedUsername =
            entry.username.replaceFirst(RegExp(r'^@+'), '').toLowerCase();
        if (cachedUsername == lookup) {
          final hasAchievementPackage =
              entry.achievementDefinitions.isNotEmpty ||
                  entry.achievementProgress.isNotEmpty;
          if (!includeAchievements || hasAchievementPackage) {
            return entry;
          }
        }
      }
    } catch (_) {}

    try {
      final profile = await BackendApiService().findProfileByUsername(lookup);
      if (profile == null) return null;

      final wallet = WalletUtils.normalize((profile['walletAddress'] ??
              profile['wallet_address'] ??
              profile['wallet'])
          ?.toString());
      if (wallet.isEmpty) return null;

      final stats = profile['stats'];
      int followers = 0;
      int following = 0;
      if (stats is Map<String, dynamic>) {
        followers = int.tryParse(
                (stats['followers'] ?? stats['followersCount'] ?? 0)
                    .toString()) ??
            0;
        following = int.tryParse(
                (stats['following'] ?? stats['followingCount'] ?? 0)
                    .toString()) ??
            0;
      }

      String joinedDate = 'Joined recently';
      final createdAtRaw = profile['createdAt'] ?? profile['created_at'];
      if (createdAtRaw != null) {
        try {
          final dt = DateTime.parse(createdAtRaw.toString());
          joinedDate = 'Joined ${dt.month}/${dt.year}';
        } catch (_) {}
      }

      final resolvedUsername =
          (profile['username'] ?? lookup).toString().replaceAll('@', '');
      final profileRoles = ProfileIdentityRoles.fromProfileMap(profile);

      UserAchievementSummaryPayload achievementSummary =
          const UserAchievementSummaryPayload();
      if (includeAchievements) {
        try {
          achievementSummary = await loadPublicAchievementSummary(wallet);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
                'UserService.getUserByUsername: failed to load achievements for $wallet: $e');
          }
        }
      }

      final user = User(
        id: wallet,
        name: ((profile['displayName'] ?? '').toString().trim().isNotEmpty &&
                !WalletUtils.looksLikeWallet(
                    (profile['displayName'] ?? '').toString().trim()))
            ? (profile['displayName'] ?? '').toString().trim()
            : ((resolvedUsername.trim().isNotEmpty &&
                    !WalletUtils.looksLikeWallet(resolvedUsername.trim()))
                ? resolvedUsername.trim()
                : 'Unknown artist'),
        username: (!WalletUtils.looksLikeWallet(resolvedUsername.trim()))
            ? resolvedUsername.trim()
            : '',
        bio: profile['bio']?.toString() ?? '',
        followersCount: followers,
        followingCount: following,
        postsCount: 0,
        isFollowing: await _fetchAuthoritativeFollowState(wallet),
        isVerified: profileRoles.isVerified,
        isVerifiedSpecified: profileRoles.isVerifiedSpecified,
        isArtist: profileRoles.isArtist,
        isArtistSpecified: profileRoles.isArtistSpecified,
        isInstitution: profileRoles.isInstitution,
        isInstitutionSpecified: profileRoles.isInstitutionSpecified,
        showAchievements: _extractShowAchievements(profile),
        joinedDate: joinedDate,
        achievementProgress: achievementSummary.progress,
        achievementDefinitions: achievementSummary.definitions,
        profileImageUrl: _profilePicture(profile),
        coverImageUrl: _extractMediaCandidate(
          profile['coverImage'] ??
              profile['coverImageUrl'] ??
              profile['cover_image_url'] ??
              profile['cover_image'] ??
              profile['coverUrl'] ??
              profile['cover_url'] ??
              profile['cover'],
        ),
      );

      setUsersInCacheAuthoritative([user], sessionEpoch: sessionEpoch);
      try {
        _legacyCacheMissingCoverKey.remove(wallet);
      } catch (_) {}
      return user;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.getUserByUsername: $e');
      }
      return null;
    }
  }

  static Future<List<String>> _loadFollowingUsersFromPrefs({
    String? walletAddress,
  }) async {
    return (await _readFollowingCache(walletAddress: walletAddress)) ??
        <String>[];
  }

  /// The cached following list, or null when none was ever stored (or it
  /// is unreadable), so "not known" is distinguishable from "follows nobody".
  static Future<List<String>?> _readFollowingCache({
    String? walletAddress,
  }) async {
    final account = AccountCacheStore.owner;
    final generation = AccountCacheStore.generation;
    final activeWallet = WalletUtils.canonical(
        walletAddress ?? await _activeWalletAddressFromPrefs());
    if (activeWallet.isEmpty) return null;
    final followingJson =
        await AccountCacheStore.read(_followingKeyForWallet(activeWallet));
    if (account != AccountCacheStore.owner ||
        generation != AccountCacheStore.generation) {
      return null;
    }
    if (followingJson == null) {
      return null;
    }
    try {
      return List<String>.from(followingJson as List)
          .map(WalletUtils.canonical)
          .where((wallet) => wallet.isNotEmpty)
          .toSet()
          .toList(growable: false);
    } catch (_) {
      return null;
    }
  }

  /// Followed wallets, falling back to an empty list when unknown. Callers
  /// that render follow state must use [getKnownFollowingUsers] instead.
  static Future<List<String>> getFollowingUsers({
    String? walletAddress,
    bool forceRefresh = false,
  }) async {
    return (await getKnownFollowingUsers(walletAddress: walletAddress)) ??
        <String>[];
  }

  /// Followed wallets only when they are actually known: the backend list,
  /// or, if the backend request fails, a previously cached list. Null when
  /// the backend fails and nothing was cached, or there is no active wallet;
  /// an unavailable relationship state never masquerades as an empty set.
  static Future<List<String>?> getKnownFollowingUsers({
    String? walletAddress,
  }) async {
    final account = AccountCacheStore.owner;
    final generation = AccountCacheStore.generation;
    final activeWallet = WalletUtils.canonical(
        walletAddress ?? await _activeWalletAddressFromPrefs());
    if (activeWallet.isEmpty) return null;

    try {
      final rows = await BackendApiService().getFollowing(
        walletAddress: activeWallet,
        limit: 200,
      );
      final wallets = rows
          .map((row) => WalletUtils.canonical(
                row['walletAddress'] ??
                    row['wallet_address'] ??
                    row['wallet'] ??
                    row['id'] ??
                    '',
              ))
          .where((wallet) => wallet.isNotEmpty)
          .toSet()
          .toList(growable: false);
      if (account != AccountCacheStore.owner ||
          generation != AccountCacheStore.generation) {
        return null;
      }
      await _saveFollowingUsers(wallets, walletAddress: activeWallet);
      return wallets;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.getFollowingUsers: backend refresh failed: $e');
      }
      if (account != AccountCacheStore.owner ||
          generation != AccountCacheStore.generation) {
        return null;
      }
      return _readFollowingCache(walletAddress: activeWallet);
    }
  }

  static Future<void> _saveFollowingUsers(
    List<String> wallets, {
    String? walletAddress,
    AccountCacheScope? scope,
  }) async {
    final capturedScope = scope ?? AccountCacheScope.capture();
    final activeWallet = WalletUtils.canonical(
        walletAddress ?? await _activeWalletAddressFromPrefs());
    if (activeWallet.isEmpty || !capturedScope.isCurrent) return;
    final canonicalWallets = wallets
        .map(WalletUtils.canonical)
        .where((wallet) => wallet.isNotEmpty)
        .toSet()
        .toList(growable: false);
    await AccountCacheStore.write(
        _followingKeyForWallet(activeWallet), canonicalWallets,
        account: capturedScope.account, generation: capturedScope.generation);
  }

  static Future<void> _updateFollowingUsersCache(
    String walletAddress, {
    required bool shouldFollow,
    String? actorWalletAddress,
  }) async {
    if (walletAddress.isEmpty) return;
    final targetWallet = WalletUtils.canonical(walletAddress);
    if (targetWallet.isEmpty) return;
    final scope = AccountCacheScope.capture();
    final actorWallet = WalletUtils.canonical(
      actorWalletAddress ?? await _activeWalletAddressFromPrefs(),
    );
    if (actorWallet.isEmpty || !scope.isCurrent) return;
    final followingList = await _loadFollowingUsersFromPrefs(
      walletAddress: actorWallet,
    );
    if (!scope.isCurrent) return;
    if (shouldFollow) {
      if (!followingList.contains(targetWallet)) {
        followingList.add(targetWallet);
      }
    } else {
      followingList.remove(targetWallet);
    }
    await _saveFollowingUsers(
      followingList,
      walletAddress: actorWallet,
      scope: scope,
    );
  }

  static Future<void> followUser(
    String walletAddress, {
    String? actorWalletAddress,
  }) =>
      _updateFollowingUsersCache(
        walletAddress,
        shouldFollow: true,
        actorWalletAddress: actorWalletAddress,
      );

  static Future<void> unfollowUser(
    String walletAddress, {
    String? actorWalletAddress,
  }) =>
      _updateFollowingUsersCache(
        walletAddress,
        shouldFollow: false,
        actorWalletAddress: actorWalletAddress,
      );

  static Future<UserFollowMutationResult> setFollowState(
    String walletAddress, {
    required bool shouldFollow,
    String? displayName,
    String? username,
    String? avatarUrl,
    AccountCacheScope? scope,
  }) async {
    final actionScope = scope ?? AccountCacheScope.capture();
    if (walletAddress.isEmpty) {
      return const UserFollowMutationResult(
        isFollowing: false,
        targetWallet: '',
      );
    }

    final targetWallet = WalletUtils.canonical(walletAddress);
    if (targetWallet.isEmpty) {
      return const UserFollowMutationResult(
        isFollowing: false,
        targetWallet: '',
      );
    }

    UserFollowMutationResult staleResult() => UserFollowMutationResult(
          isFollowing: false,
          targetWallet: targetWallet,
          pending: true,
          requestedIsFollowing: shouldFollow,
        );

    final actorWallet = await _activeWalletAddressFromPrefs();
    if (!actionScope.isCurrent) return staleResult();
    final backendApi = BackendApiService();
    final followingList = await _loadFollowingUsersFromPrefs();
    if (!actionScope.isCurrent) return staleResult();
    final wasFollowingLocally = followingList.contains(targetWallet);

    FollowMutationRecord? mutation;
    try {
      if (shouldFollow) {
        mutation = await backendApi.followUserWithResponse(targetWallet);
      } else {
        mutation = await backendApi.unfollowUserWithResponse(targetWallet);
      }
    } catch (_) {
      if (!actionScope.isCurrent) return staleResult();
      rethrow;
    }
    if (!actionScope.isCurrent) return staleResult();

    if (mutation == null || mutation.pending || mutation.fromFallback) {
      return UserFollowMutationResult(
        isFollowing: wasFollowingLocally,
        targetWallet: targetWallet,
        pending: true,
        requestedIsFollowing: shouldFollow,
      );
    }
    if (mutation.success == false) {
      throw BackendApiRequestException(
        statusCode: 200,
        path: '/api/community/follow/${Uri.encodeComponent(targetWallet)}',
        body: mutation.message,
      );
    }

    final mutationTargetWallet =
        WalletUtils.canonical(mutation.targetWallet ?? targetWallet);
    final resolvedTargetWallet =
        mutationTargetWallet.isEmpty ? targetWallet : mutationTargetWallet;
    final resolvedIsFollowing = mutation.isFollowing;
    final wasFollowingResolved = followingList.contains(resolvedTargetWallet);
    if (resolvedIsFollowing) {
      if (!followingList.contains(resolvedTargetWallet)) {
        followingList.add(resolvedTargetWallet);
      }
    } else {
      followingList.remove(resolvedTargetWallet);
    }

    final resolvedActorFollowingCount = mutation.actorFollowingCount;

    try {
      await _saveFollowingUsers(
        followingList,
        walletAddress: actorWallet,
        scope: actionScope,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.setFollowState: save following failed: $e');
      }
    }
    if (!actionScope.isCurrent) return staleResult();

    final resolvedChanged =
        mutation.changed ?? (resolvedIsFollowing != wasFollowingResolved);

    try {
      _reconcileFollowMutationCache(
        targetWallet: resolvedTargetWallet,
        isFollowing: resolvedIsFollowing,
        changed: resolvedChanged,
        mutation: mutation,
        actorWallet: actorWallet,
        actorFollowingCount: resolvedActorFollowingCount,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.setFollowState: cache reconcile failed: $e');
      }
    }
    if (!actionScope.isCurrent) return staleResult();

    final resolvedFollowCreated = mutation.followCreated ??
        (resolvedIsFollowing && !wasFollowingResolved);
    final resolvedUnfollowed =
        mutation.unfollowed ?? (!resolvedIsFollowing && wasFollowingResolved);
    final resolvedRemoved = mutation.removed ?? resolvedUnfollowed;

    ProfilePackageMutationTracker.followStateChanged(
      targetWallet: resolvedTargetWallet,
      actorWallet: actorWallet,
      isFollowing: resolvedIsFollowing,
      followersCount: mutation.followersCount,
      followingCount: resolvedActorFollowingCount,
    );

    final shouldLogFollow =
        resolvedIsFollowing && (resolvedFollowCreated || resolvedChanged);
    if (shouldLogFollow) {
      try {
        await UserActionLogger.logFollow(
          walletAddress: resolvedTargetWallet,
          displayName: displayName,
          username: username,
          avatarUrl: avatarUrl,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              'UserService.setFollowState: follow action log failed: $e');
        }
      }
    }
    if (!actionScope.isCurrent) return staleResult();

    return UserFollowMutationResult(
      isFollowing: resolvedIsFollowing,
      targetWallet: resolvedTargetWallet,
      followersCount: mutation.followersCount,
      followingCount: mutation.followingCount,
      actorFollowingCount: resolvedActorFollowingCount,
      changed: resolvedChanged,
      followCreated: resolvedFollowCreated,
      unfollowed: resolvedUnfollowed,
      removed: resolvedRemoved,
      hasCanonicalPayload: mutation.hasCanonicalPayload,
      requestedIsFollowing: shouldFollow,
    );
  }

  static Future<UserFollowMutationResult> toggleFollowWithResult(
    String walletAddress, {
    String? displayName,
    String? username,
    String? avatarUrl,
  }) async {
    final scope = AccountCacheScope.capture();
    if (walletAddress.isEmpty) {
      return const UserFollowMutationResult(
        isFollowing: false,
        targetWallet: '',
      );
    }

    final targetWallet = WalletUtils.canonical(walletAddress);
    if (targetWallet.isEmpty) {
      return const UserFollowMutationResult(
        isFollowing: false,
        targetWallet: '',
      );
    }

    final isCurrentlyFollowing = await _fetchAuthoritativeFollowState(
      targetWallet,
      fallbackToLocalOverlay: true,
    );
    if (!scope.isCurrent) {
      return UserFollowMutationResult(
        isFollowing: isCurrentlyFollowing,
        targetWallet: targetWallet,
        pending: true,
        requestedIsFollowing: !isCurrentlyFollowing,
      );
    }

    return setFollowState(
      targetWallet,
      shouldFollow: !isCurrentlyFollowing,
      displayName: displayName,
      username: username,
      avatarUrl: avatarUrl,
      scope: scope,
    );
  }

  /// The wallet of a cached account known by its account UUID, if any.
  static String? _knownWalletForAccount(String accountId) {
    for (final cached in _cache.values) {
      if (_verifiedAccountId(cached.userId) == accountId) {
        final wallet = cached.messagingWallet;
        if (wallet != null && wallet.isNotEmpty) return wallet;
      }
    }
    return null;
  }

  static Future<UserFollowMutationResult> setFollowStateByUserId(
    String userId, {
    required bool shouldFollow,
    AccountCacheScope? scope,
  }) async {
    final actionScope = scope ?? AccountCacheScope.capture();
    final accountId = _verifiedAccountId(userId);
    if (accountId == null) {
      throw ArgumentError.value(
          userId, 'userId', 'A canonical account UUID is required');
    }
    UserFollowMutationResult staleResult() => UserFollowMutationResult(
          isFollowing: !shouldFollow,
          targetWallet: '',
          pending: true,
          requestedIsFollowing: shouldFollow,
        );
    final api = BackendApiService();
    late FollowMutationRecord? mutation;
    try {
      mutation = shouldFollow
          ? await api.followAccountWithResponse(accountId)
          : await api.unfollowAccountWithResponse(accountId);
    } catch (_) {
      if (!actionScope.isCurrent) return staleResult();
      rethrow;
    }
    if (!actionScope.isCurrent) return staleResult();
    if (mutation == null || mutation.pending || mutation.fromFallback) {
      return UserFollowMutationResult(
        isFollowing: !shouldFollow,
        targetWallet: '',
        pending: true,
        requestedIsFollowing: shouldFollow,
      );
    }
    if (mutation.success == false) {
      throw BackendApiRequestException(
        statusCode: 200,
        path: '/api/community/follow/account/$accountId',
        body: mutation.message,
      );
    }
    final resolvedIsFollowing = mutation.isFollowing;
    final targetWallet = WalletUtils.canonical(
        mutation.targetWallet ?? _knownWalletForAccount(accountId) ?? '');
    final actorWallet = await _activeWalletAddressFromPrefs();
    if (!actionScope.isCurrent) return staleResult();
    // Unknown change: keep counts unless the server reported them.
    final changed = mutation.changed ?? false;
    if (targetWallet.isNotEmpty) {
      try {
        final followingList = await _loadFollowingUsersFromPrefs(
          walletAddress: actorWallet,
        );
        if (!actionScope.isCurrent) return staleResult();
        if (resolvedIsFollowing && !followingList.contains(targetWallet)) {
          followingList.add(targetWallet);
        } else if (!resolvedIsFollowing) {
          followingList.remove(targetWallet);
        }
        await _saveFollowingUsers(
          followingList,
          walletAddress: actorWallet,
          scope: actionScope,
        );
        if (!actionScope.isCurrent) return staleResult();
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              'UserService.setFollowStateByUserId: save following failed: $e');
        }
      }
    }
    if (!actionScope.isCurrent) return staleResult();
    try {
      _reconcileFollowMutationCache(
        targetWallet: targetWallet,
        isFollowing: resolvedIsFollowing,
        changed: changed,
        mutation: mutation,
        actorWallet: actorWallet,
        actorFollowingCount: mutation.actorFollowingCount,
      );
      // Every other cached copy of this account (keyed by profile id or handle).
      for (final key in _cache.keys.toList(growable: false)) {
        final cached = _cache[key];
        if (cached == null || key == targetWallet) continue;
        if (_verifiedAccountId(cached.userId) != accountId) continue;
        final current = cached.followersCount;
        _cache[key] = cached.copyWith(
          isFollowing: resolvedIsFollowing,
          followersCount: mutation.followersCount ??
              (!changed
                  ? current
                  : (resolvedIsFollowing
                      ? current + 1
                      : (current > 0 ? current - 1 : 0))),
        );
      }
      _persistCache();
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            'UserService.setFollowStateByUserId: cache reconcile failed: $e');
      }
    }
    if (!actionScope.isCurrent) return staleResult();
    ProfilePackageMutationTracker.followStateChanged(
      targetWallet: targetWallet,
      targetAccountId: accountId,
      actorWallet: actorWallet,
      isFollowing: resolvedIsFollowing,
      followersCount: mutation.followersCount,
      followingCount: mutation.actorFollowingCount,
    );
    return UserFollowMutationResult(
      isFollowing: resolvedIsFollowing,
      targetWallet: targetWallet,
      followersCount: mutation.followersCount,
      followingCount: mutation.followingCount,
      actorFollowingCount: mutation.actorFollowingCount,
      changed: mutation.changed,
      followCreated: mutation.followCreated,
      unfollowed: mutation.unfollowed,
      removed: mutation.removed,
      hasCanonicalPayload: mutation.hasCanonicalPayload,
      requestedIsFollowing: shouldFollow,
    );
  }

  static Future<bool> toggleFollow(
    String walletAddress, {
    String? displayName,
    String? username,
    String? avatarUrl,
  }) async {
    final mutation = await toggleFollowWithResult(
      walletAddress,
      displayName: displayName,
      username: username,
      avatarUrl: avatarUrl,
    );
    return mutation.isFollowing;
  }

  static Future<List<User>> getFollowingUsersList() async {
    final followingList = await getFollowingUsers();
    final followingUsers = <User>[];

    for (String userId in followingList) {
      final user = await getUserById(userId);
      if (user != null) {
        followingUsers.add(user);
      }
    }

    return followingUsers;
  }

  static Future<List<User>> getAllUsers() async {
    final followingList = await getFollowingUsers();

    return _sampleUsers.map((user) {
      return user.copyWith(isFollowing: followingList.contains(user.id));
    }).toList();
  }

  /// Returns a deterministic placeholder identifier for wallets without avatars.
  /// This never points to a remote image; the UI should render local portraits.
  static String defaultAvatarUrl(String wallet) {
    final seed = wallet.isEmpty ? 'anon' : WalletUtils.identiconKey(wallet);
    final normalized = seed.trim().isEmpty ? 'anon' : seed.trim();
    final sanitized =
        normalized.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').toLowerCase();
    final token = sanitized.isNotEmpty
        ? sanitized
        : normalized.hashCode.toRadixString(16);
    return '$_placeholderAvatarScheme$token';
  }

  /// Returns a safe avatar URL for a provided seed that may be a wallet, username, or other id.
  /// If the input looks like a non-wallet (UUID, contains '-' or spaces, or contains '@'),
  /// this returns the anonymous identicon URL to avoid producing invalid upstream requests.
  static String safeAvatarUrl(dynamic seedOrWallet) {
    final s = (seedOrWallet ?? '').toString();
    if (s.isEmpty) return defaultAvatarUrl('');
    // UUID-like or contains dashes/spaces -> treat as non-wallet
    final uuidLike = RegExp(
        r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}');
    if (uuidLike.hasMatch(s) ||
        s.contains('-') ||
        s.contains(' ') ||
        s.contains('@')) {
      return defaultAvatarUrl('');
    }
    // Otherwise assume it's a wallet/seed and return identicon
    return defaultAvatarUrl(s);
  }

  /// Current media revision for [userId] (wallet or account id). Bumps whenever
  /// the cached avatar or cover changes, including explicit saves.
  static int profileMediaRevisionFor(String userId) {
    final canonical = WalletUtils.canonical(userId);
    if (canonical.isEmpty) return 0;
    return _profileMediaRevisionByUser[canonical] ?? 0;
  }

  /// Records an explicit local avatar/cover save for each id in [userIds]
  /// (wallet and account keys). Bumps the revision so in-flight profile reads
  /// cannot overwrite the save, and marks the user so rendered avatar URLs get
  /// a cache-busting parameter even when the URL string is unchanged.
  static void markProfileMediaChanged(Iterable<String> userIds) {
    for (final id in userIds) {
      final canonical = WalletUtils.canonical(id);
      if (canonical.isEmpty) continue;
      final revision = ++_profileMediaRevision;
      _profileMediaRevisionByUser[canonical] = revision;
      _profileMediaBustByUser[canonical] = revision;
    }
  }

  /// Single avatar resolution rule for every surface.
  ///
  /// The cached profile for [wallet] (or any [aliases]) wins over a payload
  /// snapshot [payloadUrl] only while it is trustworthy: the user saved media
  /// locally (own-save revision) or the cache entry is within its TTL. Otherwise
  /// a present payload is newer than the cache and wins; the cache is used as a
  /// fallback when the payload has no usable avatar. Returns null when neither
  /// has a usable image, so callers fall back to the identicon/initials.
  static String? resolveAvatarUrl({
    required String wallet,
    String? payloadUrl,
    Iterable<String> aliases = const <String>[],
  }) {
    final keys = _avatarKeysFor(wallet, aliases);
    final cacheEntryKey = _cachedAvatarEntryKey(keys);
    final cachedUrl = cacheEntryKey == null
        ? null
        : _usableAvatarUrl(_cache[cacheEntryKey]?.profileImageUrl);
    final payloadResolved = _usableAvatarUrl(payloadUrl);
    final String? resolved;
    if (cachedUrl == null) {
      resolved = payloadResolved;
    } else if (payloadResolved == null ||
        _hasLocalMediaSave(keys) ||
        _isCacheEntryFresh(cacheEntryKey!)) {
      resolved = cachedUrl;
    } else {
      resolved = payloadResolved;
    }
    if (resolved == null) return null;
    final bust = keys
        .map((k) => _profileMediaBustByUser[WalletUtils.canonical(k)] ?? 0)
        .fold<int>(0, (a, b) => a > b ? a : b);
    if (bust <= 0) return resolved;
    final uri = Uri.tryParse(resolved);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return resolved;
    }
    return uri.replace(
      queryParameters: <String, String>{
        ...uri.queryParameters,
        'v': bust.toString(),
      },
    ).toString();
  }

  /// True when the cached avatar for [wallet] (or [aliases]) is past the TTL, so
  /// callers should refresh the profile in the background. Returns false when no
  /// cache entry supplies a usable avatar.
  static bool isAvatarCacheExpired({
    required String wallet,
    Iterable<String> aliases = const <String>[],
  }) {
    final entryKey = _cachedAvatarEntryKey(_avatarKeysFor(wallet, aliases));
    return entryKey != null && !_isCacheEntryFresh(entryKey);
  }

  /// Test hook: backdates the cache timestamp of [userId] by [age] so TTL
  /// expiry can be exercised without waiting.
  @visibleForTesting
  static void ageCacheEntryForTesting(String userId, Duration age) {
    if (!_cache.containsKey(userId)) return;
    _cacheTimestamps[userId] =
        DateTime.now().millisecondsSinceEpoch - age.inMilliseconds;
  }

  static Set<String> _avatarKeysFor(String wallet, Iterable<String> aliases) {
    return <String>{
      wallet.trim(),
      WalletUtils.normalize(wallet),
      ...aliases.map((a) => a.trim()),
    }..removeWhere((k) => k.isEmpty);
  }

  /// Cache key of the first entry in [keys] that supplies a usable avatar.
  static String? _cachedAvatarEntryKey(Iterable<String> keys) {
    for (final key in keys) {
      final entryKey = _cacheEntryKeyFor(key);
      if (entryKey == null) continue;
      if (_usableAvatarUrl(_cache[entryKey]?.profileImageUrl) != null) {
        return entryKey;
      }
    }
    return null;
  }

  static String? _cacheEntryKeyFor(String userId) {
    _ensureCacheScope();
    if (_cache.containsKey(userId)) return userId;
    final canonical = WalletUtils.canonical(userId);
    if (canonical.isNotEmpty && _cache.containsKey(canonical)) return canonical;
    return null;
  }

  /// Same TTL rule as [getUserById]: an entry is expired only once its age
  /// exceeds the TTL. Entries without a timestamp are not treated as expired.
  static bool _isCacheEntryFresh(String entryKey) {
    final ts = _cacheTimestamps[entryKey] ?? 0;
    if (ts <= 0) return true;
    return DateTime.now().millisecondsSinceEpoch - ts <= _ttlMillis;
  }

  /// True when an explicit local avatar/cover save was recorded for any of [keys].
  static bool _hasLocalMediaSave(Iterable<String> keys) {
    for (final key in keys) {
      if ((_profileMediaBustByUser[WalletUtils.canonical(key)] ?? 0) > 0) {
        return true;
      }
    }
    return false;
  }

  static String? _usableAvatarUrl(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (isPlaceholderAvatarUrl(trimmed)) return null;
    final normalized = MediaUrlResolver.resolve(trimmed)?.trim() ?? '';
    if (normalized.isEmpty || isPlaceholderAvatarUrl(normalized)) return null;
    return normalized;
  }

  /// Detects whether a URL/string represents a synthesized placeholder avatar.
  static bool isPlaceholderAvatarUrl(String? value) {
    if (value == null || value.isEmpty) return false;
    final lower = value.toLowerCase();
    if (lower.startsWith(_placeholderAvatarScheme) ||
        AvatarMedia.isSystemPicture(value)) {
      return true;
    }
    // Consider external DiceBear URLs as placeholders (we prefer internal proxy URLs)
    if (lower.contains('dicebear.com')) return true;
    // Do NOT treat internal proxy paths ("/api/avatar/") or query params like
    // "style=identicon" as placeholders — those are legitimate proxied avatars
    // returned by the backend and should be displayed by the UI.
    return false;
  }

  /// Fetch detailed achievement progress for a given wallet from backend
  static Future<List<AchievementProgress>> loadAchievementProgress(
      String walletAddress) async {
    if (walletAddress.isEmpty) return const [];
    try {
      final resp = await BackendApiService().getUserAchievements(walletAddress);
      final definitionsById = <String, achievement_svc.AchievementDefinition>{
        for (final def
            in achievement_svc.AchievementService.achievementDefinitions.values)
          def.id: def,
      };
      final progressEntries = <String, AchievementProgress>{};

      void addOrUpdate(Map<String, dynamic>? item,
          {bool forceCompleted = false}) {
        if (item == null) return;
        final idRaw = item['type'] ??
            item['code'] ??
            item['achievementType'] ??
            item['achievement_type'] ??
            item['achievementId'] ??
            item['achievement_id'] ??
            item['id'];
        if (idRaw == null) return;
        final id = idRaw.toString();
        if (id.isEmpty) return;

        final def = definitionsById[id];
        final requiredProgress = (def?.requiredCount ?? 1).clamp(1, 1 << 30);
        final progressValue = _parseInt(
          item['currentProgress'] ??
              item['current_progress'] ??
              item['progress'],
        ).clamp(0, requiredProgress);
        final completedFlag = forceCompleted ||
            item['isCompleted'] == true ||
            item['is_completed'] == true ||
            (item['status']?.toString().toLowerCase() == 'completed');
        final currentProgress = completedFlag
            ? requiredProgress
            : (progressValue == 0 ? 0 : progressValue);

        DateTime? completedAt;
        final completedRaw = item['completedAt'] ??
            item['completed_at'] ??
            item['unlockedAt'] ??
            item['unlocked_at'];
        if (completedRaw != null) {
          try {
            completedAt = DateTime.parse(completedRaw.toString());
          } catch (_) {}
        }

        progressEntries[id] = AchievementProgress(
          achievementId: id,
          currentProgress: completedFlag && currentProgress < requiredProgress
              ? requiredProgress
              : currentProgress,
          isCompleted: completedFlag,
          completedDate: completedAt,
        );
      }

      final progressList = resp['progress'] as List<dynamic>?;
      if (progressList != null) {
        for (final entry in progressList) {
          if (entry is Map<String, dynamic>) {
            addOrUpdate(entry);
          }
        }
      }

      final unlockedList = resp['unlocked'] as List<dynamic>?;
      if (unlockedList != null) {
        for (final entry in unlockedList) {
          if (entry is Map<String, dynamic>) {
            addOrUpdate(entry, forceCompleted: true);
          } else if (entry is String) {
            addOrUpdate({'achievementId': entry}, forceCompleted: true);
          }
        }
      }

      return progressEntries.values.toList();
    } catch (e) {
      AppConfig.debugPrint('UserService.loadAchievementProgress: $e');
      return const [];
    }
  }

  static Future<UserAchievementSummaryPayload> loadPublicAchievementSummary(
      String walletAddress) async {
    final result = await loadPublicAchievementSummaryResult(walletAddress);
    return UserAchievementSummaryPayload(
      progress: result.progress,
      definitions: result.definitions,
    );
  }

  static Future<UserAchievementSummaryResult>
      loadPublicAchievementSummaryResult(String walletAddress) async {
    if (walletAddress.isEmpty) {
      return const UserAchievementSummaryResult(unavailable: true);
    }
    try {
      final isCurrentUser = await _isCurrentUserWallet(walletAddress);
      final resp = isCurrentUser && BackendApiService().hasAuthSession
          ? await BackendApiService().getUserAchievements(walletAddress)
          : await BackendApiService().getPublicUserAchievements(walletAddress);
      final unavailable = resp['success'] == false;
      final definitions = _listOfMaps(resp['definitions'])
          .map(backend_achievements.AchievementDefinition.fromJson)
          .where((definition) => definition.code.trim().isNotEmpty)
          .toList(growable: false);
      final definitionsByCode =
          <String, backend_achievements.AchievementDefinition>{
        for (final definition in definitions) definition.code: definition,
      };
      final progressEntries = <String, AchievementProgress>{};

      for (final item in _listOfMaps(resp['progress'])) {
        final code = (item['achievementCode'] ??
                item['achievement_code'] ??
                item['code'] ??
                item['achievementId'] ??
                item['achievement_id'])
            ?.toString()
            .trim();
        if (code == null || code.isEmpty) continue;
        final definition = definitionsByCode[code];
        final requiredCount = _parseInt(
          item['requiredCount'] ??
              item['required_count'] ??
              definition?.requiredCount,
        ).clamp(1, 1 << 30);
        final currentProgress = _parseInt(
          item['currentProgress'] ??
              item['current_progress'] ??
              item['progress'],
        ).clamp(0, requiredCount);
        // Given by the server only: a full count alone is not a badge given.
        final completed =
            item['isCompleted'] == true || item['is_completed'] == true;
        progressEntries[code] = AchievementProgress(
          achievementId: code,
          currentProgress: completed && currentProgress < requiredCount
              ? requiredCount
              : currentProgress,
          isCompleted: completed,
          completedDate:
              _parseDate(item['completedAt'] ?? item['completed_at']),
        );
      }

      for (final item in _listOfMaps(resp['unlocked'])) {
        final code = (item['code'] ??
                item['achievementCode'] ??
                item['achievement_code'])
            ?.toString()
            .trim();
        if (code == null ||
            code.isEmpty ||
            progressEntries[code]?.isCompleted == true) {
          continue;
        }
        final definition = definitionsByCode[code];
        final requiredCount =
            (definition?.requiredCount ?? 1).clamp(1, 1 << 30);
        progressEntries[code] = AchievementProgress(
          achievementId: code,
          currentProgress: requiredCount,
          isCompleted: true,
          completedDate: _parseDate(item['unlockedAt'] ?? item['unlocked_at']),
        );
      }

      return UserAchievementSummaryResult(
        progress: progressEntries.values.toList(growable: false),
        definitions: definitions,
        unavailable:
            unavailable && progressEntries.isEmpty && definitions.isEmpty,
      );
    } catch (e) {
      AppConfig.debugPrint('UserService.loadPublicAchievementSummary: $e');
      return const UserAchievementSummaryResult(unavailable: true);
    }
  }

  static List<Map<String, dynamic>> _listOfMaps(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString());
  }

  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.round();
    final parsed = int.tryParse(value.toString());
    return parsed ?? 0;
  }

  /// Fetch authoritative follower/following/posts stats for a wallet and
  /// update the internal cache. This is intended to be called in the
  /// background (non-blocking) to avoid slowing down profile fetch paths.
  static Future<void> fetchAndUpdateUserStats(String walletAddress) async {
    if (walletAddress.isEmpty) return;
    _ensureCacheScope();
    final sessionEpoch = BackendApiService().authSessionEpoch;

    final normalizedWallet = WalletUtils.canonical(walletAddress);
    if (normalizedWallet.isEmpty) return;

    try {
      final snapshot = await StatsApiService().fetchSnapshot(
        entityType: 'user',
        entityId: normalizedWallet,
        metrics: const ['followers', 'following', 'posts'],
        scope: 'public',
      );

      final counters = snapshot.counters;
      final existing = _cache[normalizedWallet] ?? _cache[walletAddress];

      final hasFollowers = counters.containsKey('followers');
      final hasFollowing = counters.containsKey('following');
      final hasPosts = counters.containsKey('posts');

      final followers = hasFollowers
          ? (counters['followers'] ?? 0)
          : (existing?.followersCount ?? 0);

      final following = hasFollowing
          ? (counters['following'] ?? 0)
          : (existing?.followingCount ?? 0);

      final posts =
          hasPosts ? (counters['posts'] ?? 0) : (existing?.postsCount ?? 0);

      final isFollowing =
          await _fetchAuthoritativeFollowState(normalizedWallet);

      final updated = existing != null
          ? existing.copyWith(
              followersCount: followers,
              followingCount: following,
              postsCount: posts,
              isFollowing: isFollowing,
            )
          : User(
              isVerified: false,
              id: normalizedWallet,
              name: 'Unknown artist',
              username: '',
              bio: '',
              followersCount: followers,
              followingCount: following,
              postsCount: posts,
              isFollowing: isFollowing,
              joinedDate: 'Joined recently',
              achievementProgress: [],
              profileImageUrl: null,
            );

      setUsersInCache([updated], sessionEpoch: sessionEpoch);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.fetchAndUpdateUserStats: $e');
      }
    }
  }

  /// Fetches multiple users by wallet addresses. Returns a list of User objects (skips missing profiles).
  ///
  /// Parameters:
  /// - `forceRefresh`: when true, try the backend batch endpoint first for freshest data.
  /// - `batchFirstThreshold`: if the number of wallets >= this threshold, call the batch endpoint first.
  static Future<List<User>> getUsersByWallets(List<String> wallets,
      {bool forceRefresh = false, int batchFirstThreshold = 4}) async {
    _ensureCacheScope();
    final sessionEpoch = BackendApiService().authSessionEpoch;
    final results = <User>[];
    final clean = wallets.where((w) => w.isNotEmpty).toSet().toList();
    if (clean.isEmpty) return results;
    final followingSet =
        (await getFollowingUsers()).map(WalletUtils.canonical).toSet();
    // If caller asked for fresh data (forceRefresh) or there are many wallets,
    // attempt the backend batch endpoint first to get the freshest data.
    if (forceRefresh || wallets.length >= batchFirstThreshold) {
      try {
        final resp = await BackendApiService().getProfilesBatch(wallets);
        final found = <String, User>{};
        if (resp['success'] == true && resp['data'] != null) {
          final list = resp['data'] as List<dynamic>;
          for (final p in list) {
            try {
              final profile = p as Map<String, dynamic>;
              final wallet = WalletUtils.canonical(
                (profile['walletAddress'] ??
                        profile['wallet'] ??
                        profile['wallet_address'] ??
                        profile['publicKey'] ??
                        profile['public_key'] ??
                        profile['id'] ??
                        '')
                    .toString(),
              );
              if (wallet.isEmpty) continue;
              final hasTopLevelFollowers =
                  profile.containsKey('followersCount') ||
                      profile.containsKey('followers_count') ||
                      profile.containsKey('followers');
              final hasTopLevelFollowing =
                  profile.containsKey('followingCount') ||
                      profile.containsKey('following_count') ||
                      profile.containsKey('following');
              final followersCount = hasTopLevelFollowers
                  ? _parseInt(profile['followersCount'] ??
                      profile['followers_count'] ??
                      profile['followers'])
                  : 0;
              final followingCount = hasTopLevelFollowing
                  ? _parseInt(profile['followingCount'] ??
                      profile['following_count'] ??
                      profile['following'])
                  : 0;
              final profileIsFollowing = profile['isFollowing'] == true ||
                  profile['is_following'] == true;
              final profileRoles = ProfileIdentityRoles.fromProfileMap(profile);
              final user = User(
                id: wallet,
                name: ((profile['displayName'] ?? '')
                            .toString()
                            .trim()
                            .isNotEmpty &&
                        !WalletUtils.looksLikeWallet(
                            (profile['displayName'] ?? '').toString().trim()))
                    ? (profile['displayName'] ?? '').toString().trim()
                    : (((profile['username'] ?? '')
                                .toString()
                                .replaceAll('@', '')
                                .trim()
                                .isNotEmpty &&
                            !WalletUtils.looksLikeWallet(
                                (profile['username'] ?? '')
                                    .toString()
                                    .replaceAll('@', '')
                                    .trim()))
                        ? (profile['username'] ?? '')
                            .toString()
                            .replaceAll('@', '')
                            .trim()
                        : 'Unknown artist'),
                username: (!WalletUtils.looksLikeWallet(
                        (profile['username'] ?? '')
                            .toString()
                            .replaceAll('@', '')
                            .trim()))
                    ? (profile['username'] ?? '')
                        .toString()
                        .replaceAll('@', '')
                        .trim()
                    : '',
                bio: profile['bio'] ?? '',
                followersCount: followersCount,
                followingCount: followingCount,
                postsCount: 0,
                isFollowing:
                    profileIsFollowing || followingSet.contains(wallet),
                isVerified: profileRoles.isVerified,
                isVerifiedSpecified: profileRoles.isVerifiedSpecified,
                isArtist: profileRoles.isArtist,
                isArtistSpecified: profileRoles.isArtistSpecified,
                isInstitution: profileRoles.isInstitution,
                isInstitutionSpecified: profileRoles.isInstitutionSpecified,
                showAchievements: _extractShowAchievements(profile),
                joinedDate: profile['createdAt'] != null
                    ? 'Joined ${DateTime.parse(profile['createdAt']).month}/${DateTime.parse(profile['createdAt']).year}'
                    : 'Joined recently',
                achievementProgress: [],
                profileImageUrl: _profilePicture(profile),
                coverImageUrl: _extractMediaCandidate(
                  profile['coverImage'] ??
                      profile['coverImageUrl'] ??
                      profile['cover_image_url'] ??
                      profile['cover_image'] ??
                      profile['coverUrl'] ??
                      profile['cover_url'] ??
                      profile['cover'],
                ),
              );
              found[wallet] = user;
              _legacyCacheMissingCoverKey.remove(wallet);
            } catch (e, st) {
              if (kDebugMode) {
                try {
                  debugPrint(
                      'UserService.getUsersByWallets (batch): failed to parse profile entry: $e');
                } catch (_) {}
                debugPrint(
                    'UserService.getUsersByWallets (batch): stack trace: $st');
              }
            }
          }
        }

        // Populate internal cache with found users
        if (found.isNotEmpty) {
          setUsersInCacheAuthoritative(found.values.toList(),
              sessionEpoch: sessionEpoch);
        }

        // Build ordered results using found when present, otherwise cached or fallback
        for (final w in wallets) {
          if (w.isEmpty) continue;
          if (found.containsKey(w)) {
            results.add(found[w]!);
          } else if (_cache.containsKey(w)) {
            results.add(_cache[w]!.copyWith(
              isFollowing: followingSet.contains(WalletUtils.canonical(w)),
            ));
          } else {
            results.add(User(
              isVerified: false,
              id: w,
              name: 'Unknown artist',
              username: '',
              bio: '',
              followersCount: 0,
              followingCount: 0,
              postsCount: 0,
              isFollowing: followingSet.contains(WalletUtils.canonical(w)),
              joinedDate: 'Joined recently',
              achievementProgress: [],
              profileImageUrl: null,
            ));
          }
        }
        return results;
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              'UserService.getUsersByWallets: batch-first attempt failed: $e');
        }
        // fall through to normal cached-first behavior
      }
    }

    // First, return any cached users synchronously (respecting TTL)
    final missing = <String>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    final Map<String, User> orderedCache = {};
    for (final w in wallets) {
      if (w.isEmpty) continue;
      try {
        if (_cache.containsKey(w)) {
          final ts = _cacheTimestamps[w] ?? 0;
          if (ts > 0 && now - ts <= _ttlMillis) {
            orderedCache[w] = _cache[w]!;
            continue;
          } else {
            // expired
            _cache.remove(w);
            _cacheTimestamps.remove(w);
          }
        }
      } catch (_) {}
      missing.add(w);
    }

    // If nothing is missing, build ordered results from cache and return immediately
    if (missing.isEmpty) {
      for (final w in wallets) {
        if (w.isEmpty) continue;
        results.add(orderedCache[w]!.copyWith(
          isFollowing: followingSet.contains(WalletUtils.canonical(w)),
        ));
      }
      return results;
    }

    // For missing wallets, call batch endpoint and merge with cached entries
    try {
      final resp = await BackendApiService().getProfilesBatch(missing);
      final found = <String, User>{};
      if (resp['success'] == true && resp['data'] != null) {
        final list = resp['data'] as List<dynamic>;
        for (final p in list) {
          try {
            final profile = p as Map<String, dynamic>;
            final wallet = WalletUtils.canonical(
              (profile['walletAddress'] ??
                      profile['wallet'] ??
                      profile['wallet_address'] ??
                      profile['publicKey'] ??
                      profile['public_key'] ??
                      profile['id'] ??
                      '')
                  .toString(),
            );
            if (wallet.isEmpty) continue;
            final hasTopLevelFollowers =
                profile.containsKey('followersCount') ||
                    profile.containsKey('followers_count') ||
                    profile.containsKey('followers');
            final hasTopLevelFollowing =
                profile.containsKey('followingCount') ||
                    profile.containsKey('following_count') ||
                    profile.containsKey('following');
            final followersCount = hasTopLevelFollowers
                ? _parseInt(profile['followersCount'] ??
                    profile['followers_count'] ??
                    profile['followers'])
                : 0;
            final followingCount = hasTopLevelFollowing
                ? _parseInt(profile['followingCount'] ??
                    profile['following_count'] ??
                    profile['following'])
                : 0;
            final profileIsFollowing = profile['isFollowing'] == true ||
                profile['is_following'] == true;
            final profileRoles = ProfileIdentityRoles.fromProfileMap(profile);
            final user = User(
              id: wallet,
              name: ((profile['displayName'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty &&
                      !WalletUtils.looksLikeWallet(
                          (profile['displayName'] ?? '').toString().trim()))
                  ? (profile['displayName'] ?? '').toString().trim()
                  : (((profile['username'] ?? '')
                              .toString()
                              .replaceAll('@', '')
                              .trim()
                              .isNotEmpty &&
                          !WalletUtils.looksLikeWallet(
                              (profile['username'] ?? '')
                                  .toString()
                                  .replaceAll('@', '')
                                  .trim()))
                      ? (profile['username'] ?? '')
                          .toString()
                          .replaceAll('@', '')
                          .trim()
                      : 'Unknown artist'),
              username: (!WalletUtils.looksLikeWallet(
                      (profile['username'] ?? '')
                          .toString()
                          .replaceAll('@', '')
                          .trim()))
                  ? (profile['username'] ?? '')
                      .toString()
                      .replaceAll('@', '')
                      .trim()
                  : '',
              bio: profile['bio'] ?? '',
              followersCount: followersCount,
              followingCount: followingCount,
              postsCount: 0,
              isFollowing: profileIsFollowing || followingSet.contains(wallet),
              isVerified: profileRoles.isVerified,
              isVerifiedSpecified: profileRoles.isVerifiedSpecified,
              isArtist: profileRoles.isArtist,
              isArtistSpecified: profileRoles.isArtistSpecified,
              isInstitution: profileRoles.isInstitution,
              isInstitutionSpecified: profileRoles.isInstitutionSpecified,
              showAchievements: _extractShowAchievements(profile),
              joinedDate: profile['createdAt'] != null
                  ? 'Joined ${DateTime.parse(profile['createdAt']).month}/${DateTime.parse(profile['createdAt']).year}'
                  : 'Joined recently',
              achievementProgress: [],
              profileImageUrl: _profilePicture(profile),
              coverImageUrl: _extractMediaCandidate(
                profile['coverImage'] ??
                    profile['coverImageUrl'] ??
                    profile['cover_image_url'] ??
                    profile['cover_image'] ??
                    profile['coverUrl'] ??
                    profile['cover_url'] ??
                    profile['cover'],
              ),
            );
            found[wallet] = user;
            _legacyCacheMissingCoverKey.remove(wallet);
          } catch (e, st) {
            if (kDebugMode) {
              try {
                debugPrint(
                    'UserService.getUsersByWallets (batch fallback): failed to parse profile entry: $e');
              } catch (_) {}
              debugPrint(
                  'UserService.getUsersByWallets (batch fallback): stack trace: $st');
            }
          }
        }
      }

      // Populate internal cache with found users
      if (found.isNotEmpty) {
        setUsersInCacheAuthoritative(found.values.toList(),
            sessionEpoch: sessionEpoch);
      }

      // Build ordered results using cached values when present, found when present, otherwise minimal fallback
      for (final w in wallets) {
        if (w.isEmpty) continue;
        if (orderedCache.containsKey(w)) {
          results.add(orderedCache[w]!.copyWith(
            isFollowing: followingSet.contains(WalletUtils.canonical(w)),
          ));
        } else if (found.containsKey(w)) {
          results.add(found[w]!);
        } else {
          results.add(User(
            isVerified: false,
            id: w,
            name: 'Unknown artist',
            username: '',
            bio: '',
            followersCount: 0,
            followingCount: 0,
            postsCount: 0,
            isFollowing: followingSet.contains(WalletUtils.canonical(w)),
            joinedDate: 'Joined recently',
            achievementProgress: [],
            profileImageUrl: null,
          ));
        }
      }
      return results;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserService.getUsersByWallets: batch call failed: $e');
      }
    }

    // If batch failed, attempt per-wallet fallback (this will also populate cache via getUserById)
    for (final w in wallets) {
      if (w.isEmpty) continue;
      try {
        final u = await getUserById(w);
        if (u != null) {
          results.add(u);
        } else {
          results.add(User(
            isVerified: false,
            id: w,
            name: 'Unknown artist',
            username: '',
            bio: '',
            followersCount: 0,
            followingCount: 0,
            postsCount: 0,
            isFollowing: false,
            joinedDate: 'Joined recently',
            achievementProgress: [],
            profileImageUrl: null,
          ));
        }
      } catch (_) {
        results.add(User(
          isVerified: false,
          id: w,
          name: 'Unknown artist',
          username: '',
          bio: '',
          followersCount: 0,
          followingCount: 0,
          postsCount: 0,
          isFollowing: false,
          joinedDate: 'Joined recently',
          achievementProgress: [],
          profileImageUrl: null,
        ));
      }
    }
    return results;
  }
}
