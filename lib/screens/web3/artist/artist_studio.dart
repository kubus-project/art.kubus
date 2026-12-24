import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/dashboard/kubus_dashboard_chrome.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import '../../onboarding/web3/web3_onboarding.dart';
import '../../onboarding/web3/onboarding_data.dart';
import 'artist_portfolio_screen.dart';
import 'artist_analytics.dart';
import 'artist_studio_create_screen.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../providers/collab_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../models/account_verification.dart';
import '../../../models/promotion.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/wallet_utils.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../collab/invites_inbox_screen.dart';
import '../../events/exhibition_list_screen.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import '../../../widgets/promotion/promotion_builder_sheet.dart';
import '../../../widgets/topbar_icon.dart';
import '../../../widgets/common/kubus_account_watch.dart';

@visibleForTesting
List<int> artistStudioTabPageIndexes({
  required bool phoneComposition,
  required bool exhibitionsEnabled,
}) =>
    <int>[
      0,
      if (exhibitionsEnabled) 2,
      exhibitionsEnabled ? 3 : 2,
    ];

/// Why profile promotion is unavailable, or null. Promotion is a paid action
/// keyed to the wallet, so a wallet is required for THAT action only; the
/// Studio itself never needs one. Eligibility is the server-confirmed artist
/// standing of the account, never a persona or a wallet-keyed review.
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
  final bool desktopGalleryComposition;

  const ArtistStudio({
    super.key,
    this.onOpenArtworkCreator,
    this.onOpenCollectionCreator,
    this.onOpenExhibitionCreator,
    this.onTabChanged,
    this.showVerificationCard = true,
    this.embedded = false,
    this.desktopGalleryComposition = false,
  });

  @override
  State<ArtistStudio> createState() => _ArtistStudioState();
}

