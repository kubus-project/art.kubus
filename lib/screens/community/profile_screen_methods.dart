import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/account_cache_store.dart';
import '../../services/backend_api_service.dart';
import '../../services/profile_package_service.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../services/user_service.dart';
import '../../utils/artwork_author_key.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/profile/profile_page_body.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../../widgets/kubus_snackbar.dart';
import '../art/ar_sheets.dart';
import '../desktop/desktop_shell_scope.dart';
import 'profile_people_screen.dart';

class _ProfileListCacheEntry {
  final List<Map<String, dynamic>> entries;
  final DateTime fetchedAt;

  const _ProfileListCacheEntry({
    required this.entries,
    required this.fetchedAt,
  });
}

// Helper methods for ProfileScreen
class ProfileScreenMethods {
  static const Duration _prefetchCacheTtl = Duration(minutes: 2);

  static Future<void> copyProfileLink(
    BuildContext context,
    ShareTarget target,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final url = ShareService().buildShareUrl(
      target,
      locale: Localizations.localeOf(context).languageCode,
    );
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: url.toString()));
    } catch (e) {
      debugPrint('ProfileScreenMethods: failed to copy profile link: $e');
      copied = false;
    }
    if (!context.mounted) return;
    messenger.showKubusSnackBar(
      SnackBar(
        content: Text(copied
            ? l10n.userProfileLinkCopiedToast
            : l10n.commonActionFailedToast),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  static final Map<String, _ProfileListCacheEntry> _followersCache =
      <String, _ProfileListCacheEntry>{};
  static final Map<String, _ProfileListCacheEntry> _followingCache =
      <String, _ProfileListCacheEntry>{};
  static final Map<String, String> _followersErrors = <String, String>{};
  static final Map<String, String> _followingErrors = <String, String>{};

  static final Map<String, Future<List<Map<String, dynamic>>>>
      _followersFetchInFlight = <String, Future<List<Map<String, dynamic>>>>{};
  static final Map<String, Future<List<Map<String, dynamic>>>>
      _followingFetchInFlight = <String, Future<List<Map<String, dynamic>>>>{};

  static final Map<String, Future<void>> _profilePrefetchInFlight =
      <String, Future<void>>{};
  static final Map<String, DateTime> _profilePrefetchedAt =
      <String, DateTime>{};

  static String _canonicalWallet(String walletAddress) {
    return WalletUtils.canonical(walletAddress);
  }

  static String _scopeCacheKey(
    String canonicalWallet, {
    AccountCacheScope? scope,
  }) {
    final captured = scope ?? AccountCacheScope.capture();
    return '${captured.account.length}:${captured.account}:'
        '${captured.generation}:$canonicalWallet';
  }

  static bool _isFresh(DateTime fetchedAt) {
    return DateTime.now().difference(fetchedAt) <= _prefetchCacheTtl;
  }

  static List<Map<String, dynamic>> _cloneRows(
    List<Map<String, dynamic>> rows,
  ) {
    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static List<Map<String, dynamic>>? prefetchedFollowersForWallet(
    String walletAddress, {
    bool allowStale = true,
  }) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return null;
    final cacheKey = _scopeCacheKey(canonicalWallet);
    final cached = _followersCache[cacheKey];
    if (cached == null) return null;
    if (!allowStale && !_isFresh(cached.fetchedAt)) {
      return null;
    }
    return _cloneRows(cached.entries);
  }

  static List<Map<String, dynamic>>? getCachedFollowers(
    String walletAddress, {
    bool allowStale = true,
  }) {
    return prefetchedFollowersForWallet(
      walletAddress,
      allowStale: allowStale,
    );
  }

  static List<Map<String, dynamic>>? prefetchedFollowingForWallet(
    String walletAddress, {
    bool allowStale = true,
  }) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return null;
    final cacheKey = _scopeCacheKey(canonicalWallet);
    final cached = _followingCache[cacheKey];
    if (cached == null) return null;
    if (!allowStale && !_isFresh(cached.fetchedAt)) {
      return null;
    }
    return _cloneRows(cached.entries);
  }

  static List<Map<String, dynamic>>? getCachedFollowing(
    String walletAddress, {
    bool allowStale = true,
  }) {
    return prefetchedFollowingForWallet(
      walletAddress,
      allowStale: allowStale,
    );
  }

  static bool isFollowersLoading(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return false;
    return _followersFetchInFlight.containsKey(_scopeCacheKey(canonicalWallet));
  }

  static bool isFollowingLoading(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return false;
    return _followingFetchInFlight.containsKey(_scopeCacheKey(canonicalWallet));
  }

  static String? followersErrorForWallet(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return null;
    return _followersErrors[_scopeCacheKey(canonicalWallet)];
  }

  static String? followingErrorForWallet(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return null;
    return _followingErrors[_scopeCacheKey(canonicalWallet)];
  }

  static bool isFollowersCacheStale(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return true;
    final cached = _followersCache[_scopeCacheKey(canonicalWallet)];
    if (cached == null) return true;
    return !_isFresh(cached.fetchedAt);
  }

  static bool isFollowingCacheStale(String walletAddress) {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return true;
    final cached = _followingCache[_scopeCacheKey(canonicalWallet)];
    if (cached == null) return true;
    return !_isFresh(cached.fetchedAt);
  }

  static Future<List<Map<String, dynamic>>> fetchFollowersForWallet(
    String walletAddress, {
    bool force = false,
  }) async {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) {
      return const <Map<String, dynamic>>[];
    }

    final scope = AccountCacheScope.capture();
    final cacheKey = _scopeCacheKey(canonicalWallet, scope: scope);
    final cached = _followersCache[cacheKey];
    if (!force && cached != null && _isFresh(cached.fetchedAt)) {
      return _cloneRows(cached.entries);
    }

    final existingInFlight = _followersFetchInFlight[cacheKey];
    if (existingInFlight != null) {
      return existingInFlight;
    }

    final future = (() async {
      try {
        final rows = await BackendApiService()
            .getFollowers(walletAddress: canonicalWallet);
        if (!scope.isCurrent) {
          throw StateError('Authentication session changed');
        }
        final normalizedRows = _cloneRows(rows);
        _followersCache[cacheKey] = _ProfileListCacheEntry(
          entries: normalizedRows,
          fetchedAt: DateTime.now(),
        );
        _followersErrors.remove(cacheKey);
        return _cloneRows(normalizedRows);
      } catch (e) {
        if (scope.isCurrent) _followersErrors[cacheKey] = e.toString();
        rethrow;
      } finally {
        _followersFetchInFlight.remove(cacheKey);
      }
    })();

    _followersFetchInFlight[cacheKey] = future;
    return future;
  }

  static Future<List<Map<String, dynamic>>> prefetchFollowers(
    String walletAddress, {
    bool force = false,
  }) {
    return fetchFollowersForWallet(walletAddress, force: force);
  }

  static Future<List<Map<String, dynamic>>> fetchFollowingForWallet(
    String walletAddress, {
    bool force = false,
  }) async {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) {
      return const <Map<String, dynamic>>[];
    }

    final scope = AccountCacheScope.capture();
    final cacheKey = _scopeCacheKey(canonicalWallet, scope: scope);
    final cached = _followingCache[cacheKey];
    if (!force && cached != null && _isFresh(cached.fetchedAt)) {
      return _cloneRows(cached.entries);
    }

    final existingInFlight = _followingFetchInFlight[cacheKey];
    if (existingInFlight != null) {
      return existingInFlight;
    }

    final future = (() async {
      try {
        final rows = await BackendApiService()
            .getFollowing(walletAddress: canonicalWallet);
        if (!scope.isCurrent) {
          throw StateError('Authentication session changed');
        }
        final normalizedRows = _cloneRows(rows);
        _followingCache[cacheKey] = _ProfileListCacheEntry(
          entries: normalizedRows,
          fetchedAt: DateTime.now(),
        );
        _followingErrors.remove(cacheKey);
        return _cloneRows(normalizedRows);
      } catch (e) {
        if (scope.isCurrent) _followingErrors[cacheKey] = e.toString();
        rethrow;
      } finally {
        _followingFetchInFlight.remove(cacheKey);
      }
    })();

    _followingFetchInFlight[cacheKey] = future;
    return future;
  }

  static Future<List<Map<String, dynamic>>> prefetchFollowing(
    String walletAddress, {
    bool force = false,
  }) {
    return fetchFollowingForWallet(walletAddress, force: force);
  }

  static Future<void> prefetchOtherUserProfileData(
    BuildContext context, {
    required String walletAddress,
    bool force = false,
    bool prefetchStatsSnapshot = true,
  }) async {
    final canonicalWallet = _canonicalWallet(walletAddress);
    if (canonicalWallet.isEmpty) return;
    final scope = AccountCacheScope.capture();
    final cacheKey = _scopeCacheKey(canonicalWallet, scope: scope);

    if (!force) {
      final inFlight = _profilePrefetchInFlight[cacheKey];
      if (inFlight != null) {
        await inFlight;
        return;
      }

      final lastPrefetchedAt = _profilePrefetchedAt[cacheKey];
      final followersCached = _followersCache.containsKey(cacheKey);
      final followingCached = _followingCache.containsKey(cacheKey);
      if (lastPrefetchedAt != null &&
          _isFresh(lastPrefetchedAt) &&
          followersCached &&
          followingCached) {
        return;
      }
    }

    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final artworkProvider =
        Provider.of<ArtworkProvider>(context, listen: false);

    // Private content is the signed-in account's own; a wallet that survived a
    // sign-out is not.
    final includePrivate = profileProvider.isCurrentAccount(canonicalWallet);

    Future<void> runPrefetch() async {
      if (prefetchStatsSnapshot) {
        try {
          await profileProvider.refreshStats(
            forceRefresh: force,
            walletAddress: canonicalWallet,
          );
        } catch (_) {}
        try {
          await UserService.fetchAndUpdateUserStats(canonicalWallet);
        } catch (_) {}
      }

      await Future.wait<void>([
        (() async {
          try {
            await fetchFollowersForWallet(canonicalWallet, force: force);
          } catch (_) {}
        })(),
        (() async {
          try {
            await fetchFollowingForWallet(canonicalWallet, force: force);
          } catch (_) {}
        })(),
        (() async {
          try {
            await artworkProvider.loadArtworksForWallet(
              canonicalWallet,
              force: force,
              includePrivateForWallet: includePrivate,
            );
          } catch (_) {}
        })(),
        (() async {
          try {
            final critical = await ProfilePackageService
                .prefetchPublicProfileCriticalPackage(
              canonicalWallet,
              forceRefresh: force,
            );
            if (critical != null) {
              unawaited(
                ProfilePackageService.prefetchPublicProfileExtendedPackage(
                  critical.user.id,
                  forceRefresh: force,
                  user: critical.user,
                ),
              );
            }
          } catch (_) {}
        })(),
      ]);
    }

    final inFlight = runPrefetch();
    _profilePrefetchInFlight[cacheKey] = inFlight;
    try {
      await inFlight;
      if (scope.isCurrent) _profilePrefetchedAt[cacheKey] = DateTime.now();
    } finally {
      _profilePrefetchInFlight.remove(cacheKey);
    }
  }

  static void showFollowers(BuildContext context, {String? walletAddress}) =>
      _openPeople(
        context,
        ProfilePeopleScreenKind.followers,
        walletAddress: walletAddress,
      );

  static void showFollowing(BuildContext context, {String? walletAddress}) =>
      _openPeople(
        context,
        ProfilePeopleScreenKind.following,
        walletAddress: walletAddress,
      );

  static void _openPeople(
    BuildContext context,
    ProfilePeopleScreenKind kind, {
    String? walletAddress,
  }) {
    final targetWallet = walletAddress?.trim();
    final profileProvider =
        Provider.of<ProfileProvider>(context, listen: false);
    final walletProvider = Provider.of<WalletProvider>(context, listen: false);
    final resolvedWallet = (targetWallet != null && targetWallet.isNotEmpty)
        ? targetWallet
        : WalletUtils.coalesce(
            walletAddress: profileProvider.currentUser?.walletAddress,
            wallet: walletProvider.currentWalletAddress,
          );
    if (resolvedWallet.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final wallet = _canonicalWallet(resolvedWallet);
    final followers = kind == ProfilePeopleScreenKind.followers;

    Future<List<Map<String, dynamic>>> load(int page, {required bool force}) {
      if (page == 1) {
        return followers
            ? fetchFollowersForWallet(wallet, force: force)
            : fetchFollowingForWallet(wallet, force: force);
      }
      final api = BackendApiService();
      return followers
          ? api.getFollowers(
              walletAddress: wallet,
              page: page,
              limit: profilePeoplePageSize,
            )
          : api.getFollowing(
              walletAddress: wallet,
              page: page,
              limit: profilePeoplePageSize,
            );
    }

    ProfilePeopleScreen screen({required bool embedded}) => ProfilePeopleScreen(
          walletAddress: wallet,
          kind: kind,
          totalCount: _knownPeopleTotal(
            wallet,
            key: followers ? 'followers' : 'following',
          ),
          initialRows: followers
              ? getCachedFollowers(wallet)
              : getCachedFollowing(wallet),
          refreshOnOpen: true,
          pageLoader: load,
          embedded: embedded,
        );

    unawaited(
      openInShell(
        context,
        title: followers
            ? l10n.userProfileFollowersStatLabel
            : l10n.userProfileFollowingStatLabel,
        page: screen(embedded: true),
        phonePage: screen(embedded: false),
        phonePageOwnsIsland: true,
      ),
    );
  }

  static int? _knownPeopleTotal(
    String wallet, {
    required String key,
  }) {
    final stats = ProfilePackageService.getCachedPackage(wallet)?.publicStats;
    if (stats == null || !stats.containsKey(key)) return null;
    final total = stats[key];
    return total != null && total >= 0 ? total : null;
  }

  static void showArtworks(
    BuildContext context, {
    required ArtworkAuthorKey authorKey,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final artworkProvider =
        Provider.of<ArtworkProvider>(context, listen: false);
    final activeWallet = Provider.of<ProfileProvider>(context, listen: false)
        .currentUser
        ?.walletAddress;
    final includePrivate = authorKey.isWallet &&
        WalletUtils.equals(activeWallet, authorKey.wallet);
    // Prime the author's artworks cache before modal open (non-blocking).
    try {
      unawaited(
        artworkProvider.loadArtworksForAuthor(
          authorKey,
          force: false,
          includePrivateForWallet: includePrivate,
        ),
      );
    } catch (_) {}

    showAccountKubusSheet<void>(
      context: context,
      title: l10n.userProfileArtworksTitle,
      titleContent: Consumer<ArtworkProvider>(
        builder: (context, provider, child) => Text(
          '${l10n.userProfileArtworksTitle} '
          '(${provider.publicArtworksForAuthor(authorKey).length})',
          style: KubusFamilyType.of(context).subheading,
        ),
      ),
      builder: (context) => _ArtworksSheet(
        authorKey: authorKey,
        includePrivateForWallet: includePrivate,
      ),
    );
  }

  static void showDocumentedArtworks(
    BuildContext context, {
    required String profileKey,
    required int? knownTotal,
    bool asOwner = false,
  }) {
    final title = AppLocalizations.of(context)!.profilePublicArtAddedTitle;
    showAccountKubusSheet<void>(
      context: context,
      title: title,
      titleContent: knownTotal == null
          ? null
          : Text(
              '$title ($knownTotal)',
              style: KubusFamilyType.of(context).subheading,
            ),
      builder: (context) => _DocumentedArtworksSheet(
        profileKey: profileKey,
        knownTotal: knownTotal,
        asOwner: asOwner,
      ),
    );
  }

  static void showCollections(BuildContext context) {
    showAccountKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.userProfileCollectionsTitle,
      builder: (context) => const _CollectionsSheet(),
    );
  }
}

