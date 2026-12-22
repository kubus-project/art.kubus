import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';

/// Reads the legacy device wallet aliases used by full web3 builds.
///
/// Store builds must not restore a wallet identity from preferences shared
/// with a full build. In a full build every caller names the aliases it has
/// always read, in its own order: a wider list would find a wallet where the
/// screen never looked for one.
class StoredWalletAddress {
  /// The wallet of the signed-in profile; the device alias only without one.
  static Future<String?> forProfileStartup(
    String? profileWalletAddress, {
    SharedPreferences? prefs,
  }) async {
    if (!AppConfig.web3Enabled) return null;
    if (profileWalletAddress != null) {
      final profileWallet = profileWalletAddress.trim();
      return profileWallet.isEmpty ? null : profileWallet;
    }
    return read(
      prefs ?? await SharedPreferences.getInstance(),
      const <String>[PreferenceKeys.walletAddress],
    );
  }

  /// The first alias that is stored decides, also when its value is empty.
  static String? read(SharedPreferences prefs, List<String> aliases) {
    if (!AppConfig.web3Enabled) return null;

    for (final key in aliases) {
      final stored = prefs.getString(key);
      if (stored == null) continue;
      final value = stored.trim();
      return value.isEmpty ? null : value;
    }
    return null;
  }
}
