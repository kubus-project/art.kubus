import 'package:flutter/material.dart';

import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';

/// Keeps the desktop route on the wallet page's shared responsive surface.
class DesktopWalletScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopWalletScreen({super.key});

  @override
  Widget build(BuildContext context) => const WalletHome();
}
