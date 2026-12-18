import '../config/api_keys.dart';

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
  return accountChains.contains(ApiKeys.solanaDevnetChainId)
      ? ExternalWalletTransactionChainState.devnet
      : ExternalWalletTransactionChainState.otherChain;
}
