import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../web3/marketplace/marketplace.dart';
import '../desktop_shell_scope.dart';

/// The desktop shell's way to the marketplace. The page is the same one as on
/// a phone; it lays itself out for the width it has.
class DesktopMarketplaceScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopMarketplaceScreen({super.key});

  @override
  KubusPlace? get desktopPlace => KubusPlace.wallet;

  @override
  Widget build(BuildContext context) => const Marketplace();
}
