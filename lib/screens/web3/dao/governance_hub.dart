import 'package:flutter/material.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/common/kubus_meter_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import '../../onboarding/web3/web3_onboarding.dart';
import '../../onboarding/web3/onboarding_data.dart';
import '../../../providers/dao_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../utils/wallet_presentation_state.dart';
import '../../../providers/profile_provider.dart';
import '../../../widgets/empty_state_card.dart';
import '../../../models/dao.dart';
import '../../../utils/wallet_utils.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../utils/dao_action_state.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_labs_feature.dart';
import '../../../utils/design_tokens.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/common/kubus_labs_adornment.dart';
import 'package:art_kubus/widgets/common/kubus_stat_card.dart';
import '../../../widgets/common/kubus_action_tile.dart';
import '../../../widgets/topbar_icon.dart';
import '../../../features/web3/web3_capabilities.dart';
import '../../../widgets/dashboard/kubus_dashboard_chrome.dart';
import '../../../widgets/states/kubus_product_states.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/dao/dao_metric_strip.dart';
import '../../../widgets/dao/dao_proposal_status.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/common/kubus_account_watch.dart';

class GovernanceHub extends StatelessWidget {
  final ValueNotifier<int>? selectedIndexNotifier;
  final bool embedded;

  const GovernanceHub({
    super.key,
    this.selectedIndexNotifier,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    return GovernanceWorkspace(
      selectedIndexNotifier: selectedIndexNotifier,
      embedded: embedded,
    );
  }
}

class GovernanceWorkspace extends StatefulWidget {
  const GovernanceWorkspace({
    super.key,
    this.selectedIndexNotifier,
    this.embedded = false,
    this.desktopLayout = false,
  });

  final ValueNotifier<int>? selectedIndexNotifier;
  final bool embedded;
  final bool desktopLayout;

