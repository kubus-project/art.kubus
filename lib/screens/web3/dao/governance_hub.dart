import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/web3/web3_capabilities.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/dao.dart';
import '../../../providers/dao_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../utils/dao_action_state.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../utils/wallet_utils.dart';
import '../../../widgets/common/kubus_cube.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/dao/dao_proposal_entry.dart';
import '../../../widgets/dao/dao_proposal_status.dart';
import '../../../widgets/dao/governance_delegates.dart';
import '../../../widgets/dao/governance_delegation.dart';
import '../../../widgets/dao/governance_labels.dart';
import '../../../widgets/dao/governance_lead.dart';
import '../../../widgets/dao/governance_parts.dart';
import '../../../widgets/dao/governance_treasury.dart';
import '../../../widgets/dao/governance_votes.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../desktop/desktop_shell.dart';
import '../../support_center_screen.dart';
import 'dao_analytics.dart';
import 'propose_page.dart';

/// Community governance: your voting power, the open proposals, what you voted,
/// the treasury and the delegates. One page for phone and desktop.
class GovernanceHub extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const GovernanceHub({
    super.key,
    this.selectedIndexNotifier,
    this.embedded = false,
  });

  /// The section to show: 0 proposals, 1 your votes, 2 a new proposal (a page
  /// of its own), 3 treasury, 4 delegates.
  final ValueNotifier<int>? selectedIndexNotifier;
  final bool embedded;

  @override
  bool get ownsDesktopBack => true;

  @override
  KubusPlace get desktopPlace => KubusPlace.governance;

  @override
  State<GovernanceHub> createState() => _GovernanceHubState();
}

class _GovernanceHubState extends State<GovernanceHub> {
  static const int _proposals = 0;
  static const int _votes = 1;
  static const int _propose = 2;
  static const int _treasury = 3;
  static const int _delegates = 4;

  final DaoActionState _actions = DaoActionState();

  /// Proposals whose sent vote is being answered anew.
  final Set<String> _changingVote = <String>{};
  ({String proposalId, String message})? _voteProblem;
  bool _delegationFailed = false;
  int _selectedIndex = _proposals;

