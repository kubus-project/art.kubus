import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_problem_line.dart';

/// Stands where a wallet page would list tokens and has none: still reading,
/// not read, or really empty ([emptyText]). Only the last says there are none.
class WalletHoldingsEmpty extends StatelessWidget {
  const WalletHoldingsEmpty({
    super.key,
    required this.walletProvider,
    required this.emptyText,
    this.problemMessage,
  });

  final WalletProvider walletProvider;
  final String emptyText;
  final String? problemMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (walletProvider.holdingsDidNotLoad) {
      return WalletHoldingsProblem(
        walletProvider: walletProvider,
        message: problemMessage,
      );
    }
    return Text(
      walletProvider.holdingsArePending ? l10n.commonLoading : emptyText,
      style: KubusFamilyType.of(context).body,
    );
  }
}

/// Says that the wallet could not be read, with Retry; also above figures read
/// earlier, which stay.
class WalletHoldingsProblem extends StatelessWidget {
  const WalletHoldingsProblem({
    super.key,
    required this.walletProvider,
    this.message,
  });

  final WalletProvider walletProvider;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusProblemLine(
      message ?? l10n.commonDidNotLoad,
      retryLabel: l10n.commonRetry,
      onRetry: () => unawaited(walletProvider.refreshData()),
    );
  }
}
