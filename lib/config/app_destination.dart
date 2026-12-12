import '../models/recent_activity.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';

/// The build capability follows what an entry opens, independent of how it
/// arrived (an action key, notification, app URI or parsed public link).
enum AppDestination {
  ordinary,
  node,
  marker,
  post,
  comment,
  artwork,
  profile,
  saved,
  achievement,
  wallet,
  marketplace,
  governance,
  collectible,
  mintedArtwork,
  web3;

  bool get requiresWeb3 => switch (this) {
        wallet ||
        marketplace ||
        governance ||
        collectible ||
        mintedArtwork ||
        web3 =>
          true,
        _ => false,
      };

  /// Keep the query and the case of IDs. Only the routing words are folded.
  static Uri? address(Object source) {
    if (source is RecentActivity) {
      final url = source.actionUrl ??
          source.metadata['actionUrl'] ??
          source.metadata['action_url'];
      return url == null ? null : address(url);
    }
    final uri = source is Uri ? source : Uri.tryParse(source.toString().trim());
    if (uri == null) return null;
    final parts = [
      if (uri.scheme == 'app' && uri.host.isNotEmpty) uri.host,
      ...uri.pathSegments.where((part) => part.isNotEmpty),
    ];
    if (parts.length >= 3 &&
        parts.first.toLowerCase() == 'community' &&
        const {'posts', 'comments', 'profile', 'profiles', 'users'}
            .contains(parts[1].toLowerCase())) {
      parts.removeAt(0);
    }
    return Uri(pathSegments: parts, query: uri.hasQuery ? uri.query : null);
  }

  static AppDestination resolve(Object source) {
    if (source is AppDestination) return source;
    if (source is ShareDeepLinkTarget) {
      return source.type == ShareEntityType.nft ? collectible : ordinary;
    }
    if (source is RecentActivity) {
      final url = address(source);
      if (url != null) {
        final explicit = _resolveAddress(url);
        // A mint notification points at its artwork, even though the
        // notification itself belongs to the minting feature.
        if (source.category == ActivityCategory.nft && explicit == artwork) {
          return mintedArtwork;
        }
        if (explicit != ordinary) return explicit;
      }
      return switch (source.category) {
        ActivityCategory.like ||
        ActivityCategory.comment ||
        ActivityCategory.mention ||
        ActivityCategory.share =>
          post,
        ActivityCategory.discovery || ActivityCategory.ar => artwork,
        ActivityCategory.follow => profile,
        ActivityCategory.save => saved,
        ActivityCategory.achievement => achievement,
        ActivityCategory.nft => collectible,
        ActivityCategory.reward => wallet,
        ActivityCategory.system => ordinary,
      };
    }
    final uri = address(source);
    return uri == null ? ordinary : _resolveAddress(uri);
  }

  static AppDestination _resolveAddress(Uri path) {
    final parts = path.pathSegments
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toList();
    if (const ShareDeepLinkCodec().parseIntent(path)?.type ==
        AppRouteIntentType.nft) {
      return collectible;
    }
    if (parts.length == 2 &&
        (parts.first == 'wallet' || parts.first == 'settings') &&
        parts.last == 'availability-node') {
      return node;
    }
    return switch (parts.firstOrNull) {
      'kubus-node' || 'availability-node' || 'node' => node,
      'm' || 'marker' || 'markers' => marker,
      'posts' || 'post' || 'community' => post,
      'comments' => comment,
      'artworks' || 'artwork' => artwork,
      'user' || 'users' || 'profile' || 'profiles' => profile,
      'collections' || 'saved' => saved,
      'achievement' || 'achievements' => achievement,
      'rewards' ||
      'wallet' ||
      'connect-wallet' ||
      'connect_wallet' ||
      'wallet_connect' ||
      'import-wallet' =>
        wallet,
      'trade' || 'marketplace' || 'editions' => marketplace,
      'governance' || 'dao' || 'dao_hub' => governance,
      'mint' ||
      'nft' ||
      'nfts' ||
      'n' ||
      'collectible' ||
      'collectibles' ||
      'zbirateljski-predmeti' =>
        collectible,
      'web3' || 'auction' || 'staking' => web3,
      _ => ordinary,
    };
  }
}
