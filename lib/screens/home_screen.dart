import 'dart:async';
import 'package:latlong2/latlong.dart';
import '../widgets/common/kubus_copy.dart';
import '../widgets/home/home_labs.dart';
import '../providers/artwork_provider.dart';
import '../providers/home_following_provider.dart';
import '../providers/walking_navigation_provider.dart';
import '../services/walking_location_service.dart';
import '../features/map/navigation/walking_navigation_models.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import '../features/map/shared/map_recenter_feedback.dart';
import '../utils/artwork_media_resolver.dart';
import '../utils/media_url_resolver.dart';
import '../services/block_list_service.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/web3provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/promotion_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/recent_activity_provider.dart';
import '../widgets/navigation/kubus_island.dart';
import '../providers/profile_provider.dart';
import '../providers/stats_provider.dart';
import '../providers/exhibitions_provider.dart';
import '../models/promotion.dart';
import 'node/kubus_node_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/contextual_auth_gate.dart';
import '../utils/creator_shell_navigation.dart';
import 'home_updates_screen.dart';
import 'events/event_detail_screen.dart';
import 'desktop/desktop_shell_scope.dart';
import 'events/exhibition_detail_screen.dart';
import 'art/collection_detail_screen.dart';
import 'community/post_detail_screen.dart';
import '../config/config.dart';
import '../utils/map_navigation.dart';
import '../utils/share_deep_link_navigation.dart';
import '../utils/institution_navigation.dart';
import '../utils/home_search_destination.dart';
import '../utils/home_header_display_name.dart';
import '../utils/home/home_quick_action_executor.dart';
import '../utils/home/home_quick_action_models.dart';
import '../utils/home/home_quick_action_registry.dart';
import '../utils/home/home_quick_action_suggestions.dart';
import '../utils/artwork_navigation.dart';
import '../utils/home_rail_creator_identity.dart';
import '../utils/home_activity_cards.dart';
import '../widgets/home/home_promotion_rail.dart';
import '../models/profile_identity_data.dart';
import '../widgets/home/home_search.dart';
import '../widgets/search/kubus_search_result.dart';
import '../widgets/support/support_section.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../utils/user_profile_navigation.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/common/kubus_icon.dart';
import '../widgets/home/home_activity.dart';
import '../widgets/home/home_parts.dart';
import '../widgets/common/programme_cover_fallback.dart';
import '../widgets/home/home_flow.dart';
import '../widgets/home/home_stories.dart';
import '../widgets/home/home_nearby_demand.dart';
import '../utils/kubus_failure.dart';
import '../services/profile_package_mutation_tracker.dart';
import 'home_metrics.dart';
import '../widgets/home/home_panels.dart';
import '../widgets/home/desktop_home_opening.dart';
import '../widgets/home/home_opening.dart';
import 'web3/dao/governance_hub.dart';
import 'web3/artist/artist_studio.dart';
import 'web3/institution/institution_hub.dart';
import 'web3/marketplace/marketplace.dart';
import '../models/event.dart';
import '../utils/kubus_distance_format.dart';
export '../widgets/home/home_activity.dart' show ActivityScreen;

typedef HomeStoriesBuilder = HomeStories Function({
  required bool signedIn,
  required String wallet,
});

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.desktop, this.homeStoriesBuilder});
  final HomeDesktopActions? desktop;

  @visibleForTesting
  final HomeStoriesBuilder? homeStoriesBuilder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class HomeDesktopActions {
  const HomeDesktopActions(
      {required this.panels,
      required this.onMetric,
      required this.onActivity,
      required this.onNotifications,
      required this.onRefresh,
      required this.onRail,
      required this.onSearch,
      this.leadCandidates = const <HomeDesktopLead>[],
      this.leadLoading = false,
      this.leadFailed = false,
      this.onRetryLead});

  /// With [quiet], Home has already said that nothing loaded.
  final Widget Function(Widget? activity, bool quiet) panels;
  final ValueChanged<HomeActivityCardAction> onMetric;
  final VoidCallback onActivity, onNotifications;
  final VoidCallback onRefresh;
  final Future<void> Function(HomeRailItem) onRail;
  final ValueChanged<KubusSearchResult> onSearch;
  final List<HomeDesktopLead> leadCandidates;
  final bool leadLoading;
  final bool leadFailed;
  final VoidCallback? onRetryLead;
}

/// Where the Near read stands; [none] while there is no place to read around,
/// [partial] when it failed but works already stand there.
enum _NearRead { pending, ok, failed, partial, none }

/// No answer came from the server at all.
bool _unreached(Object? error) =>
    classifyKubusFailure(error) == KubusFailureKind.offline ||
    '$error'.contains('ClientException');

@immutable
class HomeNearbyScope {
  const HomeNearbyScope({required this.origin, required this.isMapArea});
  final LatLng? origin;
  final bool isMapArea;

  String detailLabel(AppLocalizations l10n, int distanceMeters) => isMapArea
      ? l10n.mapNearArea
      : formatDistanceMeters(l10n, distanceMeters.toDouble());
}

@visibleForTesting
HomeNearbyScope resolveHomeNearbyScope({
  LatLng? currentPosition,
  KubusMapSessionCamera? mapCamera,
}) {
  if (currentPosition != null) {
    return HomeNearbyScope(origin: currentPosition, isMapArea: false);
  }
  if (mapCamera == null || mapCamera.zoom < minimumMeaningfulMapZoom) {
    return const HomeNearbyScope(origin: null, isMapArea: false);
  }
  return HomeNearbyScope(origin: mapCamera.center, isMapArea: true);
}

class _HomeScreenState extends State<HomeScreen> {
  final HomeSectionFocusController _sectionFocusController =
      HomeSectionFocusController();
  final FocusNode _programmeHeadingFocusNode =
      FocusNode(debugLabel: 'Home programme heading', skipTraversal: true);
  String _lastHomeActivityWallet = '';
  HomeStories? _stories;
  bool _programmeHasNoEvents = false;
  String? _identity;
  String? _locale;

  /// How long Home waits for the record chosen to open it. Its place is not
  /// given to anything else meanwhile, and nothing shown is ever replaced.
  static const Duration _openingPatience = Duration(seconds: 2);
  String? _openingLocale;
  HomeOpeningRecord? _openingForVisit;
  bool _openingDecided = false;
  bool _openingMissed = false;
  bool _openingWaitOver = false;
  Timer? _openingWait;
  bool _homeInFront = true;
  bool searching = false;
  int _nearRefresh = 0;

