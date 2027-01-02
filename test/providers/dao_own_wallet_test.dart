import 'package:art_kubus/models/dao.dart';
import 'package:art_kubus/providers/dao_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signer that lies on this device but is not the signed-in account's.
class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  int signatures = 0;

  @override
  String? get currentWalletAddress => 'another-wallet-000000000000000000001';
  @override
  bool get canTransact => true;

  @override
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async =>
      false;

  @override
  Future<String> signMessage(String message) async {
    signatures++;
    return 'signature';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("nothing is signed in the DAO with a wallet that is not the account's",
      () async {
    SharedPreferences.setMockInitialValues({});
    final paths = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method != 'GET') paths.add(request.url.path);
      return http.Response('[]', 200);
    }));
    final wallet = _Wallet();
    final dao = DAOProvider()..bindWalletProvider(wallet);
    addTearDown(dao.dispose);
    addTearDown(wallet.dispose);

    await expectLater(
      dao.castVote(proposalId: 'proposal-1', choice: VoteChoice.values.first),
      throwsStateError,
    );
    // This one answers null for "not done", which its page says.
    expect(await dao.delegateVotingPower(delegateId: 'delegate-1'), isNull);

    expect(wallet.signatures, 0);
    expect(paths, isEmpty);
  });
}
