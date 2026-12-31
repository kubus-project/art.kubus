import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_problem_line.dart';
import '../home/home_parts.dart';
import '../kubus_button.dart';
import 'dao_proposal_status.dart';
import 'governance_labels.dart';
import 'governance_parts.dart';

/// One proposal as a ruled entry: the day it closes in a column of its own,
/// then what it asks, how the votes stand and, for someone who may vote, the
/// two answers.
class DaoProposalEntry extends StatelessWidget {
  const DaoProposalEntry({
    super.key,
    required this.proposal,
    this.myChoice,
    this.canVote = false,
    this.busyYes = false,
    this.busyNo = false,
    this.voteBlocked = false,
    this.problem,
    this.onVote,
    this.onChangeVote,
  });

  final Proposal proposal;

  /// What this wallet already answered; the buttons then give way to it.
  final VoteChoice? myChoice;
  final bool canVote;
  final bool busyYes;
  final bool busyNo;

  /// Some vote is being sent, so no other one can start.
  final bool voteBlocked;

  /// Why the last vote on this proposal did not go out.
  final String? problem;
  final ValueChanged<bool>? onVote;

  /// Set while a sent vote can still be answered anew.
  final VoidCallback? onChangeVote;

  static const double _column = KubusSpace.s89;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final quorum = proposal.quorumRequired * 100;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: KubusFamilyBrandText(proposal.title, style: type.rowTitle),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          '${governanceTypeLabel(l10n, proposal.type)} · '
          '${daoProposalStatusLabel(l10n, proposal.status)}',
          style: type.small,
        ),
        if (proposal.description.trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(
            proposal.description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: type.body,
          ),
        ],
        const SizedBox(height: KubusSpace.s13),
        if (proposal.totalVotes > 0) ...[
          _VoteBar(proposal: proposal),
          const SizedBox(height: KubusSpace.s8),
        ],
        Text(
          l10n.governanceTally(
            proposal.yesVotes,
            proposal.noVotes,
            proposal.abstainVotes,
          ),
          style: type.smallStrong,
        ),
        // The requirement only: the server names no total to measure it by.
        Text(
          l10n.daoQuorumRequirementLabel(
            quorum.toStringAsFixed(quorum % 1 == 0 ? 0 : 1),
          ),
          style: type.small,
        ),
        if (problem != null) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusProblemLine(problem!),
        ],
        if (myChoice != null) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(
            switch (myChoice!) {
              VoteChoice.yes => l10n.governanceVotedYes,
              VoteChoice.no => l10n.governanceVotedNo,
              VoteChoice.abstain => l10n.governanceVotedAbstain,
            },
            style: type.rowTitle,
          ),
          if (onChangeVote != null)
            HomeLink(l10n.governanceChangeVote, onChangeVote!, start: true),
        ] else if (canVote) ...[
          const SizedBox(height: KubusSpace.s13),
          _buttons(context, l10n),
        ],
      ],
    );
    final end = proposal.votingEndDate?.toLocal();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GovernanceRule(),
        Padding(
          padding: const EdgeInsets.only(
            top: KubusSpace.s21,
            bottom: KubusSpace.s34,
          ),
          child: end == null
              ? words
              : MediaQuery.textScalerOf(context).scale(17) > 22
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ClosingDay(end),
                        const SizedBox(height: KubusSpace.s8),
                        words,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: _column, child: _ClosingDay(end)),
                        const SizedBox(width: KubusSpace.s13),
                        Expanded(child: words),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buttons(BuildContext context, AppLocalizations l10n) {
    Widget button(bool yes) => KubusButton(
          form: true,
          isFullWidth: true,
          horizontalPadding: KubusSpace.s8,
          onPressed:
              voteBlocked || onVote == null ? null : () => onVote!.call(yes),
          isLoading: yes ? busyYes : busyNo,
          label: yes ? l10n.daoVoteYesButton : l10n.daoVoteNoButton,
          variant:
              yes ? KubusButtonVariant.primary : KubusButtonVariant.secondary,
        );
    final least = MediaQuery.textScalerOf(context).scale(110);
    return LayoutBuilder(
      builder: (context, constraints) {
        if ((constraints.maxWidth - KubusSpace.s8) / 2 < least) {
          return Column(
            children: [
              button(true),
              const SizedBox(height: KubusSpace.s8),
              button(false),
            ],
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Row(
            children: [
              Expanded(child: button(true)),
              const SizedBox(width: KubusSpace.s8),
              Expanded(child: button(false)),
            ],
          ),
        );
      },
    );
  }
}

/// The day voting closes, as a light numeral with its month beside its foot.
class _ClosingDay extends StatelessWidget {
  const _ClosingDay(this.end);

  final DateTime end;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final locale = l10n.localeName;
    final open = end.isAfter(DateTime.now());
    final date = MaterialLocalizations.of(context).formatMediumDate(end);
    final small = type.small.copyWith(height: 1.1);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          open ? l10n.daoVotingEndsLabel(date) : l10n.daoVotingEndedLabel(date),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.topStart,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              open ? l10n.governanceCloses : l10n.governanceClosed,
              style: type.small,
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  KubusDateFormat.dayNumber(end, locale),
                  style: type.numeralLarge
                      .copyWith(fontWeight: FontWeight.w300, height: 1),
                ),
                const SizedBox(width: KubusSpace.s8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat.MMM(locale).format(end), style: small),
                      if (end.year != DateTime.now().year)
                        Text('${end.year}', style: small),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One flat bar of the votes cast: yes in ink, no outlined, abstain in the
/// offset tone. The words under it say the same, so it is not spoken.
class _VoteBar extends StatelessWidget {
  const _VoteBar({required this.proposal});

  final Proposal proposal;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        key: const ValueKey<String>('dao_vote_bar'),
        height: KubusSpace.s13,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (proposal.yesVotes > 0)
              Expanded(
                flex: proposal.yesVotes,
                child: ColoredBox(color: colors.ink),
              ),
            if (proposal.noVotes > 0)
              Expanded(
                flex: proposal.noVotes,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.ink, width: 2),
                  ),
                ),
              ),
            if (proposal.abstainVotes > 0)
              Expanded(
                flex: proposal.abstainVotes,
                child: ColoredBox(color: colors.offset),
              ),
          ],
        ),
      ),
    );
  }
}