class _DocumentedArtworksSheet extends StatefulWidget {
  const _DocumentedArtworksSheet({
    required this.profileKey,
    required this.knownTotal,
    required this.asOwner,
  });

  final String profileKey;
  final int? knownTotal;
  final bool asOwner;

  @override
  State<_DocumentedArtworksSheet> createState() =>
      _DocumentedArtworksSheetState();
}

class _DocumentedArtworksSheetState extends State<_DocumentedArtworksSheet> {
  static const int _pageSize = 20;

  late final AccountCacheScope _scope;
  final List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  final GlobalKey _nextPageFailureKey = GlobalKey();
  int _nextOffset = 0;
  int? _totalCount;
  bool _hasMore = true;
  bool _loading = false;
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scope = AccountCacheScope.capture();
    _totalCount = widget.knownTotal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadPage());
    });
  }

  Future<void> _loadPage() async {
    if (_loading || !_scope.isCurrent) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await BackendApiService().getProfileArtworks(
        widget.profileKey,
        relationship: 'documented',
        limit: _pageSize,
        offset: _nextOffset,
        includeAuth: widget.asOwner,
      );
      if (!mounted || !_scope.isCurrent) return;
      if (!page.relationshipHonoured) {
        throw StateError('Documented artwork relationship was not honoured');
      }
      final visible = ProfilePackageService.publicProfileRecords(page.items);
      final filteredPrivateRecords = visible.length != page.items.length;
      final nextOffset = _nextOffset + page.items.length;
      final totalCount =
          filteredPrivateRecords ? null : page.total ?? _totalCount;
      setState(() {
        final seen = _items.map(_artworkId).whereType<String>().toSet();
        for (final item in visible) {
          final id = _artworkId(item);
          if (id == null) continue;
          if (seen.add(id)) _items.add(item);
        }
        _nextOffset = nextOffset;
        _totalCount = totalCount;
        _hasMore = page.items.isNotEmpty &&
            (totalCount == null
                ? page.items.length >= _pageSize
                : nextOffset < totalCount);
        _loading = false;
        _loaded = true;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || !_scope.isCurrent) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      if (_items.isNotEmpty) _showNextPageFailure();
    }
  }

  /// The reader is at the end of the list: keep Retry in view there.
  void _showNextPageFailure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _nextPageFailureKey.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  String? _artworkId(Map<String, dynamic> item) {
    for (final key in const <String>['id', 'artworkId', 'artwork_id']) {
      final id = item[key]?.toString().trim() ?? '';
      if (id.isNotEmpty) return id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Column(
      key: const ValueKey<String>('profile-documented-sheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_failed && _items.isEmpty) _ProfileSheetFailure(onRetry: _loadPage),
        if (!_loaded && !_failed)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: KubusSpace.s34),
            child: KubusPageLoading(),
          )
        else if (_items.isEmpty && _loaded && !_failed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s34),
            child: Text(
              l10n.artistGalleryEmptyTitle,
              style: type.subheading,
            ),
          )
        else if (_items.isNotEmpty)
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _items.length,
            separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
            itemBuilder: (context, index) =>
                buildProfilePublicArtworkRelationRow(
                  context,
                  _items[index],
                  onOpen: (id) => openArtwork(
                    context,
                    id,
                    source: 'profile_documented_artworks',
                  ),
                ) ??
                const SizedBox.shrink(),
          ),
        // A next page that failed is said where the reader asked for it.
        if (_failed && _items.isNotEmpty)
          KeyedSubtree(
            key: _nextPageFailureKey,
            child: _ProfileSheetFailure(onRetry: _loadPage),
          ),
        if (_loading && _items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Text(l10n.commonLoading, style: type.body),
          ),
        if (_hasMore && !_failed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InkWell(
              onTap: _loading ? null : () => unawaited(_loadPage()),
              focusColor: colors.active.withValues(alpha: 0.16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    l10n.artistPortfolioLoadMore,
                    style: type.link.copyWith(
                      color: colors.active,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ArtworksSheet extends StatelessWidget {
  const _ArtworksSheet({
    required this.authorKey,
    required this.includePrivateForWallet,
  });

  final ArtworkAuthorKey authorKey;
  final bool includePrivateForWallet;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<ArtworkProvider>(
      builder: (context, artworkProvider, child) {
        final artworks = artworkProvider.publicArtworksForAuthor(authorKey);
        final error = artworkProvider.authorListErrorFor(authorKey);
        final loading = artworkProvider.isLoading(authorKey.loadOperationKey);

        Future<void> retry() => artworkProvider.loadArtworksForAuthor(
              authorKey,
              force: true,
              includePrivateForWallet: includePrivateForWallet,
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (error != null && artworks.isNotEmpty)
              _ProfileSheetFailure(onRetry: retry),
            if (loading && artworks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: KubusSpace.s34),
                child: KubusPageLoading(),
              )
            else if (error != null && artworks.isEmpty)
              _ProfileSheetFailure(onRetry: retry)
            else if (artworks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpace.s34),
                child: Text(
                  l10n.artistGalleryEmptyTitle,
                  style: KubusFamilyType.of(context).subheading,
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: artworks.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: KubusSpace.s8),
                itemBuilder: (context, index) => _ArtworkSheetRow(
                  artwork: artworks[index],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ArtworkSheetRow extends StatelessWidget {
  const _ArtworkSheetRow({required this.artwork});

  final Artwork artwork;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final imageUrl = ArtworkMediaResolver.resolveCover(
      artwork: artwork,
      metadata: artwork.metadata,
      additionalUrls: artwork.galleryUrls,
    );
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openArtwork(
          context,
          artwork.id,
          source: 'profile_methods',
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 55,
                  height: 55,
                  child: imageUrl == null
                      ? ArtworkCoverFallback(recordId: artwork.id, small: true)
                      : KubusCachedImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              ArtworkCoverFallback(
                            recordId: artwork.id,
                            small: true,
                          ),
                        ),
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusFamilyBrandText(
                        artwork.title,
                        style: KubusFamilyType.of(context).rowTitle,
                      ),
                      if (artwork.reportedLikesCount != null) ...[
                        const SizedBox(height: KubusSpace.s8),
                        Text(
                          l10n.userProfileLikesLabel(artwork.likesCount),
                          style: KubusFamilyType.of(context).small,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionsSheet extends StatelessWidget {
  const _CollectionsSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.userProfileNoCollectionsTitle,
            style: KubusFamilyType.of(context).subheading,
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.userProfileNoCollectionsDescription,
            style: KubusFamilyType.of(context).body,
          ),
        ],
      ),
    );
  }
}

class _ProfileSheetFailure extends StatelessWidget {
  const _ProfileSheetFailure({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
        child: HomeMessage(
          AppLocalizations.of(context)!.commonDidNotLoad,
          retry: () => unawaited(onRetry()),
        ),
      );
}
