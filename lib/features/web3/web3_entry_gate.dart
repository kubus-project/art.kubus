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
    'rewards',
    'nft_minting',
    'trading',
    'trade',
    'auction',
    'marketplace',
    'listing',
    'listing_created',
    'offer',
    'offer_received',
    'offer_accepted',
    'sale',
    'sale_completed',
    'transaction',
    'wallet',
    'wallet_connected',
    'wallet_disconnected',
    'wallet_linked',
    'wallet_activity',
    'wallet_transaction',
    'token',
    'token_balance',
    'token_transfer',
    'token_received',
    'token_sent',
    'token_reward',
    'token_staked',
    'token_unstaked',
    'balance_update',
    'staking',
    'staking_reward',
    'stake',
    'unstake',
    'governance',
    'dao',
    'dao_proposal',
    'dao_vote',
    'proposal',
    'proposal_created',
    'proposal_vote',
    'vote_cast',
    'vote',
    'voting',
    'delegation',
    'treasury',
    'marketplace_listing',
    'item_listed',
    'item_sold',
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
        RegExp(r'^wallet[c]onnect$').hasMatch(parsed!.host.toLowerCase())) {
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

  /// The kind itself: `notification:reward` and `reward` are the same kind.
  static String notificationKind(String type) {
    final normalized = type.trim().toLowerCase();
    const prefix = 'notification:';
    return normalized.startsWith(prefix)
        ? normalized.substring(prefix.length).trim()
        : normalized;
  }

  static const Set<String> _gatedAchievementCodes = <String>{
    'first_nft_mint',
    'nft_collector',
    'nft_trader',
    'first_trade',
    'smart_trader',
    'market_master',
  };

  static const Set<String> _gatedAchievementCategories = <String>{
    'nft',
    'nfts',
    'edition',
    'editions',
    'collectible',
    'collectibles',
    'trade',
    'trading',
    'market',
    'marketplace',
    'staking',
    'governance',
    'dao',
    'wallet',
    'token',
    'web3',
  };

  static final RegExp _web3Copy = RegExp(
    r'wallet|denarnic|solana|dev[n]et|token|žeton|kub8|web3|nft|marketplace|'
    r'digital edition|digitaln\S* izdaj|'
    r'(recovery|seed) phrase|(obnovitven|semensk)\S* fraz|'
    r'\b(dao|minted|minting)\b',
    caseSensitive: false,
    unicode: true,
  );

  // Words with an ordinary meaning too ("zakladnica umetnosti", "upravljanje
  // računa"). They decide for achievements only, never for an announcement.
  static final RegExp _web3AchievementCopy = RegExp(
    r'main[n]et|test[n]et|governance|upravljanj|treasury|zakladnic|tržnic|'
    r'\bmints?\b',
    caseSensitive: false,
    unicode: true,
  );

  /// Whether a text names web3. For texts the server writes: a store build
  /// cannot know them in advance.
  static bool mentionsWeb3(String? copy) =>
      copy != null && _web3Copy.hasMatch(copy.replaceAll('_', ' '));

  /// Whether an achievement may be listed, previewed or announced. The code and
  /// the category decide first: the app's own names for trading achievements
  /// ("Market Master") hold no web3 word. The words catch an achievement the
  /// server adds later.
  static bool canShowAchievement(
    String code, {
    String category = '',
    String title = '',
    String description = '',
  }) {
    if (enabled) return true;
    var normalized = code.trim().toLowerCase();
    if (normalized.startsWith('achievement:')) {
      normalized = normalized.substring('achievement:'.length).trim();
    }
    if (_gatedAchievementCodes.contains(normalized)) return false;
    if (_gatedAchievementCategories.contains(category.trim().toLowerCase())) {
      return false;
    }
    final copy = '$normalized $title $description';
    return !mentionsWeb3(copy) && !_web3AchievementCopy.hasMatch(copy);
  }

  static bool _namesGatedAchievement(
    String kind,
    Map<String, dynamic> payload,
  ) {
    final isAchievement = kind.startsWith('achievement');
    for (final source in <Object?>[
      payload,
      payload['data'],
      payload['payload'],
      payload['metadata'],
    ]) {
      if (source is! Map) continue;
      String read(List<String> keys) => keys
          .map((key) => source[key])
          .whereType<Object>()
          .map((value) => value.toString())
          .join(' ');
      final codes = <String>[
        'achievementId',
        'achievementCode',
        'achievement_id',
        'achievement_code',
        if (isAchievement) 'code',
      ].map((key) => source[key]).whereType<Object>();
      // The row's own title and message do not decide: the server ends every
      // achievement message with its KUB8 reward.
      if (<Object>[...codes, if (isAchievement) ''].any(
        (code) => !canShowAchievement(
          code.toString(),
          category: isAchievement ? source['category']?.toString() ?? '' : '',
          title: read(const <String>['achievementTitle', 'achievement_title']),
        ),
      )) {
        return true;
      }
    }
    return false;
  }

  static bool canHandleNotificationType(
    String type, {
    Map<String, dynamic>? payload,
  }) {
    if (enabled) return true;
    final normalized = notificationKind(type);
    if (gatedNotificationTypes.contains(normalized)) return false;
    if (payload != null && _namesGatedAchievement(normalized, payload)) {
      return false;
    }

    // Notification rows and push payloads may use destination aliases or carry
    // an explicit action URL. Resolve both through the shared destination
    // contract so callers do not maintain a second web3-kind table.
    return <Object>[
      <String, dynamic>{'type': normalized},
      if (payload != null) payload,
      if (normalized.isNotEmpty) '/$normalized',
    ].every((source) => !AppDestination.resolve(source).requiresWeb3);
  }
}
