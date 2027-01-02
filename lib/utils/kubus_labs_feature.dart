import 'package:flutter/material.dart';

import '../config/config.dart';
import '../l10n/app_localizations.dart';

enum KubusLabsFeature {
  dao(
    screenIcon: Icons.how_to_vote,
  ),
  marketplace(
    screenIcon: Icons.storefront,
  ),

  /// kubus Node keeps its own infrastructure glyph (the Node is a server you
  /// own, not a lab flask); Labs is said by the adornment beside it. It is
  /// runtime ownership, not a financial capability: the marker is identity
  /// only and never gates access or asks for a wallet.
  node(
    screenIcon: Icons.dns,
  );

  const KubusLabsFeature({
    required this.screenIcon,
  });

  final IconData screenIcon;

  bool get isAvailable {
    switch (this) {
      case KubusLabsFeature.dao:
        return AppConfig.enableDAO;
      case KubusLabsFeature.marketplace:
        return AppConfig.enableMarketplace;
      case KubusLabsFeature.node:
        return AppConfig.isFeatureEnabled('availabilityNodes');
    }
  }

  bool get showLabsMarker => AppConfig.isFeatureEnabled('labs');

  String semanticsLabel(AppLocalizations l10n) {
    switch (this) {
      case KubusLabsFeature.dao:
        return l10n.labsDaoSemanticLabel;
      case KubusLabsFeature.marketplace:
        return l10n.labsMarketplaceSemanticLabel;
      case KubusLabsFeature.node:
        return l10n.kubusNodeEntryTitle;
    }
  }
}
