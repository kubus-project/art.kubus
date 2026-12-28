import 'package:flutter/material.dart';

import 'package:art_kubus/core/page_address.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';

/// Keeps the desktop route on the wallet page's shared responsive surface, and
/// gives that page what every page beside the rail has: its own place lit, its
/// own address and the rail's Back.
class DesktopWalletScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DesktopWalletScreen({super.key});

  @override
  KubusPlace get desktopPlace => KubusPlace.wallet;

  @override
  State<DesktopWalletScreen> createState() => _DesktopWalletScreenState();
}

class _DesktopWalletScreenState extends State<DesktopWalletScreen>
    with KubusPageAddress<DesktopWalletScreen> {
  void Function(Object, VoidCallback?)? _setRailStep;
  VoidCallback? _home;

  @override
  String get pageAddress => '/wallet';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shell = DesktopShellScope.of(context);
    final report = KubusIslandScope.maybeOf(context)?.setRailStep;
    // Shown as the shell's own place there is no page to pop: the rail's Back
    // goes Home.
    if (report == null || shell == null || shell.canPop) return;
    _home = () => shell.navigateToRoute('/home');
    if (_setRailStep != null) return;
    _setRailStep = report;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) report(this, () => _home?.call());
    });
  }

  @override
  void dispose() {
    final report = _setRailStep;
    if (report != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => report(this, null));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const WalletHome();
}
