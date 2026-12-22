import 'package:art_kubus/community/community_interactions.dart';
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

  void switchTo(String address) {
    _address = address;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('switching linked wallet clears prior viewer flags', () {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    final provider = CommunityInteractionsProvider();
    final wallet = _Wallet('wallet-a');
    addTearDown(provider.dispose);
    addTearDown(wallet.dispose);
    provider.bindWalletProvider(wallet);

    final oldViewer = provider.session;
    final post = CommunityPost(
      id: 'post-a',
      authorId: 'author-a',
      authorName: 'Author',
      content: 'Post',
      timestamp: DateTime.utc(2026),
      isLiked: true,
    );
    provider.hydratePostsFromServer([post]);

    wallet.switchTo('wallet-b');

    expect(provider.cachedPostState('post-a'), isNull);
    expect(provider.session, oldViewer + 1);
  });
}
