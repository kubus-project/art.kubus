import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/stats_provider.dart';
import '../../config/config.dart';
import '../../models/artwork.dart';
import '../../models/promotion.dart';
import '../../community/community_interactions.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/avatar_media.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/home_activity_cards.dart';
import '../../utils/home/home_quick_action_executor.dart';
import '../../utils/home/home_quick_action_models.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/profile_handle.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'desktop_shell.dart';
import '../activity/advanced_analytics_screen.dart';
import '../home_screen.dart';
import '../events/event_detail_screen.dart';
import '../events/exhibition_detail_screen.dart';
import '../web3/institution/institution_analytics.dart';
import '../../services/backend_api_service.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/search/kubus_search_result.dart';
import 'package:intl/intl.dart';
import '../../models/profile_identity_data.dart';
import '../../widgets/home/home_panels.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/home/home_promotion_rail.dart';
import '../../widgets/home/desktop_home_opening.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../home_updates_screen.dart';

@visibleForTesting
int resolveArtworksDiscoveredCount({
  required int statsCounterValue,
  required int profileCounterValue,
  required int localFallbackValue,
}) {
  final bestRemote = profileCounterValue > statsCounterValue
      ? profileCounterValue
      : statsCounterValue;
  if (bestRemote > 0) return bestRemote;
  return localFallbackValue;
}

@visibleForTesting
List<HomeNumber> desktopHomePlatformNumbers({
  required Map<String, int> counts,
  required AppLocalizations l10n,
  required void Function(String metric) onOpen,
}) {
  const metrics = <String>['artworks', 'arEnabledArtworks', 'posts', 'groups'];
  final labels = <String>[
    l10n.homeBoardArtworks,
    l10n.homeBoardReady,
    l10n.homeBoardPosts,
    l10n.homeBoardGroups,
  ];
  final format = NumberFormat.decimalPattern(l10n.localeName);
  final numbers = <HomeNumber>[];
  for (final (index, metric) in metrics.indexed) {
    final count = counts[metric];
    if (count == 0) continue;
    numbers.add(HomeNumber(
      count == null ? l10n.commonNotAvailableShort : format.format(count),
      labels[index],
      press: () => onOpen(metric),
    ));
  }
  return numbers;
}

@visibleForTesting
double desktopArtworkTrendingScore(Artwork artwork, {required DateTime now}) {
  final engagement = (artwork.reportedLikesCount ?? 0) * 2 +
      (artwork.reportedViewsCount ?? 0) +
      (artwork.reportedDiscoveryCount ?? 0) * 1.5 +
      (artwork.reportedRatingsCount == null
          ? 0
          : (artwork.averageRating ?? 0) * 10);
  if (!artwork.hasCreatedAt) return engagement;
  final recencyDays = now.difference(artwork.createdAt).inDays.clamp(0, 30);
  return engagement * (1 + (30 - recencyDays) / 30);
}

@visibleForTesting
void retryFailedDesktopHomeSources({
  required bool artworksFailed,
  required bool artFeedFailed,
  required VoidCallback refreshArtworks,
  required VoidCallback refreshArtFeed,
}) {
  if (artworksFailed) refreshArtworks();
  if (artFeedFailed) refreshArtFeed();
}

class DesktopHomeScreen extends StatefulWidget implements KubusIslandAware {
  const DesktopHomeScreen({super.key});

  @override
  State<DesktopHomeScreen> createState() => _DesktopHomeScreenState();
}

class _DesktopHomeScreenState extends State<DesktopHomeScreen> {
  final BackendApiService _backendApi = BackendApiService();
  bool _isResolvingLocation = false;
  List<Map<String, dynamic>> _topArtists = const [];
  bool _topArtistsLoading = false;
  bool _topArtistsFetchFailed = false;
  int _initialPanelReadsPending = 3;
  bool _initialPanelReadsComplete = false;

  /// The first reads that can bring the opening its work are over.
  bool _leadReadsOver = false;

