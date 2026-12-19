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

  test('connect-result fallback ends when the live list is published', () {
    const picked = WalletStandardAccountSnapshot(
      address: 'picked-address',
      chains: <String>['solana:devnet'],
    );
    const other = WalletStandardAccountSnapshot(
      address: 'other-address',
      chains: <String>['solana:devnet'],
    );

    final notYetPublished = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: false,
      currentAccounts: const <WalletStandardAccountSnapshot>[],
    );
    expect(notYetPublished.use, WalletStandardAccountUse.connectResult);
    expect(notYetPublished.account, same(picked));

    final unseenWithOtherAccount = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: false,
      currentAccounts: const <WalletStandardAccountSnapshot>[other],
    );
    expect(unseenWithOtherAccount.use, WalletStandardAccountUse.none);
    expect(
      unseenWithOtherAccount.hasSeenLiveAccount,
      isTrue,
      reason: 'a non-empty live list ends connect-result fallback',
    );

    final unseenWithPickedAndOther = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: false,
      currentAccounts: const <WalletStandardAccountSnapshot>[other, picked],
    );
    expect(unseenWithPickedAndOther.use, WalletStandardAccountUse.liveAccount);
    expect(unseenWithPickedAndOther.account, same(picked));
    expect(unseenWithPickedAndOther.hasSeenLiveAccount, isTrue);

    final seenThenEmpty = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: true,
      currentAccounts: const <WalletStandardAccountSnapshot>[],
    );
    expect(seenThenEmpty.use, WalletStandardAccountUse.none);
    expect(seenThenEmpty.account, isNull);

    final seenThenBack = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: true,
      currentAccounts: const <WalletStandardAccountSnapshot>[picked],
    );
    expect(seenThenBack.use, WalletStandardAccountUse.liveAccount);
    expect(seenThenBack.account, same(picked));

    final seenThenMainnet = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: true,
      currentAccounts: const <WalletStandardAccountSnapshot>[
        WalletStandardAccountSnapshot(
          address: 'picked-address',
          chains: <String>['solana:mainnet'],
        ),
      ],
    );
    expect(seenThenMainnet.use, WalletStandardAccountUse.none);

    final pickedGoneWithOtherDevnet = resolveWalletStandardAccount(
      pickedAddress: picked.address,
      connectResultAccount: picked,
      hasSeenLiveAccount: true,
      currentAccounts: const <WalletStandardAccountSnapshot>[other],
    );
    expect(pickedGoneWithOtherDevnet.use, WalletStandardAccountUse.none);
    expect(pickedGoneWithOtherDevnet.account, isNull);
  });
}