  @override
  State<GovernanceWorkspace> createState() => _GovernanceWorkspaceState();
}

class _GovernanceWorkspaceState extends State<GovernanceWorkspace>
    with TickerProviderStateMixin {
  static const String _categoryPlatformUpdate = 'platform_update';
  static const String _categoryNewFeature = 'new_feature';
  static const String _categoryPolicyChange = 'policy_change';
  static const String _categoryTreasuryAllocation = 'treasury_allocation';
  static const String _categoryCommunityInitiative = 'community_initiative';
  static const String _categoryTechnicalImprovement = 'technical_improvement';
  static const List<String> _proposalCategories = [
    _categoryPlatformUpdate,
    _categoryNewFeature,
    _categoryPolicyChange,
    _categoryTreasuryAllocation,
    _categoryCommunityInitiative,
    _categoryTechnicalImprovement,
  ];

  int _selectedIndex = 0;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  final DaoActionState _daoActionState = DaoActionState();
  VoidCallback? _selectedIndexListener;

  // Proposal creation form controllers
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  String _selectedCategory = _categoryPlatformUpdate;
  final _votingPeriodController = TextEditingController();

  KubusColorRoles get _roles => KubusColorRoles.of(context);
  Color get _daoAccent => _roles.web3DaoAccent;

  Web3Capabilities _capabilities({
    bool proposalAllowsVoting = true,
    bool listen = true,
  }) {
    final profileProvider = listen
        ? context.watch<ProfileProvider>()
        : context.read<ProfileProvider>();
    final walletProvider = listen
        ? context.watch<WalletProvider>()
        : context.read<WalletProvider>();
    return Web3CapabilityResolver.resolve(
      Web3CapabilityContext.fromProviders(
        profileProvider: profileProvider,
        walletProvider: walletProvider,
        proposalAllowsVoting: proposalAllowsVoting,
      ),
    );
  }

  List<int> _visibleSections(Web3Capabilities capabilities) => <int>[
        0,
        if (capabilities.canViewOwnGovernanceHistory) 1,
        if (capabilities.canCreateProposal) 2,
        3,
        if (capabilities.hasAccount) 4,
      ];

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.selectedIndexNotifier?.value ?? 0;
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    // Initialize pages list but don't build widgets yet
    _checkOnboarding();
    _animationController.forward();
    // Voting power reads the wallet's KUB8 balance.
    // Wallet values sync when a wallet screen opens, not at app start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<WalletProvider>(context, listen: false)
          .ensureWalletData()
          .ignore();
      // Treasury on-chain balance is a Solana read; only governance needs it.
      Provider.of<DAOProvider>(context, listen: false)
          .ensureTreasuryOnChainBalance()
          .ignore();
    });

    final notifier = widget.selectedIndexNotifier;
    if (notifier != null) {
      _selectedIndexListener = () {
        final next = notifier.value;
        if (next == _selectedIndex) return;
        if (!mounted) return;
        setState(() => _selectedIndex = next);
      };
      notifier.addListener(_selectedIndexListener!);
    }
  }

  @override
  void dispose() {
    if (_selectedIndexListener != null) {
      widget.selectedIndexNotifier?.removeListener(_selectedIndexListener!);
      _selectedIndexListener = null;
    }
    _animationController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _votingPeriodController.dispose();
    super.dispose();
  }

  void _setSelectedIndex(int next, {bool syncNotifier = true}) {
    if (next == _selectedIndex) return;
    setState(() => _selectedIndex = next);
    if (syncNotifier) {
      final notifier = widget.selectedIndexNotifier;
      if (notifier != null && notifier.value != next) {
        notifier.value = next;
      }
    }
  }

  Future<void> _checkOnboarding() async {
    if (await isOnboardingNeeded(DAOOnboardingData.featureKey)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showOnboarding();
      });
    }
  }

  void _showOnboarding() {
    final l10n = AppLocalizations.of(context)!;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Web3OnboardingScreen(
          featureKey: DAOOnboardingData.featureKey,
          featureTitle: DAOOnboardingData.featureTitle(l10n),
          pages: DAOOnboardingData.pages(l10n),
          onComplete: () {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final capabilities = _capabilities();
    if (!capabilities.canViewGovernance) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: EmptyStateCard(
            icon: Icons.how_to_vote_outlined,
            title: l10n.commonDisabled,
            description: l10n.exhibitionListDisabledSubtitle,
          ),
        ),
      );
    }
    final visibleSections = _visibleSections(capabilities);
    final selectedIndex = visibleSections.contains(_selectedIndex)
        ? _selectedIndex
        : visibleSections.first;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.embedded
          ? null
          : AppBar(
              // The rail of the desktop shell has the one Back (R65).
              automaticallyImplyLeading:
                  !KubusIslandScope.railHasBackOf(context),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              // No title: the dashboard header below is the page title
              // (and carries any Lab marker). The bar holds actions only.
              actions: [
                TopBarIcon(
                  tooltip: l10n.profileHelpSupportTitle,
                  icon: Icon(
                    Icons.help_outline,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: _showOnboarding,
                ),
                TopBarIcon(
                  tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
                  icon: Icon(
                    Icons.info_outline,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: _showGovernanceInfo,
                ),
              ],
            ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: widget.desktopLayout
            ? Column(
                children: [
                  _buildGovernanceHeader(),
                  _buildNavigationTabs(capabilities, selectedIndex),
                  if (capabilities.hasAccount && !capabilities.canTransact)
                    _buildParticipationState(capabilities),
                  Expanded(
                    child: _buildSelectedTabBody(
                      capabilities,
                      selectedIndex,
                    ),
                  ),
                ],
              )
            : NestedScrollView(
                headerSliverBuilder:
                    (BuildContext context, bool innerBoxIsScrolled) {
                  return [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          _buildGovernanceHeader(),
                          _buildNavigationTabs(capabilities, selectedIndex),
                          if (capabilities.hasAccount &&
                              !capabilities.canTransact)
                            _buildParticipationState(capabilities),
                        ],
                      ),
                    ),
                  ];
                },
                body: _buildSelectedTabBody(capabilities, selectedIndex),
              ),
      ),
    );
  }

  Widget _buildSelectedTabBody(
    Web3Capabilities capabilities,
    int selectedIndex,
  ) {
    switch (selectedIndex) {
      case 0:
        return _buildActiveProposals();
      case 1:
        return _buildVotingHistory();
      case 2:
        return capabilities.canCreateProposal
            ? _buildCreateProposal()
            : _buildParticipationState(capabilities);
      case 3:
        return _buildTreasury();
      case 4:
        return _buildDelegation(capabilities);
      default:
        return _buildActiveProposals();
    }
  }

  /// Wallet gating appears only where signing is needed: this explains why
  /// the viewer cannot vote/propose yet and offers the one recovery that
  /// applies (connect a wallet, or restore signing for a read-only one).
  Widget _buildParticipationState(Web3Capabilities capabilities) {
    final l10n = AppLocalizations.of(context)!;
    final walletProvider = context.watch<WalletProvider>();
    final authority = walletProvider.authority;
    // While the account's wallet linkage is still settling, neither "no wallet"
    // nor "connect one" may be shown: the state is unknown until it settles.
    if (!capabilities.hasWalletIdentity &&
        WalletPresentationStateResolver.linkagePendingFor(walletProvider)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          KubusSpacing.md,
          KubusSpacing.sm,
          KubusSpacing.md,
          0,
        ),
        child: KubusNoticeBanner(
          margin: EdgeInsets.zero,
          icon: Icons.hourglass_empty_outlined,
          title: l10n.settingsBackupStatusChecking,
          message: l10n.walletHomeLoadingLabel,
        ),
      );
    }
    final message = !capabilities.hasWalletIdentity
        ? l10n.walletActionAccountShellNeedsWalletToast
        : authority.canRestoreFromEncryptedBackup
            ? l10n.walletActionEncryptedBackupRestoreToast
            : l10n.walletActionReadOnlyReconnectToast;
    // Same wallet-identity branches as the message above: "Restore wallet" only
    // when a server-side backup is proven restorable; otherwise reconnect the
    // wallet already linked, or connect one when the account has none.
    final actionLabel = !capabilities.hasWalletIdentity
        ? l10n.authConnectWalletButton
        : authority.canRestoreFromEncryptedBackup
            ? l10n.walletHomeRestoreWalletAction
            : l10n.commonReconnect;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KubusSpacing.md,
        KubusSpacing.sm,
        KubusSpacing.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusNoticeBanner(
            margin: EdgeInsets.zero,
            icon: Icons.lock_outline,
            title: !capabilities.hasWalletIdentity
                ? l10n.stateWalletTitle
                : l10n.walletReadOnlyStatus,
            message: message,
          ),
          const SizedBox(height: KubusSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: KubusButton(
              onPressed: () => WalletActionGuard.ensureSignerAccess(
                context: context,
                profileProvider: context.read<ProfileProvider>(),
                walletProvider: context.read<WalletProvider>(),
                returnRoute: '/governance',
              ),
              label: actionLabel,
              variant: KubusButtonVariant.secondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGovernanceHeader() {
    return Consumer2<DAOProvider, Web3Provider>(
      builder: (context, daoProvider, web3Provider, child) {
        final l10n = AppLocalizations.of(context)!;
        final capabilities = _capabilities();
        // Voting power is the KUB8 the backend snapshots at vote time.
        final votingPower = web3Provider.kub8Balance?.toStringAsFixed(2) ?? '–';
        final activeProposals =
            daoProvider.getActiveProposals().length.toString();
        final totalMembers = daoProvider.delegates.length.toString();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KubusDashboardHeader(
              notion: l10n.dashboardNotionInfrastructure,
              title: l10n.daoHubAppBarTitle,
              accent: KubusColorRoles.of(context).web3DaoAccent,
              glyph: Icons.how_to_vote_outlined,
              lede: l10n.daoHubHeaderSubtitle,
              actions: const [
                KubusLabsAdornment.inlinePill(
                  feature: KubusLabsFeature.dao,
                  emphasized: true,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KubusSpacing.md,
                0,
                KubusSpacing.md,
                KubusSpacing.sm,
              ),
              child: DaoMetricStrip(
                metrics: [
                  if (capabilities.hasAccount)
                    DaoMetric(
                      title: l10n.daoHubStatYourVotingPowerLabel,
                      value: '$votingPower KUB8',
                      icon: Icons.how_to_vote_outlined,
                      semanticsLabel: l10n.walletBalanceAmountSemantic(
                        l10n.daoHubStatYourVotingPowerLabel,
                        votingPower,
                        'KUB8',
                      ),
                    ),
                  DaoMetric(
                    title: l10n.daoHubStatActiveProposalsLabel,
                    value: activeProposals,
                    icon: Icons.ballot_outlined,
                  ),
                  DaoMetric(
                    title: l10n.daoHubStatTotalDelegatesLabel,
                    value: totalMembers,
                    icon: Icons.groups_outlined,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNavigationTabs(
    Web3Capabilities capabilities,
    int selectedIndex,
  ) {
    final l10n = AppLocalizations.of(context)!;
    // Section indices are fixed (0..4); only some are visible.
    final visible = <(int, KubusDashboardTab)>[
      (
        0,
        KubusDashboardTab(
          label: l10n.daoHubTabActiveProposals,
          icon: Icons.how_to_vote_outlined,
        ),
      ),
      if (capabilities.canViewOwnGovernanceHistory)
        (
          1,
          KubusDashboardTab(
            label: l10n.daoHubTabVotingHistory,
            icon: Icons.history,
          ),
        ),
      if (capabilities.canCreateProposal)
        (
          2,
          KubusDashboardTab(
            label: l10n.daoHubTabCreateProposal,
            icon: Icons.add_circle_outline,
          ),
        ),
      (
        3,
        KubusDashboardTab(
          label: l10n.daoHubTabTreasury,
          icon: Icons.account_balance_outlined,
        ),
      ),
      if (capabilities.hasAccount)
        (
          4,
          KubusDashboardTab(
            label: l10n.daoHubTabDelegation,
            icon: Icons.people_outline,
          ),
        ),
    ];
    final position = visible.indexWhere((item) => item.$1 == selectedIndex);
    return KubusDashboardTabs(
      selectedIndex: position < 0 ? 0 : position,
      onSelected: (i) => _setSelectedIndex(visible[i].$1),
      tabs: [for (final item in visible) item.$2],
    );
  }

  /// Distinct states: loading, network failure (never shown as "no
  /// proposals"), no proposals, and the proposal list with a not-eligible
  /// note when the wallet can sign but holds no voting power.
  Widget _buildActiveProposals() {
    return Consumer2<DAOProvider, Web3Provider>(
      builder: (context, daoProvider, web3Provider, child) {
        final l10n = AppLocalizations.of(context)!;
        final activeProposals = daoProvider.getActiveProposals();
        final isEmpty = activeProposals.isEmpty;
        final capabilities = _capabilities();
        final votingPower = web3Provider.kub8Balance;
        final notEligible = capabilities.canVote &&
            activeProposals.isNotEmpty &&
            votingPower != null &&
            votingPower <= 0;

        // The proposal list has four distinct states.
        final Widget body;
        if (daoProvider.isLoading && isEmpty) {
          body = const KubusSectionLoading(rows: 3, rowHeight: 160);
        } else if (daoProvider.loadError != null && isEmpty) {
          body = KubusStateView.fromError(
            daoProvider.loadError,
            onRetry: () => daoProvider.refreshData(force: true),
          );
        } else if (isEmpty) {
          // "Nothing to vote on" is the moment the one task that is not a
          // place to go applies: put a proposal forward.
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmptyStateCard(
                icon: Icons.how_to_vote,
                title: l10n.daoActiveProposalsEmptyTitle,
                description: l10n.daoActiveProposalsEmptyDescription,
              ),
              _buildCreateProposalTask(capabilities),
            ],
          );
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...activeProposals
                  .map((proposal) => _buildProposalCard(proposal)),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.all(KubusSpacing.md),
          children: [
            if (notEligible) ...[
              KubusNoticeBanner(
                margin: EdgeInsets.zero,
                icon: Icons.info_outline,
                tone: KubusStatusTone.neutral,
                title: l10n.daoNotEligibleTitle,
                message: l10n.daoNotEligibleBody,
              ),
              const SizedBox(height: KubusSpacing.md),
            ],
            body,
          ],
        );
      },
    );
  }

  /// The one governance task that is not already a tab: put a proposal
  /// forward, offered when there is nothing to vote on.
  ///
  /// It takes [KubusActionTile], the product's destination language, because it
  /// is a primary task. Treasury, delegation and voting history are *not*
  /// offered as tiles here: they are the tabs directly above, and printing the
  /// same navigation twice is noise. Proposal rows stay proposal content and the
  /// header numbers stay [KubusStatCard].
  ///
  /// Gated exactly as the Create proposal tab is, so nothing becomes reachable
  /// that was not already.
  Widget _buildCreateProposalTask(Web3Capabilities capabilities) {
    if (!capabilities.canCreateProposal) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final accent = KubusColorRoles.of(context).web3DaoAccent;

    return Padding(
      padding: const EdgeInsets.only(top: KubusSpacing.md),
      child: KubusActionTile(
        key: const ValueKey<String>('dao_task_create_proposal'),
        title: l10n.daoHubTabCreateProposal,
        icon: Icons.add_circle_outline,
        accent: accent,
        layout: KubusActionTileLayout.inline,
        onTap: () => _setSelectedIndex(2),
      ),
    );
  }

  Widget _buildProposalCard(Proposal proposal) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final material = MaterialLocalizations.of(context);
    final totalVotes = proposal.totalVotes;
    final supportPct = (proposal.supportPercentage * 100).clamp(0, 100);
    final capabilities = _capabilities(
      proposalAllowsVoting: proposal.isActive,
    );
    final end = proposal.votingEndDate;
    final timeline = end == null
        ? null
        : (end.isAfter(DateTime.now())
            ? l10n.daoVotingEndsLabel(material.formatMediumDate(end.toLocal()))
            : l10n
                .daoVotingEndedLabel(material.formatMediumDate(end.toLocal())));
    final quorumPercent = (proposal.quorumRequired * 100)
        .toStringAsFixed(proposal.quorumRequired * 100 % 1 == 0 ? 0 : 1);

    return Container(
      margin: const EdgeInsets.only(bottom: KubusSpacing.sm + KubusSpacing.xs),
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: roles.surface,
        borderRadius: BorderRadius.circular(KubusRadius.surface),
        border: Border.all(color: roles.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusNotionLabel(_proposalTypeLabel(proposal.type, l10n)),
          const SizedBox(height: KubusSpacing.xs),
          Semantics(
            header: true,
            child: Text(
              proposal.title,
              style: KubusTextStyles.sectionTitle.copyWith(
                color: roles.foreground,
              ),
            ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          KubusStatusText(
            label: daoProposalStatusLabel(l10n, proposal.status),
            tone: daoProposalStatusTone(proposal.status),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            proposal.description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: KubusTextStyles.detailBody.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          if (timeline != null)
            Text(
              timeline,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foreground,
              ),
            ),
          Text(
            l10n.daoQuorumRequirementLabel(quorumPercent),
            style: KubusTextStyles.detailCaption.copyWith(
              color: roles.foregroundMuted,
            ),
          ),
          const SizedBox(height: KubusSpacing.md),
          KubusNotionLabel(l10n.daoResultsNotion),
          const SizedBox(height: KubusSpacing.xs),
          Text(
            l10n.daoProposalVotesSupportSummaryLabel(
              totalVotes,
              supportPct.toStringAsFixed(1),
            ),
            style: KubusTextStyles.detailCaption.copyWith(
              color: roles.foreground,
            ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(KubusRadius.control),
              child: SizedBox(
                width: double.infinity,
                child: KubusMeterBar(
                  progress: supportPct / 100,
                  height: 6,
                  color: roles.active,
                  trackColor: roles.surfaceRaised,
                ),
              ),
            ),
          ),
          const SizedBox(height: KubusSpacing.xs),
          Wrap(
            spacing: KubusSpacing.md,
            runSpacing: KubusSpacing.xxs,
            children: [
              for (final text in [
                l10n.daoProposalVotesYesLabel(proposal.yesVotes.toString()),
                l10n.daoProposalVotesNoLabel(proposal.noVotes.toString()),
                l10n.daoProposalVotesAbstainLabel(
                    proposal.abstainVotes.toString()),
              ])
                Text(
                  text,
                  style: KubusTextStyles.machineValue.copyWith(
                    color: roles.foregroundMuted,
                  ),
                ),
            ],
          ),
          if (capabilities.canVote) ...[
            const SizedBox(height: KubusSpacing.md),
            Wrap(
              spacing: KubusSpacing.sm,
              runSpacing: KubusSpacing.sm,
              children: [
                _buildVoteButton(proposal: proposal, isYes: true),
                _buildVoteButton(proposal: proposal, isYes: false),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _proposalTypeLabel(ProposalType type, AppLocalizations l10n) {
    switch (type) {
      case ProposalType.platformUpdate:
        return l10n.daoProposalTypePlatformUpdate;
      case ProposalType.rewards:
        return l10n.daoProposalTypeRewards;
      case ProposalType.featureRequest:
        return l10n.daoProposalTypeFeatureRequest;
      case ProposalType.governance:
        return l10n.daoProposalTypeGovernance;
      case ProposalType.community:
        return l10n.daoProposalTypeCommunity;
    }
  }

  Widget _buildVotingHistory() {
    return Consumer<DAOProvider>(
      builder: (context, daoProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final roles = KubusColorRoles.of(context);
        // Get actual votes from provider - use user's votes if available
        final viewerWallet =
            context.watch<WalletProvider>().currentWalletAddress ?? '';
        final userVotes = daoProvider.votes
            .where((vote) => WalletUtils.equals(vote.voter, viewerWallet))
            .take(10)
            .toList();

        // Convert to display format
        final votingHistory = userVotes.map((vote) {
          final proposal = daoProvider.getProposalById(vote.proposalId);
          final isPassing = proposal?.isPassing == true;
          return {
            'title': proposal?.title ?? l10n.daoVotingHistoryUnknownProposal,
            'date': vote.timestamp.toString().substring(0, 10),
            'vote': vote.choice.name == 'yes'
                ? l10n.daoVoteChoiceYes
                : vote.choice.name == 'no'
                    ? l10n.daoVoteChoiceNo
                    : l10n.daoVoteChoiceAbstain,
            'isPassing': isPassing,
            'resultLabel': isPassing
                ? l10n.daoVotingResultPassing
                : l10n.daoVotingResultNotPassing,
            'participation': proposal != null && proposal.totalVotes > 0
                ? '${((proposal.totalVotes / 100000) * 100).toStringAsFixed(0)}%'
                : l10n.commonNotAvailableShort,
            'yourPower':
                l10n.daoVotingHistoryYourPowerLabel('${vote.votingPower} KUB8'),
          };
        }).toList();

        // Show placeholder if no voting history
        if (votingHistory.isEmpty) {
          return Center(
            child: EmptyStateCard(
              icon: Icons.how_to_vote,
              title: l10n.daoVotingHistoryEmptyTitle,
              description: l10n.daoVotingHistoryEmptyDescription,
            ),
          );
        }

        return Container(
          color: Colors.transparent,
          child: ListView.builder(
            padding: const EdgeInsets.all(KubusSpacing.md),
            itemCount: votingHistory.length,
            itemBuilder: (context, index) {
              final vote = votingHistory[index];
              final title = vote['title']?.toString() ?? '';
              final resultLabel = vote['resultLabel']?.toString() ?? '';
              final dateLabel = vote['date']?.toString() ?? '';
              final yourVoteLabel = vote['vote']?.toString() ?? '';
              final participationLabel =
                  vote['participation']?.toString() ?? '';
              final yourPowerLabel = vote['yourPower']?.toString() ?? '';
              final isPassing = vote['isPassing'] == true;
              final accent =
                  isPassing ? roles.positiveAction : roles.negativeAction;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(KubusSpacing.md),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(KubusRadius.lg),
                  border:
                      Border.all(color: scheme.outline.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: KubusTextStyles.sectionTitle.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(KubusRadius.md),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.65),
                            ),
                          ),
                          child: Text(
                            resultLabel,
                            style: KubusTextStyles.compactBadge.copyWith(
                              color: accent.withValues(alpha: 0.95),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: KubusSpacing.md),
                    Row(
                      children: [
                        _buildHistoryInfo(
                            l10n.daoVotingHistoryInfoDateLabel, dateLabel),
                        const SizedBox(width: 24),
                        _buildHistoryInfo(
                            l10n.daoVotingHistoryInfoYourVoteLabel,
                            yourVoteLabel),
                        const SizedBox(width: 24),
                        _buildHistoryInfo(
                            l10n.daoVotingHistoryInfoParticipationLabel,
                            participationLabel),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildHistoryInfo(
                      l10n.daoVotingHistoryInfoYourVotingPowerLabel,
                      yourPowerLabel,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildHistoryInfo(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: KubusTextStyles.navMetaLabel.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
        Text(
          value,
          style: KubusTextStyles.navLabel.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildCreateProposal() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: Colors.transparent,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KubusSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoCreateProposalTitle,
              style: KubusTextStyles.screenTitle.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.daoCreateProposalSubtitle,
              style: KubusTextStyles.screenSubtitle.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 24),
            _buildFormField(
              l10n.daoCreateProposalFieldTitleLabel,
              l10n.daoCreateProposalFieldTitleHint,
              _titleController,
            ),
            const SizedBox(height: 16),
            _buildCategorySelector(),
            const SizedBox(height: 16),
            _buildFormField(
              l10n.commonDescription,
              l10n.daoCreateProposalFieldDescriptionHint,
              _descriptionController,
              maxLines: 5,
            ),
            const SizedBox(height: 16),
            _buildFormField(
              l10n.daoCreateProposalFieldVotingPeriodLabel,
              l10n.daoCreateProposalFieldVotingPeriodHint,
              _votingPeriodController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 24),
            _buildProposalRequirements(),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _daoActionState.proposalSubmitInFlight
                    ? null
                    : _submitProposal,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _daoAccent,
                  foregroundColor: scheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KubusRadius.md),
                  ),
                ),
                child: _daoActionState.proposalSubmitInFlight
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: InlineLoading(
                          tileSize: 4,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(
                        l10n.daoCreateProposalSubmitButtonLabel,
                        style: KubusTextStyles.navLabel.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoteButton({
    required Proposal proposal,
    required bool isYes,
  }) {
    final actionId = DaoActionState.proposalVoteActionId(proposal.id, isYes);
    final isCurrentAction = _daoActionState.voteActionId == actionId;
    final isAnyVoteInFlight = _daoActionState.voteActionId != null;
    final l10n = AppLocalizations.of(context)!;

    return KubusButton(
      onPressed: isAnyVoteInFlight
          ? null
          : () => _submitProposalVote(proposal.id, isYes),
      isLoading: isCurrentAction,
      label: isYes ? l10n.daoVoteYesButton : l10n.daoVoteNoButton,
      variant:
          isYes ? KubusButtonVariant.primary : KubusButtonVariant.secondary,
    );
  }

  Widget _buildFormField(
    String label,
    String hint,
    TextEditingController controller, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: KubusTextStyles.navLabel.copyWith(
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: TextStyle(color: scheme.onSurface),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle:
                TextStyle(color: scheme.onSurface.withValues(alpha: 0.45)),
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide:
                  BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide:
                  BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KubusRadius.md),
              borderSide: BorderSide(color: _daoAccent),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategorySelector() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.daoProposalCategoryLabel,
          style: KubusTextStyles.navLabel.copyWith(
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(KubusRadius.md),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
          ),
          child: DropdownButton<String>(
            value: _selectedCategory,
            isExpanded: true,
            underline: const SizedBox(),
            dropdownColor: scheme.surfaceContainerHighest,
            style: TextStyle(color: scheme.onSurface),
            items: _proposalCategories.map((category) {
              return DropdownMenuItem<String>(
                value: category,
                child: Text(_categoryDisplayLabel(category, l10n)),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedCategory = value!;
              });
            },
          ),
        ),
      ],
    );
  }

  String _categoryDisplayLabel(String category, AppLocalizations l10n) {
    switch (category) {
      case _categoryPlatformUpdate:
        return l10n.daoCategoryPlatformUpdate;
      case _categoryNewFeature:
        return l10n.daoCategoryNewFeature;
      case _categoryPolicyChange:
        return l10n.daoCategoryPolicyChange;
      case _categoryTreasuryAllocation:
        return l10n.daoCategoryTreasuryAllocation;
      case _categoryCommunityInitiative:
        return l10n.daoCategoryCommunityInitiative;
      case _categoryTechnicalImprovement:
        return l10n.daoCategoryTechnicalImprovement;
      default:
        return category;
    }
  }

  Widget _buildProposalRequirements() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: scheme.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                l10n.daoProposalRequirementsTitle,
                style: KubusTextStyles.navLabel.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildRequirementItem(
              l10n.daoProposalRequirementWalletConnected,
              Provider.of<WalletProvider>(context, listen: false)
                  .authority
                  .canTransact),
          _buildRequirementItem(
              l10n.daoProposalRequirementClearlyDefined, true),
          _buildRequirementItem(l10n.daoProposalRequirementVotingPeriod, true),
          _buildRequirementItem(l10n.daoProposalRequirementQuorumTargets, true),
        ],
      ),
    );
  }

  Widget _buildRequirementItem(String text, bool isMet) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            isMet ? Icons.check_circle : Icons.cancel,
            color: isMet ? scheme.primary : scheme.error,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: KubusTextStyles.navMetaLabel.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitProposal() async {
    if (_daoActionState.proposalSubmitInFlight) return;
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    if (_titleController.text.isEmpty || _descriptionController.text.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.daoProposalFillRequiredFieldsToast),
          backgroundColor: scheme.error,
        ),
      );
      return;
    }

    final daoProvider = context.read<DAOProvider>();
    final web3Provider = context.read<Web3Provider>();
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();

    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    );
    if (!mounted || !canProceed) {
      return;
    }

    final wallet =
        (walletProvider.currentWalletAddress ?? web3Provider.walletAddress)
            .trim();

    if (wallet.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.daoProposalWalletRequiredToast)),
      );
      return;
    }

    final selectedType = () {
      switch (_selectedCategory) {
        case _categoryPlatformUpdate:
          return ProposalType.platformUpdate;
        case _categoryNewFeature:
        case _categoryTechnicalImprovement:
          return ProposalType.featureRequest;
        case _categoryTreasuryAllocation:
          return ProposalType.rewards;
        case _categoryPolicyChange:
          return ProposalType.governance;
        case _categoryCommunityInitiative:
        default:
          return ProposalType.community;
      }
    }();

    final votingDays = int.tryParse(_votingPeriodController.text.trim()) ?? 7;

    if (!_daoActionState.beginProposalSubmit()) return;
    setState(() {});

    try {
      await daoProvider.createProposal(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        type: selectedType,
        votingPeriodDays: votingDays,
      );

      if (!mounted) return;

      _clearForm();
      _setSelectedIndex(0);
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.daoProposalSubmittedToast),
          backgroundColor: scheme.surfaceContainerHighest,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GovernanceHub: unable to submit proposal: $e');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.daoProposalSubmitFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _daoActionState.endProposalSubmit());
      }
    }
  }

  void _clearForm() {
    _titleController.clear();
    _descriptionController.clear();
    _votingPeriodController.clear();
    setState(() {
      _selectedCategory = _categoryPlatformUpdate;
    });
  }

  Widget _buildTreasury() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: Colors.transparent,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KubusSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoTreasuryTitle,
              style: KubusTextStyles.screenTitle.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.daoTreasurySubtitle,
              style: KubusTextStyles.screenSubtitle.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 24),
            _buildTreasuryOverview(),
            const SizedBox(height: 24),
            _buildRecentTransactions(),
            const SizedBox(height: 24),
            _buildTreasuryProposals(),
          ],
        ),
      ),
    );
  }

  Widget _buildTreasuryOverview() {
    return Consumer<DAOProvider>(
      builder: (context, daoProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final analytics = daoProvider.getDAOAnalytics();
        final treasuryAmountDisplay =
            (analytics['treasuryAmount'] as double? ?? 0.0).toStringAsFixed(2);
        final transactions = daoProvider.transactions;
        final inflow = transactions
            .where((tx) => tx.amount >= 0)
            .fold<double>(0, (sum, tx) => sum + tx.amount);
        final outflow = transactions
            .where((tx) => tx.amount < 0)
            .fold<double>(0, (sum, tx) => sum + tx.amount.abs());
        final isOnChain = daoProvider.treasuryOnChainBalance != null;
        final roles = KubusColorRoles.of(context);
        return Container(
          padding: const EdgeInsets.all(KubusChromeMetrics.cardPadding),
          decoration: BoxDecoration(
            color: roles.surface,
            borderRadius: BorderRadius.circular(KubusRadius.surface),
            border: Border.all(color: roles.rule),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.account_balance,
                      color: Theme.of(context).colorScheme.onSurface, size: 32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isOnChain
                              ? l10n.daoTreasuryOnChainLabel
                              : l10n.daoTreasuryLedgerLabel,
                          style: KubusTextStyles.statLabel.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
                          ),
                        ),
                        Text(
                          '$treasuryAmountDisplay KUB8',
                          style: KubusTextStyles.statValue.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                      child: _buildTreasuryStatCard(
                          l10n.daoTreasuryInflowLabel,
                          '${inflow.toStringAsFixed(2)} KUB8',
                          Icons.trending_up)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildTreasuryStatCard(
                          l10n.daoTreasuryOutflowLabel,
                          '${outflow.toStringAsFixed(2)} KUB8',
                          Icons.trending_down)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildTreasuryStatCard(
                          l10n.daoTreasuryProposalsLabel,
                          '${daoProvider.proposals.length}',
                          Icons.security)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTreasuryStatCard(String label, String value, IconData icon) {
    final roles = KubusColorRoles.of(context);
    return Container(
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: roles.surfaceRaised,
        borderRadius: BorderRadius.circular(KubusRadius.surface),
      ),
      child: Column(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.onSurface, size: 20),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            value,
            style: KubusTextStyles.sectionTitle.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          Text(
            label,
            style: KubusTextStyles.compactBadge.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.8),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTransactions() {
    return Consumer<DAOProvider>(
      builder: (context, daoProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final transactions = daoProvider.transactions.take(5).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoRecentTransactionsTitle,
              style: KubusTextStyles.sectionTitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            if (transactions.isEmpty)
              Center(
                child: EmptyStateCard(
                  icon: Icons.history,
                  title: l10n.daoRecentTransactionsEmptyTitle,
                  description: l10n.daoRecentTransactionsEmptyDescription,
                ),
              )
            else
              ...transactions.map((tx) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(KubusSpacing.md),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(KubusRadius.md),
                      border: Border.all(
                          color: Theme.of(context).colorScheme.outline),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: tx.type == 'allocation'
                                ? Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.2)
                                : tx.type == 'reward'
                                    ? Theme.of(context)
                                        .colorScheme
                                        .secondary
                                        .withValues(alpha: 0.2)
                                    : Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(KubusRadius.xl),
                          ),
                          child: Icon(
                            tx.type == 'allocation'
                                ? Icons.account_balance
                                : tx.type == 'reward'
                                    ? Icons.emoji_events
                                    : Icons.card_giftcard,
                            color: tx.type == 'allocation'
                                ? Theme.of(context).colorScheme.primary
                                : tx.type == 'reward'
                                    ? Theme.of(context).colorScheme.secondary
                                    : Theme.of(context).colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: KubusSpacing.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tx.type
                                    .toString()
                                    .split('.')
                                    .last
                                    .toUpperCase(),
                                style: KubusTextStyles.navLabel.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                tx.description,
                                style: KubusTextStyles.navMetaLabel.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${tx.amount.toStringAsFixed(0)} ${tx.currency}',
                              style: KubusTextStyles.navLabel.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              _formatDate(tx.timestamp),
                              style: KubusTextStyles.navMetaLabel.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),
          ],
        );
      },
    );
  }

  String _formatDate(DateTime date) {
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays > 0) {
      return l10n.commonTimeAgoDays(difference.inDays.toString());
    } else if (difference.inHours > 0) {
      return l10n.commonTimeAgoHours(difference.inHours.toString());
    } else {
      return l10n.commonTimeAgoMinutes(difference.inMinutes.toString());
    }
  }

  Widget _buildTreasuryProposals() {
    return Consumer<DAOProvider>(
      builder: (context, daoProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final treasuryProposals = daoProvider.proposals
            .where((p) => p.type == ProposalType.rewards)
            .toList();

        if (treasuryProposals.isEmpty) {
          return EmptyStateCard(
            icon: Icons.savings,
            title: l10n.daoTreasuryProposalsEmptyTitle,
            description: l10n.daoTreasuryProposalsEmptyDescription,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  l10n.daoTreasuryProposalsTitle,
                  style: KubusTextStyles.screenTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (_capabilities().canCreateProposal) ...[
                  const Spacer(),
                  TextButton(
                    onPressed: () => _setSelectedIndex(2),
                    child: Text(
                      l10n.daoCreateProposalButton,
                      style: TextStyle(color: _daoAccent),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            ...treasuryProposals
                .map((proposal) => _buildProposalCard(proposal)),
          ],
        );
      },
    );
  }

  Widget _buildDelegation(Web3Capabilities capabilities) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: Colors.transparent,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KubusSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoVoteDelegationTitle,
              style: KubusTextStyles.screenTitle.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.daoVoteDelegationSubtitle,
              style: KubusTextStyles.screenSubtitle.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 24),
            if (!capabilities.canDelegate) ...[
              _buildParticipationState(capabilities),
              const SizedBox(height: KubusSpacing.lg),
            ],
            _buildTopDelegates(capabilities),
            if (capabilities.canDelegate) ...[
              const SizedBox(height: KubusSpacing.lg),
              _buildDelegationActions(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTopDelegates(Web3Capabilities capabilities) {
    return Consumer<DAOProvider>(
      builder: (context, daoProvider, child) {
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final delegates = daoProvider.delegates.take(5).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoTopDelegatesTitle,
              style: KubusTextStyles.sectionTitle.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            if (delegates.isEmpty)
              Center(
                child: EmptyStateCard(
                  icon: Icons.people,
                  title: l10n.daoTopDelegatesEmptyTitle,
                  description: l10n.daoTopDelegatesEmptyDescription,
                ),
              )
            else
              ...delegates.map((delegate) => GestureDetector(
                    onTap: capabilities.canDelegate
                        ? () => _delegateVote(delegate)
                        : null,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: KubusSpacing.md),
                      padding: const EdgeInsets.all(KubusSpacing.lg),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(KubusRadius.md),
                        border: Border.all(
                          color: scheme.outline.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _daoAccent,
                              borderRadius:
                                  BorderRadius.circular(KubusRadius.xl),
                            ),
                            child: Center(
                              child: Text(
                                delegate.name.substring(0, 1).toUpperCase(),
                                style: KubusTextStyles.sectionTitle.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  delegate.name,
                                  style:
                                      KubusTextStyles.actionTileTitle.copyWith(
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                                Text(
                                  '${l10n.daoDelegationDelegatorsCountLabel(delegate.delegatorCount)} • ${l10n.daoDelegationParticipationRateLabel((delegate.participationRate * 100).toStringAsFixed(0))}',
                                  style: KubusTextStyles.navMetaLabel.copyWith(
                                    color:
                                        scheme.onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${(delegate.votingPower / 1000).toStringAsFixed(1)}K KUB8',
                                style: KubusTextStyles.actionTileTitle.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  l10n.daoDelegateActiveLabel,
                                  style: KubusTextStyles.compactBadge.copyWith(
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: KubusSpacing.xs),
                              if (capabilities.canDelegate)
                                Text(
                                  l10n.daoTapToDelegateHint,
                                  style: KubusTextStyles.compactBadge.copyWith(
                                    color:
                                        scheme.onSurface.withValues(alpha: 0.6),
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
          ],
        );
      },
    );
  }

  Widget _buildDelegationActions() {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.daoDelegationActionsTitle,
          style: KubusTextStyles.sectionTitle.copyWith(
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.daoDelegationActionsSubtitle,
          style: KubusTextStyles.sectionSubtitle.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _showDelegateSelection,
            icon: Icon(Icons.people_outline, size: 20),
            label: Text(l10n.daoDelegateToTrustedMembersButton),
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KubusRadius.md),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showDelegateSelection() {
    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        builder: (context, scrollController) {
          final l10n = AppLocalizations.of(context)!;
          final scheme = Theme.of(context).colorScheme;
          return Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(KubusRadius.xl)),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(KubusSpacing.xl),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.outline.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.daoDelegationSelectDelegateTitle,
                        style: KubusTextStyles.sheetTitle.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.daoDelegationSelectDelegateSubtitle,
                        textAlign: TextAlign.center,
                        style: KubusTextStyles.sheetSubtitle.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Consumer<DAOProvider>(
                    builder: (context, daoProvider, child) {
                      final delegates = daoProvider.delegates.take(10).toList();

                      return ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        itemCount: delegates.length,
                        itemBuilder: (context, index) {
                          final delegate = delegates[index];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                _delegateVote(delegate);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: scheme.surfaceContainerHighest,
                                foregroundColor: scheme.onSurface,
                                padding: const EdgeInsets.all(KubusSpacing.md),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(KubusRadius.md),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _daoAccent,
                                      borderRadius:
                                          BorderRadius.circular(KubusRadius.xl),
                                    ),
                                    child: Center(
                                      child: Text(
                                        delegate.name
                                            .substring(0, 1)
                                            .toUpperCase(),
                                        style: KubusTextStyles.sectionTitle
                                            .copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          delegate.name,
                                          style: KubusTextStyles.sectionTitle
                                              .copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                        ),
                                        Text(
                                          '${l10n.daoDelegationDelegatorsCountLabel(delegate.delegatorCount)} • ${l10n.daoDelegationParticipationRateLabel((delegate.participationRate * 100).toStringAsFixed(0))}',
                                          style: KubusTextStyles.navMetaLabel
                                              .copyWith(
                                            color: scheme.onSurface
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${(delegate.votingPower / 1000).toStringAsFixed(1)}K KUB8',
                                    style: KubusTextStyles.actionTileTitle
                                        .copyWith(
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.arrow_forward_ios,
                                    color: scheme.onSurface
                                        .withValues(alpha: 0.55),
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _delegateVote(Delegate delegate) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final votingPowerDisplay =
        '${context.read<Web3Provider>().kub8Balance?.toStringAsFixed(2) ?? '–'} KUB8';
    showKubusDialog(
      context: context,
      builder: (context) => KubusAlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        title: Text(
          l10n.daoDelegateVotingPowerDialogTitle,
          style: KubusTextStyles.sheetTitle.copyWith(color: scheme.onSurface),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoDelegateVotingPowerDialogBody(
                  votingPowerDisplay, delegate.name),
              style: KubusTextStyles.detailBody.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: KubusSpacing.lg),
            Container(
              padding: const EdgeInsets.all(KubusSpacing.md),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(KubusRadius.md),
                border: Border.all(color: scheme.primary),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: scheme.primary, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        l10n.daoDelegationBenefitsTitle,
                        style: KubusTextStyles.navMetaLabel.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KubusSpacing.sm),
                  Text(
                    l10n.daoDelegationBenefitsBody,
                    style: KubusTextStyles.detailCaption.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.7),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _completeDelegation(delegate);
            },
            child: Text(l10n.daoConfirmDelegationButton),
          ),
        ],
      ),
    );
  }

  Future<void> _completeDelegation(Delegate delegate) async {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final profileProvider = context.read<ProfileProvider>();

    if (!_capabilities(listen: false).canDelegate) {
      return;
    }
    final walletProvider = context.read<WalletProvider>();
    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    );
    if (!mounted || !canProceed) return;

    try {
      final result = await context.read<DAOProvider>().delegateVotingPower(
        delegateId: delegate.id,
        metadata: <String, dynamic>{
          'delegateWallet': delegate.address,
        },
      );
      if (!mounted) return;
      if (result == null) {
        throw StateError('Delegation was not persisted');
      }
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.daoDelegationSuccessToast(delegate.name)),
          backgroundColor: scheme.primary,
        ),
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('GovernanceHub: unable to delegate voting power: $error');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.daoDelegationFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    }
  }

  Future<void> _submitProposalVote(String proposalId, bool isYes) async {
    if (_daoActionState.voteActionId != null) return;
    final daoProvider = context.read<DAOProvider>();
    final web3Provider = context.read<Web3Provider>();
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;

    final proposal = daoProvider.getProposalById(proposalId);
    if (!_capabilities(
      proposalAllowsVoting: proposal?.isActive ?? false,
      listen: false,
    ).canVote) {
      return;
    }

    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    );
    if (!mounted || !canProceed) {
      return;
    }

    final wallet =
        (walletProvider.currentWalletAddress ?? web3Provider.walletAddress)
            .trim();

    if (wallet.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(
            content:
                Text(AppLocalizations.of(context)!.daoVoteWalletRequiredToast)),
      );
      return;
    }

    if (!_daoActionState.beginVote(proposalId, isYes)) return;
    setState(() {});

    try {
      await daoProvider.castVote(
        proposalId: proposalId,
        choice: isYes ? VoteChoice.yes : VoteChoice.no,
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            isYes
                ? AppLocalizations.of(context)!.daoVoteSubmittedYesToast
                : AppLocalizations.of(context)!.daoVoteSubmittedNoToast,
          ),
          backgroundColor: scheme.surfaceContainerHighest,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GovernanceHub: unable to submit vote: $e');
      }
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.daoVoteSubmitFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _daoActionState.endVote());
      }
    }
  }

  void _showGovernanceInfo() {
    showAccountModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        return Container(
          padding: const EdgeInsets.all(KubusSpacing.lg),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(KubusRadius.xl)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.daoHubInfoDialogTitle,
                style: KubusTextStyles.sheetTitle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.daoHubInfoDialogBody,
                style: KubusTextStyles.sheetSubtitle.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.7),
                  height: 1.4,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
