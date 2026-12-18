import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final requestedNetwork in [
    'mainnet',
    'Mainnet',
    'mainnet-beta',
    'testnet',
    'unknown-cluster',
  ]) {
    test('switching to $requestedNetwork stays on the Devnet RPC and explorer',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'networkSelection': requestedNetwork,
      });
      final prefs = await SharedPreferences.getInstance();
      final solana = SolanaWalletService();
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

      solana.switchNetwork(requestedNetwork);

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
