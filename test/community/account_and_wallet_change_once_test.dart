import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter_test/flutter_test.dart';

class _Wallet extends WalletProvider {
  _Wallet(String? address)
      : _address = address,
        super(deferInit: true);
  String? _address;
  @override
  String? get currentWalletAddress => _address;
  void switchTo(String? address) {
    _address = address;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('one logical account and wallet transition resets once', () {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-A');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-A');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);
    final before = provider.session;

    AccountIdentity.setAccountKey('account-B');
    AccountIdentity.notifyListenersChanged();
    wallet.switchTo('wallet-B');

    expect(provider.session, before + 1);
  });
}
