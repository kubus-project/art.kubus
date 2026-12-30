import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/navigation/kubus_island.dart' show KubusIslandAware;
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../web3/wallet/connectwallet_screen.dart';

/// Desktop composition for the shared wallet connect/create/import flow.
///
/// Instead of dropping the mobile full-screen [ConnectWallet] experience inside
/// the desktop shell, this wraps the flow in its embedded mode and pairs it with
/// a calm left-hand security/account explanation column on wide viewports.
class DesktopConnectWalletScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  final int initialStep;
  final String? telemetryAuthFlow;
  final String? requiredWalletAddress;

  const DesktopConnectWalletScreen({
    super.key,
    this.initialStep = 0,
    this.telemetryAuthFlow,
    this.requiredWalletAddress,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    final explanation = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          l10n.walletHomeSignedOutTitle,
          style: type.heading,
        ),
        const SizedBox(height: KubusSpace.s21),
        Text(
          l10n.connectWalletChooseDescription,
          style: type.body,
        ),
        if ((requiredWalletAddress ?? '').trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: KubusSpace.s21),
          Text(
            l10n.walletHomeAddressLabel(requiredWalletAddress!.trim()),
            style: type.small,
          ),
        ],
        const SizedBox(height: KubusSpace.s21),
        Text(
          l10n.walletSecurityBackendBackupClarifier,
          style: type.small,
        ),
      ],
    );

    return KubusPage(
      // "Connect wallet" is wider than the title's columns.
      title: l10n.walletHomeTitle,
      place: KubusPlace.wallet,
      shellMenu: true,
      island: false,
      side: <Widget>[explanation],
      slivers: <Widget>[
        SliverFillRemaining(
          hasScrollBody: true,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ConnectWallet(
                embedded: true,
                initialStep: initialStep,
                telemetryAuthFlow: telemetryAuthFlow,
                requiredWalletAddress: requiredWalletAddress,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