  @override
  void initState() {
    super.initState();
    ProfilePackageMutationTracker.followingRevision.addListener(_refreshFollow);
    BlockListService().addListener(_openingBlocksChanged);
  }

  @override
  void dispose() {
    ProfilePackageMutationTracker.followingRevision
        .removeListener(_refreshFollow);
    BlockListService().removeListener(_openingBlocksChanged);
    _openingWait?.cancel();
    _programmeHeadingFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.watch<ProfileProvider>();
    final wallet = profile.isSignedIn
        ? profile.currentUser?.walletAddress.trim() ?? ''
        : '';
    final accountId = profile.currentUser?.accountId?.trim() ?? '';
    final identity = '$accountId:${profile.isSignedIn}:$wallet';
    if (identity != _identity) {
      _identity = identity;
      _nearRead = _NearRead.pending;
      _nearError = null;
      _stories = widget.homeStoriesBuilder?.call(
            signedIn: profile.isSignedIn,
            wallet: wallet,
          ) ??
          HomeStories(signedIn: profile.isSignedIn, wallet: wallet);
      _programmeHasNoEvents = false;
      _observeProgrammeAvailability(_stories!);
      _lastHomeActivityWallet = wallet;
      if (wallet.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && wallet == _lastHomeActivityWallet) _loadStats();
        });
      }
    }
    final locale = Localizations.localeOf(context).languageCode;
    if (locale != _locale) {
      _locale = locale;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<PromotionProvider>().loadHomeRails(locale: locale);
        }
      });
    }
    final inFront = TickerMode.valuesOf(context).enabled;
    if (locale != _openingLocale) {
      _openingLocale = locale;
      _waitForOpening();
    } else if (inFront && !_homeInFront && _openingMissed) {
      // The answer came after this page had opened without it. Coming back to
      // Home is a new visit.
      _openingDecided = false;
    }
    _homeInFront = inFront;
    if (_openingForVisit case final shown?
        when _openingDecided && _openingBlocksUnread(shown)) {
      // Another account has another block list. It is waited for as briefly as
      // on the first visit.
      _waitForOpening();
    }
    _decideOpening();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _decideOpening();
  }

  void _waitForOpening() {
    _openingDecided = false;
    _openingWaitOver = false;
    _openingWait?.cancel();
    _openingWait = Timer(_openingPatience, () {
      _openingWaitOver = true;
      if (mounted && !_openingDecided) setState(_decideOpening);
    });
  }

  /// Settles once per visit what opens Home. A read that fails or takes too
  /// long leaves the page as it is without a choice.
  void _decideOpening() {
    if (_openingDecided) return;
    final rails = context.read<PromotionProvider>();
    final answered = rails.homeRailsAnsweredFor(_openingLocale!);
    final record = answered ? _usableHomeOpening(rails.homeOpening) : null;
    final unread = record != null && _openingAwaitsBlocks(record);
    if (!answered || unread) {
      // The wide page is still looking for its own work anyway. A narrower one
      // shows nothing below its head meanwhile, so it never waits any longer.
      final lead = KubusGrid.of(context).isDesktop ? widget.desktop : null;
      if (!_openingWaitOver || (lead?.leadLoading ?? false)) return;
    }
    _openingWait?.cancel();
    _openingDecided = true;
    _openingMissed = !answered || unread;
    _openingForVisit = unread ? null : record;
  }

  void _refreshStories() {
    final profile = context.read<ProfileProvider>();
    final wallet = profile.isSignedIn
        ? profile.currentUser?.walletAddress.trim() ?? ''
        : '';
    final stories = widget.homeStoriesBuilder?.call(
          signedIn: profile.isSignedIn,
          wallet: wallet,
        ) ??
        HomeStories(signedIn: profile.isSignedIn, wallet: wallet);
    setState(() {
      _stories = stories;
      _programmeHasNoEvents = false;
    });
    _observeProgrammeAvailability(stories);
    _lastHomeActivityWallet = wallet;
  }

  void _refreshFollow() {
    if (_stories?.signedIn != true) return;
    setState(() {
      _stories?.retryPeople();
    });
  }

  void _openingBlocksChanged() {
    if (mounted) setState(_decideOpening);
  }

  HomeOpeningRecord? _usableHomeOpening(HomeOpeningRecord? record) =>
      record == null ||
              MediaUrlResolver.resolveDisplayUrl(record.imageUrl) == null
          ? null
          : record;

  /// A person or a post is shown to a signed-in reader only once it is known
  /// whom they have blocked. After a change of account that is asked again.
  bool _openingBlocksUnread(HomeOpeningRecord record) =>
      (record.entityType == HomeOpeningEntityType.profile ||
          record.entityType == HomeOpeningEntityType.post) &&
      !BlockListService().isLoadedForCurrent;

  bool _openingAwaitsBlocks(HomeOpeningRecord record) {
    if (!_openingBlocksUnread(record)) return false;
    unawaited(BlockListService().readBlockedWallets().then<void>((_) {
      if (mounted) setState(_decideOpening);
    }, onError: (Object _, StackTrace __) {}));
    return _openingBlocksUnread(record);
  }

  bool _homeOpeningIsBlocked(HomeOpeningRecord record) =>
      switch (record.entityType) {
        HomeOpeningEntityType.profile => BlockListService()
            .currentlyBlocks(wallet: record.id, accountId: record.id),
        HomeOpeningEntityType.post => BlockListService().currentlyBlocks(
            wallet: record.authorWallet, accountId: record.authorId),
        _ => false,
      };

  void _retryStoryPart(VoidCallback retry) => setState(retry);

  void _observeProgrammeAvailability(HomeStories stories) {
    unawaited(
      stories.events.then<void>(
        (page) {
          if (!mounted || !identical(_stories, stories)) return;
          final empty = page.rows.isEmpty;
          if (_programmeHasNoEvents != empty) {
            setState(() => _programmeHasNoEvents = empty);
          }
        },
        onError: (Object _, StackTrace __) {},
      ),
    );
  }

  void _retryProgrammeEvents() {
    final stories = _stories;
    if (stories == null) return;
    stories.retryEvents();
    setState(() => _programmeHasNoEvents = false);
    _observeProgrammeAvailability(stories);
  }

  _NearRead _nearRead = _NearRead.pending;
  Object? _nearError;
  Future<Object?>? _eventsSeen;
  Object? _eventsError;

  /// The events read is one future; its failure is part of what Home says once.
  void _watchEvents(Future<Object?> events) {
    if (identical(events, _eventsSeen)) return;
    _eventsSeen = events;
    _eventsError = null;
    events.then<void>((_) {}, onError: (Object error, StackTrace _) {
      if (mounted && identical(events, _eventsSeen)) {
        setState(() => _eventsError = error);
      }
    });
  }

  void _readNear(_NearRead read, Object? error) {
    if (!mounted || (read == _nearRead && error == _nearError)) return;
    setState(() {
      _nearRead = read;
      _nearError = error;
    });
  }

  Future<void> _refresh() async {
    _nearRead = _NearRead.pending;
    _nearError = null;
    _nearRefresh++;
    _refreshStories();
    final profile = context.read<ProfileProvider>();
    if (profile.isSignedIn) {
      unawaited(context.read<HomeFollowingProvider?>()?.refresh());
    } else if (profile.isAccountUnread) {
      profile.readAccountAgain();
    }
    _loadStats(force: true);
    final railsProvider = context.read<PromotionProvider>();
    final railsRevision = railsProvider.homeRailsRevision;
    final openingLocale = _openingLocale;
    final rails = railsProvider.loadHomeRails(locale: _locale!, force: true);
    final activity =
        context.read<RecentActivityProvider>().refresh(force: true);
    widget.desktop?.onRefresh();
    // Every part says by itself what did not load.
    await Future.wait(<Future<void>>[rails, activity])
        .then<void>((_) {}, onError: (Object _, StackTrace __) {});
    if (mounted &&
        openingLocale == _openingLocale &&
        railsProvider.homeRailsRevision > railsRevision) {
      setState(() {
        _openingDecided = false;
        _openingWaitOver = true;
        _decideOpening();
      });
    }
  }

  void _loadStats({bool force = false}) {
    final walletAddress = _lastHomeActivityWallet;
    if (walletAddress.isEmpty) return;
    final statsProvider = context.read<StatsProvider>();
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    unawaited(
      statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: walletAddress,
        forceRefresh: force,
        metrics: homeActivityPublicSnapshotMetrics,
        scope: 'public',
      ),
    );
    unawaited(
      statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: walletAddress,
        forceRefresh: force,
        metrics: homeActivityPrivateSnapshotMetrics,
        scope: 'private',
      ),
    );
    unawaited(
      exhibitionsProvider.loadExhibitions(
        refresh: true,
        mine: true,
        limit: 50,
      ),
    );
    final nowUtc = DateTime.now().toUtc();
    unawaited(
      statsProvider.ensureSeries(
        entityType: 'user',
        entityId: walletAddress,
        forceRefresh: force,
        metric: 'viewsReceived',
        bucket: 'month',
        timeframe: 'all',
        from: homeActivityProgramViewsFromUtc().toIso8601String(),
        to: homeActivityProgramViewsToUtc(nowUtc).toIso8601String(),
        groupBy: 'targetType',
        scope: 'private',
      ),
    );
  }

  void _retryFailedStats() {
    final walletAddress = _lastHomeActivityWallet;
    if (walletAddress.isEmpty) return;
    final statsProvider = context.read<StatsProvider>();
    final exhibitionsProvider = context.read<ExhibitionsProvider>();
    final nowUtc = DateTime.now().toUtc();
    final from = homeActivityProgramViewsFromUtc().toIso8601String();
    final to = homeActivityProgramViewsToUtc(nowUtc).toIso8601String();
    final failed = <HomeMetricReadSource>{
      if (statsProvider.snapshotError(
            entityType: 'user',
            entityId: walletAddress,
            metrics: homeActivityPublicSnapshotMetrics,
            scope: 'public',
          ) !=
          null)
        HomeMetricReadSource.publicSnapshot,
      if (statsProvider.snapshotError(
            entityType: 'user',
            entityId: walletAddress,
            metrics: homeActivityPrivateSnapshotMetrics,
            scope: 'private',
          ) !=
          null)
        HomeMetricReadSource.privateSnapshot,
      if (statsProvider.seriesError(
            entityType: 'user',
            entityId: walletAddress,
            metric: 'viewsReceived',
            bucket: 'month',
            timeframe: 'all',
            from: from,
            to: to,
            groupBy: 'targetType',
            scope: 'private',
          ) !=
          null)
        HomeMetricReadSource.programViews,
      if (exhibitionsProvider.myExhibitionsError != null)
        HomeMetricReadSource.exhibitions,
    };
    retryFailedHomeMetricReads(
      failed: failed,
      refreshPublicSnapshot: () => unawaited(statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: walletAddress,
        metrics: homeActivityPublicSnapshotMetrics,
        scope: 'public',
        forceRefresh: true,
      )),
      refreshPrivateSnapshot: () => unawaited(statsProvider.ensureSnapshot(
        entityType: 'user',
        entityId: walletAddress,
        metrics: homeActivityPrivateSnapshotMetrics,
        scope: 'private',
        forceRefresh: true,
      )),
      refreshProgramViews: () => unawaited(statsProvider.ensureSeries(
        entityType: 'user',
        entityId: walletAddress,
        metric: 'viewsReceived',
        bucket: 'month',
        timeframe: 'all',
        from: from,
        to: to,
        groupBy: 'targetType',
        scope: 'private',
        forceRefresh: true,
      )),
      refreshExhibitions: () => unawaited(exhibitionsProvider.loadExhibitions(
        refresh: true,
        mine: true,
        limit: 50,
      )),
    );
  }

  void _action(String key) {
    unawaited(
      HomeQuickActionExecutor.execute(
        context,
        key,
        source: widget.desktop == null
            ? HomeQuickActionSurface.mobileHome
            : HomeQuickActionSurface.desktopHome,
        focusHomeSection: _sectionFocusController.focus,
      ),
    );
  }

  void _push(Widget screen, {String? title}) {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      if (title != null) {
        shell.pushSubScreen(title: title, child: screen);
      } else {
        final route = switch (screen) {
          ArtistStudio() => '/artist-studio',
          InstitutionHub() => '/institution',
          KubusNodeScreen() => '/kubus-node',
          GovernanceHub() => '/governance',
          Marketplace() => '/marketplace',
          _ => null,
        };
        if (route != null) {
          shell.navigateToRoute(route);
        } else {
          shell.pushScreen(screen);
        }
      }
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _event(KubusEvent e) =>
      _push(EventDetailScreen(eventId: e.id), title: e.title);
  Future<void> _openRail(HomeRailItem item) async {
    await (widget.desktop?.onRail ?? _openHomeRailItem)(item);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    final user = profile.currentUser;
    final arriving = profile.isAccountArriving;
    final web = AppConfig.web3Enabled ? context.watch<Web3Provider?>() : null;
    final wallet = profile.isSignedIn &&
            user?.walletAddress.trim() == web?.walletAddress.trim()
        ? web?.walletAddress.trim() ?? ''
        : '';
    final desktop = widget.desktop;
    final stories = _stories!;
    Future<void> loadMore(Future<void> Function() load) async {
      await load();
      if (mounted && identical(_stories, stories)) setState(() {});
    }

    final role = [
      if (user?.isArtist == true) l.homeBoardStudio,
      if (user?.isInstitution == true) l.commonInstitution
    ].join(', ');
    final unread = context.watch<NotificationProvider>().unreadCount;
    final header = HomeHeader(
        name: user == null
            ? l.homeGuestHeaderTitle
            : resolveHomeHeaderDisplayName(
                user: user, fallbackLabel: l.homeDefaultDisplayName),
        greeting: user == null ? '' : _getGreeting(l),
        role: role.isEmpty ? null : role,
        photo: user == null
            ? null
            : HomeIdentityPortrait(
                subjectId: user.accountId ?? user.id,
                displayName: user.displayName,
                avatarUrl: user.avatar,
                isArtist: user.isArtist,
                isInstitution: user.isInstitution,
              ),
        unread: unread,
        account: () => _action('profile'),
        search: () => setState(() => searching = true),
        notifications:
            desktop?.onNotifications ?? () => openHomeUpdates(context),
        settings: () => _action('settings'));
    final rails = context.watch<PromotionProvider>();
    final groups = <PromotionEntityType, List<HomeEntry>>{};
    for (final rail in rails.homeRails) {
      for (final item in rail.items) {
        if (item.id.trim().isEmpty) continue;
        final identity = homeRailItemIsIdentity(item.entityType)
            ? ProfileIdentityData.fromHomeRailItem(item,
                fallbackLabel: item.title)
            : null;
        final author = resolveArtworkHomeRailCreator(item,
            fallbackLabel: l.commonUnknownArtist);
        (groups[item.entityType] ??= []).add(HomeEntry(
            item.title, () => _openRail(item),
            id: item.id,
            photo: identity != null
                ? HomeIdentityPortrait(
                    subjectId:
                        item.entityType == PromotionEntityType.institution
                            ? item.id
                            : identity.userId,
                    wallet: item.entityType == PromotionEntityType.institution
                        ? ''
                        : identity.walletSeed,
                    displayName: identity.label,
                    avatarUrl: identity.avatarUrl,
                    isArtist: identity.isArtist,
                    isInstitution:
                        item.entityType == PromotionEntityType.institution ||
                            identity.isInstitution,
                    isVerified: identity.isVerified,
                  )
                : HomePhoto(item.imageUrl,
                    recordId: item.id,
                    artwork: item.entityType == PromotionEntityType.artwork,
                    programme: switch (item.entityType) {
                      PromotionEntityType.event => ProgrammeCoverKind.event,
                      PromotionEntityType.exhibition =>
                        ProgrammeCoverKind.exhibition,
                      _ => null,
                    }),
            coverImageUrl:
                identity == null ? null : resolveHomeRailIdentityCover(item),
            detail: item.promotion.isPromoted
                ? [l.markerBadgePromoted, author?.label ?? item.subtitle]
                    .whereType<String>()
                    .join(' · ')
                : author?.label ?? item.subtitle));
      }
    }
    _watchEvents(stories.events);
    final railsFailed = !rails.featuredLoading && rails.homeError != null;
    // R61.5: with every read failed, Home says it once.
    final allFailed = railsFailed &&
        _eventsError != null &&
        const {_NearRead.failed, _NearRead.partial, _NearRead.none}
            .contains(_nearRead);
    final offline = allFailed &&
        [_eventsError, rails.homeError, _nearError].any(_unreached);
    final hasLately = context.select<RecentActivityProvider, bool>((p) =>
        p.activities.isNotEmpty ||
        p.isLoading ||
        (p.error != null && !allFailed));
    final recent =
        context.watch<NavigationProvider>().getQuickActionScreens(maxItems: 12);
    final keys = recent.isEmpty
        ? resolveSuggestedQuickActionKeys(profile.userPersona, user)
        : recent.map((e) => e.key);
    final shortcuts = <HomeSection>[];
    for (final key in keys.toSet().where(HomeQuickActionRegistry.contains)) {
      if (key == 'events' && _programmeHasNoEvents) continue;
      final labelKey = HomeQuickActionRegistry.of(key).labelKey;
      // Home writes it as a sentence; the navigation keeps its own name.
      final label = labelKey == NavigationScreenLabelKey.exploreMap
          ? l.homeIntroExploreMapAction
          : labelKey.resolve(l);
      shortcuts.add((
        id: key,
        label: label,
        child:
            HomeRow(HomeEntry(label, () => _action(key), id: key), arrow: true)
      ));
    }
    void requireWallet() => _showWalletOnboarding(context);
    final stair = homeStair(l,
        // Both open with the approval; neither needs a wallet.
        studio:
            user?.isArtist == true ? () => _push(const ArtistStudio()) : null,
        institution: user?.isInstitution == true
            ? () => _push(const InstitutionHub())
            : null,
        // A guest gets no cubes; Node stays in the places menu.
        node: user != null && AppConfig.isFeatureEnabled('availabilityNodes')
            ? () => _push(const KubusNodeScreen())
            : null);
    // The desktop opening carries the first two cubes; the programme below it
    // carries only the rest, so no way in is drawn twice. Where the opening has
    // no room, the programme carries them all.
    final openingStair = stair.take(2).toList(growable: false);
    final besideOpening =
        stair.skip(openingStair.length).toList(growable: false);
    final railOpening = _openingForVisit;
    final railCopy = railOpening == null
        ? null
        : HomeOpeningCopy.fromRecord(context, railOpening);
    final selectedOpening = railOpening != null &&
            railCopy?.title.trim().isNotEmpty == true &&
            !_openingBlocksUnread(railOpening) &&
            !_homeOpeningIsBlocked(railOpening)
        ? railOpening
        : null;
    final selectedCopy = selectedOpening == null ? null : railCopy;
    Widget Function(
            bool Function() canSettleImageAspect, String firstSectionId)?
        phoneOpeningBuilder;
    if (selectedOpening != null) {
      phoneOpeningBuilder =
          (canSettleImageAspect, firstSectionId) => HomePhoneOpening(
                record: selectedOpening,
                guest: profile.isGuest,
                firstSectionId: firstSectionId,
                canSettleImageAspect: canSettleImageAspect,
                onOpen: () => unawaited(_openHomeOpening(selectedOpening)),
              );
    }
    final automaticLead =
        desktop == null ? null : selectHomeDesktopLead(desktop.leadCandidates);
    final openingPending = !_openingDecided && selectedOpening == null;
    final openingLead = selectedOpening == null || selectedCopy == null
        ? (openingPending ? null : automaticLead)
        : HomeDesktopLead.fromOpening(
            selectedOpening,
            selectedCopy,
            onOpen: () => unawaited(_openHomeOpening(selectedOpening)),
          );
    final opening = desktop == null
        ? null
        : DesktopHomeOpening(
            key: ValueKey<String>(
                'desktop-home-opening:${user?.accountId ?? 'guest'}'),
            greeting: _getGreeting(l),
            name: user == null
                ? null
                : resolveHomeHeaderDisplayName(
                    user: user, fallbackLabel: l.homeDefaultDisplayName),
            unread: unread,
            actions: openingStair,
            guest: user == null,
            lead: openingLead,
            leadLoading: desktop.leadLoading || openingPending,
            leadFailed: desktop.leadFailed,
            retryLead: desktop.onRetryLead,
            onAccount: user == null ? null : () => _action('profile'),
            onSearch: () => setState(() => searching = true),
            // The panels say a failed lead, the programme chapter the events,
            // the first gallery the rails; with all out, Home says it once.
            saidByPage: true,
            week: HomeDesktopWeek(
              events: stories.events,
              rails: rails.homeRails,
              railsLoading: rails.featuredLoading,
              railsFailed: !rails.featuredLoading && rails.homeError != null,
              onRetryEvents: _retryProgrammeEvents,
              onRetryRails: () =>
                  unawaited(rails.loadHomeRails(locale: _locale!, force: true)),
              onOpenEvent: _event,
              onOpenRail: _openRail,
            ),
          );
    final activity = hasLately
        ? HomeActivity(
            quiet: allFailed,
            more: desktop?.onActivity ?? () => _push(const ActivityScreen()))
        : null;
    final metrics = HomeMetrics(
        key: ValueKey<String>('home-metrics:${user?.accountId ?? ''}:$wallet'),
        retry: _retryFailedStats,
        quiet: allFailed,
        desktopAction: desktop?.onMetric);
    final walletLine = AppConfig.allowsDestination('wallet') &&
            web != null &&
            web.hasWalletIdentity &&
            wallet.isNotEmpty
        ? HomeWallet(
            web.formatAddress(wallet, startChars: 4),
            // The block it stands in already says "Test network".
            web.currentNetwork.toLowerCase() == 'devnet'
                ? ''
                : web.currentNetwork.toUpperCase(),
            () => _copyWalletAddress(wallet))
        : null;
    final labs = AppConfig.web3Enabled
        ? HomeLabs(
            connected: wallet.isNotEmpty && web?.hasWalletIdentity == true,
            onDao: () => _push(const GovernanceHub()),
            onMarketplace: () => _push(const Marketplace()),
            onLocked: requireWallet,
            wallet: walletLine)
        : const SizedBox.shrink();
    // Desktop shows the platform's counts above; a guest is then not also
    // told that there is nothing to count.
    final platformCounted = desktop != null &&
        !profile.isSignedIn &&
        context.select<StatsProvider?, bool>((stats) =>
            stats
                ?.getSnapshot(
                  entityType: 'platform',
                  entityId: 'global',
                  metrics: const [
                    'artworks',
                    'arEnabledArtworks',
                    'posts',
                    'groups'
                  ],
                  scope: 'public',
                )
                ?.counters
                .values
                .any((count) => count > 0) ??
            false);
    final sections = <HomeSection>[];
    void section(String id, String label, Widget child) =>
        sections.add((id: id, label: label, child: child));
    var railFailureShown = false;
    void retryRails() =>
        unawaited(rails.loadHomeRails(locale: _locale!, force: true));
    Widget railResults(Widget content) {
      if (railsFailed && !allFailed && !railFailureShown) {
        railFailureShown = true;
        return HomeReadResults(
          content: content,
          failed: true,
          retry: retryRails,
        );
      }
      return content;
    }

    void gallery(PromotionEntityType kind, String title) {
      final list = groups[kind];
      if (list != null) {
        section(
            kind.name,
            title,
            // HomeFlow sets the margin: neighbouring lists share one grid.
            railResults(HomeGallery(title, list)));
      }
    }

    HomeMessage notLoaded() =>
        HomeMessage(offline ? l.commonOffline : l.commonDidNotLoad,
            retry: _refresh);
    final nearOut = allFailed && _nearRead == _NearRead.failed;
    // The line stands under the first word that did not load.
    final nearPart = allFailed && _nearRead == _NearRead.partial;
    // Whoever is still on the way gets the order of a signed-in Home: nothing
    // moves once the name is there.
    final guest = profile.isGuest;
    final nearSaysIt = (nearOut || nearPart) && guest;
    void nearby() {
      if (nearSaysIt && nearOut) {
        section(
            'near',
            l.homeBoardNear,
            HomeChapter(l.homeBoardNear, notLoaded(),
                opens: true,
                link: HomeLink(l.homeBoardOnMap, () => _action('map'),
                    icon: KubusGlyph.map)));
      } else if (!nearOut) {
        section(
            'near',
            l.homeBoardNear,
            _HomeNearChapter(
              key: ValueKey((_identity, _nearRefresh)),
              guest: guest,
              quiet: allFailed,
              notice: nearSaysIt ? notLoaded() : null,
              onMap: () => _action('map'),
              onRead: _readNear,
            ));
      }
    }

    // A guest reads what is near first, then what happens today.
    if (guest) nearby();
    if (!allFailed) {
      section(
          'programme',
          l.homeRailEventsTitle,
          HomePageDemand(
            onNearEnd: () => loadMore(stories.loadMoreEvents),
            child: Builder(
              builder: (context) => HomeProgrammeChapter(
                stories,
                HomeOpeningShown.of(context) ? besideOpening : stair,
                _retryProgrammeEvents,
                _event,
                // Near follows with the same link when it is on the page.
                more: guest || nearOut ? () => _action('map') : null,
                headingFocusNode: _programmeHeadingFocusNode,
              ),
            ),
          ));
    } else if (!nearSaysIt) {
      section(
          'programme',
          l.homeRailEventsTitle,
          Builder(
              builder: (context) => HomeChapter(
                  l.homeRailEventsTitle, notLoaded(),
                  falls: true,
                  stair:
                      HomeOpeningShown.of(context) ? besideOpening : stair)));
    }
    if (!guest) nearby();
    section(
        'follow',
        l.homeBoardFollow,
        HomePageDemand(
          onNearEnd: () => loadMore(stories.loadMorePeople),
          child: HomeFollow(
            stories,
            () => _action('community'),
            () => _retryStoryPart(stories.retryPeople),
            quiet: allFailed,
            arriving: arriving,
            readAccountAgain:
                profile.isAccountUnread ? profile.readAccountAgain : null,
          ),
        ));
    if (desktop != null) {
      section('panels', l.homeBoardTrending,
          HomeReading(desktop.panels(activity, allFailed)));
    }
    final feed = HomePageDemand(
      onNearEnd: () => loadMore(stories.loadMorePosts),
      child: HomeFeed(
        stories,
        () => _action('community'),
        () => _retryStoryPart(stories.retryPosts),
        quiet: allFailed,
      ),
    );
    section(
        'you',
        l.commonYou,
        HomeChapter(
            l.commonYou,
            // A guest has no numbers and so no tabs: one sentence, then the
            // feed under its own name, for these are other people's posts.
            !profile.isSignedIn
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: KubusSpace.s34,
                    children: [
                        if (!platformCounted && guest) metrics,
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: KubusSpace.s13,
                            children: [
                              if (!allFailed) HomeHeading(l.commonFeed),
                              feed
                            ]),
                      ])
                : HomeTabs(
                    stats: desktop != null
                        ? metrics
                        : PhoneHomeSummary(
                            // Without the block the wallet keeps its place.
                            wallet: AppConfig.allowsDestination('web3')
                                ? null
                                : walletLine,
                            activity: activity,
                            metrics: metrics),
                    feed: feed),
            falls: true));
    // Nothing ranked yet shows nothing.
    if (!allFailed &&
        groups.isEmpty &&
        (rails.featuredLoading || railsFailed)) {
      section(
          'status',
          l.homeRailArtworksTitle,
          HomeReading(HomeMessage(
              rails.featuredLoading ? l.commonLoading : l.commonDidNotLoad,
              retry: rails.homeError == null ? null : retryRails)));
    }
    if (desktop == null) {
      gallery(PromotionEntityType.profile, l.homeRailArtistsTitle);
      gallery(PromotionEntityType.institution, l.homeRailInstitutionsTitle);
      gallery(PromotionEntityType.exhibition, l.homeRailExhibitionsTitle);
    } else {
      for (final (kind, title) in <(PromotionEntityType, String)>[
        (PromotionEntityType.profile, l.homeRailArtistsTitle),
        (PromotionEntityType.institution, l.homeRailInstitutionsTitle),
        (PromotionEntityType.exhibition, l.homeRailExhibitionsTitle),
        (PromotionEntityType.event, l.homeRailMoreEventsTitle),
        (PromotionEntityType.artwork, l.homeRailArtworksTitle),
      ]) {
        final items = groups[kind];
        if (items != null && items.isNotEmpty) {
          section(kind.name, title,
              railResults(HomeGallery(title, items, compact: true)));
        }
      }
    }

    final walletAlone = !AppConfig.allowsDestination('web3');
    if (desktop != null && walletLine != null && walletAlone) {
      section('wallet', l.navigationScreenWallet, HomeReading(walletLine));
    }
    if (desktop != null &&
        (AppConfig.isFeatureEnabled('availabilityNodes') ||
            AppConfig.allowsDestination('web3'))) {
      section(
          'labs',
          l.homeBoardLabs,
          HomeReading(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: KubusSpace.s13,
              children: [
                HomeInfrastructure(
                    node: AppConfig.isFeatureEnabled('availabilityNodes')
                        ? () => _push(const KubusNodeScreen())
                        : null,
                    editions: AppConfig.allowsDestination('marketplace')
                        ? () => _action('marketplace')
                        : null,
                    governance: AppConfig.allowsDestination('dao_hub')
                        ? () => _action('dao_hub')
                        : null),
                if (walletLine != null && !walletAlone) walletLine,
              ])));
    } else if (AppConfig.allowsDestination('web3')) {
      section('labs', l.homeBoardLabs, HomeReading(labs));
    }
    if (desktop == null) {
      gallery(PromotionEntityType.event, l.homeRailMoreEventsTitle);
      gallery(PromotionEntityType.artwork, l.homeRailArtworksTitle);
    }
    final actionTitle =
        recent.isEmpty ? l.homeQuickActionsTitle : l.homeRecentlyUsedLabel;
    if (shortcuts.isNotEmpty) {
      section('quick', actionTitle, const SizedBox.shrink());
    }
    // Donation links are not part of a store build.
    if (AppConfig.web3Enabled) {
      section('support', l.supportSectionTitle,
          const HomeReading(SupportSectionCard()));
    }
    // Home has its own semantics node: signing in under a covering route
    // rebuilds it, and without the node the desktop flush hits a null node.
    return Semantics(
        container: true,
        explicitChildNodes: true,
        child: Scaffold(
            backgroundColor: KubusFamilyColors.of(context).ground,
            body: Padding(
                padding: EdgeInsets.only(
                    left: KubusGrid.of(context).isDesktop
                        ? homeNoSpacing
                        : KubusIslandScope.maybeOf(context)?.uprightInset ??
                            homeNoSpacing),
                child: Stack(children: [
                  // Home under the open search is out of reach for the
                  // keyboard and a screen reader.
                  Positioned.fill(
                      child: ExcludeFocus(
                          excluding: searching,
                          child: ExcludeSemantics(
                              excluding: searching,
                              child: HomeFlow(
                                  key: ValueKey(_identity),
                                  desktopRailInset: desktop == null
                                      ? null
                                      : KubusGrid.of(context).isDesktop
                                          ? KubusIslandScope.maybeOf(context)
                                                  ?.uprightInset ??
                                              KubusIslandMetrics.uprightInset(
                                                  MediaQuery.sizeOf(context)
                                                      .width)
                                          : homeNoSpacing,
                                  onRefresh: _refresh,
                                  header: header,
                                  opening: opening,
                                  phoneOpeningBuilder: phoneOpeningBuilder,
                                  openingPending: openingPending,
                                  sections: sections,
                                  shortcuts: shortcuts,
                                  sectionFocusController:
                                      _sectionFocusController,
                                  programmeHeadingFocusNode:
                                      _programmeHeadingFocusNode,
                                  slot: 'quick',
                                  shortcutsTitle: actionTitle,
                                  owner: user?.accountId ?? 'guest')))),
                  if (searching)
                    Positioned.fill(
                        child: HomeSearch(
                            close: () => setState(() => searching = false),
                            select: _handleHomeSearchResultTap))
                ]))));
  }

  Future<void> _copyWalletAddress(String walletAddress) async {
    if (walletAddress.trim().isEmpty) return;
    if (!await copyOrShow(context, walletAddress.trim())) return;
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(l10n.walletHomeAddressCopiedToast)),
    );
  }

  Future<void> _handleHomeSearchResultTap(KubusSearchResult result) async {
    setState(() => searching = false);
    widget.desktop?.onSearch(result);

    FocusScope.of(context).unfocus();

    final markerId = result.markerId?.trim() ?? '';
    if (result.kind == KubusSearchResultKind.marker && markerId.isNotEmpty) {
      await ShareDeepLinkNavigation.open(
        context,
        ShareDeepLinkTarget(type: ShareEntityType.marker, id: markerId),
      );
      return;
    }

    final isMapSubjectResult =
        result.kind == KubusSearchResultKind.institution ||
            result.kind == KubusSearchResultKind.event ||
            result.kind == KubusSearchResultKind.exhibition;
    if (isMapSubjectResult && markerId.isNotEmpty && result.position == null) {
      await ShareDeepLinkNavigation.open(
        context,
        ShareDeepLinkTarget(type: ShareEntityType.marker, id: markerId),
      );
      return;
    }

    if (isMapSubjectResult && result.position != null) {
      MapNavigation.open(
        context,
        center: result.position!,
        zoom: 15,
        autoFollow: false,
        initialMarkerId: result.markerId,
        initialArtworkId: result.artworkId,
        initialSubjectId: result.subjectId,
        initialSubjectType: result.subjectType,
        initialTargetLabel: result.label,
      );
      return;
    }

    if (result.kind == KubusSearchResultKind.institution) {
      final institutionId = result.id?.trim() ?? '';
      final profileTargetId = InstitutionNavigation.resolveProfileTargetId(
        institutionId: institutionId,
        data: result.data,
      );
      if (institutionId.isNotEmpty || profileTargetId != null) {
        await InstitutionNavigation.open(
          context,
          institutionId: institutionId,
          profileTargetId: profileTargetId,
          data: result.data,
          title: result.label,
        );
        return;
      }
      if (result.position != null) {
        MapNavigation.open(
          context,
          center: result.position!,
          zoom: 15,
          autoFollow: false,
          initialSubjectId: institutionId.isNotEmpty ? institutionId : null,
          initialSubjectType: 'institution',
          initialTargetLabel: result.label,
        );
        return;
      }
    }

    final id = result.id?.trim() ?? '';
    if (id.isNotEmpty && result.kind == KubusSearchResultKind.event) {
      _push(EventDetailScreen(eventId: id), title: result.label);
      return;
    }
    if (id.isNotEmpty && result.kind == KubusSearchResultKind.exhibition) {
      _push(ExhibitionDetailScreen(exhibitionId: id), title: result.label);
      return;
    }
    final destination = HomeSearchDestination.fromResult(result);
    switch (destination.kind) {
      case HomeSearchDestinationKind.artwork:
        await openArtwork(context, destination.id!, source: 'home_search');
        return;
      case HomeSearchDestinationKind.collection:
        await CreatorShellNavigation.openCollectionDetailWorkspace(
          context,
          collectionId: destination.id!,
          collectionName: result.label,
        );
        return;
      case HomeSearchDestinationKind.profile:
        await UserProfileNavigation.open(context, userId: destination.id!);
        return;
      case HomeSearchDestinationKind.map:
        MapNavigation.open(
          context,
          center: destination.position!,
          zoom: 15,
          autoFollow: false,
        );
        return;
      case HomeSearchDestinationKind.none:
        ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context)!
                .activityNavigationUnableToOpenToast)));
        return;
    }
  }

  String _getGreeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l10n.commonGreetingMorning;
    if (hour < 17) return l10n.commonGreetingAfternoon;
    return l10n.commonGreetingEvening;
  }

  Future<void> _openHomeRailItem(HomeRailItem item) async {
    switch (item.entityType) {
      case PromotionEntityType.artwork:
        await openArtwork(context, item.id, source: 'home_rail');
        return;
      case PromotionEntityType.profile:
        await UserProfileNavigation.open(context, userId: item.id);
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
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EventDetailScreen(eventId: item.id),
          ),
        );
        return;
      case PromotionEntityType.exhibition:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExhibitionDetailScreen(exhibitionId: item.id),
          ),
        );
        return;
    }
  }

  Future<void> _openHomeOpening(HomeOpeningRecord record) async {
    switch (record.entityType) {
      case HomeOpeningEntityType.artwork:
        await openArtwork(context, record.id, source: 'home_opening');
        return;
      case HomeOpeningEntityType.profile:
        await UserProfileNavigation.open(
          context,
          userId: record.id,
          username: record.username,
        );
        return;
      case HomeOpeningEntityType.institution:
        await InstitutionNavigation.open(
          context,
          institutionId: record.id,
          data: <String, dynamic>{
            'id': record.id,
            'name': record.title,
            'category': record.category,
            'city': record.town,
            'country': record.country,
          },
          title: record.title,
        );
        return;
      case HomeOpeningEntityType.event:
        _push(EventDetailScreen(eventId: record.id), title: record.title);
        return;
      case HomeOpeningEntityType.exhibition:
        _push(
          ExhibitionDetailScreen(exhibitionId: record.id),
          title: record.title,
        );
        return;
      case HomeOpeningEntityType.collection:
        _push(
          CollectionDetailScreen(collectionId: record.id),
          title: record.title,
        );
        return;
      case HomeOpeningEntityType.post:
        await PostDetailScreen.openById(context, record.id);
        return;
    }
  }

  // Navigation and interaction methods
  // Canonical wallet capability acquisition, shared with the rest of the
  // app. This used to push an informational Web3 onboarding screen straight
  // into wallet creation/connection, bypassing the contextual account gate
  // for guests. The gate now owns capability acquisition and asks only for what
  // this tap needs: the wallet. Guests get an account first, then wallet setup;
  // signed-in users missing only the wallet go straight to wallet setup. No
  // role or profile questionnaire stands in between.
  Future<void> _showWalletOnboarding(BuildContext context) async {
    if (kDebugMode) {
      debugPrint('HomeScreen: wallet capability activation triggered');
    }
    final l10n = AppLocalizations.of(context)!;
    await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.authConnectWalletButton,
      returnRoute: '/main',
      sourceScreen: 'home_screen',
      requirements: ProtectedActionRequirements.wallet,
    );
  }
}

