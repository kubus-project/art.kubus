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

  test('resolves only the picked address from the wallet current account list',
      () {
    const pickedAddress = 'picked-address';
    const currentAccounts = <WalletStandardAccountSnapshot>[
      WalletStandardAccountSnapshot(
        address: 'another-address',
        chains: <String>['solana:devnet'],
      ),
      WalletStandardAccountSnapshot(
        address: pickedAddress,
        chains: <String>['solana:mainnet', 'solana:devnet'],
      ),
    ];

    expect(
      walletStandardCurrentAccountForAddress(pickedAddress, currentAccounts),
      same(currentAccounts[1]),
    );
    expect(
      walletStandardCurrentAccountChainState(pickedAddress, currentAccounts),
      ExternalWalletTransactionChainState.devnet,
    );
    const changedSelectedAccount = WalletStandardAccountSnapshot(
      address: 'picked-address',
      chains: <String>['solana:mainnet'],
    );
    const accountsAfterWalletChange = <WalletStandardAccountSnapshot>[
      changedSelectedAccount,
      WalletStandardAccountSnapshot(
        address: 'another-address',
        chains: <String>['solana:devnet'],
      ),
    ];
    // A cached Devnet snapshot would incorrectly keep this state as Devnet.
    expect(
      walletStandardCurrentAccountChainState(
        pickedAddress,
        accountsAfterWalletChange,
      ),
      ExternalWalletTransactionChainState.otherChain,
    );
    expect(
      walletStandardCurrentAccountForAddress(
        pickedAddress,
        const <WalletStandardAccountSnapshot>[
          WalletStandardAccountSnapshot(
            address: 'another-address',
            chains: <String>['solana:devnet'],
          ),
        ],
      ),
      isNull,
    );
    expect(
      walletStandardCurrentAccountChainState(
        pickedAddress,
        const <WalletStandardAccountSnapshot>[
          WalletStandardAccountSnapshot(
            address: 'another-address',
            chains: <String>['solana:devnet'],
          ),
        ],
      ),
      ExternalWalletTransactionChainState.otherChain,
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
