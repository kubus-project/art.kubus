import 'package:flutter/foundation.dart';

import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';

enum DeepLinkAccessPolicy {
  publicRead,
  authenticated,
  walletRequired,
}

@immutable
class DeepLinkStartupDecision {
  const DeepLinkStartupDecision({
    required this.internalRoutePath,
    required this.browserRoutePath,
    required this.preferredShellRoute,
    required this.accessPolicy,
    required this.deferOptionalFeaturePreloads,
    this.requiresSignIn = false,
    this.signInArguments,
  });

  final String internalRoutePath;
  final String browserRoutePath;
  final String preferredShellRoute;
  final DeepLinkAccessPolicy accessPolicy;

  /// Public detail routes already load their own first screen. Unrelated list
  /// preloads can wait for the seeded entry to settle.
  final bool deferOptionalFeaturePreloads;
  final bool requiresSignIn;
  final Map<String, Object?>? signInArguments;
}

class DeepLinkStartupRouting {
  const DeepLinkStartupRouting();
  static const ShareDeepLinkCodec _codec = ShareDeepLinkCodec();

  DeepLinkAccessPolicy accessPolicyFor(ShareDeepLinkTarget target) {
    switch (target.type) {
      case ShareEntityType.marker:
      case ShareEntityType.artwork:
      case ShareEntityType.event:
      case ShareEntityType.post:
      case ShareEntityType.profile:
      case ShareEntityType.exhibition:
      case ShareEntityType.collection:
      case ShareEntityType.institution:
      case ShareEntityType.nft:
        // Shared NFT URLs identify public collectible documents. Wallet-owned
        // assets and on-chain actions keep their contextual action gates.
        return DeepLinkAccessPolicy.publicRead;
    }
  }

  DeepLinkStartupDecision? decide({
    required ShareDeepLinkTarget? pending,
    required bool hasValidSession,
    Uri? initialUri,
  }) {
    if (pending == null) return null;

    final preferredShellRoute =
        pending.type == ShareEntityType.marker ? '/map' : '/main';
    final internalRoutePath =
        _codec.canonicalPathForTarget(pending, includeProofTokens: false);
    final accessPolicy = accessPolicyFor(pending);
    final browserRoutePath = _publicBrowserRoute(
          pending: pending,
          initialUri: initialUri,
        ) ??
        internalRoutePath;

    if (accessPolicy != DeepLinkAccessPolicy.publicRead && !hasValidSession) {
      return DeepLinkStartupDecision(
        internalRoutePath: internalRoutePath,
        browserRoutePath: browserRoutePath,
        preferredShellRoute: preferredShellRoute,
        accessPolicy: accessPolicy,
        deferOptionalFeaturePreloads: false,
        requiresSignIn: true,
        signInArguments: {
          'redirectRoute': internalRoutePath,
        },
      );
    }

    return DeepLinkStartupDecision(
      internalRoutePath: internalRoutePath,
      browserRoutePath: browserRoutePath,
      preferredShellRoute: preferredShellRoute,
      accessPolicy: accessPolicy,
      deferOptionalFeaturePreloads:
          accessPolicy == DeepLinkAccessPolicy.publicRead &&
              pending.type != ShareEntityType.marker,
    );
  }

  String? _publicBrowserRoute({
    required ShareDeepLinkTarget pending,
    required Uri? initialUri,
  }) {
    if (initialUri == null) return null;
    final locale = pending.localeCode;
    if (locale != 'en' && locale != 'sl') return null;

    final segment = switch (pending.type) {
      ShareEntityType.artwork => locale == 'sl' ? 'umetnine' : 'artworks',
      ShareEntityType.profile => locale == 'sl' ? 'profili' : 'profiles',
      ShareEntityType.marker => locale == 'sl' ? 'zemljevid' : 'map',
      ShareEntityType.event => locale == 'sl' ? 'dogodki' : 'events',
      ShareEntityType.exhibition => locale == 'sl' ? 'razstave' : 'exhibitions',
      ShareEntityType.collection => locale == 'sl' ? 'zbirke' : 'collections',
      ShareEntityType.post => locale == 'sl' ? 'objave' : 'posts',
      ShareEntityType.nft =>
        locale == 'sl' ? 'zbirateljski-predmeti' : 'collectibles',
      ShareEntityType.institution =>
        locale == 'sl' ? 'institucije' : 'institutions',
    };

    final expected = '/$locale/$segment/${Uri.encodeComponent(pending.id)}';
    if (initialUri.path != expected) return null;
    return Uri(
      path: expected,
      query: initialUri.hasQuery ? initialUri.query : null,
      fragment: initialUri.hasFragment ? initialUri.fragment : null,
    ).toString();
  }
}
