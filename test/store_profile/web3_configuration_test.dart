import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/utils/token_identity_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'store_profile_test_helpers.dart';

void main() {
  storeProfileTest('store build omits wallet network and project defaults', () {
    expect(AppConfig.web3Enabled, isFalse);

    expect(ApiKeys.solanaMainnetRpc, isEmpty);
    expect(ApiKeys.solanaDevnetRpc, isEmpty);
    expect(ApiKeys.solanaTestnetRpc, isEmpty);
    expect(ApiKeys.defaultSolanaNetwork, isEmpty);
    expect(ApiKeys.solanaMainnetChainId, isEmpty);
    expect(ApiKeys.solanaTestnetChainId, isEmpty);
    expect(ApiKeys.solanaDevnetChainId, isEmpty);
    expect(ApiKeys.splTokenProgramId, isEmpty);
    expect(ApiKeys.kub8MintAddress, isEmpty);
    expect(ApiKeys.kub8Decimals, 0);
    expect(ApiKeys.kubusTeamWallet, isEmpty);
    expect(ApiKeys.kubusTreasuryWallet, isEmpty);
    expect(ApiKeys.kubusSwapFeeVaultOwner, isEmpty);
    expect(ApiKeys.wrappedSolMintAddress, isEmpty);
    expect(TokenIdentityRules.wrappedSolMint, isEmpty);
    expect(ApiKeys.jupiterBaseUrl, isEmpty);
    expect(ApiKeys.solanaNativeTokenLogoUrl, isEmpty);
    expect(ApiKeys.solanaExplorerBaseUrl, isEmpty);
    expect(ApiKeys.walletConnectUniversalLink, isEmpty);
    expect(ApiKeys.walletConnectProjectId, isEmpty);
    expect(ApiKeys.hasWalletConnectProjectId, isFalse);
    expect(kExternalWalletCallbackScheme, isEmpty);
    expect(kExternalWalletCallbackHost, isEmpty);
    expect(kExternalWalletCallbackUri, isEmpty);
    expect(ApiKeys.kubusTeamFeePct, 0);
    expect(ApiKeys.kubusTreasuryFeePct, 0);

    expect(AppConfig.defaultNetwork, isEmpty);
    expect(AppConfig.rpcUrls, isEmpty);
  });
}