/// Keep permission, position and hydration updates local to this chapter.
/// The parent keys it by account and manual refresh.
class _HomeNearChapter extends StatefulWidget {
  const _HomeNearChapter(
      {super.key,
      required this.onMap,
      required this.guest,
      required this.quiet,
      this.notice,
      required this.onRead});
  final VoidCallback onMap;
  final void Function(_NearRead, Object?) onRead;

  /// Without a position a guest has one action: use my location.
  final bool guest;

  /// Home already says that nothing loaded; the works that did stay.
  final bool quiet;

  /// Home's one line for everything that did not load, under the works kept.
  final Widget? notice;

  @override
  State<_HomeNearChapter> createState() => _HomeNearChapterState();
}

class _HomeNearChapterState extends State<_HomeNearChapter> {
  final _nearby = HomeNearbyDemand();
  final _location = HomeNearbyLocation();

  /// Pressed: without a position the reason is said, as on the map.
  Future<void> _useLocation(void Function() settled) async {
    final answer = _location.resolve(settled, prompt: true);
    setState(() {});
    await answer;
    if (!mounted || !_location.attempted || _location.position != null) return;
    MapRecenterFeedback.showUnavailable(
      context,
      status: _location.refusal ??
          WalkingLocationAccessStatus.liveLocationUnavailable,
      api: GeolocatorWalkingLocationService.shared,
      onRetry: () {
        if (mounted) unawaited(_useLocation(settled));
      },
      forMap: false,
    );
  }

