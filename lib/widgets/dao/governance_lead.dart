import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/web3/web3_capabilities.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/dao_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/web3provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/token_amount_display.dart';
import '../../utils/wallet_action_guard.dart';
import '../../utils/wallet_presentation_state.dart';
import '../common/kubus_family_brand.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';
import '../kubus_button.dart';
import 'governance_parts.dart';

/// Wallet gating appears only where signing is needed: it says why the viewer
/// cannot vote or propose yet and offers the one recovery that applies (connect
/// a wallet, or restore signing for a read-only one). It stands once, in the
/// head of the page.
class GovernanceParticipation extends StatelessWidget {
  const GovernanceParticipation({super.key, required this.capabilities});

  final Web3Capabilities capabilities;

  @override
  Widget build(BuildContext context) {
    // The action leads to the wallet screens, which a web3-free build has not.
    if (!Web3EntryGate.enabled) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final walletProvider = context.watch<WalletProvider>();
    final authority = walletProvider.authority;
    // While the account's wallet linkage is still settling, neither "no wallet"
    // nor "connect one" may be shown: the state is unknown until it settles.
    if (!capabilities.hasWalletIdentity &&
        WalletPresentationStateResolver.linkagePendingFor(walletProvider)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.settingsBackupStatusChecking, style: type.rowTitle),
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.walletHomeLoadingLabel, style: type.body),
          const SizedBox(height: KubusSpace.s8),
          const InlineLoading(height: 4, borderRadius: BorderRadius.zero),
        ],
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusFamilyBrandText(message, style: type.body),
        const SizedBox(height: KubusSpace.s13),
        KubusButton(
          form: true,
          onPressed: () => WalletActionGuard.ensureSignerAccess(
            context: context,
            profileProvider: context.read<ProfileProvider>(),
            walletProvider: context.read<WalletProvider>(),
            returnRoute: '/governance',
          ),
          label: actionLabel,
        ),
      ],
    );
  }
}

/// What the page is read for first: your voting power, why you can or cannot
/// vote, and how much is open.
class GovernanceLead extends StatelessWidget {
  const GovernanceLead({
    super.key,
    required this.capabilities,
    required this.onInfo,
  });

  final Web3Capabilities capabilities;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final dao = context.watch<DAOProvider>();
    // Voting power is the KUB8 the server reads from the wallet when the vote
    // is cast, in whole tokens; a balance that has not been read is not zero.
    final balance = context.watch<Web3Provider>().kub8Balance;
    final amount =
        balance == null ? '–' : formatTokenAmount(balance, places: 2);
    final open = dao.getActiveProposals().length;
    final delegates = dao.delegates.length;
    String figure(int count, DaoList list) =>
        count == 0 && (dao.isLoading || dao.readFailed(list)) ? '–' : '$count';

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (capabilities.hasAccount) ...[
            Semantics(
              container: true,
              excludeSemantics: true,
              label: l10n.walletBalanceAmountSemantic(
                l10n.daoHubStatYourVotingPowerLabel,
                amount,
                'KUB8',
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.daoHubStatYourVotingPowerLabel,
                      style: type.rowTitle),
                  const SizedBox(height: KubusSpace.s8),
                  Wrap(
                    spacing: KubusSpace.s8,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      Text(amount, style: type.numeralLarge),
                      Padding(
                        padding: const EdgeInsets.only(bottom: KubusSpace.s8),
                        child: Text('KUB8', style: type.smallStrong),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.governanceVoteRule, style: type.small),
            // Said once for the page, never beside each proposal.
            if (capabilities.canVote && balance != null && balance < 1) ...[
              const SizedBox(height: KubusSpace.s13),
              Text(l10n.daoNotEligibleBody, style: type.body),
            ],
            if (!capabilities.canTransact) ...[
              const SizedBox(height: KubusSpace.s21),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: GovernanceParticipation(capabilities: capabilities),
              ),
            ],
            const SizedBox(height: KubusSpace.s21),
          ],
          GovernanceFigureRow(
            label: l10n.governanceOpenProposalsLabel,
            value: figure(open, DaoList.proposals),
          ),
          GovernanceFigureRow(
            label: l10n.governanceDelegatesLabel,
            value: figure(delegates, DaoList.delegates),
          ),
          const GovernanceRule(),
          const SizedBox(height: KubusSpace.s8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HomeLink(l10n.daoHubInfoDialogTitle, onInfo, start: true),
          ),
        ],
      ),
    );
  }
}
