import '../l10n/app_localizations.dart';

/// Whether [network] is one of Solana's test networks, where nothing is worth
/// money.
bool isSolanaTestNetwork(String network) {
  final name = network.toLowerCase();
  return name.contains('devnet') || name.contains('testnet');
}

/// The network as every page of the wallet names it.
String solanaNetworkLabel(AppLocalizations l10n, String network) =>
    isSolanaTestNetwork(network)
        ? l10n.walletHomeTestNetworkLabel
        : network.trim();
