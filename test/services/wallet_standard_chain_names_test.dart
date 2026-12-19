import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('translates only the app CAIP-2 Devnet name to Wallet Standard', () {
    expect(
      walletStandardChainIdFromCaip2ChainId(ApiKeys.solanaDevnetChainId),
      'solana:devnet',
    );
    expect(
      walletStandardChainIdFromCaip2ChainId('solana:unknown'),
      isNull,
    );
  });

  test('chooses an account supporting Wallet Standard Devnet', () {
    expect(
      walletStandardAccountIndexForWalletChain(
        <List<String>>[
          <String>['solana:mainnet', 'solana:devnet'],
          <String>['solana:mainnet'],
        ],
        walletChainId: 'solana:devnet',
      ),
      0,
    );
    expect(
      walletStandardAccountIndexForWalletChain(
        <List<String>>[
          <String>['solana:mainnet']
        ],
        walletChainId: 'solana:devnet',
      ),
      isNull,
    );
    expect(
      walletStandardAccountIndexForWalletChain(
        <List<String>>[
          <String>[ApiKeys.solanaDevnetChainId]
        ],
        walletChainId: 'solana:devnet',
      ),
      isNull,
      reason: 'Wallet Standard accounts do not use the app CAIP-2 name',
    );
  });

  test('Wallet Standard transaction state requires its Devnet chain name', () {
    expect(
      walletStandardSolanaChainState(<String>['solana:devnet']),
      ExternalWalletTransactionChainState.devnet,
    );
    expect(
      walletStandardSolanaChainState(<String>['solana:mainnet']),
      ExternalWalletTransactionChainState.otherChain,
    );
    expect(
      walletStandardSolanaChainState(<String>[ApiKeys.solanaDevnetChainId]),
      ExternalWalletTransactionChainState.otherChain,
    );
  });
}