  /// How long the feed waits for the device to say where it is.
  static const Duration _placeLimit = Duration(seconds: 5);
  Timer? _placeWait;
  bool _artFeedLoadQueued = false;
  bool _platformStatsPrefetchQueued = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadTopArtists();
      _loadInitialData();
    });
    _schedulePlatformStatsPrefetch();
  }

  void _queueArtFeedLoad({
    double? lat,
    double? lng,
    double? radiusKm,
    int? limit,
  }) {
    if (_artFeedLoadQueued) return;
    _artFeedLoadQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _artFeedLoadQueued = false;
      final provider = context.read<CommunityHubProvider>();
      unawaited(provider.loadArtFeed(
        latitude: lat ?? provider.artFeedCenter?.lat ?? 46.05,
        longitude: lng ?? provider.artFeedCenter?.lng ?? 14.50,
        radiusKm: radiusKm ?? provider.artFeedRadiusKm,
        limit: limit ?? 20,
        refresh: true,
        loadMore: false,
      ));
    });
  }

  void _schedulePlatformStatsPrefetch() {
    if (_platformStatsPrefetchQueued) return;
    _platformStatsPrefetchQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _platformStatsPrefetchQueued = false;
      if (!mounted) return;
      final statsProvider = context.read<StatsProvider>();
      unawaited(_loadInitialPlatformStats(statsProvider));
    });
  }

  Future<void> _loadInitialPlatformStats(StatsProvider statsProvider) async {
    try {
      await statsProvider.ensureSnapshot(
        entityType: 'platform',
        entityId: 'global',
        metrics: const <String>[
          'artworks',
          'arEnabledArtworks',
          'posts',
          'groups',
        ],
        scope: 'public',
      );
    } finally {
      _finishInitialPanelRead();
    }
  }

  void _finishInitialPanelRead() {
    if (_initialPanelReadsPending <= 0) return;
    _initialPanelReadsPending--;
    if (_initialPanelReadsPending == 0 && mounted) {
      setState(() => _initialPanelReadsComplete = true);
    }
  }

  Future<void> _loadInitialData() async {
    if (!mounted) return;
    try {
      final artworkProvider = context.read<ArtworkProvider>();
      final communityProvider = context.read<CommunityHubProvider>();

      if (artworkProvider.artworks.isEmpty &&
          !artworkProvider.isLoading('load_artworks')) {
        await artworkProvider.loadArtworks();
      }

      if (!mounted) return;

      if (!communityProvider.groupsInitialized &&
          !communityProvider.groupsLoading) {
        await communityProvider.loadGroups(loadMore: false);
      }

      if (!mounted) return;

      if (communityProvider.artFeedPosts.isEmpty &&
          !communityProvider.artFeedLoading) {
        final center = await _artFeedPlace();
        if (!mounted) return;
        await communityProvider.loadArtFeed(
          latitude: center.lat ?? 46.05,
          longitude: center.lng ?? 14.50,
          radiusKm: 50,
          limit: 24,
          refresh: true,
          loadMore: false,
        );
      }
    } finally {
      if (mounted) setState(() => _leadReadsOver = true);
      _finishInitialPanelRead();
    }
  }

  @override
  void dispose() {
    _placeWait?.cancel();
    super.dispose();
  }

  Future<void> _loadTopArtists() async {
    if (!mounted || _topArtistsLoading) return;
    setState(() {
      _topArtistsLoading = true;
      _topArtistsFetchFailed = false;
    });
    try {
      final profiles = await _backendApi.listArtists(limit: 50);
      if (!mounted) return;
      setState(() => _topArtists = selectDesktopTopArtists(profiles));
    } catch (error) {
      if (kDebugMode) {
        debugPrint('DesktopHomeScreen: artist directory failed: $error');
      }
      if (!mounted) return;
      setState(() {
        _topArtistsFetchFailed = true;
      });
    } finally {
      if (mounted) setState(() => _topArtistsLoading = false);
      _finishInitialPanelRead();
    }
  }

  void _refreshTrendingArtFeed() {
    final communityProvider = context.read<CommunityHubProvider>();
    final artworks = context.read<ArtworkProvider>();
    retryFailedDesktopHomeSources(
      artworksFailed: artworks.artworksReadFailed,
      artFeedFailed: communityProvider.artFeedError != null,
      refreshArtworks: () => unawaited(artworks.loadArtworks(refresh: true)),
      refreshArtFeed: () => _queueArtFeedLoad(
        lat: communityProvider.artFeedCenter?.lat,
        lng: communityProvider.artFeedCenter?.lng,
        radiusKm: communityProvider.artFeedRadiusKm,
        limit: 50,
      ),
    );
  }

  void _refreshTopCreators() {
    unawaited(_loadTopArtists());
  }

  void _refreshPlatformStats() {
    final statsProvider = context.read<StatsProvider>();
    unawaited(statsProvider.ensureSnapshot(
      entityType: 'platform',
      entityId: 'global',
      metrics: const <String>[
        'artworks',
        'arEnabledArtworks',
        'posts',
        'groups',
      ],
      scope: 'public',
      forceRefresh: true,
    ));
  }

  /// The place the first feed is read for. A device that never answers must
  /// not keep Home loading, so the wait has an end.
  Future<CommunityLocation> _artFeedPlace() {
    final place = Completer<CommunityLocation>();
    void answer(CommunityLocation found) {
      _placeWait?.cancel();
      if (!place.isCompleted) place.complete(found);
    }

    _placeWait?.cancel();
    _placeWait = Timer(
      _placeLimit,
      () => answer(CommunityLocation(lat: 46.05, lng: 14.50)),
    );
    unawaited(_resolveArtFeedLocation().then(answer));
    return place.future;
  }

  Future<CommunityLocation> _resolveArtFeedLocation() async {
    if (_isResolvingLocation) return CommunityLocation(lat: 46.05, lng: 14.50);
    _isResolvingLocation = true;
    try {
      if (!AppConfig.enableLocationServices) {
        return CommunityLocation(lat: 46.05, lng: 14.50);
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return CommunityLocation(lat: 46.05, lng: 14.50);
      }

      // Only use the visitor's position when they have already granted it.
      // Opening Home must never raise an OS location prompt: location is asked
      // for when the visitor taps my location / nearby, not by a feed loading.
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return CommunityLocation(lat: 46.05, lng: 14.50);
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.lowest,
          timeLimit: Duration(seconds: 4),
        ),
      );

      return CommunityLocation(lat: position.latitude, lng: position.longitude);
    } catch (_) {
      return CommunityLocation(lat: 46.05, lng: 14.50);
    } finally {
      _isResolvingLocation = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final artworkProvider = context.watch<ArtworkProvider>();
    final communityProvider = context.watch<CommunityHubProvider>();
    final leadCandidates = _desktopLeadCandidates(
      artworkProvider,
      communityProvider.artFeedPosts,
    );
    return HomeScreen(
      desktop: HomeDesktopActions(
        panels: _panels,
        onMetric: _handleHomeActivityCardTap,
        onActivity: _openFullActivity,
        onNotifications: () => openHomeUpdates(context),
        onRefresh: () {
          _refreshPlatformStats();
          _refreshTrendingArtFeed();
          _refreshTopCreators();
        },
        onRail: _openHomeRailItem,
        onSearch: _onSearch,
        leadCandidates: leadCandidates,
        leadLoading: !_leadReadsOver ||
            artworkProvider.isLoading('load_artworks') ||
            communityProvider.artFeedLoading,
        leadFailed: artworkProvider.artworksReadFailed ||
            communityProvider.artFeedError != null,
        onRetryLead: _refreshTrendingArtFeed,
      ),
    );
  }

  List<HomeDesktopLead> _desktopLeadCandidates(
    ArtworkProvider artworkProvider,
    List<CommunityPost> communityPosts,
  ) {
    final l = AppLocalizations.of(context)!;
    final byId = <String, Artwork>{
      for (final artwork in artworkProvider.artworks) artwork.id: artwork,
    };
    return [
      for (final entry in _getTrendingEntries(artworkProvider, communityPosts))
        if (entry.artworkId?.isNotEmpty == true)
          HomeDesktopLead.ofWork(
            l,
            byId[entry.artworkId!],
            id: entry.artworkId!,
            title: entry.title,
            place: _homeLeadPlace(byId[entry.artworkId!]),
            maker: entry.subtitle,
            imageUrl: entry.imageUrl,
            onOpen: () => openArtwork(
              context,
              entry.artworkId!,
              source: 'desktop_home_trending',
            ),
          ),
    ];
  }

  String? _homeLeadPlace(Artwork? artwork) {
    final metadata = artwork?.metadata;
    if (metadata == null) return null;
    for (final key in const <String>['town', 'city', 'locationName']) {
      final value = metadata[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  void _onSearch(KubusSearchResult result) {
    if (result.position != null) {
      final communityProvider = context.read<CommunityHubProvider>();
      _queueArtFeedLoad(
        lat: result.position!.latitude,
        lng: result.position!.longitude,
        radiusKm: communityProvider.artFeedRadiusKm,
        limit: 50,
      );
    }
  }

  void _handleQuickAction(String screenKey) {
    if (screenKey.isEmpty) return;
    unawaited(HomeQuickActionExecutor.execute(
      context,
      screenKey,
      source: HomeQuickActionSurface.desktopHome,
    ));
  }

  /// A number leads to what it counts.
  void _openCounted(String metric) {
    switch (metric) {
      case 'artworks':
        _handleQuickAction('map');
      case 'arEnabledArtworks':
        DesktopShellScope.of(context)?.navigateToRoute('/ar');
      case 'groups':
        context.read<CommunityHubProvider>().requestGroupsTab();
        _handleQuickAction('community');
      default:
        _handleQuickAction('community');
    }
  }

  void _pushDesktopSubScreen(String title, Widget screen) {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushSubScreen(title: title, child: screen);
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }
  }

  void _openUserProfile(String userId, String title) {
    unawaited(UserProfileNavigation.open(
      context,
      userId: userId,
      username: title,
    ));
  }

  Future<void> _openHomeRailItem(HomeRailItem item) async {
    switch (item.entityType) {
      case PromotionEntityType.artwork:
        await openArtwork(context, item.id, source: 'desktop_home_rail');
        return;
      case PromotionEntityType.profile:
        _openUserProfile(item.id, item.title);
        return;
      case PromotionEntityType.institution:
        await InstitutionNavigation.open(
          context,
          institutionId: item.id,
          profileTargetId: item.profileTargetId,
          data: item.raw,
          title: item.title,
        );
        return;
      case PromotionEntityType.event:
        _pushDesktopSubScreen(
          item.title,
          EventDetailScreen(eventId: item.id),
        );
        return;
      case PromotionEntityType.exhibition:
        _pushDesktopSubScreen(
          item.title,
          ExhibitionDetailScreen(exhibitionId: item.id),
        );
        return;
    }
  }

  void _openFullActivity() {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(const ActivityScreen());
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ActivityScreen()),
      );
    }
  }

  void _handleHomeActivityCardTap(HomeActivityCardAction action) {
    final shellScope = DesktopShellScope.of(context);
    switch (action.type) {
      case HomeActivityCardActionType.analytics:
        final statType = action.statType;
        if (statType == null || statType.isEmpty) return;
        if (shellScope != null) {
          shellScope.pushSubScreen(
            title: labelForHomeActivityStatType(
              statType,
              AppLocalizations.of(context)!,
            ),
            child: AdvancedAnalyticsScreen(
              statType: statType,
              embedded: true,
            ),
          );
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AdvancedAnalyticsScreen(statType: statType),
            ),
          );
        }
        return;
      case HomeActivityCardActionType.institutionAnalytics:
        if (shellScope != null) {
          shellScope.pushSubScreen(
            title: AppLocalizations.of(context)!.homeStatProgramViews,
            child: const InstitutionAnalytics(),
          );
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const InstitutionAnalytics(embedded: false),
            ),
          );
        }
        return;
    }
  }

  Widget _panels(Widget? activity, bool quiet) => Builder(builder: (context) {
        final l = AppLocalizations.of(context)!;
        final art = context.watch<ArtworkProvider>();
        final feed = context.watch<CommunityHubProvider>();
        final statsProvider = context.watch<StatsProvider>();
        final entries = _getTrendingEntries(art, feed.artFeedPosts);
        const platformMetrics = <String>[
          'artworks',
          'arEnabledArtworks',
          'posts',
          'groups',
        ];
        final firstReadsComplete = _initialPanelReadsComplete &&
            !art.isLoading('load_artworks') &&
            !feed.artFeedLoading &&
            !_topArtistsLoading &&
            !statsProvider.isSnapshotLoading(
              entityType: 'platform',
              entityId: 'global',
              metrics: platformMetrics,
              scope: 'public',
            );
        final works = [
          for (final entry in entries)
            if (entry.artworkId?.isNotEmpty == true)
              HomeEntry(
                  entry.title,
                  () => openArtwork(context, entry.artworkId!,
                      source: 'desktop_home_trending'),
                  id: entry.artworkId,
                  photo: HomePhoto(entry.imageUrl,
                      recordId: entry.artworkId, artwork: true),
                  trailing: entry.subtitle)
        ];
        final artists = [for (final row in _topArtists) _artist(row, l)];
        // A panel that did not load says so; several at once say it once.
        final retries = <VoidCallback>[];
        Widget? group(String title, List<HomeEntry> items, bool busy,
            bool error, VoidCallback refresh, VoidCallback more) {
          if (!busy && error) retries.add(refresh);
          if (items.isNotEmpty) return HomeGallery(title, items, more: more);
          if (busy) return _panelNotice(title, HomeMessage(l.commonLoading));
          return null;
        }

        final trending = group(
            l.homeBoardTrending,
            works,
            art.isLoading('load_artworks') || feed.artFeedLoading,
            feed.artFeedError != null || art.artworksReadFailed,
            _refreshTrendingArtFeed,
            () => _handleQuickAction('community'));
        final top = group(
            l.homeBoardTop,
            artists,
            _topArtistsLoading,
            _topArtistsFetchFailed,
            _refreshTopCreators,
            () => _handleQuickAction('community'));
        final platform = _platform(context, retries);
        final shared = retries.length > 1;
        Widget? resultWithFailure(
            String title, Widget? content, VoidCallback refresh) {
          if (quiet || shared || !retries.contains(refresh)) return content;
          if (content == null) {
            return _panelNotice(
                title, HomeMessage(l.commonDidNotLoad, retry: refresh));
          }
          return HomeReadResults(
            content: content,
            failed: true,
            retry: refresh,
          );
        }

        return HomePanels(
            initialReadsComplete: firstReadsComplete,
            art: resultWithFailure(
                l.homeBoardTrending, trending, _refreshTrendingArtFeed),
            artists:
                resultWithFailure(l.homeBoardTop, top, _refreshTopCreators),
            platform: resultWithFailure(
                l.homeBoardPlatform, platform, _refreshPlatformStats),
            activity: activity,
            failed: shared && !quiet
                ? HomeMessage(l.commonDidNotLoad, retry: () {
                    for (final retry in retries) {
                      retry();
                    }
                  })
                : null);
      });

  Widget _panelNotice(String title, HomeMessage message) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [HomePanelHead(title), message]);

  HomeEntry _artist(Map<String, dynamic> row, AppLocalizations l) {
    final identity = desktopArtistIdentity(row,
        fallbackLabel: l.desktopHomeCreatorFallbackName);
    final count = int.tryParse(
        (row['artworksCount'] ?? row['artworks_count'] ?? '').toString());
    return HomeEntry(
        identity.label, () => openProfileIdentity(context, identity),
        id: identity.userId ?? identity.walletSeed,
        photo: HomeIdentityPortrait(
          subjectId: identity.userId ?? identity.walletSeed,
          displayName: identity.label,
          avatarUrl: identity.avatarUrl,
          isArtist: identity.isArtist,
          isInstitution: identity.isInstitution,
          isVerified: identity.isVerified,
        ),
        coverImageUrl: resolveHomeRailIdentityCover(HomeRailItem.fromJson({
          ...row,
          'entityType': 'profile',
          'title': identity.label,
        })),
        detail: count == null ? null : l.homeBoardWorks(count));
  }

  /// Null when there is nothing to show; a failed read joins [retries].
  Widget? _platform(BuildContext context, List<VoidCallback> retries) {
    final l10n = AppLocalizations.of(context)!;

    final statsProvider = context.watch<StatsProvider>();
    const metrics = <String>[
      'artworks',
      'arEnabledArtworks',
      'posts',
      'groups',
    ];

    final snapshot = statsProvider.getSnapshot(
      entityType: 'platform',
      entityId: 'global',
      metrics: metrics,
      scope: 'public',
    );
    final statsError = statsProvider.snapshotError(
      entityType: 'platform',
      entityId: 'global',
      metrics: metrics,
      scope: 'public',
    );
    final isRefreshing = statsProvider.isSnapshotLoading(
      entityType: 'platform',
      entityId: 'global',
      metrics: metrics,
      scope: 'public',
    );

    final counts = snapshot?.counters;
    if (statsError != null) retries.add(_refreshPlatformStats);
    if (counts == null || counts.isEmpty) {
      if (isRefreshing) {
        return _panelNotice(
            l10n.homeBoardPlatform, HomeMessage(l10n.commonLoading));
      }
      return null;
    }
    final numbers = desktopHomePlatformNumbers(
      counts: counts,
      l10n: l10n,
      onOpen: _openCounted,
    );
    if (numbers.isEmpty && statsError == null) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HomePanelHead(l10n.homeBoardPlatform),
      if (numbers.isNotEmpty) HomeNumbers(numbers, platform: true),
    ]);
  }

  List<_TrendingArtEntry> _getTrendingEntries(
    ArtworkProvider artworkProvider,
    List<CommunityPost> communityPosts,
  ) {
    final entries = <_TrendingArtEntry>[];
    final artworkMap = {
      for (final art in artworkProvider.artworks) art.id: art
    };

    final unknownArtist = AppLocalizations.of(context)!.commonUnknownArtist;
    for (final art in artworkProvider.artworks) {
      final wallet = WalletUtils.canonical(art.walletAddress);
      entries.add(_TrendingArtEntry(
        id: art.id,
        artworkId: art.id,
        title: art.title,
        // The artwork's recorded author; the uploader is not the artist.
        subtitle: art.recordedArtist ?? unknownArtist,
        likes: art.reportedLikesCount,
        hasAR: art.arEnabled,
        score: _trendingScore(art),
        creatorWallet: wallet.isEmpty ? null : wallet,
        imageUrl: ArtworkMediaResolver.resolveCover(artwork: art),
      ));
    }

    for (final post in communityPosts) {
      final ref = post.artwork;
      if (ref?.id == null) continue;
      final artId = ref!.id;
      final boost = _communityEngagementScore(post);
      final idx = entries.indexWhere((e) => e.id == artId);
      if (idx != -1) {
        final existing = entries[idx];
        final wallet = WalletUtils.canonical(post.authorWallet);
        entries[idx] = existing.copyWith(
          score: existing.score + boost,
          likes: post.likeCount > 0 ? post.likeCount : existing.likes,
          creatorWallet:
              existing.creatorWallet ?? (wallet.isEmpty ? null : wallet),
        );
      } else {
        final wallet = WalletUtils.canonical(post.authorWallet);
        final referencedArtwork = artworkMap[artId];
        entries.add(
          _TrendingArtEntry(
            id: artId,
            artworkId: artId,
            title: ref.title,
            // The post's author shared the artwork; they are not its artist.
            subtitle: referencedArtwork?.recordedArtist ?? unknownArtist,
            likes: post.likeCount,
            hasAR: referencedArtwork?.arEnabled ?? false,
            score: boost,
            creatorWallet: wallet.isEmpty ? null : wallet,
            imageUrl: referencedArtwork == null
                ? null
                : ArtworkMediaResolver.resolveCover(
                    artwork: referencedArtwork,
                  ),
          ),
        );
      }
    }

    entries.sort((a, b) => b.score.compareTo(a.score));
    return entries.take(5).toList();
  }

  double _trendingScore(Artwork artwork) =>
      desktopArtworkTrendingScore(artwork, now: DateTime.now());

  double _communityEngagementScore(CommunityPost post) {
    final recencyDays =
        DateTime.now().difference(post.timestamp).inDays.clamp(0, 30);
    final recencyBoost = 1 + (30 - recencyDays) / 30;
    return (post.likeCount * 2 +
            post.shareCount * 3 +
            post.commentCount * 1.5 +
            post.viewCount * 0.5) *
        recencyBoost;
  }
}

