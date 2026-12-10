import '../../config/config.dart';

/// Compile-time entry policy for destinations that exist only in the web3
/// profile. Mixed backend screens keep their ordinary routes and gate only
/// their web3 actions through the capability resolver.
class Web3EntryGate {
  Web3EntryGate._();

  static bool get enabled => AppConfig.web3Enabled;

  static const Set<String> gatedRoutes = <String>{
    '/connect-wallet',
    '/wallet_connect',
    '/connect_wallet',
    '/import-wallet',
    '/wallet',
    '/wallet/home',
    '/wallet/connect',
    '/wallet/import',
    '/wallet/mnemonic',
    '/wallet/receive',
    '/wallet/send',
    '/wallet/nft-gallery',
    '/wallet/backup',
    '/settings/availability-node/advanced',
    '/transaction',
    '/token-swap',
    '/swap',
    '/web3',
    '/governance',
    '/marketplace',
    '/dao',
    '/collection/create',
    '/season0',
  };

  static const Set<String> _gatedRoutePrefixes = <String>{
    '/wallet',
    '/settings/availability-node/advanced',
    '/transaction',
    '/token-swap',
    '/swap',
    '/web3',
    '/governance',
    '/marketplace',
    '/dao',
    '/collection/create',
    '/season0',
  };

  static const Set<String> gatedScreenKeys = <String>{
    'wallet',
    'marketplace',
    'dao',
    'dao_hub',
    'governance',
    'governance_hub',
    'trade',
  };

  static const Set<String> gatedNotificationTypes = <String>{
    'reward',
    'nft_minting',
    'trading',
    'transaction',
  };

  static const String storeFallbackDestination = '/main';

  /// Returns the existing home route for a gated target in the store profile.
  /// The app route generator uses this before looking up a named route.
  static String? failClosedDestination(String route) =>
      canOpenRoute(route) ? null : storeFallbackDestination;

  static bool canResumeAuth(String? route, {required bool requiresWallet}) =>
      (enabled || !requiresWallet) && (route == null || canOpenRoute(route));

  static bool canOpenRoute(String route) {
    if (enabled) return true;
    final parsed = Uri.tryParse(route.trim());
    if (parsed?.scheme.toLowerCase() == 'artkubus' &&
        parsed?.host.toLowerCase() == 'walletconnect') {
      return false;
    }
    final parsedPath = parsed != null && parsed.path.isNotEmpty
        ? parsed.path
        : parsed != null && parsed.hasAuthority && parsed.host.isNotEmpty
            ? '/${parsed.host}'
            : route;
    var path = parsedPath.trim().toLowerCase().replaceFirst(
          RegExp(r'/+$'),
          '',
        );
    if (path.isNotEmpty && !path.startsWith('/')) path = '/$path';

    // These legacy aliases open kubus Node pairing, which is not web3.
    if (path == '/wallet/availability-node' ||
        path == '/settings/availability-node') {
      return true;
    }

    if (path == '/n' || path.startsWith('/n/')) return false;
    if (gatedRoutes.contains(path)) return false;
    return !_gatedRoutePrefixes.any(
      (prefix) => path == prefix || path.startsWith('$prefix/'),
    );
  }

  static bool canShowScreenKey(String key) =>
      enabled || !gatedScreenKeys.contains(key.trim().toLowerCase());

  static bool canHandleNotificationType(String type) =>
      enabled || !gatedNotificationTypes.contains(type.trim().toLowerCase());
}