  @override
  void initState() {
    super.initState();
    final asked = widget.selectedIndexNotifier?.value ?? _proposals;
    if (asked != _propose) _selectedIndex = asked;
    widget.selectedIndexNotifier?.addListener(_onSectionAsked);
    // Voting power reads the wallet's KUB8 balance.
    // Wallet values sync when a wallet screen opens, not at app start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<WalletProvider>().ensureWalletData().ignore();
      // Treasury on-chain balance is a Solana read; only governance needs it.
      context.read<DAOProvider>().ensureTreasuryOnChainBalance().ignore();
      if (asked == _propose) _onSectionAsked();
    });
  }

  @override
  void dispose() {
    widget.selectedIndexNotifier?.removeListener(_onSectionAsked);
    super.dispose();
  }

  void _onSectionAsked() {
    final notifier = widget.selectedIndexNotifier;
    if (notifier == null || !mounted) return;
    final next = notifier.value;
    if (next == _propose) {
      // A new proposal is a page of its own; the section below stays.
      notifier.value = _selectedIndex;
      if (_capabilities(listen: false).canCreateProposal) _openPropose();
      return;
    }
    if (next != _selectedIndex) setState(() => _selectedIndex = next);
  }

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
        _proposals,
        if (capabilities.canViewOwnGovernanceHistory) _votes,
        _treasury,
        if (capabilities.hasAccount) _delegates,
      ];

  void _setSelectedIndex(int next) {
    if (next == _selectedIndex) return;
    setState(() => _selectedIndex = next);
    final notifier = widget.selectedIndexNotifier;
    if (notifier != null && notifier.value != next) notifier.value = next;
  }

  Future<void> _refresh() async {
    final dao = context.read<DAOProvider>();
    final wallet = context.read<WalletProvider>();
    await dao.refreshData(force: true);
    await dao.ensureTreasuryOnChainBalance();
    await wallet.ensureWalletData();
  }

  void _openPage(Widget page) {
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(page);
      return;
    }
    unawaited(Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    ));
  }

  void _openPropose() => _openPage(const ProposePage());

  void _openHelp() => _openPage(const SupportCenterScreen());

  void _openFigures() {
    final shell = DesktopShellScope.of(context);
    _openPage(shell == null
        ? const DAOAnalytics()
        : DesktopSubScreen(
            title: AppLocalizations.of(context)!
                .desktopGovernanceAnalyticsScreenTitle,
            child: const DAOAnalytics(embedded: true),
          ));
  }

  void _showInfo() {
    final l10n = AppLocalizations.of(context)!;
    unawaited(showKubusSheet<void>(
      context: context,
      title: l10n.daoHubInfoDialogTitle,
      builder: (context) => KubusFamilyBrandText(
        l10n.daoHubInfoDialogBody,
        style: KubusFamilyType.of(context).body,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final capabilities = _capabilities();
    if (!capabilities.canViewGovernance) {
      return KubusPage(
        title: l10n.governancePageTitle,
        place: KubusPlace.governance,
        embedded: widget.embedded,
        slivers: [
          SliverToBoxAdapter(
            child: HomeMessage(l10n.exhibitionListDisabledSubtitle),
          ),
        ],
      );
    }

    final visible = _visibleSections(capabilities);
    final selected =
        visible.contains(_selectedIndex) ? _selectedIndex : visible.first;
    final wallet = context.watch<WalletProvider>();
    final network = wallet.currentSolanaNetwork.trim().toLowerCase();
    final testNetwork = capabilities.hasWalletIdentity &&
        (network.contains('devnet') || network.contains('testnet'));
    final desktop = KubusGrid.of(context).isDesktop;
    final labels = <int, String>{
      _proposals: l10n.daoHubTabActiveProposals,
      _votes: l10n.governanceYourVotes,
      _treasury: l10n.daoHubTabTreasury,
      _delegates: l10n.governanceDelegatesLabel,
    };

    return KubusPage(
      title: l10n.governancePageTitle,
      place: KubusPlace.governance,
      embedded: widget.embedded,
      onRefresh: _refresh,
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HomeSquare(
                KubusGlyph.help,
                l10n.helpTitle,
                _openHelp,
                key: const ValueKey<String>('governance-help'),
              ),
              HomeSquare(
                KubusGlyph.chart,
                l10n.governanceFiguresAction,
                _openFigures,
                key: const ValueKey<String>('governance-figures'),
              ),
              // A pointer cannot pull the page down.
              if (desktop)
                HomeSquare(
                  KubusGlyph.refresh,
                  l10n.commonRefresh,
                  () => unawaited(_refresh()),
                  key: const ValueKey<String>('governance-refresh'),
                ),
            ],
          ),
          if (testNetwork)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: KubusSpace.s13),
              child: Text(
                l10n.walletHomeTestNetworkLabel,
                style: KubusFamilyType.of(context).small,
              ),
            ),
        ],
      ),
      stair: [
        if (capabilities.canCreateProposal)
          KubusCubeItem.action(
            id: 'governance-propose',
            label: l10n.governanceNewProposal,
            glyph: KubusGlyph.add,
            onPressed: _openPropose,
          ),
        if (capabilities.canDelegate)
          KubusCubeItem.action(
            id: 'governance-delegate',
            label: l10n.governanceDelegateAction,
            glyph: KubusGlyph.add,
            onPressed: () =>
                showGovernanceDelegateSelection(context, _delegateVote),
          ),
      ],
      side: [
        GovernanceLead(capabilities: capabilities, onInfo: _showInfo),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: HomeChoices(
              [for (final section in visible) labels[section]!],
              visible.indexOf(selected),
              (choice) => _setSelectedIndex(visible[choice]),
              choiceKeyPrefix: 'governance-tab',
              gap: KubusSpace.s8,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: switch (selected) {
                _votes => const GovernanceVotes(),
                _treasury => _treasurySection(),
                _delegates => _delegateSection(capabilities),
                _ => _proposalSection(capabilities),
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _proposalSection(Web3Capabilities capabilities) {
    final l10n = AppLocalizations.of(context)!;
    final dao = context.watch<DAOProvider>();
    final active = dao.getActiveProposals();
    final earlier =
        dao.proposals.where((p) => !p.isActive).take(3).toList(growable: false);
    // Built here, in the page's own build: an entry watches the wallet.
    final entries = [for (final proposal in active) _entry(proposal)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GovernanceRead(
          dao: dao,
          list: DaoList.proposals,
          isEmpty: active.isEmpty,
          empty: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GovernanceSentence(l10n.governanceNoOpenProposals),
              if (capabilities.canCreateProposal)
                HomeLink(
                  l10n.governanceWriteFirst,
                  _openPropose,
                  key: const ValueKey<String>('dao_task_create_proposal'),
                  start: true,
                ),
            ],
          ),
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: entries,
          ),
        ),
        if (earlier.isNotEmpty) ...[
          GovernanceHeading(l10n.governanceEarlierProposals),
          for (final proposal in earlier) _earlierRow(proposal),
        ],
      ],
    );
  }

  Widget _earlierRow(Proposal proposal) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GovernanceRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusFamilyBrandText(proposal.title, style: type.rowTitle),
                Text(
                  '${governanceTypeLabel(l10n, proposal.type)} · '
                  '${daoProposalStatusLabel(l10n, proposal.status)}',
                  style: type.small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _entry(Proposal proposal) {
    final capabilities = _capabilities(proposalAllowsVoting: proposal.isActive);
    final dao = context.read<DAOProvider>();
    final wallet = context.read<WalletProvider>().currentWalletAddress ?? '';
    final balance = context.watch<Web3Provider>().kub8Balance;
    // The server counts whole tokens and refuses a vote with none.
    final canVote = capabilities.canVote && (balance == null || balance >= 1);
    final mine = capabilities.hasAccount && wallet.isNotEmpty
        ? dao.votes
            .where((v) =>
                v.proposalId == proposal.id &&
                WalletUtils.equals(v.voter, wallet))
            .firstOrNull
        : null;
    final changing = _changingVote.contains(proposal.id);
    return DaoProposalEntry(
      key: ValueKey<String>('dao_proposal_${proposal.id}'),
      proposal: proposal,
      myChoice: changing && canVote ? null : mine?.choice,
      canVote: canVote,
      busyYes: _actions.voteActionId ==
          DaoActionState.proposalVoteActionId(proposal.id, true),
      busyNo: _actions.voteActionId ==
          DaoActionState.proposalVoteActionId(proposal.id, false),
      voteBlocked: _actions.voteActionId != null,
      problem: _voteProblem?.proposalId == proposal.id
          ? _voteProblem!.message
          : null,
      onVote: (yes) => unawaited(_submitProposalVote(proposal.id, yes)),
      onChangeVote:
          canVote ? () => setState(() => _changingVote.add(proposal.id)) : null,
    );
  }

  Widget _treasurySection() {
    final dao = context.watch<DAOProvider>();
    return GovernanceTreasury(
      proposals: [
        for (final proposal
            in dao.proposals.where((p) => p.type == ProposalType.rewards))
          _entry(proposal),
      ],
    );
  }

  Widget _delegateSection(Web3Capabilities capabilities) {
    final l10n = AppLocalizations.of(context)!;
    final dao = context.watch<DAOProvider>();
    final delegates = dao.delegates.take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_delegationFailed) ...[
          KubusProblemLine(l10n.daoDelegationFailedToast),
          const SizedBox(height: KubusSpace.s13),
        ],
        GovernanceRead(
          dao: dao,
          list: DaoList.delegates,
          isEmpty: delegates.isEmpty,
          empty: GovernanceSentence(l10n.daoTopDelegatesEmptyDescription),
          builder: (context) => Column(
            children: [
              for (final delegate in delegates)
                GovernanceDelegateRow(
                  delegate: delegate,
                  onTap: capabilities.canDelegate
                      ? () => showGovernanceDelegateSheet(
                          context, delegate, _delegateVote)
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// What delegating means, then the confirmation, then the delegation.
  void _delegateVote(Delegate delegate) => confirmGovernanceDelegation(
        context,
        delegate,
        () => unawaited(_completeDelegation(delegate)),
      );

  Future<void> _completeDelegation(Delegate delegate) async {
    final l10n = AppLocalizations.of(context)!;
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
    if (!await WalletActionGuard.ensureAccountWallet(
      context: context,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    )) {
      return;
    }
    if (!mounted) return;

    setState(() => _delegationFailed = false);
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
        ),
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('GovernanceHub: unable to delegate voting power: $error');
      }
      if (!mounted) return;
      // Said beside the delegates, which is where it was asked.
      setState(() => _delegationFailed = true);
      _setSelectedIndex(_delegates);
    }
  }

  Future<void> _submitProposalVote(String proposalId, bool isYes) async {
    if (_actions.voteActionId != null) return;
    final daoProvider = context.read<DAOProvider>();
    final web3Provider = context.read<Web3Provider>();
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;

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
    if (!await WalletActionGuard.ensureAccountWallet(
      context: context,
      walletProvider: walletProvider,
      returnRoute: '/governance',
    )) {
      return;
    }
    if (!mounted) return;

    final wallet =
        (walletProvider.currentWalletAddress ?? web3Provider.walletAddress)
            .trim();

    if (wallet.isEmpty) {
      setState(() => _voteProblem =
          (proposalId: proposalId, message: l10n.daoVoteWalletRequiredToast));
      return;
    }

    if (!_actions.beginVote(proposalId, isYes)) return;
    setState(() => _voteProblem = null);

    try {
      await daoProvider.castVote(
        proposalId: proposalId,
        choice: isYes ? VoteChoice.yes : VoteChoice.no,
      );
      if (!mounted) return;
      _changingVote.remove(proposalId);
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            isYes
                ? l10n.daoVoteSubmittedYesToast
                : l10n.daoVoteSubmittedNoToast,
          ),
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GovernanceHub: unable to submit vote: $e');
      }
      if (!mounted) return;
      setState(() => _voteProblem =
          (proposalId: proposalId, message: l10n.daoVoteSubmitFailedToast));
    } finally {
      if (mounted) {
        setState(() => _actions.endVote());
      }
    }
  }
}
