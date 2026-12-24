import 'dart:async';
import 'package:latlong2/latlong.dart';
import '../widgets/home/home_labs.dart';
import '../providers/artwork_provider.dart';
import '../providers/walking_navigation_provider.dart';
import '../features/map/session/kubus_map_session_memory.dart';
import '../utils/artwork_media_resolver.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../services/profile_package_mutation_tracker.dart';
import 'home_metrics.dart';
import '../widgets/home/home_panels.dart';
import 'web3/dao/governance_hub.dart';
import 'web3/artist/artist_studio.dart';
import 'web3/institution/institution_hub.dart';
import 'web3/marketplace/marketplace.dart';
import '../models/event.dart';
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
      required this.onSearch});
  final Widget Function(Widget activity) panels;
  final ValueChanged<HomeActivityCardAction> onMetric;
  final VoidCallback onActivity, onNotifications;
  final VoidCallback onRefresh;
  final Future<void> Function(HomeRailItem) onRail;
  final ValueChanged<KubusSearchResult> onSearch;
}

@immutable
class HomeNearbyScope {
  const HomeNearbyScope({required this.origin, required this.isMapArea});
  final LatLng? origin;
  final bool isMapArea;

  String detailLabel(AppLocalizations l10n, int distanceMeters) =>
      isMapArea ? l10n.mapNearArea : l10n.homeBoardDistance(distanceMeters);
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
  bool searching = false;
  int _nearRefresh = 0;

  @override
  void initState() {
    super.initState();
    ProfilePackageMutationTracker.followingRevision.addListener(_refreshFollow);
  }

