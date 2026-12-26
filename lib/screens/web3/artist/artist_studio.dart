import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/account_verification.dart';
import '../../../models/portfolio_entry.dart';
import '../../../models/promotion.dart';
import '../../../models/user_profile.dart';
import '../../../providers/config_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/analytics_filters_provider.dart';
import '../../../providers/collab_provider.dart';
import '../../../providers/portfolio_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/promotion_provider.dart';
import '../../../providers/stats_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../screens/desktop/desktop_settings_screen.dart';
import '../../../screens/desktop/desktop_shell.dart' show DesktopBreakpoints;
import '../../../screens/desktop/desktop_shell_scope.dart';
import '../../../screens/settings_screen.dart';
import '../../../screens/support_center_screen.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/avatar_widget.dart';
import '../../../widgets/common/kubus_cube.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/promotion/promotion_builder_sheet.dart';
import '../../../widgets/verification/artist_verification_panel.dart';
import '../../../widgets/common/kubus_pressable.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../events/exhibition_list_screen.dart';
import 'artist_analytics.dart';
import 'artist_portfolio_screen.dart';

const List<String> _studioMetrics = <String>[
  'artworks',
  'viewsReceived',
  'likesReceived',
  'arEnabledArtworks',
];

/// Why profile promotion is unavailable, or null. Promotion is a paid action
/// keyed to the wallet; the Studio itself does not need one.
@visibleForTesting
String? resolveArtistPromotionUnavailableReason({
  required bool isVerifiedArtist,
  required String walletAddress,
  required String walletRequiredReason,
  required String approvalRequiredReason,
}) {
  if (!isVerifiedArtist) return approvalRequiredReason;
  if (walletAddress.trim().isEmpty) return walletRequiredReason;
  return null;
}

class ArtistStudio extends StatefulWidget {
  final VoidCallback? onOpenArtworkCreator;
  final VoidCallback? onOpenCollectionCreator;
  final VoidCallback? onOpenExhibitionCreator;
  final ValueChanged<int>? onTabChanged;
  final bool showVerificationCard;
  final bool embedded;

  const ArtistStudio({
    super.key,
    this.onOpenArtworkCreator,
    this.onOpenCollectionCreator,
    this.onOpenExhibitionCreator,
    this.onTabChanged,
    this.showVerificationCard = true,
    this.embedded = false,
  });

  @override
  State<ArtistStudio> createState() => _ArtistStudioState();
}

class _ArtistStudioState extends State<ArtistStudio> {
  static const int _galleryIndex = 0;
  static const int _exhibitionsIndex = 1;
  static const int _analyticsIndex = 2;

