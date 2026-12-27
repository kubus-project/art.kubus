import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/providers/web3provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';

Token _token(String mint, double balance) => Token(
      id: mint,
      name: 'KUB8',
      symbol: 'KUB8',
      type: TokenType.erc20,
      balance: balance,
      value: 0,
      changePercentage: 0,
      contractAddress: mint,
      decimals: 6,
      network: 'Solana',
    );

Wallet _wallet(List<Token> tokens) => Wallet(
      id: 'w',
      address: _address,
      name: 'w',
      network: 'Solana',
      tokens: tokens,
      transactions: const <WalletTransaction>[],
      totalValue: 0,
      lastUpdated: DateTime(2026),
    );

class _Holdings extends WalletProvider {
  _Holdings() : super(deferInit: true);

  String? address;
  Wallet? held;

  @override
  String? get currentWalletAddress => address;

  @override
  Wallet? get wallet => held;

  @override
  List<Token> get tokens => held?.tokens ?? const <Token>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('voting power is the real KUB8, and unknown until it has been read', () {
    final holdings = _Holdings();
    final web3 = Web3Provider()..bindWalletProvider(holdings);
    addTearDown(holdings.dispose);
    addTearDown(web3.dispose);

    expect(web3.kub8Balance, 0, reason: 'no wallet holds nothing');

    holdings.address = _address;
    expect(web3.kub8Balance, isNull, reason: 'not read is not zero');

    holdings.held =
        _wallet(<Token>[_token('ImpostorMint111111111111111111111111111', 9)]);
    expect(web3.kub8Balance, 0, reason: 'a token only named KUB8 has no vote');

    holdings.held = _wallet(<Token>[
      _token('ImpostorMint111111111111111111111111111', 9),
      _token(ApiKeys.kub8MintAddress, 2.5),
    ]);
    expect(web3.kub8Balance, 2.5);
  });
}
