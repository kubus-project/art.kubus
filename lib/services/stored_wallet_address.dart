import 'package:shared_preferences/shared_preferences.dart';

import '../config/config.dart';

/// Reads the legacy device wallet aliases used by full web3 builds.
///
/// Store builds must not restore a wallet identity from preferences shared
/// with a full build. In a full build every caller names the aliases it has
/// always read, in its own order: a wider list would find a wallet where the
/// screen never looked for one.
class StoredWalletAddress {
  /// Every key the device wallet's address is written under.
  static const List<String> aliases = <String>[
    PreferenceKeys.walletAddress,
    'walletAddress',
    'wallet',
  ];

  /// Everything that says this device has a wallet.
  static const List<String> identityKeys = <String>[...aliases, 'has_wallet'];

  /// Writes the device wallet. Nothing more is written once the session that
  /// asked has ended.
  static Future<void> write(
    SharedPreferences prefs,
    String address, {
    required bool Function() stillCurrent,
  }) async {
    for (final key in aliases) {
      if (!stillCurrent()) return;
      await prefs.setString(key, address);
    }
    if (!stillCurrent()) return;
    await prefs.setBool('has_wallet', true);
  }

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