  @override
  void dispose() {
    ProfilePackageMutationTracker.followingRevision
        .removeListener(_refreshFollow);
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

  void _refresh() {
    _nearRefresh++;
    _refreshStories();
    _loadStats(force: true);
    context
        .read<PromotionProvider>()
        .loadHomeRails(locale: _locale!, force: true);
    context.read<RecentActivityProvider>().refresh(force: true);
    widget.desktop?.onRefresh();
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
    final web = AppConfig.web3Enabled ? context.watch<Web3Provider?>() : null;
    final wallet = profile.isSignedIn &&
            user?.walletAddress.trim() == web?.walletAddress.trim()
        ? web?.walletAddress.trim() ?? ''
        : '';
    final desktop = widget.desktop;
    final stories = _stories!;
    final role = [
      if (user?.isArtist == true) l.homeBoardStudio,
      if (user?.isInstitution == true) l.commonInstitution
    ].join(', ');
    final header = HomeHeader(
        name: user == null
            ? l.homeGuestHeaderTitle
            : resolveHomeHeaderDisplayName(
                user: user, fallbackLabel: l.homeDefaultDisplayName),
        greeting: user == null ? '' : _getGreeting(l),
        role: role.isEmpty ? null : role,
        photo: user == null
            ? const HomePhoto(null)
            : HomeIdentityPortrait(
                subjectId: user.accountId ?? user.id,
                displayName: user.displayName,
                avatarUrl: user.avatar,
                isArtist: user.isArtist,
                isInstitution: user.isInstitution,
              ),
        unread: context.watch<NotificationProvider>().unreadCount,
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
            fallbackLabel: l.desktopHomeCreatorFallbackName);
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
    final recent =
        context.watch<NavigationProvider>().getQuickActionScreens(maxItems: 12);
    final keys = recent.isEmpty
        ? resolveSuggestedQuickActionKeys(profile.userPersona, user)
        : recent.map((e) => e.key);
    final shortcuts = <HomeSection>[];
    for (final key in keys.toSet().where(HomeQuickActionRegistry.contains)) {
      if (key == 'events' && _programmeHasNoEvents) continue;
      final label = HomeQuickActionRegistry.of(key).labelKey.resolve(l);
      shortcuts.add((
        id: key,
        label: label,
        child:
            HomeRow(HomeEntry(label, () => _action(key), id: key), arrow: true)
      ));
    }
    final unlocked = !AppConfig.allowsDestination('wallet') ||
        (wallet.isNotEmpty && web?.hasWalletIdentity == true);
    void requireWallet() => _showWalletOnboarding(context);
    final stair = homeStair(l,
        studio: user?.isArtist == true
            ? (unlocked ? () => _push(const ArtistStudio()) : requireWallet)
            : null,
        institution: user?.isInstitution == true
            ? (unlocked ? () => _push(const InstitutionHub()) : requireWallet)
            : null,
        node: AppConfig.isFeatureEnabled('availabilityNodes')
            ? () => _push(const KubusNodeScreen())
            : null);
    final activity = HomeActivity(
        more: desktop?.onActivity ?? () => _push(const ActivityScreen()));
    final metrics = HomeMetrics(
        key: ValueKey<String>('home-metrics:${user?.accountId ?? ''}:$wallet'),
        retry: () => _loadStats(force: true),
        desktopAction: desktop?.onMetric);
    final walletLine = AppConfig.allowsDestination('wallet') &&
            web != null &&
            web.hasWalletIdentity &&
            wallet.isNotEmpty
        ? HomeWallet(web.formatAddress(wallet, startChars: 4),
            web.currentNetwork.toUpperCase(), () => _copyWalletAddress(wallet))
        : null;
    final labs = HomeLabs(
        connected: wallet.isNotEmpty && web?.hasWalletIdentity == true,
        onDao: () => _push(const GovernanceHub()),
        onMarketplace: () => _push(const Marketplace()),
        onLocked: requireWallet);
    final sections = <HomeSection>[];
    void section(String id, String label, Widget child) =>
        sections.add((id: id, label: label, child: child));
    void gallery(PromotionEntityType kind, String title) {
      final list = groups[kind];
      if (list != null) {
        section(kind.name, title, HomeReading(HomeGallery(title, list)));
      }
    }

    section(
        'programme',
        l.homeRailEventsTitle,
        HomeProgrammeChapter(
          stories,
          stair,
          _retryProgrammeEvents,
          _event,
          more: () => _action('map'),
          headingFocusNode: _programmeHeadingFocusNode,
        ));
    section(
        'near',
        l.homeBoardNear,
        _HomeNearChapter(
          key: ValueKey((_identity, _nearRefresh)),
          onMap: () => _action('map'),
        ));
    section(
        'follow',
        l.homeBoardFollow,
        HomeFollow(
          stories,
          () => _action('community'),
          () => _retryStoryPart(stories.retryPeople),
        ));
    if (desktop != null) {
      section(
          'panels', l.homeBoardTrending, HomeReading(desktop.panels(activity)));
    }
    section(
        'you',
        l.commonYou,
        HomeChapter(
            l.commonYou,
            HomeTabs(
                stats: desktop != null
                    ? metrics
                    : PhoneHomeSummary(
                        wallet: walletLine,
                        activity: activity,
                        metrics: metrics),
                feed: HomeFeed(
                  stories,
                  () => _action('community'),
                  () => _retryStoryPart(stories.retryPosts),
                ),
                community: () => _action('community')),
            falls: true,
            centered: true));
    if (groups.isEmpty) {
      section(
          'status',
          l.homeRailArtworksTitle,
          HomeReading(HomeMessage(
              rails.featuredLoading
                  ? l.commonLoading
                  : rails.error != null
                      ? l.homeRailsUnavailableDescription
                      : l.homeRailsWarmingDescription,
              retry: rails.error == null
                  ? null
                  : () => rails.loadHomeRails(locale: _locale!, force: true))));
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
        (PromotionEntityType.event, l.homeRailEventsTitle),
        (PromotionEntityType.artwork, l.homeRailArtworksTitle),
      ]) {
        final items = groups[kind];
        if (items != null && items.isNotEmpty) {
          section(kind.name, title, HomeGallery(title, items, compact: true));
        }
      }
    }