  int _selectedIndex = 0;
  String _lastStatsAccount = '';
  String _promotionsLoadedFor = '';
  String _requestedPortfolioIdentity = '';
  String _syncedPortfolioIdentity = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With analytics off nothing is asked for; switching it on asks then.
    final countsAllowed =
        Provider.of<StatsProvider?>(context)?.analyticsEnabled ?? false;
    _scheduleStatsRead(
      countsAllowed
          ? context.watch<ProfileProvider>().currentUser?.accountId ?? ''
          : '',
    );
  }

  /// The account, or for a profile that names none its own row: the server
  /// lists a person's records by either.
  String? _accountKey(UserProfile? user) => user?.accountId ?? user?.id;

  String _resolveWalletAddress({bool listen = false}) {
    final profileProvider = listen
        ? context.watch<ProfileProvider>()
        : context.read<ProfileProvider>();
    final walletProvider =
        Provider.of<WalletProvider?>(context, listen: listen);
    final web3Provider = Provider.of<Web3Provider?>(context, listen: listen);
    return WalletUtils.coalesce(
      walletAddress: profileProvider.currentUser?.walletAddress,
      wallet: walletProvider?.currentWalletAddress ??
          web3Provider?.walletAddress ??
          '',
    );
  }

  void _scheduleStatsRead(String accountId) {
    if (accountId == _lastStatsAccount) return;
    _lastStatsAccount = accountId;
    if (accountId.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<StatsProvider?>(context, listen: false);
      if (provider == null || !provider.analyticsEnabled) return;
      unawaited(provider.ensureSnapshot(
        entityType: 'user',
        entityId: accountId,
        metrics: _studioMetrics,
        scope: 'private',
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final verification = context.watch<AccountVerificationProvider>();
    final profile = context.watch<ProfileProvider>();
    final wallet = _resolveWalletAddress(listen: true);
    final portfolio = Provider.of<PortfolioProvider?>(context);
    final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
    final approved = verification.isArtist;
    final portfolioIdentity =
        '${_accountKey(profile.currentUser) ?? ''}|${wallet.trim().toLowerCase()}';
    if (_requestedPortfolioIdentity != portfolioIdentity) {
      _requestedPortfolioIdentity = portfolioIdentity;
      _syncedPortfolioIdentity = '';
    }
    final identity = _identity(
      profile.currentUser,
      portfolio,
      l10n,
      isVerifiedArtist: approved,
      showPortfolioCount: _syncedPortfolioIdentity == portfolioIdentity,
    );

    _loadPromotions(_accountKey(profile.currentUser) ?? '');
    final promotions = AppConfig.web3Enabled
        ? Provider.of<PromotionProvider?>(context, listen: true)
        : null;
    final promotionsOpen = promotions?.isOpen ?? false;
    // While promotion is closed a person still sees what they asked for.
    final promotionRequestsOnly = promotions != null &&
        !promotionsOpen &&
        promotions.requestsLoaded &&
        promotions.myRequests.isNotEmpty;

    final cubes = <KubusCubeItem>[
      if (approved)
        KubusCubeItem.action(
          id: 'studio-new-work',
          label: l10n.artistStudioNewWorkLabel,
          glyph: KubusGlyph.add,
          onPressed: _openArtworkCreator,
        ),
      if (approved && AppConfig.web3Enabled)
        KubusCubeItem.action(
          id: 'studio-collection',
          label: l10n.commonCollection,
          glyph: KubusGlyph.add,
          onPressed: _openCollectionCreator,
        ),
      if (approved && exhibitionsEnabled)
        KubusCubeItem.action(
          id: 'studio-exhibition',
          label: l10n.commonExhibition,
          glyph: KubusGlyph.add,
          onPressed: _openExhibitionCreator,
        ),
    ];

    final slivers = <Widget>[
      if (widget.showVerificationCard && !approved)
        const SliverToBoxAdapter(child: ArtistVerificationPanel()),
      SliverToBoxAdapter(
        child: _sectionTabs(l10n, approved, portfolio),
      ),
      if (!approved)
        SliverToBoxAdapter(
          child: _buildLockedContent(
            reviewPending:
                verification.artistStatus == ArtistVerificationStatus.pending,
            unavailable: verification.isUnavailable,
          ),
        )
      else if (_selectedIndex == _galleryIndex && portfolio != null) ...[
        SliverToBoxAdapter(
          child: ArtistPortfolioScreen(
            key: ValueKey(
              'studio-portfolio:${_accountKey(profile.currentUser) ?? ''}:${wallet.toLowerCase()}',
            ),
            walletAddress: wallet,
            accountId: _accountKey(profile.currentUser),
            onAccountSynchronized: _onPortfolioAccountSynchronized,
            onCreateRequested: _openArtworkCreator,
          ),
        ),
        SliverToBoxAdapter(
          child: _statsRow(
            profile.currentUser?.accountId ?? '',
          ),
        ),
      ] else if (exhibitionsEnabled && _selectedIndex == _exhibitionsIndex)
        SliverFillRemaining(
          hasScrollBody: true,
          child: ExhibitionListScreen(
            embedded: true,
            canCreate: true,
            onCreateExhibition: _openExhibitionCreator,
          ),
        )
      else ...[
        if (_selectedIndex == _galleryIndex)
          const SliverToBoxAdapter(
            child: InlineLoading(height: 4, borderRadius: BorderRadius.zero),
          )
        else ...[
          SliverToBoxAdapter(child: _analyticsTimeframes(l10n)),
          SliverFillRemaining(
            hasScrollBody: true,
            child: const ArtistAnalytics(embedded: true),
          ),
        ],
      ],
    ];

    return KubusPage(
      title: l10n.artistStudioPageTitle,
      place: KubusPlace.studio,
      embedded: widget.embedded,
      onRefresh:
          approved && _selectedIndex == _galleryIndex && portfolio != null
              ? () {
                  _promotionsLoadedFor = '';
                  _loadPromotions(_accountKey(profile.currentUser) ?? '');
                  return portfolio.refresh(force: true);
                }
              : null,
      stair: cubes,
      actions: _actions(l10n, verification),
      side: [
        // Places are changed by a wallet signer; a store build has none.
        if (approved && AppConfig.markerWritesEnabled)
          HomeLink(
            l10n.manageMarkersTitle,
            _openManageMarkers,
            icon: KubusGlyph.map,
            start: true,
          ),
        // A fourth square would not fit over the word on a phone.
        if (approved && promotionsOpen)
          HomeLink(
            l10n.artistStudioPromoteAction,
            () => unawaited(_openProfilePromotionFlow()),
            key: const ValueKey<String>('studio-promote'),
            icon: KubusGlyph.announce,
            start: true,
          )
        else if (promotionRequestsOnly)
          HomeLink(
            l10n.verificationInstitutionRequestsTitle,
            () => unawaited(_openOwnPromotionRequests()),
            key: const ValueKey<String>('studio-promotion-requests'),
            icon: KubusGlyph.announce,
            start: true,
          ),
        if (identity != null) identity,
      ],
      slivers: slivers,
    );
  }

  Widget? _identity(
    UserProfile? artist,
    PortfolioProvider? portfolio,
    AppLocalizations l10n, {
    required bool isVerifiedArtist,
    required bool showPortfolioCount,
  }) {
    if (artist == null || artist.displayName.trim().isEmpty) return null;
    final status = portfolio?.statusFor(
      PortfolioStudioSection.authoredArtworks,
    );
    final count = showPortfolioCount &&
            status?.loaded == true &&
            status?.honoured == true &&
            status?.error == null
        ? status?.total
        : null;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AvatarWidget(
            wallet: artist.walletAddress,
            displayName: artist.displayName,
            avatarUrl: artist.avatar,
            radius: 27.5,
            cornerRadiusFactor: 0,
            fetchMissingAvatar: false,
            enableProfileNavigation: false,
            showStatusIndicator: false,
          ),
          const SizedBox(width: KubusSpace.s13),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusFamilyBrandText(artist.displayName, style: type.rowTitle),
                if (isVerifiedArtist)
                  Text(
                    count == null
                        ? l10n.desktopArtistStudioVerificationApprovedTitle
                        : '${l10n.desktopArtistStudioVerificationApprovedTitle} · '
                            '${l10n.artistStudioWorksCountLabel(count)}',
                    style: type.small.copyWith(color: colors.secondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTabs(
    AppLocalizations l10n,
    bool enabled,
    PortfolioProvider? portfolio,
  ) {
    final labels = <String>[
      l10n.artistStudioTabGallery,
      if (AppConfig.isFeatureEnabled('exhibitions'))
        l10n.artistStudioTabExhibitions,
      l10n.artistStudioTabAnalytics,
    ];
    final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
    final selectedChoice = _selectedIndex == _galleryIndex
        ? 0
        : exhibitionsEnabled && _selectedIndex == _exhibitionsIndex
            ? 1
            : labels.length - 1;

    Widget choices({required bool fillRow}) => HomeChoices(
          labels,
          selectedChoice,
          (choice) {
            if (!enabled) {
              ScaffoldMessenger.of(context).showKubusSnackBar(
                SnackBar(
                  content: Text(l10n.artistStudioUnlocksAfterDaoApprovalToast),
                ),
              );
              return;
            }
            _setSelectedIndex(
              choice == 0
                  ? _galleryIndex
                  : exhibitionsEnabled && choice == 1
                      ? _exhibitionsIndex
                      : _analyticsIndex,
            );
          },
          choiceKeyPrefix: 'studio-tab',
          fillRow: fillRow,
          gap: KubusSpace.s13,
        );

    final filters =
        enabled && portfolio != null && _selectedIndex == _galleryIndex
            ? _statusFilters(l10n, portfolio)
            : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: filters == null
          ? choices(fillRow: false)
          : SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: KubusSpace.s21,
                runSpacing: KubusSpace.s13,
                children: [choices(fillRow: false), filters],
              ),
            ),
    );
  }

  Widget _statusFilters(AppLocalizations l10n, PortfolioProvider portfolio) {
    final filters = <(String, String, PortfolioPublishState?)>[
      (l10n.artistGalleryFilterAll, 'all', null),
      (l10n.artistGalleryFilterDraft, 'draft', PortfolioPublishState.draft),
      (
        l10n.artistGalleryFilterActive,
        'active',
        PortfolioPublishState.published,
      ),
    ];
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Wrap(
      spacing: KubusSpace.s13,
      runSpacing: KubusSpace.s8,
      children: [
        for (var index = 0; index < filters.length; index++) ...[
          Builder(builder: (context) {
            final (label, key, state) = filters[index];
            final selected = portfolio.statusFilter == state;
            return KubusPressable(
              key: ValueKey('studio-filter-$key'),
              label: label,
              selected: selected,
              onPressed: () => portfolio.setStatusFilter(state),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.ground,
                  border: selected
                      ? KubusBorders.outline(colors.ink)
                      : KubusBorders.outline(
                          colors.offset,
                          width: KubusSizes.hairline,
                        ),
                ),
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
                    child: Center(
                      widthFactor: 1,
                      child: Text(label, style: type.control),
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _actions(
    AppLocalizations l10n,
    AccountVerificationProvider verification,
  ) {
    final invites = Provider.of<CollabProvider?>(context, listen: true);
    final links = <Widget>[
      HomeSquare(
        KubusGlyph.help,
        l10n.helpTitle,
        _openHelp,
        key: const ValueKey<String>('studio-help'),
      ),
      if (AppConfig.isFeatureEnabled('collabInvites'))
        HomeSquare(
          KubusGlyph.invite,
          l10n.desktopArtistStudioQuickActionInvitesTitle,
          _openInvites,
          key: const ValueKey<String>('studio-invites'),
          unread: invites?.pendingInviteCount ?? 0,
        ),
      HomeSquare(
        KubusGlyph.settings,
        l10n.settingsTitle,
        _openSettings,
        key: const ValueKey<String>('studio-settings'),
      ),
    ];
    return Row(mainAxisSize: MainAxisSize.min, children: links);
  }

  Widget _analyticsTimeframes(AppLocalizations l10n) {
    final filters = Provider.of<AnalyticsFiltersProvider?>(context);
    // With the numbers switched off there is no period to choose.
    final shown = context.watch<ConfigProvider?>()?.enableAnalytics ?? true;
    if (filters == null || !shown) return const SizedBox.shrink();
    final labels = <String, String>{
      '24h': l10n.analyticsTimeframeLabel24h,
      '7d': l10n.analyticsTimeframeLabel7d,
      '30d': l10n.analyticsTimeframeLabel30d,
      '90d': l10n.analyticsTimeframeLabel90d,
      '1y': l10n.analyticsTimeframeLabel1y,
    };
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Wrap(
        spacing: KubusSpace.s21,
        runSpacing: KubusSpace.s8,
        children: [
          for (final timeframe in AnalyticsFiltersProvider.allowedTimeframes)
            Semantics(
              button: true,
              selected: filters.artistTimeframe == timeframe,
              child: InkWell(
                key: ValueKey('studio-timeframe-$timeframe'),
                onTap: () => filters.setArtistTimeframe(timeframe),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: Text(
                      labels[timeframe] ?? timeframe,
                      style: type.link.copyWith(
                        color: colors.active,
                        fontWeight: filters.artistTimeframe == timeframe
                            ? FontWeight.w800
                            : FontWeight.w500,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statsRow(String accountId) {
    if (accountId.isEmpty) return const SizedBox.shrink();
    final stats = Provider.of<StatsProvider?>(context, listen: true);
    if (stats == null || !stats.analyticsEnabled) {
      return const SizedBox.shrink();
    }
    final snapshot = stats.getSnapshot(
      entityType: 'user',
      entityId: accountId,
      metrics: _studioMetrics,
      scope: 'private',
    );
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    // A number nobody counted is left out; it is not a zero.
    final metrics = <(String, String)>[
      for (final (label, metric) in <(String, String)>[
        (l10n.desktopArtistStudioStatArtworks, 'artworks'),
        (l10n.desktopArtistStudioStatViews, 'viewsReceived'),
        (l10n.desktopArtistStudioStatLikes, 'likesReceived'),
      ])
        if (snapshot?.countFor(metric) case final int value) (label, '$value'),
      if (snapshot?.countFor('arEnabledArtworks') case final int value)
        (l10n.artistStudioArStatLabel, '$value'),
    ];
    if (metrics.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.artistStudioTabAnalytics, style: type.subheading),
          const SizedBox(height: KubusSpace.s13),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 800 ? 4 : 2;
              final gap = KubusSpace.s21;
              final itemWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (label, value) in metrics)
                    SizedBox(
                      width: itemWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            value,
                            style: type.numeral.copyWith(color: colors.ink),
                          ),
                          Text(
                            label,
                            style: type.small.copyWith(color: colors.secondary),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _setSelectedIndex(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
    widget.onTabChanged?.call(index);
  }

  void _openArtworkCreator() {
    if (!context.read<AccountVerificationProvider>().isArtist) return;
    final callback = widget.onOpenArtworkCreator;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(CreatorShellNavigation.openArtworkCreatorWorkspace(context));
  }

  Future<void> _openCollectionCreator() async {
    if (!context.read<AccountVerificationProvider>().isArtist ||
        !AppConfig.web3Enabled) {
      return;
    }
    final callback = widget.onOpenCollectionCreator;
    if (callback != null) {
      callback();
      return;
    }
    String? createdId;
    await CreatorShellNavigation.openCollectionCreatorWorkspace(
      context,
      onCreated: (id) => createdId = id,
    );
    if (!mounted) return;
    final collectionId = createdId;
    if (collectionId == null || collectionId.isEmpty) return;
    await CreatorShellNavigation.openCollectionDetailWorkspace(
      context,
      collectionId: collectionId,
    );
  }

  void _openExhibitionCreator() {
    if (!context.read<AccountVerificationProvider>().isArtist ||
        !AppConfig.isFeatureEnabled('exhibitions')) {
      return;
    }
    final callback = widget.onOpenExhibitionCreator;
    if (callback != null) {
      callback();
      return;
    }
    unawaited(CreatorShellNavigation.openExhibitionCreatorWorkspace(context));
  }

  void _openManageMarkers() {
    if (!context.read<AccountVerificationProvider>().isArtist) {
      return;
    }
    unawaited(CreatorShellNavigation.openManageMarkersWorkspace(context));
  }

  void _onPortfolioAccountSynchronized(String identity) {
    if (!mounted || identity != _requestedPortfolioIdentity) return;
    if (_syncedPortfolioIdentity == identity) return;
    setState(() => _syncedPortfolioIdentity = identity);
  }

  void _openInvites() {
    final title = AppLocalizations.of(context)!
        .desktopArtistStudioQuickActionInvitesTitle;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushSubScreen(
        title: title,
        child: const InvitesInboxScreen(),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const InvitesInboxScreen()),
    );
  }

  void _openHelp() {
    final l10n = AppLocalizations.of(context)!;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushSubScreen(
        title: l10n.helpTitle,
        child: const SupportCenterScreen(),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SupportCenterScreen()),
    );
  }

  void _openSettings() {
    final l10n = AppLocalizations.of(context)!;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushSubScreen(
        title: l10n.settingsTitle,
        child: const DesktopSettingsScreen(embeddedInShell: true),
      );
      return;
    }
    final desktop = DesktopBreakpoints.isDesktop(context);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            desktop ? const DesktopSettingsScreen() : const SettingsScreen(),
      ),
    );
  }

  String? _artistPromotionUnavailableReason() {
    final l10n = AppLocalizations.of(context)!;
    return resolveArtistPromotionUnavailableReason(
      isVerifiedArtist: context.read<AccountVerificationProvider>().isArtist,
      walletAddress: _resolveWalletAddress(),
      walletRequiredReason: l10n.artistPromotionRequiresWalletReason,
      approvalRequiredReason: l10n.artistPromotionRequiresApprovalReason,
    );
  }

  @visibleForTesting
  Future<void> debugOpenProfilePromotionFlow() => _openProfilePromotionFlow();

  /// Whether promotion is open, and this account's own requests: read once per
  /// account, after the frame that noticed it.
  void _loadPromotions(String account) {
    if (!AppConfig.web3Enabled ||
        account.isEmpty ||
        _promotionsLoadedFor == account) {
      return;
    }
    _promotionsLoadedFor = account;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final promotions = Provider.of<PromotionProvider?>(
        context,
        listen: false,
      );
      if (promotions == null) return;
      unawaited(promotions.loadConfig(force: true).catchError((_) {}));
      unawaited(promotions.loadMyRequests(force: true).catchError((_) {}));
    });
  }

  Future<void> _openProfilePromotionFlow() async {
    if (!AppConfig.web3Enabled ||
        context.read<PromotionProvider?>()?.isOpen != true) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final reason = _artistPromotionUnavailableReason();
    if (reason != null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(reason)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }
    final profile = context.read<ProfileProvider>().currentUser;
    final wallet = _resolveWalletAddress();
    final entityId = WalletUtils.coalesce(
      walletAddress: profile?.walletAddress,
      wallet: wallet,
    ).trim();
    if (entityId.isEmpty) return;
    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.profile,
      entityId: entityId,
      entityLabel: profile?.displayName ?? l10n.desktopArtistStudioMyProfile,
    );
  }

  Future<void> _openOwnPromotionRequests() async {
    final promotions = Provider.of<PromotionProvider?>(context, listen: false);
    if (promotions == null || promotions.myRequests.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final profile = context.read<ProfileProvider>().currentUser;
    final entityId = _accountKey(profile) ?? '';
    if (entityId.isEmpty) return;
    await showPromotionBuilderSheet(
      context: context,
      entityType: PromotionEntityType.profile,
      entityId: entityId,
      entityLabel: profile?.displayName ?? l10n.desktopArtistStudioMyProfile,
      requestsOnly: true,
      loadRequests: false,
    );
  }

  Widget _buildLockedContent({
    required bool reviewPending,
    required bool unavailable,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: KubusSpace.s21),
      child: EmptyStateCard(
        icon: Icons.lock_outline,
        title: l10n.artistStudioLockedTitle,
        description: unavailable
            ? l10n.verificationUnavailable
            : l10n.artistStudioLockedDescription,
        showAction: !widget.showVerificationCard && !reviewPending,
        actionLabel: unavailable
            ? l10n.verificationCtaRetry
            : l10n.verificationArtistCtaApply,
        onAction: unavailable
            ? () => context.read<AccountVerificationProvider>().refresh()
            : () => showArtistApplicationSheet(context),
      ),
    );
  }
}
