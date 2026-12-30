import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';
import '../../providers/dao_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../common/kubus_family_brand.dart';
import 'governance_parts.dart';

/// What this wallet voted, one ruled row each.
class GovernanceVotes extends StatelessWidget {
  const GovernanceVotes({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dao = context.watch<DAOProvider>();
    final wallet = context.watch<WalletProvider>().currentWalletAddress ?? '';
    final votes = dao.votes
        .where((vote) => WalletUtils.equals(vote.voter, wallet))
        .take(10)
        .toList();

    return GovernanceRead(
      dao: dao,
      list: DaoList.votes,
      isEmpty: votes.isEmpty,
      empty: GovernanceSentence(l10n.daoVotingHistoryEmptyTitle),
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final vote in votes) _row(context, l10n, dao, vote)],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    DAOProvider dao,
    Vote vote,
  ) {
    final type = KubusFamilyType.of(context);
    final proposal = dao.getProposalById(vote.proposalId);
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(vote.timestamp.toLocal());
    final choice = switch (vote.choice) {
      VoteChoice.yes => l10n.governanceVotedYes,
      VoteChoice.no => l10n.governanceVotedNo,
      VoteChoice.abstain => l10n.governanceVotedAbstain,
    };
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
                KubusFamilyBrandText(
                  proposal?.title ?? l10n.daoVotingHistoryUnknownProposal,
                  style: type.rowTitle,
                ),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  '$date · $choice',
                  style: type.body,
                ),
                Text(
                  [
                    l10n.daoVotingHistoryYourPowerLabel(
                        '${vote.votingPower} KUB8'),
                    if (proposal != null)
                      l10n.governanceVotesCast(proposal.totalVotes),
                  ].join(' · '),
                  style: type.small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
