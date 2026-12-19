import '../config/api_keys.dart';

/// App and Reown chain IDs use CAIP-2; Wallet Standard uses cluster names.
/// Keep the vocabulary conversion at the browser adapter boundary.
const String walletStandardSolanaDevnetChainId = 'solana:devnet';

String? walletStandardChainIdFromCaip2ChainId(String caip2ChainId) {
  if (caip2ChainId == ApiKeys.solanaDevnetChainId) {
    return walletStandardSolanaDevnetChainId;
  }
  return null;
}

int? walletStandardAccountIndexForWalletChain(
  Iterable<Iterable<String>> accountChains, {
  required String walletChainId,
}) {
  var accountIndex = 0;
  for (final chains in accountChains) {
    if (chains.contains(walletChainId)) return accountIndex;
    accountIndex++;
  }
  return null;
}

class WalletStandardAccountSnapshot {
  const WalletStandardAccountSnapshot({
    required this.address,
    required this.chains,
  });

  final String address;
  final List<String> chains;
}

/// Resolves only the address the person selected against the wallet's current
/// account list. A newly exposed account is a separate connection choice.
WalletStandardAccountSnapshot? walletStandardCurrentAccountForAddress(
  String pickedAddress,
  Iterable<WalletStandardAccountSnapshot> currentAccounts,
) {
  final address = pickedAddress.trim();
  if (address.isEmpty) return null;

  for (final account in currentAccounts) {
    if (account.address.trim() == address) return account;
  }
  return null;
}

ExternalWalletTransactionChainState walletStandardCurrentAccountChainState(
  String pickedAddress,
  Iterable<WalletStandardAccountSnapshot> currentAccounts,
) {
  final account = walletStandardCurrentAccountForAddress(
    pickedAddress,
    currentAccounts,
  );
  if (account == null) return ExternalWalletTransactionChainState.otherChain;
  return walletStandardSolanaChainState(account.chains);
}

/// How much an external wallet reports about the cluster used for transactions.
enum ExternalWalletTransactionChainState {
  devnet,
  otherChain,
  notReported,
}

ExternalWalletTransactionChainState externalWalletChainStateFromReportedChainId(
    String? chainId) {
  if (chainId?.trim() == ApiKeys.solanaDevnetChainId) {
    return ExternalWalletTransactionChainState.devnet;
  }
  // A Reown connector can report its active chain. Missing/unknown session
  // state is not the same as a wallet interface that cannot report at all.
  return ExternalWalletTransactionChainState.otherChain;
}

/// Returns Devnet only when the Reown session explicitly approves it.
/// Transaction routing must use the approved chain, not the selected chain,
/// because the selected chain may be a different approved account.
String? reownApprovedDevnetTransactionChainId(
  Iterable<String>? approvedChainIds,
) {
  if (approvedChainIds?.contains(ApiKeys.solanaDevnetChainId) ?? false) {
    return ApiKeys.solanaDevnetChainId;
  }
  return null;
}

ExternalWalletTransactionChainState reownTransactionChainState(
  Iterable<String>? approvedChainIds,
) {
  return reownApprovedDevnetTransactionChainId(approvedChainIds) == null
      ? ExternalWalletTransactionChainState.otherChain
      : ExternalWalletTransactionChainState.devnet;
}

ExternalWalletTransactionChainState walletStandardSolanaChainState(
  Iterable<String> accountChains,
) {
  return accountChains.contains(walletStandardSolanaDevnetChainId)
      ? ExternalWalletTransactionChainState.devnet
      : ExternalWalletTransactionChainState.otherChain;
}
