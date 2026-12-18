import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final legacyNetwork in ['Mainnet', 'Testnet']) {
    test('stored $legacyNetwork uses the Devnet RPC and explorer', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'networkSelection': legacyNetwork,
      });
      final prefs = await SharedPreferences.getInstance();
      final solana = SolanaWalletService()..switchNetwork(legacyNetwork);

      final previousRpc = legacyNetwork == 'Mainnet'
          ? ApiKeys.solanaMainnetRpc
          : ApiKeys.solanaTestnetRpc;
      final previousExplorerSuffix =
          legacyNetwork == 'Mainnet' ? '' : '?cluster=testnet';
      expect(solana.currentRpcUrl, previousRpc);
      expect(
        solana.buildExplorerTransactionUrl('sample-signature'),
        'https://explorer.solana.com/tx/sample-signature'
        '$previousExplorerSuffix',
      );

      final wallet = WalletProvider(
        solanaWalletService: solana,
        deferInit: true,
      );
      await wallet.initialize();

      expect(prefs.getString('networkSelection'), 'devnet');
      expect(solana.currentNetwork, 'devnet');
      expect(solana.currentRpcUrl, ApiKeys.solanaDevnetRpc);
      expect(
        solana.buildExplorerTransactionUrl('sample-signature'),
        'https://explorer.solana.com/tx/sample-signature?cluster=devnet',
      );
      wallet.dispose();
    });
  }
}
