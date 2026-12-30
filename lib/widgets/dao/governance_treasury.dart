import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';
import '../../providers/dao_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import 'governance_labels.dart';
import 'governance_parts.dart';

/// The treasury: what is in it, what came and went, the last movements and the
/// proposals that would spend from it ([proposals], drawn by the page).
class GovernanceTreasury extends StatelessWidget {
  const GovernanceTreasury({super.key, required this.proposals});

  final List<Widget> proposals;

  /// How many records one read brings.
  static const int _mostRead = 100;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final dao = context.watch<DAOProvider>();
    final onChain = dao.treasuryOnChainBalance != null;
    bool unread(DaoList list) => dao.isLoading || dao.readFailed(list);
    final transactions = dao.transactions;
    final movements = transactions.where((tx) => tx.type == 'treasury');
    final amount = (dao.getDAOAnalytics()['treasuryAmount'] as double? ?? 0.0)
        .toStringAsFixed(2);
    final inflow = movements
        .where((tx) => tx.amount >= 0)
        .fold<double>(0, (sum, tx) => sum + tx.amount);
    final outflow = movements
        .where((tx) => tx.amount < 0)
        .fold<double>(0, (sum, tx) => sum + tx.amount.abs());
    String read(String value) =>
        transactions.isEmpty && unread(DaoList.transactions) ? '–' : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                onChain
                    ? l10n.daoTreasuryOnChainLabel
                    : l10n.daoTreasuryLedgerLabel,
                style: type.rowTitle,
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(
                '${onChain ? amount : read(amount)} KUB8',
                style: type.numeralLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        GovernanceFigureRow(
          label: l10n.daoTreasuryInflowLabel,
          value: read('${inflow.toStringAsFixed(2)} KUB8'),
        ),
        GovernanceFigureRow(
          label: l10n.daoTreasuryOutflowLabel,
          value: read('${outflow.toStringAsFixed(2)} KUB8'),
        ),
        // The server hands out the newest records only.
        if (transactions.length >= _mostRead)
          GovernanceSentence(l10n.governanceTreasuryLatestOnly(_mostRead)),
        GovernanceFigureRow(
          label: l10n.daoTreasuryProposalsLabel,
          value: dao.proposals.isEmpty && unread(DaoList.proposals)
              ? '–'
              : '${dao.proposals.length}',
        ),
        const GovernanceRule(),
        GovernanceHeading(l10n.daoRecentTransactionsTitle),
        GovernanceRead(
          dao: dao,
          list: DaoList.transactions,
          isEmpty: transactions.isEmpty,
          empty: GovernanceSentence(l10n.daoRecentTransactionsEmptyTitle),
          builder: (context) => Column(
            children: [
              for (final tx in transactions.take(5)) _TransactionRow(tx),
            ],
          ),
        ),
        // Said once when neither list could be read.
        if (transactions.isNotEmpty ||
            proposals.isNotEmpty ||
            !dao.readFailed(DaoList.transactions) ||
            !dao.readFailed(DaoList.proposals)) ...[
          GovernanceHeading(l10n.daoTreasuryProposalsTitle),
          GovernanceRead(
            dao: dao,
            list: DaoList.proposals,
            isEmpty: proposals.isEmpty,
            empty: GovernanceSentence(l10n.daoTreasuryProposalsEmptyTitle),
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: proposals,
            ),
          ),
        ],
      ],
    );
  }
}

/// The wallet's transaction row look: a drawing, words, the amount.
class _TransactionRow extends StatelessWidget {
  const _TransactionRow(this.tx);

  final DAOTransaction tx;

  String _ago(AppLocalizations l10n) {
    final difference = DateTime.now().difference(tx.timestamp);
    if (difference.inDays > 0) {
      return l10n.commonTimeAgoDays(difference.inDays.toString());
    }
    if (difference.inHours > 0) {
      return l10n.commonTimeAgoHours(difference.inHours.toString());
    }
    return l10n.commonTimeAgoMinutes(difference.inMinutes.toString());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final amount = Text(
      '${tx.amount.toStringAsFixed(0)} ${tx.currency}',
      style: type.rowTitle,
    );
    final large = MediaQuery.textScalerOf(context).scale(17) > 22;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GovernanceRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusIcon(
                  tx.amount < 0 ? KubusGlyph.send : KubusGlyph.download,
                  size: 24,
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        governanceTransactionLabel(l10n, tx.type),
                        style: type.rowTitle,
                      ),
                      if (tx.description.trim().isNotEmpty)
                        Text(tx.description, style: type.body),
                      Text(_ago(l10n), style: type.small),
                      if (large) amount,
                    ],
                  ),
                ),
                if (!large) ...[
                  const SizedBox(width: KubusSpace.s13),
                  amount,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