/// The directory has already applied public-artist eligibility. Preserve its
/// ranking, deduplicate only by stable profile ID, and never infer from artwork.
@visibleForTesting
List<Map<String, dynamic>> selectDesktopTopArtists(
    List<Map<String, dynamic>> profiles) {
  final seen = <String>{};
  return profiles
      .where((profile) {
        final id = (profile['id'] ?? '').toString().trim();
        return profile['isArtist'] == true && id.isNotEmpty && seen.add(id);
      })
      .take(5)
      .toList(growable: false);
}

@visibleForTesting
ProfileIdentityData desktopArtistIdentity(Map<String, dynamic> profile,
    {required String fallbackLabel}) {
  final id = (profile['userId'] ?? profile['user_id'] ?? profile['id'] ?? '')
      .toString()
      .trim();
  final displayName = (profile['displayName'] ?? '').toString().trim();
  final username =
      CreatorDisplayFormat.normalizeUsername(profile['username']?.toString());
  final avatar = (profile['avatar'] ?? '').toString().trim();
  return ProfileIdentityData(
    label: displayName.isNotEmpty
        ? displayName
        : (username?.isNotEmpty == true ? username! : fallbackLabel),
    userId: id,
    walletSeed: '',
    username: username,
    handle: ProfileHandle.normalize(username),
    avatarUrl: avatar.isEmpty || AvatarMedia.generated(profile) ? null : avatar,
    isArtist: true,
    isVerified: profile['isVerified'] == true,
  );
}

class _TrendingArtEntry {
  final String id;
  final String? artworkId;
  final String title;
  final String? subtitle;
  final int? likes;
  final bool hasAR;
  final double score;
  final String? creatorWallet;
  final String? imageUrl;

  const _TrendingArtEntry({
    required this.id,
    this.artworkId,
    required this.title,
    this.subtitle,
    required this.likes,
    this.hasAR = false,
    required this.score,
    this.creatorWallet,
    this.imageUrl,
  });

  _TrendingArtEntry copyWith({
    String? title,
    String? subtitle,
    int? likes,
    bool? hasAR,
    double? score,
    String? creatorWallet,
    String? imageUrl,
  }) {
    return _TrendingArtEntry(
      id: id,
      artworkId: artworkId,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      likes: likes ?? this.likes,
      hasAR: hasAR ?? this.hasAR,
      score: score ?? this.score,
      creatorWallet: creatorWallet ?? this.creatorWallet,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}