class _ArtistStudioState extends State<ArtistStudio> {
  int _selectedIndex = 0;
  final ScrollController _studioScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _checkOnboarding();
  }

  Future<void> _checkOnboarding() async {
    if (!AppConfig.web3Enabled) return;
    if (await isOnboardingNeeded(ArtistStudioOnboardingData.featureKey)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showOnboarding();
      });
    }
  }

  @override
  void dispose() {
    _studioScrollController.dispose();
    super.dispose();
  }

  void _showOnboarding() {
    if (!AppConfig.web3Enabled) return;
    final l10n = AppLocalizations.of(context)!;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Web3OnboardingScreen(
          featureKey: ArtistStudioOnboardingData.featureKey,
          featureTitle: ArtistStudioOnboardingData.featureTitle(l10n),
          pages: ArtistStudioOnboardingData.pages(l10n),
          onComplete: () {},
        ),
      ),
    );
  }

  String _resolveWalletAddress({bool listen = false}) {
    final profileProvider = listen
        ? context.watch<ProfileProvider>()
        : context.read<ProfileProvider>();
    final walletProvider = Provider.of<WalletProvider?>(
      context,
      listen: listen,
    );
    final web3Provider = Provider.of<Web3Provider?>(context, listen: listen);
    return WalletUtils.coalesce(
      walletAddress: profileProvider.currentUser?.walletAddress,
      wallet: walletProvider?.currentWalletAddress ??
          web3Provider?.walletAddress ??
          '',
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The server's answer for THIS account decides access: no wallet, persona
    // or cached flag is consulted, and an institution membership never blocks it.
    final verification = context.watch<AccountVerificationProvider>();
    final isApprovedArtist = verification.isArtist;
    final canSelfServeArtistPromotion =
        AppConfig.web3Enabled && isApprovedArtist;

    // Build pages list - Exhibitions tab is optional based on feature flag
    final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
    final walletAddress = _resolveWalletAddress(listen: true);
    final phoneComposition =
        (MediaQuery.maybeOf(context)?.size.width ?? double.infinity) < 760;
    final header = Column(
      children: [
        if (!widget.desktopGalleryComposition)
          _buildStudioHeader(
            canSelfServeArtistPromotion: canSelfServeArtistPromotion,
            phoneComposition: phoneComposition,
          ),
        if (widget.showVerificationCard && !isApprovedArtist)
          const ArtistVerificationPanel(),
        _buildNavigationTabs(isApprovedArtist,
            phoneComposition: phoneComposition),
      ],
    );
    final pages = <Widget>[
      ArtistPortfolioScreen(
        walletAddress: walletAddress,
        onCreateRequested: _openCreateFromGallery,
        phoneStudioComposition: phoneComposition,
        desktopGalleryComposition: widget.desktopGalleryComposition,
        showNewWorkTile: true,
        exhibitionsEnabled: exhibitionsEnabled,
      ),
      ArtistStudioCreateScreen(
        exhibitionsEnabled: exhibitionsEnabled,
        onArtworkCreated: () => _setSelectedIndex(0),
        onCollectionCreated: () => _setSelectedIndex(0),
        onOpenArtworkCreator: widget.onOpenArtworkCreator,
        onOpenCollectionCreator:
            AppConfig.web3Enabled ? widget.onOpenCollectionCreator : null,
        onOpenExhibitionCreator: widget.onOpenExhibitionCreator,
      ),
      if (exhibitionsEnabled)
        ExhibitionListScreen(embedded: true, leadingHeader: header),
      const ArtistAnalytics(),
    ];
    final page = isApprovedArtist
        ? pages[_selectedIndex]
        : _buildLockedContent(
            reviewPending:
                verification.artistStatus == ArtistVerificationStatus.pending,
            unavailable: verification.isUnavailable,
          );

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              // No title: the dashboard header below is the page title
              // (and carries any Lab marker). The bar holds actions only.
              actions: [
                if (AppConfig.web3Enabled)
                  TopBarIcon(
                    tooltip: l10n.artistCreatorHelpTitle,
                    icon: Icon(
                      Icons.help_outline,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: _showOnboarding,
                  ),
                if (AppConfig.isFeatureEnabled('collabInvites'))
                  Consumer<CollabProvider>(
                    builder: (context, collabProvider, _) {
                      final pendingCount = collabProvider.pendingInviteCount;
                      return TopBarIcon(
                        tooltip:
                            l10n.desktopArtistStudioQuickActionInvitesTitle,
                        badgeCount: pendingCount,
                        badgeColor: Theme.of(context).colorScheme.error,
                        icon: Icon(
                          Icons.inbox_outlined,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const InvitesInboxScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                if (canSelfServeArtistPromotion)
                  TopBarIcon(
                    icon: Icon(
                      Icons.campaign_outlined,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    tooltip: l10n.artistStudioPromoteTooltip,
                    onPressed: _openProfilePromotionFlow,
                  ),
                TopBarIcon(
                  icon: Icon(
                    Icons.settings,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  tooltip:
                      MaterialLocalizations.of(context).openAppDrawerTooltip,
                  onPressed: _showSettings,
                ),
              ],
            ),
      body: page is ExhibitionListScreen
          ? page
          : NestedScrollView(
              controller: _studioScrollController,
              headerSliverBuilder: (_, __) =>
                  [SliverToBoxAdapter(child: header)],
              body: page,
            ),
    );
  }

  Widget _buildStudioHeader({
    required bool canSelfServeArtistPromotion,
    required bool phoneComposition,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final artist = context.watch<ProfileProvider>().currentUser;
    final stop = Theme.of(context).brightness == Brightness.dark
        ? KubusProductPalette.appMemberDark
        : KubusProductPalette.appMemberLight;
    final width = MediaQuery.sizeOf(context).width;
    final sideInset = phoneComposition ? 21.0 : 34.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        sideInset,
        phoneComposition ? 8 : 3,
        sideInset,
        phoneComposition ? 10 : 34,
      ),
      child: SizedBox(
        height: phoneComposition ? 174 : 247,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: KubusSquareTitle(
                title: 'Studio',
                stopColor: stop,
                fontSize: phoneComposition ? 64 : 96,
                maxWidth: phoneComposition
                    ? (width < 342 ? width - 42 : 300)
                    : (width * .38).clamp(300, 520),
                fallbackStyle: KubusTextStyles.sectionTitle.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (artist != null && artist.displayName.trim().isNotEmpty)
              Positioned(
                right: 0,
                top: phoneComposition ? null : 161,
                bottom: phoneComposition ? 0 : null,
                width: phoneComposition
                    ? (width < 246 ? width - 42 : 204)
                    : (width * .22).clamp(204, 320),
                height: 55,
                child: Semantics(
                  label: artist.displayName,
                  child: Row(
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
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          artist.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: KubusTextStyles.detailCardTitle.copyWith(
                            color: scheme.onSurface,
                            fontSize: 21,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (widget.embedded && canSelfServeArtistPromotion)
              Positioned(
                top: 0,
                right: 0,
                child: TopBarIcon(
                  icon: Icon(Icons.campaign_outlined, color: scheme.onSurface),
                  tooltip: l10n.artistStudioPromoteTooltip,
                  onPressed: _openProfilePromotionFlow,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationTabs(
    bool isApprovedArtist, {
    required bool phoneComposition,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final exhibitionsEnabled = AppConfig.isFeatureEnabled('exhibitions');
    final pageIndexes = artistStudioTabPageIndexes(
      phoneComposition: phoneComposition,
      exhibitionsEnabled: exhibitionsEnabled,
    );
    final tabs = <KubusDashboardTab>[
      KubusDashboardTab(
        label: l10n.artistStudioTabGallery,
        icon: Icons.collections_outlined,
      ),
      if (exhibitionsEnabled)
        KubusDashboardTab(
          label: l10n.artistStudioTabExhibitions,
          icon: AppColorUtils.exhibitionIcon,
        ),
      KubusDashboardTab(
        label: l10n.artistStudioTabAnalytics,
        icon: Icons.analytics_outlined,
      ),
    ];
    final selectedTabIndex = pageIndexes.indexOf(_selectedIndex);
    if (_selectedIndex == 1) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: phoneComposition ? 21 : 0),
        child: SizedBox(
          width: double.infinity,
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('studio-create-return'),
              onPressed: () => _setSelectedIndex(0),
              icon: const Icon(Icons.arrow_back),
              label: Text(l10n.artistStudioTabGallery),
            ),
          ),
        ),
      );
    }
    if (phoneComposition) {
      final roles = KubusColorRoles.of(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 21),
        child: SizedBox(
          width: double.infinity,
          height: 44,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < tabs.length; index++) ...[
                  if (index > 0) const SizedBox(width: 21),
                  Semantics(
                    button: true,
                    selected: selectedTabIndex == index,
                    enabled: isApprovedArtist,
                    label: tabs[index].label,
                    child: InkWell(
                      onTap: isApprovedArtist
                          ? () => _setSelectedIndex(pageIndexes[index])
                          : () =>
                              ScaffoldMessenger.of(context).showKubusSnackBar(
                                SnackBar(
                                  content: Text(
                                    l10n.artistStudioUnlocksAfterDaoApprovalToast,
                                  ),
                                ),
                              ),
                      child: Container(
                        height: 44,
                        padding: EdgeInsets.symmetric(
                          horizontal: selectedTabIndex == index ? 13 : 0,
                        ),
                        alignment: Alignment.center,
                        color: selectedTabIndex == index
                            ? roles.foreground
                            : Colors.transparent,
                        child: Text(
                          tabs[index].label,
                          style: TextStyle(
                            fontFamily: 'Sofia Sans',
                            fontSize: 17,
                            fontWeight: selectedTabIndex == index
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: selectedTabIndex == index
                                ? roles.ground
                                : roles.foregroundMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return KubusDashboardTabs(
      selectedIndex: selectedTabIndex,
      enabled: isApprovedArtist,
      onSelected: (index) => _setSelectedIndex(pageIndexes[index]),
      onLockedTap: () => ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.artistStudioUnlocksAfterDaoApprovalToast)),
      ),
      tabs: tabs,
    );
  }

  void _setSelectedIndex(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
    widget.onTabChanged?.call(index);
  }

  void _openCreateFromGallery() {
    if (_studioScrollController.hasClients) {
      _studioScrollController.jumpTo(0);
    }
    _setSelectedIndex(1);
  }

  Widget _buildLockedContent({
    required bool reviewPending,
    required bool unavailable,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return _buildStateSlot(
      EmptyStateCard(
        icon: Icons.lock_outline,
        title: l10n.artistStudioLockedTitle,
        description: unavailable
            ? l10n.verificationUnavailable
            : l10n.artistStudioLockedDescription,
        // The verification panel above owns the application CTA (and knows
        // when it is pending or rejected); this surface only explains the
        // lock. Without that panel (the desktop shell) it carries the action,
        // except while an application is already pending.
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

  /// Centers a flat state card and lets it scroll when the slot is short,
  /// so long copy or large text never overflows.
  Widget _buildStateSlot(Widget card) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KubusSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: card,
        ),
      ),
    );
  }

  void _showSettings() {
    final l10n = AppLocalizations.of(context)!;
    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return BackdropGlassSheet(
          padding: const EdgeInsets.all(KubusSpacing.lg),
          showHandle: false,
          backgroundColor:
              scheme.surfaceContainerHighest.withValues(alpha: 0.18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KubusSheetHeader(
                title: l10n.artistStudioSettingsTitle,
                showHandle: false,
              ),
              // Add settings options here
            ],
          ),
        );
      },
    );
  }

  @visibleForTesting
  Future<void> debugOpenProfilePromotionFlow() => _openProfilePromotionFlow();

  Future<void> _openProfilePromotionFlow() async {
    if (!AppConfig.web3Enabled) return;
    final l10n = AppLocalizations.of(context)!;
    final unavailableReason = _artistPromotionUnavailableReason();
    if (unavailableReason != null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(unavailableReason)),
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
}
