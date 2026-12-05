import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';

/// Reads the legacy device wallet aliases used by full web3 builds.
///
/// Store builds must not restore a wallet identity from preferences shared
/// with a full build.
class StoredWalletAddress {
  static Future<String?> forProfileStartup(
    String? profileWalletAddress, {
    SharedPreferences? prefs,
  }) async {
    if (!AppConfig.web3Enabled) return null;

    final profileWallet = (profileWalletAddress ?? '').trim();
    if (profileWallet.isNotEmpty) return profileWallet;

    return read(prefs ?? await SharedPreferences.getInstance());
  }

  static String? read(SharedPreferences prefs) {
    if (!AppConfig.web3Enabled) return null;

    for (final key in const <String>[
      PreferenceKeys.walletAddress,
      'walletAddress',
      'wallet',
    ]) {
      final value = (prefs.getString(key) ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }
}