    if (desktop != null && walletLine != null) {
      section('wallet', l.navigationScreenWallet, HomeReading(walletLine));
    }
    if (desktop != null &&
        (AppConfig.isFeatureEnabled('availabilityNodes') ||
            AppConfig.allowsDestination('web3'))) {
      section(
          'labs',
          l.homeBoardLabs,
          HomeReading(HomeInfrastructure(
              node: AppConfig.isFeatureEnabled('availabilityNodes')
                  ? () => _push(const KubusNodeScreen())
                  : null,
              editions: AppConfig.allowsDestination('marketplace')
                  ? () => _action('marketplace')
                  : null,
              governance: AppConfig.allowsDestination('dao_hub')
                  ? () => _action('dao_hub')
                  : null)));
    } else if (AppConfig.allowsDestination('web3')) {
      section('labs', l.homeBoardLabs, HomeReading(labs));
    }
    if (desktop == null) {
      gallery(PromotionEntityType.event, l.homeRailEventsTitle);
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
    return Scaffold(
        backgroundColor: KubusFamilyColors.of(context).ground,
        body: Padding(
            padding: EdgeInsets.only(
                left: KubusGrid.of(context).isDesktop
                    ? homeNoSpacing
                    : KubusIslandScope.maybeOf(context)?.uprightInset ??
                        homeNoSpacing),
            child: Stack(children: [
              Positioned.fill(
                  child: HomeFlow(
                      key: ValueKey(_identity),
                      desktopRailInset: desktop == null
                          ? null
                          : KubusGrid.of(context).isDesktop
                              ? KubusIslandScope.maybeOf(context)
                                      ?.uprightInset ??
                                  KubusIslandMetrics.uprightInset(
                                      MediaQuery.sizeOf(context).width)
                              : homeNoSpacing,
                      refresh: _refresh,
                      header: header,
                      sections: sections,
                      shortcuts: shortcuts,
                      sectionFocusController: _sectionFocusController,
                      programmeHeadingFocusNode: _programmeHeadingFocusNode,
                      slot: 'quick',
                      shortcutsTitle: actionTitle,
                      owner: user?.accountId ?? 'guest')),
              if (searching)
                Positioned.fill(
                    child: HomeSearch(
                        close: () => setState(() => searching = false),
                        select: _handleHomeSearchResultTap))
            ])));
  }

  Future<void> _copyWalletAddress(String walletAddress) async {
    if (walletAddress.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: walletAddress.trim()));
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
  const _HomeNearChapter({super.key, required this.onMap});
  final VoidCallback onMap;

  @override
  State<_HomeNearChapter> createState() => _HomeNearChapterState();
}

class _HomeNearChapterState extends State<_HomeNearChapter> {
  final _nearby = HomeNearbyDemand();
  final _location = HomeNearbyLocation();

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
                    unavailableLabel: l.communityMediaImageUnavailable)))
            .toList();
    if (active && origin != null && !_location.loading) {
      _nearby.ensure(origin, artworks!.fetchArtworksByIds, settled);
    }
    return HomeChapter(
        l.homeBoardNear,
        near.isNotEmpty
            ? HomeNear(near)
            : _nearby.failed && origin != null
                ? HomeMessage(l.homeNearFailed,
                    retry: () => setState(_nearby.clear))
                : origin == null
                    ? _location.loading
                        ? HomeMessage(l.homeNearLocating)
                        : HomeMessage(l.homeNearChooseArea,
                            action: HomeLink(
                                l.communityArtDiscoveryUseMyLocation,
                                () => setState(() {
                                      unawaited(_location.resolve(settled,
                                          prompt: true));
                                    }),
                                ink: true))
                    : _location.loading || _nearby.loading
                        ? HomeMessage(l.homeNearLoading)
                        : HomeMessage(l.homeNearEmpty,
                            action: HomeLink(l.homeBoardOnMap, widget.onMap,
                                ink: true)),
        link: origin != null &&
                near.isEmpty &&
                !_location.loading &&
                !_nearby.loading &&
                !_nearby.failed
            ? null
            : HomeLink(l.homeBoardOnMap, widget.onMap, icon: KubusGlyph.map));
  }
}
