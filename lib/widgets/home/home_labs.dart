import 'package:flutter/material.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_cube.dart';
import 'home_parts.dart';

/// Roles decide which studios are offered. Node has its own rollout and
/// does not depend on wallet capability.
List<KubusCubeItem> homeStair(AppLocalizations l,
        {VoidCallback? studio,
        VoidCallback? institution,
        VoidCallback? node}) =>
    [
      if (studio != null)
        KubusCubeItem.place(
            label: l.homeBoardStudio,
            glyph: KubusGlyph.studio,
            onPressed: studio),
      if (institution != null)
        KubusCubeItem.place(
            label: l.commonInstitution,
            glyph: KubusGlyph.institution,
            onPressed: institution),
      if (node != null)
        KubusCubeItem.place(
            label: l.desktopShellNavNode,
            glyph: KubusGlyph.node,
            onPressed: node)
    ];

class HomeLabs extends StatelessWidget {
  const HomeLabs(
      {super.key,
      required this.connected,
      required this.onDao,
      required this.onMarketplace,
      required this.onLocked,
      this.wallet});

  /// The wallet's address, which belongs to the test network.
  final Widget? wallet;
  final bool connected;
  final VoidCallback onDao, onMarketplace, onLocked;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (AppConfig.allowsDestination('web3')) HomeHeading(l.homeBoardLabs),
      if (AppConfig.allowsDestination('marketplace'))
        HomeRow(
            HomeEntry(l.homeWeb3MarketplaceTitle,
                connected ? onMarketplace : onLocked,
                glyph: KubusGlyph.artwork,
                detail: l.homeWeb3MarketplaceSubtitle),
            arrow: true),
      if (AppConfig.allowsDestination('dao'))
        HomeRow(
            HomeEntry(l.homeWeb3DaoTitle, connected ? onDao : onLocked,
                glyph: KubusGlyph.community, detail: l.homeBoardProposals),
            arrow: true),
      if (wallet != null && AppConfig.allowsDestination('web3')) wallet!
    ]);
  }
}
