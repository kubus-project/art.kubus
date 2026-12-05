/// API keys and environment configuration for the art.kubus Flutter app.
///
/// This file is **safe to commit**: it contains no secrets.
///
/// Runtime values are injected via `--dart-define` (compile-time environment)
/// in CI/CD or local builds.
///
/// Example:
///   flutter build apk --release \
///     --dart-define=KUBUS_WALLETCONNECT_PROJECT_ID=...
import 'build_features.dart';

class ApiKeys {
  // ================= Backend & API =================
  static const String backendUrl = String.fromEnvironment(
    'KUBUS_BACKEND_URL',
    defaultValue: 'https://api.kubus.site',
  );

  // ================= Solana / Web3 =================
  static const String solanaMainnetRpc = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_SOLANA_MAINNET_RPC',
          defaultValue: 'https://api.mainnet-beta.solana.com',
        )
      : '';
  static const String solanaDevnetRpc = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_SOLANA_DEVNET_RPC',
          defaultValue: 'https://api.devnet.solana.com',
        )
      : '';
  static const String solanaTestnetRpc = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_SOLANA_TESTNET_RPC',
          defaultValue: 'https://api.testnet.solana.com',
        )
      : '';
  static const String defaultSolanaNetwork = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_DEFAULT_SOLANA_NETWORK',
          defaultValue: 'devnet',
        )
      : '';
  static const String solanaMainnetChainId = BuildFeatures.web3Enabled
      ? 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp'
      : '';
  static const String solanaTestnetChainId = BuildFeatures.web3Enabled
      ? 'solana:4uhcVJyU9pJkvQyS88uRDiswHXSCkY3z'
      : '';
  static const String solanaDevnetChainId = BuildFeatures.web3Enabled
      ? 'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1'
      : '';
  static const String splTokenProgramId = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_SPL_TOKEN_PROGRAM_ID',
          defaultValue: 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA',
        )
      : '';
  static const String kub8MintAddress = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_KUB8_MINT_ADDRESS',
          defaultValue: 'BnRyTep3pLBJrBDt9UxbRYeh3jzQt4nrG99FT3yoKXrm',
        )
      : '';
  static const int kub8Decimals = BuildFeatures.web3Enabled
      ? int.fromEnvironment(
          'KUBUS_KUB8_DECIMALS',
          defaultValue: 6,
        )
      : 0;
  static const String kubusTeamWallet = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_TEAM_WALLET',
          defaultValue: 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2',
        )
      : '';
  static const String kubusTreasuryWallet = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_TREASURY_WALLET',
          defaultValue: 'F81jSXoiB15kcEERt8nxYabm5kgZ37jGbC9fmAQZMSws',
        )
      : '';
  static const String kubusSwapFeeVaultOwner = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_SWAP_FEE_VAULT_OWNER',
          defaultValue: 'F81jSXoiB15kcEERt8nxYabm5kgZ37jGbC9fmAQZMSws',
        )
      : '';
  static const String wrappedSolMintAddress = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_WRAPPED_SOL_MINT_ADDRESS',
          defaultValue: 'So11111111111111111111111111111111111111112',
        )
      : '';
  static const bool allowDirectWalletSettlementFallback =
      BuildFeatures.web3Enabled &&
          bool.fromEnvironment(
            'KUBUS_ALLOW_DIRECT_WALLET_SETTLEMENT_FALLBACK',
            defaultValue: false,
          );

  // Dart (and Flutter) only support bool/int/String.fromEnvironment as consts.
  // For doubles, we parse at runtime from a compile-time string.
  static const String _kubusTeamFeePctRaw = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_TEAM_FEE_PCT',
          defaultValue: '0.02',
        )
      : '';
  static const String _kubusTreasuryFeePctRaw = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_TREASURY_FEE_PCT',
          defaultValue: '0.03',
        )
      : '';

  static double get kubusTeamFeePct => BuildFeatures.web3Enabled
      ? double.tryParse(_kubusTeamFeePctRaw) ?? 0.02
      : 0;
  static double get kubusTreasuryFeePct => BuildFeatures.web3Enabled
      ? double.tryParse(_kubusTreasuryFeePctRaw) ?? 0.03
      : 0;
  static const String jupiterBaseUrl = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_JUPITER_BASE_URL',
          defaultValue: 'https://lite-api.jup.ag/swap/v1',
        )
      : '';

  static const String solanaNativeTokenLogoUrl = BuildFeatures.web3Enabled
      ? 'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/So11111111111111111111111111111111111111112/logo.png'
      : '';
  static const String solanaExplorerBaseUrl =
      BuildFeatures.web3Enabled ? 'https://explorer.solana.com' : '';
  static const String walletConnectUniversalLink =
      BuildFeatures.web3Enabled ? 'https://app.kubus.site/walletconnect' : '';

  // WalletConnect / Reown
  static const String walletConnectProjectId = BuildFeatures.web3Enabled
      ? String.fromEnvironment(
          'KUBUS_WALLETCONNECT_PROJECT_ID',
          defaultValue: '',
        )
      : '';
  static const String _walletConnectPlaceholder =
      BuildFeatures.web3Enabled ? 'YOUR_WALLETCONNECT_PROJECT_ID' : '';

  static bool get hasWalletConnectProjectId {
    if (!BuildFeatures.web3Enabled) return false;
    final projectId = walletConnectProjectId.trim();
    return projectId.isNotEmpty && projectId != _walletConnectPlaceholder;
  }

  // ================= Google Auth =================
  /// Web OAuth client ID used for Google Sign-In token verification.
  /// (Client IDs are not secrets, but still configurable.)
  static const String googleClientId = String.fromEnvironment(
    'KUBUS_GOOGLE_CLIENT_ID',
    defaultValue:
        '623807687386-h0cbiqegcaint6s7gf4av9fvcvs1jmor.apps.googleusercontent.com',
  );
  static const String googleWebClientId = String.fromEnvironment(
    'KUBUS_GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '623807687386-b08lhv474n1li9kkaasq46sag1s8gjcp.apps.googleusercontent.com',
  );
  static const String googleIosClientId = String.fromEnvironment(
    'KUBUS_GOOGLE_IOS_CLIENT_ID',
    defaultValue:
        '623807687386-h0cbiqegcaint6s7gf4av9fvcvs1jmor.apps.googleusercontent.com',
  );
}
