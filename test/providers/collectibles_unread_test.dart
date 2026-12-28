import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api implements BackendApiService {
  bool fails = true;

  @override
  Future<Map<String, dynamic>> getWalletCollectibleIndex(
    String walletAddress,
  ) async {
    if (fails) throw StateError('unavailable');
    return <String, dynamic>{
      'data': <String, dynamic>{'collectibles': <dynamic>[]},
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('what a wallet owns is unknown until it has been read', () async {
    const wallet = 'A8FtJ7fvJHZfsmMLfT85rTE6itNCf4qu26A4nU9LeCZ2';
    final api = _Api();
    final provider = CollectiblesProvider(backendApiService: api);
    addTearDown(provider.dispose);

    expect(provider.hasReadCollectiblesOf(wallet), isFalse);
    expect(provider.collectiblesReadFailedFor(wallet), isFalse);

    await provider.refreshWalletCollectibleIndex(wallet);
    expect(provider.hasReadCollectiblesOf(wallet), isFalse);
    expect(provider.collectiblesReadFailedFor(wallet), isTrue);

    api.fails = false;
    await provider.refreshWalletCollectibleIndex(wallet);
    expect(provider.hasReadCollectiblesOf(wallet), isTrue);
    expect(provider.collectiblesReadFailedFor(wallet), isFalse);
  });
}
