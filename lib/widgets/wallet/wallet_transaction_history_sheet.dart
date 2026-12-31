import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/wallet.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_sheet.dart';
import '../home/home_parts.dart';
import '../wallet_transaction_card.dart';

/// Everything the wallet has sent and received. One list, whether the wallet's
/// own page or Settings opens it.
Future<void> showWalletTransactionHistory(
  BuildContext context, {
  Future<void> Function()? refresh,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final wallet = Provider.of<WalletProvider>(context, listen: false);
  // Settings can open this before anything of the wallet was read, or while the
  // list in memory is still the previous wallet's. The sheet says it is loading
  // until this wallet's own is there; a list read just now is used again.
  unawaited(wallet.ensureWalletData());

  await showKubusSheet<void>(
    context: context,
    title: l10n.settingsTransactionHistoryDialogTitle,
    tapBesideCloses: true,
    builder: (_) => ListenableBuilder(
      listenable: wallet,
      builder: (context, _) {
        final transactions = wallet.holdingsAreCurrent
            ? wallet.getRecentTransactions(limit: 200)
            : const <WalletTransaction>[];
        final unread = HomeMessage(
          l10n.commonDidNotLoad,
          retry: () => unawaited((refresh ?? wallet.refreshData)()),
        );
        if (transactions.isEmpty) {
          if (wallet.isLoading) return HomeMessage(l10n.commonLoading);
          // A list that could not be read is not an empty one.
          if (wallet.holdingsReadFailed || wallet.lastError != null) {
            return unread;
          }
          return HomeMessage(l10n.settingsNoTransactionsDescription);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // What was read earlier stays, and is not passed off as complete.
            if (wallet.holdingsReadFailed && !wallet.isLoading)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s13),
                child: unread,
              ),
            for (final transaction in transactions)
              WalletTransactionCard(
                transaction: transaction,
                margin: EdgeInsets.zero,
              ),
          ],
        );
      },
    ),
  );
}
