import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';
import '../../providers/dao_provider.dart';
import '../../providers/web3provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/token_amount_display.dart';
import '../common/kubus_sheet.dart';
import '../glass_components.dart';
import '../kubus_button.dart';
import 'governance_delegates.dart';
import 'governance_parts.dart';

/// What delegating means, and the one action for this person.
void showGovernanceDelegateSheet(
  BuildContext context,
  Delegate delegate,
  ValueChanged<Delegate> onDelegate,
) {
  final l10n = AppLocalizations.of(context)!;
  unawaited(showKubusSheet<void>(
    context: context,
    title: delegate.name,
    builder: (sheetContext) {
      final type = KubusFamilyType.of(sheetContext);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.governanceDelegateRecords, style: type.body),
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.governanceDelegateNoVote, style: type.body),
          const SizedBox(height: KubusSpace.s21),
          KubusButton(
            form: true,
            isFullWidth: true,
            label: l10n.governanceDelegateAction,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onDelegate(delegate);
            },
          ),
        ],
      );
    },
  ));
}

/// The delegates to choose from, for the page's own delegate action.
void showGovernanceDelegateSelection(
  BuildContext context,
  ValueChanged<Delegate> onDelegate,
) {
  final l10n = AppLocalizations.of(context)!;
  unawaited(showKubusSheet<void>(
    context: context,
    title: l10n.daoDelegationSelectDelegateTitle,
    builder: (sheetContext) => Consumer<DAOProvider>(
      builder: (context, dao, _) {
        final delegates = dao.delegates;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.governanceDelegateNoVote,
              style: KubusFamilyType.of(context).body,
            ),
            const SizedBox(height: KubusSpace.s21),
            GovernanceRead(
              dao: dao,
              list: DaoList.delegates,
              isEmpty: delegates.isEmpty,
              empty: GovernanceSentence(l10n.daoTopDelegatesEmptyDescription),
              builder: (_) => Column(
                children: [
                  for (final delegate in delegates)
                    GovernanceDelegateRow(
                      delegate: delegate,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onDelegate(delegate);
                      },
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  ));
}

/// The confirmation every delegation passes through.
void confirmGovernanceDelegation(
  BuildContext context,
  Delegate delegate,
  VoidCallback onConfirm,
) {
  final l10n = AppLocalizations.of(context)!;
  final balance = context.read<Web3Provider>().kub8Balance;
  final votingPowerDisplay =
      '${balance == null ? '–' : formatTokenAmount(balance)} KUB8';
  showKubusDialog<void>(
    context: context,
    builder: (context) {
      final type = KubusFamilyType.of(context);
      return KubusAlertDialog(
        title: Text(
          l10n.daoDelegateVotingPowerDialogTitle,
          style: type.subheading,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.daoDelegateVotingPowerDialogBody(
                  votingPowerDisplay, delegate.name),
              style: type.body,
            ),
            const SizedBox(height: KubusSpace.s13),
            Text(l10n.governanceDelegateNoVote, style: type.body),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              onConfirm();
            },
            child: Text(l10n.daoConfirmDelegationButton),
          ),
        ],
      );
    },
  );
}
