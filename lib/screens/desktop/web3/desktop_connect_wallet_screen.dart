import 'dart:async';

import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../features/web3/web3_entry_gate.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/navigation/kubus_island.dart' show KubusIslandAware;
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../web3/wallet/connectwallet_screen.dart';

/// Opens the wallet step: inside the desktop app as one of its pages, anywhere
/// else at its own address. The page underneath stays, so closing the step
/// always leads back to it. A page with unsaved input would ask to be left
/// before another page of the app, so there the step stands over the app.
void openConnectWallet(
  BuildContext context, {
  bool import = false,
  bool external = false,
}) {
  if (!Web3EntryGate.enabled) return;
  final shell = DesktopShellScope.of(context);
  if (shell != null && !CreatorUnsavedGuard.blocks(ModalRoute.of(context))) {
    shell.pushScreen(DesktopConnectWalletScreen(
        initialStep: import
            ? 1
            : external
                ? 3
                : 0));
    return;
  }
  unawaited(Navigator.of(context).pushNamed(import
      ? '/import-wallet'
      : external
          ? '/connect-wallet?step=external'
          : '/connect-wallet'));
}

/// Desktop composition for the shared wallet connect/create/import flow.
///
/// Instead of dropping the mobile full-screen [ConnectWallet] experience inside
/// the desktop shell, this wraps the flow in its embedded mode and pairs it with
/// a calm left-hand security/account explanation column on wide viewports.
class DesktopConnectWalletScreen extends StatefulWidget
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
  State<DesktopConnectWalletScreen> createState() =>
      _DesktopConnectWalletScreenState();
}

class _DesktopConnectWalletScreenState
    extends State<DesktopConnectWalletScreen> {
  final ConnectWalletBack _back = ConnectWalletBack();

  /// The page's one Back goes up a step before it leaves.
  void _goBack() {
    if (!_back.step()) unawaited(KubusPage.leave(Navigator.of(context)));
  }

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
        if ((widget.requiredWalletAddress ?? '').trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: KubusSpace.s21),
          Text(
            l10n.walletHomeAddressLabel(widget.requiredWalletAddress!.trim()),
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
      onBack: _goBack,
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
                back: _back,
                initialStep: widget.initialStep,
                telemetryAuthFlow: widget.telemetryAuthFlow,
                requiredWalletAddress: widget.requiredWalletAddress,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
