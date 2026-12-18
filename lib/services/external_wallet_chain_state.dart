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

ExternalWalletTransactionChainState walletStandardSolanaChainState(
  Iterable<String> accountChains,
) {
  return accountChains.contains(ApiKeys.solanaDevnetChainId)
      ? ExternalWalletTransactionChainState.devnet
      : ExternalWalletTransactionChainState.otherChain;
}
