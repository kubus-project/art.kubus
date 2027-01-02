import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/services/stored_wallet_address.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Full (web3) build: each reader keeps the aliases it has always read.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> stored(Map<String, Object> values) {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  test('messages and notifications do not read the camel-case alias', () async {
    final prefs = await stored(<String, Object>{'walletAddress': 'camel'});
    final notifications = NotificationProvider();
    addTearDown(notifications.dispose);

    expect(ChatProvider.storedWalletFromPrefs(prefs), isEmpty);
    expect(await notifications.resolveWalletForTesting(null), isNull);
    expect(await UserService.activeWalletAddressFromPrefsForTesting(), 'camel');
  });

  test('messages and notifications read the short alias second', () async {
    final prefs = await stored(<String, Object>{'wallet': 'short'});
    final notifications = NotificationProvider();
    addTearDown(notifications.dispose);

    expect(ChatProvider.storedWalletFromPrefs(prefs), 'short');
    expect(await notifications.resolveWalletForTesting(null), 'short');
  });

  test('elsewhere the first stored alias decides, also when it is empty',
      () async {
    final prefs = await stored(
      <String, Object>{'wallet_address': '', 'wallet': 'short'},
    );
    expect(ChatProvider.storedWalletFromPrefs(prefs), isEmpty);
  });

  test('a signed-in profile without a wallet does not take the device wallet',
      () async {
    final prefs = await stored(<String, Object>{'wallet_address': 'snake'});

    expect(
        await StoredWalletAddress.forProfileStartup('', prefs: prefs), isNull);
    expect(await StoredWalletAddress.forProfileStartup('mine', prefs: prefs),
        'mine');
    expect(await StoredWalletAddress.forProfileStartup(null, prefs: prefs),
        'snake');
  });

  test('a write stops as soon as the session that asked has ended', () async {
    final prefs = await stored(<String, Object>{});
    var asked = 0;
    await StoredWalletAddress.write(prefs, 'mine',
        stillCurrent: () => ++asked < 4);

    expect(prefs.getString('wallet_address'), 'mine');
    expect(prefs.getString('walletAddress'), 'mine');
    expect(prefs.getString('wallet'), 'mine');
    expect(prefs.containsKey('has_wallet'), isFalse);

    await StoredWalletAddress.write(prefs, 'mine', stillCurrent: () => true);
    expect(StoredWalletAddress.identityKeys.every(prefs.containsKey), isTrue);
  });
}