  @override
  void dispose() {
    _nearby.dispose();
    _location.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final active = TickerMode.valuesOf(context).enabled;
    if (!active && _location.attempted) _location.clear();
    final currentPosition = context.select<WalkingNavigationProvider?, LatLng?>(
            (p) => p?.currentPosition) ??
        _location.position;
    final nearbyScope = resolveHomeNearbyScope(
      currentPosition: currentPosition,
      mapCamera: context.read<KubusMapSessionMemory?>()?.camera,
    );
    final origin = nearbyScope.origin;
    // Both shell layouts mute inactive tabs. Watch that change so a newly
    // remembered map area is read as soon as the visitor returns to Home.
    void settled() {
      if (mounted) setState(() {});
    }

    if (active && currentPosition == null) {
      unawaited(_location.resolve(settled));
    }
    final artworks = origin == null ? null : context.watch<ArtworkProvider>();
    final near = origin == null
        ? <HomeEntry>[]
        : _nearby
            .ranked(
                origin,
                artworks!.getArtworksNear(origin,
                    radiusMeters: HomeNearbyDemand.radiusMeters),
                artworks.getArtworkById)
            .take(4)
            .map((row) => HomeEntry(row.work.title,
                () => openArtwork(context, row.work.id, source: 'home_near'),
                id: row.work.id,
                detail: nearbyScope.detailLabel(l, row.meters.round()),
                photo: HomePhoto(
                    ArtworkMediaResolver.resolveCover(artwork: row.work),
                    recordId: row.work.id,
                    artwork: true)))
            .toList();
    if (active && origin != null && !_location.loading) {
      _nearby.ensure(origin, artworks!.fetchArtworksByIds, settled);
    }
    final read = origin != null && _nearby.failed
        ? (near.isEmpty ? _NearRead.failed : _NearRead.partial)
        : near.isNotEmpty
            ? _NearRead.ok
            : _location.loading || _nearby.loading
                ? _NearRead.pending
                : origin == null
                    ? _NearRead.none
                    : _NearRead.ok;
    final error = _nearby.failed && origin != null ? _nearby.error : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onRead(read, error);
    });
    return HomeChapter(
        opens: widget.guest,
        l.homeBoardNear,
        widget.notice != null && near.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: KubusSpace.s21,
                children: [HomeNear(near), widget.notice!])
            : origin != null && (near.isNotEmpty || _nearby.failed)
                ? HomeNearbyResults(
                    items: near,
                    failed:
                        _nearby.failed && !(widget.quiet && near.isNotEmpty),
                    retry: () => setState(() => _nearby.retry(
                          origin,
                          artworks!.fetchArtworksByIds,
                          settled,
                        )),
                  )
                : origin == null
                    ? _location.loading
                        ? HomeMessage(l.homeNearLocating)
                        : HomeMessage(l.homeNearChooseArea,
                            action: HomeLink(
                                l.communityArtDiscoveryUseMyLocation,
                                () => unawaited(_useLocation(settled)),
                                ink: !KubusGrid.of(context).isDesktop))
                    : _location.loading || _nearby.loading
                        ? HomeMessage(l.homeNearLoading)
                        : HomeMessage(l.homeNearEmpty,
                            action: HomeLink(l.homeBoardOnMap, widget.onMap,
                                ink: !KubusGrid.of(context).isDesktop)),
        link: (widget.guest && origin == null) ||
                (origin != null && _nearby.failed) ||
                (origin != null &&
                    near.isEmpty &&
                    !_location.loading &&
                    !_nearby.loading &&
                    !_nearby.failed)
            ? null
            : HomeLink(l.homeBoardOnMap, widget.onMap, icon: KubusGlyph.map));
  }
}
